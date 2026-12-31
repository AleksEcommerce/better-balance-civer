-- Run from the installed mod directory. No Civ VI session needed.
local function event()
    local callbacks={}
    return {Add=function(f) callbacks[#callbacks+1]=f end,
            fire=function(...) for _,f in ipairs(callbacks) do f(...) end end}
end
Events=setmetatable({},{__index=function(t,n) t[n]=event();return t[n] end})
GameEvents={BBC_IranDispatch=event()}
local religion,majority,owner,pressure=5,5,1,0
local props,counts={},{}
local FAST,ARRIVE="ABILITY_BBC_IRAN_NETWORK","ABILITY_BBC_IRAN_ARRIVAL"
local ability={
    GetAbilityCount=function(_,k) return counts[k] or 0 end,
    ChangeAbilityCount=function(_,k,n) counts[k]=(counts[k] or 0)+n end
}
local spy={
    GetAbility=function() return ability end, GetID=function() return 7 end,
    GetType=function() return 3 end,GetOwner=function() return 0 end,
    GetX=function() return 2 end, GetY=function() return 5 end
}
local cityReligion={
    GetMajorityReligion=function() return majority end,
    AddReligiousPressure=function(_,reason,rel,n,source)
        assert(rel==5 and source==0);pressure=pressure+n
    end
}
local city={GetReligion=function() return cityReligion end,GetID=function() return 23 end,
    GetOwner=function() return owner end,GetX=spy.GetX,GetY=spy.GetY}
local plot={GetOwner=city.GetOwner,GetIndex=function() return 52 end,
    GetPurchasedByCityID=city.GetID,IsCity=function() return true end}
local function members() return ipairs({spy}) end
local units={Members=members,FindID=function(_,uid) if uid==7 then return spy end end}
local mission={PlotIndex=52,InitialResult=1,CompletionTurn=93,Operation=10}
local player={
    GetID=function() return 0 end,GetUnits=function() return units end,
    GetReligion=function() return {GetReligionTypeCreated=function() return religion end} end,
    GetDiplomacy=function() return {GetMission=function(_,id) assert(id==0); return mission end} end
}
Players={[0]=player,[1]={GetCities=function() return {FindID=function(_,id) assert(id==23);return city end} end}}
PlayerManager={GetAliveMajors=function() return {player} end}
PlayerConfigurations={[0]={GetCivilizationTypeName=function() return "CIVILIZATION_IRAN" end},
                      [1]={GetCivilizationTypeName=function() return "CIVILIZATION_ENGLAND" end}}
GameInfo={Units={[3]={Spy=true}},UnitOperations={
    [10]={OperationType="UNITOPERATION_SPY_SIPHON_FUNDS",Offensive=1},
    [11]={OperationType="UNITOPERATION_SPY_COUNTERSPY",Offensive=0}
}}
Map={GetPlot=function() return plot end,GetPlotByIndex=function(i) if i==52 then return plot end end}
Game={GetLocalPlayer=function() return 0 end,GetProperty=function(k) return props[k] end,
      SetProperty=function(k,v) props[k]=v end}
EspionageResultTypes={SUCCESS_UNDETECTED=1,SUCCESS_MUST_ESCAPE=2}
dofile("iran_network.lua")
assert(counts[FAST]==1)
Events.TurnBegin.fire()
assert(counts[FAST]==1)
majority=4
Events.CityReligionChanged.fire()
assert(counts[FAST]==0)
local complete=Events.SpyMissionCompleted.fire
complete(0,100);complete(0,100)
assert(pressure==50)
mission.InitialResult=2
complete(0,101)
assert(pressure==100)
mission.InitialResult=3
complete(0,102)
mission.Operation=11;mission.InitialResult=1
complete(0,103)
mission.Operation=10
complete(1,104)
religion=0;majority=0;complete(0,105)
Events.UnitMoved.fire(0,7)
assert(counts[FAST]==0)
religion=5;majority=5;owner=0
complete(0,106)
Events.UnitAddedToMap.fire(0,7)
assert(pressure==100 and counts[FAST]==0)
owner=1
Events.UnitAddedToMap.fire(0,7)
assert(counts[FAST]==1)
-- Simulate the chooser and replay its synchronized operations in order.
spy.GetUnitType=spy.GetType
function include(name) assert(name=="EspionageChooser_Expansion1") end
function UpdateCityBanner() end
local orders={}
function TeleportToSelectedCity() orders[#orders+1]=function() return counts[ARRIVE] or 0 end end
PlayerOperations={EXECUTE_SCRIPT=3}
InterfaceModeTypes={SPY_TRAVEL_TO_CITY=1}
UI={GetHeadSelectedUnit=function() return spy end,GetInterfaceMode=function() return 1 end,
 RequestPlayerOperation=function(id,k,args)
    assert(k==3 and args.OnStart=="BBC_IranDispatch")
    orders[#orders+1]=function() GameEvents[args.OnStart].fire(id,args) end
 end}
UnitManager={GetTravelTime=function() return 4 end}
Controls={TravelTime={SetText=function(_,t) assert(t=="4") end},BannerBase={SetToolTipString=function() end}}
Locale={Lookup=function() return "" end}
dofile("UI/BBC_IranNetworkChooser.lua")
UpdateCityBanner(city);TeleportToSelectedCity()
assert(#orders==3)
orders[1]();assert(orders[2]()==1);orders[3]();assert(counts[ARRIVE]==0)
majority=4
orders[1]();assert(orders[2]()==0)
UpdateCityBanner(city);TeleportToSelectedCity()
assert(#orders==4 and orders[4]()==0)
print("PASS: Iran network, religion, pressure, dispatch and cleanup")
