# package.nix: the opencode CLI and desktop app from upstream's flake, with
#   1. the config JSON schema home-manager validates against,
#   2. the version set to the clean tag (the desktop app compares it exactly),
#   3. the M² git identity on both launchers,
#   4. aws-lc for the desktop app; delete it once anomalyco/opencode#77587 is in the tag.
# A plain function: ./default.nix uses both packages, hosts/mellaptop5/ only the CLI.
{
  opencodePkgs,
  # From the opencode input's own nixpkgs; only the desktop app needs it.
  aws-lc ? throw "opencode/package.nix: opencode-desktop needs aws-lc",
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

  opencode = opencodePkgs.opencode.overrideAttrs (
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
      inherit opencode;
    }).overrideAttrs
      (old: {
        # nixpkgs' cargo hook forces a system AWS-LC, which v2.7.0 doesn't provide (#77584).
        buildInputs = old.buildInputs ++ [ aws-lc ];
        postFixup = (old.postFixup or "") + identityShim "opencode-desktop";
      });
in
{
  inherit opencode opencode-desktop;
}
