# package.nix: the opencode CLI and desktop app from upstream's flake, with
#   1. the config JSON schema home-manager validates against,
#   2. the version set to the clean tag (the desktop app compares it exactly),
#   3. the M² git identity on both launchers,
#   4. two corrected fetch hashes; delete them once upstream's nix/hashes.json is right.
# A plain function: ./default.nix uses both packages, hosts/mellaptop5/ only the CLI.
{
  opencodePkgs,
  opencodeSrc,
  system,
}:
let
  # The GitHub App's noreply address, so GitHub credits the bot account.
  m2Name = "M²";
  m2Email = "364576921+m-machine-squared[bot]@users.noreply.github.com";

  # Commit identity for every shell OpenCode spawns; Melody's own shells keep hers.
  # Never set user.name/email per repo instead, that also changes her commits.
  # Flush-left, because it is interpolated into a heredoc.
  m2GitEnv = ''
    export GIT_CONFIG_COUNT=2
    export GIT_CONFIG_KEY_0=user.name
    export GIT_CONFIG_VALUE_0='${m2Name}'
    export GIT_CONFIG_KEY_1=user.email
    export GIT_CONFIG_VALUE_1='${m2Email}'
  '';

  # Replaces bin/<name> with a shim that sets the identity and runs the real binary.
  identityShim = name: ''
        mv "$out/bin/${name}" "$out/bin/.${name}-raw"
        cat > "$out/bin/${name}" <<'EOF'
    #!/bin/sh
    ${m2GitEnv}exec @OUT@/bin/.${name}-raw "$@"
    EOF
        sed -i "s|@OUT@|$out|" "$out/bin/${name}"
        chmod +x "$out/bin/${name}"
  '';

  # Upstream's version is "<tag>+<shortrev>" (node_modules.nix appends self.rev).
  version = builtins.head (builtins.match "([^+]*)[+]?.*" opencodePkgs.opencode.version);

  # Cargo.lock pins a newer rune rev than the one upstream's hashes.json lists.
  upstreamHashes = builtins.fromJSON (builtins.readFile (opencodeSrc + /nix/hashes.json));
  desktopHashes = upstreamHashes.desktop // {
    cargoGit = (upstreamHashes.desktop.cargoGit or { }) // {
      "https://github.com/anomalyco/rune#591bc516d500b169855c176a50eab40f38c11dec" =
        "sha256-uohehumJeJS1fUV3nCdQYwJjmxa/8ZgfVw/RaGyNfJ0=";
    };
  };

  # v2.6.7 ships a wrong x86_64 hash; the real one is v2.6.6's (same install tree).
  nodeModulesHashes = {
    x86_64-linux = "sha256-sEpEq1jjM71fbwWG5+zAj7if8V97k7hrPAZiTOAGBcA=";
  };
  nodeModules = opencodePkgs.opencode.node_modules.override (
    if nodeModulesHashes ? ${system} then
      {
        hash = nodeModulesHashes.${system};
      }
    else
      { }
  );

  opencode = (opencodePkgs.opencode.override { node_modules = nodeModules; }).overrideAttrs (
    finalAttrs: old: {
      inherit version;
      __intentionallyOverridingVersion = true;
      postBuild = (old.postBuild or "") + ''
        bun --bun ../schema/script/config-schema.ts config.json
      '';
      postInstall = (old.postInstall or "") + ''
        install -Dm644 config.json $out/share/config.json
      '';
      postFixup = (old.postFixup or "") + identityShim "opencode";
      passthru = old.passthru // {
        jsonschema.config = "${finalAttrs.finalPackage}/share/config.json";
      };
    }
  );

  # Bundles the CLI above, shim included.
  opencode-desktop =
    (opencodePkgs.opencode-desktop.override {
      inherit opencode desktopHashes;
    }).overrideAttrs
      (old: {
        postFixup = (old.postFixup or "") + identityShim "opencode-desktop";
      });
in
{
  inherit opencode opencode-desktop;
}
