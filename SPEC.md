# Rebuild Burnt Structures: spec

**What:** a Don't Starve Together mod. Players rebuild a burnt structure from its remains, through the same "add materials" menu as Pearl's house and the collapsed chest, for part of the recipe's cost. Items that fall out of a burning container smolder much longer before they catch.

**Status:** draft for review, 2026-12-09. Nothing built.

**Name:** "Rebuild Burnt Structures". No Workshop item found under that name (search on 2026-12-09).

**License:** MIT.

**Side:** all clients (`all_clients_require_mod = true`). The rebuild menu reads its slots from `CONSTRUCTION_PLANS` on the client, and the client has to know which structures carry the construction component.

**Reference:** the game scripts in `data/databundles/scripts.zip`. Line numbers below are from client build 765779. No code from other mods.

## How a burnt structure works in vanilla

- A burnt structure is the same prefab with the `burnt` tag. `DefaultBurntStructureFn` (`standardcomponents.lua:52-110`) sets `burnable.canlight = false`, plays the `burnt` animation and sets `workable` to 1 hit. It then removes the working components (`container`, after `DropEverything`; `stewer`, `dryingrack`, `prototyper`, `sleepingbag`, `harvestable` and so on).
- The save stores `burnt = true`, and on load the prefab calls `onburnt` again (for example `treasurechest.lua:86-93`).
- Hammering it gives back reduced loot, sometimes charcoal (`lootdropper.lua:252-253`, `:418-438`).

Those components can't be put back on the same entity with their state intact. So a rebuild **replaces** the burnt entity with a freshly spawned one.

## Feature 1: Rebuild

### The vanilla machinery it reuses

- **The menu.** `constructionsite` with the `construction_rebuild_container` widget: a 4-slot window where players drop materials and press the button (`containers.lua:491-540`, `prefabs/bundle.lua:676`). The collapsed chest uses exactly this (`prefabs/collapsedchest.lua:136-158`).
- **The text.** The `rebuildconstructionsite` tag makes the hover and the button say "Rebuild" (`actions.lua:4421`, `:4496`, `:4510`; `strings.lua:819`). Vanilla already translates it.
- **The animation.** `ACTIONS.CONSTRUCT` runs the player's `startconstruct`, `constructing` and `construct_pst` states (`stategraphs/SGwilson.lua`), the same hammering as Pearl's house.
- **Partial progress.** `ConstructionSite:OnSave`/`OnLoad` keep the materials already added, so several players can chip in and a restart loses nothing (`components/constructionsite.lua:222-247`).
- **The cost.** The slots come from `CONSTRUCTION_PLANS[prefab]` (`recipes.lua:1520`), read on server and client alike (`components/constructionsite.lua:135-144`, `components/constructionbuilderuidata.lua:33-38`). So the cost is fixed per prefab, the same for every chest.

### Which structures

At load, on server and client, the mod walks `AllRecipes` and picks every prefab that:

