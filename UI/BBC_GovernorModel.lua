-- BBC 2.13. No gameplay writes here. Build the registry from the active ruleset.
BBCGovernors={}
local M=BBCGovernors
local function loc(v) return v and Locale.Lookup(v) or "" end
local function yes(v) return v==true or v==1 end
local function key(c) return c:GetOwner().."/"..c:GetID() end
local function short(k) return (k:gsub("^GOVERNOR_PROMOTION_","")) end
local function role(d) return (d.GovernorType:gsub("^GOVERNOR_THE_","")) end
local function appointed(manager)
    local found,list=manager:GetGovernorList()
    local map={}
    if found then for _,g in ipairs(list) do map[g:GetType()]=g end end
    return map
end
local function registry(s,manager)
    local map=appointed(manager)
    s.titles=manager:GetGovernorPoints()-manager:GetGovernorPointsSpent()
    for d in GameInfo.Governors() do
        local blocked=GameInfo.GovernorsCannotAssign and GameInfo.GovernorsCannotAssign[d.GovernorType]
        if manager:CanEverAppointGovernor(d.Index) and not (blocked and yes(blocked.CannotAssign)) then
            local u=map[d.Index]
            local c=u and u:GetAssignedCity()
            local g={id=d.Index,hash=d.Hash,role=role(d),name=loc(d.Name),title=loc(d.Title),
                pressure=d.IdentityPressure or 0,appointed=u~=nil,est=u and u:IsEstablished(),
                turns=u and u:GetTurnsToEstablish() or manager:GetTurnsToEstablish(d.Hash),
                disabled=u and u:GetNeutralizedTurns() or 0,source=c and key(c),city=c and loc(c:GetName()),
                foreign=u and u:CanAssignToMajorCiv(),active={},promos={},count=0}
            if g.disabled>0 then g.status="Нейтрализован • "..g.disabled
            elseif not u then g.status="Не нанят"
            elseif not c then g.status="Без города"
            elseif g.est then g.status="Работает"
            else g.status="В пути • "..math.max(0,g.turns-u:GetTurnsOnSite()).." х." end
            for pair in GameInfo.GovernorPromotionSets() do
                if pair.GovernorType==d.GovernorType then
                    local a=GameInfo.GovernorPromotions[pair.GovernorPromotion]
                    local k=short(a.GovernorPromotionType)
                    local owned=u and u:HasPromotion(a.Hash)
                    local available=u and not owned and manager:CanEarnPromotion(d.Hash,a.Hash)
                    if owned then g.count=g.count+1 g.active[k]=true end
                    table.insert(g.promos,{key=k,name=loc(a.Name),desc=loc(a.Description),owned=owned,
                        available=available,base=yes(a.BaseAbility),level=a.Level or 0})
                end
            end
            table.sort(g.promos,function(a,b) if a.level==b.level then return a.key<b.key end return a.level<b.level end)
            s.gov[g.id]=g
            s.roles[g.role]=g
            table.insert(s.list,g)
        end
    end
end

-- Cache modifier arguments once per UI context. Do not silently give modded
-- power plants a benefit that their BuildingType does not receive.
local db
local function init()
    if db then return end
    db={amount={},plants={},valid={},harvest={},remove={},gpp={},regional={},replace={}}
    M.bishop=0
    local links={}
    for l in GameInfo.GovernorPromotionModifiers() do links[l.ModifierId]=short(l.GovernorPromotionType) end
    local args={}
    for a in GameInfo.ModifierArguments() do
        if links[a.ModifierId] then
            local t=args[a.ModifierId] or {}
            args[a.ModifierId]=t
            t[a.Name]=a.Value
        end
    end
    for id,t in pairs(args) do
        local k=links[id]
        if k=="CARDINAL_BISHOP" and t.YieldType=="YIELD_FAITH" then M.bishop=tonumber(t.Amount) end
        if tonumber(t.Amount) then
            db.amount[k]=math.max(db.amount[k] or 0,tonumber(t.Amount))
            if k=="RESOURCE_MANAGER_INDUSTRIALIST" and t.BuildingType then db.plants[t.BuildingType]=tonumber(t.Amount) end
        end
    end
    for d in GameInfo.Improvement_ValidResources() do db.valid[d.ImprovementType..d.ResourceType]=true end
    -- One removal (e.g. rainforest) can contribute multiple yield types.
    local function add(t,key,d)
        t[key]=t[key] or {}
        table.insert(t[key],d)
    end
    for d in GameInfo.Resource_Harvests() do add(db.harvest,d.ResourceType,d) end
    for d in GameInfo.Feature_Removes() do add(db.remove,d.FeatureType,d) end
    for d in GameInfo.Building_YieldChanges() do if d.YieldType=="YIELD_PRODUCTION" then db.regional[d.BuildingType]=d.YieldChange end end
    for d in GameInfo.DistrictReplaces() do db.replace[d.CivUniqueDistrictType]=d.ReplacesDistrictType end
    for d in GameInfo.Building_GreatPersonPoints() do db.gpp[d.BuildingType]=(db.gpp[d.BuildingType] or 0)+d.PointsPerTurn end
    for d in GameInfo.District_GreatPersonPoints() do db.gpp[d.DistrictType]=(db.gpp[d.DistrictType] or 0)+d.PointsPerTurn end
