#!/usr/bin/env bash
# Bump the opencode flake tag and smoke-test the build.
#
#   scripts/update-opencode.sh v2.6.7
#
# Upstream maintains its own nix/hashes.json (node_modules + desktop FOD hashes)
# in CI since v2.6.x, so there is nothing to re-pin anymore — this just bumps
# the tag, updates the lock and builds the package via the desktop eval.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

tag="${1:?usage: update-opencode.sh v2.6.7}"
[[ "$tag" == v[0-9]* ]] || { echo "tag must look like v2.6.7"; exit 1; }

TARGET='.#nixosConfigurations.MelDesktop3.config.home-manager.users.melody.programs.opencode.package'

echo "==> flake.nix tag -> $tag"
sed -E -i 's#(opencode\.url = "github:anomalyco/opencode/)[^"]+"#\1'"$tag"'"#' flake.nix
grep -n 'opencode.url' flake.nix

echo "==> nix flake update opencode"
nix flake update opencode

echo "==> building opencode $tag"
nix build --no-link --print-out-paths "$TARGET"

echo "==> remember: bump the Windows OpenCode desktop app to match, or the"
echo "    WSL connector on MelLaptop5 may flag the version."