- is the `product` of a valid recipe (`recipe.lua:98`, `IsRecipeValid` at `:219`); with several recipes for one product, the first valid one in name order wins;
- has no `CONSTRUCTION_PLANS` entry already (so the collapsed chest, Pearl's house and the rest keep their own);
- has 1 to 4 ingredients after the cost rule below (the menu has 4 slots); a plan that would need more, or ends up empty, is skipped.

For each picked prefab it writes `CONSTRUCTION_PLANS[prefab]` on both sides. Only burnt structures get the `constructionsite` component; an unburnt structure carries just an event listener and two wrapped save functions.

Prefabs without a recipe (world-generated pig houses, spider dens, ruins) never get the component. Burnt plants and trees aren't structures.

### Turning it on

Three engine facts shape this:

- A client builds an entity's replicas once, from the tags it sees when the entity first arrives (`entityreplica.lua`, `ReplicateEntity`). A component added later to an entity players already see has no replica on their side, so no menu.
- `DefaultBurntStructureFn` removes any `constructionsite` (`standardcomponents.lua:116-119`), after pushing `burntup` (`:58`).
- Vanilla refuses construction on anything tagged `burnt`: the SCENE action (`componentactions.lua:273-290`) and `ConstructionBuilder:StartConstruction` (`components/constructionbuilder.lua:53`).

So:

- **Live burn.** On `burntup`, one tick later, the burnt structure is replaced by a copy spawned from its own save record (`SpawnSaveRecord`), which loads as burnt exactly like a saved world does. The copy gets the component in the frame it is spawned, then the original is removed. Rotation is copied.
- **Load.** A wrapper on the prefab's `OnLoad` adds the component after the prefab has re-run `onburnt`. Structures that burnt before the mod was installed qualify too.
- **Materials already added** are saved by a wrapper on the prefab's `OnSave` (`rbs_materials`) and fed back to the component on load, not saved by the component itself, which `DefaultBurntStructureFn` would drop on load.
- **Action.** The mod adds its own SCENE action for `constructionsite` that offers CONSTRUCT on burnt structures tagged `rebuildconstructionsite`, and wraps `StartConstruction` to lift the burnt check for those only (the tag is removed and put back within the call).
- Anyone can rebuild. No recipe knowledge or prototyper is required.

### Cost

Fire destroyed what burns, so the player replaces that at a discount, plus the rare part that made the structure special. Stone and metal survived and cost nothing.

| Group | Which | Cost |
|---|---|---|
| Burnable | on the mod's burnable list | `floor(amount × percent)`, at least 1 |
| Common | on the mod's common list | free |
| Rare | everything else | 1 |

- `percent` is the "Burnable parts cost" option (default 50%). Mod options are the server's on every client, so both sides build the same plans.
- **Burnable list:** `log`, `boards`, `twigs`, `cutgrass`, `rope`, `papyrus`, `charcoal`, `pigskin`, `livinglog`, `beefalowool`, `cutreeds`, `manrabbit_tail`, `petals`, `petals_evil`, `palmcone_scale`, `driftwood_log`. A fixed list, because a client can't spawn a test item to ask whether it burns. Ingredients from other mods count as Rare.
- **Common list:** `rocks`, `flint`, `cutstone`, `nitre`, `goldnugget`, `marble`, `moonrocknugget`, `saltrock`, `nightmarefuel`.
- Character ingredients (health, sanity, the rest of `CHARACTER_INGREDIENT`) and tech ingredients are skipped.
- The grouping and the arithmetic are a pure function, tested outside the game (see Testing). The burnable list is checked against the game's prefabs once during implementation.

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

Silk doesn't burn in DST, so it is Rare.

### When the last material goes in

`SetOnConstructedFn`: once `IsComplete()`,

1. Record position, rotation (`Transform:GetRotation()`) and `skinname`.
2. Spawn the new structure with `SpawnPrefab(prefab, skinname, nil, doer.userid)`, so the skin comes back only when the rebuilder owns it, as in vanilla building. Set position and rotation.
3. Push `onbuilt { builder = doer, pos = pos }` on the new one (`builder.lua:825`): placement animation, and other mods see a build.
4. Remove the burnt structure. Its construction materials are consumed with it.

Before completion, each added batch plays a wood sound.

If the burnt structure is hammered before completion, `DropAllMaterials` (`components/constructionsite.lua:169`) gives back what was added.

### What is lost

- Container contents: already on the ground when it burnt.
- Internal state: sign text, cooking progress, a pig house's pig, an upgraded chest's size. The new structure starts as if just built.

### Hooks for other mods

No dependency in either direction. The mod pushes two server-side events, on the new structure and on `TheWorld`, with `old` still valid:

- `rebuildburnt_replaced { old, new }`: a just-burnt structure was swapped for its burnt copy.
- `rebuildburnt_rebuilt { old, new, doer }`: a rebuild finished.

What other mods do with them (carry state over, refund, ignore) is their business.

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
| Spilled item smolder time | off, 15, 30, 60 seconds | 30 |

## Strings

English and Brazilian Portuguese, picked from the client's language: option names and descriptions. The "Rebuild" action and button text come from vanilla, already translated.

## CPU and network

- Nothing runs per tick. Plans are built once at load.
- Slow smolder: work only when a container burns.
- **Network:** only burnt structures carry the component (one bool plus the vanilla `constructionsite_classified` helper entity each). Unburnt structures cost nothing on the wire.

## Testing

- **Outside the game (Lua 5.1, `test/`):** grouping and cost (the example table above as cases, character ingredients skipped, the "at least 1" floor, 25% and 100%, more than 4 ingredients skipped), and recipe choice with several recipes for one product.
- **In game, local dedicated server, Forest + Caves:**
  - a player sees "Rebuild" on a structure that burnt while they watched, and on one that was already burnt when they joined;
  - burn and rebuild: chest, cook pot, science machine, pig house, drying rack, a sign, a wall section; check the menu slots, the animation, position, rotation, skin, and that the new structure works;
  - two players add materials in turns; restart the server halfway; hammer a half-rebuilt structure and get the materials back;
  - collapsed chest and Pearl's house still use their own plans;
  - burn a full chest: spilled items smolder for about 30 s near the fire, and stop when picked up;
  - the collapsed-chest drop path;
  - with Uncompromising Mode on.

## Release

Own public repo `Lmedeiros-leiman/DST-RebuildBurntStructures`, uploaded to the Workshop by the owner. A server that runs it lists the Workshop id in its own config; the mod knows nothing about any server.
