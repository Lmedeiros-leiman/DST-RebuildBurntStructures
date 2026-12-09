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

The idea: fire destroyed what burns, so the player replaces that at a discount, plus the rare part that made the structure special. Plain stone and metal survived the fire and cost nothing.

Each normal ingredient falls into one of three groups:

| Group | Which | Cost |
|---|---|---|
| Burnable | the ingredient's prefab has a `burnable` component | `floor(amount × percent)`, at least 1 |
| Common | not burnable, and on the mod's common list | free |
| Rare | not burnable, not common | 1 |

- `percent` is the "Burnable parts cost" option (default 50%).
- **Burnable** is checked on the server, once per ingredient prefab: spawn it, read `components.burnable`, remove it, cache the answer. That also classifies ingredients from other mods with no upkeep.
- **Common list:** `rocks`, `flint`, `cutstone`, `nitre`, `goldnugget`, `marble`, `moonrocknugget`, `saltrock`, `nightmarefuel`. Kept as one table in the mod.
- Character ingredients (health, sanity, the rest of `CHARACTER_INGREDIENT`) and tech ingredients are skipped.
- The grouping and the arithmetic are a pure function of the recipe, the burnable answers and the percent, tested outside the game (see Testing).

Examples with 50% (recipes from `recipes.lua:382-582`):

| Structure | Recipe | Rebuild cost |
|---|---|---|
| Shadow Manipulator | 3 living log, 1 purple gem, 7 nightmare fuel | 1 living log, 1 purple gem |
| Alchemy Engine | 4 boards, 2 cut stone, 2 electrical doodad | 2 boards, 1 electrical doodad |
| Science Machine | 1 gold, 4 log, 4 rocks | 2 log |
| Crock Pot | 3 cut stone, 6 charcoal, 6 twigs | 3 charcoal, 3 twigs |
| Chest | 3 boards | 1 board |
| Pig House | 4 boards, 3 cut stone, 4 pig skin | 2 boards, 2 pig skin |
| Ice Box | 2 gold, 1 gears, 1 cut stone | 1 gears |
| Tent | 6 silk, 4 twigs, 3 rope | 1 silk, 2 twigs, 1 rope |

Silk doesn't burn in DST, so it lands in Rare.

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

## Feature 2: Slow smolder for spilled items

When a container burns, `DefaultBurntStructureFn` drops its contents next to the fire. In vanilla they catch within seconds, before anyone can react. This feature doesn't make them fireproof; it makes them smolder much longer, so players have time to pick them up, wet them or move them.

### How vanilla smolders an item

- Nearby fire adds heat through `Propagator:AddHeat`. When `currentheat` passes `flashpoint`, `DefaultIgniteFn` calls `Burnable:StartWildfire`, and the item starts smoldering (`propagator.lua:137-165`, `standardcomponents.lua:6-10`).
- Smolder time is the item's own `propagator.flashpoint` (`burnable.lua:279-282`). Items use `MakeSmallPropagator`, so that is 5-10 (`standardcomponents.lua:204`).
- Every 2 s (`SMOLDER_TICK_TIME`) the remaining time drops by `2 × heatmod`, where `heatmod` is 1 to 2.2 depending on heat within 12 units. At 0 the item ignites (`burnable.lua:212-246`). So a spilled item next to a burning chest smolders for about 2.5-10 s.
- Picking a smoldering item up stops the smolder (`inventoryitem.lua:436-438`). Rain slows or reverses it (`burnable.lua:224-232`).

### What the mod does

- Wrap `Container:DropEverything` (`container.lua:182-205`) on the server. When the container's entity has the `burnt` tag (set at `standardcomponents.lua:53`, before the drop at `:81`) or is burning, note the items before calling the original. For every item that ended up out of the container and has a `propagator`:
  - remember its original `flashpoint`;
  - raise `flashpoint` to the "Spilled item smolder time" option (default 30), if that is higher.
- One number does both jobs: the item needs more heat before it starts smoldering, and once it smolders it takes `flashpoint / heatmod` seconds to ignite. At 30 that is 30 s in normal heat and about 14 s next to a large fire.
- The item looks and behaves like any smoldering item: smoke, pick it up to stop it, wet it, Ice Flingomatic. No new rule for players to learn.
- **Restore the original flashpoint** on pickup (`onputininventory`) or ignition (`onignite`). Never restore it while the item is smoldering: `SmolderUpdate` stops the smolder when time remaining exceeds `flashpoint × 1.1` (`burnable.lua:240-244`), so lowering it mid-smolder would silently put it out. If neither event happens within a few minutes, restore it at the next moment it isn't smoldering.
- `flashpoint` isn't saved, so a server restart puts every item back to vanilla. That's acceptable.
- Nested containers dropped by the same call are covered, because `DropEverything` recurses through the wrapped method.
- Uncompromising Mode's winter propagator still feeds heat through the vanilla `AddHeat`, which compares against `flashpoint`.
- **To check during implementation:** the treasure chest's "collapsed" path (`treasurechest.lua:202-230`) drops through a different function. If it bypasses `DropEverything`, wrap that path too.

## Options (server)

| Option | Values | Default |
|---|---|---|
| Rebuild burnt structures | on, off | on |
| Burnable parts cost | 25%, 50%, 75%, 100% (rounded down, at least 1) | 50% |
| Require knowing the recipe | yes, no | yes |
| Spilled item smolder time | off, 15, 30, 60 seconds | 30 |

## Strings

English and Brazilian Portuguese, picked from the client's language. Action name, the "no materials" line, option names and descriptions.

## CPU and network

- Nothing runs per tick. The action filter on the client is a tag check plus one table lookup (recipes indexed by product once at load).
- Fire grace: one timer per spilled item, only when a container burns.
- No new net vars.

## Testing

- **Outside the game (Lua 5.1, `test/`):** grouping and cost (the example table above as cases, character ingredients skipped, the "at least 1" floor, 25% and 100%), and recipe choice with several recipes for one product.
- **In game, local dedicated server, Forest + Caves:**
  - burn and rebuild: chest, cook pot, science machine, pig house, drying rack, a sign, a wall section; check position, rotation, skin, and that the new one works;
  - rebuild with missing ingredients: nothing changes;
  - "Require recipe" on: a player who doesn't know the recipe sees no action;
  - burn a full chest: spilled items survive the first seconds near the fire, then burn normally if still there;
  - the collapsed-chest path;
  - with Uncompromising Mode on.

## Release

Own public repo `Lmedeiros-leiman/DST-RebuildBurntStructures`, uploaded to the Workshop by the owner. A server that runs it lists the Workshop id in its own config; the mod knows nothing about any server.
