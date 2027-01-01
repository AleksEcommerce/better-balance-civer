-- Non-game regression checks for the local great people advisor.
local function noop() end
local function val(x) return function() return x end end
local function rows(t)
    return setmetatable(t or {},{__call=function(a)
        local i=0 return function() i=i+1 return a[i] end end})
end
local class={AvailableInTimeline=true,Index=1,GreatPersonClassType="SCIENTIST",Name="Scientists"}
local era={Index=1,Name="Ancient"}
GameInfo=setmetatable({
    GreatPersonClasses=rows{class,SCIENTIST=class},Eras=rows{era,OLD=era},
    GreatPersonIndividuals=rows{
        {Index=1,GreatPersonClassType="SCIENTIST",EraType="OLD",Name="A",GreatPersonIndividualType="A"},
        {Index=2,GreatPersonClassType="SCIENTIST",EraType="OLD",Name="B",GreatPersonIndividualType="B"},
        {Index=3,GreatPersonClassType="SCIENTIST",EraType="OLD",Name="C",GreatPersonIndividualType="C"}},
    Building_GreatPersonPoints=rows{{GreatPersonClassType="SCIENTIST",BuildingType="LAB",PointsPerTurn=3}},
    Buildings={LAB={Name="Lab",Index=1}},
    GovernorPromotions={GOVERNOR_PROMOTION_EDUCATOR_GRANTS={Hash=8}},
    ModifierArguments=rows{{ModifierId="EDUCATOR_INCREASE_CITY_GREAT_PERSON_POINT_BONUS",Name="Amount",Value="100"}}
},{__index=function() return rows() end})
local me,anon=0,false
local city={GetName=val("London"),GetX=val(1),GetY=val(2),GetDistricts=val({Members=function() return ipairs({}) end}),
    GetBuildings=val({HasBuilding=val(true),IsPillaged=val(false)}),GetBuildQueue=val({GetCurrentProductionTypeHash=val(0)})}
local gp={GetTimeline=val({{Individual=1,Cost=600}}),GetPastTimeline=val({{Individual=2,Claimant=1,TurnGranted=13}}),
    GetEarnConditionsText=noop,CanRecruitPerson=val(false),CanPatronizePerson=val(true),GetPatronizeCost=val(50)}
Players={}
for i=0,2 do
    Players[i]={GetID=val(i),IsMajor=val(true),IsTurnActive=val(true),GetDiplomacy=val({HasMet=function(_,id) return id==1 end}),
        GetGreatPeoplePoints=function() assert(i~=2) return {GetPointsTotal=val(i==0 and 420 or 475),GetPointsPerTurn=val(i==0 and 30 or 15)} end,
        GetGovernors=val({GetAssignedGovernor=val({HasPromotion=val(true),IsEstablished=val(true)})}),
        GetCulture=val({GetNumPolicySlots=val(0)}),GetCities=val({Members=function() return ipairs({city}) end})}
end
Game={GetLocalPlayer=function() return me end,GetPlayers=val({Players[0],Players[1],Players[2]}),GetGreatPeople=val(gp)}
GameConfiguration={GetValue=function() return anon end}
PlayerConfigurations={[1]={GetCivilizationShortDescription=val("Rival")}}
Locale={Lookup=function(x) return x end,ToLower=string.lower}
IconManager={FindIconAtlas=noop}
YieldTypes={GOLD=1,FAITH=2}
dofile("UI/BBC_PeopleModel.lua")
local M=BBCPeople
assert(M.eta(10,10,0)==0 and not M.eta(10,5,0))
local s=M.read(0)
assert(#s.live==1 and #s.people==3 and #s.history==1)
local v=s.live[1]
assert(v.mine.turns==6 and v.race[2].turns==9 and not v.risk and v.match[1])
local _,risk=M.race({{id=0,name="A",points=0,rate=1},{id=1,name="B",points=9,rate=1}},0,10)
assert(risk)
local p={alert=true,flags={},stars={A=true}}
assert(M.alerts(s,p)~="" and M.alerts(s,p)=="")
anon=true
local private=M.read(0)
assert(#private.history==0 and #private.live[1].race==1)
anon=false
local cities,actual,sum=M.cities(0,class)
assert(actual==30 and sum==6 and cities[1].base==3)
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


dofile("UI/BBC_PeopleTabs.lua")
dofile("UI/BBC_People.lua")
Controls.Launch[1]()
for i=1,7 do
    Controls["Tab"..i][1]()
    Controls.Next[1]()
    Controls.Prev[1]()
    Controls.Pick[2]()
end
Controls.Row1[1]()
Controls.Tab3[1]()
Controls.Class[1]()
Controls.Era[1]()
Controls.Clear[1]()
Controls.Row1[1]()
Controls.Star[1]()
Controls.Tab4[1]()
assert(not Controls.Row1.hidden)
Controls.Totals[1]()
Controls.Player[2]()
assert(not Controls.Row1.hidden)
-- Exercise the same registry extension used by the game and CQUI.
local dashboard=Controls
local bar,items,registry=nil,{},{}
local function widget(key)
    assert(not xmlids or xmlids[key],key)
    local c=control()
    c.SetColor=function(self,x) self.tint=x end
    return c
end
ContextPtr.BuildInstanceForControl=function(_,name,out,parent)
    if name=="BBC_GPRoster" then
        bar=out
        setmetatable(out,{__index=function(t,k) t[k]=widget(k) return t[k] end})
        out.GPQuery.GetText=function(self) return rawget(self,"text") or "" end
        out.GPQuery.RegisterStringChangedCallback=function(self,fn) self.changed=fn end
    else
        assert(name=="BBC_GPRosterRow" and parent==bar.GPList)
        for _,id in ipairs({"GPButton","GPWho","GPWhen","GPResult"}) do out[id]=widget(id) end
        table.insert(items,out)
    end
end
UI.GetColorValueFromHexLiteral=function(x) return x end
Controls={PopupContainer={GetSizeY=val(700)},PeopleScroller=control(),RecruitedArea=control()}
local addCount=0
function AddCustomTabs() addCount=addCount+1 end
function AddTabInstance(key,fn) table.insert(registry,{key=key,fn=fn}) end
function ResetTabButtons() end
function SetTabButtonsSelected() end
function ResetGreatPeopleInstances() end
function Refresh(fn) fn() end
dofile("UI/GreatPeoplePopup_BBC.lua")
AddCustomTabs()
assert(addCount==1 and #registry==3)
registry[1].fn({})
assert(Controls.PeopleScroller.hidden and Controls.RecruitedArea.hidden and not bar.GPBody.hidden)
assert(items[1].GPResult.text=="Текущий кандидат")
assert(items[2].GPResult.text:find("Rival") and items[2].GPResult.text:find("13"))
assert(items[3].GPResult.text=="Возможный кандидат")
assert(items[1].GPResult.tint~=items[2].GPResult.tint)
items[3].GPButton[2]()
bar.GPQuery:SetText("b") bar.GPQuery.changed()
assert(items[1].person.id==2 and items[2].GPButton.hidden)
bar.GPClear[1]()
registry[2].fn({})
assert(bar.GPBio.text:find("Rival") and bar.GPBio.text:find("420"))
registry[3].fn({})
assert(items[1].person.id==1 and items[2].person.id==3)
anon=true
registry[1].fn({})
assert(not items[2].GPResult.text:find("Rival"))
anon=false
ResetTabButtons()
assert(bar.GPBody.hidden)
Controls=dashboard
me=1
update(1)
assert(Controls.Window.hidden and Controls.Alert.hidden)
print("BBC 2.14 seven tabs, race, grants, history, alerts and privacy OK")
