-- Run from BBC root in a standalone Lua runtime. No game files or saves are written.
local turn,target,uid,notes,created,fail,broken = 20,1,0,{},nil,false,false
local send,flush
Game={GetCurrentGameTurn=function() return turn end}
Map={GetPlot=function() return {GetOwner=function() return target end} end}
GameEvents={BBC_SendAid={Add=function(f) send=f end}}
Events={TurnEnd={Add=function(f) flush=f end}}
function include(name) dofile(name..".lua") end
Players,PlayerConfigurations={},{}
local common={}
function common:GetID() return self.id end
function common:GetProperty(k) return self[k] end
function common:SetProperty(k,v) self[k]=v end
function common:AttachModifierByID(k)
    if k:match("CHARGE") then
        if not broken then self.build=self.build+tonumber(k:match("(-?%d+)$")) end
    else self.mods[k]=true end
end
local function obj(t) return setmetatable(t,{__index=common}) end
for i=0,5 do
    local p=obj({id=i,army={},wars={},mods={}})
    Players[i],PlayerConfigurations[i]=p,p
    function p:IsTurnActive() return self.active~=false end
    function p:IsAlive() return true end
    function p:IsMajor() return i~=5 end
    function p:IsMinor() return i==5 end
    function p:IsHuman() return i<3 end
    function p:GetDiplomacy() return self end
    function p:IsAtWarWith(n) return self.wars[n] end
    function p:HasMet(n) return i~=2 or n~=1 end
    function p:GetUnits() return self end
    function p:FindID(n) return self.army[n] end
    function p:Members() return pairs(self.army) end
    function p:GetCivilizationShortDescription() return "civ"..i end
    function p:GetLeaderTypeName() return "L"..i end
end
PlayerManager={GetAliveMajors=function() return {Players[0],Players[1],Players[2],Players[3],Players[4]} end}
GameInfo={Units={},Modifiers=setmetatable({},{__index=function() return true end}),
    UnitPromotions=function() return coroutine.wrap(function() coroutine.yield({Index=1}) end) end}
for _,k in ipairs({"TANK","BUILDER","SETTLER","AIR","SHIP","SUPPORT"}) do
    GameInfo.Units[k]={UnitType="UNIT_"..k, FormationClass="FORMATION_CLASS_"..
        ((k=="BUILDER" or k=="SETTLER") and "CIVILIAN" or k=="SHIP" and "NAVAL" or k=="TANK" and "LAND_COMBAT" or k)}
end
Locale={Lookup=function(k,...) return table.concat({k,...}," ") end}
NotificationTypes={USER_DEFINED_1=1}
NotificationManager={SendNotification=function(id,_,title,body,...)
    assert(select("#",...)==0)
    table.insert(notes,{id,body})
end}
local function make(id,k)
    uid=uid+1
    local u=obj({id=uid,owner=id,k=k,d=0,x=3,build=k=="BUILDER" and 3 or 0,xp=0,formation=0})
    Players[id].army[uid]=u
    function u:GetOwner() return self.owner end
    function u:GetOriginalOwner() return self.owner end
    function u:GetX() return self.x end
    function u:GetY() return 2 end
    function u:GetType() return self.k end
    function u:GetName() return self.name or self.k end
    function u:SetName(v) self.name=v end
    function u:GetMilitaryFormation() return self.formation end
    function u:SetMilitaryFormation(v) self.formation=v end
    function u:GetDamage() return self.d end
    function u:GetMaxDamage() return 100 end
    function u:SetDamage(d) self.d=d end
    function u:GetExperience() return self end
    function u:GetExperiencePoints() return self.xp end
    function u:ChangeExperience(n) self.xp=self.xp+n end
    function u:HasPromotion() return self.promo end
    function u:SetPromotion() self.promo=true end
    function u:GetBuildCharges() return self.build end
    function u:GetActionCharges() return 0 end
    return u
end
UnitManager={GetUnit=function(id,n) return Players[id].army[n] end,
    FinishMoves=function(u) u.done=true end,
    InitUnit=function(p,k) if not fail then created=make(p.id,k:sub(6)) return created end end,
    Kill=function(u) Players[u.owner].army[u.id]=nil u.dead=true end}
dofile("military_aid.lua")
local function give(u)
    send(u.owner,{unit=u.id,target=target,turn=turn,x=3,y=2})
