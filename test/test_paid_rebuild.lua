-- Run from the mod root with lua5.1 test/test_paid_rebuild.lua.
package.path = "scripts/?.lua;" .. package.path
GLOBAL = _G
TheNet = { GetIsServer = function() return true end }
function GetModConfigData() end
function AddPrefabPostInit() end
function AddPrefabPostInitAny() end
function AddComponentAction() end

local player = {}
local builder = { inst = player }
function AddComponentPostInit(name, fn)
    assert(name == "constructionbuilder")
    fn(builder)
end

local target = { components = {}, burnt = true }
function target:HasTag(tag)
    return tag == "rebuildconstructionsite" or (tag == "burnt" and self.burnt)
end
function target:RemoveTag() self.burnt = false end
function target:AddTag() self.burnt = true end
function target:IsValid() return not self.removed end

local site = { enabled = true }
target.components.constructionsite = site
function site:IsComplete() return self.paid end
function site:IsEnabled() return self.enabled end
function site:HasBuilder() return self.busy end
function site:OnConstruct(doer, items)
    assert(doer == player and #items == 0 and target.burnt)
    assert(self.enabled and not self.busy and self.paid)
    target.removed = true
end
function builder:StartConstruction(inst)
    assert(not inst.burnt)
    return false, "normal path"
end

dofile("modmain.lua")
local function normal()
    local ok, reason = builder:StartConstruction(target)
    assert(not ok and reason == "normal path" and target.burnt)
end
normal()
site.paid, site.busy = true, true
normal()
site.busy, site.enabled = false, false
normal()
site.enabled = true
assert(builder:StartConstruction(target) and target.removed)
print("Paid rebuild and normal construction paths passed")
