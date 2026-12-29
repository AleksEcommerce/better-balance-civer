-- Focused regression for the London template, independent of the random map.
local seed,start=1542964993,52*140+65
local nodes,edges,hills={},{},{}
function include() end
AssignStartingPlots={Create=function() end}
MapConfiguration={GetValue=function() return seed end}
Map={GetGridSize=function() return 140,74 end,GetPlotByIndex=function(i) return nodes[i] end}
Players={[0]={GetStartingPlot=function() return nodes[start] end}}
PlayerManager={GetAliveMajorIDs=function() return {0} end}
PlayerConfigurations={[0]={GetCivilizationTypeName=function() return "CIVILIZATION_ENGLAND" end}}
g_TERRAIN_TYPE_DESERT_MOUNTAIN=2
g_TERRAIN_TYPE_DESERT_HILLS=3
local plot={}
function plot:GetIndex() return self.i end
function plot:IsWater() return self.water end
function plot:GetTerrainType() return self.t end
function plot:IsNaturalWonder() return false end
function plot:IsRiver() return false end
function plot:GetFeatureType() return self.f or -1 end
function plot:GetResourceType() return -1 end
function plot:GetImprovementType() return -1 end
for y=47,54 do
    for x=64,81 do
        local i=y*140+x
        nodes[i]=setmetatable({i=i,t=x>=74 and 2 or 1,water=y==53 and x==65},{__index=plot})
    end
end
nextRiverID=12
_rivers={}
FlowDirectionTypes={FLOWDIRECTION_NORTHWEST="NW",FLOWDIRECTION_SOUTHWEST="SW",FLOWDIRECTION_NORTH="N"}
-- Hex vertices in units of half a tile horizontally and a third row vertically.
local last
local function edge(dir,sx,sy,ex,ey)
    return function(p,on,flow,id)
        assert(on and flow==dir and id==12 and not p.water)
        local y=math.floor(p.i/140)
        local x=2*(p.i%140)+y%2
        if last then assert(last[1]==x+sx and last[2]==3*y+sy,"disconnected river") end
        last={x+ex,3*y+ey}
        edges[#edges+1]={p.i,dir}
    end
end
AreaBuilder={Recalculate=function() end}
TerrainBuilder={
    SetNEOfRiver=edge("NW",0,-2,-1,-1),
    SetNWOfRiver=edge("SW",1,-1,0,-2),
    SetWOfRiver=edge("N",1,-1,1,1),
    SetTerrainType=function(p,t) assert(t==3 and p.t==2); hills[p.i]=true end,
    AnalyzeChokepoints=function() end
}
dofile("Maps/BBC_ThreeContinents.lua")
local apply
for i=1,20 do
    local name,f=debug.getupvalue(AssignStartingPlots.Create,i)
    if name=="londonTemplate" then apply=f end
end
assert(apply)
seed=1
apply()
seed=1542964993
start=start+1
apply()
start=start-1
nodes[52*140+75].f=8
apply()
assert(#edges==0 and not next(hills))
nodes[52*140+75].f=nil
apply()
assert(#edges==13 and edges[13][1]==start and nextRiverID==13)
assert(last[1]==131 and last[2]==157)
local n=0
for _ in pairs(hills) do n=n+1 end
assert(n==17 and not hills[54*140+73])
print("PASS: London river continuity, mouth, passes and seed/terrain guards")
return edges,hills