end
function M.amount(k) return db.amount[k] or 0 end
function M.amaniplan(tokens,high,min,here,puppet,amount,mult)
    local factor=puppet and 1+mult/100 or 1
    local base=here and math.max(0,math.floor(tokens/factor+.5)-amount) or tokens
    local projected=here and tokens or math.floor((base+amount)*factor)
    local target=math.max(min,high+1)
    return base,projected,math.max(0,math.ceil(target/factor)-base-amount),math.max(0,target-base)
end
local function basic(s,c,kind,manager)
    local u=manager:GetAssignedGovernor(c)
    local r={owner=c:GetOwner(),id=c:GetID(),key=key(c),name=loc(c:GetName()),x=c:GetX(),y=c:GetY(),
        kind=kind,assigned=u and u:GetType(),can={}}
    for _,g in ipairs(s.list) do
        if g.appointed and g.disabled==0 and g.source~=r.key and (kind~="capital" or g.foreign) then
            r.can[g.id]=manager:CanAssignGovernor(g.hash,c,true)
        end
    end
    s.by[r.key]=r
    return r
end
local function minors(s,p,manager,full)
    local g=s.roles.AMBASSADOR
    local anonymous=GameConfiguration.GetValue("GAMEMODE_ANONYMOUS")
    local minimum=tonumber(GlobalParameters.INFLUENCE_TOKENS_MINIMUM_FOR_SUZERAIN) or 3
    for _,minor in ipairs(PlayerManager.GetAliveMinors()) do
        local id=minor:GetID()
        local inf=minor:GetInfluence()
        local c=minor:GetCities():GetCapitalCity()
        if c and inf and inf:CanReceiveInfluence() and p:GetDiplomacy():HasMet(id) then
            local r=basic(s,c,"minor",manager)
            table.insert(s.minors,r)
            local high=0
            for _,other in ipairs(PlayerManager.GetAliveMajorIDs()) do
                if other~=s.me then
                    if (not anonymous or anonymous==0) and p:GetDiplomacy():HasMet(other) then
                        high=math.max(high,inf:GetTokensReceived(other))
                    else r.partial=true end
                end
            end
            r.high,r.tokens,r.mine=high,inf:GetTokensReceived(s.me),inf:GetSuzerain()==s.me
            local here=g and g.source==r.key and g.est
            r.base,r.after,r.need,r.without=M.amaniplan(r.tokens,high,minimum,here,g and g.active.AMBASSADOR_PUPPETEER,
                M.amount("AMBASSADOR_MESSENGER"),M.amount("AMBASSADOR_PUPPETEER"))
            r.loss=here and r.mine and (r.partial or r.without>0)
            r.gain=not r.partial and g and r.can[g.id] and not r.mine and r.need==0
            r.deny=not r.partial and not r.mine and inf:GetSuzerain()>=0 and r.after==high
            if full then
                local api=ExposedMembers.BBC_CityPanel
                r.bonus=api and api.suzerain(id) or ""
                if not api then
                    local leader=PlayerConfigurations[id]:GetLeaderTypeName()
                    for link in GameInfo.LeaderTraits() do
                        if link.LeaderType==leader then
                            local trait=GameInfo.Traits[link.TraitType]
                            if trait and trait.Description then r.bonus=r.bonus.." "..loc(trait.Description) end
                        end
                    end
                end
                local res,goods=minor:GetResources(),{}
                for d in GameInfo.Resources() do
                    local strategic=d.ResourceClassType=="RESOURCECLASS_STRATEGIC"
                    if strategic or d.ResourceClassType=="RESOURCECLASS_LUXURY" then
                        local n=strategic and res:GetResourceAccumulationPerTurn(d.Index)
                            or res:GetResourceAmount(d.Index)+res:GetExportedResourceAmount(d.Index)
                        if n>0 and p:GetResources():IsResourceVisible(d.Index) then table.insert(goods,loc(d.Name).." × "..n) end
                    end
                end
                r.goods=table.concat(goods,", ")
            end
        end
    end
