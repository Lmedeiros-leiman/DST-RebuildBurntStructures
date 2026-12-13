-- Rebuild cost rules. Pure Lua: no game globals, so tests run outside the game.

local M = {}

-- Ingredient groups. Fixed lists, because a client can't spawn an item to ask
-- about it, and server and client must build the same plans. Anything not
-- listed (including other mods' items) is priced like VALUABLE.

-- Ordinary materials a fire destroys: half, rounded down.
M.BURNABLE = {
    log = true, boards = true, twigs = true, cutgrass = true, rope = true,
    papyrus = true, charcoal = true, pigskin = true, beefalowool = true,
    cutreeds = true, manrabbit_tail = true, petals = true, petals_evil = true,
    palmcone_scale = true, driftwood_log = true,
}

-- Cheap bulk materials: a quarter, rounded down.
M.BULK = {
    rocks = true, flint = true, nitre = true, cutstone = true,
}

-- Valuable materials: half, rounded up. Listed for documentation and tests;
-- unlisted items get the same price.
M.VALUABLE = {
    nightmarefuel = true, livinglog = true, goldnugget = true, marble = true,
    moonrocknugget = true, saltrock = true,
}

-- Structures whose recipe leaves nothing sensible to charge: every ingredient
-- comes back from hammering and none is cheap. product -> list of { type, amount }.
M.EXCEPTIONS = {
    mushroom_light = { { type = "poop", amount = 1 } },
}

-- The construction menu has 4 slots.
M.MAX_SLOTS = 4

-- Share of each ingredient vanilla gives back when burnt remains are hammered
-- (TUNING.BURNT_HAMMER_LOOT_PERCENT, rounded up in lootdropper.lua).
M.BURNT_REFUND = 0.25

-- What vanilla's hammer-and-recraft costs for one recipe entry: the amount
-- minus the refund, rounded up per entry as lootdropper.lua does.
function M.vanilla_net(amount, refund)
    return amount - math.ceil(amount * (refund or M.BURNT_REFUND) - 1e-9)
end

-- Amount to pay for one recipe ingredient. Never more than hammering the
-- remains and crafting a new one costs in vanilla (`cap`, by default that of
-- a single entry of `amount`).
function M.cost(prefab, amount, percent, refund, cap)
    local n
    if M.BURNABLE[prefab] then
        n = math.max(1, math.floor(amount * percent + 1e-9))
    elseif M.BULK[prefab] then
        n = math.max(1, math.floor(amount * percent * 0.5 + 1e-9))
    else
        n = math.max(1, math.ceil(amount * percent - 1e-9))
    end
    return math.min(n, cap or M.vanilla_net(amount, refund))
end

-- ingredients: the recipe's normal ingredients, a list of { type, amount }.
-- product: the structure's prefab, for M.EXCEPTIONS.
-- Returns a list of { type, amount, source } in recipe order (source is the
-- recipe's ingredient, for its icon; nil for an exception), or nil and a
-- reason ("free" or "slots") when there is no plan. Repeated ingredients are
-- added up before pricing; the vanilla cap is the sum of each entry's own. When every ingredient comes out free, the plan
-- charges 1 of the first burnable ingredient, else the first bulk one, so a
-- rebuild costs something without charging a valuable part vanilla gives back.
function M.plan(ingredients, percent, refund, product)
    local exception = product ~= nil and M.EXCEPTIONS[product] or nil
    if exception ~= nil then
        local out = {}
        for i, v in ipairs(exception) do
            out[i] = { type = v.type, amount = v.amount }
        end
        return out
    end
    local merged, index = {}, {}
    for _, ing in ipairs(ingredients) do
        local i = index[ing.type]
        if i ~= nil then
            merged[i].amount = merged[i].amount + ing.amount
            merged[i].cap = merged[i].cap + M.vanilla_net(ing.amount, refund)
        else
            merged[#merged + 1] = {
                type = ing.type, amount = ing.amount, source = ing,
                cap = M.vanilla_net(ing.amount, refund),
            }
            index[ing.type] = #merged
        end
    end
    local out = {}
    for _, m in ipairs(merged) do
        local n = M.cost(m.type, m.amount, percent, refund, m.cap)
        if n > 0 then
            out[#out + 1] = { type = m.type, amount = n, source = m.source }
        end
    end
    if #out == 0 then
        local pick
        for _, m in ipairs(merged) do
            if M.BURNABLE[m.type] then
                pick = m
                break
            elseif pick == nil and M.BULK[m.type] then
                pick = m
            end
        end
        if pick == nil then
            return nil, "free"
        end
        out[1] = { type = pick.type, amount = 1, source = pick.source }
    end
    if #out > M.MAX_SLOTS then
        return nil, "slots"
    end
    return out
end

-- Uses a rebuilt structure gets back on top of what it had when it caught
-- fire: 10% of its maximum, rounded up, between 1 and 15.
function M.repair_uses(total)
    return math.min(15, math.max(1, math.ceil(total * 0.1 - 1e-9)))
end

-- recipes: name -> recipe (needs .product, .placer, .ingredients; optional
-- .character_ingredients).
-- is_valid(name): whether the recipe is usable in this game.
-- Returns product -> recipe for placed structures. With several recipes for
-- one product, the first valid one in name order wins, so every machine picks
-- the same. Recipes that cost health, sanity or another stat are skipped: a
-- rebuild can't charge that, and some such structures (the Meat Effigy) link
-- to whoever finishes them, which would skip the stat cost entirely.
function M.pick_recipes(recipes, is_valid)
    local names = {}
    for name in pairs(recipes) do
        names[#names + 1] = name
    end
    table.sort(names)
    local picked = {}
    for _, name in ipairs(names) do
        local rec = recipes[name]
        local product = rec.product or name
        if rec.placer ~= nil and picked[product] == nil and is_valid(name)
            and next(rec.character_ingredients or {}) == nil then
            picked[product] = rec
        end
    end
    return picked
end

return M
