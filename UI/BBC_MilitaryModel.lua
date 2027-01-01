-- BBC 2.9. Snapshot of local units only. Never issue commands from this model.
BBCMilitary={}
local M=BBCMilitary
local function loc(s) return s and Locale.Lookup(s) or "" end
local wonders={ABILITY_SPEAR_OF_FIONN="Дорога гигантов",ABILITY_ALPINE_TRAINING="Маттерхорн",
    ABILITY_WATER_OF_LIFE="Источник жизни",ABILITY_MYSTERIOUS_CURRENTS="Бермудский треугольник"}
local air={UNIT_DRONE=true,UNIT_HELICOPTER=true,UNIT_AIRB_HELI=true,UNIT_ADV_HELI=true}
function M.branch(d)
    if air[d.UnitType] or d.Domain=="DOMAIN_AIR" then return "Авиация" end
    if d.Domain=="DOMAIN_SEA" and d.FormationClass=="FORMATION_CLASS_SUPPORT" then return "Флот" end
    if d.FormationClass=="FORMATION_CLASS_SUPPORT" then return "Поддержка" end
    if d.FormationClass=="FORMATION_CLASS_NAVAL" then return "Флот" end
    if d.FormationClass=="FORMATION_CLASS_LAND_COMBAT" then return "Армия" end
    return "Прочие"
end

-- Keep the source description. Conditional bonuses are not added to combat strength.
local function abilities(r,u,x)
    local tags={}
    for _,id in ipairs(u:GetAbility():GetAbilities() or {}) do
        local a=GameInfo.UnitAbilities[id]
        if a then
            local k=a.UnitAbilityType
            local tag=wonders[k]
            if tag then r.wonder=true
            elseif k:find("GREAT_GENERAL") then tag="Генерал"
            elseif k:find("GREAT_ADMIRAL") then tag="Адмирал"
            elseif k:find("_XP") or k:find("EXPERIENCE") then tag="Опыт"
            elseif k:find("DEFENSE") then tag="Защита"
            elseif k:find("STRENGTH") then tag="Сила" end
            if tag then tags[tag]=true end
            if a.Description or tag then
                table.insert(r.notes,(tag and tag.." — " or "")..loc(a.Description or a.Name or k))
            end
        end
    end
    for _,id in ipairs(x:GetPromotions() or {}) do
        local a=GameInfo.UnitPromotions[id]
        if a then table.insert(r.notes,loc(a.Name).." — "..loc(a.Description)) end
    end
    local labels={}
    for k in pairs(tags) do table.insert(labels,k) end
    table.sort(labels)
    r.tags=table.concat(labels,", ")
end

local function upgrade(r,u,p)
    local cmd=UnitCommandTypes.UPGRADE
    local visible,info=UnitManager.CanStartCommand(u,cmd,true,true)
    if not visible then return end
    local ok,result=UnitManager.CanStartCommand(u,cmd,false,true)
    local key=UnitCommandResults.UNIT_TYPE
    local to=(result and result[key]) or (info and info[key])
    local cost=u:GetUpgradeCost()
    r.up=ok
    r.cost=cost
    r.poor=cost and cost>p:GetTreasury():GetGoldBalance()
    local i,n=u:GetUpgradeResourceCost()
    local need=""
    if i and i>=0 and n and n>0 then
        local res=GameInfo.Resources[i]
        need=" "..n.." [ICON_"..res.ResourceType.."]"
        r.short=p:GetResources():GetResourceAmount(res.ResourceType)<n
    end
    r.target=to and GameInfo.Units[to] and loc(GameInfo.Units[to].Name) or "Модернизация"
    r.price=(cost or "?").." [ICON_Gold]"..need
    table.insert(r.notes,r.target.." — "..r.price..(ok and " • доступно" or " • недоступно"))
    local reasons=result and result[UnitOperationResults.FAILURE_REASONS]
    if type(reasons)=="table" then
        for _,v in ipairs(reasons) do if type(v)=="string" then table.insert(r.notes,loc(v)) end end
    end
