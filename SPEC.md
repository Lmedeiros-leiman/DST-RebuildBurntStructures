# Rebuild Burnt Structures: spec

**What:** a Don't Starve Together mod. Players rebuild a burnt structure from its remains, through the same "add materials" menu as Pearl's house and the collapsed chest, for part of the recipe's cost. A second feature, a fixed smolder time for items spilled by a burning container, is implemented but switched off (see Feature 2).

**Status:** built, 0.2.0. Tested on a headless dedicated server; not yet with a game client.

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

Prefabs without a recipe (spider dens, ruins) never get the component. World-generated pig houses are the same `pighouse` prefab as built ones, so they are rebuildable. Burnt plants and trees aren't structures.

Not covered: `table_winters_feast` applies its burnt state in `OnLoadPostPass` (`table_winters_feast.lua:313-322`), which neither the copy nor the `OnLoad` wrapper sees, and `mighty_gym` saves no burnt flag, so its copy loads unburnt and is discarded. Both stay vanilla.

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

Rebuilding is cheaper than vanilla's hammer-and-recraft, but never free: every group pays a share.

| Group | Which | Cost |
|---|---|---|
| Burnable | on the mod's burnable list | `floor(amount × percent)`, at least 1 |
| Bulk | on the mod's bulk list | `floor(amount × percent × 0.5)`, at least 1 |
| Valuable | everything else (the valuable list documents the common ones) | `ceil(amount × percent)`, at least 1 |

- **Cap:** no ingredient costs more than an estimate of vanilla's hammer-and-craft: `amount − ceil(amount × TUNING.BURNT_HAMMER_LOOT_PERCENT)` per recipe entry (0.25; `lootdropper.lua:143-147`). It is an estimate from the recipe: real hammer loot also scales with remaining uses, takes apart ingredients marked `deconstruct` (the Mushlight's fertilizer), and some prefabs drop custom loot. Those differences make a real hammer-and-craft cost more, not less, so the estimate errs cheap. Without the cap, 1-of ingredients and the 75% option would cost more than vanilla for many structures.
- **Merge:** repeated ingredients in one recipe are added up before pricing.
- **Floor:** when every ingredient comes out free, the plan charges 1 of the first burnable ingredient, else the first bulk one. A sign costs 1 board where vanilla's hammer-and-craft is free. A valuable part that hammering gives back is never charged this way: a recipe of only such parts gets no plan (no vanilla or Uncompromising Mode burnable structure is in that case) unless it is in `EXCEPTIONS`.
- **Exceptions:** `plan.lua`'s `EXCEPTIONS` replaces the recipe for a few structures. Mushlight: 1 manure (its single shroom skin and fertilizer are both capped to 0, so nothing else would be charged).
- A plan that needs more than 4 slots is skipped and logged on world load.
- `percent` is the "Rebuild cost" option (25, 35, 50 or 75%; default 50%). Mod options are the server's on every client, so both sides build the same plans.
- **Burnable list:** `log`, `boards`, `twigs`, `cutgrass`, `rope`, `papyrus`, `charcoal`, `pigskin`, `beefalowool`, `cutreeds`, `manrabbit_tail`, `petals`, `petals_evil`, `palmcone_scale`, `driftwood_log`. A fixed list, because a client can't spawn a test item to ask whether it burns. Living logs are Valuable, not Burnable. Ingredients from other mods count as Valuable.
- **Bulk list:** `rocks`, `flint`, `nitre`, `cutstone`.
- **Valuable list:** `nightmarefuel`, `livinglog`, `goldnugget`, `marble`, `moonrocknugget`, `saltrock`.
- Recipes with character ingredients (health, sanity, the rest of `CHARACTER_INGREDIENT`) get no plan. A rebuild can't charge a stat, and the Meat Effigy links to whoever finishes it in `onbuilt` without its attune cost (`resurrectionstatue.lua:97-113`), so a rebuild would hand out a resurrection without the health penalty. Tech ingredients aren't part of `recipe.ingredients` and are ignored.
- The grouping and the arithmetic are a pure function, tested outside the game (see Testing). The burnable list is checked against the game's prefabs once during implementation.

Examples with 50% (recipes from `recipes.lua:382-582`):

