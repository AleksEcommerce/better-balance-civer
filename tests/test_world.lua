-- Run from BBC root in Lua 5.3+. UI harness may supply xmlids.
dofile("UI/BBC_WorldModel.lua")
local M=BBCWorld
local function val(x) return function() return x end end
local function noop() end
local function iter(t) return function() local i=0 return function() i=i+1 return t[i] end end end
local me,t,anon,met,power=0,30,false,16,300
local majors={}
Players,PlayerConfigurations,PlayersVisibility={},{},{}
GameConfiguration={GetValue=function() return anon end}
GlobalParameters={TOURISM_TOURISM_TO_MOVE_CITIZEN=200,DIPLOMATIC_VICTORY_POINTS_REQUIRED=20}
Locale={Lookup=function(k,a,b)
    if a then return "Туризм: "..a.." (сейчас)[NEWLINE]Туризм: "..b.." (всего)[NEWLINE]" end
    return k
end}
GameInfo={Civics=iter({{Index=2}}),Buildings=iter({{IsWonder=true,Index=1}}),
    ScoringCategories=iter({{Index=0,Multiplier=1,CategoryType="CATEGORY_WONDER",Name="Wonder"}}),
    Alliances={ALLIANCE_MILITARY={Index=3}},Projects={PROJECT_LAUNCH_EXOPLANET_EXPEDITION={Index=4}}}
Game={GetLocalPlayer=function() return me end,GetCurrentGameTurn=function() return t end,IsVictoryEnabled=val(true),
    GetGreatPeople=val({GetPastTimeline=val({{Claimant=1}})}),GetEras=val({GetPlayerCurrentScore=val(45)}),
    GetPlayers=function() return majors end,GetReligion=val({GetName=val("Faith")})}
PlayerManager={GetAliveMajors=val(majors),GetWasEverAliveMajorsCount=val(17)}
BBCLogistics={read=val({by={[1]={n=2}}})}
local tip=Locale.Lookup("",50,3350)
for i=0,16 do
    local stats={GetNumTechsResearched=val(i+3),GetMilitaryStrengthWithoutTreasury=function() return i==1 and power or 350 end,
        GetTourism=val(40),GetDiplomaticVictoryPoints=val(i),GetNumCitiesFollowingReligion=val(1),
        GetScienceVictoryPoints=val(32),GetScienceVictoryPointsTotalNeeded=val(50),
        GetScienceVictoryPointsPerTurn=val(2),GetNumProjectsAdvanced=val(1)}
    local culture={GetTouristsTo=val(12),GetStaycationers=val(i+20),GetTouristsFrom=val(0),IsDominantOver=val(false),
        GetCultureYield=val(i+40),GetTouristsFromTooltip=val(tip),HasCivic=val(true)}
    local city={GetName=val("City"),IsOriginalCapital=val(true),GetOriginalOwner=val(i),GetX=val(i),GetY=val(0),
        GetPopulation=val(7),GetReligion=val({GetMajorityReligion=val(1)}),GetBuildings=val({HasBuilding=val(true)})}
    Players[i]={GetTeam=val(i),GetID=val(i),IsMinor=val(false),IsMajor=val(true),IsTurnActive=val(true),
        GetCities=val({Members=function() return ipairs({city}) end}),GetStats=val(stats),GetCulture=val(culture),
        GetTechs=val({GetScienceYield=val(12+i)}),GetScore=val(55+i),GetCategoryScore=val(10),
        GetDiplomacy=val({HasMet=function(_,id) return id<=met end,IsAtWarWith=val(false),HasOpenBordersFrom=val(true),GetAllianceType=val(-1)}),
        GetReligion=val({GetFaithYield=val(39),GetReligionTypeCreated=val(i==1 and 1 or -1),GetReligionInMajorityOfCities=val(1)})}
    PlayerConfigurations[i]={GetCivilizationShortDescription=val("Civ"..i),IsHuman=val(i<=2)}
    PlayersVisibility[i]={IsVisible=function(_,x) return x==1 end}
    table.insert(majors,Players[i])
