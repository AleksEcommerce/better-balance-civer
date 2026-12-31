-- Standalone regression test, run from the BBC root.
local function event()
    local listeners = {}
    return setmetatable({
        Add = function(f) table.insert(listeners, f) end,
        Remove = function(f)
            for i, v in ipairs(listeners) do
                if v == f then table.remove(listeners, i) return end
            end
        end,
        count = function() return #listeners end
    }, {__call = function(_, ...) for _, f in ipairs(listeners) do f(...) end end})
end
Events = {DiplomacyStatement=event(), LocalPlayerTurnEnd=event()}
LuaEvents = {QDDealPopup_Opened=event(), QDDealPopup_Closed=event(), SkipDiplomaticStatement=event()}
local trace, shutdown = "", nil
function LuaEvents.QD_OnSurpriseSession(id) trace = trace .. "keep" .. id end
function LuaEvents.QD_CloseDealPopupSilently()
    trace = trace .. "close"
    LuaEvents.QDDealPopup_Closed()
end
ContextPtr = {SetShutdown=function(_, f) shutdown = f end}
Game = {GetLocalPlayer=function() return 0 end}
Players = {[1]={IsHuman=function() return false end}, [2]={IsHuman=function() return true end}}
DiplomacyManager = {GetKeyName=function(k) return k end}
local imports = {}
function include(name) table.insert(imports, name) end
function LateInitialize() Events.DiplomacyStatement.Add(OnDiplomacyStatement) end
function OnShutdown() trace = trace .. "exit" end
function OnDiplomacyStatement(_, _, s) trace = trace .. "base" .. s.SessionID end
dofile("UI/BBC_DiplomacyActionView.lua")
assert(table.concat(imports,",") == "diplomacyactionview_MPH.lua,diplomacyactionview_CQUI.lua")
LateInitialize()
LateInitialize()
assert(Events.DiplomacyStatement.count() == 1 and LuaEvents.QDDealPopup_Opened.count() == 1)
local function check(from, to, kind, id, expected)
    trace = ""
    Events.DiplomacyStatement(from,to,{StatementType=kind,SessionID=id})
    assert(trace == expected, id .. " got " .. trace)
end
local deal = "MAKE_DEAL"
check(0,1,deal,1,"base1")
LuaEvents.SkipDiplomaticStatement(true)
check(0,1,deal,2,"")
check(1,0,"POSITIVE",2,"")
check(1,0,deal,3,"base3")
check(2,0,deal,4,"base4")
LuaEvents.SkipDiplomaticStatement(false)
check(1,0,deal,2,"base2")
LuaEvents.QDDealPopup_Opened()
check(1,2,"WAR",5,"")
check(1,0,deal,6,"")
check(2,0,deal,7,"keep7closebase7")
check(1,0,deal,8,"base8")
LuaEvents.QDDealPopup_Opened()
LuaEvents.SkipDiplomaticStatement(true)
check(0,1,deal,9,"")
LuaEvents.SkipDiplomaticStatement(false)
check(1,0,"WAR",10,"keep10closebase10")
LuaEvents.QDDealPopup_Opened()
LuaEvents.QDDealPopup_Closed()
check(0,1,deal,11,"base11")
LuaEvents.QDDealPopup_Opened()
LuaEvents.SkipDiplomaticStatement(true)
Events.LocalPlayerTurnEnd()
check(1,0,deal,12,"base12")
shutdown()
assert(trace == "base12exit" and Events.LocalPlayerTurnEnd.count() == 0)
for _, e in pairs(LuaEvents) do if type(e) == "table" then assert(e.count() == 0) end end
print("Diplomacy routing OK")
