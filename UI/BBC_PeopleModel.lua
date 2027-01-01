-- BBC 2.14. Pure projections use the engine's cost, never a fixed era table.
BBCPeople={}
local M=BBCPeople
local function loc(v) return v and Locale.Lookup(v) or "" end
local function yes(x) return x==true or x==1 end
M.loc=loc
M.directions={"Наука","Производство","Культура","Туризм","Армия","Флот","Экономика","Религия"}
local tags={"SCIENTIST SCIENCE TECHNOLOGY EUREKA CAMPUS","ENGINEER PRODUCTION INDUSTRIAL WONDER",
    "WRITER MUSICIAN ARTIST CULTURE CIVIC INSPIRATION","TOURISM GREATWORK GREAT_WORK WRITER MUSICIAN ARTIST",
    "GENERAL MILITARY COMBAT","ADMIRAL NAVAL HARBOR PIRATE","MERCHANT GOLD TRADE COMMERCIAL","PROPHET RELIGION FAITH HOLY_SITE"}
function M.match(text)
    local result={}
    for i,words in ipairs(tags) do
        for word in words:gmatch("%S+") do
            if text:find(word,1,true) then result[i]=true break end
        end
    end
    return result
end
function M.eta(cost,total,rate)
    if total>=cost then return 0 end
    if rate>0 then return math.ceil((cost-total)/rate) end
end
function M.race(list,me,cost)
    local mine,other
    for _,v in ipairs(list) do
        if not v.blocked then v.turns=M.eta(cost,v.points,v.rate) end
        if v.id==me then mine=v end
    end
    table.sort(list,function(a,b)
        if a.turns~=b.turns then return (a.turns or math.huge)<(b.turns or math.huge) end
        if a.points~=b.points then return a.points>b.points end
        return a.id<b.id
    end)
    for _,v in ipairs(list) do if v.id~=me and v.turns then other=v break end end
    if not mine or mine.blocked then return "Лимит класса",false end
    if not other then return "Нет соперника с прогнозом",false end
    local n=other.turns
    local lead=mine.turns and n-mine.turns
    if lead and lead>0 then return "Запас "..lead.." х. перед "..other.name,false end
    local text=other.name..(lead==0 and " • один ход найма" or " • впереди")
    -- To win outright we need the points one turn before the rival.
    if n>1 and cost>mine.points then
        local add=math.ceil(((cost-mine.points)/(n-1)-mine.rate)*10)/10
        text=text.." • нужно ещё +"..math.max(0,add).."/ход"
    elseif cost>mine.points then text=text.." • проверьте покупку" end
    return text,true
end

local catalog
local function init()
    if catalog then return end
    catalog={}
    for d in GameInfo.GreatPersonIndividuals() do
        local c=GameInfo.GreatPersonClasses[d.GreatPersonClassType]
        local era=GameInfo.Eras[d.EraType]
        if c and era then
            local key=d.GreatPersonIndividualType
            catalog[key]={key=key,id=d.Index,class=c,era=era,name=loc(d.Name),charges=d.ActionCharges or 0,
                data=d,active={},passive={},works={},tags=c.GreatPersonClassType}
        end
    end
    local function modifiers(rows,field)
        for link in rows() do
            local v=catalog[link.GreatPersonIndividualType]
            if v then
                local t=GetModifierText(link.ModifierId,"Summary")
                if t and t~="" then table.insert(v[field],loc(t)) end
                v.tags=v.tags.." "..link.ModifierId:upper()
            end
        end
    end
    modifiers(GameInfo.GreatPersonIndividualActionModifiers,"active")
    modifiers(GameInfo.GreatPersonIndividualBirthModifiers,"passive")
    for w in GameInfo.GreatWorks() do
        local v=catalog[w.GreatPersonIndividualType]
        if v then table.insert(v.works,loc(w.Name)) v.tags=v.tags.." GREATWORK" end
    end
    for _,v in pairs(catalog) do v.match=M.match(v.tags) end