end

local function plots(r,c,p)
    local resources,harvest={},{}
    local function collect(d)
        if not d then return end
        r.harvest=r.harvest+1
        for _,row in ipairs(d) do harvest[row.YieldType]=(harvest[row.YieldType] or 0)+(row.Amount or row.Yield or 0) end
    end
    for _,idx in ipairs(Map.GetCityPlots():GetPurchasedPlots(c)) do
        local plot=Map.GetPlotByIndex(idx)
        local f,i,k=plot:GetFeatureType(),plot:GetImprovementType(),plot:GetResourceType()
        local imp=i>=0 and GameInfo.Improvements[i].ImprovementType or ""
        local feature=f>=0 and GameInfo.Features[f].FeatureType or ""
        if plot:IsWater() then r.water=r.water+1 end
        if plot:IsHills() then r.hills=r.hills+1 end
        if feature:find("VOLCAN") or feature:find("FLOODPLAIN") then r.hazard=r.hazard+1 end
        if plot:GetDistrictType()<0 then
            collect(db.remove[feature])
            if f>=0 and i<0 and c:GetCitizens():IsPlotWorked(plot:GetX(),plot:GetY()) then r.natural=r.natural+1 end
        end
        if k>=0 and p:GetResources():IsResourceVisible(k) then
            local d=GameInfo.Resources[k]
            if plot:GetDistrictType()<0 then collect(db.harvest[d.ResourceType]) end
            if d.ResourceClassType=="RESOURCECLASS_STRATEGIC" then
                local connected=plot:GetDistrictType()>=0 or (db.valid[imp..d.ResourceType] and not plot:IsImprovementPillaged())
                local t=resources[k] or {all=0,connected=0}
                resources[k]=t
                t.all=t.all+1
                if connected then t.connected=t.connected+1 r.resources=r.resources+1 end
            end
        end
        if i>=0 and not plot:IsImprovementPillaged() then
            if imp=="IMPROVEMENT_FISHERY" then r.fish=r.fish+1 end
            if imp=="IMPROVEMENT_CITY_PARK" then r.parks=r.parks+1 end
            if imp:find("SOLAR_FARM") or imp:find("WIND_FARM") or imp:find("GEOTHERMAL_PLANT") then r.green=r.green+1 end
        end
    end
    local lines={}
    for k,t in pairs(resources) do
        local d=GameInfo.Resources[k]
        table.insert(lines,loc(d.Name).." "..t.connected.."/"..t.all.." • держава +"..p:GetResources():GetResourceAccumulationPerTurn(k).."/ход")
    end
    r.resourceInfo=table.concat(lines,", ")
    lines={}
    for k,n in pairs(harvest) do table.insert(lines,loc(GameInfo.Yields[k].Name).." "..n) end
    r.harvestInfo=table.concat(lines,", ")
