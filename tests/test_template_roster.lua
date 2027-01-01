-- Simulate HostGame before Network.HostGame, including MPH's eight-slot limit.
GameStateTypes = {GAMESTATE_PREGAME=1}
SlotStatus = {SS_CLOSED=0, SS_TAKEN=3, SS_COMPUTER=2}
LeaderRandomPoolTypes = {LEADER_RANDOM_POOL_DEFAULT=0}
local state, session, map, count, minors, popup = 1, false, "other", 8, 12, false
local clans=true
local excluded={}
GameConfiguration = {
    GetGameState=function() return state end,
    GetHiddenPlayerCount=function() return 0 end,
    SetParticipatingPlayerCount=function(n) count=n end,
    GetParticipatingPlayerIDs=function()
        local ids={}
        for i=1,count do ids[i]=i-1 end
        return ids
    end,
    SetValue=function(k,n) if k=="EXCLUDE_CITY_STATES" then excluded=n return end assert(k=="CITY_STATE_COUNT") minors=n end,
    GetValue=function(k) if k=="GAMEMODE_BARBARIAN_CLANS" then return clans end if k=="EXCLUDE_CITY_STATES" then return excluded end assert(k=="CITY_STATE_COUNT") return minors end
}
MapConfiguration={GetValue=function(k) if k=="RANDOM_SEED" then return 12345 end assert(k=="MAP_SCRIPT") return map end}
Network={IsInSession=function() return session end}
LuaEvents={MultiplayerPopup=function() popup=true end}
local list={}
for name in string.gmatch("JOHNSON RB_LUK STR_UKRAINE_VOLODYMYR_ZELENSKYY MOON ROUHANI BOLSONARO MACRON ERDOGAN SALMAN MODI KIM PUTIN XI MERKEL TRUMP NETANYAHU ABE","%S+") do
    list[#list+1]={LeaderType="LEADER_"..name,LeaderName=name}
end
local cities={{CivilizationType="CIVILIZATION_AUCKLAND"}}
cities[2]={CivilizationType="CIVILIZATION_CARDIFF"}
for i=3,48 do cities[i]={CivilizationType="CIVILIZATION_TEST_"..i} end
function CachedQuery(_,domain) return domain=="Expansion2CityStates" and cities or list end
PlayerConfigurations={}
for id=0,61 do
    local p={status=id==0 and 3 or 0,pool=1}
    for _,field in ipairs({"LeaderName","LeaderTypeName","LeaderRandomPoolID","SlotStatus"}) do
        p["Get"..field]=function(self) return self[field] end
        p["Set"..field]=function(self,v) self[field]=v end
    end
    p.SlotStatus,p.LeaderRandomPoolID=p.status,p.pool
    function p:SetMajorCiv() self.major=true end
    PlayerConfigurations[id]=p
end
-- Run the real HostGame block twice, as on return from a game.
local file=assert(io.open("UI/Template1/hostgame.lua","r"))
local source=file:read("*a")
file:close()
assert(not source:find('include("BBC_TemplateRoster")',1,true))
local block=assert(source:match("%-%- BBC roster begin(.-)%-%- BBC roster end"))
local openScreen=assert(load(block.."\nreturn BBC_TemplateRefresh, BBC_TemplateConfirm"))
local refresh,confirm=openScreen()
Network.BroadcastGameConfig=function()
    refresh()
    for id=17,61 do
        local p=PlayerConfigurations[id]
        if p.SlotStatus==SlotStatus.SS_COMPUTER then p.LeaderTypeName=nil end
    end
end
local BBC_TemplateRefresh,BBC_TemplateConfirm=refresh,confirm
BBC_TemplateRefresh()
assert(count==8 and minors==12)
map="BBC_Template1.lua"
state=2
assert(BBC_TemplateConfirm() and count==8)
state,session=1,true
BBC_TemplateRefresh()
assert(count==8)
session=false
BBC_TemplateRefresh()
assert(count==17 and minors==24)
for i,row in ipairs(list) do
    local p=PlayerConfigurations[i-1]
    assert(p.major and p.LeaderTypeName==row.LeaderType and p.LeaderRandomPoolID==0)
    assert(p.SlotStatus==(i==1 and 3 or 2))
end
count,minors,PlayerConfigurations[13].LeaderTypeName=8,10,nil
assert(BBC_TemplateConfirm() and count==17 and minors==24 and PlayerConfigurations[13].LeaderTypeName=="LEADER_MERKEL")
assert(#excluded==0)
excluded={"CIVILIZATION_AUCKLAND"}
map="BBC_Template2.lua"
BBC_TemplateRefresh()
assert(#excluded==1 and BBC_TemplateConfirm() and #excluded==24 and minors==24)
local seen={}
for _,c in ipairs(excluded) do
    assert(c~="CIVILIZATION_AUCKLAND" and c~="CIVILIZATION_CARDIFF" and not seen[c])
    seen[c]=true
end
local first=table.concat(excluded,",")
assert(BBC_TemplateConfirm() and table.concat(excluded,",")==first)
dofile("Maps/BBC_Template3Data.lua")
for i,row in ipairs(BBC_Template3Data.minors) do cities[i]={CivilizationType=row[1]} end
map="BBC_Template3.lua"
count,minors=8,10
BBC_TemplateRefresh()
local function checkDraw(reserveCount)
    assert(count==17 and minors==24 and #excluded==24)
    Network.BroadcastGameConfig(true)
    local blocked,expected,seen={},{},{}
    for _,c in ipairs(excluded) do blocked[c]=true end
    for _,row in ipairs(BBC_Template3Data.minors) do expected[row[1]]=true end
    local eligible=0
    for _,row in ipairs(cities) do
        local c=row.CivilizationType
        if not blocked[c] then
            assert(expected[c])
            eligible=eligible+1
        end
    end
    assert(eligible==24)
    for id=17,61 do
        local p=PlayerConfigurations[id]
        if id>40 and id<=40+reserveCount then
            assert(p.SlotStatus==5 and not seen[p.LeaderTypeName])
            local civ=p.LeaderTypeName:gsub("^LEADER_MINOR_CIV_","CIVILIZATION_")
            assert(blocked[civ] and not expected[civ])
            seen[p.LeaderTypeName]=true
        else
            assert(p.SlotStatus==SlotStatus.SS_CLOSED and not p.LeaderTypeName)
        end
    end
end
assert(BBC_TemplateConfirm())
checkDraw(21)
assert(BBC_TemplateConfirm())
checkDraw(21)
clans=false
assert(BBC_TemplateConfirm())
checkDraw(0)
local beira=table.remove(cities,24)
assert(not BBC_TemplateConfirm())
assert(count==8 and minors==12 and PlayerConfigurations[13].SlotStatus==0)
assert(PlayerConfigurations[41].SlotStatus==0 and #excluded==1)
table.insert(cities,24,beira)
assert(BBC_TemplateConfirm())
map="other"
BBC_TemplateRefresh()
for id=17,61 do assert(PlayerConfigurations[id].SlotStatus==0) end
assert(#excluded==1 and excluded[1]=="CIVILIZATION_AUCKLAND")
assert(count==8 and minors==12 and PlayerConfigurations[13].SlotStatus==SlotStatus.SS_CLOSED)
assert(PlayerConfigurations[0].SlotStatus==SlotStatus.SS_TAKEN)
-- Do not overwrite the next map's own counts.
map="BBC_Template1.lua"
BBC_TemplateRefresh()
count,minors,map=10,16,"other"
BBC_TemplateRefresh()
assert(count==10 and minors==16)
count,minors=8,12
for i=1,16 do PlayerConfigurations[i].SlotStatus=0 end
assert(PlayerConfigurations[2].LeaderTypeName==nil and PlayerConfigurations[2].LeaderRandomPoolID==1)
-- Return from a network game while the configuration database is reloading.
session=true
BBC_TemplateRefresh()
session=false
assert(_G.BBC_TemplateRefresh==nil and _G.BBC_TemplateConfirm==nil)
BBC_TemplateRefresh,BBC_TemplateConfirm=openScreen()
refresh=BBC_TemplateRefresh
map="BBC_Template3.lua"
clans=true
BBC_TemplateRefresh()
assert(BBC_TemplateConfirm() and PlayerConfigurations[41].SlotStatus==5)
map="BBC_Template2.lua"
local query=CachedQuery
CachedQuery=function() error("simulated configuration reload") end
popup=false
BBC_TemplateRefresh()
assert(not popup)
assert(not BBC_TemplateConfirm() and popup)
assert(count==8 and minors==12 and PlayerConfigurations[41].SlotStatus==0)
CachedQuery=query
popup=false
assert(BBC_TemplateConfirm() and not popup and count==17 and minors==24 and #excluded==24)
map="BBC_Template1.lua"
table.remove(list,3)
assert(not BBC_TemplateConfirm() and popup)
print("PASS: three multiplayer templates and Auckland/Cardiff selection")
