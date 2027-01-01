-- Run from the installed mod directory with Lua 5.3 or later.
function include(name)
    if name=="BBC_Template3Data" then dofile("Maps/"..name..".lua") end
end
g_PLOT_TYPE_LAND,g_PLOT_TYPE_OCEAN,g_PLOT_TYPE_HILLS,g_PLOT_TYPE_MOUNTAIN=2,3,1,0
dofile("Maps/BBC_Template3.lua")
local data=BBC_Template3Data
local expected={
    ENGLAND=7436,FRANCE=5896,GERMANY=6607,AMERICA=4224,BRAZIL=2533,JAPAN=4247,
    RUSSIA=8602,RB_RB=8028,STR_UKRAINE=7058,CHINA=7780,NORTH_KOREA=8646,
    INDIA=6952,IRAN=5851,ISRAEL=5421,ARABIA=4741,TURKEY=2918,SOUTH_KOREA=1642
}
-- Draft 21
local wonders={
    FEATURE_CLIFFS_DOVER={7010,7011},
    FEATURE_IKKIL={5340},
    FEATURE_MATTERHORN={7170},
    FEATURE_YOSEMITE={4079,4220},
    FEATURE_PANTANAL={1833,1834,1973,1974},
    FEATURE_EYJAFJALLAJOKULL={3689,3690},
    FEATURE_UBSUNUR_HOLLOW={9440,9441,9301,9302},
    FEATURE_PAMUKKALE={7614,7754},
    FEATURE_DEVILSTOWER={6221},
    FEATURE_ZHANGYE_DANXIA={7365,7366,7505},
    FEATURE_TSINGY={9350},
    FEATURE_DELICATE_ARCH={6247},
    FEATURE_WHITEDESERT={5010,5011,5150,5151},
    FEATURE_DEAD_SEA={4862,5002},
    FEATURE_EYE_OF_THE_SAHARA={5161,5300,5301},
    FEATURE_GIANTS_CAUSEWAY={2078,2218},
    FEATURE_VESUVIUS={804},
    FEATURE_HA_LONG_BAY={5225,5365},
    FEATURE_BERMUDA_TRIANGLE={4268,4269,4408},
    FEATURE_FOUNTAIN_OF_YOUTH={1022},
    FEATURE_PAITITI={3582,3583,3723},
    FEATURE_GALAPAGOS={5487,5627},
    FEATURE_GOBUSTAN={2863,2864,3003},
    FEATURE_RORAIMA={7799,7939,7940,8080},
    FEATURE_CRATER_LAKE={1816},
}
local natural={}
for k in pairs(wonders) do natural[k]=true end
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
        assert(wonders[k] and #indices==#wonders[k])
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
            if replacement=="major" and n==1 and offset==0 then civ="CIVILIZATION_CANADA" end
            if replacement=="duplicate" and n==1 and offset>0 then civ=roster[2][1] end
            PlayerConfigurations[id]={GetCivilizationTypeName=function() return civ end}
            Players[id]={SetStartingPlot=function(self,p) self.start=p end}
            result[n]=id
        end
        return result
    end
    local majors,minors=fill(data.majors,0),fill(data.minors,32)
    PlayerManager={GetAliveMajorIDs=function() return majors end,GetAliveMinorIDs=function() return minors end}
    if replacement=="short" then table.remove(minors) end
    if replacement then
        local ok,err=pcall(GenerateMap)
        assert(not ok and tostring(err):find("BBC template 3:",1,true))
        for _,p in pairs(Players) do assert(not p.start) end
        return
    end
    GenerateMap()
    local variable=0
    for _,row in ipairs(data.luxuryVariants[shift%4+1]) do
        for index in row[2]:gmatch("%d+") do
            assert(nodes[tonumber(index)].resource==row[1])
            variable=variable+1
        end
    end
    assert(variable==462 and #data.luxuryVariants==4)
    local used={}
    for id,player in pairs(Players) do
        local p=player.start
        assert(p and not used[p.i])
        used[p.i]=id
        if id<17 then
            local key=PlayerConfigurations[id]:GetCivilizationTypeName():sub(14)
            assert(p.i==expected[key],key)
        end
    end
    for _,row in ipairs(data.minors) do
        local id=used[row[3]*140+row[2]]
        assert(PlayerConfigurations[id]:GetCivilizationTypeName()==row[1])
    end
    assert(#majors==17 and #minors==24 and totals.terrain==10360)
    assert(totals.feature==2764 and totals.resource==2252 and totals.hut==73)
    -- Two northern and three southern water paths, including the wrap.
    -- The Arctic outpost leaves both northern paths to its south.
    for _,i in ipairs({10271,10272,10273,10274,10275,10276,10132,10133,10134,10135}) do
        assert(nodes[i].terrain:find("SNOW") and nodes[i].continent and not nodes[i].feature)
    end
    assert(nodes[4997].terrain=="TERRAIN_PLAINS" and nodes[4997].continent==nodes[4996].continent)
    for i=4996,4998 do assert(not nodes[i]:IsWater() and not nodes[i]:IsImpassable()) end
    local traversed={}
    for _,route in ipairs({
        {10220,10221,10082,9942,9943,9944,9805,9665,9666,9667,9808,9809,9810,9950,9951,9952,9953,10094,10095,10235,10236,10237,10238,10239,10240,10241,10242,10243,10244,10245,10246,10247,10248,10249,10110,9970,9971,9972,9833,9834,9835,9836,9696,9697,9838,9839,9840,9841,9981,10122,10123,10263,10264,10265,10266,10267,10268,10269,10130,9990,9991,9992,9993,9994,9995,9996,10137,10277,10278,10279,10280,10281,10282,10283,10284,10285,10286,10287,10288,10289,10290,10151,10011,10012,9873,9874,9875,9876,9877,9878,9879,9880,10020,10161,10162,10163,10164,10165,10166,10167,10168,10028,10029,10030,9891,9892,10032,10033,10174,10314,10315,10316,10317,10318,10319,10320,10321,10322,10323,10324,10325,10326,10327,10328,10329,10330,10331,10332,10193,10053,10054,9915,9916,9917,9918,10058,10199,10200,10340,10341,10342,10343,10344,10345,10346,10347,10348,10209,10069,10070,9931,9932,9792,9793,9794,9935,9936,10076,10217,10218,10358,10359},
        {10080,10081,9941,9802,9803,9804,9664,9525,9526,9527,9528,9668,9669,9670,9811,9812,9813,9814,9954,9955,10096,10097,10098,10099,10100,10101,10102,10103,10104,10105,10106,10107,10108,10109,9969,9830,9831,9832,9692,9693,9694,9695,9556,9557,9558,9698,9699,9700,9701,9842,9982,9983,10124,10125,10126,10127,10128,9988,9849,9850,9851,9852,9853,9854,9855,9856,9857,9997,10138,10139,10140,10141,10142,10143,10144,10145,10146,10147,10148,10149,10150,10010,9871,9872,9732,9733,9734,9735,9736,9737,9738,9739,9740,9881,10021,10022,10023,10024,10025,10026,10027,9888,9889,9890,9750,9751,9752,9893,9894,10034,10175,10176,10177,10178,10179,10180,10181,10182,10183,10184,10185,10186,10187,10188,10189,10190,10191,10192,10052,9913,9914,9774,9775,9776,9777,9778,9919,10059,10060,10201,10202,10203,10204,10205,10206,10207,10208,10068,9929,9930,9790,9791,9652,9653,9654,9655,9795,9796,9937,10077,10078,10219},
        {0,1,2,3,4,5,6,7,8,9,10,11,151,152,293,294,434,435,436,577,578,718,719,720,581,582,442,443,444,445,306,166,27,28,29,30,31,32,33,34,35,36,37,38,39,40,41,42,43,44,45,46,47,48,49,50,51,52,53,54,55,56,57,58,198,199,340,480,481,622,623,624,625,626,627,628,629,630,770,771,772,633,634,635,636,637,638,639,640,500,361,362,222,223,224,225,226,227,228,229,370,510,511,652,653,654,514,375,376,236,97,98,99,100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,119,120,121,122,123,124,125,126,127,267,268,409,410,550,551,552,693,694,695,696,556,417,418,278,139},
        {140,141,142,143,144,145,146,147,148,149,150,291,292,432,433,574,575,576,716,717,858,859,860,861,721,722,583,584,585,586,446,307,167,168,169,170,171,172,173,174,175,176,177,178,179,180,181,182,183,184,185,186,187,188,189,190,191,192,193,194,195,196,197,338,339,479,620,621,761,762,763,764,765,766,767,768,769,910,911,912,913,773,774,775,776,777,778,779,780,641,642,643,644,645,646,647,648,649,650,651,791,792,793,794,655,515,516,377,237,238,239,240,241,242,243,244,245,246,247,248,249,250,251,252,253,254,255,256,257,258,259,260,261,262,263,264,265,266,407,408,548,549,690,691,692,832,833,834,835,836,697,557,558,419,279},
        {280,281,282,283,284,285,286,287,288,289,290,430,431,572,573,713,714,715,856,857,997,998,999,1000,1001,862,863,723,724,725,726,587,447,308,309,310,311,312,313,314,315,316,317,318,319,320,321,322,323,324,325,326,327,328,329,330,331,332,333,334,335,336,337,477,478,619,759,760,901,902,903,904,905,906,907,908,909,1049,1050,1051,1052,1053,914,915,916,917,918,919,920,921,781,782,783,784,785,786,787,788,789,790,931,932,933,934,935,795,656,657,517,378,379,380,381,382,383,384,385,386,387,388,389,390,391,392,393,394,395,396,397,398,399,400,401,402,403,404,405,406,546,547,688,689,829,830,831,972,973,974,975,976,977,837,698,699,559},
    }) do
        for n,i in ipairs(route) do
            local j=route[n%#route+1]
            local y=math.floor(i/140)
            local dy=math.abs(y-math.floor(j/140))
            local dx=(j%140-i%140+70)%140-70
            assert((dy==0 and math.abs(dx)==1) or (dy==1 and (dx==0 or dx==2*(y%2)-1)))
            assert(nodes[i]:IsWater() and not natural[nodes[i].feature] and not traversed[i])
            traversed[i]=true
        end
    end
    local polarStarts={[10171]=true,[9975]=true,[10055]=true,[553]=true,[580]=true}
    for _,i in ipairs({9949,10089,9948,9975,10115,10116,10015,10155,10156,10055,10196,10056,9934,9933,10073,580,579,439,489,490,350,512,372,373,553,414,413}) do
        local p=nodes[i]
        assert(p.continent and p.terrain:find("SNOW") and not p:IsImpassable())
        assert(not (p.feature or p.resource or p.hut or (used[i] and not polarStarts[i])))
    end
    for i,key in pairs({
        [9809]="FISH",
        [9950]="COD",
        [9807]="OIL",
        [10087]="COPPER",
        [9836]="FISH",
        [9697]="WHALES",
        [9977]="COPPER",
        [9979]="GRANITE",
        [9876]="FISH",
        [10017]="CRABS",
        [10013]="GAS",
        [10019]="COPPER",
        [9916]="FISH",
        [10054]="SALMON",
        [10198]="GRANITE",
        [9793]="FISH",
        [9935]="COD",
        [10212]="URANIUM",
        [719]="FISH",
        [581]="WHALES",
        [578]="SALMON",
        [159]="GAS",
        [298]="GRANITE",
        [630]="FISH",
        [771]="CRABS",
        [633]="WHALES",
        [211]="URANIUM",
        [353]="COPPER",
        [652]="FISH",
        [654]="SALMON",
        [234]="PLATINUM",
        [693]="FISH",
        [695]="COD",
        [275]="OIL",
        [411]="COPPER",
    }) do assert(nodes[i].resource=="RESOURCE_"..key) end
    for _,i in ipairs({661,665}) do assert(nodes[i].resource=="RESOURCE_GRANITE") end
    assert(totals[0]+totals[1]+totals[2]==1125)
    for _,v in ipairs({{14,53,"OIL"},{19,53,"ALUMINUM"},{135,56,"ALUMINUM"},
                        {66,61,"ALUMINUM"},{64,67,"URANIUM"},{110,41,"IRON"},
                        {8,55,"URANIUM"},{115,47,"COAL"},
                        {63,60,"CATTLE"},{62,62,"SHEEP"}}) do
        assert(Map.GetPlot(v[1],v[2]).resource=="RESOURCE_"..v[3])
    end
    assert(Map.GetPlot(8,55).terrain=="TERRAIN_PLAINS")
    assert(Map.GetPlot(110,42).terrain=="TERRAIN_PLAINS_HILLS")
    assert(Map.GetPlot(111,43).terrain=="TERRAIN_PLAINS_HILLS")
    for _,i in ipairs({5010,5011,5150,5151}) do
        assert(nodes[i].feature=="FEATURE_WHITEDESERT" and nodes[i].terrain=="TERRAIN_DESERT")
    end
    for _,i in ipairs({3767,3768,3907,3908,5160,4521,4522,8556,8557,8697,3549}) do assert(not nodes[i].feature) end
    assert(Map.GetPlot(70,61).resource~="RESOURCE_ALUMINUM")
    assert(Map.GetPlot(111,34).resource~="RESOURCE_IRON")
    for x=39,44 do assert(Map.GetPlot(x,39):IsWater()) end
    for x=43,46 do assert(Map.GetPlot(x,40):IsWater()) end
    for x=42,43 do assert(Map.GetPlot(x,41):IsWater()) end
    for x=44,45 do assert(Map.GetPlot(x,41):IsWater()) end
    for x=43,45 do assert(Map.GetPlot(x,42):IsWater()) end
    assert(Map.GetPlot(43,43):IsWater() and not Map.GetPlot(46,43):IsWater())
    assert(Map.GetPlot(50,43).resource=="RESOURCE_HORSES")
    assert(Map.GetPlot(50,45).resource=="RESOURCE_SANDALWOOD")
    assert(nodes[5927].resource)
    assert(Map.GetPlot(52,43).resource=="RESOURCE_SANDALWOOD")
    assert(Map.GetPlot(49,44).resource=="RESOURCE_SANDALWOOD")
    for y=29,31 do
        for x=79,86 do assert(Map.GetPlot(x,y):IsWater()) end
    end
    assert(Map.GetPlot(82,32).resource=="RESOURCE_TIGER")
    assert(Map.GetPlot(81,24).resource=="RESOURCE_MAPLE")
    assert(Map.GetPlot(81,26).hut=="IMPROVEMENT_GOODY_HUT")
    assert(nodes[3302].resource=="RESOURCE_DATES" and nodes[5141].resource=="RESOURCE_RICE")
    assert(nodes[4720].continent and not nodes[4720]:IsWater())
    for _,i in ipairs({4001,4002,4003,4004,4005,3861}) do
        local p=nodes[i]
        assert(p:IsWater() and not (p.continent or p.hut or p.resource or p.feature))
    end
    for _,i in ipairs({3709,3710,3849,3584,3585,3444,3725,3303}) do
        assert(nodes[i].continent and not nodes[i]:IsWater())
    end
    for feature,indices in pairs(wonders) do
        for _,i in ipairs(indices) do
            local p=nodes[i]
            assert(p.feature==feature and not (p.hut or p.resource or used[i]),feature)
        end
    end
    for _,i in ipairs({6807,7091,7231,6953}) do
        local p=nodes[i]
        assert(p.terrain=="TERRAIN_GRASS" and p.feature=="FEATURE_FLOODPLAINS_GRASSLAND")
        assert(p.resource=="RESOURCE_RICE")
    end
    for _,i in ipairs({6808,6667}) do
        assert(nodes[i].feature=="FEATURE_FLOODPLAINS_GRASSLAND" and not nodes[i].resource)
    end
    assert(nodes[6668].resource=="RESOURCE_WHEAT" and nodes[6811].resource=="RESOURCE_CATTLE")
    assert(nodes[6809].terrain=="TERRAIN_PLAINS_HILLS" and nodes[6948].terrain=="TERRAIN_PLAINS_HILLS")
    assert(nodes[6810].terrain=="TERRAIN_GRASS_HILLS" and nodes[6950].terrain=="TERRAIN_PLAINS_HILLS")
    assert(used[3581] and not used[3582] and not Map.GetPlot(82,25):IsWater())
    -- Japanese archipelago.
    local island={Map.GetPlot(48,23)}
    local seen={[island[1].i]=true}
    for _,tile in ipairs(island) do
        local x,y=tile.i%140,tile.i//140
        for dy=-1,1 do
            local left=dy==0 and -1 or y%2-1
            for dx=left,(dy==0 and 1 or y%2) do
                local q=Map.GetPlot(x+dx,y+dy)
                if q and not seen[q.i] and not q:IsWater() then
                    seen[q.i]=true
                    island[#island+1]=q
                end
            end
        end
    end
    assert(#island==135 and seen[21*140+59] and used[18*140+71] and seen[18*140+71])
    local japan=Map.GetPlot(47,30)
    assert(seen[japan.i] and japan[1]==4 and Map.GetPlot(47,31):IsWater())
    -- Each single-hex land bridge must be traversable and separate two lobes.
    local west,east=26*140+53,23*140+61
    local function reach(origin,closed)
        local q,visited={origin},{[origin]=true}
        for _,i in ipairs(q) do
            local x,y=i%140,i//140
            for dy=-1,1 do
                for dx=(dy==0 and -1 or y%2-1),(dy==0 and 1 or y%2) do
                    local j=(y+dy)*140+x+dx
                    if seen[j] and not closed[j] and not visited[j] then
                        q[#q+1]=j
                        visited[j]=true
                    end
                end
            end
        end
        return #q
    end
    local closed={[west]=true,[east]=true}
    assert(reach(4247,closed)==48 and reach(21*140+59,closed)==37 and reach(17*140+69,closed)==48)
    local blocked={}
    for _,tile in ipairs(island) do
        if tile:IsImpassable() or tile.feature=="FEATURE_GOBUSTAN" or tile.feature=="FEATURE_EYJAFJALLAJOKULL" then blocked[tile.i]=true end
    end
    assert(reach(4247,blocked)==121)
    for _,bridge in ipairs({west,east}) do
        blocked[bridge]=true
        assert(reach(4247,blocked)<120)
        blocked[bridge]=nil
    end
    for _,xy in ipairs({{75,33},{71,29},{67,25},{70,16},{65,26}}) do
        assert(Map.GetPlot(xy[1],xy[2]):IsWater())
    end
    assert(not Map.GetPlot(66,14):IsWater())
    assert(Map.GetPlot(22,14).terrain=="TERRAIN_OCEAN")
    -- Only the former peninsula; the neighbouring islands stay above water.
    local flooded={
        863,864,865,866,999,1000,1002,1003,1004,1140,
        1141,1142,1143,1144,1145,1278,1279,1280,1281,1282,
        1283,1284,1419,1420,1421,1422,1423,1424,1425,1559,
        1560,1561,1562,1563,1564,1700,1701,1702,1703,1704,
        1705,1706,1838,1839,1840,1841,1842,1843,1844,1845,
        1978,1979,1980,1981,1982,1983,1984,1985,1986,2118,
        2119,2120,2121,2122,2123,2124,2125,2260,2261,2262,
        2263,2264,2265,2266,
    }
    assert(#flooded==74)
    for _,i in ipairs(flooded) do assert(nodes[i]:IsWater()) end
    assert(Map.GetPlot(60,22).resource=="RESOURCE_URANIUM")
    assert(Map.GetPlot(27,18).resource=="RESOURCE_COAL")
    assert(Map.GetPlot(60,19):IsWater() and Map.GetPlot(60,19).resource)
    assert(Map.GetPlot(60,27):IsWater() and Map.GetPlot(60,27).resource=="RESOURCE_OIL")
    assert(Map.GetPlot(63,21).feature=="FEATURE_GOBUSTAN")
    local peaks=0
    for y=45,48 do
        for x=46,57 do
            if Map.GetPlot(x,y):IsImpassable() then peaks=peaks+1 end
        end
    end
    assert(peaks==10 and Map.GetPlot(53,48).feature=="FEATURE_VOLCANO")
    for _,xy in ipairs({{47,45},{47,46},{49,47},{50,46},{52,46},{52,47},{54,48},{56,47}}) do
        local p=Map.GetPlot(xy[1],xy[2])
        assert(not p:IsWater() and not p:IsImpassable())
    end
    assert(not Map.GetPlot(43,38):IsWater())
    for _,p in pairs(Players) do assert(not p.start.resource) end
end
for shift=0,16 do run(shift,false) end
run(3,"major") run(3,"short") run(3,"duplicate")
print("PASS: Template 3 fixed resources, island and starts")