| Structure | Recipe | Rebuild cost |
|---|---|---|
| Shadow Manipulator | 3 living log, 1 purple gem, 7 nightmare fuel | 2 living log, 4 nightmare fuel |
| Magician's Chest | 1 silk, 4 boards, 9 nightmare fuel | 2 boards, 5 nightmare fuel |
| Alchemy Engine | 4 boards, 2 cut stone, 2 electrical doodad | 2 boards, 1 cut stone, 1 electrical doodad |
| Science Machine | 1 gold, 4 log, 4 rocks | 2 log, 1 rocks |
| Crock Pot | 3 cut stone, 6 charcoal, 6 twigs | 1 cut stone, 3 charcoal, 3 twigs |
| Chest | 3 boards | 1 board |
| Pig House | 4 boards, 3 cut stone, 4 pig skin | 2 boards, 1 cut stone, 2 pig skin |
| Winona's Catapult | 1 trusty tape, 3 twigs, 15 rocks | 1 twigs, 3 rocks |
| Tent | 6 silk, 4 twigs, 3 rope | 3 silk, 2 twigs, 1 rope |
| Rabbit Hutch | 4 boards, 10 carrot, 4 bunny puff | 2 boards, 5 carrot, 2 bunny puff |
| Sign | 1 board | 1 board |

Silk doesn't burn in DST, so it is Valuable.

### When the last material goes in

`SetOnConstructedFn`: once `IsComplete()`,

