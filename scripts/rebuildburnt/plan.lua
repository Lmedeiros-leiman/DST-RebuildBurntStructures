-- Rebuild cost rules. Pure Lua: no game globals, so tests run outside the game.

local M = {}

-- Ingredients a fire destroys. Fixed, because a client can't spawn an item to
-- ask whether it burns, and server and client must build the same plans.
M.BURNABLE = {
    log = true, boards = true, twigs = true, cutgrass = true, rope = true,
    papyrus = true, charcoal = true, pigskin = true, livinglog = true,
    beefalowool = true, cutreeds = true, manrabbit_tail = true, petals = true,
    petals_evil = true, palmcone_scale = true, driftwood_log = true,
}

-- Plain materials that survive a fire: free to rebuild.
M.COMMON = {
    rocks = true, flint = true, cutstone = true, nitre = true, goldnugget = true,
    marble = true, moonrocknugget = true, saltrock = true, nightmarefuel = true,
}

-- The construction menu has 4 slots.
M.MAX_SLOTS = 4

-- Amount to pay for one recipe ingredient.
function M.cost(prefab, amount, percent)
    if M.COMMON[prefab] then
        return 0
    elseif M.BURNABLE[prefab] then
        return math.max(1, math.floor(amount * percent + 1e-9))
    end
    return 1
end

-- ingredients: the recipe's normal ingredients, a list of { type, amount }.
-- Returns a list of { type, amount, source } in recipe order (source is the
-- recipe's ingredient, for its icon), or nil when nothing is left to pay or
-- the plan needs more slots than the menu has.
function M.plan(ingredients, percent)
    local out, index = {}, {}
    for _, ing in ipairs(ingredients) do
        local n = M.cost(ing.type, ing.amount, percent)
        if n > 0 then
            local i = index[ing.type]
            if i ~= nil then
                out[i].amount = out[i].amount + n
            else
                out[#out + 1] = { type = ing.type, amount = n, source = ing }
                index[ing.type] = #out
            end
        end
    end
    if #out == 0 or #out > M.MAX_SLOTS then
        return nil
    end
    return out
end

-- recipes: name -> recipe (needs .product, .placer, .ingredients).
-- is_valid(name): whether the recipe is usable in this game.
-- Returns product -> recipe for placed structures. With several recipes for
-- one product, the first valid one in name order wins, so every machine picks
-- the same.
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
        if rec.placer ~= nil and picked[product] == nil and is_valid(name) then
            picked[product] = rec
        end
    end
    return picked
end

return M
