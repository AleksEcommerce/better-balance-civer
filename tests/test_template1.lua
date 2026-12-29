-- Run from the installed mod directory with Lua 5.3 or later.
function include(name)
    if name=="BBC_Template1Data" then dofile("Maps/"..name..".lua") end
end
g_PLOT_TYPE_LAND,g_PLOT_TYPE_OCEAN,g_PLOT_TYPE_HILLS,g_PLOT_TYPE_MOUNTAIN=2,3,1,0
dofile("Maps/BBC_Template1.lua")
local data=BBC_TemplateData
local expected={
    ENGLAND=7345, RB_RB=5984, STR_UKRAINE=6533, SOUTH_KOREA=2075,
    IRAN=2395, BRAZIL=5259, FRANCE=6355, TURKEY=6455, ARABIA=3240,
    INDIA=3928, NORTH_KOREA=6699, RUSSIA=8220, CHINA=3068,
    GERMANY=8312, AMERICA=2311, ISRAEL=4236, JAPAN=4407
}
local natural={FEATURE_PIOPIOTAHI=true,FEATURE_CHOCOLATEHILLS=true,
    FEATURE_WHITEDESERT=true,FEATURE_PAMUKKALE=true,FEATURE_ZHANGYE_DANXIA=true}
local info=setmetatable({},{__index=function(_,k) return {Index=k,NaturalWonder=natural[k]} end})
GameInfo={Terrains=info,Resources=info,Features=info,Improvements=info,Continents=info}
GameConfiguration={GetValue=function() return false end}
local nodes,totals
local node={}
function node:IsWater() return self.terrain=="TERRAIN_COAST" or self.terrain=="TERRAIN_OCEAN" end
function node:IsImpassable() return self.terrain:find("_MOUNTAIN")~=nil end
Map={GetGridSize=function() return 140,74 end,GetPlotByIndex=function(i) return nodes[i] end,
     GetPlot=function(x,y) return nodes[y*140+x] end}
local function write(field)
    return function(p,v)
        assert(p and not p[field],field.." duplicated")
        p[field]=v
        totals[field]=(totals[field] or 0)+1
    end
end
local function edge(key)
    return function(p,on,flow,id)
        assert(on and not p:IsWater() and id>=0 and flow%3==key)
        write(key)(p,flow)
    end
end
TerrainBuilder={SetTerrainType=write("terrain"),SetContinentType=write("continent"),
    SetFeatureType=write("feature"),SetMultiPlotFeatureType=function(indices,k)
        for _,i in ipairs(indices) do write("feature")(nodes[i],k) end
    end,SetWOfRiver=edge(0),SetNWOfRiver=edge(1),SetNEOfRiver=edge(2),AnalyzeChokepoints=function() end}
ResourceBuilder={SetResourceType=write("resource")}
ImprovementBuilder={SetImprovementType=write("hut")}
AreaBuilder={Recalculate=function() end}
function AddCliffs() end
function MarkCoastalLowlands() end
local function run(shift,replacement)
    MapConfiguration={GetValue=function() return 10000+shift end}
    nodes,totals={},{}
    for i=0,10359 do nodes[i]=setmetatable({i=i},{__index=node}) end
    Players,PlayerConfigurations={},{}
    local function fill(roster,offset)
        local result={}
        for n,row in ipairs(roster) do
            local id=offset+(n+shift)%#roster
            local civ=row[1]
            if replacement and n==1 and offset==0 then civ="CIVILIZATION_CANADA" end
            PlayerConfigurations[id]={GetCivilizationTypeName=function() return civ end}
            Players[id]={SetStartingPlot=function(self,p) self.start=p end}
            result[n]=id
        end
        return result
    end
    local majors,minors=fill(data.majors,0),fill(data.minors,32)
    PlayerManager={GetAliveMajorIDs=function() return majors end,GetAliveMinorIDs=function() return minors end}
    GenerateMap()
    local used={}
    for id,player in pairs(Players) do
        local p=player.start
        assert(p and not used[p.i])
        used[p.i]=true
        if id<17 then
            local key=PlayerConfigurations[id]:GetCivilizationTypeName():sub(14)
            assert(p.i==(expected[key] or (key=="CANADA" and expected.ENGLAND)),key)
        end
    end
    assert(#majors==17 and #minors==24 and totals.terrain==10360)
    assert(totals.feature==2846 and totals.resource==1992 and totals.hut==81)
    assert(totals[0]+totals[1]+totals[2]==950 and nodes[7345][0]==0)
    assert(nodes[7345].terrain=="TERRAIN_GRASS_HILLS" and nodes[7345].feature=="FEATURE_FOREST")
    for _,i in ipairs({7205,7206,7347}) do
        assert(nodes[i].terrain=="TERRAIN_DESERT" and nodes[i].feature=="FEATURE_FLOODPLAINS")
    end
    assert(nodes[7346][1] and nodes[7346][2] and nodes[7347][1])
    assert(nodes[52*140+75].terrain=="TERRAIN_DESERT_HILLS")
end
for shift=0,16 do run(shift,false) end
run(3,true)
print("PASS: fixed terrain, river, 17 shuffled rosters, 24 minors, replacement slot")
