-- Independent fixed map. No resource generator or post-placement balancing.
include "MapEnums"
include "MapUtilities"
include "MountainsCliffs"
include "CoastalLowlands"
include "BBC_Template3Data"

local data=BBC_Template3Data
local W,H=140,74

function GetMapInitData(worldSize)
    return {Width=W,Height=H,WrapX=true,WrapY=false}
end

local function eachLayer(layer,info,apply)
    for _,row in ipairs(layer) do
        local entry=info[row[1]]
        if entry then
            local plots={}
            for index in row[2]:gmatch("%d+") do plots[#plots+1]=tonumber(index) end
            apply(entry,plots,row[1])
        else
            print("BBC template 3: missing optional type",row[1])
        end
    end
end

local function restoreRivers()
    local setters={TerrainBuilder.SetWOfRiver,TerrainBuilder.SetNWOfRiver,TerrainBuilder.SetNEOfRiver}
    for id,river in ipairs(data.rivers) do
        for token in river:gmatch("%d+") do
            local value=tonumber(token)
            local p=Map.GetPlotByIndex(math.floor(value/10))
            local flow=value%10
            setters[1+flow%3](p,true,flow,id-1)
        end
    end
end

-- Reserve named starts first. A replacement leader of the same civilization
-- keeps its site. Unlisted nations may use only unclaimed slots of their class.
local function place(ids,roster)
    local names,assigned,used={},{},{}
    for n,row in ipairs(roster) do names[row[1]]=n end
    if roster==data.minors and #ids~=#roster then print("BBC template 3 ERROR: starting minor count",#ids) end
    table.sort(ids)
    for _,id in ipairs(ids) do
        local civ=PlayerConfigurations[id]:GetCivilizationTypeName()
        local n=names[civ]
        if roster==data.minors and not n then print("BBC template 3 ERROR: unexpected city-state",civ) end
        if n and not used[n] then assigned[id],used[n]=n,true end
    end
    local nextFree=1
    for _,id in ipairs(ids) do
        if not assigned[id] then
            while used[nextFree] do nextFree=nextFree+1 end
            assigned[id],used[nextFree]=nextFree,true
        end
        local row=assert(roster[assigned[id]],"BBC template 3: too many players for available starts")
        local p=Map.GetPlot(row[2],row[3])
        assert(p and not p:IsWater() and not p:IsImpassable(),"BBC template 3: invalid start "..row[1])
        Players[id]:SetStartingPlot(p)
        print("BBC template 3 start",PlayerConfigurations[id]:GetCivilizationTypeName(),row[2],row[3])
    end
end

function GenerateMap()
    local w,h=Map.GetGridSize()
    assert(w==W and h==H,"BBC template 3 requires 140 x 74")
    local plots,terrain={},{}
    eachLayer(data.terrain,GameInfo.Terrains,function(entry,list,name)
        local kind=g_PLOT_TYPE_LAND
        if name=="TERRAIN_COAST" or name=="TERRAIN_OCEAN" then kind=g_PLOT_TYPE_OCEAN
        elseif name:match("_MOUNTAIN$") then kind=g_PLOT_TYPE_MOUNTAIN
        elseif name:match("_HILLS$") then kind=g_PLOT_TYPE_HILLS end
        for _,i in ipairs(list) do
            plots[i],terrain[i]=kind,entry.Index
            TerrainBuilder.SetTerrainType(Map.GetPlotByIndex(i),entry.Index)
        end
    end)
    AreaBuilder.Recalculate()
    eachLayer(data.continents,GameInfo.Continents,function(entry,list)
        for _,i in ipairs(list) do TerrainBuilder.SetContinentType(Map.GetPlotByIndex(i),entry.Index) end
    end)
    restoreRivers()
    eachLayer(data.features,GameInfo.Features,function(entry,list)
        if (entry.NaturalWonder==true or entry.NaturalWonder==1) and #list>1 then
            TerrainBuilder.SetMultiPlotFeatureType(list,entry.Index)
        else
            for _,i in ipairs(list) do TerrainBuilder.SetFeatureType(Map.GetPlotByIndex(i),entry.Index) end
        end
    end)
    AreaBuilder.Recalculate()
    TerrainBuilder.AnalyzeChokepoints()
    AddCliffs(plots,terrain,W,H)
    MarkCoastalLowlands()
    local function deposit(entry,list)
        for _,i in ipairs(list) do ResourceBuilder.SetResourceType(Map.GetPlotByIndex(i),entry.Index,1) end
    end
    local seed=tonumber(MapConfiguration.GetValue("RANDOM_SEED"))
        or tonumber(GameConfiguration.GetValue("GAME_SYNC_RANDOM_SEED")) or 0
    local variant=seed%#data.luxuryVariants+1
    print("BBC template 3 luxury variant",variant,seed)
    eachLayer(data.resources,GameInfo.Resources,deposit)
    eachLayer(data.luxuryVariants[variant],GameInfo.Resources,deposit)
    place(PlayerManager.GetAliveMajorIDs(),data.majors)
    place(PlayerManager.GetAliveMinorIDs(),data.minors)
    if not GameConfiguration.GetValue("GAME_NO_GOODY_HUTS") then
        eachLayer(data.improvements,GameInfo.Improvements,function(entry,list)
            for _,i in ipairs(list) do ImprovementBuilder.SetImprovementType(Map.GetPlotByIndex(i),entry.Index,-1) end
        end)
    end
end