end
local function infrastructure(s,r,c)
    local built=c:GetBuildings()
    for _,district in c:GetDistricts():Members() do
        if district:IsComplete() then
            local raw=GameInfo.Districts[district:GetType()].DistrictType
            local k=db.replace[raw] or raw
            r.gpp=r.gpp+(db.gpp[raw] or 0)
            r[k]=true
            if k=="DISTRICT_CITY_CENTER" then
                r.defense=math.floor(district:GetDefenseStrength()+.5)
                r.walls=district:GetMaxDamage(DefenseTypes.DISTRICT_OUTER)-district:GetDamage(DefenseTypes.DISTRICT_OUTER)
            else r.districts=r.districts+1 end
            if k=="DISTRICT_INDUSTRIAL_ZONE" then r.ix,r.iy=district:GetX(),district:GetY() end
            if k=="DISTRICT_COMMERCIAL_HUB" or k=="DISTRICT_HARBOR" then r.adj=r.adj+district:GetYield(GameInfo.Yields.YIELD_GOLD.Index) end
            if k=="DISTRICT_NEIGHBORHOOD" or k=="DISTRICT_AQUEDUCT" then r.housing=r.housing+2 end
            if k=="DISTRICT_CANAL" or k=="DISTRICT_DAM" then r.amenity=r.amenity+1 end
        end
    end
    for d in GameInfo.Buildings() do
        if built:HasBuilding(d.Index) and not built:IsPillaged(d.Index) then
            local k=d.BuildingType
            r.gpp=r.gpp+(db.gpp[k] or 0)
            if d.PrereqDistrict=="DISTRICT_HOLY_SITE" then table.insert(r.holy,loc(d.Name)) end
            if k=="BUILDING_HYDROELECTRIC_DAM" then r.green=r.green+1 end
            if k:find("POWER_PLANT") then r.plant=loc(d.Name) r.industrial=r.industrial+(db.plants[k] or 0) end
            if r.ix and d.PrereqDistrict=="DISTRICT_INDUSTRIAL_ZONE" and (d.RegionalRange or 0)>0 and db.regional[k] then
                table.insert(s.plants,{key=r.key,x=r.ix,y=r.iy,range=d.RegionalRange,value=db.regional[k],kind=k})
            end
            local slots=built:GetNumGreatWorkSlots(d.Index)
            if slots>0 then r.tourism=r.tourism+built:GetBuildingTourismFromGreatWorks(false,d.Index) end
            for slot=0,slots-1 do
                local id=built:GetGreatWorkInSlot(d.Index,slot)
                if id and id>=0 then
                    local work=GameInfo.GreatWorks[built:GetGreatWorkTypeFromIndex(id)]
                    if work and not work.GreatWorkObjectType:find("ARTIFACT") and not work.GreatWorkObjectType:find("RELIC") then r.works=r.works+1 end
                end
            end
        end
    end
end

local function cityData(s,r,c,p)
    for k in ("districts gpp resources harvest water hills hazard fish parks natural green adj housing amenity works industrial internal passing regional extras tourism threats"):gmatch("%S+") do r[k]=0 end
    r.holy={}
    r.pop=c:GetPopulation()
    r.defense,r.walls=0,0
    r.food=c:GetGrowth():GetFoodSurplus()
    r.prod=c:GetYield("YIELD_PRODUCTION")
    r.gold=c:GetYield("YIELD_GOLD")
    r.science=c:GetYield("YIELD_SCIENCE")
    r.culture=c:GetYield("YIELD_CULTURE")
    r.faith=c:GetYield("YIELD_FAITH")
    r.pressure=c:GetReligion():GetPressureFromCity() or 0
    r.religion=c:GetReligion():GetMajorityReligion() or -1
    local hash=c:GetBuildQueue():GetCurrentProductionTypeHash()
    if hash==0 or hash==-1 then hash=nil end
    local project=hash and GameInfo.Projects[hash]
    local unit=hash and GameInfo.Units[hash]
    local district=hash and GameInfo.Districts[hash]
    local producing=project or unit or district or (hash and GameInfo.Buildings[hash])
    r.build=producing and loc(producing.Name) or "—"
    r.space=project and yes(project.SpaceRace)
    r.nuclear=project and (project.ProjectType:find("NUCLEAR") or project.ProjectType=="PROJECT_MANHATTAN_PROJECT" or project.ProjectType=="PROJECT_OPERATION_IVY")
    r.military=unit and (unit.Combat>0 or unit.RangedCombat>0 or unit.Bombard>0)
    r.zoning=district~=nil
    local params={[CityCommandTypes.PARAM_UNIT_TYPE]=GameInfo.Units.UNIT_APOSTLE.Hash,
        [CityCommandTypes.PARAM_YIELD_TYPE]=GameInfo.Yields.YIELD_FAITH.Index}
    r.apostle=CityManager.CanStartCommand(c,CityCommandTypes.PURCHASE,false,params,true)
    for _,route in ipairs(c:GetTrade():GetIncomingRoutes() or {}) do
        if route.OriginCityPlayer==s.me then r.internal=r.internal+1
        else
            local path=Game.GetTradeManager():GetTradeRoutePath(route.OriginCityPlayer,route.OriginCityID,s.me,r.id)
            local unique={}
            for _,idx in ipairs(path or {}) do unique[idx]=true end
            for idx in pairs(unique) do s.paths[idx]=(s.paths[idx] or 0)+1 end
        end
    end
    local vis=PlayersVisibility[s.me]
    for dx=-3,3 do for dy=-3,3 do
        local tile=Map.GetPlotXYWithRangeCheck(r.x,r.y,dx,dy,3)
        if tile and vis:IsVisible(tile:GetX(),tile:GetY()) then
            for _,u in ipairs(Units.GetUnitsInPlot(tile) or {}) do
                if u:GetOwner()~=s.me and vis:IsUnitVisible(u) and p:GetDiplomacy():IsAtWarWith(u:GetOwner()) then r.threats=r.threats+1 end
            end
        end
    end end
    plots(r,c,p)
    infrastructure(s,r,c)
