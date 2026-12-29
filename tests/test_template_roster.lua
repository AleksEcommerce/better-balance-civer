-- Simulate HostGame before Network.HostGame, including MPH's eight-slot limit.
GameStateTypes = {GAMESTATE_PREGAME=1}
SlotStatus = {SS_TAKEN=3, SS_COMPUTER=2}
LeaderRandomPoolTypes = {LEADER_RANDOM_POOL_DEFAULT=0}
local state, session, map, count, minors, popup = 1, false, "other", 8, 12, false
GameConfiguration = {
    GetGameState=function() return state end,
    GetHiddenPlayerCount=function() return 0 end,
    SetParticipatingPlayerCount=function(n) count=n end,
    GetParticipatingPlayerIDs=function()
        local ids={}
        for i=1,count do ids[i]=i-1 end
        return ids
    end,
    SetValue=function(k,n) assert(k=="CITY_STATE_COUNT") minors=n end,
    GetValue=function(k) assert(k=="CITY_STATE_COUNT") return minors end
}
MapConfiguration={GetValue=function(k) assert(k=="MAP_SCRIPT") return map end}
Network={IsInSession=function() return session end, BroadcastGameConfig=function() BBC_TemplateRefresh() end}
LuaEvents={MultiplayerPopup=function() popup=true end}
local list={}
for name in string.gmatch("JOHNSON RB_LUK STR_UKRAINE_VOLODYMYR_ZELENSKYY MOON ROUHANI BOLSONARO MACRON ERDOGAN SALMAN MODI KIM PUTIN XI MERKEL TRUMP NETANYAHU ABE","%S+") do
    list[#list+1]={LeaderType="LEADER_"..name,LeaderName=name}
end
function CachedQuery() return list end
PlayerConfigurations={}
for id=0,16 do
    local p={status=id==0 and 3 or 0,pool=1}
    for _,field in ipairs({"LeaderName","LeaderTypeName","LeaderRandomPoolID","SlotStatus"}) do
        p["Get"..field]=function(self) return self[field] end
        p["Set"..field]=function(self,v) self[field]=v end
    end
    p.SlotStatus,p.LeaderRandomPoolID=p.status,p.pool
    function p:SetMajorCiv() self.major=true end
    PlayerConfigurations[id]=p
end
dofile("UI/Template1/BBC_TemplateRoster.lua")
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
map="other"
BBC_TemplateRefresh()
assert(PlayerConfigurations[2].LeaderTypeName==nil and PlayerConfigurations[2].LeaderRandomPoolID==1)
map="BBC_Template1.lua"
table.remove(list,3)
assert(not BBC_TemplateConfirm() and popup)
print("PASS: Template 1 multiplayer setup")
