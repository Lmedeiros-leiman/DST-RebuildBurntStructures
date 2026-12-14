local G = GLOBAL
local rawget = G.rawget -- not in the mod environment (mods.lua builds it)
local Plan = G.require("rebuildburnt/plan")

local REBUILD = GetModConfigData("rebuild") ~= false
local PERCENT = GetModConfigData("cost_percent") or 0.5
-- Spilled-item smolder (bottom of this file) is switched off: dead code, kept
-- on purpose. Decision 2026-12-13: while its timer runs, vanilla's
-- SmolderUpdate keeps scanning nearby entities every 2 seconds per item
-- (burnable.lua), so a mass spill of ~100 items is ~50 scans a second on the
-- server's CPU-bound main thread (ARM under Box64). It stays off until a real
-- mass-burn benchmark on that server shows the cost is acceptable. To turn it
-- back on: set SMOLDER_ENABLED to true and restore the "smolder_time" option
-- in modinfo.lua.
local SMOLDER_ENABLED = false
local SMOLDER_TIME = SMOLDER_ENABLED and (GetModConfigData("smolder_time") or 30) or 0

local REBUILD_CONTAINER = "construction_rebuild_container"

--------------------------------------------------------------------------
-- Materials saved on a burnt structure that can no longer be rebuilt (the
-- option was turned off, or a newer version or another option dropped its
-- plan) are dropped on load, as hammering would, instead of being lost.
--------------------------------------------------------------------------

local function DropSavedMaterials(inst, materials)
    local x, y, z = inst.Transform:GetWorldPosition()
    for prefab, amount in pairs(materials) do
        local name = prefab:match("[^/]*$")
        local num = G.Prefabs[name] ~= nil and amount or 0
        while num > 0 do
            local loot = G.SpawnPrefab(name)
            if loot == nil then
                break
            end
            if loot.components.stackable ~= nil then
                loot.components.stackable:SetStackSize(math.min(num, loot.components.stackable.maxsize))
                num = num - loot.components.stackable:StackSize()
            else
                num = num - 1
            end
            if loot.components.inventoryitem ~= nil then
                loot.components.inventoryitem:DoDropPhysics(x, y, z, true)
            else
                loot.Transform:SetPosition(x, y, z)
            end
        end
    end
end

local function DropSavedMaterialsOnLoad(inst)
    local OnLoad = inst.OnLoad
    inst.OnLoad = function(inst, data, ...)
        if OnLoad ~= nil then
            OnLoad(inst, data, ...)
        end
        if data ~= nil and data.rbs_materials ~= nil then
            DropSavedMaterials(inst, data.rbs_materials)
        end
    end
end

--------------------------------------------------------------------------
-- Rebuild burnt structures through the vanilla construction menu
--------------------------------------------------------------------------

if not REBUILD and G.TheNet:GetIsServer() then
    AddPrefabPostInitAny(function(inst)
        if inst:HasTag("structure") and inst.components.burnable ~= nil then
            DropSavedMaterialsOnLoad(inst)
        end
    end)
end

