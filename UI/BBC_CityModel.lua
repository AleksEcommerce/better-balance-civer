-- Read-only snapshot of known city-states. Nothing here issues player operations.
BBCStates={}
local M=BBCStates
M.types={SCIENTIFIC="Наука",INDUSTRIAL="Промышленность",TRADE="Торговля",
    RELIGIOUS="Религия",CULTURE="Культура",MILITARISTIC="Армия"}
local function short(id)
    return Locale.Lookup(PlayerConfigurations[id]:GetCivilizationShortDescription())
end
local function add(t,s) t[#t+1]=s end
local function join(t) return table.concat(t,"  ·  ") end
local function plain(s)
    return (s:gsub("%[NEWLINE%]"," "):gsub("%[COLOR[^%]]*%]",""):gsub("%[ENDCOLOR%]",""))
end

-- The game reports effective influence (including established governors).
-- Only multiply future sends. Avoid guessing hidden opponents' governments.
function M.plan(mine,highest,minimum,first,double,puppet)
    local gap=math.max(0,math.max(minimum,highest+1)-mine)
    local per=(double and 2 or 1)*(puppet and 2 or 1)
    local sends=math.ceil(gap/per)
    if first and mine==0 and not double and gap>0 then sends=math.max(1,sends-1) end
    return gap,sends
end

local function policies(p)
    local c,flags=p:GetCulture(),{}
    for slot=0,c:GetNumPolicySlots()-1 do
        local key=c:GetSlotPolicy(slot)
        local row=key and key~=-1 and GameInfo.Policies[key]
        if row then flags[row.PolicyType]=true end
    end
    return flags
end

local function spies(p,me)
    local map={}
    local function record(x,y,name,rank,task,untilTurn)
        local plot=x and y and x>=0 and y>=0 and Map.GetPlot(x,y)
        local city=plot and Cities.GetPlotPurchaseCity(plot)
        if not city then return end
        local id=city:GetOwner()
        local ttl=untilTurn and (" · "..math.max(0,untilTurn-Game.GetCurrentGameTurn()).." ход.") or ""
        map[id]=Locale.Lookup(name).." ("..rank..")".." · "..task..ttl
    end
    for _,u in p:GetUnits():Members() do
        if GameInfo.Units[u:GetUnitType()].Spy then
            local k=u:GetSpyOperation()
            local op=k~=-1 and GameInfo.UnitOperations[k]
            record(u:GetX(),u:GetY(),u:GetName(),u:GetExperience():GetLevel(),op and Locale.Lookup(op.Description) or "Ожидает",
                op and u:GetSpyOperationEndTurn() or nil)
        end
    end
    local dip=p:GetDiplomacy()
    for i=0,dip:GetNumSpiesOffMap()-1 do
        local s=dip:GetNthOffMapSpy(me,i)
        if s then record(s.XLocation,s.YLocation,s.Name,s.Level or 1,"В пути",s.ReturnTurn) end
    end
    return map
end

local function localStocks(p)
    local t={}
    for r in GameInfo.Resources() do
        local strategic=r.ResourceClassType=="RESOURCECLASS_STRATEGIC"
        if strategic or r.ResourceClassType=="RESOURCECLASS_LUXURY" then
            -- Read the supply balance without a trading UI or sale thresholds.
            local stock=p:GetResources()
            local n,net=stock:GetResourceAmount(r.Index),nil
            if strategic then
                local k=r.ResourceType
                net=stock:GetResourceAccumulationPerTurn(k)+stock:GetResourceImportPerTurn(k)
                    +stock:GetBonusResourcePerTurn(k)-stock:GetUnitResourceDemandPerTurn(k)-stock:GetPowerResourceDemandPerTurn(k)
            end
            add(t,{index=r.Index,key=r.ResourceType,name=Locale.Lookup(r.Name),strategic=strategic,
                n=n,net=net})
        end
    end
    return t
end

local function supplies(row,minor,stocks)
    local res=minor:GetResources()
    local lines,icons,new,duplicates,risk={},{},{},{},{}
    row.goods={}
    for _,r in ipairs(stocks) do
        local i=r.index
        local n=r.strategic and res:GetResourceAccumulationPerTurn(i)
            or (res:GetResourceAmount(i)+res:GetExportedResourceAmount(i))
        if n>0 then
            row.goods[r.key]=true
            local icon="[ICON_"..r.key.."]"
            local label=r.name.." × "..n
            if r.strategic then
                local low=r.net<0 or r.n==0
                row.low=row.low or low
                if r.net then
                    label=label.."/ход   Запас "..r.n.."   Баланс "..r.net
                    if row.mine and r.net>=0 and r.net<n then add(risk,r.name) end
                end
                add(icons,icon..n..(low and "!" or ""))
            else
                if r.n==0 then add(new,icon) row.fresh=true
                else add(duplicates,icon) end
                label=label..(r.n==0 and " · новая роскошь" or " · уже есть")
            end
            add(lines,label)
        end
    end
    row.strategic=table.concat(icons," ")
    row.lux=table.concat(new," ")
    row.owned=table.concat(duplicates," ")
    row.stockInfo=table.concat(lines,"[NEWLINE]")
    row.risk=table.concat(risk,", ")
end

local function diplomacy(row,state,p,minor,localInfluence,flags)
    local inf=minor:GetInfluence()
    row.suz=inf:GetSuzerain()
    row.mine=row.suz==state.me
    row.owner=row.suz==-1 and "Нет" or state.names[row.suz] or "Неизвестно"
    row.war=p:GetDiplomacy():IsAtWarWith(row.id)
    row.influence={}
    local high=0
    local rivals={}
    -- Do not even query an unidentified rival's envoy total.
    row.partial=#state.known<#state.all
    for _,id in ipairs(state.known) do
        local score=inf:GetTokensReceived(id)
        if state.names[id] then row.influence[id]=score end
        if id~=state.me and score>0 then
            high=math.max(high,score)
            add(rivals,{score=score,name=state.names[id] or "Неизвестно"})
        end
    end
    table.sort(rivals,function(a,b)
        if a.score==b.score then return a.name<b.name end
        return a.score>b.score
    end)
    local leaders={}
    for i=1,math.min(2,#rivals) do add(leaders,rivals[i].name.." "..rivals[i].score) end
    row.rivals=join(leaders)
    row.tokens=row.influence[state.me] or 0
    row.margin=row.tokens-high
    row.threat=row.mine and row.margin<=1
    row.canSend=not row.war and localInfluence:CanGiveTokensToPlayer(row.id)
    local puppet=false
    local gov=p:GetGovernors()
    for _,city in minor:GetCities():Members() do
        local assigned=gov and gov:GetAssignedGovernor(city)
        if assigned then
            local promotion=GameInfo.GovernorPromotions.GOVERNOR_PROMOTION_AMBASSADOR_PUPPETEER
            row.amani=assigned:IsEstablished() and "Амани" or "Амани в пути"
            puppet=assigned:IsEstablished() and promotion and assigned:HasPromotion(promotion.Hash)
        end
        row.route=row.route or city:GetTrade():HasTradeRouteFrom(state.me)
        row.post=row.post or city:GetTrade():HasActiveTradingPost(state.me)
    end
    local double=false
    if flags.POLICY_CONTAINMENT and row.suz~=-1 and not row.mine and state.names[row.suz] then
        local a,b=p:GetCulture():GetCurrentGovernment(),Players[row.suz]:GetCulture():GetCurrentGovernment()
        double=a>=0 and b>=0 and a~=b
    end
    row.gap,row.need=M.plan(row.tokens,high,state.min,flags.POLICY_DIPLOMATIC_LEAGUE,double,puppet)
    -- Project the next standard tier without allocating an envoy.
    for _,threshold in ipairs({1,3,6}) do
        if row.tokens<threshold then
            local _,cost=M.plan(row.tokens,0,threshold,flags.POLICY_DIPLOMATIC_LEAGUE,double,puppet)
            row.nextTier=threshold
            row.canTier=row.canSend and cost<=state.free
            break
        end
    end
    row.possible=not row.partial and row.canSend and not row.mine and row.need>0 and row.need<=state.free
    row.levy=localInfluence:CanLevyMilitary(row.id)
    row.cost=row.mine and localInfluence:GetLevyMilitaryCost(row.id) or nil
    local counter=inf:GetLevyTurnCounter()
    row.duration=inf:GetLevyTurnLimit()
    if row.mine and counter>=0 then row.remaining=math.max(0,row.duration-counter) end
    row.disabled=inf:IsSuzerainUniqueBonusDisabled()
end

local function details(row,api)
    local title=api.suzerain(row.id) or ""
    row.bonus=plain(title:match("^(.-)%[NEWLINE%]") or title)
    local levels={}
    for _,n in ipairs({1,3,6}) do
        local name,desc=api.bonus(row.id,n)
        add(levels,(row.tokens>=n and "[ICON_CheckmarkBlue] " or "")..n.." · "..(name or "").." "..(desc or ""))
    end
    row.tiers=table.concat(levels,"[NEWLINE]")
    row.questTypes={}
    local names,lines={},{}
    for _,q in pairs(api.quests(row.id)) do
        row.questTypes[q.Type]=true
        add(names,q.Name)
        add(lines,(q.Description or q.Name).." "..(q.Reward or ""))
    end
    row.quest=join(names)
    row.questInfo=table.concat(lines,"[NEWLINE]")
    row.link=join({row.route and "Маршрут" or "—",row.post and "Пост" or "—"})
    row.search=Locale.ToLower(plain(table.concat({row.name,row.kind,row.owner,row.bonus,row.stockInfo,
        row.quest,row.spy or "",row.amani or "",row.link}," ")))
end

function M.snapshot(me,api)
    local p=Players[me]
    if not p or not p:IsMajor() or not p:IsAlive() or not p:GetInfluence() then return end
    local inf=p:GetInfluence()
    local state={me=me,rows={},all=PlayerManager.GetAliveMajorIDs(),names={[me]="Вы"},known={me},
        free=inf:GetTokensToGive(),min=tonumber(GlobalParameters.INFLUENCE_TOKENS_MINIMUM_FOR_SUZERAIN) or 3,
        count=0,total=0,rivals=0,ready=0,quests=0,world={}}
    local rate=inf:GetPointsPerTurn()
    if rate>0 then state.turns=math.max(0,math.ceil((inf:GetPointsThreshold()-inf:GetPointsEarned())/rate)) end
    local anonymous=GameConfiguration.GetValue("GAMEMODE_ANONYMOUS")
    for _,id in ipairs(state.all) do
        if id~=me and (not anonymous or anonymous==0) and p:GetDiplomacy():HasMet(id) then
            state.names[id]=short(id)
            add(state.known,id)
        end
    end
    for _,id in ipairs(state.known) do
        state.world[id]={name=state.names[id],n=0,types={},envoys=0}
    end
    local ops,stocks,flags=spies(p,me),localStocks(p),policies(p)
    for _,minor in ipairs(PlayerManager.GetAliveMinors()) do
        local id=minor:GetID()
        if p:GetDiplomacy():HasMet(id) and minor:GetInfluence() and minor:GetInfluence():CanReceiveInfluence() then
            local kind=api.kind(id)
            local r={id=id,name=short(id),type=kind,kind=M.types[kind] or "Другие",spy=ops[id]}
            diplomacy(r,state,p,minor,inf,flags)
            supplies(r,minor,stocks)
            details(r,api)
            add(state.rows,r)
            state.total=state.total+r.tokens
            if r.mine then state.count=state.count+1 end
            if r.threat then state.rivals=state.rivals+1 end
            if r.possible then state.ready=state.ready+1 end
            if r.quest~="" then state.quests=state.quests+1 end
            for k,v in pairs(r.influence) do state.world[k].envoys=state.world[k].envoys+v end
            local owner=state.world[r.suz]
            if owner then
                owner.n=owner.n+1
                owner.types[kind]=(owner.types[kind] or 0)+1
            end
        end
    end
    return state
end

-- Edge-triggered local reminders. A changed countdown alone isn't a new threat.
function M.changes(state,history)
    local nextState,out={free=state.free},{}
    for _,r in ipairs(state.rows) do
        local prev=history[r.id] or {}
        local now={}
        nextState[r.id]=now
        local function alert(key,value,text)
            now[key]=value
            if value and value~=prev[key] then add(out,r.name.." — "..text) end
        end
        alert("danger",r.threat,r.remaining and "под угрозой сюзеренитет и аренда" or "под угрозой сюзеренитет")
        alert("ready",r.possible and r.need==1,"достаточно одного посла по оценке")
        alert("lease",r.remaining and r.remaining<=5 and r.remaining>0,"аренда истекает через "..(r.remaining or 0).." ход.")
        alert("risk",r.threat and r.risk~="" and r.risk,"возможен дефицит при потере ГГ: "..r.risk)
    end
    if history.free and history.free<state.free then
        local count=0
        for _,r in ipairs(state.rows) do if r.canTier then count=count+1 end end
        if count>0 then add(out,"Есть новые послы. Доступен следующий бонус в ГГ: "..count) end
    end
    return nextState,out
end
