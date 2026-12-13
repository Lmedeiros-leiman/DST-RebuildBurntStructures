-- Rebuild cost rules. Run from the mod root: lua5.1 test/test_plan.lua

local root = arg[0]:match("^(.*)/test/test_plan%.lua$") or "."
local Plan = dofile(root .. "/scripts/rebuildburnt/plan.lua")

local failed, passed = 0, 0
local function eq(name, got, want)
    if got == want then
        passed = passed + 1
    else
        failed = failed + 1
        io.stderr:write(("FAIL %s: got %s, want %s\n"):format(name, tostring(got), tostring(want)))
    end
end

local function I(t, n) return { type = t, amount = n } end

local function show(plan)
    if plan == nil then
        return "nil"
    end
    local parts = {}
    for _, v in ipairs(plan) do
        parts[#parts + 1] = v.amount .. " " .. v.type
    end
    return table.concat(parts, ", ")
end

-- Vanilla and Uncompromising Mode recipes at 50%.
local cases = {
    { "researchlab3", { I("livinglog", 3), I("purplegem", 1), I("nightmarefuel", 7) }, "2 livinglog, 4 nightmarefuel" },
    { "magician_chest", { I("silk", 1), I("boards", 4), I("nightmarefuel", 9) }, "2 boards, 5 nightmarefuel" },
    { "researchlab2", { I("boards", 4), I("cutstone", 2), I("transistor", 2) }, "2 boards, 1 cutstone, 1 transistor" },
    { "researchlab", { I("goldnugget", 1), I("log", 4), I("rocks", 4) }, "2 log, 1 rocks" },
    { "cookpot", { I("cutstone", 3), I("charcoal", 6), I("twigs", 6) }, "1 cutstone, 3 charcoal, 3 twigs" },
    { "treasurechest", { I("boards", 3) }, "1 boards" },
    { "pighouse", { I("boards", 4), I("cutstone", 3), I("pigskin", 4) }, "2 boards, 1 cutstone, 2 pigskin" },
    { "homesign", { I("boards", 1) }, "1 boards" },
    { "tent", { I("silk", 6), I("twigs", 4), I("rope", 3) }, "3 silk, 2 twigs, 1 rope" },
    { "rabbithouse", { I("boards", 4), I("carrot", 10), I("manrabbit_tail", 4) }, "2 boards, 5 carrot, 2 manrabbit_tail" },
    { "winona_catapult", { I("sewing_tape", 1), I("twigs", 3), I("rocks", 15) }, "1 twigs, 3 rocks" },
    { "winona_spotlight", { I("sewing_tape", 1), I("goldnugget", 2), I("lightbulb", 1) }, "1 goldnugget" },
    { "skullchest_child", { I("fossil_piece", 2), I("nightmarefuel", 4), I("boards", 3) }, "1 fossil_piece, 2 nightmarefuel, 1 boards" },
    { "mushroom_light2", { I("shroom_skin", 1), I("fertilizer", 1), I("boards", 1) }, "1 boards" },
}
for _, c in ipairs(cases) do
    eq(c[1], show(Plan.plan(c[2], 0.5, nil, c[1])), c[3])
end

-- Burnable rounds down (at least 1), bulk pays a quarter (at least 1),
-- valuable and unknown items round up, and nothing costs more than vanilla's
-- hammer-and-recraft (25% comes back).
eq("3 boards at 75%", Plan.cost("boards", 3, 0.75), 2)
eq("4 boards at 100% is vanilla's net", Plan.cost("boards", 4, 1), 3)
eq("1 log: vanilla gives it back", Plan.cost("log", 1, 0.25), 0)
eq("living log is valuable", Plan.cost("livinglog", 3, 0.5), 2)
eq("nightmare fuel isn't free", Plan.cost("nightmarefuel", 7, 0.5), 4)
eq("gold isn't free", Plan.cost("goldnugget", 4, 0.5), 2)
eq("bulk pays a quarter", Plan.cost("rocks", 15, 0.5), 3)
eq("bulk at least 1", Plan.cost("cutstone", 3, 0.5), 1)
eq("single bulk comes back", Plan.cost("rocks", 1, 0.5), 0)
eq("rare rounds up", Plan.cost("gears", 3, 0.5), 2)
eq("rare capped at vanilla's net", Plan.cost("purplegem", 5, 1), 3)
eq("single rare comes back", Plan.cost("purplegem", 1, 0.5), 0)
eq("unknown mod item is valuable", Plan.cost("some_mod_item", 3, 0.5), 2)
eq("other refund share", Plan.cost("boards", 4, 1, 0.5), 2)

-- Repeated ingredients are added up before pricing, but the vanilla cap is
-- rounded per entry, as hammering refunds each entry on its own.
eq("merged", show(Plan.plan({ I("boards", 2), I("boards", 2), I("rope", 2) }, 0.5)), "2 boards, 1 rope")
eq("merged, each entry refunded", show(Plan.plan({ I("boards", 1), I("boards", 1), I("rope", 2) }, 0.5)), "1 rope")

-- Everything free: 1 of the first burnable, else the first bulk, never a
-- valuable part that hammering gives back.
eq("burnable preferred", show(Plan.plan({ I("purplegem", 1), I("log", 1) }, 0.5)), "1 log")
eq("bulk next", show(Plan.plan({ I("purplegem", 1), I("rocks", 1) }, 0.5)), "1 rocks")
local none, why = Plan.plan({ I("shroom_skin", 1), I("fertilizer", 1) }, 0.5)
eq("only valuable left: no plan", none, nil)
eq("only valuable left: reason", why, "free")

-- Exceptions replace the recipe.
eq("mushlight", show(Plan.plan({ I("shroom_skin", 1), I("fertilizer", 1) }, 0.5, nil, "mushroom_light")), "1 poop")
eq("exception has no source", Plan.plan({}, 0.5, nil, "mushroom_light")[1].source, nil)

-- More slots than the menu has: no plan.
local five, why5 = Plan.plan({ I("log", 4), I("boards", 4), I("gears", 2), I("purplegem", 2), I("bluegem", 2) }, 0.5)
eq("five kinds", five, nil)
eq("five kinds: reason", why5, "slots")
eq("five kinds, one free", show(Plan.plan({ I("log", 4), I("boards", 4), I("gears", 2), I("purplegem", 2), I("rocks", 1) }, 0.5)), "2 log, 2 boards, 1 gears, 1 purplegem")

-- Repair on top of the uses left: 10% of the maximum, 1 to 15.
eq("tent", Plan.repair_uses(15), 2)
eq("small", Plan.repair_uses(5), 1)
eq("salt lick", Plan.repair_uses(240), 15)

-- Recipe choice: placed structures only, first valid name per product.
local recipes = {
    b_chest = { product = "treasurechest", placer = "p" },
    a_chest = { product = "treasurechest", placer = "p" },
    axe = { product = "axe" },
    z_lab = { product = "researchlab", placer = "p" },
    bad = { product = "pighouse", placer = "p" },
}
local picked = Plan.pick_recipes(recipes, function(name) return name ~= "bad" end)
eq("first name wins", picked.treasurechest, recipes.a_chest)
eq("items skipped", picked.axe, nil)
eq("invalid skipped", picked.pighouse, nil)
local effigy = { resurrectionstatue = { placer = "p", character_ingredients = { { type = "decrease_health", amount = 40 } } } }
eq("stat-cost recipe skipped", Plan.pick_recipes(effigy, function() return true end).resurrectionstatue, nil)
eq("product defaults to name", Plan.pick_recipes({ cookpot = { placer = "p" } }, function() return true end).cookpot ~= nil, true)

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
