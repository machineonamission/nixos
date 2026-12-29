# settings.nix — the whole opencode.json, as a Nix value.
#
# Secrets are NOT in here: this repo is public and the generated file lands in
# the world-readable /nix/store. OpenCode substitutes `{file:<path>}` (and
# `{env:VAR}`) in any string when it loads the config (packages/core/src/config/
# variable.ts — covers provider settings AND plugin options), so values are read
# from `secrets` at runtime. Those files are agenix-managed
# (modules/system/hm-secrets.nix) — never hand-written.
#
# `flavor`: "desktop" | "tablet" | "wsl" (set by hm-module.nix from m2.opencode.host).
# Everything is shared byte-for-byte between machines EXCEPT the references
# and local plugins listed under `isDesktop` below — the tablet/wsl can't see
# /etc/nixos or the LLama-GUI checkout, and has no desktop-only local plugin.
#
# `version`: the opencode package's version (machines can run different ones:
# the desktop builds upstream's flake, the tablet nixpkgs'). Keys whose schema
# changed between versions branch on it, so each machine's config validates.
{
  lib,
  home,
  secrets,
  flavor ? "desktop",
  version,
  # ffmpeg package for llama-claw's read-audio hook (video/exotic audio ->
  # 16 kHz WAV); null = fall back to whatever is on PATH.
  ffmpeg ? null,
}:
let
  permissions = import ./permissions.nix { inherit home; };
  secret = name: "{file:${secrets}/${name}}";
  isDesktop = flavor == "desktop";
in
{
  # Tiered Flash-Next fork at xhigh (20k thinking cap); #high = the 12k-cap variant.
  model = "llama-claw/Qwen3.8-Flash-Next-Tiered-NoBoost#medium";
  default_agent = "M2.2 🛠️ Builder";
  username = "Melody";
  snapshots = true;
  formatter = true;
  warming = false;
  lsp = true;

  permissions = permissions.global;

  agents = permissions.agents
  /*
    // {
      # built-in title agent -> the tiny title models (device per mode; thinking off by default)
      title.model = {
        providerID = "llama-claw";
        model = "title";
      };
    }
  */
  ;

  providers = import ./providers.nix {
    inherit
      lib
      secrets
      flavor
      ;
  };

  plugins = [
    # "@plannotator/opencode@latest" THIS BITCH HAS BEEN BREAKING COMPACTION-
    "opencode-tps-meter@latest"
    "opencode-wakatime@latest"
    #"@mohak34/opencode-notifier"
    #"@upstash/context7-opencode"
   # "@tarquinen/opencode-dcp@latest" # config: generated ~/.config/opencode/dcp.jsonc (dcp.nix)
    # "@nandoblanco/opencode-local-search@latest"
    "@nandoblanco/opencode-local-memory@latest"
    # "@nandoblanco/opencode-local-backup@latest"
    # "opencode-models-discovery@latest" # only the llama-server provider uses it now
    "@machineonamission/opencode-resume@latest" # resume interrupted turns from the composer; source: github.com/machineonamission/opencode-resume-plugin
    "opencode-todolist@latest"
  ]
  # llama-swap/live discovery, provider registration and catalog metadata all
  # come from the published npm package now: it auto-creates the provider from
  # `servers.<id>` below, maps caps/limits from the server's `meta.llamaswap`
  # block (NixOS-side source: modules/llm/llama-swap/helpers.nix `metaFor`),
  # and its read-audio hook transcodes media Reads for audio-capable models.
  ++ [
    {
      package = "@machine-squared/llama-claw@latest";
      # opencode's process has no ffmpeg on PATH under NixOS; the read-audio
      # hook needs an absolute store path (llama-claw src/read-audio.ts).
      options = {
        matchPackage = "@machine-squared/llama-claw";
        servers = {
          llama-claw = {
            baseURL =
              if flavor == "desktop" then "http://localhost:9930/v1" else "https://llama-swap.melhome.me/v1";
            apiKey = "{file:${secrets}/llama-swap-key}";
          };
        
        };
      }
      // lib.optionalAttrs (ffmpeg != null) {
        ffmpeg = "${ffmpeg}/bin/ffmpeg";
      };
    }
  ];

  # Extra instruction files, on top of the AGENTS.md files OpenCode finds itself

  instructions = [
    "AGENTS.md"
    "MACHINE-SQUARED.md"
    # "${home}/.config/opencode/M2-GIT-GITHUB.md"
  ];

  compaction = {
    auto = true;
    buffer = "10%";
    # tested: this fires additional requests in the background to generate summaries. they do share the cache, but it would work better with multislot/parallel generation. turning off until slots > 1.
    background = false; 
  };

  experimental = {
    portable_shell_scanner = true;
  };

  mcp.servers = {
    ha-mcp = {
      type = "remote";
      url = secret "ha-mcp-url";
    };
  };
   
 
  # Everything here is shared between machines EXCEPT the two path-based
  # references at the bottom (desktop checkouts the tablet doesn't have).
  # Repository references are cloned+cached by OpenCode itself, on each
  # machine, into ~/.local/share/opencode/repos — same list, same result.
  references = {
    opencode-v2 = {
      repository = "anomalyco/opencode";
      branch = "dev";
      description = "OpenCode V2 source code. Check @opencode skill before checking here.";
    };
    nixpkgs = {
      repository = "NixOS/nixpkgs";
      branch = "nixos-unstable";
      description = "Nixpkgs package definitions and NixOS unstable channel. Use for package lookups, nixos options, and system configuration.";
    };
    home-manager = {
      repository = "nix-community/home-manager";
      branch = "master";
      description = "Home Manager module docs and examples. Use for HM module definitions, options, and config patterns.";
    };
    nix = {
      repository = "NixOS/nix";
      branch = "master";
      description = "Nix package manager source. Use for understanding Nix internals, language (Nix), and evaluation behavior.";
    };
    nh = {
      repository = "nix-community/nh";
      branch = "master";
      description = "Enhanced NixOS CLI helper.";
    };
    llama-swap = {
      repository = "mostlygeek/llama-swap";
      branch = "main";
      description = "Run multiple generative AI models on your machine and hot-swap between them on demand. llama-swap works with any OpenAI and Anthropic API compatible server and is used by thousands of people to power their local AI workflows.";
    };
    llama-cpp = {
      repository = "ggml-org/llama.cpp";
      branch = "master";
      description = "LLM inference in C/C++";
    };
    rama = {
      path = "~/Projects/rama";
      description = "Fork of llama.cpp made by Ruby (ruriww) with optimizations for Qwen3.8-Flash-Next and other large MoE based LLMs for consumer nvidia GPUs. It is Linux+CUDA only.";
    };
    knowledge-base = {
      path = "~/Projects/your knowledge base";
      description = "Legacy LLM-maintained 'knowledge base' that should mostly be kept in opencode memories now.";
    };
    nixos-config = {
      path = "/home/melody/nixos";
      description = "Local NixOS system configuration.";
    };
    projects = {
      path = "~/Projects";
      description = "Melody's projects folder. Create new projects as subdirectories of this.";
    };
    server-quadlet = {
      path = "~/Projects/quadlet";
      description = "Full podman/quadlet definition for my Fedora CoreOS home server & raspbery pi voice satellite";
    };
    home-assistant-server = {
      path = "~/Projects/home-assistant-server/";
      description = "LLM-managed documentation for the live home assistant instance.";
    };
    m2-git-github = {
      path = "${home}/.config/opencode/M2-GIT-GITHUB.md";
      description = "Docs for the way git/github auth is set up for the agent.";
    };
  };
}