if REBUILD then
    -- prefab -> true for every structure that got a rebuild plan.
    local REBUILDABLE = {}
    local plans_built = false

    -- Built once both sides know every recipe, including other mods'.
    -- Server and client run the same code on the same recipes and the same
    -- (server) option, so they write the same CONSTRUCTION_PLANS.
    local function BuildPlans()
        if plans_built then
            return
        end
        plans_built = true
        local picked = Plan.pick_recipes(G.AllRecipes, G.IsRecipeValid)
        for product, rec in pairs(picked) do
            if G.CONSTRUCTION_PLANS[product] == nil then
                local plan, why = Plan.plan(rec.ingredients or {}, PERCENT, G.TUNING.BURNT_HAMMER_LOOT_PERCENT, product)
                if plan ~= nil then
                    local ings = {}
                    for i, v in ipairs(plan) do
                        local ing = G.Ingredient(v.type, v.amount)
                        if v.source ~= nil then
                            ing.atlas = v.source.atlas
                            ing.image = v.source.image
                        end
                        ings[i] = ing
                    end
                    G.CONSTRUCTION_PLANS[product] = ings
                    REBUILDABLE[product] = true
                elseif why == "slots" then
                    print("[Rebuild Burnt Structures] " .. product .. ": more than "
                        .. Plan.MAX_SLOTS .. " ingredients to pay, not rebuildable")
                end
            end
        end
    end
    AddPrefabPostInit("world", BuildPlans)

    -- Vanilla hides construction on burnt entities (componentactions.lua,
    -- the "constructionsite" SCENE action). Offer it for ours.
    AddComponentAction("SCENE", "constructionsite", function(inst, doer, actions, right)
        if inst:HasTag("burnt") and inst:HasTag("rebuildconstructionsite") then
            local site = inst.replica.constructionsite
            if site ~= nil and site:IsEnabled() then
                local controller = doer.components.playercontroller
                local stop = not (controller ~= nil and controller.isclientcontrollerattached)
                    and site:IsBuilder(doer)
                table.insert(actions, stop and G.ACTIONS.STOPCONSTRUCTION or G.ACTIONS.CONSTRUCT)
            end
        end
    end)

    if G.TheNet:GetIsServer() then
        -- Vanilla refuses to start construction on a burnt target
        -- (ConstructionBuilder:StartConstruction). Lift that for ours only;
        -- the tag is back before the frame ends, so clients never see it go.
        AddComponentPostInit("constructionbuilder", function(self)
            local StartConstruction = self.StartConstruction
            function self:StartConstruction(target)
                if target ~= nil and target:HasTag("rebuildconstructionsite") and target:HasTag("burnt") then
                    -- A cheaper plan can already be paid for after loading.
                    -- Finish with the player who clicked, since the vanilla
                    -- menu requires a new item and build hooks use the builder.
                    local site = target.components.constructionsite
                    if site ~= nil and site:IsEnabled() and not site:HasBuilder() and site:IsComplete() then
                        site:OnConstruct(self.inst, {})
                        return not target:IsValid()
                    end
                    target:RemoveTag("burnt")
                    local ok, reason = StartConstruction(self, target)
                    target:AddTag("burnt")
                    return ok, reason
                end
                return StartConstruction(self, target)
            end
        end)

        local replacing = false

        -- Every hook goes to the new structure and to TheWorld, so a listener
        -- can watch one prefab or everything without knowing this mod.
        local function Announce(event, data)
            data.new:PushEvent(event, data)
            G.TheWorld:PushEvent(event, data)
        end

        -- Gives back what was added. A material whose prefab no longer
        -- exists (a mod was removed or changed) is skipped: SpawnPrefab
        -- would return nil and DropAllMaterials would crash on it.
        local function DropMaterials(inst)
            local site = inst.components.constructionsite
            if site == nil then
                return
            end
            for prefab in pairs(site.materials) do
                -- SpawnPrefab drops a legacy path ("dir/name") the same way.
                if G.Prefabs[prefab:match("[^/]*$")] == nil then
                    site.materials[prefab] = nil
                end
            end
            site:DropAllMaterials()
        end

        local function OnConstructed(inst, doer)
            local site = inst.components.constructionsite
            -- Hammered remains that are still on their way out (the Winona
            -- spotlight and catapult drop their loot, then erode for a second)
            -- must not also come back rebuilt.
            if not site:IsEnabled() or inst.persists == false or not inst:IsValid() then
                return
            end
            if not site:IsComplete() then
                if inst.SoundEmitter ~= nil then
                    inst.SoundEmitter:PlaySound("dontstarve/wilson/pickup_wood")
                end
                return
            end
            local x, y, z = inst.Transform:GetWorldPosition()
            local new = G.SpawnPrefab(inst.prefab, inst.skinname, nil, doer ~= nil and doer.userid or nil)
            if new == nil then
                return
            end
            new.Transform:SetPosition(x, y, z)
            new.Transform:SetRotation(inst.Transform:GetRotation())
            new:PushEvent("onbuilt", { builder = doer, pos = G.Vector3(x, y, z) })
            -- Builder:DoBuild does both; some prefabs place themselves in OnBuiltFn.
            new:OnBuilt(doer)
            -- Uses left when it caught fire, plus a small repair, so burning
            -- a worn tent or salt lick is no cheap refill.
            local uses = new.components.finiteuses
            local old_uses = inst._rbs_uses
                or (inst.components.finiteuses ~= nil and inst.components.finiteuses:GetUses() or nil)
            if uses ~= nil and old_uses ~= nil then
                uses:SetUses(math.min(uses.total, old_uses + Plan.repair_uses(uses.total)))
            end
            -- An upgrade's item (the upgraded chest's Enlightened Shard) is
            -- the structure's fixed loot; vanilla gives it back on hammering.
            local loot = inst.components.lootdropper
            local upgrade = inst.components.upgradeable
            if loot ~= nil and loot.loot ~= nil and upgrade ~= nil and upgrade.numupgrades > 0 then
                for _, prefab in ipairs(loot.loot) do
                    loot:SpawnLootPrefab(prefab)
                end
            end
            -- Consume the plan, give back the rest: materials saved under an
            -- older plan (other option, older version) can be off-plan or
            -- over it, and vanilla's OnLoad keeps them.
            for _, v in ipairs(G.CONSTRUCTION_PLANS[inst.prefab] or {}) do
                site:RemoveMaterial(v.type, v.amount)
            end
            DropMaterials(inst)
            -- Open hook: anyone may listen, nobody has to. `old` is still valid here.
            Announce("rebuildburnt_rebuilt", { old = inst, new = new, doer = doer })
            inst:Remove()
        end

        -- The hammer's finish callback removes the structure before
        -- "workfinished" is pushed (workable.lua), so give materials back
        -- inside the callback.
        local function WrapWorkFinish(inst)
            local workable = inst.components.workable
            if workable == nil then
                return
            end
            local onfinish = workable.onfinish
            workable:SetOnFinishCallback(function(inst, worker)
                -- Close the menu first: some prefabs stay in the world for a
                -- moment after hammering, and a rebuild finished then would
                -- pay out twice (loot and a new structure).
                local site = inst.components.constructionsite
                if site ~= nil then
                    site:Disable()
                end
                DropMaterials(inst)
                if onfinish ~= nil then
                    onfinish(inst, worker)
                end
            end)
        end

        local function SetUpSite(inst)
            if inst._rbs_site then
                return inst.components.constructionsite
            end
            inst._rbs_site = true
            local site = inst:AddComponent("constructionsite")
            site:SetConstructionPrefab(REBUILD_CONTAINER)
            site:SetOnConstructedFn(OnConstructed)
            inst:AddTag("rebuildconstructionsite")
            WrapWorkFinish(inst)
            inst:ListenForEvent("ondeconstructstructure", DropMaterials)
            return site
        end

        -- A client builds an entity's replicas only once, from the tags it
        -- sees when the entity first arrives (entityreplica.lua,
        -- ReplicateEntity). So a structure that burns while players can see
        -- it is replaced by a copy made from its own save record, and the
        -- copy gets the component in the frame it is spawned.
        -- DefaultBurntStructureFn removes any constructionsite
        -- (standardcomponents.lua), so the component goes on only after the
        -- copy has finished loading as burnt.
        local function Replace(inst)
            if not inst:IsValid() or not inst:HasTag("burnt")
                or inst._rbs_site or inst.persists == false then
                return
            end
            local record = inst:GetSaveRecord()
            replacing = true
            local new = G.SpawnSaveRecord(record)
            replacing = false
            if new == nil then
                return
            end
            if not new:HasTag("burnt") then
                new:Remove()
                return
            end
            SetUpSite(new)
            new.Transform:SetRotation(inst.Transform:GetRotation())
            -- Open hook: lets a mod that holds a reference, or kept state on
            -- the burnt structure, move it to the copy. `old` is still valid.
            Announce("rebuildburnt_replaced", { old = inst, new = new })
            inst:Remove()
        end

        -- DefaultBurntStructureFn pushes "burntup" when a structure burns,
        -- and again while a burnt one loads (its prefab re-runs onburnt).
        -- Loading is handled by the OnLoad wrapper below.
        local function OnBurntUp(inst)
            if not (G.POPULATING or replacing) then
                inst:DoTaskInTime(0, Replace)
            end
        end

        AddPrefabPostInitAny(function(inst)
            if not (inst:HasTag("structure") and inst.components.burnable ~= nil) then
                return
            end
            if not REBUILDABLE[inst.prefab] then
                DropSavedMaterialsOnLoad(inst)
                return
            end
            inst:ListenForEvent("burntup", OnBurntUp)
            if inst.components.finiteuses ~= nil then
                -- Some prefabs zero their uses once burnt (saltlick.lua).
                inst:ListenForEvent("onignite", function(inst)
                    inst._rbs_uses = inst.components.finiteuses:GetUses()
                end)
            end

            -- Materials already added are saved with the structure, not the
            -- component: the component isn't part of the prefab, and
            -- DefaultBurntStructureFn would drop them if it were loaded.
            local OnSave = inst.OnSave
            inst.OnSave = function(inst, data)
                local refs = OnSave ~= nil and OnSave(inst, data) or nil
                local site = inst._rbs_site and inst.components.constructionsite or nil
                local saved = site ~= nil and site:OnSave() or nil
                if saved ~= nil then
                    data.rbs_materials = saved.materials
                end
                -- Also while burning: the prefab saves that as burnt.
                if inst:HasTag("burnt") or (inst.components.burnable ~= nil and inst.components.burnable:IsBurning()) then
                    data.rbs_uses = inst._rbs_uses
                end
                return refs
            end

            local OnLoad = inst.OnLoad
            inst.OnLoad = function(inst, data, ...)
                if OnLoad ~= nil then
                    OnLoad(inst, data, ...)
                end
                if inst:HasTag("burnt") then
                    if data ~= nil and data.rbs_uses ~= nil then
                        inst._rbs_uses = data.rbs_uses
                    end
                    local site = SetUpSite(inst)
                    if data ~= nil and data.rbs_materials ~= nil then
                        site:OnLoad({ materials = data.rbs_materials })
                    end
                end
            end
        end)
    end