end
local u=make(0,"TANK")
-- Late delivery after Ready must not create even a temporary recipient.
Players[0].active=false
give(u)
assert(not u.dead and not created and BBC_Aid.count(Players[0],turn)==0)
Players[0].active=true
u.d=11 give(u) assert(not u.dead)
u.d=10 u.LEVY_TURN=turn u.LEVY_DURATION=3 give(u) assert(not u.dead)
u.LEVY_TURN=nil
Players[0].wars[1]=true give(u) assert(not u.dead)
Players[0].wars[1]=nil
local banned=make(0,"SETTLER") give(banned) assert(not banned.dead)
u.xp=48 u.promo=true u.name="test" u.formation=2
give(u)
local received=created
assert(u.dead and received.done and received.xp==48 and received.promo and received.name=="test")
assert(received.d==10 and received.formation==2 and #notes==1 and notes[1][1]==1)
assert(notes[1][2]=="LOC_BBC_AID_MIL civ0 civ1")
give(u) assert(BBC_Aid.count(Players[0],turn)==1)
received.x=4
for _,k in ipairs({"BUILDER","SHIP","SUPPORT","AIR"}) do
    local v=make(0,k)
    if k=="BUILDER" then v.build=1 end
    give(v) assert(v.dead and created.build==v.build)
    created.x=4
end
flush() assert(#notes==1)
local sixth=make(0,"TANK") give(sixth) assert(not sixth.dead)
turn=24 target=0 received.x=3 sixth.x=4
give(received) assert(not received.dead)
turn=25 give(received) assert(received.dead)
created.x=4
target=5
local b=make(0,"BUILDER") b.build=1
fail=true give(b) assert(not b.dead)
fail=false broken=true give(b) assert(not b.dead and created.dead)
broken=false give(b) assert(b.dead and created.build==1)
flush() assert(notes[#notes][2]=="LOC_BBC_AID_CIV civ0 civ5")
target=3 Players[4].wars[3]=true
give(make(0,"TANK")) created.x=4
assert(Players[3].mods.BBC_AID_THANKS_L0 and not Players[4].mods.BBC_AID_OPPOSE_L0)
turn=26 give(make(0,"TANK")) assert(Players[4].mods.BBC_AID_OPPOSE_L0)
print("BBC aid routing, limits, rollback, state, privacy and AI OK")

-- Exercise the UI separately with a selected unit. A stale prompt must be inert.
turn=30 target=1
local selected=make(0,"TANK")
local click,yes,no,operation
local function idle() end
local control={ChangeParent=idle,CalculateSize=idle,ReprocessAnchoring=idle,SetIcon=idle,
    SetHide=idle,SetAlpha=idle,SetDisabled=idle,SetToolTipString=idle,
    RegisterCallback=function(_,_,cb) click=cb end}
Controls={AidStack=control,AidIcon=control,AidButton=control}
local shutdown
ContextPtr={SetShutdown=function(_,fn) shutdown=fn end,LookUpControl=function() return control end}
Mouse={eLClick=1}
Game.GetLocalPlayer=function() return 0 end
PlayerOperations={EXECUTE_SCRIPT=1}
UI={GetHeadSelectedUnit=function() return selected end,
    RequestPlayerOperation=function(id,k,args) assert(id==0 and k==1) operation=args end}
local function bind(f) f() end
Events.LocalPlayerTurnEnd={Add=function(f) Events.LocalPlayerTurnEnd.fn=f end,Remove=function() end}
for _,k in ipairs({"LoadGameViewStateDone","UnitSelectionChanged","UnitMoveComplete","LocalPlayerTurnBegin","UnitDamageChanged"}) do
    Events[k]={Add=bind,Remove=function() end}
end
function include(name) if name~="PopupDialog" then dofile(name..".lua") end end
PopupDialogInGame={new=function() return {ShowYesNoDialog=function(_,_,y,n) yes,no=y,n end} end}
GameInfo.Units.TANK.Name="tank"
GameInfo.Units_XP2={}
dofile("UI/BBC_Aid.lua")
click() Players[0].active=false yes() assert(not operation)
Players[0].active=true
click() Events.LocalPlayerTurnEnd.fn() yes() assert(not operation)
click() no() assert(not operation)
click() target=3 yes() assert(not operation)
target=1 click() yes()
assert(operation and operation.OnStart=="BBC_SendAid" and operation.target==1 and operation.unit==selected.id)
send(0,operation)
assert(selected.dead)
shutdown()
print("BBC aid UI OK")
