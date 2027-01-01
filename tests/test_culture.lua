-- Local fixtures only. No operations are sent to the game.
local function noop() end
local function val(x) return function() return x end end
local function rows(t)
    return setmetatable(t or {},{__call=function(a)
        local i=0 return function() i=i+1 return a[i] end end})
end
local me,turn,count=0,30,0
local land,port="GREATWORKOBJECT_LANDSCAPE","GREATWORKOBJECT_PORTRAIT"
local slot="GREATWORKSLOT_ART"
local works=rows()
local artists={}
for i=1,7 do
    local artist="a"..i
    artists[artist]={Name=artist,GreatPersonIndividualType=artist,Index=i}
    artists[i]=artists[artist]
    works[i]={GreatWorkType="w"..i,GreatPersonIndividualType=artist,GreatWorkObjectType=(i==3 or i==5 or i==6) and port or land,
        Name="work"..i,Tourism=2}
end
works[8]={GreatWorkType="w8",GreatPersonIndividualType="a7",GreatWorkObjectType=port,Name="work8",Tourism=2}
GameInfo=setmetatable({Buildings=rows{{BuildingType="BUILDING_MUSEUM_ART",Name="Art",Index=1,PrereqDistrict="DISTRICT_THEATER"}},
    GreatWorks=works,GreatPersonIndividuals=artists,Yields={YIELD_CULTURE={Index=1}},
    GreatWorkSlotTypes=rows{{GreatWorkSlotType=slot}},GreatWorkObjectTypes=rows{{GreatWorkObjectType=land,Name="Land"}},
    Building_GreatWorks=rows{{BuildingType="BUILDING_MUSEUM_ART",GreatWorkSlotType=slot,ThemingTourismMultiplier=100,ThemingUniquePerson=1,ThemingSameObjectType=1}},
    GreatWork_ValidSubTypes=rows{{GreatWorkSlotType=slot,GreatWorkObjectType=port},{GreatWorkSlotType=slot,GreatWorkObjectType=land}}
},{__index=function() return rows() end})
local contents={{1,2,3},{4,5,6}}
local cities={}
for i=1,2 do
    local b={HasBuilding=val(true),GetNumGreatWorkSlots=val(3),GetGreatWorkSlotType=val(1),
        GetGreatWorkInSlot=function(_,_,j) return contents[i][j+1] end,
        GetGreatWorkTypeFromIndex=function(_,id) return id end,GetTurnFromIndex=val(0),
        IsBuildingThemedCorrectly=val(false),IsPillaged=val(false),GetBuildingYieldFromGreatWorks=val(6),
        GetBuildingTourismFromGreatWorks=function(_,religious) return religious and 0 or 6 end}
    cities[i]={GetOwner=val(0),GetID=val(i),GetName=val("City"..i),GetBuildings=val(b)}
end
Locale={Lookup=function(x) return x end,ToLower=string.lower}
Game={GetLocalPlayer=function() return me end,GetCurrentGameTurn=function() return turn end,
    GetGreatPeople=val({GetTimeline=val({{Individual=7,Class=1,Cost=100}})})}
Players={[0]={IsMajor=val(true),IsTurnActive=val(true),GetCities=val({Members=function() return ipairs(cities) end}),
    GetGreatPeoplePoints=val({GetPointsPerTurn=val(2),GetPointsTotal=val(80)})}}
GlobalParameters={}
PlayerOperations=setmetatable({},{__index=function(_,k) return k end})
dofile("UI/BBC_CultureModel.lua")
local M=BBCCulture
local s=M.read(0,{})
assert(s.count==6 and s.cities[1].tour==6 and s.rooms[1].score==2)
local steps=M.plan(s)
assert(#steps==1 and steps[1].tour==12 and s.slots[3].w.id==3)
local t=M.ticket(s,steps[1])
assert(M.params(s,t).PARAM_SLOT==2)
-- Same two selected works but the third work now repeats the incoming artist.
contents[1][1]=7
works[7].GreatPersonIndividualType="a4"
assert(not M.params(M.read(0,{}),t))
contents[1][1]=1
works[7].GreatPersonIndividualType="a7"
contents[2][2]=8
assert(not M.params(M.read(0,{}),t))
contents[2][2]=5
assert(M.params(M.read(0,{}),t).PARAM_SLOT==2)
assert(not M.params(M.read(0,{[4]=true}),t))
local prev=M.alerts(s,nil,M.future(s))
assert(select(2,M.alerts(s,prev,M.future(s)))=="")
contents[1][3]=-1
local empty=M.read(0,{})
assert(not M.params(empty,t) and empty.free==1)
assert(M.future(empty)[1].short) -- two possible works, only one compatible slot
contents[1][3]=3
turn=1
assert(#M.plan(M.read(0,{}))==0)
turn=30
s.rooms[1].themed=true
assert(#M.plan(s)==0)
local relic="GREATWORKOBJECT_ARTIFACT"
local dig={museum="dig",slots={}}
for i=1,3 do dig.slots[i]={b=dig,w={kind=relic,group="ERA_A",who=i,genre="A"}} end
assert(M.score(dig)==3)
dig.slots[3].w.who=1
assert(M.score(dig)==2)
dig.slots[3].w.who=3
dig.slots[3].w.group="ERA_B"
assert(M.score(dig)==2)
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



UIManager={GetScreenSizeVal=function() return 1920,1200 end}
UI.RequestPlayerOperation=function(id,k,p)
    assert(id==0 and k=="MOVE_GREAT_WORK" and p.PARAM_SLOT==2)
    count=count+1
end
dofile("UI/BBC_Culture.lua")
Events.LocalPlayerTurnBegin.fire()
update(1)
assert(not Controls.CultureEntry.hidden)
Controls.CultureEntry[1]()
assert(Controls.CultureEntry.hidden)
for i=1,7 do Controls["Tab"..i][1]() end
Controls.Tab3[1]()
Controls.Action[1]()
Controls.Cancel[1]()
Controls.Yes[1]()
assert(count==0)
Controls.Action[1]()
turn=31
Controls.Yes[1]()
assert(count==0)
Controls.Action[1]()
Controls.Yes[1]()
Controls.Yes[1]()
assert(count==1)
me=1
update(1)
assert(Controls.Window.hidden)
print("BBC 2.15 seven tabs, double theme, capacity, pins, stale turns and single-step confirmation OK")
