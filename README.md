# Rebuild Burnt Structures

A Don't Starve Together mod. Burnt structures can be rebuilt instead of hammered down.

- **Rebuild.** A burnt structure that has a recipe opens the same "add materials" window as Pearl's house and the collapsed chest. Fill the slots, press Rebuild, and a new structure appears in the same spot with the same rotation. Players can chip in, and materials already added survive a restart. Hammering the remains gives them back. If a lower price makes your saved materials enough, select Rebuild once to finish and get any excess back.
- **Cost.** Cheap, never free. A share of each ingredient: ordinary burnable ones (boards, logs, twigs…) rounded down, stone, flint, nitre and cut stone at half that share, and everything else (nightmare fuel, living logs, gold, gems, other mods' items) rounded up; each at least 1. The option is a starting share; rounding and the rules below adjust it. No ingredient costs more than vanilla's way, which is hammering the remains (about 25% comes back) and crafting a new one, so a part hammering gives back in full (a single gold nugget, a single gem) isn't charged. When that leaves nothing to pay, the rebuild costs 1 of the first burnable ingredient, else the first stone-like one, so a sign costs 1 board where vanilla's hammer-and-craft is free. A structure made only of parts hammering gives back gets no rebuild, except the Mushlight, which costs 1 manure. Structures whose recipe costs health or another stat (the Meat Effigy) get no rebuild: hammer them as in vanilla. At 50%:

  | Structure | Recipe | Rebuild cost |
  |---|---|---|
  | Shadow Manipulator | 3 living log, 1 purple gem, 7 nightmare fuel | 2 living log, 4 nightmare fuel |
  | Magician's Chest | 1 silk, 4 boards, 9 nightmare fuel | 2 boards, 5 nightmare fuel |
  | Alchemy Engine | 4 boards, 2 cut stone, 2 electrical doodad | 2 boards, 1 cut stone, 1 electrical doodad |
  | Science Machine | 1 gold, 4 log, 4 rocks | 2 log, 1 rocks |
  | Crock Pot | 3 cut stone, 6 charcoal, 6 twigs | 1 cut stone, 3 charcoal, 3 twigs |
  | Winona's Catapult | 1 trusty tape, 3 twigs, 15 rocks | 1 twigs, 3 rocks |
  | Chest | 3 boards | 1 board |
  | Tent | 6 silk, 4 twigs, 3 rope | 3 silk, 2 twigs, 1 rope |
  | Rabbit Hutch | 4 boards, 10 carrot, 4 bunny puff | 2 boards, 5 carrot, 2 bunny puff |
  | Sign | 1 board | 1 board |

- **Uses carry over.** A tent, siesta lean-to or salt lick comes back with the uses it had when it caught fire, plus 10% of its maximum (1 to 15). Burning a worn one is no cheap refill.
- **Upgrades come back as items.** An upgraded chest drops its Enlightened Shard when rebuilt, as it does in vanilla when hammered, and the new chest is a plain one.
- **Spilled-item smolder: off for now.** The code that makes items spilled from a burning container smolder for a fixed time is in `modmain.lua` but switched off (`SMOLDER_ENABLED`), with no option, until its CPU cost is measured on a busy server. Spilled items burn as in vanilla.

Apart from uses, what comes back is a structure as if just built: chest contents were already on the ground, and sign text, cooking progress and similar state start over. A skin comes back only if the player who finishes the rebuild owns it.

## Options

| Option | Values | Default |
|---|---|---|
| Rebuild burnt structures | on, off | on |
| Rebuild cost | 25%, 35%, 50%, 75% | 50% |

All clients need the mod: the rebuild window reads its slots on the client.

## Compatibility

- Structures added by other mods are rebuildable when they have a recipe with a placer and burn the vanilla way (`DefaultBurntStructureFn`), with the same recipes on server and clients. Their ingredients count as valuable unless they are on the mod's lists. Structures with their own burn or load handling may not offer Rebuild; hammer them as in vanilla.
- Materials already added to a structure that can no longer be rebuilt (the option turned off, or a newer version dropped its plan) drop on the ground when the world loads. Removing the mod entirely loses them: hammer half-rebuilt structures first.
- The Winter's Feast table and the Mighty Gym don't offer Rebuild: their burnt state loads in a way the mod doesn't see. Hammer them as in vanilla.
- Structures that already have a construction plan (collapsed chest, Pearl's house) keep their own.
- A structure whose rebuild would need more than 4 kinds of material is skipped (the window has 4 slots).
- When a structure burns while players are near, the mod replaces it with a copy loaded from its own save data (see `rebuildburnt_replaced` below).

## Hooks for other mods

This mod depends on no other mod, and no mod needs it. It announces what it does as plain server-side events; listen if you care, ignore them otherwise. Each event is pushed on the new structure and on `TheWorld`, with the same data. `old` is still valid while listeners run and is removed right after.

| Event | When | Data |
|---|---|---|
| `rebuildburnt_replaced` | A structure that just burnt is swapped for a burnt copy (so clients get the rebuild menu) | `{ old, new }` |
| `rebuildburnt_rebuilt` | A player finishes rebuilding | `{ old, new, doer }` |

```lua
-- e.g. move your own state from the burnt entity to the one replacing it
AddPrefabPostInit("world", function(world)
    world:ListenForEvent("rebuildburnt_replaced", function(_, data)
        data.new.mystate = data.old.mystate
    end)
end)
```

Rebuild costs live in vanilla's `CONSTRUCTION_PLANS[prefab]`, built when the `world` prefab loads. A prefab that already has a plan is left alone, so another mod can set its own.

## Development

- `SPEC.md`: design, with game-script references.
- `lua5.1 test/test_plan.lua` checks cost rules. `lua5.1 test/test_paid_rebuild.lua` checks fully paid rebuilds.
- Release: bump `version` in `modinfo.lua`, commit, run `tools/pack.sh`, upload `build/rebuild-burnt-structures/` with `tools/upload.py update <id> ...` (the item id is in `workshop.ids`; `preview.png` and `workshop_description.txt` are the Workshop page), then `tools/pack.sh --record live` and commit `releases.txt`. The first upload uses `tools/upload.py create <folder> preview.png <title> workshop_description.txt <note> <tags>...`; write the id it prints into `workshop.ids` and commit it before recording.
- License: MIT.
