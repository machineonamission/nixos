# M²'s git identity, injected only into OpenCode processes. This is separate
# from package.nix so hosts using nixpkgs' packages can use the same wrapper.
rec {
  m2Name = "M²";
  m2Email = "364576921+m-machine-squared[bot]@users.noreply.github.com";

  # Never set user.name/email per repo: that also changes Melody's commits.
  # Flush-left, because it is interpolated into a heredoc.
  m2GitEnv = ''
    export GIT_CONFIG_COUNT=2
    export GIT_CONFIG_KEY_0=user.name
    export GIT_CONFIG_VALUE_0='${m2Name}'
    export GIT_CONFIG_KEY_1=user.email
    export GIT_CONFIG_VALUE_1='${m2Email}'
  '';

  # Replaces bin/<name> with a shim that sets the identity and runs the real
  # binary. The desktop shim also covers its bundled/spawned CLI via env
  # inheritance.
  identityShim = name: ''
    mv "$out/bin/${name}" "$out/bin/.${name}-raw"
    cat > "$out/bin/${name}" <<'EOF'
    #!/bin/sh
    ${m2GitEnv}exec @OUT@/bin/.${name}-raw "$@"
    EOF
    sed -i "s|@OUT@|$out|" "$out/bin/${name}"
    chmod +x "$out/bin/${name}"
  '';

  wrap =
    package: name:
    package.overrideAttrs (old: {
      postFixup = (old.postFixup or "") + identityShim name;
    });
}
