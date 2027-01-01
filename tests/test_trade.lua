-- Run from BBC root. Emulates UI and the asynchronous GS negotiation API.
local turn,me,open,closed,sent,deal=50,0,{[3]=900},{},{},nil
DealItemTypes={RESOURCES=1,GOLD=2,AGREEMENTS=3,FAVOR=4,GREATWORK=5}
DealAgreementTypes={OPEN_BORDERS=10}
DealDirection={OUTGOING=1}
DealValidationResult={VALID=1}
DealProposalAction={INSPECT=1,EQUALIZE=2,EQUALIZE_FAILED=3,ACCEPTED=4,REJECTED=5}
local A,D=DealProposalAction,DealItemTypes
Game={GetLocalPlayer=function() return me end,GetCurrentGameTurn=function() return turn end,
    GetWorldCongress=function() return {GetMeetingStatus=function() return {TurnsLeft=2} end} end}
Locale={Lookup=function(x) return x end}
local function iter(t)
    local n=0
    return function() n=n+1 return t[n] end
end
local gas={Index=1,ResourceType="RESOURCE_GAS",ResourceClassType="RESOURCECLASS_STRATEGIC",Name="Gas"}
local gem={Index=2,ResourceType="RESOURCE_GEMS",ResourceClassType="RESOURCECLASS_LUXURY",Name="Gems"}
GameInfo={Resources=setmetatable({gas,gem},{__call=function(t) return iter(t) end}),GreatWorks={[7]={Name="Painting"}}}
local demand=2
local stock={GetResourceAmount=function(_,key) return key=="RESOURCE_GAS" and 90 or 1 end,
 GetResourceAccumulationPerTurn=function() return 7 end,GetResourceImportPerTurn=function() return 1 end,
 GetBonusResourcePerTurn=function() return 1 end,GetUnitResourceDemandPerTurn=function() return demand end,
 GetPowerResourceDemandPerTurn=function() return 1 end}
Players,PlayerConfigurations={},{}
for id=0,4 do
    local p={GetID=function() return id end,IsAI=function() return id==1 or id==3 or id==4 end,
        HasMet=function() return true end,IsAtWarWith=function(_,who) return who==4 end,
        IsTurnActive=function() return true end,GetFavor=function() return 20 end,
        GetResources=function() return stock end,GetCivilizationShortDescription=function() return "P"..id end}
    function p:GetDiplomacy() return self end
    Players[id],PlayerConfigurations[id]=p,p
