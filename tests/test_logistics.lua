-- Local GS mocks. The harness can supply XML IDs to catch UI binding typos.
dofile("UI/BBC_LogisticsModel.lua")
local M=BBCLogistics
local function val(x) return function() return x end end
local me=0
local active={{OriginCityPlayer=0,OriginCityID=1,DestinationCityPlayer=0,DestinationCityID=2,TraderUnitID=8},
    {OriginCityPlayer=0,OriginCityID=1,DestinationCityPlayer=1,DestinationCityID=3,TraderUnitID=9}}
local foreign={OriginCityPlayer=1,OriginCityID=3,DestinationCityPlayer=0,DestinationCityID=1}
local function city(owner,id)
    return {GetOwner=val(owner),GetID=val(id),GetName=val("City"..id),GetX=val(id),GetY=val(0),
        GetTrade=val({GetOutgoingRoutes=val(id==1 and active or {}),
            GetIncomingRoutes=val(id==1 and {foreign} or id==2 and {active[1]} or {})})}
end
local all={city(0,1),city(0,2),city(1,3),city(2,4),city(1,5)}
local function members(list)
    return {Members=function() return ipairs(list) end,FindID=function(_,id) return all[id] end}
end
local vis={IsRevealed=function(_,x) return x~=5 end,IsVisible=function(_,x) return x~=5 end,
    IsUnitVisible=val(false)}
PlayersVisibility={[0]=vis}
Players={}
PlayerConfigurations={}
local data="x={{ OriginCityID=1, TraderUnitID=9, DestinationCityPlayer=1, DestinationCityID=3, OriginalTurnsRemaining=42, TurnsRemaining=12 }}"
for i=0,2 do
    Players[i]={GetID=val(i),IsMinor=val(i==2),IsMajor=val(i~=2),IsTurnActive=val(true),
        GetInfluence=val({GetSuzerain=val(0)}),GetDiplomacy=val({HasMet=val(true),IsAtWarWith=val(false)}),
        GetCities=val(members(i==0 and {all[1],all[2]} or i==1 and {all[3],all[5]} or {all[4]})),
        GetTrade=val({GetInternationalYieldModifier=function(_,j) return j==2 and 2 or 1 end}),
        GetUnits=val(members({{GetID=val(8),GetUnitType=val(1)},{GetID=val(10),GetUnitType=val(1)}}))}
    PlayerConfigurations[i]={GetCivilizationShortDescription=val("Civ"..i),GetValue=val(data)}
end
Locale={Lookup=function(x) return x end,ToLower=string.lower}
GameInfo={GameSpeeds={{CostMultiplier=100}},Eras_XP2={{}},Improvements={IMPROVEMENT_BARBARIAN_CAMP={Index=17}},
    Quests={QUEST_SEND_TRADE_ROUTE={Index=7}},Units={{MakeTradeRoute=true}},Yields={}}
for i,k in ipairs({"FOOD","PRODUCTION","GOLD","SCIENCE","CULTURE","FAITH"}) do GameInfo.Yields["YIELD_"..k]={Index=i-1} end
GameConfiguration={GetGameSpeedType=val(1)}
local tm={CanStartRoute=function(_,a,b,c,d) assert(d~=5) return true end,
    GetTradeRoutePath=val({1,2,5,3,4}),CalculateOriginYieldsFromPotentialRoute=val({1,2,4,0,0,0}),
    CalculateDestinationYieldsFromPotentialRoute=val({0,0,1,0,0,0}),CalculateOriginYieldsFromPath=val({0,0,1}),
    CalculateOriginYieldsFromModifiers=val({}),CalculateDestinationYieldsFromPath=val({}),CalculateDestinationYieldsFromModifiers=val({})}
Game={GetLocalPlayer=function() return me end,GetEras=val({GetCurrentEra=val(1)}),GetTradeManager=val(tm),
    GetPlayers=val({Players[0],Players[1],Players[2]}),GetQuestsManager=val({HasActiveQuestFromPlayer=val(true)})}
ExposedMembers={BBC_CityPanel={suzerain=val("trade bonus")}}
local function plot(i)
    return {GetX=val(i),GetY=val(0),GetIndex=val(i),GetOwner=val(-1),
        IsWater=function() assert(i~=5) return i==2 end,GetImprovementType=val(i==3 and 17 or -1)}
end
Map={GetPlotByIndex=plot,GetAdjacentPlot=function(x,y,j) if x==2 and j%3==0 then return plot(6+j) end end}
Units={GetUnitsInPlot=val({})}
local s=M.read(0,true)
assert(#s.rows==3 and s.total==17 and s.by[1].inc==2 and s.by[1].out==10)
assert(s.rows[2].turns==12 and s.rows[1].turns==nil)
assert(s.rows[1].risk==3 and s.rows[1].unknown and s.rows[1].narrow==2)
assert(s.idle[10] and not s.idle[8] and s.opportunities[2] and s.states[1].mine)
assert(#M.plan(s,1)==3 and M.duration(4,100,0)==24)
local old={total=25,busy={[10]=true},opportunities={}}
assert(M.alerts(old,s):find("−8.0",1,true) and M.alerts(s,s)=="")
local function noop() end
local function control()
    return setmetatable({SetText=function(self,x) self.text=x end,GetText=function(self) return self.text end,
        SetHide=function(self,b) self.hidden=b end,RegisterCallback=function(self,k,f) self[k]=f end},
        {__index=function() return noop end})
end
Controls=setmetatable({},{__index=function(t,k) assert(not xmlids or xmlids[k],k) t[k]=control() return t[k] end})
Mouse={eLClick=1,eRClick=2}
local update
ContextPtr={SetUpdate=function(_,f) update=f end,SetInputHandler=noop,SetShutdown=noop,
    BuildInstanceForControl=function(_,_,a) a.Line,a.Cell,a.Text=control(),control(),control() end}
Events=setmetatable({},{__index=function(t,k) t[k]={Add=function(f) t[k].fire=f end,Remove=noop} return t[k] end})
LuaEvents=Events
local layer,segments="Default",0
UILens={CreateLensLayerHash=val(1),IsLensActive=function(k) return layer==k end,
    SetActive=function(k) layer=k end,ClearLayerHexes=noop,SetLayerHexesPath=function(_,_,part)
        assert(#part==2 and part[1]~=5 and part[2]~=5) segments=segments+1
    end}
UI={GetColorValue=noop}
include=noop
dofile("UI/BBC_Logistics.lua")
Events.LocalPlayerTurnBegin.fire()
update(1)
Controls.Launch[1]()
for i=1,5 do
    Controls["Tab"..i][1]()
    if i~=2 then for j=1,10 do Controls.Filter[1]() end end
end
Controls.Origin[2]()
Controls.Tab1[1]()
Controls.Layer3[1]()
Controls.Draw[1]()
assert(segments==4 and layer==1)
LuaEvents.TradeRouteChooser_Open.fire()
assert(layer==1)
layer="Default"
Controls.Launch[1]()
Controls.Layer3[1]()
Controls.Draw[1]()
assert(segments==10)
me=1
update(1)
assert(layer=="Default" and Controls.Window.hidden)
print("BBC 2.10 logistics tests passed")
