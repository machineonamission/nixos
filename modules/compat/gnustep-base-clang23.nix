# Temporary overlay: gnustep-base (unar <- python3-patool <- bottles, via HM)
# fails to build against Clang 23 ("does not implement -fconstant-string-class",
# NixOS/nixpkgs#607173). Upstream fix is NixOS/nixpkgs PR #607236 (merged
# 2026-12-25) — two gnustep/libs-base patches — not yet in our nixpkgs-unstable
# pin. DELETE this file once `nix flake update nixpkgs-unstable` passes it.
{
  nixpkgs.overlays = [
    (final: prev: {
      gnustep-base = prev.gnustep-base.overrideAttrs (
        finalAttrs: previousAttrs: {
          patches = previousAttrs.patches ++ [
            # https://github.com/gnustep/libs-base/issues/589
            (final.fetchpatch {
              url = "https://github.com/gnustep/libs-base/commit/bace6f54fd5fb882cb3adc79c87cc82d5c6d9c70.patch";
              hash = "sha256-+dYOpMulyB2A4O2yILrE0EhrerEmhmN1jY4xwgdxcYo=";
            })
            # https://github.com/gnustep/libs-base/issues/809
            (final.fetchpatch {
              url = "https://github.com/gnustep/libs-base/commit/4a61eee44f537e5f83f68d447c29a6e5b6e40fdc.patch";
              hash = "sha256-f3v4JxHnUnIoyfecXx4B051OKyWXLLpHrUZbP9N4WYI=";
            })
          ];
        }
      );
    })
  ];
}