end
PlayerManager={GetAliveMajors=function() return {Players[1],Players[2],Players[3],Players[4]} end}
DiplomacyManager={FindOpenSessionID=function(_,id) return open[id] end,
 RequestSession=function(_,id) assert(id==1 and not open[id]) open[id]=55 end,
 CloseSession=function(s) assert(s==55) open[1]=nil closed[#closed+1]=s end,
 GetKeyName=function(k) return k end}
local function blank()
    deal={}
    function deal:Validate() return 1 end
    function deal:Items() return iter(self) end
    function deal:GetItemCount() return #self end
    function deal:AddItemOfType(k,id)
        local i={GetType=function() return k end,GetFromPlayerID=function() return id end,
            GetMaxAmount=function() return 100 end,IsValid=function() return true end}
        for _,field in ipairs({"Amount","Duration","ValueType","SubType"}) do
            i["Set"..field]=function(_,v) i[field]=v end
            i["Get"..field]=function() return i[field] end
        end
        self[#self+1]=i
        return i
    end
end
blank()
DealManager={GetWorkingDeal=function() return deal end,ClearWorkingDeal=blank,
 SendWorkingDeal=function(k) sent[#sent+1]=k end,CopyIncomingToOutgoingWorkingDeal=function() end,
 GetPlayerDeals=function() return {} end,
 GetPossibleDealItems=function(_,_,k)
    if k==D.RESOURCES then return {{ForType=1,MaxAmount=80},{ForType=2,MaxAmount=1}} end
    if k==D.AGREEMENTS then return {{SubType=10}} end
    if k==D.GREATWORK then return {{ForType=44,ForTypeDescriptionID=7}} end
    return {{MaxAmount=20}}
 end}
function include(n) dofile("UI/"..n..".lua") end
include("BBC_TradeEngine")
local T=BBCTrade
local function reply(k,action,sub)
    assert(T.route(1,0,{SessionID=55,StatementType="MAKE_DEAL",StatementSubType=sub,
        RespondingToDealAction=k,DealAction=action}))
end
local function pay(id,n,t)
    local i=deal:AddItemOfType(D.GOLD,id)
    i:SetAmount(n) i:SetDuration(t)
end
local function begin()
    T.tick(0)
    assert(not T.route(2,0,{SessionID=998,StatementType="MAKE_DEAL"}))
    reply(0)
    assert(sent[#sent]==A.INSPECT)
end
local results
local function done(t) results=t end
local function search(x,buy,n)
    assert(T.start(0,x,n,buy,nil,done))
    begin()
    reply(A.INSPECT,A.REJECTED)
    assert(sent[#sent]==A.EQUALIZE)
    pay(buy and 0 or 1,17,0)
    pay(buy and 0 or 1,2,30)
    reply(A.EQUALIZE,A.ACCEPTED)
    T.tick(0)
    assert(#results==1 and results[1].cash==17 and results[1].rate==2)
    return results[1]
end
assert(#T.partners(0)==1)
local n,net,extra=T.balance(0,gas,40)
assert(n==90 and net==6 and extra==50)
demand=20
assert(select(3,T.balance(0,gas,40))==0)
demand=2
for _,buy in ipairs({true,false}) do
    local xs=T.catalog(0,buy)
    assert(#xs==5)
    for _,x in ipairs(xs) do search(x,buy,1) end
end
local x=T.catalog(0,false)[1]
local p=search(x,false,10)
assert(T.start(0,x,10,false,p,done))
begin()
deal[2]:SetAmount(18)
reply(A.INSPECT,A.ACCEPTED)
T.tick(0)
for _,a in ipairs(sent) do assert(a~=A.ACCEPTED) end
assert(T.start(0,x,10,false,p,done))
begin()
reply(A.INSPECT,A.ACCEPTED)
assert(sent[#sent]==A.ACCEPTED)
reply(0,nil,"HUMAN_ACCEPT_DEAL")
assert(not T.busy())
assert(T.start(0,x,10,false,nil,done))
begin()
reply(A.INSPECT,A.REJECTED)
pay(1,17,0)
deal:AddItemOfType(D.GREATWORK,0)
reply(A.EQUALIZE,A.ACCEPTED)
T.tick(0) assert(#results==0)
for _,days in ipairs({0,30}) do
    assert(T.start(0,{k=D.GOLD,days=days},10,false,nil,done))
    begin()
    while open[1] do reply(A.INSPECT,deal[2].Amount<=12 and A.ACCEPTED or A.REJECTED) end
    T.tick(0)
    assert(results[1][days==0 and "rate" or "cash"]==12)
end
assert(T.start(0,x,1,false,nil,done))
begin()
assert(not T.route(1,0,{SessionID=99,StatementType="MAKE_DEAL"}))
T.tick(11) T.tick(0)
assert(not T.busy() and open[3]==900)
assert(T.start(0,x,1,false,nil,done))
T.tick(0)
T.stop()
assert(not open[1] and open[3]==900)
print("Trade engine OK")

-- Simulate clicks, hotkey, cancellation, changed local player and incoming offers.
local function noop() end
local function control()
    return {SetHide=function(c,v) c.hidden=v end,SetText=function(c,v) c.text=v end,
        SetToolTipString=noop,SetDisabled=noop,RegisterCallback=function(c,_,f) c.click=f end}
end
Controls=setmetatable({},{__index=function(t,k) local c=control() t[k]=c return c end})
local function ev() local e={} e.Add=function(f) e.call=f end e.Remove=noop return e end
Events={LoadGameViewStateDone=ev(),InputActionTriggered=ev(),LocalPlayerTurnBegin=ev(),LocalPlayerTurnEnd=ev()}
ContextPtr={SetUpdate=function(c,f) c.tick=f end,SetShutdown=noop,SetInputHandler=noop}
ExposedMembers={} Mouse={eLClick=1} Input={GetActionId=function() return 7 end}
include("BBC_Trade")
T=BBCTrade
local c=Controls
Events.InputActionTriggered.call(7)
assert(c.Window.hidden==false)
c.Mode4.click() c.Plus.click() assert(c.Qty.text=="41" and select(3,ExposedMembers.BBC_TradeStock(1))==41)
c.Mode1.click() c.Suggested.click() assert(c.Qty.text=="49")
c.Search.click() begin()
assert(not ExposedMembers.BBCTradeIntercept(2,0,{SessionID=998,StatementType="MAKE_DEAL"}))
assert(c.Window.hidden and not T.busy() and not open[1] and open[3]==900)
c.Launch.click() c.Search.click() begin() reply(A.INSPECT,A.REJECTED) pay(1,9,0)
reply(A.EQUALIZE,A.ACCEPTED) T.tick(0)
c.Offer1.click() assert(not c.Confirm.hidden)
c.Cancel.click() assert(c.Confirm.hidden and not T.busy())
c.Mode2.click() c.Mode3.click() c.Mode4.click()
Events.LocalPlayerTurnEnd.call()
me=2 demand=20
Events.LocalPlayerTurnBegin.call()
assert(not c.Alert.hidden)
c.Launch.click() assert(c.Qty.text=="40" and select(3,ExposedMembers.BBC_TradeStock(1))==40)
print("Trade UI OK")

-- Verify the actual diplomacy wrapper routes a quote and preserves a human session.
local delegated
function include() end
function OnDiplomacyStatement(a,b,s) delegated=s.SessionID end
function LateInitialize() end
function OnShutdown() end
Players[1].IsHuman=function() return false end
Players[2].IsHuman=function() return true end
dofile("UI/BBC_DiplomacyActionView.lua")
me=0
Events.LocalPlayerTurnEnd.call()
c.Launch.click()
c.Mode1.click()
c.Search.click()
T.tick(0)
OnDiplomacyStatement(1,0,{SessionID=55,StatementType="MAKE_DEAL",RespondingToDealAction=0})
assert(not delegated and sent[#sent]==A.INSPECT)
OnDiplomacyStatement(2,0,{SessionID=888,StatementType="MAKE_DEAL"})
assert(delegated==888 and not open[1] and open[3]==900 and not T.busy())
print("Trade / diplomacy integration OK")
