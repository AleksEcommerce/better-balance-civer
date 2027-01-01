-- BBC 2.11. All snapshots are UI-local. Never query deals between two other players.
BBCRelations={}
local M=BBCRelations
M.types={
    WAR={"Война","В",.95,.19,.16},DENOUNCED={"Осуждение","О",1,.53,.12},
    ALLIED={"Союз","С",.74,.44,1},DECLARED_FRIEND={"Дружба","Д",.22,.64,1},
    FRIENDLY={"Симпатия","+ ",.28,.88,.48},UNFRIENDLY={"Неприязнь","−",1,.86,.24},
    NEUTRAL={"Нейтралитет","·",.59,.66,.72}}
local icons={ALLIANCE_RESEARCH="[ICON_Science]",ALLIANCE_MILITARY="[ICON_Strength]",
    ALLIANCE_ECONOMIC="[ICON_Gold]",ALLIANCE_CULTURAL="[ICON_Culture]",ALLIANCE_RELIGIOUS="[ICON_Faith]"}
local access={"Нет","Ограниченный","Открытый","Секретный","Совершенно секретный"}
local function name(id) return Locale.Lookup(PlayerConfigurations[id]:GetCivilizationShortDescription()) end
local function flag(k) local v=GameConfiguration.GetValue(k) return v==true or v==1 end
function M.anonymous() return flag("GAMEMODE_ANONYMOUS") end
local function both(a,b) return a and (b and "↔" or "→") or b and "←" or "—" end
local function status(a,b)
    local idx=Players[a]:GetDiplomaticAI():GetDiplomaticStateIndex(b)
    local state=GameInfo.DiplomaticStates[idx]
    local key=state and state.StateType:gsub("^DIPLO_STATE_","")
    if not M.types[key] then return nil end
    -- Human players do not have a meaningful AI attitude.
    if PlayerConfigurations[a]:IsHuman() and (key=="FRIENDLY" or key=="UNFRIENDLY") then return nil end
    return key
end
local function relation(s,a,b)
    local x,y=Players[a]:GetDiplomacy(),Players[b]:GetDiplomacy()
    if not x:HasMet(b) then return end
    local k=status(a,b)
    if not k and PlayerConfigurations[a]:IsHuman() then k="NEUTRAL" end
    if x:IsAtWarWith(b) then k="WAR" end
    if not k then return end
    local r={a=a,b=b,k=k,title=M.types[k][1],symbol=M.types[k][2]}
    if k=="WAR" then
        local n=x:GetAtWarChangeTurn(b)
        if n and n>=0 and n<=s.turn then r.start=n end
    elseif k=="ALLIED" then
        local id=x:GetAllianceType(b)
        local d=id and id>=0 and GameInfo.Alliances[id]
        if d then
            r.alliance=d.AllianceType
            r.symbol=icons[r.alliance] or r.symbol
            r.title=r.symbol.." "..Locale.Lookup(d.Name)
            if a==s.me then
                r.left=x:GetAllianceTurnsUntilExpiration(b)
                local factor=tonumber(GlobalParameters.ALLIANCE_POINTS_MULTIPLIER) or 100
                local rate=x:GetAlliancePointsPerTurn(b) or 0
                local needed=(x:GetAllianceTurnsToNextLevel(b) or 0)-(x:GetAllianceTurnsThisLevel(b) or 0)
                r.progress="Уровень "..x:GetAllianceLevel(b).." • "..string.format("%.1f",rate/factor).." очк./ход"
                if rate>0 and needed>0 then r.progress=r.progress.." • ≈ "..math.ceil(needed/rate).." х. до повышения" end
            end
        end
    end
    if a==s.me and k=="DECLARED_FRIEND" then
        local start=x:GetDeclaredFriendshipTurn(b)
        if start and start>=0 then r.left=math.max(0,start+Game.GetGameDiplomacy():GetDenounceTimeLimit()-s.turn) end
    end
    r.border=both(y:HasOpenBordersFrom(a),x:HasOpenBordersFrom(b))
    r.embassy=both(x:HasEmbassyAt(b),y:HasEmbassyAt(a))
    r.delegation=both(x:HasDelegationAt(b),y:HasDelegationAt(a))
    r.pact=x:HasDefensivePact(b)
    r.agree=r.border~="—" or r.embassy~="—" or r.delegation~="—" or r.pact
    r.pair=s.by[a].name.." → "..s.by[b].name
    r.detail=r.pair.." • "..r.title.."[NEWLINE]Открывает границы "..r.border.."   Посольство "..r.embassy.."   Делегация "..r.delegation
        ..(r.pact and "   Оборонительный пакт" or "")..(r.progress and "[NEWLINE]"..r.progress or "")
        ..(r.left and " • до окончания "..r.left.." х." or "")
    return r
end
local function deals(s,p)
    p.items={}
    if p.id==s.me then return end
    for _,deal in ipairs(DealManager.GetPlayerDeals(s.me,p.id) or {}) do
        for _,id in ipairs({s.me,p.id}) do
            for _,kind in ipairs({DealItemTypes.GOLD,DealItemTypes.RESOURCES}) do
                for _,item in ipairs(deal:FindItemsByType(kind,DealItemSubTypes.NONE,id) or {}) do
                    local left=item:GetDuration()-(s.turn-item:GetEnactedTurn())
                    if item:GetDuration()>0 and left>0 then
                        local res=kind==DealItemTypes.RESOURCES and GameInfo.Resources[item:GetValueType()]
                        local label=kind==DealItemTypes.GOLD and "[ICON_Gold]" or res and Locale.Lookup(res.Name) or "Ресурс"
                        table.insert(p.items,(id==s.me and "Отдаём " or "Получаем ")..item:GetAmount().." "..label.." • "..left.." х.")
                    end
                end
            end
        end
    end