end

--------------------------------------------------------------------------
-- Items spilled by a burning container smolder for a fixed time
--------------------------------------------------------------------------
-- Catching works as in vanilla: heat from the fire makes a spilled item
-- start smoldering at its own flashpoint. Only the smolder itself changes:
-- it lasts SMOLDER_TIME seconds, whatever the heat around it, instead of
-- the item's flashpoint (5-10) shortened by nearby fire (burnable.lua,
-- SmolderUpdate). Pickup, Ice Flingomatic or anything else that calls
-- StopSmoldering still saves the item.

if SMOLDER_TIME > 0 and G.TheNet:GetIsServer() then
    local WATCH_TIME = 300 -- how long a spilled item stays watched
    -- Larger than any vanilla smolder clock: SmolderUpdate neither ignites
    -- the item nor stops the smolder while this mod's timer runs.
    local HOLD = 1e9

    local function EndHold(item)
        if item._rbs_flashpoint ~= nil and item.components.propagator ~= nil then
            local prop = item.components.propagator
            prop.flashpoint = item._rbs_flashpoint
            -- The heat cap may have been computed from the held value.
            prop:CalculateHeatCap()
        end
        item._rbs_flashpoint = nil
        if item._rbs_timer ~= nil then
            item._rbs_timer:Cancel()
            item._rbs_timer = nil
        end
    end

    local function OnSmolderDone(item)
        item._rbs_timer = nil
        local burnable = item.components.burnable
        if burnable == nil or not burnable:IsSmoldering() then
            EndHold(item)
            return
        end
        -- Rain puts a vanilla smolder out; keep that.
        local rained = G.TheWorld.state.israining and item.components.rainimmunity == nil
        burnable:StopSmoldering() -- restores the flashpoint first (below)
        if not rained then
            burnable:Ignite()
        end
    end

    local function Unwatch(item)
        local burnable = item.components.burnable
        if burnable ~= nil and burnable:IsSmoldering() then
            -- Let the smolder finish first; look again shortly.
            if item._rbs_unwatch == nil then
                item._rbs_unwatch = item:DoTaskInTime(10, function()
                    item._rbs_unwatch = nil
                    Unwatch(item)
                end)
            end
            return
        end
        EndHold(item)
        if item._rbs_unwatch ~= nil then
            item._rbs_unwatch:Cancel()
            item._rbs_unwatch = nil
        end
        if burnable ~= nil then
            burnable.StartWildfire = item._rbs_StartWildfire
            burnable.StopSmoldering = item._rbs_StopSmoldering
        end
        item._rbs_watched = nil
        item:RemoveEventCallback("onputininventory", Unwatch)
    end

    local function Watch(item)
        local burnable = item.components.burnable
        if burnable == nil or item.components.propagator == nil or item._rbs_watched then
            return
        end
        item._rbs_watched = true

        -- Keep whatever sits on the instance (another mod's wrapper), so
        -- Unwatch can put it back; nil falls back to the class method.
        item._rbs_StartWildfire = rawget(burnable, "StartWildfire")
        item._rbs_StopSmoldering = rawget(burnable, "StopSmoldering")
        local StartWildfire = burnable.StartWildfire
        local StopSmoldering = burnable.StopSmoldering

        burnable.StartWildfire = function(self, ...)
            local was = self:IsSmoldering()
            StartWildfire(self, ...)
            if not was and self:IsSmoldering() and item._rbs_timer == nil then
                local prop = item.components.propagator
                item._rbs_flashpoint = prop.flashpoint
                prop.flashpoint = HOLD
                self.smoldertimeremaining = HOLD
                item._rbs_timer = item:DoTaskInTime(SMOLDER_TIME, OnSmolderDone)
            end
        end

        burnable.StopSmoldering = function(self, ...)
            -- StopSpreading inside uses the flashpoint to reset heat.
            EndHold(item)
            return StopSmoldering(self, ...)
        end

        item:ListenForEvent("onputininventory", Unwatch)
        item._rbs_unwatch = item:DoTaskInTime(WATCH_TIME, function()
            item._rbs_unwatch = nil
            Unwatch(item)
        end)
    end

    local function IsOnFire(container)
        local inst = container.inst
        return inst:HasTag("burnt")
            or (inst.components.burnable ~= nil and inst.components.burnable:IsBurning())
    end

    -- Every way a burning container spills goes through one of these two:
    -- DropEverything and DropEverythingUpToMaxStacks drop slot by slot, and
    -- overstacked slots (upgraded chests) split their excess into new stacks.
    AddComponentPostInit("container", function(self)
        local DropItemBySlot = self.DropItemBySlot
        function self:DropItemBySlot(...)
            local item = DropItemBySlot(self, ...)
            if item ~= nil and IsOnFire(self) then
                Watch(item)
            end
            return item
        end

        local DropOverstackedExcess = self.DropOverstackedExcess
        function self:DropOverstackedExcess(item)
            local stackable = item.components.stackable
            if stackable == nil or not IsOnFire(self) then
                return DropOverstackedExcess(self, item)
            end
            local split = {}
            local own = rawget(stackable, "Get")
            local Get = stackable.Get
            stackable.Get = function(s, n)
                local part = Get(s, n)
                if part ~= item then
                    split[#split + 1] = part
                end
                return part
            end
            DropOverstackedExcess(self, item)
            stackable.Get = own -- nil puts the class method back
            for _, part in ipairs(split) do
                Watch(part)
            end
        end
    end)
end