end
local s=M.read(0,true)
assert(s.by[0][10]==1 and not s.by[2][10] and not s.by[2].own and not s.by[2].left)
assert(s.by[1].own)
assert(#s.rows==17 and s.by[0].need==37 and s.by[1].converted==17)
assert(s.by[1].mod==25 and s.by[1].next==1 and s.by[1].eta==9 and s.by[1].trading)
assert(s.by[1][20]==1 and s.by[2][11]==nil and s.by[2][21]==nil)
assert(not M.forecast("bad 50 3350",40,0,3400))
met=15
assert(M.read(0,true).by[0].need==nil)
met=16
anon=true
assert(#M.read(0,true).rows==1)
anon=false
local disabled=Game.IsVictoryEnabled
Game.IsVictoryEnabled=val(false)
local off=M.read(0,false)
assert(#off.enabled==0 and M.capture(off,M.new())=="")
Game.IsVictoryEnabled=disabled
local h=M.new()
h.watch[1]=true
assert(M.capture(s,h)~="" and M.capture(s,h)=="")
t,power=39,330
M.capture(M.read(0,false),h)
t,power=40,450
s=M.read(0,false)
local news=M.capture(s,h)
assert(news:find("+50%",1,true) and news:find("обошла",1,true))
assert(M.capture(s,h)=="" and M.delta(h,s.by[1],4,t,10)==150)
assert(not M.delta(h,s.by[1],4,t,25))
local function control()
    return setmetatable({SetOffsetVal=function(self,x,y) self.y=y end,SetHide=function(self,b) self.hidden=b end,RegisterCallback=function(self,k,f) self[k]=f end,
        SetColor=function(self,x) self.tint=x end, SetText=function(self,x) self.text=x end},{__index=function() return noop end})
end
Controls=setmetatable({},{__index=function(t,k) assert(not xmlids or xmlids[k],k) t[k]=control() return t[k] end})
Mouse={eLClick=1,eRClick=2}
local update,lines
lines=0
ContextPtr={SetUpdate=function(_,f) update=f end,SetInputHandler=noop,SetShutdown=noop,
    BuildInstanceForControl=function(_,name,a)
        if name=="BBC_WLine" then lines=lines+1 end
        for _,id in ipairs({"Cell","Segment","Line","Text","Key","Root","One","Two","Stack"}) do a[id]=control() end
    end}
Events=setmetatable({},{__index=function(t,k) t[k]={Add=function(f) t[k].fire=f end,Remove=noop} return t[k] end})
UI={GetColorValue=function(r,g,b) return {r,g,b} end}
ExposedMembers={}
include=noop
dofile("UI/BBC_World.lua")
Events.LocalPlayerTurnBegin.fire()
update(1)
t=t+1
Controls.Launch[1]()
for i=1,7 do
    Controls["Tab"..i][1]()
    if i==3 then assert(lines>0) end
    for j=1,22 do Controls.Metric[1]() end
    Controls.Watch[1]()
    Controls.Pick[1]()
    Controls.Period[2]()
    Controls.Update[1]()
    if i==6 then for j=1,6 do Controls.Metric[1]() end end
end
local a={PlayerData={[0]={FirstTiebreakScore=20,SecondTiebreakScore=40}},PlayerCount=1}
local others={}
PopulateOverallInstance=function(inst,k)
    PopulateOverallPlayerIconInstance(inst,k,a,48)
    for i=1,16 do
        others[i]=others[i] or {CivIconBackingFaded=control()}
        PopulateOverallPlayerIconInstance(others[i],k,a,36)
    end
end
PopulateOverallTeamIconInstance=noop
PopulateOverallPlayerIconInstance=noop
dofile("UI/BBC_WorldBridge.lua")
local native=control()
native.GetSizeY=val(72)
local inst={TopPlayer=control(),ButtonBG=control(),PlayerStack=native}
PopulateOverallInstance(inst,"VICTORY_TECHNOLOGY","")
assert(inst.PlayerStack==native and native.hidden==false and others[16].BBCValues)
assert(others[8].BBCValues.Root.y==-34 and others[9].BBCValues.Root.y==39)
assert(inst.BBCValues.One.text=="20" and inst.BBCValues.Two.text=="40")
local blue=inst.BBCValues.Two.tint
assert(blue[3]>blue[2] and blue[2]>blue[1] and native.y==117)
assert(others[16].BBCValues.Two.tint==blue and inst.BBCValues.One.tint~=blue)
PopulateOverallInstance(inst,"VICTORY_CONQUEST","")
local red=others[1].BBCValues.Two.tint
assert(red[1]>red[2] and red[1]>red[3])
GlobalParameters=GlobalParameters or {}
PopulateOverallInstance(inst,"VICTORY_DIPLOMATIC","")
local green=inst.BBCValues.One.tint
assert(green[2]>green[1] and green[2]>green[3])
a.PlayerCount=2
a.PlayerData[1]={}
a.FirstTeamTiebreakScore=15
a.SecondTeamTiebreakScore=25
PopulateOverallInstance(inst,"VICTORY_CULTURE","")
assert(inst.BBCValues.One.text=="15")
local purple=others[16].BBCValues.Two.tint
assert(purple[3]>purple[1] and purple[1]>purple[2])
anon=true
PopulateOverallInstance(inst,"VICTORY_CULTURE","")
assert(inst.BBCValues.Root.hidden and others[16].BBCValues.Root.hidden)
me=1
update(1)
assert(Controls.Window.hidden)
print("BBC 2.12 summary, team, alerts, history, tourism, privacy and seven tabs OK")
