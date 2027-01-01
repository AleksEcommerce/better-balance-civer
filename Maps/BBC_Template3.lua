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

-- Template 3 has named starts. Check both groups before writing terrain
-- or starting plots. Reserved clan slots are not living city-states.
local function rosterPlan(ids,roster,label)
    assert(#ids==#roster,"BBC template 3: "..label.." expected "..#roster..", got "..#ids)
    local names,plan={},{}
    for _,row in ipairs(roster) do names[row[1]]=row end
    table.sort(ids)
    for _,id in ipairs(ids) do
        local civ=PlayerConfigurations[id]:GetCivilizationTypeName()
        local row=names[civ]
        assert(row,"BBC template 3: unexpected or duplicate "..label.." "..tostring(civ))
        names[civ]=nil
        plan[#plan+1]={id=id,row=row}
    end
    return plan
end

function GenerateMap()
    local w,h=Map.GetGridSize()
    assert(w==W and h==H,"BBC template 3 requires 140 x 74")
    local starts=rosterPlan(PlayerManager.GetAliveMajorIDs(),data.majors,"major")
    local minors=rosterPlan(PlayerManager.GetAliveMinorIDs(),data.minors,"city-state")
    for _,entry in ipairs(minors) do starts[#starts+1]=entry end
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
    local used={}
    for _,entry in ipairs(starts) do
        local row=entry.row
        local p=Map.GetPlot(row[2],row[3])
        local key=row[3]*W+row[2]
        assert(p and not used[key] and not p:IsWater() and not p:IsImpassable(),"BBC template 3: invalid start "..row[1])
        used[key]=true
        entry.plot=p
    end
    for _,entry in ipairs(starts) do
        Players[entry.id]:SetStartingPlot(entry.plot)
        print("BBC template 3 start",entry.row[1],entry.row[2],entry.row[3])
    end
    if not GameConfiguration.GetValue("GAME_NO_GOODY_HUTS") then
        eachLayer(data.improvements,GameInfo.Improvements,function(entry,list)
            for _,i in ipairs(list) do ImprovementBuilder.SetImprovementType(Map.GetPlotByIndex(i),entry.Index,-1) end
        end)
    end
end