end

-- Merge only messages already available to this viewer. No synchronized
-- properties or serialized user data. Identical gossip can target two leaders.
function M.record(h,turn,category,text,a,b)
    if not text or text=="" then return end
    local key=turn.."|"..text
    local e=h.keys[key]
    if not e then
        e={turn=turn,category=category,text=text,ids={},key=key}
        h.keys[key]=e
        table.insert(h.events,e)
    end
    if a then e.ids[a]=true end
    if b then e.ids[b]=true end
    return e
end
local patterns={
    {"Войны","войн","мирн"," war","peace","війн"},
    {"Союзы","союз","друж","осужд","allian","friend","denounc"},
    {"Шпионаж","шпион","развед","шпиг","spy","espion","stole"},
    {"Конгресс","конгресс","резолюц","congress","resolution"},
    {"Религия","религ","верован","пантеон","religi","pantheon"},
    {"ГГ","сюзерен","suzerain","город-государ"},
    {"Торговля","торг","сделк","trade","deal"},
    {"Соглашения","делегац","посоль","границ","embass","delegat","border"}}
local function classify(text)
    local line=Locale.ToLower(text)
    for _,group in ipairs(patterns) do
        for j=2,#group do if line:find(group[j],1,true) then return group[1] end end
    end
    return "Прочее"
end
function M.gossip(s,h)
    local mgr=Game.GetGossipManager()
    if not mgr or s.anon then return end
    for _,p in ipairs(s.people) do
        if p.id~=s.me then
            local since=h.since[p.id] or 0
            for _,pair in ipairs(mgr:GetRecentVisibleGossipStrings(since,s.me,p.id) or {}) do
                if pair[1] and pair[2] and pair[2]<=s.turn then
                    local e=M.record(h,pair[2],classify(pair[1]),pair[1],p.id)
                    if e then e.gossip=true end
                end
            end
            h.since[p.id]=math.max(0,s.turn-1)
        end
    end
end
function M.new() return {keys={},events={},since={},last={},warned={}} end
local function changes(s,h)
    local nextState={}
    local function track(key,value,text,cat,a,b)
        nextState[key]=value
        if h.last[key]~=nil and h.last[key]~=value then M.record(h,s.turn,cat,text,a,b) end
    end
    for _,r in ipairs(s.edges) do
        local key=r.a.."/"..r.b
        local old=h.last[key]
        local peace=old=="WAR" and r.k~="WAR"
        track(key,r.k,r.pair.." • "..(peace and "Мир" or r.title), (peace or r.k=="WAR") and "Войны" or "Союзы",r.a,r.b)
        local label=r.border.."/"..r.embassy.."/"..r.delegation.."/"..(r.pact and "да" or "нет")
        track("D"..key,label,r.pair.." • границы / посольство / делегация / пакт • "..label,"Соглашения",r.a,r.b)
        if r.k=="WAR" and r.start and not old then M.record(h,r.start,"Войны",r.pair.." • Война",r.a,r.b) end
    end
    for id,owner in pairs(s.minors) do
        local who=s.by[owner]
        track("C"..id,owner,name(id).." • сюзерен "..(who and who.name or "неизвестен или отсутствует"),"ГГ",owner,h.last["C"..id])
    end
    h.last=nextState
end
function M.read(me,h,full)
    local dip=Players[me]:GetDiplomacy()
    local s={me=me,turn=Game.GetCurrentGameTurn(),anon=M.anonymous(),people={},by={},grid={},edges={},minors={},warnings={}}
    for _,p in ipairs(PlayerManager.GetAliveMajors()) do
        local id=p:GetID()
        if id==me or not s.anon and dip:HasMet(id) then
            local entry={id=id,name=name(id),cities={},items={}}
            s.by[id]=entry
            s.grid[id]={}
            table.insert(s.people,entry)
        end
    end
    table.sort(s.people,function(a,b) return a.id<b.id end)
    if not s.anon then
        for _,p in ipairs(Game.GetPlayers{Alive=true}) do
            local id=p:GetID()
            if p:IsMinor() and dip:HasMet(id) then
                local owner=p:GetInfluence():GetSuzerain()
                local who=s.by[owner]
                s.minors[id]=who and owner or -1
                if who then table.insert(who.cities,name(id)) end
            end
        end
    end
    local trade=full and not s.anon and BBCLogistics.read(me,false).by
    for _,p in ipairs(s.people) do
        local a=p.id
        p.access=a==me and "Своя держава" or access[1+(dip:GetVisibilityOn(a) or 0)] or "—"
        p.route=trade and trade[a]
        if full then deals(s,p) end
        for _,other in ipairs(s.people) do
            local b=other.id
            if a~=b then
                local r=relation(s,a,b)
                s.grid[a][b]=r
                if r and (a==me or b~=me and a<b) then
                    table.insert(s.edges,r)
                    if a==me and r.k=="ALLIED" and r.left and r.left>=0 and r.left<=3 then
                        local endTurn=s.turn+r.left
                        if h.warned[b]~=endTurn then
                            table.insert(s.warnings,p.name.." — "..other.name.." • "..r.left.." х.")
                        end
                    end
                end
            end
        end
    end
    changes(s,h)
    return s
end
