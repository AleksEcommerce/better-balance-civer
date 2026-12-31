-- Draft 14 supplies geography only. Use the same resource entry point as
-- Gathering Storm's Continents and Islands (including active VFS overrides).
include "MapEnums"
include "MapUtilities"
include "MountainsCliffs"
include "RiversLakes"
include "FeatureGenerator"
include "TerrainGenerator"
include "NaturalWonderGenerator"
include "ResourceGenerator"
include "CoastalLowlands"
include "BBC_Template2Data"

local D=BBC_Template2Data
local sites={}
for _,row in ipairs(D.majors) do sites[row[1]]=row[2] end
local england,russia,iran=sites.CIVILIZATION_ENGLAND,sites.CIVILIZATION_RUSSIA,sites.CIVILIZATION_IRAN
local W,H=140,74
local function roll(n) return TerrainBuilder.GetRandomNumber(n,"BBC Template 2") end
local function plot(i) return Map.GetPlotByIndex(i) end
local function dist(i,j) return Map.GetPlotDistance(i,j) end
function GetMapInitData()
    return {Width=W,Height=H,WrapX=true,WrapY=false}
end

local function nearby(i,r)
    local result={}
    local p=plot(i)
    for dx=-r,r do
        for dy=-r,r do
            local q=Map.GetPlotXYWithRangeCheck(p:GetX(),p:GetY(),dx,dy,r)
            if q then result[#result+1]=q:GetIndex() end
        end
    end
    return result
end

local function feature(i,name)
    local p,f=plot(i),GameInfo.Features["FEATURE_"..name]
    if f and p:GetFeatureType()==-1 and TerrainBuilder.CanHaveFeature(p,f.Index) then
        TerrainBuilder.SetFeatureType(p,f.Index)
        return true
    end
    return false
end

local land,hill,peak,sea=g_PLOT_TYPE_LAND,g_PLOT_TYPE_HILLS,g_PLOT_TYPE_MOUNTAIN,g_PLOT_TYPE_OCEAN
local size=W*H
local function adjacent(i,d)
    local p=Map.GetAdjacentPlot(i%W,math.floor(i/W),d)
    return p and p:GetIndex()
end

-- A single contiguous arc of either kind means a change cannot bridge
-- islands, split a landmass or close a strait. Inspect the live mask.
local function ring(i,mask,kind)
    local first,last,count,changes=nil,nil,0,0
    for d=0,5 do
        local j=adjacent(i,d)
        if not j then return 0,0 end
        local hit=mask[j]==kind
        if d==0 then first=hit elseif hit~=last then changes=changes+1 end
        if hit then count=count+1 end
        last=hit
    end
    return count,changes+(last~=first and 1 or 0)
end

local function layout()
    local chars,types,locked,coast,bank={},{},{},{},{}
    local function protect(i,r,t)
        for _,j in ipairs(nearby(i,r)) do t[j]=true end
    end
    for _,row in ipairs(D.majors) do
        protect(row[2],4,locked)
        protect(row[2],5,coast)
    end
    for _,i in ipairs(D.protected) do
        protect(i,2,locked)
        protect(i,3,coast)
    end
    protect(D.auckland,6,coast)
    protect(D.auckland,5,locked)
    for _,i in ipairs(D.fills) do coast[i],locked[i]=true,true end
    for i in pairs(D.fixed) do coast[i],locked[i]=true,true end
    protect(57*W+62,4,coast)
    for _,row in ipairs(D.rivers) do
        for _,token in ipairs(row) do
            local i=math.floor(token/10)
            bank[i],bank[adjacent(i,1+(token%10)%3)]=true,true
        end
    end
    local candidates={}
    for i=0,size-1 do
        local x=i%W+1
        local c=D.rows[1+math.floor(i/W)]:sub(x,x)
        chars[i]=c
        if c=="." or c=="w" or c=="r" then types[i]=sea
        elseif c~=c:lower() then types[i]=peak
        else types[i]=land end
        if bank[i] or c=="w" or c=="r" or c=="s" or c=="V" or c=="p" then
            protect(i,1,coast)
            locked[i]=true
        end
    end
    for i=0,size-1 do
        if not coast[i] and types[i]~=peak then
            local n,changes=ring(i,types,sea)
            if changes==2 and n>=2 and n<=4 then candidates[#candidates+1]=i end
        end
    end
    local changed=0
    for _,i in ipairs(GetShuffledCopyOfTable(candidates)) do
        if not coast[i] and roll(100)<14 then
            local n,changes=ring(i,types,sea)
            if changes==2 and n>=2 and n<=4 then
                types[i]=types[i]==sea and land or sea
                changed=changed+1
                protect(i,1,coast)
            end
        end
    end
    print("BBC Template 2: adjusted shoreline",changed)
    return chars,types,locked,bank
end

local function option(name)
    local v=MapConfiguration.GetValue(name) or 2
    return v==4 and 1+roll(3) or v
end

local function relief(chars,types,locked,bank,reserved)
    local flags=TerrainBuilder.GetFractalFlags()
    local age=({5,3,2})[option("world_age")] or 3
    -- ApplyTectonics indexes from 1, GenerateTerrainTypes indexes from 0.
    local tectonic,blocked={},{}
    for i=0,size-1 do
        tectonic[i+1]=types[i]
        blocked[i]=types[i]==sea or types[i]==peak
    end
    tectonic=ApplyTectonics({iW=W,iH=H,iFlags=flags,world_age=age+1,
        blendRidge=10,blendFract=5,extra_mountains=2,tectonic_islands=false},tectonic)
    local mountains,slopes,low={}, {}, {}
    local hills,landCount=0,0
    for i=0,size-1 do
        if types[i]~=sea then landCount=landCount+1 end
        if types[i]==land and not reserved[i] and chars[i]~="p" and chars[i]~="s" and dist(i,iran)>2 then
            local t=tectonic[i+1]
            if t==peak and not locked[i] then mountains[#mountains+1]=i end
            if t==hill or t==peak then slopes[#slopes+1]=i
            else low[#low+1]=i end
        end
    end
    -- Leave room for secondary ranges on continent boundaries. Never block
    -- the last pass through a ridge, or either bank of a drawn river.
    local extra=0
    for _,i in ipairs(GetShuffledCopyOfTable(mountains)) do
        local n,changes=ring(i,blocked,true)
        if changes<=2 and n<=3 and extra<75 and ring(i,types,sea)==0 then
            types[i],blocked[i],extra=peak,true,extra+1
        end
    end
    -- If most of the fractal peaks fell at sea, extend existing ranges
    -- along tectonic foothills instead of scattering isolated peaks inland.
    for _,i in ipairs(GetShuffledCopyOfTable(slopes)) do
        if extra>=75 then break end
        if not blocked[i] and not locked[i] and ring(i,types,peak)>0 then
            local n,changes=ring(i,blocked,true)
            if changes<=2 and n<=3 then
                types[i],blocked[i],extra=peak,true,extra+1
            end
        end
    end
    local function raise(i)
        if types[i]==land then types[i]=hill; hills=hills+1 end
    end
    raise(england)
    local british={}
    for _,i in ipairs(nearby(england,3)) do
        if types[i]==land and not reserved[i] then british[#british+1]=i end
    end
    british=GetShuffledCopyOfTable(british)
    for k=1,math.min(7,#british) do raise(british[k]) end
    local target=math.floor(landCount*(0.312+(age-3)*0.012))
    for _,list in ipairs({slopes,low}) do
        for _,i in ipairs(GetShuffledCopyOfTable(list)) do
            if hills>=target then break end
            raise(i)
        end
    end
    local terrain=GenerateTerrainTypes(types,W,H,flags,false,option("temperature"),false)
    for i=0,size-1 do
        local c=chars[i]
        if types[i]==sea then
            if c=="w" or c=="r" then terrain[i]=g_TERRAIN_TYPE_COAST end
        elseif types[i]~=peak then
            -- Protect local biomes while letting latitude and fractals fill
            -- the rest. ApplyBaseTerrain adds the hill offset itself.
            if c=="d" or c=="p" then terrain[i]=g_TERRAIN_TYPE_DESERT
            elseif c=="s" or c=="j" then terrain[i]=g_TERRAIN_TYPE_PLAINS
            elseif c=="t" and (dist(i,russia)<=6 or (i>=5*W and i<69*W)) then
                terrain[i]=g_TERRAIN_TYPE_TUNDRA
            elseif dist(i,england)<=3 or dist(i,russia)<=2 or reserved[i] then
                terrain[i]=g_TERRAIN_TYPE_GRASS
            elseif locked[i] and (terrain[i]==g_TERRAIN_TYPE_SNOW or terrain[i]==g_TERRAIN_TYPE_TUNDRA) then
                terrain[i]=g_TERRAIN_TYPE_PLAINS
            end
        end
    end
    -- ApplyBaseTerrain adds the hill offset to the base biome.
    local biomes={GRASS=g_TERRAIN_TYPE_GRASS,PLAINS=g_TERRAIN_TYPE_PLAINS,
                  TUNDRA=g_TERRAIN_TYPE_TUNDRA,DESERT=g_TERRAIN_TYPE_DESERT}
    for i,name in pairs(D.fixed) do
        types[i]=name:find("HILLS") and hill or land
        local biome=name:match("^([A-Z]+)")
        terrain[i]=assert(biomes[biome])
    end
    -- Temperate belt around Berlin, before river, feature and resource placement.
    -- Keep the relief. ApplyBaseTerrain adds the hill offset on sloped plots.
    local berlin=sites.CIVILIZATION_GERMANY
    local function temperate(i,grass)
        if terrain[i]==g_TERRAIN_TYPE_DESERT_MOUNTAIN then
            terrain[i]=g_TERRAIN_TYPE_PLAINS_MOUNTAIN
        elseif terrain[i]==g_TERRAIN_TYPE_DESERT or terrain[i]==g_TERRAIN_TYPE_DESERT_HILLS then
            terrain[i]=grass and g_TERRAIN_TYPE_GRASS or g_TERRAIN_TYPE_PLAINS
        end
    end
    for _,i in ipairs(nearby(berlin,7)) do temperate(i,dist(i,berlin)<=3) end
    -- North shore of the crescent lake and the ridge east of London.
    for y=49,57 do
        for x=17,29 do temperate(y*W+x,x<=22 or y<=52) end
    end
    ApplyBaseTerrain(types,terrain,W,H)
    AreaBuilder.Recalculate()
    TerrainBuilder.AnalyzeChokepoints()
    TerrainBuilder.StampContinents()

    -- Restrict Gathering Storm's boundary pass to safe cells. The mask is
    -- private: only the engine's continent pass sees excluded cells as ocean.
    local eligible,candidates={},{}
    for i=0,size-1 do
        eligible[i]=sea
        if not locked[i] and not bank[i] and types[i]~=sea then
            local p=plot(i)
            if types[i]==peak and not Map.FindSecondContinent(p,3) then
                eligible[i]=peak
            elseif types[i]~=peak and Map.FindSecondContinent(p,3) then
                candidates[#candidates+1]=i
            end
        end
    end
    for k,i in ipairs(GetShuffledCopyOfTable(candidates)) do
        if k>420 then break end
        local n,changes=ring(i,blocked,true)
        if n<=2 and changes<=2 and roll(100)<45 then
            eligible[i]=types[i]
            blocked[i]=true
        end
    end
    local boundaries=GetContinentBoundaryPlotCount(W,H)
    if boundaries>0 then
        AddTerrainFromContinents(eligible,terrain,age,W,H,boundaries)
    end
    local volcanoes={}
    for i=0,size-1 do
        local p=plot(i)
        if chars[i]=="V" then TerrainBuilder.SetFeatureType(p,GameInfo.Features.FEATURE_VOLCANO.Index) end
        if p:GetFeatureType()==GameInfo.Features.FEATURE_VOLCANO.Index then volcanoes[#volcanoes+1]=i end
        if p:IsMountain() then types[i]=peak elseif p:IsHills() then types[i]=hill end
        terrain[i]=p:GetTerrainType()
    end
    -- The masked pass computes its quota from eligible land only. Fill the
    -- remaining quota on distant summits, without turning flat land into peaks.
    local summits={}
    for i=0,size-1 do
        if types[i]==peak and not locked[i] and not bank[i] then summits[#summits+1]=i end
    end
    for _,i in ipairs(GetShuffledCopyOfTable(summits)) do
        if #volcanoes>=21 then break end
        local clear=true
        for _,j in ipairs(volcanoes) do if dist(i,j)<5 then clear=false;break end end
        if clear and feature(i,"VOLCANO") then volcanoes[#volcanoes+1]=i end
    end
    AreaBuilder.Recalculate()
    return terrain,british
end

local function riverEdges()
    local count=0
    for i=0,size-1 do
        local p=plot(i)
        if p:IsWOfRiver() then count=count+1 end
        if p:IsNWOfRiver() then count=count+1 end
        if p:IsNEOfRiver() then count=count+1 end
    end
    return count
end

local function rivers()
    local setters={TerrainBuilder.SetWOfRiver,TerrainBuilder.SetNWOfRiver,TerrainBuilder.SetNEOfRiver}
    _rivers={}
    nextRiverID=#D.rivers
    for id,row in ipairs(D.rivers) do
        for _,token in ipairs(row) do
            local flow=token%10
            local p=plot(math.floor(token/10))
            _rivers[p]=id-1
            setters[flow%3+1](p,true,flow,id-1)
        end
    end
    AddRivers()
    local edges=riverEdges()
    -- Vanilla's per-area cap includes the preset rivers. Give dry uplands
    -- extra opportunities using its own corner finder and downhill routing.
    local sources={}
    if edges<1200 then
        for i=0,size-1 do
            local p=plot(i)
            if (p:IsHills() or p:IsMountain()) and not p:IsCoastalLand() and not p:IsRiver() then
                sources[#sources+1]=i
            end
        end
    end
    local attempts=0
    for _,i in ipairs(GetShuffledCopyOfTable(sources)) do
        if edges>=1200 or attempts>=96 then break end
        local p=plot(i)
        if not Map.FindWater(p,2,true) and not Map.FindWater(p,1,false) then
            local corner=TerrainBuilder.GetInlandCorner(p)
            if corner and not corner:IsRiver() then
                DoRiver(corner)
                attempts=attempts+1
                if attempts%6==0 then edges=riverEdges() end
            end
        end
    end
    print("BBC Template 2: river edges",riverEdges(),"extra sources",attempts)
end

local function buildTerrain(reserved)
    local chars,types,locked,bank=layout()
    local terrain,british=relief(chars,types,locked,bank,reserved)
    rivers()
    -- Leave ordinary vegetation, floodplain systems and polar ice to GS.
    -- Seed only regional exceptions outside the normal latitude bands.
    feature(england,"FOREST")
    local woods=0
    for _,i in ipairs(british) do
        if woods>=4 then break end
        if feature(i,"FOREST") then woods=woods+1 end
    end
    for i=0,size-1 do
        local c=chars[i]
        if c=="r" then feature(i,"REEF")
        elseif c=="j" and roll(100)<64 then feature(i,"JUNGLE")
        elseif c=="f" and dist(i,russia)<=3 and roll(100)<50 then feature(i,"FOREST") end
    end
    local generator=FeatureGenerator.Create({rainfall=option("rainfall"),iForestPercent=17})
    generator:AddFeatures(true,true)
    for i=0,size-1 do
        local p=plot(i)
        if p:IsRiver() and p:GetTerrainType()==g_TERRAIN_TYPE_DESERT then
            feature(i,"FLOODPLAINS")
        end
        terrain[i]=p:GetTerrainType()
    end
    AreaBuilder.Recalculate()
    TerrainBuilder.AnalyzeChokepoints()
    AddCliffs(types,terrain,W,H)
    return generator
end

local function finishFeatures(generator,reserved)
    generator:AddFeaturesFromContinents()
    for _,i in ipairs(D.protected) do
        for _,j in ipairs(nearby(i,1)) do
            local p=plot(j)
            if p:GetFeatureType()==GameInfo.Features.FEATURE_ICE.Index then
                TerrainBuilder.SetFeatureType(p,-1)
            end
        end
    end
    for i=0,size-1 do
        if reserved[i] then
            local p=plot(i)
            local f=p:GetFeatureType()
            if f==GameInfo.Features.FEATURE_GEOTHERMAL_FISSURE.Index or f==GameInfo.Features.FEATURE_OASIS.Index then
                TerrainBuilder.SetFeatureType(p,-1)
            end
        end
    end
end

-- Filter candidate anchors before native placement, including the footprint
-- of multi-tile wonders. Restore the generator before leaving this map.
local function wonders()
    local excluded={}
    local function protect(i,r)
        for _,j in ipairs(nearby(i,r)) do excluded[j]=true end
    end
    for _,row in ipairs(D.majors) do protect(row[2],5) end
    protect(D.auckland,5)
    -- Avoid terrain-changing wonder footprints along both banks and the outlet.
    for _,id in ipairs(D.moscowRivers) do
        for _,token in ipairs(D.rivers[id]) do
            local i=math.floor(token/10)
            protect(i,3)
            protect(adjacent(i,1+(token%10)%3),3)
        end
    end
    for _,i in ipairs(D.fills) do protect(i,3) end
    for _,i in ipairs(D.halong) do protect(i,5) end
    for i in pairs(D.fixed) do protect(i,3) end
    for _,i in ipairs(D.protected) do protect(i,3) end
    for i=0,W*H-1 do
        if plot(i):GetFeatureType()==GameInfo.Features.FEATURE_VOLCANO.Index then protect(i,3) end
    end
    -- Use the engine's multi-tile placement API on the exact saved footprint.
    local bay=GameInfo.Features.FEATURE_HA_LONG_BAY.Index
    for _,i in ipairs(D.halong) do
        local p=plot(i)
        if p:GetFeatureType()~=-1 then TerrainBuilder.SetFeatureType(p,-1) end
        TerrainBuilder.SetTerrainType(p,g_TERRAIN_TYPE_COAST)
    end
    TerrainBuilder.SetMultiPlotFeatureType(D.halong,bay)
    local find=NaturalWonderGenerator.__FindValidLocs
    if not find then print("BBC Template 2: unsupported wonder generator");return end
    NaturalWonderGenerator.__FindValidLocs=function(self)
        find(self)
        for n=#self.aSelectedWonders,1,-1 do
            local index=self.aSelectedWonders[n].NWIndex
            local list={}
            for _,row in ipairs(self.aaPossibleLocs[index]) do
                if self.eFeatureType[index]~=bay and not excluded[row.MapIndex] then list[#list+1]=row end
            end
            self.aaPossibleLocs[index]=list
            if #list==0 then table.remove(self.aSelectedWonders,n) end
        end
    end
    NaturalWonderGenerator.Create({numberToPlace=math.max(0,GameInfo.Maps[Map.GetMapSize()].NumNaturalWonders-1)})
    NaturalWonderGenerator.__FindValidLocs=find
end

local function setStart(id,i)
    local p=plot(i)
    assert(not p:IsWater() and not p:IsImpassable() and not p:IsNaturalWonder(),"BBC Template 2: invalid start "..i)
    Players[id]:SetStartingPlot(p)
    print("BBC Template 2 start",id,PlayerConfigurations[id]:GetCivilizationTypeName(),p:GetX(),p:GetY())
end

local function majors()
    local ids=PlayerManager.GetAliveMajorIDs()
    table.sort(ids)
    local names,assigned,used={},{},{}
    for _,row in ipairs(D.majors) do names[row[1]]=row[2] end
    for _,id in ipairs(ids) do
        local i=names[PlayerConfigurations[id]:GetCivilizationTypeName()]
        if i and not used[i] then assigned[id],used[i]=i,true end
    end
    for _,id in ipairs(ids) do
        if not assigned[id] then
            for _,row in ipairs(D.majors) do
                if not used[row[2]] then
                    assigned[id],used[row[2]]=row[2],true
                    break
                end
            end
        end
        setStart(id,assert(assigned[id],"BBC Template 2: too many majors"))
    end
end

local function available(i,reserved)
    local p=plot(i)
    return not reserved[i] and not p:IsImpassable() and not p:IsNaturalWonder()
        and p:GetResourceType()==-1 and p:GetImprovementType()==-1
end

-- Seeded sampling on habitable land. Prefer fresh water, substantial islands
-- and well-separated sites. No dependence on iteration order of player IDs.
local function minors(reserved)
    local ids={}
    local fixed={CIVILIZATION_AUCKLAND=D.auckland,CIVILIZATION_CARDIFF=D.cardiff}
    for _,id in ipairs(PlayerManager.GetAliveMinorIDs()) do
        local civ=PlayerConfigurations[id]:GetCivilizationTypeName()
        local site=fixed[civ]
        if site then
            local p=plot(site)
            if p:GetResourceType()~=-1 then ResourceBuilder.SetResourceType(p,-1) end
            setStart(id,site)
            fixed[civ]=nil
        else
            ids[#ids+1]=id
        end
    end
    for civ in pairs(fixed) do print("BBC Template 2: missing city-state",civ) end
    table.sort(ids)
    local candidates={}
    for i=0,W*H-1 do
        local p=plot(i)
        if not p:IsWater() and available(i,reserved) then
            local nearest=math.min(30,dist(i,D.auckland),dist(i,D.cardiff))
            for _,row in ipairs(D.majors) do nearest=math.min(nearest,dist(i,row[2])) end
            if nearest>=6 then
                local usable=0
                for _,j in ipairs(nearby(i,2)) do
                    local q=plot(j)
                    if not q:IsWater() and not q:IsImpassable() and p:GetArea()==q:GetArea() then usable=usable+1 end
                end
                if usable>=8 then
                    local value=usable+roll(24)+(p:IsRiver() and 16 or 0)
                    candidates[#candidates+1]={i=i,value=value,d=nearest}
                end
            end
        end
    end
    local nearIran=0
    for _,id in ipairs(ids) do
        local best,score
        for _,c in ipairs(candidates) do
            local v=c.value+math.min(c.d,12)*4
            local d=dist(c.i,iran)
            if d>=12 and d<=18 then
                if nearIran<2 then v=v+100 elseif nearIran>=3 then v=v-100 end
            end
            if c.d>=6 and (not best or v>score) then best,score=c.i,v end
        end
        assert(best,"BBC Template 2: no minor site")
        local d=dist(best,iran)
        if d>=12 and d<=18 then nearIran=nearIran+1 end
        reserved[best]=true
        setStart(id,best)
        for _,c in ipairs(candidates) do c.d=math.min(c.d,dist(c.i,best)) end
    end
end

function GenerateMap()
    local w,h=Map.GetGridSize()
    assert(w==W and h==H,"BBC Template 2 requires 140 x 74")
    local reserved={[D.auckland]=true,[D.cardiff]=true}
    for _,row in ipairs(D.majors) do reserved[row[2]]=true end
    for _,i in ipairs(D.protected) do reserved[i]=true end
    local generator=buildTerrain(reserved)
    wonders()
    finishFeatures(generator,reserved)
    AreaBuilder.Recalculate()
    MarkCoastalLowlands()
    ResourceGenerator.Create({resources=MapConfiguration.GetValue("resources") or 2,
                              START_CONFIG=MapConfiguration.GetValue("start") or 2})
    for _,row in ipairs(D.majors) do
        local p=plot(row[2])
        if p:GetResourceType()~=-1 then ResourceBuilder.SetResourceType(p,-1) end
    end
    majors()
    minors(reserved)
    AddGoodies(W,H)
    print("BBC Template 2: generation complete",#PlayerManager.GetAliveMajorIDs(),#PlayerManager.GetAliveMinorIDs())
end