end
function M.description(v)
    local d,e=v.data,v.entry or {}
    local lines={v.name.." • "..loc(v.era.Name).." • зарядов "..v.charges}
    local function add(label,text)
        if text and text~="" then table.insert(lines,label.." • "..text) end
    end
    add("Пассивно",e.PassiveEffectText or (d.BirthEffectTextOverride and loc(d.BirthEffectTextOverride)) or table.concat(v.passive," "))
    add("Активация",e.ActionEffectText or (d.ActionEffectTextOverride and loc(d.ActionEffectTextOverride)) or table.concat(v.active," "))
    add("Применение",e.ActionUsageText)
    if d.ActionRequiresMilitaryUnitDomain then add("Войска",loc("LOC_"..d.ActionRequiresMilitaryUnitDomain.."_NAME")) end
    if (tonumber(d.ActionRequiresGoldCost) or 0)>0 then add("Золото",tostring(d.ActionRequiresGoldCost)) end
    add("Условия найма",v.conditions)
    add("Шедевры",table.concat(v.works,", "))
    local req={ActionRequiresOwnedTile="своя клетка",ActionRequiresUnownedTile="нейтральная клетка",
        ActionRequiresAdjacentMountain="рядом с горой",ActionRequiresIncompleteWonder="строящееся чудо",
        ActionRequiresIncompleteSpaceRaceProject="космический проект",ActionRequiresVisibleLuxury="видимая роскошь",
        ActionRequiresPlayerRelicSlot="ячейка реликвии",ActionRequiresEnemyTerritory="вражеская территория",
        ActionRequiresOnOrAdjacentNaturalWonder="у чуда природы",ActionRequiresCityStateTerritory="территория ГГ"}
    for k,t in pairs(req) do if yes(d[k]) then add("Условие",t) end end
    if d.ActionRequiresCompletedDistrictType then
        local district=GameInfo.Districts[d.ActionRequiresCompletedDistrictType]
        if district then add("Район",loc(district.Name)) end
    end
    return table.concat(lines,"[NEWLINE]")
end

function M.read(me)
    init()
    local gp=Game.GetGreatPeople()
    local p=Players[me]
    local anon=GameConfiguration.GetValue("GAMEMODE_ANONYMOUS")
    local s={me=me,known={},people={},by={},latest={},live={},history={},counts={},players={}}
    for _,player in ipairs(Game.GetPlayers{Major=true}) do
        local id=player:GetID()
        if id==me or ((not anon or anon==0) and p:GetDiplomacy():HasMet(id)) then
            s.known[id]=id==me and "Мы" or loc(PlayerConfigurations[id]:GetCivilizationShortDescription())
            table.insert(s.players,id)
            s.counts[id]={total=0}
        end
    end
    for _,base in pairs(catalog) do
        local v=setmetatable({state=yes(base.class.AvailableInTimeline) and "Кандидат" or "Вне обычного найма"},{__index=base})
        s.by[v.id]=v
        table.insert(s.people,v)
    end
    for _,e in ipairs(gp:GetPastTimeline() or {}) do
        local v=s.by[e.Individual]
        if v then
            -- Earlier eras of a class already advanced past them cannot be future hires.
            s.latest[v.class.Index]=math.max(s.latest[v.class.Index] or -1,v.era.Index)
            v.granted=e.TurnGranted
            v.state=e.Claimant and e.Claimant>=0 and "Получен" or "Выбыл"
            v.owner=e.Claimant and e.Claimant>=0 and e.Claimant or nil
            if s.known[e.Claimant] then
                local t=s.counts[e.Claimant]
                t.total=t.total+1
                local k=v.class.Index
                t[k]=(t[k] or 0)+1
                table.insert(s.history,{person=v,owner=e.Claimant,turn=e.TurnGranted or 0})
            end
        end
    end
    local alive=Game.GetPlayers{Major=true,Alive=true}
    for _,e in ipairs(gp:GetTimeline() or {}) do
        local v=s.by[e.Individual]
        if v and not e.Claimant and e.Cost then
            s.latest[v.class.Index]=math.max(s.latest[v.class.Index] or -1,v.era.Index)
            v.entry,v.state,v.race=e,"В гонке",{}
            v.conditions=gp:GetEarnConditionsText(me,v.id)
            v.ready=gp:CanRecruitPerson(me,v.id)
            v.gold=gp:GetPatronizeCost(me,v.id,YieldTypes.GOLD)
            v.faith=gp:GetPatronizeCost(me,v.id,YieldTypes.FAITH)
            v.buyGold=gp:CanPatronizePerson(me,v.id,YieldTypes.GOLD)
            v.buyFaith=gp:CanPatronizePerson(me,v.id,YieldTypes.FAITH)
            local k=v.class.Index
            for _,player in ipairs(alive) do
                local id=player:GetID()
                if s.known[id] then
                    local g=player:GetGreatPeoplePoints()
                    local limit=v.class.MaxPlayerInstances
                    local row={id=id,name=s.known[id],points=g:GetPointsTotal(k),rate=g:GetPointsPerTurn(k),
                        blocked=limit and limit>0 and gp:CountPeopleReceivedByPlayer(k,id)>=limit}
                    table.insert(v.race,row)
                    if id==me then v.mine=row end
                end
            end
            v.note,v.risk=M.race(v.race,me,e.Cost)
            table.insert(s.live,v)
        end
    end
    local function order(a,b)
        if a.era.Index~=b.era.Index then return a.era.Index<b.era.Index end
        return a.id<b.id
    end
    table.sort(s.people,order)
    table.sort(s.live,order)
    table.sort(s.history,function(a,b) return a.turn>b.turn end)
    return s
end

