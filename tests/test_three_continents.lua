-- Run from the mod root with Lua 5.3. Simulates the Civ VI map APIs.
local w,h,sea,grid,ids,minors,edits
g_TERRAIN_TYPE_GRASS,g_TERRAIN_TYPE_PLAINS_HILLS=1,2
g_TERRAIN_TYPE_DESERT,g_TERRAIN_TYPE_DESERT_HILLS=3,4
g_TERRAIN_TYPE_TUNDRA,g_TERRAIN_TYPE_TUNDRA_HILLS=5,6
function include(name) assert(name=="Continents_Islands") end
g_PLOT_TYPE_LAND,g_PLOT_TYPE_OCEAN=1,0
MapConfiguration={GetValue=function() return sea end}
TerrainBuilder={GetRandomNumber=function(n) return math.random(n)-1 end,
    GetFractalFlags=function() return {} end,SetTerrainType=function() end}
Fractal={Create=function()
    local phase=math.random(100)
    return {GetHeight=function(_,x,y)
        return math.floor(128+55*math.sin(phase+x/4+y/7)+55*math.cos(phase-y/3+x/8))
    end}
end}
AreaBuilder={Recalculate=function() end}
function ApplyTectonics(_,p) return p end
function AddLonelyMountains(p) return p end
AssignStartingPlots={Create=function() return true end}
PlayerManager={GetAliveMajorIDs=function() return ids end,GetAliveMinorIDs=function() return minors end}
Map={GetGridSize=function() return w,h end,GetPlotByIndex=function(i) return grid[i] end,
    GetPlotDistance=function(i,j)
        local y,z=math.floor(i/w),math.floor(j/w)
        local dx=math.abs(i%w-j%w+0.5*(y%2-z%2))
        return math.max(math.min(dx,w-dx)+math.abs(y-z)/2,math.abs(y-z))
    end}
dofile("Maps/BBC_ThreeContinents.lua")
local plot={}
function plot:GetIndex() return self.i end
function plot:GetArea() return self.area end
function plot:IsWater() return self.area==nil end
function plot:IsImpassable() return false end
function plot:IsNaturalWonder() return false end
function plot:IsLake() return self.i%5==0 end
g_FEATURE_FLOODPLAINS=9
g_TERRAIN_TYPE_PLAINS=7
DirectionTypes={NUM_DIRECTION_TYPES=6,DIRECTION_NORTHEAST=0,DIRECTION_EAST=1,
    DIRECTION_SOUTHEAST=2,DIRECTION_SOUTHWEST=3,DIRECTION_WEST=4,DIRECTION_NORTHWEST=5}
Map.GetAdjacentPlot=function(x,y,d)
    local dx=({y%2,1,y%2,y%2-1,-1,y%2-1})[d+1]
    local dy=({1,0,-1,-1,0,1})[d+1]
    return grid[(y+dy)*w+(x+dx)%w]
end
local function clearCliff(p,value) assert(p and value==false) end
TerrainBuilder.SetNEOfCliff=clearCliff
TerrainBuilder.SetNWOfCliff=clearCliff
TerrainBuilder.SetWOfCliff=clearCliff
function plot:IsHills() return self.terrain==2 or self.terrain==4 or self.terrain==6 end
function plot:GetContinentType() return self.area end
TerrainBuilder.SetContinentType=function(p,c) assert(c>0) end
TerrainBuilder.AnalyzeChokepoints=function() end
function plot:IsRiver() return not self:IsWater() and self.i%7==0 end
function plot:GetFeatureType() return self.feature or -1 end
function plot:GetResourceType() return self.resource or -1 end
GameInfo={Resources=function()
    local index=0
    return function()
        index=index+1
        if index<=3 then return {Index=index,ResourceClassType=index==3 and "RESOURCECLASS_LUXURY" or "RESOURCECLASS_BONUS"} end
    end
end}
ResourceBuilder={
    CanHaveResource=function(p,r) return r==1 or (r==2 and p.feature~=9) end,
    SetResourceType=function(p,r)
        assert(not p.resource and r~=3 and ResourceBuilder.CanHaveResource(p,r))
        p.resource=r
    end
}
TerrainBuilder.CanHaveFeature=function(p,f) return p:IsRiver() and p.terrain==3 and f==9 end
TerrainBuilder.SetFeatureType=function(p,f)
    assert(TerrainBuilder.CanHaveFeature(p,f))
    p.feature=f
end

function plot:GetImprovementType() return -1 end
function plot:GetTerrainType() return self.terrain or 1 end