end

local function aid(r,u,me,turn)
    local old=u:GetOriginalOwner()
    local owner=Players[old]
    local start,duration=u:GetProperty("LEVY_TURN"),u:GetProperty("LEVY_DURATION")
    if start and duration then
        r.lease=math.max(0,start+duration-turn)
    elseif old~=me and owner and owner:IsMinor() then
        local inf=owner:GetInfluence()
        if inf and inf:GetSuzerain()==me and inf:GetLevyTurnCounter()>=0 then
            r.lease=inf:GetLevyTurnLimit()-inf:GetLevyTurnCounter()
        end
    end
    r.leased=(r.lease or 0)>0
    r.wait=math.max(0,(u:GetProperty("BBC_AID_READY") or 0)-turn)
    r.origin="Свой"
    if r.leased then
        r.origin="Аренда • "..r.lease.." х."
        if PlayerConfigurations[old] then r.origin=r.origin.." • "..loc(PlayerConfigurations[old]:GetCivilizationShortDescription()) end
    elseif r.wait>0 then r.origin="Помощь • "..r.wait.." х. до передачи" end
    if BBC_Aid and u:GetX()>=0 then
        local plot=Map.GetPlot(u:GetX(),u:GetY())
        local target=plot and plot:GetOwner()
        if target and target>=0 and target~=me then
            r.give=BBC_Aid.check(me,u,target,turn)==nil
        end
    end
    table.insert(r.notes,r.origin..(r.give and " • можно передать" or ""))
end

local function unit(u,p,me,turn)
    local d=GameInfo.Units[u:GetType()]
    local x=u:GetExperience()
    local f=u:GetMilitaryFormation()
    local branch=M.branch(d)
    local sea=d.Domain=="DOMAIN_SEA"
    local title,fee="",UnitManager.GetUnitMaintenance
    if f==MilitaryFormationTypes.CORPS_FORMATION then
        title,fee=sea and " • флот" or " • корпус",UnitManager.GetUnitCorpsMaintenance
    elseif f==MilitaryFormationTypes.ARMY_FORMATION then
        title,fee=sea and " • армада" or " • армия",UnitManager.GetUnitArmyMaintenance
    end
    local r={id=u:GetID(),kind=d.UnitType,branch=branch,name=loc(u:GetName())..title,base=loc(d.Name),
        hp=100-math.ceil(100*u:GetDamage()/math.max(1,u:GetMaxDamage())),xp=x:GetExperiencePoints(),
        level=x:GetLevel(),next=x:GetExperienceForNextLevel(),moves=u:GetMovesRemaining(),max=u:GetMaxMoves(),
        strength=math.max(u:GetCombat(),u:GetRangedCombat(),u:GetBombardCombat(),u:GetAntiAirCombat()),
        ready=u:IsReadyToMove(),idle=UnitManager.GetActivityType(u)==ActivityTypes.ACTIVITY_SLEEP,
        promote=UnitManager.CanStartCommand(u,UnitCommandTypes.PROMOTE,false),
        wmd=d.WMDCapable==true or d.WMDCapable==1,notes={}}
    r.fee=math.max(0,fee(d.Hash)-p:GetTreasury():GetMaintDiscountPerUnit())
    local xp2=GameInfo.Units_XP2[d.UnitType]
    if xp2 and (xp2.ResourceMaintenanceAmount or 0)>0 then r.resource=xp2.ResourceMaintenanceType end
    local xy=u:GetX()..","..u:GetY()
    local city=u:GetX()>=0 and CityManager.GetCityAt(u:GetX(),u:GetY())
    r.position=city and loc(city:GetName()) or xy
    r.range=u:GetRange()
    local slots=u:GetAirSlots()
    if slots and slots>0 then
        local has,cargo=u:GetAirUnits()
        local n=0
        if has and cargo then for _ in pairs(cargo) do n=n+1 end end
        r.cargo=n.."/"..slots
    end
    table.insert(r.notes,r.base..title.." • "..branch.." • "..xy.." • сила "..r.strength.." • уровень "..r.level)
    if r.wmd then table.insert(r.notes,"Носитель ядерного оружия") end
    if r.resource then table.insert(r.notes,"Содержание • "..loc(GameInfo.Resources[r.resource].Name)) end
    local religion=u:GetReligionType()
    if (d.ReligiousStrength or 0)>0 and religion and religion>=0 and GameInfo.Religions[religion] then
        local rel=GameInfo.Religions[religion]
        r.icon="ICON_"..rel.ReligionType
        table.insert(r.notes,loc(rel.Name))
    end
    for _,method in ipairs({"GetBuildCharges","GetSpreadCharges","GetActionCharges","GetDisasterCharges","GetReligiousHealCharges"}) do
        if u[method] then
            local n=u[method](u)
            if n and n>0 then r.charges=(r.charges and r.charges.."/" or "")..n end
        end
    end
    local gp=u:GetGreatPerson()
    if gp and gp:GetActionCharges()>0 then r.charges=tostring(gp:GetActionCharges()) end
    if r.charges then table.insert(r.notes,"Заряды • "..r.charges) end
    abilities(r,u,x)
    upgrade(r,u,p)
    aid(r,u,me,turn)
    return r
