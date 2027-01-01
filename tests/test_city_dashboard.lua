-- Standalone regression test. The fake engine deliberately has no send,
-- levy, diplomacy or map-reveal operation: the overview must be read only.
function include(name)
    if name=="BBC_CityModel" then dofile("UI/BBC_CityModel.lua") end
end
local function no() return false end
local function yes() return true end
local function idle() end
local function iter(t)
    local i=0
    return function() i=i+1 return t[i] end
end
local function info(t) return setmetatable(t,{__call=function() return iter(t) end}) end
local id,anon,turn=0,false,20
Game={GetLocalPlayer=function() return id end,GetCurrentGameTurn=function() return turn end}
GameConfiguration={GetValue=function() return anon end}
GlobalParameters={INFLUENCE_TOKENS_MINIMUM_FOR_SUZERAIN=3}
Locale={Lookup=function(s) return s end,ToLower=string.lower}
GameInfo={
    Resources=info({{Index=1,ResourceType="RESOURCE_GAS",ResourceClassType="RESOURCECLASS_STRATEGIC",Name="Gas"},
        {Index=2,ResourceType="RESOURCE_SILK",ResourceClassType="RESOURCECLASS_LUXURY",Name="Silk"}}),
    Quests=info({{QuestType="QUEST",Name="Route"}}),
    GovernorPromotions={GOVERNOR_PROMOTION_AMBASSADOR_PUPPETEER={Hash=7}},
    Policies={{PolicyType="POLICY_DIPLOMATIC_LEAGUE"},{PolicyType="POLICY_CONTAINMENT"}},
    Units={{Spy=true}},UnitOperations={{Description="Mission"}}
}
Players,PlayerConfigurations={},{}
local minors={}
local function create(n)
    local p={n=n,score={},suz=-1,counter=-1}
    Players[n]=p PlayerConfigurations[n]=p
    function p:GetID() return self.n end
    function p:GetCivilizationShortDescription() return "Civ"..self.n end
    function p:IsMajor() return self.n<10 end
    p.IsAlive=yes p.CanReceiveInfluence=yes p.CanGiveTokensToPlayer=yes p.IsTurnActive=yes
    p.IsSuzerainUniqueBonusDisabled=no
    function p:GetInfluence() return self end
    p.GetCulture=p.GetInfluence p.GetGovernors=p.GetInfluence p.GetResources=p.GetInfluence
    p.GetDiplomacy=p.GetInfluence p.GetTrade=p.GetInfluence
    function p:GetTokensToGive() return 2 end
    function p:GetPointsPerTurn() return 3 end
    function p:GetPointsEarned() return 9 end
    function p:GetPointsThreshold() return 19 end
    function p:GetNumPolicySlots() return 2 end
    function p:GetSlotPolicy(i) return i+1 end
    function p:GetCurrentGovernment() return n end
    function p:HasMet(who) return who~=3 and who~=12 end
    function p:IsAtWarWith(who) return who==14 end
    function p:GetTokensReceived(who) return self.score[who] or 0 end
    function p:GetSuzerain() return self.suz end
    function p:GetCities() return {Members=function() return ipairs({self}) end} end
    function p:GetAssignedGovernor(city)
        if city.n==13 then return {IsEstablished=yes,HasPromotion=yes} end
    end
    p.HasTradeRouteFrom=yes p.HasActiveTradingPost=no
    p.CanLevyMilitary=no
    function p:GetLevyMilitaryCost() return 250 end
    function p:GetLevyTurnCounter() return self.counter end
    function p:GetLevyTurnLimit() return 30 end
    function p:GetResourceAmount(i) return self.n>=10 and 1 or 0 end
    function p:GetResourceAccumulationPerTurn(i) return 3 end
    function p:GetExportedResourceAmount() return 0 end
    function p:GetUnits()
        local spy={GetUnitType=function()return 1 end,GetSpyOperation=function()return 1 end,
            GetSpyOperationEndTurn=function()return 25 end,GetName=function()return "Agent" end,
            GetX=function()return 10 end,GetY=function()return 0 end,
            GetExperience=function()return {GetLevel=function()return 2 end} end}
        return {Members=function()return ipairs({spy}) end}
    end
    function p:GetNumSpiesOffMap() return 1 end
    function p:GetNthOffMapSpy() return {XLocation=11,YLocation=0,ReturnTurn=23,Name="Transit",Level=1} end
    function p:GetOwner() return n end
    if n>=10 then table.insert(minors,p) end
    return p
