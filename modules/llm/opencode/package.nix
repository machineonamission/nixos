# package.nix — the opencode CLI + the Rune (Rust) desktop app, built from
# upstream's own flake (flake input `opencode`; nixpkgs lags several releases).
# Plain function, not a module: the desktop calls it from ./default.nix (which
# adds serve.nix and the system wiring) and the WSL laptop host
# (../../hosts/mellaptop5/) takes just the `opencode` attr — the desktop app is
# defined there too but never built, because nothing forces it.
#
# Since v2.6.0 the desktop is Rune (rustPlatform, no Electron, no npm) and the
# flake builds both pieces cleanly: node_modules FOD hashes are bot-maintained
# in upstream's nix/hashes.json, and the desktop bundles the CLI itself
# ($out/share/opencode/opencode-cli + .version file, no dist staging needed).
# What remains here is just:
#
# 1. Config JSON schema — home-manager's programs.opencode.validateFiles.config
#    needs `passthru.jsonschema.config`; upstream doesn't ship one, so generate
#    it from their own script (packages/schema/script/config-schema.ts, run
#    with bun from packages/cli, exactly where their buildPhase left off).
#
# 2. Version normalization — upstream bakes "<tag>+<rev>" into OPENCODE_VERSION;
#    official releases (npm, the Windows Rune installer) report the clean tag.
#    Rune desktop compares version strings exactly (sidecar/version_notice.rs:
#    a mismatch = persistent toast + codemode disabled), so report the clean
#    tag and keep --version, /api/info, the bundled-CLI manifest and the
#    Windows WSL connector all in the same shape as official builds.
#    (overrideAttrs' fixed point propagates this into env.OPENCODE_VERSION;
#    attrsets are not recursive, so `version` here is the clean let-bound one.)
#
# 3. The M2 git-identity wrapper (see below) — that's M²'s own config, not an
#    upstream workaround.
#
# Two upstream hash bugs remain (see desktopHashes + nodeModulesHashes
# below): their bot-maintained nix/hashes.json lags the trees it ships —
# at v2.6.7 the cargoGit rune key is keyed at a stale rev (Cargo.lock pins
# 591bc516…) and the x86_64-linux nodeModules entry doesn't match the
# lockfile's real install tree. We merge the correct values over theirs.
# Delete these once upstream's hashes.json agrees; pass opencodeSrc from the
# callers just for this file.
#
# Don't keep an opencode.jsonc next to the generated config: OpenCode prefers
# it over opencode.json, and the generated file would silently lose.
#
# Check what OpenCode actually loaded (the background service caches config,
# so use a private server):  opencode debug config --standalone
{
  opencodePkgs,
  opencodeSrc,
  system,
}:
let
  # M² commit identity (authorship only — auth is Melody's gh, see
  # modules/programs/git/git.nix). The email is the GitHub App's bot noreply
  # address so GitHub links agent commits to the bot account (NOT Melody's,
  # NOT the banned m2-machine-squared ghost user).
  m2Name = "M²";
  m2Email = "364576921+m-machine-squared[bot]@users.noreply.github.com";

  # Identity env for both wrappers: every shell OpenCode spawns (agent tools,
  # subagents, its terminals, `opencode serve`) carries M²'s git identity as
  # highest-priority env config, so agent commits are authored M² while
  # Melody's own shells (SSH, konsole — anything not spawned by opencode)
  # stay Melody. GIT_CONFIG_* counts as config, so user.useConfigOnly is
  # satisfied. Auth is separate from authorship: pushes authenticate with
  # Melody's gh oauth via the credential helper in /etc/gitconfig.
  # NEVER set user.name/user.email per-repo instead — that made Melody's
  # CLI commits in those repos M²'s (fixed 2026-12-06).
  # (Flush-left: this is interpolated into a heredoc — any common indentation
  # here would shift the wrapper's shebang off column 0.)
  m2GitEnv = ''
    export GIT_CONFIG_COUNT=2
    export GIT_CONFIG_KEY_0=user.name
    export GIT_CONFIG_VALUE_0='${m2Name}'
    export GIT_CONFIG_KEY_1=user.email
    export GIT_CONFIG_VALUE_1='${m2Email}'
  '';

  # Wrapper factory: keeps `$out/bin/<name>` as a shell shim that exports the
  # M² identity and execs the real binary, still reachable from the store.
  # The @OUT@ indirection (sed'd after the heredoc, whose body is quoted)
  # avoids interpolating $out into a string that also contains bash $vars.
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

  # Their bot-maintained fetch hashes (nix/hashes.json: node_modules + desktop
  # FODs). nodeModules is correct at v2.6.6; desktop.cargoGit is NOT: their
  # Cargo.lock pins the rune git crates at rev be9106a… but hashes.json still
  # keys the older 974a6c17…, so the crate fetch falls back to fakeHash and
  # fails (anomalyco/opencode; v2.6.7's file is equally desynced). desktop.nix
  # accepts a desktopHashes override arg — merge the corrected entry (the
  # fetchgit "got:" hash captured 2026-12-20) over theirs. Delete this once
  # upstream's hashes.json agrees with Cargo.lock, and pass opencodeSrc from
  # the callers just for this file.
  upstreamHashes = builtins.fromJSON (builtins.readFile (opencodeSrc + /nix/hashes.json));
  desktopHashes = upstreamHashes.desktop // {
    cargoGit = (upstreamHashes.desktop.cargoGit or { }) // {
      "https://github.com/anomalyco/rune#591bc516d500b169855c176a50eab40f38c11dec" =
        "sha256-uohehumJeJS1fUV3nCdQYwJjmxa/8ZgfVw/RaGyNfJ0=";
    };
  };

  # Same bot desync hits nodeModules at v2.6.7: that release's bun.lock bump
  # is version-strings only, so the installed tree is byte-identical to
  # v2.6.6's and the real FOD hash is still v2.6.6's — but the tag's
  # hashes.json ships a wrong entry (build fails; "got:" = v2.6.6's hash,
  # which IS what upstream's own v2.6.6 hashes.json says). Verified
  # 2026-12-22 against the e78283a tag. aarch64 entries (tablet) are left to
  # upstream — if the tablet build ever disagrees, add its hash here too.
  # node_modules.nix takes the hash as a plain `hash` arg, so this override
  # is the whole fix.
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

  # The Rune desktop: upstream's own build (rustPlatform + Zig-built ghostty-vt;
  # every fetch hash bot-maintained in upstream's nix/hashes.json). It bundles
  # THIS fixed CLI (the M² shim survives being copied into the app dir — it
  # re-execs the store launcher) and reads the CLI version from the .version
  # file next to it, so sidecar version checks stay consistent. Only local
  # addition: the M² identity on the bin wrapper, so the app and every CLI/
  # agent shell it spawns inherit it. (Desktop's `version` is inherited from
  # our normalized CLI, so both sides report the clean tag.)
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
