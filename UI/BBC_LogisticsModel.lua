-- BBC 2.10. Only local endpoints contribute to income. Never start a route here.
BBCLogistics={}
local M=BBCLogistics
M.keys={"GOLD","PRODUCTION","FOOD","SCIENCE","CULTURE","FAITH"}
local function name(c) return Locale.Lookup(c:GetName()) end
local function known(s,c)
    return c and (c:GetOwner()==s.me or s.vis:IsRevealed(c:GetX(),c:GetY()))
end
local function partnerName(id)
    return Locale.Lookup(PlayerConfigurations[id]:GetCivilizationShortDescription())
end

-- Engine yield arrays start at 1, but modifier IDs start at 0.
local function yields(s,r)
    local t=s.manager
    local a,b,c,d=r.a,r.b,r.c,r.d
    local base,path,mod
    if r.incoming then
        base=t:CalculateDestinationYieldsFromPotentialRoute(a,b,c,d)
        path=t:CalculateDestinationYieldsFromPath(a,b,c,d)
        mod=t:CalculateDestinationYieldsFromModifiers(a,b,c,d)
    else
        base=t:CalculateOriginYieldsFromPotentialRoute(a,b,c,d)
        path=t:CalculateOriginYieldsFromPath(a,b,c,d)
        mod=t:CalculateOriginYieldsFromModifiers(a,b,c,d)
    end
    for i,k in ipairs(M.keys) do
        local j=GameInfo.Yields["YIELD_"..k].Index+1
        local v=(base[j] or 0)+(path[j] or 0)+(mod[j] or 0)
        if a~=c and v>0 then v=v*s.trade:GetInternationalYieldModifier(j-1) end
        r[i]=v
    end
end

-- Read only numeric fields from CQUI's saved tracker. Never execute serialized Lua.
function M.remaining(text)
    local out={}
    if type(text)~="string" then return out end
    for block in text:gmatch("{([^{}]+)}") do
        local function num(k) return tonumber(block:match("%f[%a]"..k.."%s*=%s*(%d+)")) end
        local id=num("TraderUnitID")
        if id then out[id]={num("OriginCityID"),num("DestinationCityPlayer"),num("DestinationCityID"),num("TurnsRemaining")} end
    end
    return out
end
function M.duration(distance,speed,era)
    if distance<1 then return nil end
    local min=2*math.floor(speed/10)+1+math.ceil(era*speed/100)
    return math.max(1,math.ceil(min/(2*distance)))*2*distance
end
local function route(s,from,to,info)
    local a,b,c,d=from:GetOwner(),from:GetID(),to:GetOwner(),to:GetID()
    local partner=a==s.me and c or a
    local r={a=a,b=b,c=c,d=d,incoming=a~=s.me,partner=partner,from=name(from),to=name(to),
        minor=Players[partner]:IsMinor(),plan=not info}
    r.kind=a==c and 1 or r.incoming and 3 or r.minor and 4 or 2
    r.label=r.from.." → "..r.to
    r.country=partnerName(partner)
    r.key=table.concat({a,b,c,d},"/")
    if info then
        r.turns=info.TurnsRemaining
        local track=not r.incoming and s.track[info.TraderUnitID]
        if not r.turns and track and track[1]==b and track[2]==c and track[3]==d then
            r.turns=track[4]
            r.estimate=true
        end
    end
    yields(s,r)
    return r
end

-- Cache sightings only for this snapshot. Ignore fogged camps, invisible units
-- and unrevealed terrain. A narrow water tile is a candidate, not a naval blockade.
local function sight(s,p)
    local id=p:GetIndex()
    if s.seen[id] then return s.seen[id] end
    local v={}
    s.seen[id]=v
    local x,y=p:GetX(),p:GetY()
    if not s.vis:IsRevealed(x,y) then return v end
    v.water=p:IsWater()
    if not s.vis:IsVisible(x,y) then return v end
    local owner=p:GetOwner()
    if owner>=0 and owner~=s.me and s.dip:HasMet(owner) then
        v.foreign=owner
        if s.dip:IsAtWarWith(owner) then v.danger="Вражеская территория"
        elseif Players[owner] and Players[owner]:IsMajor() then
            local index=Players[owner]:GetDiplomaticAI():GetDiplomaticStateIndex(s.me)
            local state=GameInfo.DiplomaticStates[index]
            if state and state.StateType=="DIPLO_STATE_DENOUNCED" then v.border="Осуждение" end
        end
    end
    if p:GetImprovementType()==s.camp then v.danger="Варварский лагерь" end
    for _,u in ipairs(Units.GetUnitsInPlot(p) or {}) do
        if u:GetOwner()~=s.me and s.vis:IsUnitVisible(u) and s.dip:IsAtWarWith(u:GetOwner()) then
            v.danger="Вражеский юнит"
        end
    end
    return v
