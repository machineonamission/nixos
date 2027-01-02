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
  identity = import ./identity.nix;
  identityShim = identity.identityShim;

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
