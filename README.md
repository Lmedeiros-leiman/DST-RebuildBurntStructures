# Rebuild Burnt Structures

A Don't Starve Together mod. Burnt structures can be rebuilt instead of hammered down.

- **Rebuild.** A burnt structure that has a recipe opens the same "add materials" window as Pearl's house and the collapsed chest. Fill the slots, press Rebuild, and a new structure appears in the same spot with the same rotation. Players can chip in, and materials already added survive a restart. Hammering the remains gives them back.
- **Cost.** Burnable ingredients at a discount (rounded down, at least 1), one of each rare ingredient, and stone and metal for free. At 50%:

  | Structure | Rebuild cost |
  |---|---|
  | Shadow Manipulator | 1 living log, 1 purple gem |
  | Alchemy Engine | 2 boards, 1 electrical doodad |
  | Science Machine | 2 log |
  | Crock Pot | 3 charcoal, 3 twigs |
  | Chest | 1 board |
  | Ice Box | 1 gears |

- **Spilled items smolder for a fixed time.** Items that fall out of a burning container start smoldering exactly as in vanilla, but once they start smoking they take a fixed time (30 seconds by default) to burst into flames, instead of a few seconds, whatever the fire around them. Enough to pick them up or wet them. Pickup and the Ice Flingomatic stop the smolder as usual; in rain it goes out instead of igniting.

What comes back is a structure as if just built: chest contents were already on the ground, and sign text, cooking progress and similar state start over. A skin comes back only if the player who finishes the rebuild owns it.

## Options

| Option | Values | Default |
|---|---|---|
| Rebuild burnt structures | on, off | on |
| Burnable parts cost | 25%, 50%, 75%, 100% | 50% |
| Spilled item smolder time | off, 15, 30, 60 s | 30 s |

All clients need the mod: the rebuild window reads its slots on the client.

## Compatibility

- Structures added by other mods are rebuildable when they have a recipe with a placer. Their ingredients count as rare (1 each) unless they are on the mod's lists.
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
- `lua5.1 test/test_plan.lua`: cost rules.
- License: MIT.
