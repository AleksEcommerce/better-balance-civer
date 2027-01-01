-- Run from the installed checkout with Lua 5.3. No game files are written.
local function val(x) return function() return x end end
local function obj(t) return setmetatable(t or {},{__index=function() return val(0) end}) end
local me=0
Game={GetLocalPlayer=function() return me end,GetCurrentGameTurn=val(10)}
Locale={Lookup=val("Название"),ToLower=string.lower}
MilitaryFormationTypes={CORPS_FORMATION=1,ARMY_FORMATION=2}
ActivityTypes={ACTIVITY_SLEEP=3}
UnitCommandTypes={UPGRADE=1,PROMOTE=2}
UnitCommandResults={UNIT_TYPE=1}
UnitOperationResults={FAILURE_REASONS=2}
UnitManager=obj{GetUnitMaintenance=val(4),CanStartCommand=function(u,c)
    if c==1 then return u:GetID()==1,{1} end
    return u:GetID()==2
end}
CityManager={GetCityAt=val(nil)}
Map={GetPlot=val(nil)}
ExposedMembers={}
local d={UnitType="UNIT_SHU_ICEBREAKER",Domain="DOMAIN_SEA",FormationClass="FORMATION_CLASS_SUPPORT",Name="Ship"}
local res={ResourceClassType="RESOURCECLASS_STRATEGIC",ResourceType="OIL",Name="Oil"}
GameInfo={Units={d},Units_XP2={UNIT_SHU_ICEBREAKER={ResourceMaintenanceType="OIL",ResourceMaintenanceAmount=1}},
    Resources=setmetatable({res,OIL=res},{__call=function() return function(_,i) if not i then return res end end end}),
    WMDs=function() return function() end end,UnitAbilities={{UnitAbilityType="ABILITY_ALPINE_TRAINING"}}}
local units={}
for i=1,13 do
    units[i]=obj{GetType=val(1),GetID=val(i),GetName=val("Ship"),GetExperience=val(obj{GetPromotions=val({})}),
        GetAbility=val({GetAbilities=val({1})}),GetGreatPerson=val(nil),GetMaxDamage=val(100),GetDamage=val(i),
        GetUpgradeCost=val(51),GetUpgradeResourceCost=val(-1),GetAirSlots=val(2),GetAirUnits=function() return true,{1} end,
        GetProperty=function(_,k) if k=="BBC_AID_READY" then return 13 end end}
end
Players={[0]={GetStats=val(obj()),GetTreasury=val(obj()),GetResources=val(obj{GetResourceAmount=val(13),GetUnitResourceDemandPerTurn=val(3)}),IsTurnActive=val(true),
    GetUnits=val({Members=function() return ipairs(units) end,FindID=function(_,i) return units[i] end})}}
dofile("UI/BBC_MilitaryModel.lua")
local s=BBCMilitary.read(0)
assert(#s.rows==13 and s.total==52 and s.cost==51)
assert(s.rows[1].cargo=="1/2" and s.rows[1].wonder and s.rows[1].wait==3)
assert(s.rows[2].promote and s.rows[1].poor and s.resources[1].days==5)
assert(s.rows[1].branch=="Флот" and BBCMilitary.branch{UnitType="UNIT_AIRB_HELI"}=="Авиация")
assert(BBCMilitary.branch{UnitType="UNIT_DRONE"}=="Авиация")
-- Exercise UI callbacks and page reuse, including an owner change.
local function control()
    return obj{RegisterCallback=function(self,k,f) self[k]=f end,
        SetText=function(self,t) self.text=t end,GetText=function(self) return self.text end,
        SetHide=function(self,b) self.hidden=b end}
end
Controls=setmetatable({},{__index=function(t,k) t[k]=control() return t[k] end})
Mouse={eLClick=1,eRClick=2}
Events=setmetatable({},{__index=function() return obj() end})
local buttons,update={},nil
ContextPtr=obj{SetUpdate=function(_,f) update=f end,BuildInstanceForControl=function(_,_,a,parent)
    a.Cell,a.Text,a.Health,a.Line,a.Religion=control(),control(),control(),control(),control()
    if parent==Controls.Tabs then table.insert(buttons,a.Cell) end
end}
Modding={IsModActive=val(true)}
UI={GetHeadSelectedUnit=val(nil)}
include=function() end
dofile("UI/BBC_Military.lua")
-- Click the actual compact launcher with a modded unit and no empire stats.
local stats,ability=Players[0].GetStats,units[1].GetAbility
Players[0].GetStats=function() error("unexpected empire stats") end
units[1].GetAbility=function() error("missing optional ability") end
Controls.Quick[1]()
assert(not Controls.QWindow.hidden and Controls.QPage.text=="1 / 2")
assert(Controls.QTitle.text:find("13"))
Controls.QNext[1]()
assert(Controls.QPage.text=="2 / 2")
Controls.Quick[1]()
assert(Controls.QWindow.hidden)
Players[0].GetStats,units[1].GetAbility=stats,ability
Controls.Launch[1]()
assert(#buttons==8 and Controls.FPage.text=="1 / 2")
Controls.FNext[1]()
assert(Controls.FPage.text=="2 / 2")
for _,b in ipairs(buttons) do b[1]() end
Controls.FGroup[1]()
Controls.FSwitch[1]()
assert(Controls.QWindow.hidden==false)
for i=1,20 do Controls.QFilter[1]() end
me=1
update(1)
assert(Controls.QWindow.hidden and Controls.FWindow.hidden)
print("BBC 2.9 model and UI smoke tests passed")