1. Record position, rotation (`Transform:GetRotation()`) and `skinname`.
2. Spawn the new structure with `SpawnPrefab(prefab, skinname, nil, doer.userid)`, so the skin comes back only when the rebuilder owns it, as in vanilla building. Set position and rotation.
3. Push `onbuilt { builder = doer, pos = pos }` on the new one (`builder.lua:825`): placement animation, and other mods see a build.
4. **Uses:** if the new structure has `finiteuses` (tent, siesta lean-to, salt lick), set its uses to what the old one had when it caught fire plus `ceil(10% × max)`, between 1 and 15, capped at the max. The uses are recorded on `onignite`, because some prefabs zero them once burnt (`saltlick.lua:99-103`), and saved as `rbs_uses`. Otherwise burning a worn tent and rebuilding it would be the cheapest refill.
5. **Upgrades:** if the old structure has `upgradeable.numupgrades > 0`, spawn its `lootdropper.loot` (the upgraded chest's Enlightened Shard, `treasurechest.lua:335-337`), as vanilla's hammer would. The new structure is not upgraded.
6. Consume the plan's materials and drop any left over (materials saved under an older plan or option), then remove the burnt structure.

Before completion, each added batch plays a wood sound.

If the burnt structure is hammered before completion, `DropAllMaterials` (`components/constructionsite.lua:169`) gives back what was added.

### What is lost

- Container contents: already on the ground when it burnt.
- Internal state: sign text, cooking progress, a pig house's pig, an upgraded chest's size (its shard drops). The new structure starts as if just built, except for uses.

### Hooks for other mods

No dependency in either direction. The mod pushes two server-side events, on the new structure and on `TheWorld`, with `old` still valid:

- `rebuildburnt_replaced { old, new }`: a just-burnt structure was swapped for its burnt copy.
- `rebuildburnt_rebuilt { old, new, doer }`: a rebuild finished.

What other mods do with them (carry state over, refund, ignore) is their business.

## Feature 2: Fixed smolder time for spilled items (switched off)

**Status:** implemented in `modmain.lua` but switched off (`SMOLDER_ENABLED = false`, no option in `modinfo.lua`). Decision 2026-12-13: while the mod's timer holds a smolder, vanilla's `SmolderUpdate` keeps running its `FindEntities` heat scan every 2 seconds per item (`burnable.lua:212-246`), so a mass spill of ~100 items is ~50 scans a second on the target server's CPU-bound main thread (ARM under Box64). It stays off until a mass-burn benchmark on that server says otherwise. The design below is kept for that day.

When a container burns, `DefaultBurntStructureFn` drops its contents next to the fire. In vanilla they catch within seconds, before anyone can react. This feature makes no item fireproof and doesn't change when an item catches. It only makes the smolder last a fixed time, so players have time to pick items up, wet them or move them.

### How vanilla smolders an item

- Nearby fire adds heat through `Propagator:AddHeat`. When `currentheat` passes `flashpoint`, `DefaultIgniteFn` calls `Burnable:StartWildfire`, and the item starts smoldering (`propagator.lua:137-165`, `standardcomponents.lua:6-10`).
- Smolder time is the item's own `propagator.flashpoint` (`burnable.lua:279-282`). Items use `MakeSmallPropagator`, so that is 5-10 (`standardcomponents.lua:204`).
- Every 2 s (`SMOLDER_TICK_TIME`) the remaining time drops by `2 × heatmod`, where `heatmod` is 1 to 2.2 depending on heat within 12 units. At 0 the item ignites (`burnable.lua:212-246`). So a spilled item next to a burning chest smolders for about 2.5-10 s.
- `SmolderUpdate` also stops the smolder when the time remaining exceeds `flashpoint × 1.1` (`burnable.lua:240-244`).
- Picking a smoldering item up stops the smolder (`inventoryitem.lua:436-438`). Rain slows or reverses it (`burnable.lua:224-232`).

### What the mod does

- Every item a burning container spills (the container is `burnt` or burning) is **watched** for 5 minutes. The drops come through `Container:DropItemBySlot` and, for overstacked slots, the split-off stacks of `Container:DropOverstackedExcess` (`container.lua:120-142`, `:228-244`).
- A watched item catches exactly as in vanilla, at its own flashpoint.
- When it starts smoldering, the mod takes over the clock: it parks `flashpoint` and `smoldertimeremaining` at a huge value, so vanilla's `SmolderUpdate` neither ignites it nor puts it out, and starts a timer of "Spilled item smolder time" seconds (default 30), the same whatever the heat around it.
- When the timer runs out and the item is still smoldering, it ignites. If it is raining (and the item has no rain immunity), it stops smoldering instead, as a vanilla smolder would in rain.
- Anything that calls `StopSmoldering` (pickup, Ice Flingomatic, `Ignite`) first restores the item's own flashpoint, then runs vanilla, so the heat reset inside `StopSpreading` uses the real value. If the item catches again later while still watched, it gets the full time again.
- After 5 minutes (or on pickup, once not smoldering) the item is unwatched: its `StartWildfire` and `StopSmoldering` go back to what they were, including another mod's wrapper.
- Nothing is saved: a server restart leaves every item vanilla.
- Uncompromising Mode wraps `StartWildfire` on each burnable; the mod wraps that wrapper and puts it back.

## Options (server)

| Option | Values | Default |
|---|---|---|
| Rebuild burnt structures | on, off | on |
| Rebuild cost | 25%, 35%, 50%, 75% (see Cost) | 50% |

## Strings

English and Brazilian Portuguese, picked from the client's language: option names and descriptions. The "Rebuild" action and button text come from vanilla, already translated.

## CPU and network

- Nothing runs per tick. Plans are built once at load.
- Slow smolder (switched off): work only when a container burns, plus vanilla's per-item scan every 2 s while each held smolder lasts.
- **Network:** only burnt structures carry the component (one bool plus the vanilla `constructionsite_classified` helper entity each). Unburnt structures cost nothing on the wire.

## Testing

- **Outside the game (Lua 5.1, `test/`):** grouping and cost (the example table above as cases, rounding per group, the vanilla cap per entry, the 1-item floor, exceptions, more than 4 ingredients skipped), the uses repair, and recipe choice (several recipes for one product, stat-cost recipes skipped).
- **In game, local dedicated server, Forest + Caves:**
  - a player sees "Rebuild" on a structure that burnt while they watched, and on one that was already burnt when they joined;
  - burn and rebuild: chest, cook pot, science machine, pig house, drying rack, a sign, a wall section; check the menu slots, the animation, position, rotation, skin, and that the new structure works;
  - a tent with 5 uses left burns and comes back with 7; an upgraded chest drops its shard when rebuilt;
  - two players add materials in turns; restart the server halfway; hammer a half-rebuilt structure and get the materials back;
  - collapsed chest and Pearl's house still use their own plans;
  - one player hammers a burnt Winona spotlight or catapult while another finishes rebuilding it: only one of the two happens;
  - turn the option off with a half-rebuilt structure: its materials drop on load;
  - the collapsed-chest drop path;
  - with Uncompromising Mode on.

## Release

Own public repo `Lmedeiros-leiman/DST-RebuildBurntStructures`, uploaded to the Workshop by the owner. A server that runs it lists the Workshop id in its own config; the mod knows nothing about any server.
