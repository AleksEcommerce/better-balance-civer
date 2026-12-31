-- Map generation smoke test. Lua 5.3 with a small deterministic hex grid.
function include(name)
    if name=="BBC_Template2Data" then dofile("Maps/"..name..".lua") end
end
g_PLOT_TYPE_LAND,g_PLOT_TYPE_OCEAN,g_PLOT_TYPE_HILLS,g_PLOT_TYPE_MOUNTAIN=1,2,3,4
dofile("Maps/BBC_Template2.lua")
local D=BBC_Template2Data
local W,H=140,74
local nodes,active,seed,called
local function at(x,y) if y>=0 and y<H then return nodes[y*W+x%W] end end
local function delta(dx,dy,odd)
    local ax=dx-math.floor((dy+odd)/2)
    return math.max(math.abs(ax),math.abs(dy),math.abs(ax+dy))
end
local function dist(i,j)
    local a,b=nodes[i],nodes[j]
    return delta((b.x-a.x+70)%140-70,b.y-a.y,a.y%2)
end
Map={GetGridSize=function() return W,H end,GetMapSize=function() return 1 end,
     GetPlotByIndex=function(i) return nodes[i] end,GetPlotDistance=dist,
     GetPlotXYWithRangeCheck=function(x,y,a,b,r)
        if delta(a,b,y%2)<=r then return at(x+a,y+b) end
     end,
     GetAdjacentPlot=function(x,y,k)
        local d={{y%2,1},{1,0},{y%2,-1},{y%2-1,-1},{-1,0},{y%2-1,1}}
        return at(x+d[k+1][1],y+d[k+1][2])
     end}
MapConfiguration={GetValue=function(k) return k=="resources" and 3 or 2 end}
local function lookup()
    return setmetatable({},{__index=function(t,k) return {Index=k} end})
end
local resources=lookup()
setmetatable(resources,{__index=getmetatable(resources).__index,__call=function()
    local names={"RESOURCE_WHEAT","RESOURCE_FISH","RESOURCE_DEER"}
    local i=0
    return function() i=i+1;if names[i] then return {ResourceClassType="RESOURCECLASS_BONUS",Index=names[i],Frequency=1} end end
end})
GameInfo={Terrains=lookup(),Features=lookup(),Resources=resources,Maps={{NumNaturalWonders=10}}}
local P={}
function P:GetIndex() return self.i end
function P:GetX() return self.x end
function P:GetY() return self.y end
function P:GetArea() return 1 end
function P:GetFeatureType() return self.f or -1 end
function P:GetImprovementType() return -1 end
function P:GetResourceType() return self.r or -1 end
function P:IsWater() return self.t=="TERRAIN_COAST" or self.t=="TERRAIN_OCEAN" end
function P:IsImpassable() return self.t:find("MOUNTAIN") end
function P:IsNaturalWonder() return self.nw end
function P:IsRiver() return self.river end
local function noop() end
local function rand(n)
    seed=seed*16807%2147483647
    return seed%n
end
local function river(k)
    return function(p,on,f,id)
        assert(f%3==k and on and not p:IsWater())
        local q=Map.GetAdjacentPlot(p.x,p.y,k+1)
        assert(not q:IsWater() and not p[k])
        p[k],p.river,q.river=f,true,true
        called.edges=called.edges+1
    end
end
TerrainBuilder={GetRandomNumber=rand,SetTerrainType=function(p,t) p.t=t end,
    SetFeatureType=function(p,f) p.f=f end,CanHaveFeature=function(p,f)
        if f=="FEATURE_FLOODPLAINS" then return p:IsRiver() and p.t=="TERRAIN_DESERT" end
        return f~="FEATURE_REEF" or p.t=="TERRAIN_COAST"
    end,SetWOfRiver=river(0),SetNWOfRiver=river(1),SetNEOfRiver=river(2),
    StampContinents=noop,AnalyzeChokepoints=noop}