end
Map={GetPlot=function(x) return x end}
Cities={GetPlotPurchaseCity=function(x) return Players[x] end}
PlayerManager={GetAliveMajorIDs=function() return {0,1,2,3} end,GetAliveMinors=function() return minors end}
for i=0,3 do create(i) end
for i=10,34 do create(i) end
Players[10].score={[0]=5,[1]=4,[2]=1} Players[10].suz=0 Players[10].counter=25
Players[11].score={[0]=2,[1]=2}
Players[13].score={[0]=2,[3]=5} Players[13].suz=3
Players[14].score={[0]=2}
Players[15].score={[0]=2,[1]=5} Players[15].suz=1
local pending,calls=0,0
ExposedMembers={BBC_TradeStock=function() return 15,2,40 end}
function GetCityStateType(n) assert(n~=12) return "SCIENTIFIC" end
function GetQuests(n) return n==11 and {{Type="QUEST",Name="Route",Reward="Envoy"}} or {} end
function GetBonusText(n,t) return "Level",tostring(t) end
function GetSuzerainBonusText(n) return "Science 10%[NEWLINE]General" end
function SumEnvoyChanges() return pending end
function OnOpenSendEnvoys() calls=calls+1 end
function LookAtCityState(n) calls=n end
OpenSingleViewCityState=LookAtCityState
OnShutdown=idle
ContextPtr={SetShutdown=function(self,f) self.shutdown=f end}
dofile("UI/BBC_CityPanelBridge.lua")
local api=ExposedMembers.BBC_CityPanel
include("BBC_CityModel")
local M=BBCStates
assert(select(2,M.plan(0,0,3,true,false,false))==2)
assert(select(2,M.plan(2,5,3,false,false,true))==2)
local state=M.snapshot(0,api)
local r=state.rows
assert(#r==24 and state.count==1 and state.quests==1 and state.turns==4)
assert(r[1].risk=="Gas" and r[1].low and r[1].fresh and r[1].remaining==5 and r[1].spy:find("Agent"))
assert(r[2].canTier and r[2].nextTier==3)
assert(r[2].gap==1 and r[2].possible and r[2].spy:find("Transit"))
assert(not r[4].possible and r[4].war)
assert(r[3].amani and r[3].need==2 and r[3].owner=="Неизвестно" and not r[3].influence[3])
assert(r[5].need==2 and state.world[1].n==1)
local history,news=M.changes(state,{})
assert(#news==4)
local _,same=M.changes(state,history) assert(#same==0)
state.free=3 local _,newEnvoy=M.changes(state,history) assert(#newEnvoy==1)
anon=true
local private=M.snapshot(0,api)
assert(#private.known==1 and private.rows[5].owner=="Неизвестно" and not private.rows[5].influence[1])
anon=false create(35) assert(#M.snapshot(0,api).rows==25)

-- Click through the real dashboard, including paged results and draft protection.
local function control()
    return {SetText=function(c,s) c.text=s end,GetText=function(c) return c.text or "" end,
        SetHide=function(c,v) c.hidden=v end,SetSizeX=idle,SetTruncateWidth=idle,
        CalculateSize=idle,SetToolTipString=idle,SetDisabled=idle,ChangeParent=idle,SetOffsetVal=idle,
        RegisterStringChangedCallback=function(c,f)c.changed=f end,
        RegisterCallback=function(c,k,f) c[k]=f end}
end
Mouse={eLClick="left",eRClick="right"}
Controls=setmetatable({},{__index=function(t,k)local c=control() t[k]=c return c end})
local buttons={}
function ContextPtr:BuildInstanceForControl(name,c,parent)
    if name=="BBC_CSRow" then c.Line=control()
    else c.Cell=control() c.Text=control() table.insert(buttons,c) end
end
function ContextPtr:SetUpdate(f) self.update=f end
ContextPtr.SetInputHandler=idle
ContextPtr.LookUpControl=no
Events=setmetatable({},{__index=function(t,k)
    local e={} e.Add=function(f)e.fire=f end e.Remove=function(f)assert(f==e.fire) end
    t[k]=e return e
end})
LuaEvents={PartialScreenHooks_CloseCityStates=idle,PartialScreenHooks_OpenEspionage=idle}
dofile("UI/BBC_CityDashboard.lua")
local c=Controls
Events.LoadGameViewStateDone.fire()
ContextPtr.update(1)
c.Launch.left()
assert(not c.Window.hidden and c.Page.text:find("25"))
for i=1,7 do
    buttons[i].Cell.left()
    c.Next.left() c.Prev.left()
    if i~=7 then c.Sort.left() c.Filter.left() c.Extra.left() end
end
buttons[2].Cell.left() buttons[12].Cell.left()
buttons[1].Cell.left()
buttons[15].Cell.left() c.Fav.left() assert(c.Page.text=="1 / 1 · 1")
c.Reset.left()
c.Search:SetText("science") c.Search.changed() assert(c.Page.text:find("25"))
c.Search:SetText("nosuch") c.Search.changed() assert(not c.Empty.hidden)
c.Reset.left()
pending=1 c.Send.left() assert(calls==0 and not c.Window.hidden)
pending=0 c.Send.left() assert(calls==1 and c.Window.hidden)
c.Launch.left() buttons[16].Cell.right() assert(calls>=10)
Events.LocalPlayerTurnEnd.fire()
ContextPtr.shutdown()
print("BBC 2.8 dashboard, envoy planning, privacy, spy travel, resources, leases and alerts OK")