function plot:IsFreshWater() return self.i%3==0 end
function plot:IsCoastalLand() return false end
local inlandSeen=false
local function run(width,height,level,count,seed,expectedBonus)
    w,h,sea,grid,ids,minors,Players=width,height,level,{},{},{},{}
    math.randomseed(seed)
    for i=0,w*h-1 do grid[i]=setmetatable({i=i},{__index=plot}) end
    TerrainBuilder.SetTerrainType=function() end
    local land=GeneratePlotTypes(3)
    edits=0
    for i=0,w*h-1 do
        if land[i]==1 then
            grid[i].terrain=(level==3 and i%7~=0) and 2 or 1
            if level==1 and i%7==0 then grid[i].terrain=3;grid[i].feature=9 end
            if level==1 and i%11==0 and i%7~=0 then grid[i].terrain=4 end
        end
    end
    local bridge={}
    TerrainBuilder.SetTerrainType=function(p,t)
        if p:IsWater() then
            assert(t==g_TERRAIN_TYPE_PLAINS and not p:IsLake() and not p.resource and not p.feature)
            bridge[#bridge+1]=p.i
            return
        end
        assert((p.terrain==1 and t==3) or (p.terrain==2 and t==4))
        edits=edits+1
        p.terrain=t
    end
    local groups={}
    for i=0,w*h-1 do
        if land[i]==1 and not grid[i].area then
            local q={i}
            local id=#groups+1
            groups[id]=q
            grid[i].area=id
            for _,j in ipairs(q) do
                local x,y=j%w,math.floor(j/w)
                for dy=-1,1 do
                    for dx=-1,1 do
                        if dy==0 or dx~=1-2*(y%2) then
                            local k=(x+dx)%w+(y+dy)*w
                            if land[k]==1 and not grid[k].area then
                                grid[k].area=id
                                table.insert(q,k)
                            end
                        end
                    end
                end
            end
        end
    end
    table.sort(groups,function(a,b) return #a>#b end)
    assert(#groups>3 and #groups[1]==#groups[3] and #groups[4]<#groups[3]/2)
    local function add(list,id,i)
        table.insert(list,id)
        Players[id]={p=grid[i],GetStartingPlot=function(self) return self.p end,
            SetStartingPlot=function(self,p) self.p=p end}
    end
    for j=1,count do add(ids,j-1,groups[1][j*3]) end
    for j=1,6 do add(minors,j+40,groups[2][j*5]) end
    local roster={"RUSSIA","RB_RB","STR_UKRAINE","CHINA","NORTH_KOREA","SOUTH_KOREA",
        "ENGLAND","AMERICA","FRANCE","GERMANY","BRAZIL","JAPAN",
        "IRAN","ARABIA","ISRAEL","TURKEY","INDIA"}
    PlayerConfigurations={}
    for j,name in ipairs(roster) do
        if count~=17 then break end
        local civ="CIVILIZATION_"..name
        PlayerConfigurations[(j*7+seed)%17]={GetCivilizationTypeName=function() return civ end}
    end
    assert(AssignStartingPlots.Create({}))
    if count==17 then
        local firstBridge=bridge
        bridge={}
        local iran=Players[(13*7+seed)%17].p
        local nearest,desert,bonus,river,coast=99,0,0,false,false
        for i=0,w*h-1 do
            local q=grid[i]
            local d=Map.GetPlotDistance(i,iran.i)
            if d==1 and q:IsWater() and not q:IsLake() then coast=true end
            if q.area==iran.area then
                if d<=1 and q.terrain==3 and q.feature==9 then river=true end
                if d<=6 and (q.terrain==3 or q.terrain==4) and q.feature~=9 then
                    nearest=math.min(nearest,d)
                    desert=desert+1
                end
                if d>0 and d<=3 and q.resource then bonus=bonus+1 end
            end
        end
        assert(river and nearest>=2 and nearest<=4 and desert>=10)
        assert(bonus==(expectedBonus or 6),"unexpected bonus tile count")
        local originalEdits=edits
        local function countResources()
            local total=0
            for i=0,w*h-1 do if grid[i].resource then total=total+1 end end
            return total
        end
        local originalResources=countResources()
        if not coast then inlandSeen=true end
        -- Introduce one isolated tundra tile far from every start, then
        -- check that Russia moves on its own continent before clustering.
        local russia=Players[(7+seed)%17]
        local original=russia.p
        local tundra
        for i=0,w*h-1 do
            if grid[i].area==original.area then
                local clear=true
                for _,player in pairs(Players) do
                    if Map.GetPlotDistance(i,player.p.i)<9 then clear=false end
                end
                if clear then tundra=i; break end
            end
        end
        assert(tundra and Map.GetPlotDistance(tundra,original.i)>2)
        grid[tundra].terrain=seed%2==0 and 5 or 6
        AssignStartingPlots.Create({})
        local distance=Map.GetPlotDistance(tundra,russia.p.i)
        assert(russia.p.area==original.area and distance>=2 and distance<=4)
        assert(grid[tundra].terrain>=5)
        -- Offer a competing cluster at distance 2-4 from a safe inland site.
        local patch
        for i=0,w*h-1 do
            if grid[i].area==original.area and Map.GetPlotDistance(i,tundra)>14 then
                local clear=true
                for _,player in pairs(Players) do
                    if Map.GetPlotDistance(i,player.p.i)<6 then clear=false end
                end
                if clear then
                    local tiles={}
                    for j=0,w*h-1 do
                        local d=Map.GetPlotDistance(i,j)
                        if grid[j].area==original.area and d>=2 and d<=4 then
                            tiles[#tiles+1]=j
                            if #tiles==10 then break end
                        end
                    end
                    if #tiles==10 then patch=tiles; break end
                end
            end
        end
        assert(patch)
        for _,j in ipairs(patch) do grid[j].terrain=6 end
        AssignStartingPlots.Create({})
        local nearest=math.huge
        for _,j in ipairs(patch) do
            local d=Map.GetPlotDistance(russia.p.i,j)
            assert(d<=6)
            nearest=math.min(nearest,d)
        end
        assert(nearest>=2 and nearest<=4)
        local assigned={}
        for j,name in ipairs(roster) do
            local group=math.ceil(j/6)
            local p=Players[(j*7+seed)%17].p
            assigned[group]=assigned[group] or p.area
            assert(assigned[group]==p.area,name.." on wrong continent")
        end
        assert(assigned[1]~=assigned[2] and assigned[2]~=assigned[3] and assigned[1]~=assigned[3])
        -- Capture the water edits separately so repeat-start tests below
        -- can continue using the original three regional area IDs.
        if not plot.allLakes then
            assert(#firstBridge>0,"missing isthmus")
            local touched={}
            for n,i in ipairs(firstBridge) do
                if n>1 then assert(Map.GetPlotDistance(i,firstBridge[n-1])==1) end
                for j=1,n-2 do assert(Map.GetPlotDistance(i,firstBridge[j])>1,"wide isthmus") end
                local x,y=i%w,math.floor(i/w)
                for dy=-1,1 do
                    for dx=-1,1 do
                        if (dy==0 and dx~=0) or (dy~=0 and dx~=1-2*(y%2)) then
                            local q=grid[(x+dx)%w+(y+dy)*w]
                            if q.area then touched[q.area]=true end
                        end
                    end
                end
            end
            assert(touched[assigned[1]] and touched[assigned[2]] and not touched[assigned[3]])
        else assert(#firstBridge==0) end
        -- Enumerate every trio containing the fixed anchor and score both groups.
        local function checkNeighbors(indices)
            local sites={}
            for j,index in ipairs(indices) do sites[j]=Players[(index*7+seed)%17].p.i end
            local function score(mask)
                local worst,sum=0,0
                for i=1,#sites do
                    for j=i+1,#sites do
                        if (mask & (1<<(i-1)) ~= 0)==(mask & (1<<(j-1)) ~= 0) then
                            local d=Map.GetPlotDistance(sites[i],sites[j])
                            worst=math.max(worst,d)
                            sum=sum+d
                        end
                    end
                end
                return worst,sum
            end
            local worst,sum=score(7)
            for mask=1,(1<<#sites)-1,2 do
                local n=0
                for bit=0,#sites-1 do n=n+((mask>>bit)&1) end
                if n==3 then
                    local w,s=score(mask)
                    assert(w>worst or (w==worst and s>=sum),"non-optimal neighbors")
                end
            end
        end
        checkNeighbors({1,2,3,4,5,6})
        checkNeighbors({7,9,10,8,11,12})
        checkNeighbors({13,15,14,16,17})
        -- A second pass must preserve the exact starts.
        local old={}
        for id,player in pairs(Players) do old[id]=player.p end
        AssignStartingPlots.Create({})
        for id,player in pairs(Players) do assert(old[id]==player.p) end

        assert(edits==originalEdits and countResources()==originalResources)
        -- With a replacement civilization the regular balanced layout wins.
        local a,b=Players[(7+seed)%17],Players[(49+seed)%17]
        a.p,b.p=b.p,a.p
        PlayerConfigurations[0].GetCivilizationTypeName=function() return "CIVILIZATION_CANADA" end
        AssignStartingPlots.Create({})
        assert(a.p.area==assigned[2] and b.p.area==assigned[1])
    end

    local used,counts={},{}
    for id,player in pairs(Players) do
        assert(not used[player.p])
        used[player.p]=true
        if id<count then
            local a=player.p.area
            counts[a]=(counts[a] or 0)+1
        end
    end
    for j=1,3 do
        local n=counts[grid[groups[j][1]].area] or 0
        assert(n>=math.floor(count/3) and n<=math.ceil(count/3))
    end
end
for level=1,3 do
    for n=12,21 do run(140,74,level,n,n*level+level) end
    run(44,26,level,4,level)
    run(84,54,level,8,level)
end
-- Simulate only freshwater around all landmasses.
plot.allLakes=true
plot.IsLake=function() return true end
inlandSeen=false
run(140,74,1,17,1)
assert(inlandSeen,"Expected a successful Iran start without sea access")
-- Resource rules are authoritative even when no bonus can be added.
local canPlace=ResourceBuilder.CanHaveResource
ResourceBuilder.CanHaveResource=function() return false end
run(140,74,2,17,5,0)
ResourceBuilder.CanHaveResource=canPlace
-- No desert and no bare land available for conversion.
plot.GetFeatureType=function() return 1 end
local ok,reason=pcall(run,140,74,2,17,1)
assert(not ok and tostring(reason):find("Iran requires desert floodplains",1,true))
print("36 BBC scenarios plus no-sea, restricted resources and missing desert passed")
