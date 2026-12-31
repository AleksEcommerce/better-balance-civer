local flag,turn,hits,revealed,begin=nil,1,0,false,nil
local script="BBC_Template3.lua"
Game={GetCurrentGameTurn=function() return turn end}
GameConfiguration={GetStartTurn=function() return 1 end}
MapConfiguration={GetValue=function(k)
    if k=="MAP_SCRIPT" then return script end
    return flag
end}
local player={
    GetID=function() return 0 end, IsHuman=function() return true end,
    GetProperty=function() return revealed end,
    SetProperty=function(_,k,v) revealed=v end,
    GetStartingPlot=function() return {GetIndex=function() return 0 end} end
}
PlayerManager={GetAliveMajors=function() return {player} end}
PlayersVisibility={[0]={ChangeVisibilityCount=function(_,i,n) hits=hits+1 end}}
Map={GetGridSize=function() return 140,74 end, GetPlotDistance=function() return 100 end}
Events={TurnBegin={Add=function(f) begin=f end}}
dofile("initial_vision.lua")
for _,v in ipairs({0,false,"0","false"}) do flag=v begin() end
assert(hits==0 and not revealed)
flag=true
begin()
begin()
assert(hits==20720 and revealed)
revealed=false
turn=2
begin()
assert(hits==20720)
turn=1
script="BBC_Template2.lua"
flag=false
begin()
assert(hits==41440)
print("PASS: optional template 3 reveal and unchanged template 2")
