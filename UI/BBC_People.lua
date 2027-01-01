-- BBC 2.14. Leave recruitment, rejection and patronage to CQUI / the game.
include("GameEffectsText")
include("BBC_PeopleModel")
include("BBC_PeopleTabs")
local M,C=BBCPeople,Controls
local loc=M.loc
local tabs={"Сейчас","Гонка","Планировщик","Избранное","Города","История","Приоритеты"}
local prefs={}
local function profile(id)
    prefs[id]=prefs[id] or {stars={},flags={},dirs={},alert=true}
    return prefs[id]
end
local integrated=BBCMakePeopleTabs(M,profile)
ExposedMembers.BBC_PeopleTabs=integrated
local me,pref,s,v,tab,page,class,era,owner,totals,shown,delay,ttl
local render,refresh,open
local function active()
    local i=Game.GetLocalPlayer()
    if i>=0 and Players[i] and Players[i]:IsMajor() and Players[i]:IsTurnActive() then return i end
end
local function click(b,f) b:RegisterCallback(Mouse.eLClick,f) end
local function fmt(n)
    if n==nil or n<0 then return "—" end
    return (string.format("%.1f",n):gsub("%.0$",""))
end
local function time(r)
    if not r or r.blocked then return "—" end
    return r.turns and r.turns.." х." or "∞"
