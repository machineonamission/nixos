# llama-proxy-cache (lpcache) — a KV-cache-aware, OpenAI-compatible proxy that
# runs IN FRONT of one llama.cpp/rama server (https://github.com/kokleong98/
# llama-proxy-cache). It hashes prompt prefixes, pins conversations to llama.cpp
# slots and save/restores the slot KV caches (POST /slots/{id}?action=save|
# restore) so a long prompt with the same prefix as one it has seen skips most
# of the prefill.
#
# We never run it as a standalone service: modules/llm/llama-swap/helpers.nix
# (kvEntry) wraps each llama.cpp model's cmd in a launcher that starts the real
# server on an inner port and lpcache on llama-swap's assigned port, all under
# the shared slot store (meldesktop.llm.slotStore).
#
# Built from source (not upstream's GitHub release tarballs) to keep the binary
# store-reproducible like everything else in modules/llm.
#
# The flake input is our fork (Machine-Squared/llama-proxy-cache) at upstream
# v0.14.0 plus the stale-KV-belief fix — see the comment on the input in
# flake.nix. Version carries `+stale-kv-fix` so a running binary is recognisable
# as ours; `meta.homepage` stays upstream, that is where the fix should land.
#
# Bump: retag the flake input, set `version` here, put lib.fakeHash in
# cargoHash and build — the error prints the right hash.
{ pkgs, src }:
pkgs.rustPlatform.buildRustPackage {
  pname = "llama-proxy-cache";
  version = "0.14.0+stale-kv-fix";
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
