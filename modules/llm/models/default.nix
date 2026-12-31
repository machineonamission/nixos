# The model list as plain data, shared by llama-swap and OpenCode. Not a NixOS
# module: `import ./. { inherit lib; }`.
#
# Returns:
#   groups   { vram = { <id> = spec; }; igpu = ...; cpu = ...; }
#   models   all groups merged
#   profiles profiles.nix with `targets` resolved and a virtual `spec` derived from
#            them (smallest limits, only shared capabilities)
#   port     llama-swap's port
#   compactionHeadroomPct
{ lib }:
let
  # OpenCode compacts at a model's input limit. Without an explicit inputLimit
  # that is ctx minus this share, kept free for the reply.
  compactionHeadroomPct = 5;

  presets = import ./presets.nix { inherit lib; };

  # Tags anyone could work out from the spec, so models.nix never repeats them.
  derivedTags =
    group: s:
    [
      s.kind # coder | title
      group # vram | igpu
    ]
    ++ lib.optional (s.mtp or null != null) "mtp"
    ++ lib.optional s.image "image"
    ++ lib.optional (lib.hasInfix "NanoPlus" (s.quant or "")) "nanoplus";

  groups = lib.mapAttrs (
    group: lib.mapAttrs (_: s: s // { tags = lib.unique (s.tags ++ derivedTags group s); })
  ) (import ./models.nix presets);
  models = lib.mergeAttrsList (lib.attrValues groups);

  # "tag" must be present, "!tag" must be absent
  matches =
    query: s:
    lib.all (
      q: if lib.hasPrefix "!" q then !lib.elem (lib.removePrefix "!" q) s.tags else lib.elem q s.tags
    ) query;

  minOf = f: specs: lib.foldl' lib.min (f (lib.head specs)) (map f specs);

  profile =
    id: p:
    let
      fail = msg: throw "llm/profiles.nix: profile '${id}' ${msg}";
      known = t: if models ? ${t} then t else fail "names unknown model '${t}'";
      matched = lib.optionals (p ? match) (lib.attrNames (lib.filterAttrs (_: matches p.match) models));
      ids = map known (p.prefer or [ ] ++ p.targets or [ ] ++ matched ++ p.fallback or [ ]);
      targets = if ids == [ ] then fail "matches no models" else lib.unique ids;
      specs = map (t: models.${t}) targets;
      # reasoning_effort levels a model accepts (presets.nix `efforts`)
      effortsOf =
        s:
        s.efforts or [
          "low"
          "medium"
          "high"
        ];
      # offered levels: the union over the targets, weakest first
      efforts = lib.filter (e: lib.any (s: lib.elem e (effortsOf s)) specs) [
        "low"
        "medium"
        "high"
        "xhigh"
        "max"
      ];
      # the default must be one the first target accepts, since that is the one
      # cold-started: profiles.nix's choice, else that target's strongest level
      firstEfforts = effortsOf (lib.head specs);
      effort = if p ? effort && lib.elem p.effort firstEfforts then p.effort else lib.last firstEfforts;
      ctx = p.ctx or (minOf (s: s.ctx) specs);
      # smallest target limit, and never more than this selector's own ctx allows
      inputLimit = lib.min (minOf (
        s: s.inputLimit or (s.ctx - s.ctx * compactionHeadroomPct / 100)
      ) specs) (ctx - ctx * compactionHeadroomPct / 100);
    in
    {
      strategy = "warm";
    }
    // removeAttrs p [
      "match"
      "prefer"
      "fallback"
    ]
    // {
      inherit targets;
      spec = {
        kind = "profile";
        inherit (p) name;
        inherit efforts effort;
        inherit ctx inputLimit;
        maxOutput = minOf (s: s.maxOutput) specs;
        reasoningBudget = minOf (s: s.reasoningBudget) specs;
        image = lib.all (s: s.image) specs;
        tools = lib.all (s: s.tools) specs;
        # a selector can only think if every target can
        thinking = lib.all (s: s.thinking or true) specs;
      };
    };

  profiles = lib.mapAttrs profile (import ./profiles.nix);

  # Every id is a model name on the same llama-swap endpoint, so they must be unique.
  ids = lib.concatMap lib.attrNames (lib.attrValues groups) ++ lib.attrNames profiles;
  dupes = lib.unique (lib.filter (id: lib.count (x: x == id) ids > 1) ids);
in
assert lib.assertMsg (
  dupes == [ ]
) "llm: ids used more than once (across groups/profiles): ${toString dupes}";
{
  inherit groups models profiles;
  inherit compactionHeadroomPct;
  port = 9930;
}