end
local function cycle(list,x,d)
    for i,k in ipairs(list) do if k==x then return list[(i-1+d)%#list+1] end end
    return list[1]
end
local function reasons(a,selected)
    local result={}
    for i,t in ipairs(M.directions) do
        if a.match[i] and (not selected or pref.dirs[i]) then table.insert(result,t) end
    end
    return table.concat(result,", ")
end
local function resetFilters()
    class,era,owner=-1,-1,-1
    C.Search:SetText("")
end
local function choose(n)
    tab,page,totals=n,1,false
    resetFilters()
    render()
end
local function matches(a,q)
    return (class==-1 or a.class.Index==class) and (era==-1 or a.era.Index==era)
        and Locale.ToLower(a.name):find(q,1,true)
end
local function showCard()
    C.Star:SetDisabled(not v)
    C.Pedia:SetDisabled(not v)
    C.Portrait:SetHide(true)
    C.Name:SetText(v and v.name or "Нет кандидатов")
    C.Info:SetText(v and loc(v.era.Name).." • зарядов "..v.charges or "")
    C.Cost:SetText("")
    C.StarText:SetText(v and pref.stars[v.key] and "Убрать из избранного" or "В избранное")
    if not v then return end
    local icon="ICON_"..v.key
    local x,y,texture=IconManager:FindIconAtlas(icon,160)
    if not texture and v.data.Gender then
        icon="ICON_GENERIC_"..v.class.GreatPersonClassType:gsub("_CLASS","_INDIVIDUAL").."_"..v.data.Gender
        x,y,texture=IconManager:FindIconAtlas(icon,160)
    end
    if texture then
        C.Portrait:SetIcon(icon,160)
        C.Portrait:SetHide(false)
    else
        C.Name:SetText((v.class.IconString or "").." "..v.name)
    end
    local tip=M.description(v)
    C.Name:SetToolTipString(tip)
    C.Info:SetToolTipString(tip)
    C.Portrait:SetToolTipString(tip)
    if v.entry then
        C.Cost:SetText("[ICON_Gold] "..fmt(v.gold)..(v.buyGold and " +" or "").."    [ICON_Faith] "..fmt(v.faith)..(v.buyFaith and " +" or ""))
    else C.Cost:SetText(v.state) end
end
render=function()
    if not shown or not s then return end
    local q=Locale.ToLower(C.Search:GetText() or "")
    local rows={}
    local function row(text,tip,fn) table.insert(rows,{text,tip,fn}) end
    local function person(a,text)
        local why=reasons(a,true)
        local mark=(v==a and "> " or "")..(why~="" and "[COLOR_Green]+[ENDCOLOR] " or "")..(pref.stars[a.key] and "[ICON_Favor] " or "")
        local tip=M.description(a).."[NEWLINE]"..text.."[NEWLINE]Направления • "..reasons(a,false)
        row(mark..(a.class.IconString or "").." "..a.name.."   •   "..text..(why~="" and "   •   "..why or ""),tip,
            function() v=a render() end)
    end
    local hint="Выберите строку. Наведите на имя или портрет для подробностей. ЛКМ / ПКМ переключают фильтры."
    local summary,sub,extra
    if tab==2 and v then
        hint="Цивилизация    •    очки / стоимость    •    за ход    •    прогноз при текущем темпе"
        if v.entry then
            for i,r in ipairs(v.race) do
                local text=i..".  "..r.name.."    •    "..fmt(r.points).." / "..fmt(v.entry.Cost).."    •    +"..fmt(r.rate).."    •    "..time(r)
                row(text,r.blocked and "Исчерпан лимит" or v.note)
            end
            summary=v.note
            sub="Только известные соперники. Покупки, отказы и будущие проекты могут изменить результат."
        else summary="Сейчас эта личность не участвует в гонке. Выберите кандидата под списком." end
    elseif tab==5 and v then
        hint=loc(v.class.Name).."   •   город / база / с «Грантами» / доля расчётной суммы / проект"
        local cities,total,base,policy=M.cities(me,v.class)
        for _,r in ipairs(cities) do
            if Locale.ToLower(r.name):find(q,1,true) then
                row(r.name.."   •   "..fmt(r.base).."   •   "..fmt(r.value).."   •   "..r.share.."%   •   "..(r.project or "—"),
                    table.concat(r.lines,"[NEWLINE]"),function() shown=false C.Window:SetHide(true) UI.LookAtPlot(r.x,r.y) end)
            end
        end
        summary="Империя +"..fmt(total).."/ход    •    оценка городов "..fmt(base).."    •    прочие эффекты и поправки "..string.format("%+.1f",total-base)
        sub=policy~="" and "Карточки • "..policy or "База районов, зданий и чудес. Проекты начисляются отдельно. Подробности при наведении."
        extra=policy
    elseif tab==6 then
        local counts={}
        for _,h in ipairs(s.history) do
            local a=h.person
            if matches(a,q) and (owner==-1 or owner==h.owner) then
                if totals then
                    local t=counts[h.owner] or {n=0}
                    counts[h.owner]=t
                    t.n=t.n+1
                    local k=a.class.GreatPersonClassType
                    t[k]=(t[k] or 0)+1
                else person(a,s.known[h.owner].." • ход "..h.turn.." • "..loc(a.era.Name)) end
            end
        end
        if totals then
            for _,id in ipairs(s.players) do
                local t=counts[id]
                if t then
                    local line={}
                    for d in GameInfo.GreatPersonClasses() do
                        if t[d.GreatPersonClassType] then table.insert(line,(d.IconString or loc(d.Name)).." "..t[d.GreatPersonClassType]) end
                    end
                    local text=s.known[id].." • всего "..t.n.."    "..table.concat(line,"    ")
                    row(text,text,function() owner=id totals=false page=1 render() end)
                end
            end
        end
        hint="Только известные цивилизации. Итоги учитывают фильтры. Нажмите на страну для детализации."
    elseif tab==7 then
        hint="Нажмите на направления, затем откройте план. Подсветка основана на классе, шедеврах и типах эффектов."
        for i,t in ipairs(M.directions) do
            local names={}
            for _,a in ipairs(s.live) do if a.match[i] then table.insert(names,a.name) end end
            local text=(pref.dirs[i] and "[+] " or "[  ] ")..t.."    •    "..table.concat(names,", ")
            row(text,text,function() pref.dirs[i]=not pref.dirs[i] render() end)
        end
    else
        for _,a in ipairs(tab==1 and s.live or s.people) do
            if matches(a,q) and (tab~=4 or pref.stars[a.key]) then
                local info=loc(a.era.Name).." • "..a.state
                if a.entry then
                    info=(a.ready and "Доступен найм" or time(a.mine)).." • "..fmt(a.mine and a.mine.points).."/"..fmt(a.entry.Cost).." • "..a.note
                elseif a.owner then info=info.." • "..(s.known[a.owner] or "Неизвестно") end
                person(a,info)
            end
        end
        if tab==3 then hint="Потенциальные кандидаты по эпохам. Порядок появления не гарантирован." end
    end

    local pages=math.max(1,math.ceil(#rows/9))
    page=math.min(page,pages)
    C.Culture:SetHide(not ExposedMembers.BBC_OpenCulture)
    C.Heading:SetText("Великие люди   /   "..tabs[tab])
    C.ClassText:SetText(class==-1 and "Все классы" or loc(GameInfo.GreatPersonClasses[class].Name))
    C.EraText:SetText(era==-1 and "Все эпохи" or loc(GameInfo.Eras[era].Name))
    C.PlayerText:SetText(s.known[owner] or "Все цивилизации")
    C.Player:SetDisabled(tab~=6)
    local filter=tab==1 or tab==3 or tab==4 or tab==6
    C.Class:SetDisabled(not filter)
    C.Era:SetDisabled(not filter)
    C.Search:SetHide(not filter and tab~=5)
    C.Hint:SetText(#rows==0 and "Нет записей. Измените фильтры или выберите другую вкладку." or hint)
    for i=1,9 do
        local b=C["Row"..i]
        local data=rows[9*(page-1)+i]
        b:SetHide(not data)
        if data then
            C["Row"..i.."Text"]:SetText(data[1])
            b:SetToolTipString(data[2])
            click(b,data[3] or function() end)
        end
    end
    C.Page:SetText(page.." / "..pages)
    C.Prev:SetDisabled(page<=1)
    C.Next:SetDisabled(page>=pages)
    C.PickText:SetText(v and loc(v.class.Name) or "Выбор")
    C.Pick:SetToolTipString("ЛКМ / ПКМ • сменить личность или класс для анализа городов")
    C.NotifyText:SetText(pref.alert and "Оповещения включены" or "Оповещения выключены")
    C.TotalsText:SetText(totals and "История найма" or "Итоги по странам")
    C.Summary:SetText(summary or (v and (loc(v.class.Name).." • "..v.name.." • "..v.state) or ""))
    C.Summary:SetToolTipString(summary or (v and M.description(v) or ""))
    C.Sub:SetText(sub or (v and ("Приоритеты • "..reasons(v,true).."    |    "..table.concat(v.works,", ")) or ""))
    C.Sub:SetToolTipString(extra and extra~="" and extra or sub or (v and M.description(v) or ""))
    C.Governor:SetDisabled(not ExposedMembers.BBC_PeopleGov)
    C.Ranking:SetDisabled(not ExposedMembers.BBC_PeopleRank)
    showCard()
end
local function close()
    shown=false
    C.Window:SetHide(true)
end
local function reset()
    close()
    C.Alert:SetHide(true)
    me,s,v,pref,ttl,delay=nil,nil,nil,nil,nil,nil
end
refresh=function()
    local id=active()
    if not id then reset() return end
    if me~=id then reset() end
    me=id
    pref=profile(id)
    if not shown and not next(pref.stars) then return end
    local old=v and v.id
    s=M.read(id)
    v=s.by[old] or s.live[1] or s.people[1]
    local news=M.alerts(s,pref)
    if news~="" then
        C.News:SetText((news:gsub("%[NEWLINE%]","    •    ")))
        C.Alert:SetToolTipString(news)
        C.Alert:SetHide(false)
        ttl=12
    end
    render()
end
open=function()
    if shown then close() return end
    if not active() then return end
    if me~=active() then reset() me=active() end
    tab,page,totals=1,1,false
    resetFilters()
    shown=true
    refresh()
    C.Window:SetHide(not shown)
end
click(C.Launch,open)
click(C.Alert,function() if not shown then open() end if shown then choose(4) end C.Alert:SetHide(true) end)
click(C.Close,close)
click(C.Culture,function()
    if ExposedMembers.BBC_OpenCulture then close() ExposedMembers.BBC_OpenCulture() end
end)
click(C.Update,refresh)
click(C.Clear,function() page=1 resetFilters() render() end)
click(C.Prev,function() page=math.max(1,page-1) render() end)
click(C.Next,function() page=page+1 render() end)
click(C.Notify,function() pref.alert=not pref.alert C.Alert:SetHide(true) render() end)
click(C.Star,function()
    if not v then return end
    pref.stars[v.key]=not pref.stars[v.key] or nil
    refresh()
end)
click(C.Pedia,function() if v then close() LuaEvents.OpenCivilopedia(v.key) end end)
click(C.Native,function() close() LuaEvents.LaunchBar_OpenGreatPeoplePopup() end)
click(C.Race,function() choose(2) end)
click(C.Cities,function() choose(5) end)
click(C.Governor,function() if ExposedMembers.BBC_PeopleGov then close() ExposedMembers.BBC_PeopleGov() end end)
click(C.Ranking,function() if ExposedMembers.BBC_PeopleRank then close() ExposedMembers.BBC_PeopleRank() end end)
click(C.Totals,function() if tab~=6 then choose(6) end totals=not totals page=1 render() end)
for i=1,7 do click(C["Tab"..i],function() choose(i) end) end
C.Search:RegisterStringChangedCallback(function() page=1 render() end)
local function picker(b,fn)
    local function step(d) fn(d) page=1 render() end
    click(b,function() step(1) end)
    b:RegisterCallback(Mouse.eRClick,function() step(-1) end)
end
local function indices(db)
    local list={-1}
    for d in db() do table.insert(list,d.Index) end
    return list
end
picker(C.Class,function(d) class=cycle(indices(GameInfo.GreatPersonClasses),class,d) end)
picker(C.Era,function(d) era=cycle(indices(GameInfo.Eras),era,d) end)
picker(C.Player,function(d)
    local ids={-1}
    for _,id in ipairs(s.players) do table.insert(ids,id) end
    owner=cycle(ids,owner,d)
end)
picker(C.Pick,function(d)
    if tab==5 and v then
        local list,seen={},{}
        for _,a in ipairs(s.people) do
            if a==v or (a.class.Index~=v.class.Index and not seen[a.class.Index]) then
                table.insert(list,a)
                seen[a.class.Index]=true
            end
        end
        v=cycle(list,v,d)
    else
        local list=(tab==2 or tab==1) and s.live or s.people
        if #list>0 then v=cycle(list,v,d) end
    end
end)
local function dirty() delay=delay or .5 end
local function begin() reset() dirty() end
local events={{Events.LoadGameViewStateDone,begin},{Events.LocalPlayerTurnBegin,begin},{Events.LocalPlayerTurnEnd,reset},
    {Events.GreatPeoplePointsChanged,dirty},{Events.GreatPersonRecruited,dirty},
    {Events.TreasuryChanged,dirty},{Events.PlayerFaithChanged,dirty}}
for _,e in ipairs(events) do if e[1] then e[1].Add(e[2]) end end
ContextPtr:SetUpdate(function(dt)
    if me and me~=Game.GetLocalPlayer() then reset() end
    if delay then delay=delay-dt if delay<=0 then delay=nil refresh() end end
    if ttl then ttl=ttl-dt if ttl<=0 then ttl=nil C.Alert:SetHide(true) end end
end)
ContextPtr:SetInputHandler(function(e)
    if shown and e:GetMessageType()==KeyEvents.KeyUp and e:GetKey()==Keys.VK_ESCAPE then close() return true end
    return false
end,true)
-- BBC 2.15. An explicit planner click adds a local favourite only.
local function fromCulture(id)
    if not shown then open() end
    if not shown then return end
    if id and s.by[id] then
        v=s.by[id]
        pref.stars[v.key]=true
        choose(4)
    end
end
ExposedMembers.BBC_WorkArtist=fromCulture
ContextPtr:SetShutdown(function()
    if ExposedMembers.BBC_PeopleTabs==integrated then
        integrated.hide()
        ExposedMembers.BBC_PeopleTabs=nil
    end
    if ExposedMembers.BBC_WorkArtist==fromCulture then ExposedMembers.BBC_WorkArtist=nil end
    for _,e in ipairs(events) do if e[1] then e[1].Remove(e[2]) end end
    reset()
end)
print("BBC 2.14 great people ready")