-- City figures are a reconstruction. Empire totals are authoritative.
local sources
local function indexSources()
    if sources then return end
    sources={district={},building={},project={},policies={},grant=0}
    local function fill(rows,t,key)
        for a in rows() do
            local k=a.GreatPersonClassType
            t[k]=t[k] or {}
            t[k][a[key]]=a.PointsPerTurn or a.Points
        end
    end
    fill(GameInfo.District_GreatPersonPoints,sources.district,"DistrictType")
    fill(GameInfo.Building_GreatPersonPoints,sources.building,"BuildingType")
    fill(GameInfo.Project_GreatPersonPoints,sources.project,"ProjectType")
    local classes={}
    for a in GameInfo.ModifierArguments() do
        if a.Name=="GreatPersonClassType" then classes[a.ModifierId]=a.Value end
        if a.ModifierId=="EDUCATOR_INCREASE_CITY_GREAT_PERSON_POINT_BONUS" and a.Name=="Amount" then sources.grant=tonumber(a.Value) or 0 end
    end
    for a in GameInfo.PolicyModifiers() do
        local k=classes[a.ModifierId]
        if k then
            sources.policies[k]=sources.policies[k] or {}
            sources.policies[k][a.PolicyType]=true
        end
    end
end
function M.cities(me,class)
    indexSources()
    local p,k=Players[me],class.GreatPersonClassType
    local actual=p:GetGreatPeoplePoints():GetPointsPerTurn(class.Index)
    local culture=p:GetCulture()
    local policies,rows,total={}, {},0
    for i=0,culture:GetNumPolicySlots()-1 do
        local policy=GameInfo.Policies[culture:GetSlotPolicy(i)]
        if policy and (sources.policies[k] or {})[policy.PolicyType] then
            table.insert(policies,loc(policy.Name).." • "..loc(policy.Description))
        end
    end
    local grant=GameInfo.GovernorPromotions.GOVERNOR_PROMOTION_EDUCATOR_GRANTS
    local current
    for _,c in p:GetCities():Members() do
        local row={name=loc(c:GetName()),base=0,lines={},x=c:GetX(),y=c:GetY()}
        local function add(d,n)
            if n then
                row.base=row.base+n
                table.insert(row.lines,loc(d.Name).." +"..n)
            end
        end
        for _,district in c:GetDistricts():Members() do
            if district:IsComplete() and not (district.IsPillaged and district:IsPillaged()) then
                local d=GameInfo.Districts[district:GetType()]
                add(d,(sources.district[k] or {})[d.DistrictType])
            end
        end
        local buildings=c:GetBuildings()
        for key,n in pairs(sources.building[k] or {}) do
            local d=GameInfo.Buildings[key]
            if d and buildings:HasBuilding(d.Index) and not buildings:IsPillaged(d.Index) then add(d,n) end
        end
        local h=c:GetBuildQueue():GetCurrentProductionTypeHash()
        local project=h and h~=0 and h~=-1 and GameInfo.Projects[h]
        if project and (sources.project[k] or {})[project.ProjectType] then
            row.project=loc(project.Name)
            table.insert(row.lines,row.project.." • разовое начисление после завершения")
        end
        local g=p:GetGovernors():GetAssignedGovernor(c)
        row.grant=g and grant and g:IsEstablished() and g:HasPromotion(grant.Hash)
        if row.grant then current=row.base table.insert(row.lines,"Гранты +"..sources.grant.."%") end
        row.value=row.base*(1+(row.grant and sources.grant/100 or 0))
        total=total+row.value
        table.insert(rows,row)
    end
    for _,r in ipairs(rows) do
        r.share=total>0 and math.floor(100*r.value/total+.5) or 0
        if current and not r.grant then
            r.delta=(r.base-current)*sources.grant/100
            table.insert(r.lines,"Перенос «Грантов» сюда ≈ "..r.delta.."/ход после переезда")
        end
    end
    table.sort(rows,function(a,b) return a.value>b.value end)
    return rows,actual,total,table.concat(policies,"[NEWLINE]")
end

-- Keep only flags per player. Never send favourites via player operations.
function M.alerts(s,pref)
    local nextFlags,news={},{}
    for _,v in ipairs(s.people) do
        if pref.stars[v.key] then
            local function flag(name,active,message)
                if not active then return end
                local id=v.key..name
                nextFlags[id]=true
                if not pref.flags[id] and pref.alert then table.insert(news,v.name.." • "..message) end
            end
            if v.entry then
                flag("live",true,"в гонке")
                flag("ready",v.ready,"можно нанять")
                flag("risk",v.risk,v.note)
                flag("last",v.mine and v.mine.turns==1,"остался один ход")
                flag("gold",v.buyGold,"доступна покупка за золото")
                flag("faith",v.buyFaith,"доступна покупка за веру")
            elseif v.owner then
                flag("past",true,"получен • "..(s.known[v.owner] or "неизвестная цивилизация"))
            end
        end
    end
    pref.flags=nextFlags
    return table.concat(news,"[NEWLINE]")
end
