local G = GLOBAL
local Plan = G.require("rebuildburnt/plan")

local REBUILD = GetModConfigData("rebuild") ~= false
local PERCENT = GetModConfigData("cost_percent") or 0.5
local SMOLDER_TIME = GetModConfigData("smolder_time") or 30

local REBUILD_CONTAINER = "construction_rebuild_container"

--------------------------------------------------------------------------
-- Rebuild burnt structures through the vanilla construction menu
--------------------------------------------------------------------------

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
                local plan = Plan.plan(rec.ingredients or {}, PERCENT)
                if plan ~= nil then
                    local ings = {}
                    for i, v in ipairs(plan) do
                        local ing = G.Ingredient(v.type, v.amount)
                        ing.atlas = v.source.atlas
                        ing.image = v.source.image
                        ings[i] = ing
                    end
                    G.CONSTRUCTION_PLANS[product] = ings
                    REBUILDABLE[product] = true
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

        local function OnConstructed(inst, doer)
            local site = inst.components.constructionsite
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
            -- Open hook: anyone may listen, nobody has to. `old` is still valid here.
            Announce("rebuildburnt_rebuilt", { old = inst, new = new, doer = doer })
            inst:Remove()
        end

        local function DropMaterials(inst)
            local site = inst.components.constructionsite
            if site ~= nil then
                site:DropAllMaterials()
            end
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
            if not (REBUILDABLE[inst.prefab] and inst:HasTag("structure") and inst.components.burnable ~= nil) then
                return
            end
            inst:ListenForEvent("burntup", OnBurntUp)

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
                return refs
            end

            local OnLoad = inst.OnLoad
            inst.OnLoad = function(inst, data, ...)
                if OnLoad ~= nil then
                    OnLoad(inst, data, ...)
                end
                if inst:HasTag("burnt") then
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
-- Items spilled by a burning container smolder longer
--------------------------------------------------------------------------

if SMOLDER_TIME > 0 and G.TheNet:GetIsServer() then
    local RESTORE_CHECK = 10
    local RESTORE_AFTER = 300

    local function Restore(item)
        local orig = item._rbs_flashpoint
        if orig == nil then
            return
        end
        if item._rbs_task ~= nil then
            item._rbs_task:Cancel()
            item._rbs_task = nil
        end
        item._rbs_flashpoint = nil
        item:RemoveEventCallback("onputininventory", Restore)
        item:RemoveEventCallback("onignite", Restore)
        if item.components.propagator ~= nil then
            item.components.propagator.flashpoint = orig
        end
    end

    -- Lowering flashpoint mid-smolder would put the smolder out
    -- (SmolderUpdate stops it when time left > flashpoint * 1.1), so wait.
    local function TryRestore(item)
        item._rbs_task = nil
        if item.components.burnable ~= nil and item.components.burnable:IsSmoldering() then
            item._rbs_task = item:DoTaskInTime(RESTORE_CHECK, TryRestore)
        else
            Restore(item)
        end
    end

    local function Slow(item)
        local prop = item.components.propagator
        if prop == nil or item._rbs_flashpoint ~= nil or prop.flashpoint >= SMOLDER_TIME then
            return
        end
        item._rbs_flashpoint = prop.flashpoint
        prop.flashpoint = SMOLDER_TIME
        item:ListenForEvent("onputininventory", Restore)
        item:ListenForEvent("onignite", Restore)
        item._rbs_task = item:DoTaskInTime(RESTORE_AFTER, TryRestore)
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
                Slow(item)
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
                Slow(part)
            end
        end
    end)
end