end

-- Keep unusual mod units selectable when an optional detail is unavailable.
local function basic(u)
    local d=GameInfo.Units[u:GetType()]
    local name=loc(d.Name)
    return {id=u:GetID(),kind=d.UnitType,branch=M.branch(d),name=name,base=name,
        hp=100-math.ceil(100*u:GetDamage()/math.max(1,u:GetMaxDamage())),
        moves=u:GetMovesRemaining(),max=u:GetMaxMoves(),level=1,xp=0,wait=0,
        strength=0,fee=0,tags="",partial=true,notes={name,"Подробные данные недоступны"}}
end
function M.read(me,quick)
    local p=Players[me]
    local s={rows={},resources={},counts={},fees={},total=0,cost=0,weapons={},power=0}
    local turn=Game.GetCurrentGameTurn()
    for _,u in p:GetUnits():Members() do
        local r
        if quick and pcall then
            local ok,result=pcall(unit,u,p,me,turn)
            if ok then r=result else
                print("BBC military unit "..u:GetID()..": "..tostring(result))
                r=basic(u)
            end
        elseif quick then
            r=basic(u)
        else
            r=unit(u,p,me,turn)
        end
        table.insert(s.rows,r)
        s.counts[r.kind]=(s.counts[r.kind] or 0)+1
        s.fees[r.branch]=(s.fees[r.branch] or 0)+r.fee
        s.total=s.total+r.fee
        if r.up then s.cost=s.cost+(r.cost or 0) end
    end
    -- The compact list needs no global statistics, weapons or trade stock.
    if quick then return s end
    s.power=p:GetStats():GetMilitaryStrengthWithoutTreasury()
    for d in GameInfo.WMDs() do
        table.insert(s.weapons,loc(d.Name).." "..p:GetWMDs():GetWeaponCount(d.Index))
    end
    local stock=p:GetResources()
    for d in GameInfo.Resources() do
        if d.ResourceClassType=="RESOURCECLASS_STRATEGIC" then
            local k=d.ResourceType
            local n=stock:GetResourceAmount(k)
            local net=stock:GetResourceAccumulationPerTurn(k)+stock:GetResourceImportPerTurn(k)
                +stock:GetBonusResourcePerTurn(k)-stock:GetUnitResourceDemandPerTurn(k)-stock:GetPowerResourceDemandPerTurn(k)
            table.insert(s.resources,{key=k,name=loc(d.Name),stock=n,net=net,
                demand=stock:GetUnitResourceDemandPerTurn(k),days=net<0 and math.ceil(n/-net) or nil})
        end
    end
    return s
end
