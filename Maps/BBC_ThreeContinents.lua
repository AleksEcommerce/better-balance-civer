-- Gathering Storm supplies climate, hydrology, resources, starts and goodies.
-- Override only this script's land generator and final start allocation.
include "Continents_Islands"

local function random(n)
    return TerrainBuilder.GetRandomNumber(n, "BBC Three Continents")
end

local function neighbors(i, w, h, visit)
    local x, y = i % w, math.floor(i / w)
    visit(y*w + (x-1)%w)
    visit(y*w + (x+1)%w)
    for dy = -1, 1, 2 do
        if y+dy >= 0 and y+dy < h then
            local base = (y+dy)*w
            visit(base + (x+y%2-1)%w)
            visit(base + (x+y%2)%w)
        end
    end
end

-- Remember the original region of each mainland tile. Area IDs are assigned
-- later by the engine and can change when rivers and lakes are generated.
local mainland={}

-- Grow connected land from three seeds. A shared, wandering ocean boundary
-- keeps adjacent regions apart, including the seam of the cylindrical map.
function GeneratePlotTypes(age)
    local w,h = Map.GetGridSize()
    local sea = MapConfiguration.GetValue("sea_level")
    local percent = ({36,32,28})[sea] or (28+random(9))
    local target = math.floor(w*h*percent/300)
    local flags = TerrainBuilder.GetFractalFlags()
    local noise = Fractal.Create(w,h,3,flags,6,5)
    local bend = Fractal.Create(w,h,2,flags,6,5)
    local shift = random(w)
    local plots,region,score = {},{},{}
    mainland={}
    -- Two opposing capes. X wraps, Y increases northward. Keep two open
    -- columns at the neck and widen the bay more rapidly to the south.
    local neck=math.floor(h*(59+random(7))/100)
    local axis=math.floor(w/3)
    local extent=math.max(4,math.floor(w/9))
    local function shore(y,side)
        local dy=neck-y
        local reach=math.floor(math.abs(dy)*(dy>0 and 63 or 39)/100)
        local rough=math.floor((noise:GetHeight((shift+axis+side*7)%w,y)-128)/48)
        if dy==0 then return 1 end
        local width=1+math.min(math.floor(extent*0.68),math.max(0,reach+rough))
        if dy>=4 then width=math.max(width,4) end
        return width
    end
    local offset={}
    for y=0,h-1 do
        offset[y]=shift+math.floor((bend:GetHeight(0,y)-128)*w/1800)
        if y>0 then offset[y]=math.max(offset[y-1]-1,math.min(offset[y-1]+1,offset[y])) end
    end
    for r=0,2 do
        local cy = math.floor(h*(44+random(13))/100)
        local seed, best = nil, math.huge
        for y=2,h-3 do
            local coast=r<2 and shore(y,r) or 0
            for x=0,w-1 do
                local u = (x-offset[y])%w
                local dx = 6*u-(2*r+1)*w
                local inland=r==0 and axis-1-u or u-axis
                local facing=r<2 and math.abs(u-axis)<=extent+2
                local edge=facing and coast or 0
                if (facing and inland>=edge) or (not facing and math.abs(dx)<=w-9) then
                    local i = y*w+x
                    region[i] = r
                    local radius = math.floor(180*dx*dx/(w*w)+850*(y-cy)^2/(h*h))
                    score[i] = radius + 255-noise:GetHeight(x,y)
                    if r<2 and inland>=1 and inland<=extent then
                        -- Give each cape a broad, curved base rather than a straight spit.
                        local dy=math.abs(y-neck)
                        local breadth=1+math.floor(inland*0.52)
                        if dy<=breadth then
                            score[i]=math.floor(score[i]/6)
                        elseif dy<=breadth+3 then
                            score[i]=math.floor(score[i]*(dy-breadth+1)/5)
                        end
                    end
                    if radius < best then seed,best = i,radius end
                end
            end
        end
        local buckets,seen,low = {},{},math.huge
        local function offer(i)
            if seen[i] or region[i] ~= r or plots[i] then return end
            -- A steep bend must never join two continents.
            local blocked = false
            neighbors(i,w,h,function(j)
                if plots[j] and region[j] ~= r then blocked=true end
            end)
            if blocked then return end
            seen[i] = true
            local s = score[i]
            buckets[s] = buckets[s] or {}
            table.insert(buckets[s],i)
            low = math.min(low,s)
        end
        -- Grow out from each tip so even a low land budget retains both capes.
        if r<2 then
            local x=axis+(r==0 and -2 or 1)
            seed=neck*w+(x+offset[neck])%w
        end
        offer(seed)
        for count=1,target do
            while low<=1000 and (not buckets[low] or #buckets[low]==0) do low=low+1 end
            assert(low<=1000,"BBC: insufficient space for continent")
            local i = table.remove(buckets[low])
            plots[i] = g_PLOT_TYPE_LAND
            mainland[i]=r
            neighbors(i,w,h,offer)
        end
    end

    -- Isolated archipelagos; reserve a water ring around every island group.
    local reserved = {}
    local function reserve(j) reserved[j]=true end
    for i=0,w*h-1 do
        if plots[i] then neighbors(i,w,h,reserve) end
    end
    local remaining = math.floor(w*h*0.06)
    -- Scatter a small chain in the wider southern mouth. Keep a navigable
    -- central channel and prevent the ordinary island pass filling the strait.
    local bay={}
    for y=2,h-3 do
        for dx=-extent,extent-1 do
            local i=y*w+(axis+offset[y]+dx)%w
            if math.abs(y-neck)<=math.floor(h*0.29) then
                bay[i]=true
                if dx==-1 or dx==0 then reserved[i]=true end
            end
        end
    end
    local side=random(2)
    local step=math.max(2,math.floor(h/20))
    for dy=math.max(5,math.floor(h*0.09)),math.floor(h*0.29),step do
        local y=neck-dy
        local candidates={}
        for pass=0,1 do
            for distance=1,math.min(5,extent-1) do
                local dx=(side+pass)%2==0 and -1-distance or distance
                local j=y*w+(axis+offset[y]+dx)%w
                if not plots[j] and not reserved[j] then candidates[#candidates+1]=j end
            end
            if #candidates>0 then break end
        end
        if #candidates>0 then
            local i=candidates[1+random(#candidates)]
            local group={i}
            plots[i]=g_PLOT_TYPE_LAND
            for n=1,random(4) do
                local options={}
                neighbors(group[#group],w,h,function(j)
                    if bay[j] and not reserved[j] and not plots[j] then options[#options+1]=j end
                end)
                if #options==0 then break end
                local j=options[1+random(#options)]
                group[#group+1]=j
                plots[j]=g_PLOT_TYPE_LAND
            end
            for _,j in ipairs(group) do neighbors(j,w,h,reserve) end
            remaining=remaining-#group
            side=1-side
        end
    end
    for i=0,w*h-1 do if bay[i] then reserved[i]=true end end
    for attempt=1,w*h do
        if remaining<=0 then break end
        local seed = w+random(w*(h-2))
        if not reserved[seed] and not plots[seed] then
            local group = {seed}
            plots[seed]=g_PLOT_TYPE_LAND
            remaining=remaining-1
            local size = 1+random(math.min(20,math.floor(target/8)))
            for n=2,size do
                if remaining<=0 then break end
                local options={}
                neighbors(group[1+random(#group)],w,h,function(j)
                    if not reserved[j] and not plots[j] and j>=w and j<w*(h-1) then
                        table.insert(options,j)
                    end
                end)
                if #options>0 then
                    local j=options[1+random(#options)]
                    plots[j]=g_PLOT_TYPE_LAND
                    table.insert(group,j)
                    remaining=remaining-1
                end
            end
            for _,j in ipairs(group) do neighbors(j,w,h,reserve) end
        end
    end
    for i=0,w*h-1 do
        plots[i]=plots[i] or g_PLOT_TYPE_OCEAN
        TerrainBuilder.SetTerrainType(Map.GetPlotByIndex(i),
            plots[i]==g_PLOT_TYPE_OCEAN and g_TERRAIN_TYPE_OCEAN or g_TERRAIN_TYPE_DESERT)
    end
    AreaBuilder.Recalculate()
    local args={world_age=age+1,iW=w,iH=h,iFlags=flags,blendRidge=10,blendFract=5,extra_mountains=5}
    return AddLonelyMountains(ApplyTectonics(args,plots),8+age*3)
end

-- Map groups to the two six-slot landmasses and the five-slot one.
-- Match civilizations, never lobby slot numbers or leader names.
local groups = {
    {"RUSSIA","RB_RB","STR_UKRAINE","CHINA","NORTH_KOREA","SOUTH_KOREA"},
    {"ENGLAND","AMERICA","FRANCE","GERMANY","BRAZIL","JAPAN"},
    {"IRAN","ARABIA","ISRAEL","TURKEY","INDIA"}
}

-- Keep the anchor fixed and choose its two neighbors. The remaining
-- sites form a second trio on six-player continents or a pair on five.
local function clusterNeighbors(order,positions,anchor)
    local distances={}
    for i=1,#order do
        distances[i]={}
        for j=i+1,#order do
            distances[i][j]=Map.GetPlotDistance(
                positions[order[i]]:GetIndex(),positions[order[j]]:GetIndex())
        end
    end
    local best,span,total,changes=nil,math.huge,math.huge,math.huge
    for a=2,#order-1 do
        for b=a+1,#order do
            local withAnchor={[1]=true,[a]=true,[b]=true}
            local longest,sum,swaps=0,0,0
            for i=1,#order do
                if i>3 and withAnchor[i] then swaps=swaps+1 end
                for j=i+1,#order do
                    if withAnchor[i]==withAnchor[j] then
                        local d=distances[i][j]
                        longest=math.max(longest,d)
                        sum=sum+d
                    end
                end
            end
            -- Protect the more dispersed group first. Prefer fewer moves on ties.
            if longest<span or (longest==span and
                (sum<total or (sum==total and swaps<changes))) then
                best,span,total,changes=withAnchor,longest,sum,swaps
            end
        end
    end
    local j=4
    for i=2,3 do
        if not best[i] then
            while not best[j] do j=j+1 end
            local left,right=order[i],order[j]
            positions[left],positions[right]=positions[right],positions[left]
            Players[left]:SetStartingPlot(positions[left])
            Players[right]:SetStartingPlot(positions[right])
            j=j+1
        end
    end
    print("BBC neighbor groups",anchor,"longest pair",span,"total distance",total,"swaps",changes)
end

-- Floodplains may touch the capital. The dry desert starts farther out.
local IRAN = {minimum=2, maximum=4, radius=6, desert=10, bonusRadius=3, bonus=6}

local function flood(p)
    return p:GetTerrainType()==g_TERRAIN_TYPE_DESERT and p:GetFeatureType()==g_FEATURE_FLOODPLAINS
end

local function dry(p)
    local t=p:GetTerrainType()
    return not flood(p) and (t==g_TERRAIN_TYPE_DESERT or t==g_TERRAIN_TYPE_DESERT_HILLS)
end

local function bare(p)
    return p:GetFeatureType()==-1 and p:GetResourceType()==-1 and p:GetImprovementType()==-1
end

local function enrichIran(start,sites,occupied)
    local bonuses,allowed={},{}
    for row in GameInfo.Resources() do
        if row.ResourceClassType=="RESOURCECLASS_BONUS" then
            table.insert(bonuses,row.Index)
            allowed[row.Index]=true
        end
    end
    table.sort(bonuses)
    local count,choices=0,{}
    for _,p in ipairs(sites) do
        local i=p:GetIndex()
        local d=Map.GetPlotDistance(start:GetIndex(),i)
        if d>0 and d<=IRAN.bonusRadius and not occupied[i] then
            if allowed[p:GetResourceType()] then count=count+1
            elseif p:GetResourceType()==-1 and p:GetImprovementType()==-1 then
                table.insert(choices,{p=p,rank=d+(flood(p) and 0 or 10)})
            end
        end
    end
    table.sort(choices,function(a,b)
        if a.rank~=b.rank then return a.rank<b.rank end
        return a.p:GetIndex()<b.p:GetIndex()
    end)
    for _,c in ipairs(choices) do
        if count>=IRAN.bonus then break end
        for offset=0,#bonuses-1 do
            local resource=bonuses[1+(offset+count)%#bonuses]
            if ResourceBuilder.CanHaveResource(c.p,resource) then
                ResourceBuilder.SetResourceType(c.p,resource,1)
                if c.p:GetResourceType()==resource then count=count+1 end
                break
            end
        end
    end
    print("BBC Iran bonus tiles",count,"target",IRAN.bonus)
end

local function placeIran(id,sites,ids,minors)
    local origin=Players[id]:GetStartingPlot():GetIndex()
    local occupied={}
    for _,list in ipairs({ids,minors}) do
        for _,other in ipairs(list) do
            local p=Players[other]:GetStartingPlot()
            if other~=id and p then occupied[p:GetIndex()]=true end
        end
    end
    local function gap(i,list)
        local d=99
        for _,other in ipairs(list) do
            local p=Players[other]:GetStartingPlot()
            if other~=id and p then d=math.min(d,Map.GetPlotDistance(i,p:GetIndex())) end
        end
        return d
    end
    -- Prefer natural floodplains. A bare flat river tile can be used if
    -- the engine allows the desert floodplain feature there.
    local rivers={}
    for _,p in ipairs(sites) do
        local t=p:GetTerrainType()
        if flood(p) or (not occupied[p:GetIndex()] and bare(p) and p:IsRiver()
            and (t==g_TERRAIN_TYPE_GRASS or t==g_TERRAIN_TYPE_PLAINS or t==g_TERRAIN_TYPE_DESERT)) then
            table.insert(rivers,p)
        end
    end
    local plans={}
    for _,p in ipairs(sites) do
        local i=p:GetIndex()
        local river
        for _,q in ipairs(rivers) do
            if Map.GetPlotDistance(i,q:GetIndex())<=1 then
                if not river or flood(q) then river=q end
                if flood(q) then break end
            end
        end
        if river and not occupied[i] and (i==origin or (p:GetResourceType()==-1 and p:GetImprovementType()==-1)) then
            local dm,ds=gap(i,ids),gap(i,minors)
            if dm>=4 and ds>=3 then
                local nearest,count,spare=99,0,{}
                for _,q in ipairs(sites) do
                    local j=q:GetIndex()
                    local d=Map.GetPlotDistance(i,j)
                    if d<=IRAN.radius and j~=river:GetIndex() then
                        if dry(q) then
                            nearest=math.min(nearest,d)
                            count=count+1
                        elseif d>=IRAN.minimum and not occupied[j] and bare(q) then
                            local t=q:GetTerrainType()
                            if t==g_TERRAIN_TYPE_GRASS or t==g_TERRAIN_TYPE_PLAINS
                                or t==g_TERRAIN_TYPE_GRASS_HILLS or t==g_TERRAIN_TYPE_PLAINS_HILLS then
                                table.insert(spare,{p=q,d=d})
                            end
                        end
                    end
                end
                table.sort(spare,function(a,b)
                    if a.d~=b.d then return a.d<b.d end
                    return a.p:GetIndex()<b.p:GetIndex()
                end)
                local need=math.max(0,IRAN.desert-count,nearest>IRAN.maximum and 1 or 0)
                if nearest>=IRAN.minimum and #spare>=need and
                    (nearest<=IRAN.maximum or (spare[1] and spare[1].d<=IRAN.maximum)) then
                    local score=math.min(dm,10)*8+math.min(ds,6)*3-Map.GetPlotDistance(origin,i)
                    if p:IsFreshWater() then score=score+20 end
                    if flood(river) then score=score+2000 end
                    if i==origin and flood(river) and need==0 then score=score+5000 end
                    table.insert(plans,{p=p,river=river,score=score-need*100,need=need,spare=spare})
                end
            end
        end
    end
    table.sort(plans,function(a,b)
        if a.score~=b.score then return a.score>b.score end
        return a.p:GetIndex()<b.p:GetIndex()
    end)
    for _,plan in ipairs(plans) do
        local river=plan.river
        if not flood(river) then
            local old=river:GetTerrainType()
            TerrainBuilder.SetTerrainType(river,g_TERRAIN_TYPE_DESERT)
            if TerrainBuilder.CanHaveFeature(river,g_FEATURE_FLOODPLAINS) then
                TerrainBuilder.SetFeatureType(river,g_FEATURE_FLOODPLAINS)
            end
            if not flood(river) then TerrainBuilder.SetTerrainType(river,old) end
        end
        if flood(river) then
            for n=1,plan.need do
                local q=plan.spare[n].p
                local t=q:GetTerrainType()
                local hills=t==g_TERRAIN_TYPE_GRASS_HILLS or t==g_TERRAIN_TYPE_PLAINS_HILLS
                TerrainBuilder.SetTerrainType(q,hills and g_TERRAIN_TYPE_DESERT_HILLS or g_TERRAIN_TYPE_DESERT)
            end
            Players[id]:SetStartingPlot(plan.p)
            enrichIran(plan.p,sites,occupied)
            print("BBC Iran start",plan.p:GetIndex(),"new desert tiles",plan.need)
            return
        end
    end
    print("BBC Iran: no viable river and desert start")
end

-- Distances are in hexes from the starting settler. Prefer a substantial
-- natural tundra region, then compare start quality among qualifying sites.
local RUSSIA_TUNDRA = {minDistance=2, maxDistance=4, radius=6, target=10}
local function placeRussia(id,area,positions,ids,minors)
    local rule=RUSSIA_TUNDRA
    local tundra={}
    for _,p in ipairs(area.sites) do
        local t=p:GetTerrainType()
        if t==g_TERRAIN_TYPE_TUNDRA or t==g_TERRAIN_TYPE_TUNDRA_HILLS then
            table.insert(tundra,p:GetIndex())
        end
    end
    if #tundra==0 then return end
    local function nearby(i)
        local nearest,count=math.huge,0
        for _,tile in ipairs(tundra) do
            local d=Map.GetPlotDistance(i,tile)
            if d<rule.minDistance then return 0 end
            if d<=rule.radius then count=count+1 end
            nearest=math.min(nearest,d)
        end
        if nearest>rule.maxDistance then return 0 end
        return count
    end
    local origin=positions[id]:GetIndex()
    local function gap(i,list)
        local d=99
        for _,other in ipairs(list) do
            local q=Players[other]:GetStartingPlot()
            if other~=id and q then d=math.min(d,Map.GetPlotDistance(i,q:GetIndex())) end
        end
        return d
    end
    local best,value,bestCount=nil,-math.huge,0
    for _,p in ipairs(area.sites) do
        local i=p:GetIndex()
        local count=nearby(i)
        if count>0 and (i==origin or (p:GetResourceType()==-1 and p:GetImprovementType()==-1)) then
            local major,minor=gap(i,ids),gap(i,minors)
            if major>=6 and minor>=3 then
                local score=math.min(major,10)*6-Map.GetPlotDistance(origin,i)
                if p:IsFreshWater() then score=score+20 elseif p:IsCoastalLand() then score=score+8 end
                local t=p:GetTerrainType()
                if t==g_TERRAIN_TYPE_GRASS or t==g_TERRAIN_TYPE_PLAINS
                    or t==g_TERRAIN_TYPE_GRASS_HILLS or t==g_TERRAIN_TYPE_PLAINS_HILLS then
                    score=score+12
                end
                local priority=math.min(count,rule.target)
                local current=math.min(bestCount,rule.target)
                if priority>current or (priority==current and score>value) then
                    best,value,bestCount=p,score,count
                end
            end
        end
    end
    if best then
        Players[id]:SetStartingPlot(best)
        positions[id]=best
        print("BBC Russia near tundra",best:GetIndex(),"tiles",bestCount)
    else
        print("BBC Russia: no safe tundra start, keeping original site")
    end
end

local function assignGroups(ids,top,byId,minors)
    if #ids ~= 17 then return end
    -- Use a stable tie break for the two equal-capacity continents,
    -- independent of how many starts each had before balancing.
    table.sort(top,function(a,b)
        if a.goal~=b.goal then return a.goal>b.goal end
        if a.size~=b.size then return a.size>b.size end
        return a.first<b.first
    end)
    local roster,positions,occupied = {},{},{}
    for _,id in ipairs(ids) do
        local config=PlayerConfigurations[id]
        local civ=config and config:GetCivilizationTypeName()
        if not civ or roster[civ] then return end
        roster[civ]=id
        local p=Players[id]:GetStartingPlot()
        if not p or occupied[p:GetIndex()] then return end
        occupied[p:GetIndex()]=true
        positions[id]=p
    end

    -- Validate the entire roster and all capacities before changing any start.
    local target,order={},{}
    for i,group in ipairs(groups) do
        for _,name in ipairs(group) do
            local id=roster["CIVILIZATION_"..name]
            if not id then return end
            target[id]=top[i]
            table.insert(order,id)
        end
    end
    local function area(id) return byId[positions[id]:GetArea()] end
    for i,group in ipairs(groups) do
        local count=0
        for _,id in ipairs(order) do
            if area(id)==top[i] then count=count+1 end
        end
        if count~=#group then
            print("BBC: cannot assign groups, unexpected capacity",i,count)
            return
        end
    end

    -- Swap existing major starts only. Prefer a reciprocal swap and never
    -- displace a civilization already on its assigned continent.
    for _,id in ipairs(order) do
        if area(id)~=target[id] then
            local partner
            for _,other in ipairs(order) do
                if area(other)==target[id] and area(other)~=target[other] then
                    partner=other
                    if target[other]==area(id) then break end
                end
            end
            positions[id],positions[partner]=positions[partner],positions[id]
            Players[id]:SetStartingPlot(positions[id])
            Players[partner]:SetStartingPlot(positions[partner])
        end
    end
    placeRussia(roster.CIVILIZATION_RUSSIA,top[1],positions,ids,minors)
    clusterNeighbors({order[1],order[2],order[3],order[4],order[5],order[6]},positions,"Russia")
    -- Keep the continent allocation order intact. Each row is one trio.
    clusterNeighbors({
        roster.CIVILIZATION_ENGLAND, roster.CIVILIZATION_FRANCE, roster.CIVILIZATION_GERMANY,
        roster.CIVILIZATION_AMERICA, roster.CIVILIZATION_BRAZIL, roster.CIVILIZATION_JAPAN
    },positions,"England")
    for i,group in ipairs(groups) do
        print("BBC group",i,top[i].first,table.concat(group,", "))
    end
    return roster,positions
end

local function balance()
    AreaBuilder.Recalculate()
    local w,h = Map.GetGridSize()
    local areas,byId = {},{}
    for i=0,w*h-1 do
        local p=Map.GetPlotByIndex(i)
        if not p:IsWater() then
            local id=p:GetArea()
            if not byId[id] then
                byId[id]={first=i,size=0,sites={},count=0}
                table.insert(areas,byId[id])
            end
            local a=byId[id]
            a.size=a.size+1
            if mainland[i]~=nil then a.region=mainland[i] end
            if not p:IsImpassable() and not p:IsNaturalWonder()
                and p:GetTerrainType()~=g_TERRAIN_TYPE_SNOW
                and p:GetTerrainType()~=g_TERRAIN_TYPE_SNOW_HILLS then
                table.insert(a.sites,p)
            end
        end
    end
    table.sort(areas,function(a,b)
        if a.size==b.size then return a.first<b.first end
        return a.size>b.size
    end)
    if not areas[3] or areas[3].size<areas[1].size*0.65
        or (areas[4] and areas[4].size>areas[3].size*0.5) then
        print("BBC: unexpected land split after terrain generation")
        return
    end
    local ids={}
    local minors,minorSet={},{}
    for _,id in ipairs(PlayerManager.GetAliveMinorIDs()) do
        table.insert(minors,id)
        minorSet[id]=true
    end
    local starts,occupied={},{}
    local function remember(id)
        local p=Players[id]:GetStartingPlot()
        if p then starts[id]=p; occupied[p:GetIndex()]=id end
    end
    for _,id in ipairs(minors) do remember(id) end
    for _,id in ipairs(PlayerManager.GetAliveMajorIDs()) do
        remember(id)
        local p=starts[id]
        -- Preserve special ocean starts (e.g. Kupe). They still block nearby sites.
        if p and p:IsWater() then
            table.insert(minors,id)
        else
            table.insert(ids,id)
            if p then
                local a=byId[p:GetArea()]
                a.count=a.count+1
            end
        end
    end
    -- Award remainder slots to already populated continents first.
    local top={areas[1],areas[2],areas[3]}
    table.sort(top,function(a,b)
        -- For the 17-player roster reserve both six-slot regions at the strait.
        if #ids==17 and (a.region==2)~=(b.region==2) then return b.region==2 end
        if a.count~=b.count then return a.count>b.count end
        if a.size~=b.size then return a.size>b.size end
        return a.first<b.first
    end)
    local moves={}
    for i=1,3 do
        local a=top[i]
        a.goal=math.floor((#ids+3-i)/3)
        a.keep=a.goal
    end
    -- Keep existing starts whenever possible. Move the most crowded first.
    local function distance(p,list,skip)
        local d=99
        for _,id in ipairs(list) do
            if id~=skip and starts[id] then
                d=math.min(d,Map.GetPlotDistance(p:GetIndex(),starts[id]:GetIndex()))
            end
        end
        return d
    end
    local ranked={}
    for _,id in ipairs(ids) do
        table.insert(ranked,{id=id,d=starts[id] and distance(starts[id],ids,id) or 0})
    end
    table.sort(ranked,function(a,b)
        if a.d==b.d then return a.id<b.id end
        return a.d>b.d
    end)
    for _,row in ipairs(ranked) do
        local p=starts[row.id]
        local a=p and byId[p:GetArea()]
        if a and a.keep and a.keep>0 then
            a.keep=a.keep-1
        else
            table.insert(moves,row.id)
        end
    end
    for i=1,3 do
        local a=areas[i]
        for n=1,a.keep do
            local id=table.remove(moves)
            local old=starts[id]
            local best,value,swap=nil,-math.huge,nil
            for _,p in ipairs(a.sites) do
                local owner=occupied[p:GetIndex()]
                -- A city-state can exchange its start with a land-based major.
                if not owner or (minorSet[owner] and old and not old:IsWater()) then
                    local dm=distance(p,ids,id)
                    local ds=distance(p,minors,owner)
                    if dm>=4 and ds>=3 then
                        local v=math.min(dm,11)*8+math.min(ds,6)*3
                        if p:IsFreshWater() then v=v+22 elseif p:IsCoastalLand() then v=v+10 end
                        if owner then v=v+8 end
                        if p:GetResourceType()~=-1 then v=v-12 end
                        if v>value then best,value,swap=p,v,owner end
                    end
                end
            end
            if best then
                if old then occupied[old:GetIndex()]=swap end
                if swap then
                    Players[swap]:SetStartingPlot(old)
                    starts[swap]=old
                end
                Players[id]:SetStartingPlot(best)
                starts[id]=best
                occupied[best:GetIndex()]=id
            else
                print("BBC: no safe replacement for major",id)
            end
        end
    end
    local roster,positions=assignGroups(ids,top,byId,minors)
    -- Finalize Iran's site before measuring distances to its two neighbors.
    for _,id in ipairs(ids) do
        local config=PlayerConfigurations[id]
        local p=Players[id]:GetStartingPlot()
        if config and config:GetCivilizationTypeName()=="CIVILIZATION_IRAN" and p then
            local a=byId[p:GetArea()]
            if a and a.goal then placeIran(id,a.sites,ids,minors) end
            if positions then positions[id]=Players[id]:GetStartingPlot() end
        end
    end
    if roster then
        clusterNeighbors({
            roster.CIVILIZATION_IRAN, roster.CIVILIZATION_ISRAEL, roster.CIVILIZATION_ARABIA,
            roster.CIVILIZATION_TURKEY, roster.CIVILIZATION_INDIA
        },positions,"Iran")
    end
    for i=1,3 do
        local a=areas[i]
        local actual=0
        for _,id in ipairs(ids) do
            local p=Players[id]:GetStartingPlot()
            if p and byId[p:GetArea()]==a then actual=actual+1 end
        end
        print("BBC continent",i,"land",a.size,"majors",actual,"target",a.goal)
    end
end

-- Check the final positions after any swaps, including early exits.
local function verifyIran()
    local w,h=Map.GetGridSize()
    for _,id in ipairs(PlayerManager.GetAliveMajorIDs()) do
        local config=PlayerConfigurations[id]
        if config and config:GetCivilizationTypeName()=="CIVILIZATION_IRAN" then
            local p=Players[id]:GetStartingPlot()
            local nearest,count,river=99,0,false
            if p and not p:IsWater() then
                for i=0,w*h-1 do
                    local q=Map.GetPlotByIndex(i)
                    if q:GetArea()==p:GetArea() and not q:IsImpassable() and not q:IsNaturalWonder() then
                        local d=Map.GetPlotDistance(p:GetIndex(),i)
                        if d<=1 and flood(q) then river=true end
                        if d<=IRAN.radius and dry(q) then
                            nearest=math.min(nearest,d)
                            count=count+1
                        end
                    end
                end
            end
            assert(river and nearest>=IRAN.minimum and nearest<=IRAN.maximum and count>=IRAN.desert,
                "BBC: Iran requires desert floodplains and 10 dry desert tiles. Try a different map seed.")
        end
    end
end

-- BBC London 1542964993.Civ6Cfg. Apply after start placement, without
-- consuming random numbers or changing other seeds or existing saves.
local function londonTemplate()
    if tonumber(MapConfiguration.GetValue("RANDOM_SEED"))~=1542964993 then return end
    local w,h=Map.GetGridSize()
    if w~=140 or h~=74 then return end
    local function at(x,y) return Map.GetPlotByIndex(y*w+x) end
    local capital=at(65,52)
    local matched=false
    for _,id in ipairs(PlayerManager.GetAliveMajorIDs()) do
        local cfg=PlayerConfigurations[id]
        if cfg and cfg:GetCivilizationTypeName()=="CIVILIZATION_ENGLAND" then
            local start=Players[id]:GetStartingPlot()
            if start and start:GetIndex()==capital:GetIndex() then matched=true end
        end
    end
    -- A different mod set can produce another layout even with the same seed.
    if not matched or not at(65,53):IsWater() or capital:IsWater() then
        print("BBC London: unexpected start or coastline, skipping template")
        return
    end
    local passes={
        {74,53},{75,52},{76,52},{77,52},{78,52},{75,51},{76,51},{78,51},
        {74,50},{74,49},{75,49},{76,49},{76,48},{77,48},{78,48},{79,48},{80,48}
    }
    -- Validate the complete footprint before modifying a single plot.
    for _,xy in ipairs(passes) do
        local p=at(xy[1],xy[2])
        if p:GetTerrainType()~=g_TERRAIN_TYPE_DESERT_MOUNTAIN or not bare(p) or p:IsNaturalWonder() then
            print("BBC London: changed mountain ridge, skipping template")
            return
        end
    end
    -- River edges belong to the tile west, northeast or northwest of them.
    -- From the mountain foot, follow the valley west and turn north to sea.
    local flow=FlowDirectionTypes
    local nw={TerrainBuilder.SetNEOfRiver,flow.FLOWDIRECTION_NORTHWEST}
    local sw={TerrainBuilder.SetNWOfRiver,flow.FLOWDIRECTION_SOUTHWEST}
    local north={TerrainBuilder.SetWOfRiver,flow.FLOWDIRECTION_NORTH}
    local course={
        {70,51,sw},{70,51,nw},{69,51,north},
        {70,52,nw},{69,52,sw},{69,52,nw},{68,52,sw},{68,52,nw},
        {67,52,sw},{67,52,nw},{66,52,sw},{66,52,nw},{65,52,north}
    }
    for _,edge in ipairs(course) do
        local p=at(edge[1],edge[2])
        if p:IsWater() or p:IsRiver() then
            print("BBC London: changed river valley, skipping template")
            return
        end
    end
    local riverID=nextRiverID
    nextRiverID=riverID+1
    for _,edge in ipairs(course) do
        local p=at(edge[1],edge[2])
        _rivers[p]=riverID
        edge[3][1](p,true,edge[3][2],riverID)
    end
    for _,xy in ipairs(passes) do
        TerrainBuilder.SetTerrainType(at(xy[1],xy[2]),g_TERRAIN_TYPE_DESERT_HILLS)
    end
    AreaBuilder.Recalculate()
    TerrainBuilder.AnalyzeChokepoints()
    print("BBC London: river at 65,52 and two eastern passes",#passes)
end

local createStarts=AssignStartingPlots.Create
function AssignStartingPlots.Create(args)
    local result=createStarts(args)
    balance()
    verifyIran()
    londonTemplate()
    return result
end