end

local function finishCities(s,p,manager)
    local targets={}
    local vis=PlayersVisibility[s.me]
    local anonymous=GameConfiguration.GetValue("GAMEMODE_ANONYMOUS")
    if not anonymous or anonymous==0 then
        for _,other in ipairs(PlayerManager.GetAliveMajors()) do
            local id=other:GetID()
            if id~=s.me and p:GetDiplomacy():HasMet(id) then
                for _,c in other:GetCities():Members() do
                    if vis:IsVisible(c:GetX(),c:GetY()) then
                        table.insert(targets,c)
                        if c:IsCapital() then table.insert(s.foreign,basic(s,c,"capital",manager)) end
                    end
                end
            end
        end
    end
    for _,r in ipairs(s.cities) do
        r.passing=s.paths[Map.GetPlotIndex(r.x,r.y)] or 0
        local grouped={}
        for _,b in ipairs(s.plants) do
            if Map.GetPlotDistance(r.x,r.y,b.x,b.y)<=b.range then
                if grouped[b.kind] then r.regional=r.regional+b.value r.extras=r.extras+1 end
                grouped[b.kind]=true
            end
        end
        r.near,r.convert,r.targets=0,0,{}
        for _,c in ipairs(targets) do
            if Map.GetPlotDistance(r.x,r.y,c:GetX(),c:GetY())<=s.range then
                r.near=r.near+1
                local different=s.faith>0 and c:GetReligion():GetMajorityReligion()~=s.faith
                if different then r.convert=r.convert+1 end
                table.insert(r.targets,loc(c:GetName())..(different and " • иная вера" or ""))
            end
        end
    end
end

function M.read(id,full)
    init()
    local p=Players[id]
    local manager=p:GetGovernors()
    local s={me=id,cities={},by={},foreign={},plants={},paths={},gov={},roles={},list={},minors={},
        faith=p:GetReligion():GetReligionTypeCreated(),range=tonumber(GlobalParameters.RELIGION_SPREAD_ADJACENT_CITY_DISTANCE) or 10}
    registry(s,manager)
    for _,c in p:GetCities():Members() do
        local r=basic(s,c,"home",manager)
        local identity=c:GetCulturalIdentity()
        r.loyal=identity:GetLoyalty()
        r.rate=identity:GetLoyaltyPerTurn()
        r.revolt=r.rate<0 and math.ceil(r.loyal/-r.rate) or nil
        local old=s.gov[r.assigned]
        r.bare=r.rate-(old and old.pressure or 0)
        if full then cityData(s,r,c,p) end
        table.insert(s.cities,r)
    end
    minors(s,p,manager,full)
    if full then finishCities(s,p,manager) end
    return s
end

-- Returns a fresh assignment request only if the confirmed occupants, source
-- and turn still match. No automated moves or governor title expenditures.
function M.request(ticket)
    local id=Game.GetLocalPlayer()
    if id<0 or not ticket or id~=ticket.me or Game.GetCurrentGameTurn()~=ticket.turn then return end
    local p=Players[id]
    if not p or not p:IsTurnActive() then return end
    local manager=p:GetGovernors()
    local g=appointed(manager)[ticket.gov]
    local city=CityManager.GetCity(ticket.owner,ticket.city)
    if not g or g:GetNeutralizedTurns()>0 or not city or city:GetOwner()~=ticket.owner then return end
    local source=g:GetAssignedCity()
    local occupant=manager:GetAssignedGovernor(city)
    if (source and key(source))~=ticket.source or (occupant and occupant:GetType())~=ticket.old then return end
    if not manager:CanAssignGovernor(GameInfo.Governors[ticket.gov].Hash,city,true) then return end
    return {[PlayerOperations.PARAM_GOVERNOR_TYPE]=ticket.gov,[PlayerOperations.PARAM_PLAYER_ONE]=ticket.owner,
        [PlayerOperations.PARAM_CITY_DEST]=ticket.city}
end
