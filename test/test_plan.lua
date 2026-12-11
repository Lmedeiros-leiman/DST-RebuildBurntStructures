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

-- Vanilla recipes (recipes.lua) at 50%.
local cases = {
    { "researchlab3", { I("livinglog", 3), I("purplegem", 1), I("nightmarefuel", 7) }, "1 livinglog" },
    { "researchlab2", { I("boards", 4), I("cutstone", 2), I("transistor", 2) }, "2 boards, 1 transistor" },
    { "researchlab", { I("goldnugget", 1), I("log", 4), I("rocks", 4) }, "2 log" },
    { "cookpot", { I("cutstone", 3), I("charcoal", 6), I("twigs", 6) }, "3 charcoal, 3 twigs" },
    { "treasurechest", { I("boards", 3) }, "1 boards" },
    { "pighouse", { I("boards", 4), I("cutstone", 3), I("pigskin", 4) }, "2 boards, 2 pigskin" },
    { "homesign", { I("boards", 1) }, "1 boards" },
    { "tent", { I("silk", 6), I("twigs", 4), I("rope", 3) }, "3 silk, 2 twigs, 1 rope" },
    { "rabbithouse", { I("boards", 4), I("carrot", 10), I("manrabbit_tail", 4) }, "2 boards, 5 carrot, 2 manrabbit_tail" },
}
for _, c in ipairs(cases) do
    eq(c[1], show(Plan.plan(c[2], 0.5)), c[3])
end

-- Burnable rounds down (at least 1), rare rounds up, common is free, and
-- nothing costs more than vanilla's hammer-and-recraft (25% comes back).
eq("3 boards at 75%", Plan.cost("boards", 3, 0.75), 2)
eq("4 boards at 100% is vanilla's net", Plan.cost("boards", 4, 1), 3)
eq("1 log: vanilla gives it back", Plan.cost("log", 1, 0.25), 0)
eq("rare rounds up", Plan.cost("gears", 3, 0.5), 2)
eq("rare capped at vanilla's net", Plan.cost("purplegem", 5, 1), 3)
eq("common is free", Plan.cost("cutstone", 9, 1), 0)
eq("unknown mod item is rare", Plan.cost("some_mod_item", 3, 0.5), 2)
eq("other refund share", Plan.cost("boards", 4, 1, 0.5), 2)

-- Everything free: 1 of the first burnable, else the first rare.
eq("only rare left", show(Plan.plan({ I("purplegem", 1), I("rocks", 2) }, 0.5)), "1 purplegem")
eq("burnable preferred", show(Plan.plan({ I("purplegem", 1), I("log", 1) }, 0.5)), "1 log")

-- Nothing to pay, or more slots than the menu has: no plan.
eq("all common", show(Plan.plan({ I("rocks", 10), I("cutstone", 2) }, 0.5)), "nil")
eq("five kinds", show(Plan.plan({ I("log", 4), I("boards", 4), I("gears", 2), I("purplegem", 2), I("bluegem", 2) }, 0.5)), "nil")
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
eq("product defaults to name", Plan.pick_recipes({ cookpot = { placer = "p" } }, function() return true end).cookpot ~= nil, true)

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
