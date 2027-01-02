# lpcache: a proxy in front of one llama.cpp server that saves and restores slot KV
# caches, so a known prompt prefix skips its prefill. Started by the -kv model twins
# (llama-swap/helpers.nix kvEntry).
#
# The source is our fork, see the input in flake.nix. Bump: retag the input, set
# `version`, put lib.fakeHash in cargoHash and build.
{ pkgs, src }:
pkgs.rustPlatform.buildRustPackage {
  pname = "llama-proxy-cache";
  version = "0.14.0+stale-kv-fix-2";
  inherit src;

  cargoHash = "sha256-J886nYP1V9dyK52fN4ZePqw3jpBV0TC1CNOfDMvqmaI=";

  # The workspace root package is lpcache itself; the other members
  # (lpcache-plugins lib, lpcache-config wizard) are dev tooling we don't ship.
  cargoBuildFlags = [
    "--bin"
    "lpcache"
  ];

  meta = {
    description = "KV-cache-aware OpenAI-compatible proxy for llama.cpp";
    homepage = "https://github.com/kokleong98/llama-proxy-cache";
    license = pkgs.lib.licenses.mit;
    mainProgram = "lpcache";
  };
}
