-- Mock local and foreign diplomacy, CQUI hot reload, and the XML control tree.
dofile("UI/BBC_RelationsModel.lua")
local M=BBCRelations
local function val(x) return function() return x end end
local function noop() end
local me,turn,anon=0,30,false
GameConfiguration={GetValue=function() return anon end}
Locale={Lookup=function(k,a,b) return a and a.." aids "..b or k end,ToLower=string.lower}
Players,PlayerConfigurations={},{}
local majors,all={},{}
local war=true
local function relation(a,b)
    if a+b==1 then return 1 end
    if a+b==3 and war then return 2 end
    return 3
end
for i=0,18 do
    local dip={HasMet=function(_,id) return id~=17 end,IsAtWarWith=function(_,id) return relation(i,id)==2 end,
        GetAllianceType=val(1),GetAllianceTurnsUntilExpiration=val(3),GetAllianceLevel=val(1),
        GetAlliancePointsPerTurn=val(50),GetAllianceTurnsToNextLevel=val(200),GetAllianceTurnsThisLevel=val(100),
        GetVisibilityOn=val(1),GetAtWarChangeTurn=val(21),HasOpenBordersFrom=val(i==1),
        HasEmbassyAt=val(false),HasDelegationAt=val(false),HasDefensivePact=val(false)}
    Players[i]={GetID=val(i),IsMinor=val(i==18),IsMajor=val(i~=18),IsTurnActive=val(true),
        GetDiplomacy=val(dip),GetInfluence=val({GetSuzerain=val(1)}),
        GetDiplomaticAI=val({GetDiplomaticStateIndex=function(_,b) return relation(i,b) end})}
    PlayerConfigurations[i]={GetCivilizationShortDescription=val("Civ"..i),IsHuman=val(i<3),GetLeaderTypeName=val("L"..i)}
    if i~=18 then table.insert(majors,Players[i]) end
    table.insert(all,Players[i])
end
PlayerManager={GetAliveMajors=val(majors)}
Game={GetLocalPlayer=function() return me end,GetCurrentGameTurn=function() return turn end,GetPlayers=val(all),
    GetGossipManager=val({GetRecentVisibleGossipStrings=function(_,since,id,b)
        assert(id==me and b~=17)
        if b==1 and since<=18 then return {{"trade deal",18}} end
        return {}
    end})}
GameInfo={DiplomaticStates={{StateType="DIPLO_STATE_ALLIED"},{StateType="DIPLO_STATE_WAR"},{StateType="DIPLO_STATE_NEUTRAL"}},
    Alliances={{Name="Military alliance",AllianceType="ALLIANCE_MILITARY"}}}
GlobalParameters={ALLIANCE_POINTS_MULTIPLIER=100}
ExposedMembers={}
BBCLogistics={read=val({by={[1]={n=2,share=50,out=5,inc=2,[1]=7}}})}
DealItemTypes={GOLD=1,RESOURCES=2}
DealItemSubTypes={NONE=0}
DealManager={GetPlayerDeals=function(a,b)
    assert(a==me and b~=17)
    if b~=1 then return {} end
    return {{FindItemsByType=function(_,kind,_,id)
        if kind==1 and id==a then return {{GetDuration=val(30),GetEnactedTurn=val(20),GetAmount=val(2)}} end
        return {}
    end}}
end}
local h=M.new()
local s=M.read(0,h,true)
assert(#s.people==17 and #s.edges==136 and not s.by[17])
assert(s.grid[0][1].border=="→" and s.grid[1][0].border=="←")
assert(#s.warnings==1 and s.grid[0][1].progress:find("2 х.",1,true))
assert(s.grid[1][2].start==21 and #s.by[1].items==1 and #s.by[1].cities==1)
M.gossip(s,h)
local size=#h.events
M.gossip(s,h)
assert(#h.events==size and h.keys["18|trade deal"])
local reload=M.new()
M.gossip(s,reload)
assert(reload.keys["18|trade deal"])
war=false
M.read(0,h,false)
assert(#h.events>size)
anon=true
assert(#M.read(0,M.new(),true).people==1)
anon=false
local function control()
    return setmetatable({RegisterCallback=function(self,k,f) self[k]=f end,
        SetText=function(self,x) self.text=x end,GetText=function(self) return self.text end,
        SetHide=function(self,b) self.hidden=b end},{__index=function() return noop end})
end
Controls=setmetatable({},{__index=function(t,k) assert(not xmlids or xmlids[k],k) t[k]=control() return t[k] end})
Mouse={eLClick=1,eRClick=2,eMouseEnter=3,eMouseExit=4}
local update
local texts={}
ContextPtr={SetUpdate=function(_,f) update=f end,SetInputHandler=noop,SetShutdown=noop,
    BuildInstanceForControl=function(_,_,a,parent)
        for _,id in ipairs({"Node","Number","Portrait","Link","Mark","Cell","Text","Tint"}) do a[id]=control() end
        if parent==Controls.Rows then table.insert(texts,a.Text) end
    end}
Events=setmetatable({},{__index=function(t,k) t[k]={Add=function(f) t[k].fire=f end,Remove=noop} return t[k] end})
Input={GetActionId=val(100)}
UI={GetColorValue=noop}
include=noop
NotificationTypes={USER_DEFINED_1=7}
NotificationManager={Find=function(id,n)
    assert(id==me)
    return {GetType=val(7),GetMessage=val("LOC_BBC_AID_MIL_TITLE"),GetSummary=val(n==1 and "Civ1 aids Civ2" or "unrelated")}
end}
dofile("UI/BBC_Relations.lua")
Events.LocalPlayerTurnBegin.fire()
update(1)
assert(Controls.Alert.hidden==false)
Controls.Launch[1]()
for i=1,7 do
    Controls["Tab"..i][1]()
    for j=1,10 do Controls.Filter[1]() end
    Controls.Reset[1]()
end
Events.NotificationAdded.fire(1,1)
Events.NotificationAdded.fire(0,2)
Events.NotificationAdded.fire(0,1)
update(1)
Controls.Tab5[1]()
Controls.Reset[1]()
for i=1,3 do Controls.Filter[1]() end
assert(texts[1].text:find("Civ1 aids Civ2",1,true))
Controls.Tab1[1]()
Controls.Focus[1]()
Controls.Compare[1]()
Controls.Tab2[1]()
me=1
update(1)
assert(Controls.Window.hidden and Controls.Alert.hidden)
print("BBC 2.11 relations, diplomacy privacy, history, alerts and seven tabs OK")