end
function M.inspect(s,r)
    if r.path then return end
    local path,ins,outs=s.manager:GetTradeRoutePath(r.a,r.b,r.c,r.d)
    r.path,r.ins,r.outs=path or {},ins or {},outs or {}
    r.unknown=#r.path==0
    if r.plan then r.turns=M.duration(#r.path-1,s.speed,s.era) r.estimate=true end
    for _,idx in ipairs(r.path) do
        local p=Map.GetPlotByIndex(idx)
        local v=sight(s,p)
        if v.water==nil then r.unknown=true
        else
            if v.water then r.sea=true end
            if v.foreign and v.foreign~=r.partner and not r.transit then
                r.transit=idx
                r.via=partnerName(v.foreign)
            end
            local function mark(hit)
                if hit.danger and not r.risk then r.risk=idx r.why=hit.danger end
            end
            if v.border and not r.risk then r.risk=idx r.why=v.border end
            mark(v)
            local banks={}
            for j=0,5 do
                local adj=Map.GetAdjacentPlot(p:GetX(),p:GetY(),j)
                if adj then
                    local near=sight(s,adj)
                    if near.danger~="Вражеская территория" then mark(near) end
                    banks[j]=near.water==false
                    if v.water and j>=3 and banks[j] and banks[j-3] then r.narrow=r.narrow or idx end
                end
            end
        end
    end
end

function M.aggregate(rows)
    local by,partners,total={},{},0
    for _,r in ipairs(rows) do
        local p=by[r.partner]
        if not p then
            p={id=r.partner,label=r.country,n=0,out=0,inc=0,[1]=0}
            by[p.id]=p
            table.insert(partners,p)
        end
        p.n=p.n+1
        if r.incoming then p.inc=p.inc+r[1] else p.out=p.out+r[1] end
        p[1]=p[1]+r[1]
        total=total+r[1]
    end
    for _,p in ipairs(partners) do p.share=total>0 and 100*p[1]/total or 0 end
    return partners,total,by
end

local function quest(me,id)
    local q=GameInfo.Quests["QUEST_SEND_TRADE_ROUTE"]
    local mgr=Game.GetQuestsManager()
    return q and mgr and mgr:HasActiveQuestFromPlayer(me,id,q.Index)
end
-- Better City States can still own the side panel. Fall back to the same
-- localized leader trait descriptions when the BBC 2.8 bridge is absent.
local function bonus(id)
    local api=ExposedMembers.BBC_CityPanel
    if api then return api.suzerain(id) end
    local leader=PlayerConfigurations[id]:GetLeaderTypeName()
    local lines={}
    for pair in GameInfo.LeaderTraits() do
        if pair.LeaderType==leader then
            local trait=GameInfo.Traits[pair.TraitType]
            if trait and trait.Description then table.insert(lines,Locale.Lookup(trait.Description)) end
        end
    end
    return table.concat(lines,"[NEWLINE]")
end
local function can(s,from,to)
    return from and to and not (to:GetOwner()==s.me and from:GetID()==to:GetID())
        and s.manager:CanStartRoute(s.me,from:GetID(),to:GetOwner(),to:GetID(),true)
end

-- Background snapshots avoid paths, tooltip generation and all-pairs planning.
function M.read(me,detail)
    local p=Players[me]
    local era=GameInfo.Eras_XP2[Game.GetEras():GetCurrentEra()]
    local s={me=me,dip=p:GetDiplomacy(),trade=p:GetTrade(),vis=PlayersVisibility[me],manager=Game.GetTradeManager(),
        speed=GameInfo.GameSpeeds[GameConfiguration.GetGameSpeedType()].CostMultiplier,
        era=era and era.TradeRouteMinimumEndTurnChange or 0,camp=GameInfo.Improvements["IMPROVEMENT_BARBARIAN_CAMP"].Index,
        track=detail and M.remaining(PlayerConfigurations[me]:GetValue("BTS_LocalPlayerRunningRotues")) or {},
        cities={},rows={},states={},seen={},busy={},idle={},opportunities={},plans={}}
    for _,city in p:GetCities():Members() do
        table.insert(s.cities,city)
        local function add(info,incoming)
            local a,c=info.OriginCityPlayer,info.DestinationCityPlayer
            if incoming and (a==me or c~=me) or not incoming and a~=me then return end
            if not incoming and info.TraderUnitID then s.busy[info.TraderUnitID]=true end
            if not Players[a] or not Players[c] then return end
            local other=incoming and a or c
            if other~=me and not s.dip:HasMet(other) then return end
            local from=Players[a]:GetCities():FindID(info.OriginCityID)
            local to=Players[c]:GetCities():FindID(info.DestinationCityID)
            if known(s,from) and known(s,to) then
                local r=route(s,from,to,info)
                if detail then M.inspect(s,r) end
                table.insert(s.rows,r)
            end
        end
        for _,info in ipairs(city:GetTrade():GetOutgoingRoutes() or {}) do add(info,false) end
        for _,info in ipairs(city:GetTrade():GetIncomingRoutes() or {}) do add(info,true) end
    end
    s.partners,s.total,s.by=M.aggregate(s.rows)
    for _,u in p:GetUnits():Members() do
        local d=GameInfo.Units[u:GetUnitType()]
        if d and d.MakeTradeRoute and d.MakeTradeRoute~=0 and not s.busy[u:GetID()] then s.idle[u:GetID()]=true end
    end
    for _,minor in ipairs(Game.GetPlayers{Alive=true}) do
        local id=minor:GetID()
        if minor:IsMinor() and s.dip:HasMet(id) then
            local has=quest(me,id)
            if has or detail then
                local rec={id=id,label=partnerName(id),quest=has,n=s.by[id] and s.by[id].n or 0,
                    mine=minor:GetInfluence():GetSuzerain()==me}
                if detail then rec.bonus=bonus(id) end
                if not s.dip:IsAtWarWith(id) then
                    for _,dest in minor:GetCities():Members() do
                        if known(s,dest) then
                            for i,src in ipairs(s.cities) do
                                if can(s,src,dest) then rec.source=i break end
                            end
                        end
                        if rec.source then break end
                    end
                end
                if has and rec.source then s.opportunities[id]=rec.label end
                table.insert(s.states,rec)
            end
        end
    end
    return s
end

-- Plan one origin at a time on large maps. Route feasibility is independent
-- of whether an idle trader is currently stationed there.
function M.plan(s,index)
    local from=s.cities[index]
    if not from then return {} end
    if s.plans[index] then return s.plans[index] end
    local list={}
    for _,p in ipairs(Game.GetPlayers{Alive=true}) do
        local id=p:GetID()
        if id==s.me or ((p:IsMajor() or p:IsMinor()) and s.dip:HasMet(id) and not s.dip:IsAtWarWith(id)) then
            for _,to in p:GetCities():Members() do
                if known(s,to) and can(s,from,to) then
                    local r=route(s,from,to)
                    M.inspect(s,r)
                    table.insert(list,r)
                end
            end
        end
    end
    s.plans[index]=list
    return list
end

-- Compare successive local snapshots. The game already handles plunder notifications.
function M.alerts(old,s)
    local messages={}
    if old then
        local n=0
        for id in pairs(s.idle) do if old.busy[id] then n=n+1 end end
        if n>0 then table.insert(messages,"Освободились торговцы • "..n) end
        local loss=old.total-s.total
        if loss>=5 and loss>=old.total*0.25 then table.insert(messages,"Доход путей −"..string.format("%.1f",loss)) end
        for id,label in pairs(s.opportunities) do
            if not old.opportunities[id] then table.insert(messages,"Задание • "..label) end
        end
    end
    return table.concat(messages,"   ")
end
