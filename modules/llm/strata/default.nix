# Strata (https://github.com/Niko1221/Strata): engine, Python env, the launcher
# llama-swap runs, and the tokenizer extractor. Upstream has no Nix package; the
# recipe mirrors its tools/nix/flake.nix. AGENTS.md has provisioning and pitfalls.
{
  lib,
  pkgs-llama,
  strata-src, # flake input `strata` (github:Niko1221/Strata, pinned tag, flake = false)
}:
let
  engine = pkgs-llama.stdenv.mkDerivation {
    pname = "strata-engine";
    version = "0.1.74.2"; # the engine version at the pinned tag
    src = strata-src;
    nativeBuildInputs = [
      pkgs-llama.cmake
      pkgs-llama.ninja
      pkgs-llama.python3 # CMake's GPU-list probe
      pkgs-llama.cudaPackages_13_0.cudatoolkit
      pkgs-llama.patchelf # RUNPATH rewrite below
    ];
    # patchelf's fixup hook would strip /run/opengl-driver/lib from the RUNPATH, as it
    # doesn't exist in the sandbox.
    dontPatchELF = true;
    # nvcc 13.0 rejects the stdenv's gcc16, and mixing the two breaks linking, so
    # everything uses gcc15. Pinned through cmake cache flags, because the stdenv
    # overrides CC/CXX. (CUDA 13.2 miscompiles for sm_120: stay on 13.0.)
    env.CMAKE_CUDA_HOST_COMPILER = "${pkgs-llama.gcc15}/bin/g++";
    buildInputs = [ pkgs-llama.gcc15.cc.lib ]; # libstdc++/libgcc runtime + RUNPATH
    # the engine is in engine/, not at the tree root the cmake hook assumes
    configurePhase = ''
      runHook preConfigure
      cmake -S engine -B build -G Ninja \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_C_COMPILER=${pkgs-llama.gcc15}/bin/gcc \
        -DCMAKE_CXX_COMPILER=${pkgs-llama.gcc15}/bin/g++ \
        -DSTRATA_ENABLE_CUDA=ON \
        -DCMAKE_CUDA_ARCHITECTURES=120 \
        -DCMAKE_CUDA_COMPILER=${pkgs-llama.cudaPackages_13_0.cudatoolkit}/bin/nvcc \
        -DPython3_EXECUTABLE=${pkgs-llama.python3}/bin/python3
      runHook postConfigure
    '';
    buildPhase = ''
      runHook preBuild
      cmake --build build --target strata -j $NIX_BUILD_CORES
      runHook postBuild
    '';
    installPhase = ''
      runHook preInstall
      mkdir -p $out/bin
      cp build/strata $out/bin/strata
      chmod +w $out/bin/strata
      # CMake put the toolkit's STUB dir first in RUNPATH (link-time stand-in
      # for libcuda.so.1) and cc-wrapper owns the rpath, so a link-flag never
      # lands there. Drop the stub dir and prepend the driver: a stub libcuda
      # answers every call with CUDA_ERROR_STUB_LIBRARY — i.e. the engine
      # would fail exactly when llama-swap first loads a model. The serve
      # wrapper also exports LD_LIBRARY_PATH (upstream's own NixOS mechanism,
      # and it outranks RUNPATH), so libcuda resolves regardless.
      newrp=$(patchelf --print-rpath $out/bin/strata | tr : '\n' | grep -v '/stubs$' | paste -sd:)
      patchelf --set-rpath "/run/opengl-driver/lib:$newrp" $out/bin/strata
      runHook postInstall
    '';
    meta.mainProgram = "strata";
  };

  # terminal/requirements.txt as nixpkgs packages
  python = pkgs-llama.python3.withPackages (
    ps: with ps; [
      numpy
      jinja2
      regex
      pyyaml
      tqdm
      requests
      pillow
      psutil
      zstandard
      markupsafe
      certifi
      truststore
      charset-normalizer
      idna
      urllib3
      textual # `strata monitor` (the TUI)
    ]
  );

  # Writes the tokenizer from the model's GGUF. Runs at boot (llama-swap/default.nix),
  # since the build sandbox can't see the GGUF; does nothing once the output exists.
  extractTokenizer =
    id: s:
    pkgs-llama.writeShellScript "strata-extract-tokenizer-${id}" ''
      set -e
      parent=${lib.escapeShellArg (builtins.dirOf s.tokenizerDir)}
      mkdir -p "$parent"
      if test -f ${lib.escapeShellArg s.tokenizerDir}/tokenizer.json; then
        exit 0 # already extracted (the unit's condition normally skips this)
      fi
      rm -rf "$parent/.tmp-${id}"
      mkdir -p "$parent/.tmp-${id}"
      # quoted heredoc: nothing expands inside, the paths come in as argv
      ${python}/bin/python - "$parent/.tmp-${id}" ${lib.escapeShellArg s.modelGguf} <<'PY'
      import sys
      sys.path.insert(0, "${strata-src}/terminal")
      from tools import strata_tokenizer
      strata_tokenizer.extract(sys.argv[2], sys.argv[1])
      PY
      # move as one step: a half-extracted tokenizer is never mistaken for one
      rm -rf ${lib.escapeShellArg s.tokenizerDir}
      mv "$parent/.tmp-${id}/tokenizer" ${lib.escapeShellArg s.tokenizerDir}
    '';

  # strata-serve-<id>: Strata's server.py in the foreground (`strata launch`
  # daemonizes, which llama-swap can't supervise). It must run from terminal/ and
  # reads a JSON run-config, written to $HOME.
  serve =
    id: s:
    let
      # one JSON line of the run-config, or empty
      hostFrag = lib.optionalString (s.allowedHosts != [ ]) (
        "        \"allowed_hosts\": " + builtins.toJSON s.allowedHosts + ",\n"
      );
    in
    pkgs-llama.runCommand "strata-serve-${id}" { meta.mainProgram = "strata-serve-${id}"; } ''
      mkdir -p $out/bin
      cat > $out/bin/strata-serve-${id} <<EOF
      #!${pkgs-llama.runtimeShell}
      set -e
      h="\''${HOME:-/var/cache/llama-swap}"
      mkdir -p "\$h"
      # model_name must be the llama-swap id: Strata rejects requests for other
      # names, and an alias is not enough. allowed_hosts: it answers 403 to unknown
      # Host headers, and llama-swap passes on the caller's.
      cfg="\$h/strata-${id}.json"
      cat > "\$cfg" <<JSON
      {
        "exe": "${engine}/bin/strata",
        "cwd": "\$h",
        "model_name": ${builtins.toJSON id},
        "aliases": ${builtins.toJSON [ s.name ]},
      ${hostFrag}  "log": "\$h/strata-${id}.log",
        "args": ${
          builtins.toJSON (
            [
              "--pack"
              "${s.dataDir}/pack/full"
              # required next to the pack, else the engine exits with 2
              "--native"
              "${s.nativeGguf}"
              "--ple-gguf"
              "${s.pleGguf}"
              # the same defaults setup.py writes
              "--expert-profile"
              "${strata-src}/terminal/data/expert-profile.bin"
              "--expert-cache"
              "auto"
              "--prefill"
              "auto"
            ]
            ++ s.engineArgs
          )
        }
      }
      JSON
      # on the first boot the tokenizer extraction may still be running
      tok=${lib.escapeShellArg s.tokenizerDir}
      i=0
      while ! test -f "\$tok/tokenizer.json"; do
        i=\$((i + 1))
        if test "\$i" -gt ${toString s.tokenizerWaitSecs}; then
          echo "strata: no tokenizer at \$tok — is strata-tokenizer-${id}.service failing?" >&2
          exit 1
        fi
        sleep 1
      done
      cd ${strata-src}/terminal
      # the driver's libcuda, like in upstream's NixOS devShell
      export LD_LIBRARY_PATH=/run/opengl-driver/lib:''${LD_LIBRARY_PATH:-}
      exec ${python}/bin/python serve/server.py \
        --engine strata --config "\$cfg" --tokenizer "\$tok" --no-api-key ${lib.optionalString s.lazy "--lazy"} "\$@"
      EOF
      chmod +x $out/bin/strata-serve-${id}
    '';

  # The `strata` CLI (launch / status / monitor / ...), not the engine binary, which
  # has the same name and is only run by store path.
  cli = pkgs-llama.writeShellScriptBin "strata" ''
    exec ${python}/bin/python ${strata-src}/terminal/strata.py "$@"
  '';
in
{
  inherit
    engine
    python
    serve
    extractTokenizer
    cli
    ;
}
