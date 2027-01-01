-- Standalone GS UI smoke test. Never sends operations to a game.
local function noop() end
local function val(x) return function() return x end end
local function rows(t) return setmetatable(t or {},{__call=function(a)
    local i=0 return function() i=i+1 return a[i] end end}) end
local role="GOVERNOR_THE_EDUCATOR"
local promo="GOVERNOR_PROMOTION_EDUCATOR_LIBRARIAN"
GameInfo=setmetatable({
    Governors=rows{{GovernorType=role,Hash=11,Index=1,Name="Pingala",IdentityPressure=8}},
    GovernorPromotions={[promo]={GovernorPromotionType=promo,Hash=42,Name="Library"}},
    GovernorPromotionSets=rows{{GovernorType=role,GovernorPromotion=promo}},
    GovernorPromotionModifiers=rows{{GovernorPromotionType=promo,ModifierId="x"}},
    ModifierArguments=rows{{ModifierId="x",Name="Amount",Value="15"}}
},{__index=function() return rows() end})
local function city(i) return {GetID=val(i),GetOwner=val(0),GetName=val("City"..i),GetX=val(i),GetY=val(1),
    GetCulturalIdentity=val({GetLoyalty=val(8),GetLoyaltyPerTurn=val(-2)})} end
local a,b=city(1),city(2)
local u={GetAssignedCity=val(a),GetType=val(1),IsEstablished=val(true),GetNeutralizedTurns=val(0),
    HasPromotion=val(true),CanAssignToMajorCiv=val(false),GetTurnsToEstablish=val(5)}
local manager={GetGovernorList=function() return true,{u} end,GetGovernorPoints=val(2),GetGovernorPointsSpent=val(1),
    CanEverAppointGovernor=val(true),CanAssignGovernor=val(true),GetAssignedGovernor=function(_,c) if c==a then return u end end}
local me,turn,count=0,3,0
Game={GetLocalPlayer=function() return me end,GetCurrentGameTurn=function() return turn end}
CityManager={GetCity=function(_,i) return ({a,b})[i] end}
PlayerOperations={PARAM_GOVERNOR_TYPE="g",PARAM_PLAYER_ONE="p",PARAM_CITY_DEST="c",ASSIGN_GOVERNOR=10}
Players={[0]={GetGovernors=val(manager),IsMajor=val(true),IsTurnActive=val(true),
    GetReligion=val({GetReligionTypeCreated=val(-1)}),GetCities=val({Members=function() return ipairs({a,b}) end})}}
PlayerConfigurations={[0]={GetCivilizationTypeName=val('Test')}}
GameConfiguration={GetValue=val(false)}
GlobalParameters={}
PlayerManager={GetAliveMinors=val({})}
NotificationTypes={}
Locale={Lookup=function(x) return x end}
dofile("UI/BBC_GovernorModel.lua")
dofile("UI/BBC_GovernorEffects.lua")
local M=BBCGovernors
local inf={CanReceiveInfluence=val(true),GetSuzerain=val(-1),
    GetTokensReceived=function(_,id) assert(id==0) return 1 end}
Players[0].GetDiplomacy=val({HasMet=function(_,id) return id==10 end})
PlayerManager.GetAliveMajorIDs=val({0,1})
PlayerManager.GetAliveMinors=val({{GetID=val(10),GetInfluence=val(inf),GetCities=val({GetCapitalCity=val(city(3))})}})
local masked=M.read(0,false)
assert(masked.minors[1].partial and masked.minors[1].high==0)
PlayerManager.GetAliveMinors=val({})
local s=M.read(0,false)
assert(s.titles==1 and s.cities[1].bare==-10)
local base,total,left=M.amaniplan(8,8,3,true,true,2,100)
assert(base==2 and total==8 and left==1)
local prev,msg=M.alerts(s)
assert(msg~="" and select(2,M.alerts(s,prev))=="")
for i,r in ipairs(s.cities) do
    r.build="Test"
    r.science=i==1 and 23 or 40
    r.culture,r.gpp,r.pop,r.works,r.tourism,r.prod,r.gold,r.faith=0,0,5,0,0,0,0,0
    r.targets,r.near,r.convert,r.pressure,r.districts={},0,0,0,0
end
local gain,loss,delta,miss,pay=M.compare(s,s.list[1],s.cities[2],1,false)
assert(gain==6 and loss==3 and delta==3 and miss==15 and pay==5)
M.read=val(s)
local function control()
    return setmetatable({SetHide=function(self,b) self.hidden=b end,RegisterCallback=function(self,k,f) self[k]=f end,
        SetText=function(self,x) self.text=x end},{__index=function() return noop end})
end
Controls=setmetatable({},{__index=function(t,k) assert(not xmlids or xmlids[k],k) t[k]=control() return t[k] end})
Mouse={eLClick=1,eRClick=2}
local update
ContextPtr={SetUpdate=function(_,f) update=f end,SetInputHandler=noop,SetShutdown=noop,
    BuildInstanceForControl=function(_,name,a)
        for _,id in ipairs({"Cell","Line","Text"}) do a[id]=control() end
    end}
Events=setmetatable({},{__index=function(t,k) t[k]={Add=function(f) t[k].fire=f end,Remove=noop} return t[k] end})
UI={GetColorValue=noop}
ExposedMembers={}
include=noop

UI.RequestPlayerOperation=function(id,k,t)
    assert(id==0 and k==10 and t.c==2 and t.g==1 and t.p==0)
    count=count+1
end
dofile("UI/BBC_Governors.lua")
Events.LocalPlayerTurnBegin.fire()
update(1)
Controls.Launch[1]()
for i=1,7 do Controls["Tab"..i][1]() end
Controls.Tab5[1]()
Controls.City[1]()
Controls.Action5[1]()
Controls.Cancel[1]()
Controls.Yes[1]()
assert(count==0)
Controls.Action5[1]()
turn=4
Controls.Yes[1]()
assert(count==0)
Controls.Action5[1]()
Controls.Yes[1]()
Controls.Yes[1]()
assert(count==1)
me=1
update(1)
assert(Controls.Window.hidden)
print("BBC 2.13 seven tabs, loyalty, envoys, estimates, alerts and confirmation OK")
