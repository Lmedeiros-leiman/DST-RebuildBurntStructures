# Rebuild Burnt Structures: spec

**What:** a Don't Starve Together mod. A player who knows a structure's recipe can rebuild it from its burnt remains for part of the recipe's cost. Items that fall out of a burning container get a few seconds' protection from fire.

**Status:** draft for review, 2026-12-09. Nothing built.

**Name:** "Rebuild Burnt Structures". No Workshop item found under that name (search on 2026-12-09).

**License:** MIT.

**Side:** all clients (`all_clients_require_mod = true`). A new right-click action needs the mod on the client to show its text and to send the action.

**Reference:** the game scripts in `data/databundles/scripts.zip`. Line numbers below are from client build 765779. No code from other mods.

## How a burnt structure works in vanilla

- A burnt structure is the same prefab with the `burnt` tag. `DefaultBurntStructureFn` (`standardcomponents.lua:52-110`) sets `burnable.canlight = false`, plays the `burnt` animation and sets `workable` to 1 hit. It then removes the working components (`container`, after `DropEverything`; `stewer`, `dryingrack`, `prototyper`, `sleepingbag`, `harvestable` and so on).
- The save stores `burnt = true`, and on load the prefab calls `onburnt` again (for example `treasurechest.lua:86-93`).
- Hammering it gives back reduced loot, sometimes charcoal (`lootdropper.lua:252-253`, `:418-438`).

Those components can't be put back on the same entity with their state intact. So a rebuild **replaces** the burnt entity with a freshly spawned one.

## Feature 1: Rebuild

### Which structures

A target qualifies when all of these hold:

- it has the `burnt` and `structure` tags;
- it has a `workable` component (every burnt structure keeps one, `standardcomponents.lua:68-70`), which is the component the action hangs on;
- a valid recipe exists whose `product` is the target's prefab (`AllRecipes`, `recipe.lua:98`, `IsRecipeValid` at `:219`). With several recipes for one product, the first valid one in name order wins, so client and server pick the same.

Prefabs without a recipe (world-generated pig houses, spider dens, ruins) don't qualify. Burnt plants and trees don't either: they have no `structure` tag.

No server state is needed to decide this, so structures that burnt before the mod was installed qualify too.

### The action

- `REBUILD_BURNT`, a scene action (`AddComponentAction("SCENE", "workable", ...)`) shown on right-click with an empty hand. Text: "Rebuild" / "Reconstruir".
- Shown to players who know the recipe (`builder replica:KnowsRecipe`) when the "Require recipe" option is on, or to everyone when it is off. Prototyper proximity isn't required: the recipe is the knowledge, the remains are the workshop.
- It uses the build animation (`dolongaction`).

### Cost

- For each normal ingredient: `ceil(amount × percent)`, with `percent` from the "Rebuild cost" option. An ingredient that rounds to 0 is skipped.
- Character ingredients (health, sanity, and the rest in `CHARACTER_INGREDIENT`) and tech ingredients are skipped.
- Cost is a pure function of the recipe and the percent, so it is tested outside the game (see Testing).
- Paid from the player's inventory and open backpack, the same places vanilla crafting looks.
- Admins in free-build mode (`builder.freebuildmode`) pay nothing, like vanilla.

### What the server does

1. Recheck everything: target still valid and burnt, player in range, recipe known (if required), ingredients present. Any failure makes the player say a short line ("I don't have the materials." / "Não tenho os materiais.") and changes nothing.
2. Push `rebuildburnt_cost` on the burnt structure with `{ doer, percent, cost }`, where `cost` is a `{ [prefab] = amount }` table. Listeners may add to `cost` (see "For other mods"). Then check the final cost.
3. Consume the ingredients.
4. Record position, rotation (`Transform:GetRotation()`) and `skinname`.
5. Spawn the new structure: `SpawnPrefab(prefab, skinname, nil, doer.userid)`, so the skin is kept only when the rebuilder owns it, like vanilla building. Set position and rotation.
6. Push `rebuildburnt_rebuilt` on the new structure with `{ old = burnt, doer = doer }` while the burnt one still exists, so listeners can copy state.
7. Push `onbuilt { builder = doer, pos = pos }` on the new structure, the event vanilla pushes after building (`builder.lua:825`). That plays the placement animation and lets other mods treat it as a build.
8. Remove the burnt structure.

### What is lost

- Container contents: already on the ground when it burnt. The mod doesn't touch them.
- Internal state: sign text, cooking progress, drying racks, a pig house's pig. The new structure starts as if just built.

### For other mods (no dependency either way)

- `rebuildburnt_cost` on the burnt structure, data `{ doer, percent, cost }`: add ingredients to `cost`. An upgradeable-container mod adds the cost of its upgrades here.
- `rebuildburnt_rebuilt` on the new structure, data `{ old, doer }`: copy state from `old`. An upgradeable-container mod restores its level here.

Both are plain events. This mod doesn't know who listens; listeners don't need this mod installed.

## Feature 2: Fire grace for spilled items

When a container burns, `DefaultBurntStructureFn` drops its contents next to the fire. They often catch fire before anyone can pick them up.

- Wrap `Container:DropEverything` (`container.lua:182-205`) on the server. When the container's entity has the `burnt` tag (set at `standardcomponents.lua:53`, before the drop at `:81`) or is burning, note the items before calling the original, then, for every item that ended up out of the container:
  - add the `fireimmune` tag, unless it already has it;
  - schedule its removal after N seconds ("Fire grace" option).
- `fireimmune` blocks `Burnable:Ignite` (`burnable.lua:354`), smoldering (`:252`) and heat from nearby fire (`propagator.lua:137-138`). Uncompromising Mode's winter propagator still calls the vanilla `AddHeat`.
- The timer ends early if the item is picked up or removed. A tag added by this mod is the only one it removes.
- Nested containers dropped by the same call are covered, because `DropEverything` recurses through the wrapped method.
- **To check during implementation:** the treasure chest's "collapsed" path (`treasurechest.lua:202-230`) drops through a different function. If it bypasses `DropEverything`, wrap that path too.

## Options (server)

| Option | Values | Default |
|---|---|---|
| Rebuild burnt structures | on, off | on |
| Rebuild cost | 0%, 25%, 50%, 75%, 100% of the recipe | 50% |
| Require knowing the recipe | yes, no | yes |
| Fire grace for spilled items | off, 3, 5, 10 seconds | 3 |

## Strings

English and Brazilian Portuguese, picked from the client's language. Action name, the "no materials" line, option names and descriptions.

## CPU and network

- Nothing runs per tick. The action filter on the client is a tag check plus one table lookup (recipes indexed by product once at load).
- Fire grace: one timer per spilled item, only when a container burns.
- No new net vars.

## Testing

- **Outside the game (Lua 5.1, `test/`):** cost rounding and skipping (character ingredients, zero amounts, 0% and 100%), and recipe choice with several recipes for one product.
- **In game, local dedicated server, Forest + Caves:**
  - burn and rebuild: chest, cook pot, science machine, pig house, drying rack, a sign, a wall section; check position, rotation, skin, and that the new one works;
  - rebuild with missing ingredients: nothing changes;
  - "Require recipe" on: a player who doesn't know the recipe sees no action;
  - burn a full chest: spilled items survive the first seconds near the fire, then burn normally if still there;
  - the collapsed-chest path;
  - with Uncompromising Mode on.

## Release

Own public repo `Lmedeiros-leiman/DST-RebuildBurntStructures`, uploaded to the Workshop by the owner. A server that runs it lists the Workshop id in its own config; the mod knows nothing about any server.