AreaBuilder={Recalculate=noop}
AddCliffs,MarkCoastalLowlands,AddGoodies=noop,noop,noop
TerrainBuilder.SetMultiPlotFeatureType=function(indices,f)
    assert(#indices==2 and f=="FEATURE_HA_LONG_BAY")
    for _,i in ipairs(indices) do
        local p=nodes[i]
        assert(p.t=="TERRAIN_COAST" and p:GetFeatureType()==-1)
        p.f,p.nw=f,true
    end
end
local function find(self)
    self.aaPossibleLocs={[0]={{MapIndex=7436},{MapIndex=0}}}
    self.eFeatureType={[0]="OTHER",[1]="FEATURE_HA_LONG_BAY"}
    self.aaPossibleLocs[1]={{MapIndex=0}}
    self.aSelectedWonders={{NWIndex=0},{NWIndex=1}}
end
NaturalWonderGenerator={__FindValidLocs=find,Create=function(args)
    local obj={}
    NaturalWonderGenerator.__FindValidLocs(obj)
    assert(args.numberToPlace==9 and #obj.aSelectedWonders==1 and obj.aSelectedWonders[1].NWIndex==0)
    assert(#obj.aaPossibleLocs[0]==1 and obj.aaPossibleLocs[0][1].MapIndex==0)
end}
ResourceGenerator={Create=function(args)
    assert(args.resources==3 and args.START_CONFIG==2)
    called.resources=called.resources+1
    nodes[7436].r="RESOURCE_GAS"
    at(17,60).r,at(25,54).r,at(7,50).r="RESOURCE_GAS","RESOURCE_GAS","RESOURCE_GAS"
    for i=0,W*H-1 do
        if nodes[i]:GetResourceType()==-1 and not nodes[i]:IsImpassable() and rand(6)==0 then nodes[i].r="RESOURCE_MODDED" end
    end
end}
ResourceBuilder={SetResourceType=function(p,r) p.r=r end,CanHaveResource=function(p,r)
    if r=="RESOURCE_IRON" or r=="RESOURCE_COAL" then return p.t:find("HILLS") and (r=="RESOURCE_COAL" or p:GetFeatureType()==-1) end
    if r=="RESOURCE_WHEAT" then return p.f=="FEATURE_FLOODPLAINS" end
    if r=="RESOURCE_OIL" then return p.t=="TERRAIN_DESERT" or (p.t=="TERRAIN_COAST" and p:GetFeatureType()==-1) end
    if r=="RESOURCE_ALUMINUM" then return p.t:find("PLAINS") and p:GetFeatureType()==-1 end
    if r=="RESOURCE_URANIUM" then return not p:IsWater() and not p:IsMountain() end
    return (r=="RESOURCE_FISH")==p:IsWater()
end}
-- Run installed Gathering Storm Lua, replacing the C++ layer with a hex-grid
-- harness. Set CIV6_ASSETS to the game's Assets directory before running.
local root=assert(os.getenv("CIV6_ASSETS"),"Set CIV6_ASSETS to the Civ VI Assets folder")
local function utility(folder,name)
    local file=assert(io.open(root.."/"..folder.."/Maps/Utility/"..name..".lua","rb"))
    local src=file:read("*a"):gsub("^\239\187\191",""):gsub(":table%s*=","=")
    file:close()
    assert(load(src,"@"..name..".lua"))()
end
DirectionTypes={NUM_DIRECTION_TYPES=6}
FlowDirectionTypes={NUM_FLOWDIRECTION_TYPES=6,NO_FLOWDIRECTION=-1}
for k,n in ipairs({"NORTH","NORTHEAST","SOUTHEAST","SOUTH","SOUTHWEST","NORTHWEST"}) do
    FlowDirectionTypes["FLOWDIRECTION_"..n]=k-1
end
for k,n in ipairs({"NORTHEAST","EAST","SOUTHEAST","SOUTHWEST","WEST","NORTHWEST"}) do
    DirectionTypes["DIRECTION_"..n]=k-1
end
local names={}
for k,n in ipairs({"GRASS","PLAINS","TUNDRA","SNOW","DESERT","OCEAN","COAST"}) do
    for j,suffix in ipairs({"","_HILLS","_MOUNTAIN"}) do
        local v=k*3+j
        _G["g_TERRAIN_TYPE_"..n..suffix]=v
        names[v]="TERRAIN_"..n..suffix
    end
end
for _,n in ipairs({"OASIS","ICE","REEF","VOLCANO","FOREST","JUNGLE","MARSH","GEOTHERMAL_FISSURE"}) do
    _G["g_FEATURE_"..n]="FEATURE_"..n
end
g_FEATURE_NONE=-1
GlobalParameters={ICE_TILES_PERCENT=12}
GameCapabilities={HasCapability=function() return false end}
GameInfo.RandomEvents=function()
    local i=0
    return function()
        i=i+1
        if i<=4 then return {EffectOperatorType="SEA_LEVEL",Index=i,IceLoss=i*20} end
    end
end
math.clamp=function(x,lo,hi) return math.max(lo,math.min(hi,x)) end
table.maxn=function(t) return #t end
local function around(p,pred)
    local n=0
    for k=0,5 do
        local q=Map.GetAdjacentPlot(p.x,p.y,k)
        if q and pred(q) then n=n+1 end
    end
    return n
end
function P:GetTerrainType() return self.type end
function P:IsHills() return self.t:find("_HILLS")~=nil end
function P:IsMountain() return self.t:find("_MOUNTAIN")~=nil end
function P:IsCoastalLand() return around(self,P.IsWater)>0 end
function P:IsNaturalWonder() return self.nw==true end
function P:IsWOfRiver() return self[0]~=nil end
function P:IsNWOfRiver() return self[1]~=nil end
function P:IsNEOfRiver() return self[2]~=nil end
function P:GetContinentType() return self.x<70 and 1 or 2 end
function P:IsWOfCliff() return false end
P.IsNWOfCliff,P.IsNEOfCliff=P.IsWOfCliff,P.IsWOfCliff
local area={GetPlotCount=function() return 4276 end,GetRiverEdgeCount=function() return called.edges end}
function P:GetArea() return area end
Map.GetPlot=at
Map.GetContinentsInUse=function() return {1,2} end
Map.FindSecondContinent=function(p,r) return not p:IsWater() and math.abs(p.x-70)<r end
Map.FindWater=function(p,r,fresh)
    for dx=-r,r do
        for dy=-r,r do
            local q=Map.GetPlotXYWithRangeCheck(p.x,p.y,dx,dy,r)
            if q and ((fresh and q:IsRiver()) or (not fresh and q:IsWater())) then return true end
        end
    end
    return false
end
Map.GetPlotDistance=function(a,b,c,d)
    if c then return dist(at(a,b).i,at(c,d).i) end
    return dist(a,b)
end
TerrainBuilder.GetInlandCorner=function(p) return p end
TerrainBuilder.GetFractalFlags=function() return {} end
TerrainBuilder.SetTerrainType=function(p,t) p.type=t;p.t=assert(names[t]) end
TerrainBuilder.AddIce=noop
TerrainBuilder.GenerateFloodplains=function() called.flood=true end
TerrainBuilder.GetAdjacentFeatureCount=function(p,f)
    return around(p,function(q) return q.f==f end)
end
TerrainBuilder.CanHaveFeature=function(p,f)
    if p.f then return false end
    if f==g_FEATURE_ICE then return p:IsWater() end
    if f==g_FEATURE_REEF then return p.t=="TERRAIN_COAST" end
    if f==g_FEATURE_VOLCANO then return p:IsMountain() end
    if p:IsMountain() or p:IsWater() then return false end
    if f==g_FEATURE_OASIS then return p.t=="TERRAIN_DESERT" and not p:IsRiver() end
    if f=="FEATURE_FLOODPLAINS" then return p:IsRiver() and p.t=="TERRAIN_DESERT" end
    if f==g_FEATURE_MARSH then return p.t=="TERRAIN_GRASS" end
    if f==g_FEATURE_GEOTHERMAL_FISSURE then return not p:IsHills() end
    return p.t:find("GRASS") or p.t:find("PLAINS") or (f==g_FEATURE_FOREST and p.t:find("TUNDRA"))
end
-- Vary the noise source across seeds; native fractal fields are engine-only.
Fractal={Create=function()
    local a,b=rand(500),rand(500)
    return {BuildRidges=noop,GetHeight=function(self,x,y)
        if not y then return x*2.55 end
        return math.floor(127+69*math.sin(x*.31+a+y*.17)+58*math.cos(y*.48+b-x*.23))
    end}
end}
utility("Base/Assets","MapUtilities")
utility("Base/Assets","MountainsCliffs")
for _,name in ipairs({"RiversLakes","TerrainGenerator","FeatureGenerator"}) do utility("DLC/Expansion2",name) end
AddCliffs,AddGoodies=noop,noop

local function run(n)
    seed=n
    nodes,active,called={},{},{edges=0,resources=0}
    for i=0,W*H-1 do nodes[i]=setmetatable({x=i%W,y=i//W,i=i},{__index=P}) end
    local ids,minors={},{}
    Players,PlayerConfigurations={},{}
    for k=1,41 do
        local id=k<=17 and (k+n)%17 or k+14
        local list=k<=17 and ids or minors
        list[#list+1]=id
        PlayerConfigurations[id]={GetCivilizationTypeName=function() return k<=17 and D.majors[k][1] or (k==30 and "CIVILIZATION_CARDIFF" or k==31 and "CIVILIZATION_AUCKLAND" or "minor") end}
        Players[id]={SetStartingPlot=function(self,p)
            if k<=17 then assert(p.i==D.majors[k][2] and p.river) end
            if k==30 then assert(p.i==58*W+26) end
            if k==31 then assert(p.i==D.auckland and not p:IsWater() and not p:IsMountain()) end
            assert(p:GetResourceType()==-1)
            for _,j in ipairs(active) do assert(dist(p.i,j)>=6) end
            active[#active+1]=p.i
        end}
    end
    PlayerManager={GetAliveMajorIDs=function() return ids end,GetAliveMinorIDs=function() return minors end}
    GenerateMap()
    assert(#D.fills==48)
    for x=41,42 do
        local p=at(x,32)
        assert(p.t=="TERRAIN_COAST" and p.f=="FEATURE_HA_LONG_BAY")
    end
    for _,i in ipairs(D.fills) do assert(not nodes[i]:IsWater() and not nodes[i]:IsMountain()) end
    local marked=0
    for i,name in pairs(D.fixed) do
        local p=nodes[i]
        if p.x>=103 and p.x<=128 and p.y>=41 and p.y<=53 and not name:find("HILLS") then
            -- GS can turn grass into plains when adding jungle.
            assert(p.t=="TERRAIN_GRASS" or p.t=="TERRAIN_PLAINS",p.t.." at "..i)
            marked=marked+1
        else
            assert(p.t=="TERRAIN_"..name,p.t.." at "..i)
        end
    end
    assert(marked==57) -- one marked plain is now a plains hill
    for _,xy in ipairs({{110,43},{113,39},{114,40}}) do
        local p=at(xy[1],xy[2])
        assert(p.t=="TERRAIN_PLAINS_HILLS" and dist(p.i,5851)>=2 and dist(p.i,5851)<=3)
    end
    -- Template 2 keeps the native resource draw, including gas near London.
    assert(at(17,60).r=="RESOURCE_GAS" and at(25,54).r=="RESOURCE_GAS")
    assert(nodes[D.auckland]:IsCoastalLand())
    for y=57,58 do
        for x=(y==57 and 61 or 59),64 do assert(not nodes[y*140+x]:IsWater()) end
    end
    assert(called.flood and called.edges>656 and called.resources==1 and #active==41 and NaturalWonderGenerator.__FindValidLocs==find)
    local nearIran=0
    for k=18,41 do
        local d=dist(active[k],5851)
        if d>=12 and d<=18 then nearIran=nearIran+1 end
    end
    assert(nearIran>=2 and nearIran<=3)
    local land,volcano,hills,woods,tundra=0,0,0,0,0
    local hash=0
    for i=0,W*H-1 do
        local p=nodes[i]
        if not p:IsWater() then land=land+1 end
        if p.f=="FEATURE_VOLCANO" then volcano=volcano+1 end
        if dist(i,7436)<=3 then
            if p.t:find("HILLS") then hills=hills+1 end
            if p.f=="FEATURE_FOREST" then woods=woods+1 end
        end
        if dist(i,8602)<=6 and p.t:find("TUNDRA") and not p:IsImpassable() then tundra=tundra+1 end
        if p.r=="RESOURCE_MODDED" then hash=hash+i end
    end
    assert(math.abs(land-4276)<150 and volcano>=9 and hills>=6 and woods>=4 and tundra>=10)
    local totalHills,totalPeaks,riverLand,changed=0,0,0,0
    local totals={}
    for i=0,W*H-1 do
        local p=nodes[i]
        local c=D.rows[p.y+1]:sub(p.x+1,p.x+1)
        local water=c=="." or c=="w" or c=="r"
        if p.x>=17 and p.x<=29 and p.y>=49 and p.y<=57 then
            assert(not p.t:find("DESERT"),"desert east of London at "..i)
        end
        if dist(i,6607)<=7 then assert(not p.t:find("DESERT"),"desert near Berlin at "..i) end
        if p:IsHills() then totalHills=totalHills+1 end
        if p:IsMountain() then totalPeaks=totalPeaks+1 end
        if p:IsRiver() then riverLand=riverLand+1 end
        if p.f then totals[p.f]=(totals[p.f] or 0)+1 end
        if c=="V" then assert(p.f=="FEATURE_VOLCANO") end
        if c~=c:lower() then assert(p:IsMountain()) end
        if p:IsWater()~=water then
            changed=changed+1
            assert(c~="w" and c~="r" and c~="s")
            for _,row in ipairs(D.majors) do assert(dist(i,row[2])>5) end
            for _,j in ipairs(D.protected) do assert(dist(i,j)>3) end
        end
    end
    -- Moscow: NE and E banks, northern confluence, final southbound edge.
    assert(at(63,62)[2]==2 and at(62,61)[0]==3)
    assert(at(61,63)[0]==3 and at(61,63)[1]==1 and at(62,63)[2]==2)
    assert(at(66,56)[0]==3 and at(66,55):IsWater())
    for _,row in ipairs(D.rivers) do
        for _,token in ipairs(row) do
            local flow=token%10
            assert(nodes[token//10][flow%3]==flow)
        end
    end
    for _,j in ipairs(D.protected) do
        assert(not nodes[j]:IsMountain() and nodes[j].f~="FEATURE_ICE")
    end
    for _,group in ipairs({{1,6},{7,12},{13,17}}) do
        local q={D.majors[group[1]][2]}
        local seen={[q[1]]=true}
        for _,i in ipairs(q) do
            local p=nodes[i]
            for k=0,5 do
                local j=Map.GetAdjacentPlot(p.x,p.y,k)
                if j and not j:IsMountain() and not j:IsWater() and not seen[j.i] then
                    seen[j.i]=true
                    q[#q+1]=j.i
                end
            end
        end
        for k=group[1],group[2] do assert(seen[D.majors[k][2]],"disconnected start "..k) end
    end
    assert(totals.FEATURE_HA_LONG_BAY==2)
    assert(changed>0 and totalHills>1200 and totalPeaks>390 and riverLand>1000)
    for _,key in ipairs({"OASIS","GEOTHERMAL_FISSURE","ICE","JUNGLE","FOREST","MARSH","REEF"}) do
        assert(totals["FEATURE_"..key],key)
    end
    print("sample",n,called.edges,totalHills,totalPeaks,volcano,totals.FEATURE_FOREST,totals.FEATURE_JUNGLE,totals.FEATURE_MARSH)
    return hash,table.concat(active,",",20,41) -- compare all 22 variable city-state starts
end
local a,b=run(1)
local c,d=run(1)
assert(a==c and b==d)
for i=2,12 do
    c,d=run(i)
    assert(a~=c)
end
assert(d~=b)
for _,setting in ipairs({1,3,4}) do
    MapConfiguration.GetValue=function(k)
        if k=="resources" then return 3 end
        if k=="start" then return 2 end
        return setting
    end
    run(100+setting)
end
print("PASS: 12 seeds, extreme and random climates, 17 river starts, 24 minors, coverage and reproducibility")
