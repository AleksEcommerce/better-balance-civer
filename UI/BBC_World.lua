-- BBC 2.12. Read-only analytics. Never cache game objects across turns.
include("BBC_LogisticsModel")
include("BBC_WorldModel")
local M,C=BBCWorld,Controls
local tabs={"Обзор","Рейтинг","Динамика","Армия","Туризм","Победа","Сравнение"}
local names={TECHNOLOGY="Наука",CULTURE="Культура",CONQUEST="Завоевание",RELIGIOUS="Религия",DIPLOMATIC="Дипломатия",SCORE="По очкам"}
local measures={TECHNOLOGY=7,CULTURE=13,CONQUEST=16,RELIGIOUS=15,DIPLOMATIC=9,SCORE=6}
local periods={10,25,50,100,0}
local filters={"Все известные","Люди","ИИ","Закреплённые"}
local hints={
    "ЛКМ на державе — выбрать, ПКМ — закрепить. Числа в подсказках. Командный зачёт на экране побед.",
    "Нажмите заголовок для сортировки. * Для соперников учтены только видимые города, жители и чудеса.",
    "Линии за сеанс. Цвет под именем. ПКМ закрепляет державу. Пропуски не заполняются.",
    "Сумма относится к закреплённым странам. Снижение мощи не обязательно означает потери.",
    "Границы получены нами. ≈ прогноз при текущем темпе. Подробности и рекомендации в подсказках.",
    "Переключайте условие победы. В подсказках этапы, цели и разбивка очков. Сроки приблизительные.",
    "ПКМ на стране добавляет и убирает её. ЛКМ на заголовке меняет сортировку."}
local me,h,s,tab,filter,page,metric,period,kind,pick,sortKey,reverse,shown,ttl,dirty
local histories,rows,segments={},{},{}
local render,open,close,refresh
local function active()
    local id=Game.GetLocalPlayer()
    if id>=0 and Players[id] and Players[id]:IsMajor() and Players[id]:IsTurnActive() then return id end
end
local function build(name,parent)
    local inst={}
    ContextPtr:BuildInstanceForControl(name,inst,parent)
    return inst
end
local function click(b,f) b:RegisterCallback(Mouse.eLClick,f) end
local function num(v)
    if v==nil then return "—" end
    return (string.format("%.1f",v):gsub("%.0$",""))
end
local function compact(n)
    if not n then return "—" end
    if n>=10000 then return num(n/1000).."k" end
    return tostring(math.floor(n+.5))
end
local function change(v)
    if v==nil then return "—" end
    return (v>0 and "+" or "")..num(v)
end
local function cycle(n,d,size) return (n-1+d)%math.max(1,size)+1 end
local function member() return s.rows[pick] end
local function selected(id)
    for i,r in ipairs(s.rows) do if r.id==id then pick=i return end end
end

-- Construct additional controls in our own context. Keep the GS meter and
-- original leader tooltip. Never show a partially known team's aggregate.
-- A lighter progress value and a stronger secondary metric on dark cards.
-- Refresh both colors on reuse, including leader and team ribbons.
local function rgb(r,g,b) return UI.GetColorValue(r/255,g/255,b/255,1) end
local victoryColors={
    VICTORY_TECHNOLOGY={rgb(168,215,255),rgb(83,169,255)},
    VICTORY_CULTURE={rgb(230,197,255),rgb(197,134,255)},
    VICTORY_CONQUEST={rgb(255,189,180),rgb(255,106,106)},
    VICTORY_DIPLOMATIC={rgb(176,244,198),rgb(86,220,143)},
    VICTORY_RELIGIOUS={rgb(255,232,174),rgb(255,193,78)},
    VICTORY_SCORE={rgb(245,248,255),rgb(188,202,221)}
}
local api={}
function api.values(v,parent,k,data,top)
    v=v or build("BBC_WValues",parent)
    v.Root:SetOffsetVal(0,top and 57 or 36)
    local a,b=data.FirstTeamTiebreakScore,data.SecondTeamTiebreakScore
    local capitals,own=0,false
    local localID=Game.GetLocalPlayer()
    local visible=localID>=0
    for id,p in pairs(data.PlayerData) do
        if not visible or not M.known(localID,id) then visible=false break end
        if data.PlayerCount==1 then a,b=p.FirstTiebreakScore,p.SecondTiebreakScore end
        if k=="VICTORY_CONQUEST" then
            local ok,n=M.capitals(id)
            capitals,own=capitals+n,own or ok
        end
    end
    v.Root:SetHide(not visible)
    if not visible then return v end
    local first,second=compact(a),compact(b)
    if k=="VICTORY_CONQUEST" then first=(own and "[ICON_Capital]" or "")..capitals
    elseif k=="VICTORY_DIPLOMATIC" then
        local goal=tonumber(GlobalParameters.DIPLOMATIC_VICTORY_POINTS_REQUIRED)
        second=goal and a and "−"..compact(math.max(0,goal-a)) or ""
    elseif a==b and k=="VICTORY_SCORE" then second="" end
    local palette=victoryColors[k] or victoryColors.VICTORY_SCORE
    v.One:SetColor(palette[1])
    v.Two:SetColor(palette[2])
    v.One:SetText(first)
    v.Two:SetText(second)
    return v
end
ExposedMembers.BBC_WorldUI=api

local function preference(id)
    histories[id]=histories[id] or M.new()
    return histories[id]
end
local function watch(r)
    h.watch[r.id]=not h.watch[r.id] or nil
    page=1
    render()
end
local function sorted()
    local list={}
    local any=false
    for _,r in ipairs(s.rows) do if h.watch[r.id] then any=true end end
    for _,r in ipairs(s.rows) do
        if filter==1 or filter==2 and r.human or filter==3 and not r.human
            or filter==4 and (h.watch[r.id] or not any and r.id==me) then table.insert(list,r) end
    end
    table.sort(list,function(a,b)
        if h.pin and (a.id==me or b.id==me) and a.id~=b.id then return a.id==me end
        local av,bv=a[sortKey],b[sortKey]
        if av==bv then return a.id<b.id end
        if av==nil then return false elseif bv==nil then return true end
        if reverse then return av<bv end
        return av>bv
    end)
    return list
end
local function rank(r,k)
    if not r[k] then return nil end
    local place=1
    for _,other in ipairs(s.rows) do if other[k] and other[k]>r[k] then place=place+1 end end
    return place
end
local colors={"255,215,95,255","207,224,242,255","221,156,98,255"}
local function medal(r,k)
    local color=colors[rank(r,k)]
    return color and "[COLOR:"..color.."]"..num(r[k]).."[ENDCOLOR]" or num(r[k])
end
local function tint(i)
    local angle=i*2.399963
    local function channel(shift) return .65+.33*math.cos(angle+shift) end
    return UI.GetColorValue(channel(0),channel(2.094),channel(4.189),1)
end
local firstTurn
local function chart(list,first,count)
    local n=0
    local peak=1
    for i=first,math.min(first+count-1,#list) do
        for t=firstTurn,s.turn do
            local snap=h.turns[t]
            local v=snap and snap[list[i].id]
            if v and v[metric] then peak=math.max(peak,v[metric]) end
        end
    end
    C.Peak:SetText(num(peak))
    C.Start:SetText("Ход "..firstTurn)
    C.Finish:SetText("Ход "..s.turn)
    -- At most one sample per pixel column. Break a line on missing observations.
    local stride=math.max(1,math.ceil((s.turn-firstTurn)/880))
    for i=first,math.min(first+count-1,#list) do
        local x,y
        local id=list[i].id
        for t=firstTurn,s.turn do
            local snap=h.turns[t]
            local v=snap and snap[id] and snap[id][metric]
            if not v then x,y=nil,nil
            elseif (s.turn-t)%stride==0 or t==firstTurn then
                local nx=83+math.floor(880*(t-firstTurn)/math.max(1,s.turn-firstTurn))
                local ny=209-math.floor(190*v/peak)
                if x then
                    n=n+1
                    local inst=segments[n] or build("BBC_WLine",C.Chart)
                    segments[n]=inst
                    inst.Segment:SetHide(false)
                    inst.Segment:SetStartVal(x,y)
                    inst.Segment:SetEndVal(nx,ny)
                    inst.Segment:SetColor(tint(id))
                end
                x,y=nx,ny
            end
        end
    end
    for i=n+1,#segments do segments[i].Segment:SetHide(true) end
    C.Pending:SetHide(n>0)
end

local function row(index,widths,values,tip,r,keys)
    local inst=rows[index] or build("BBC_WRow",C.Table)
    rows[index]=inst
    inst.cells=inst.cells or {}
    inst.Line:SetHide(false)
    for i,w in ipairs(widths) do
        local cell=inst.cells[i] or build("BBC_WCell",inst.Line)
        inst.cells[i]=cell
        cell.Cell:SetHide(false)
        cell.Cell:SetSizeX(w)
        cell.Text:SetTruncateWidth(w-6)
        cell.Text:SetText(tostring(values[i] or "—"))
        cell.Cell:SetToolTipString(tip or "")
        cell.Key:SetHide(not (r and i==1 and tab==3))
        if r and i==1 and tab==3 then cell.Key:SetColor(tint(r.id)) end
        local k=keys and keys[i]
        click(cell.Cell,function()
            if r then selected(r.id)
            elseif k then
                reverse=sortKey==k and not reverse or false
                sortKey=k
                page=1
            end
            render()
        end)
        cell.Cell:RegisterCallback(Mouse.eRClick,function() if r then watch(r) end end)
    end
    for i=#widths+1,#inst.cells do inst.cells[i].Cell:SetHide(true) end
    inst.Line:CalculateSize()
end

local function religion(id)
    return id and id>0 and Game.GetReligion():GetName(id) or "—"
end
local function victory(r,k)
    if k=="TECHNOLOGY" then
        local done={}
        for i,label in ipairs({"Спутник","Луна","Марс","Экспедиция"}) do
            table.insert(done,(r.projects[i] and "+ " or "− ")..label)
        end
        return {r[7],num(r[1]),r.distance.."/"..r.goal,r.speed,r.eta and "≈ "..r.eta.." х." or "—"},table.concat(done,"   ")
    elseif k=="CULTURE" then
        return {r[13],r.need,r.need and num(100*r[13]/r.need).."%",r[14],r.blocker},
            r.need and "Максимум внутренних туристов у соперника • "..r.blocker or "Порог неизвестен до встречи с остальными державами"
    elseif k=="CONQUEST" then
        local holdings={}
        for _,p in ipairs(s.rows) do if r.captured[p.id] then table.insert(holdings,p.name) end end
        return {r.own and "Да" or (r.id==me and "Нет" or "—"),r[16],r.left or "—",r[4],#r.wars},
            "Видимые чужие столицы • "..table.concat(holdings,", ")..(r.id==me and "[NEWLINE]Остались среди известных • "..table.concat(r.missing,", ") or "")
    elseif k=="RELIGIOUS" then
        local converted,targets={},{}
        if r.religion>0 then
            for _,p in ipairs(s.rows) do
                if p.majority==r.religion then table.insert(converted,p.name)
                else
                    local n=p.cities[r.religion] or 0
                    table.insert(targets,p.name.." ("..n.." видимых)")
                end
            end
        end
        return {religion(r.religion),r.religion>0 and r.converted.."/"..#s.rows or "—",r[15],num(r[3]),religion(r.majority)},
            "Обращены • "..table.concat(converted,", ").."[NEWLINE]Остальные • "..table.concat(targets,", ").."[NEWLINE]Учитываются знакомые державы."
    elseif k=="DIPLOMATIC" then
        return {r[9],s.dipGoal,math.max(0,s.dipGoal-r[9]),change(M.delta(h,r,9,s.turn,s.turn-firstTurn)),r[8]},(r.dipTip or "").."[NEWLINE]"..table.concat(s.congress,"[NEWLINE]")
    else
        return {r[6],rank(r,6),r[17],r[18],r[19]},table.concat(r.details,"[NEWLINE]")
    end
end
local headings={
    TECHNOLOGY={"Технологии","Наука/ход","Световые годы","Скорость","До цели"},
    CULTURE={"Иностранные","Нужно","Прогресс","Внутренние","Соперник"},
    CONQUEST={"Своя столица","Захвачено","Осталось","Армия","Войны"},
    RELIGIOUS={"Основана","Державы","Города","Вера/ход","Преобладает"},
    DIPLOMATIC={"Очки","Цель","Осталось","Изменение","Сюзеренитеты"},
    SCORE={"Счёт","Место","Великие • очки","Чудеса • очки","Эпохи • очки"}}

local function layout()
    local w,labels,keys={202},{"Держава"},{[1]="name"}
    local function col(width,label,key)
        table.insert(w,width)
        table.insert(labels,label)
        keys[#w]=key
    end
    if tab==1 then
        for _,k in ipairs(s.enabled) do col(130,names[k],measures[k]) end
    elseif tab==2 or tab==7 then
        local first=math.min(#M.metrics-6,math.floor((metric-1)/7)*7+1)
        for i=first,math.min(first+6,#M.metrics) do col(112,M.metrics[i],i) end
    elseif tab==3 then
        col(201,"В начале") col(198,"Сейчас",metric) col(197,"Изменение") col(186,"Место")
    elseif tab==4 then
        col(114,"Мощь",4) col(112,"10 х.") col(112,"25 х.") col(117,"За период") col(115,"К нашей") col(214,"Войны")
    elseif tab==5 then
        col(106,"Культура",2) col(101,"Туризм",5) col(105,"К нам","from") col(105,"Границы")
        col(105,"Путь") col(104,"Эффект") col(158,"След. турист")
    elseif tab==6 and kind then
        for _,label in ipairs(headings[kind]) do col(156,label) end
    end
    return w,labels,keys
end
local function values(r,keys)
    local label=(h.watch[r.id] and "★ " or "")..(r==member() and "› " or "")..r.name
    local v={r.id==me and "[COLOR_Yellow]"..label.."[ENDCOLOR]" or label}
    local tip=r.name.." • Команда "..(r.team+1)
    if tab==1 then
        local summary={TECHNOLOGY=r[7].." / "..num(r[1]),CULTURE=num(r[5]).." / "..num(r[2]),
            CONQUEST=(r.own and "[ICON_Capital]" or "")..r[16].." / "..num(r[4]),RELIGIOUS=r[15].." / "..num(r[3]),
            DIPLOMATIC=r[9].." / "..s.dipGoal,SCORE=r[6].." / №"..rank(r,6)}
        for _,k in ipairs(s.enabled) do table.insert(v,summary[k]) end
        tip=tip.."[NEWLINE]Технологии / наука • туризм / культура • столицы / мощь • города / вера • очки / цель • счёт / место"
    elseif tab==2 or tab==7 then
        for i=2,#keys do v[i]=medal(r,keys[i]) end
        tip=tip.."[NEWLINE]"..M.metrics[metric].." • "..num(r[metric]).." • место "..(rank(r,metric) or "—")
    elseif tab==3 then
        local d,old=M.delta(h,r,metric,s.turn,s.turn-firstTurn)
        v[2],v[3],v[4],v[5]=num(old),num(r[metric]),change(d),rank(r,metric)
    elseif tab==4 then
        local d,old=M.delta(h,r,4,s.turn,s.turn-firstTurn)
        v[2],v[3],v[4]=medal(r,4),change(M.delta(h,r,4,s.turn,10)),change(M.delta(h,r,4,s.turn,25))
        v[5]=old and old>0 and change(100*d/old).."%"
        v[6]=s.by[me][4]>0 and num(r[4]/s.by[me][4]).."×"
        v[7]=#r.wars>0 and table.concat(r.wars,", ") or "—"
        tip=tip.." • место "..rank(r,4).."[NEWLINE]Войны • "..v[7]
    elseif tab==5 then
        v[2],v[3],v[4]=num(r[2]),num(r[5]),r.from
        if r.id~=me then
            v[5],v[6]=r.border and "Да" or "Нет",r.trading and "Да" or "Нет"
            v[7],v[8]=r.mod and change(r.mod).."%",r.next and "≈ "..r.next.." х."
            tip=tip.."[NEWLINE]"..(r.tip or "")..(not r.border and "[NEWLINE]Запросить открытые границы" or "")
                ..(not r.trading and "[NEWLINE]Проверить торговый путь" or "")
                ..(r.over and "[NEWLINE]Мы доминируем" or "")..(r.under and "[NEWLINE]Доминирует над нами" or "")
        end
        tip=tip.."[NEWLINE]Иностранные "..r[13].." • внутренние "..r[14].." • нужно "..num(r.need)
    elseif tab==6 and kind then
        local fields,info=victory(r,kind)
        if r.progress[kind] and r.progress[kind]>=0 and r.progress[kind]<=1 then
            tip=tip.." • игровой прогресс команды "..num(100*r.progress[kind]).."%"
        end
        for i=1,5 do v[i+1]=fields[i] end
        tip=tip.."[NEWLINE]"..(info or "")
        if kind=="RELIGIOUS" and #r.faithCities>0 then tip=tip.."[NEWLINE]Наша вера • "..table.concat(r.faithCities,", ").." • см. Шпионаж" end
    end
    return v,tip
end
local function setKind()
    kind=s.enabled[h.kind or 1] or s.enabled[1]
    if tab==6 and kind then
        sortKey=kind=="CULTURE" and s.complete and "cultureProgress" or kind=="RELIGIOUS" and "religionProgress" or measures[kind]
    end
end
local function choose(t)
    tab,page,filter,reverse=t,1,t==7 and 4 or 1,false
    sortKey=t==4 and 4 or t==5 and 5 or metric
    setKind()
    render()
end
render=function()
    if not shown or active()~=me then return end
    firstTurn=period==5 and h.first or math.max(h.first,s.turn-periods[period])
    local list=sorted()
    local count=tab==3 and 6 or 17
    local pages=math.max(1,math.ceil(#list/count))
    page=math.min(page,pages)
    local first=(page-1)*count+1
    C.Chart:SetHide(tab~=3)
    if tab==3 then chart(list,first,count) end
    C.Table:SetOffsetVal(16,tab==3 and 380 or 128)
    local w,labels,keys=layout()
    row(1,w,labels,"ЛКМ на показателе • сортировка",nil,keys)
    for i=1,17 do
        local r=list[first+i-1]
        if r and i<=count then
            local v,tip=values(r,keys)
            row(i+1,w,v,tip,r)
        elseif rows[i+1] then rows[i+1].Line:SetHide(true) end
    end
    C.Table:CalculateSize()
    C.Empty:SetHide(#list>0)
    for i,title in ipairs(tabs) do C["Tab"..i.."Text"]:SetText(tab==i and "[COLOR_Yellow]"..title.."[ENDCOLOR]" or title) end
    C.Page:SetText(page.." / "..pages)
    C.Prev:SetDisabled(page==1)
    C.Next:SetDisabled(page==pages)
    C.FilterText:SetText(filters[filter])
    C.Metric:SetHide(tab==1 or tab==4 or tab==5)
    C.MetricText:SetText(tab==6 and (names[kind] or "Нет побед") or M.metrics[metric])
    C.Period:SetHide(tab~=3 and tab~=4 and tab~=6)
    C.PeriodText:SetText(period==5 and "Весь сеанс" or periods[period].." х.")
    C.PickText:SetText(member().name)
    C.WatchText:SetText(h.watch[member().id] and "★ Убрать" or "☆ В список")
    C.PinText:SetText(h.pin and "Мы сверху" or "По порядку")
    C.NotifyText:SetText(h.alerts and "Сигналы вкл." or "Сигналы выкл.")
    local text="Ход "..s.turn.." • известных "..#s.rows.." • наблюдения с хода "..h.first
    if tab==4 then
        local total,allies,high,low=0,0,nil,nil
        local dip=Players[me]:GetDiplomacy()
        for _,r in ipairs(s.rows) do
            if h.watch[r.id] then total=total+r[4] end
            if r.id==me or dip:GetAllianceType(r.id)==GameInfo.Alliances["ALLIANCE_MILITARY"].Index then allies=allies+r[4] end
            local d=M.delta(h,r,4,s.turn,s.turn-firstTurn)
            if d and d>0 and (not high or d>high.d) then high={d=d,name=r.name} end
            if d and d<0 and (not low or d<low.d) then low={d=d,name=r.name} end
        end
        text="★ "..num(total).." • мы с воен. союзниками "..num(allies)..(high and " • "..high.name.." "..change(high.d) or "")
            ..(low and " • "..low.name.." "..change(low.d) or "")
    elseif tab==5 then
        local r=s.by[me]
        text="Туристы "..r[13].."/"..num(r.need).." • основной соперник "..(r.need and r.blocker or "—")
    elseif tab==6 and kind=="RELIGIOUS" and not s.complete then text="Обращение показано среди знакомых держав"
    elseif tab==3 then text=M.metrics[metric].." • график по странам на текущей странице" end
    C.Culture:SetHide(not ExposedMembers.BBC_OpenCulture)
    C.Summary:SetText(text)
    C.Summary:SetToolTipString(text.."[NEWLINE]"..(h.last or ""))
    C.Hint:SetText(hints[tab])
    C.Hint:SetToolTipString(hints[tab])
    for i,key in pairs({[3]="BBC_OpenLogistics",[4]="BBC_OpenMilitary"}) do
        C["Jump"..i]:SetDisabled(not ExposedMembers[key])
    end
    C.Jump6:SetDisabled(member().id==me)
end

close=function()
    C.Window:SetHide(true)
    shown,s=false,nil
end
local function reset()
    close()
    me,h,dirty,ttl=nil,nil,nil,nil
    C.Alert:SetHide(true)
end
refresh=function()
    local id=active()
    if not id then reset() return end
    if me~=id then reset() me=id end
    h=preference(id)
    local state=M.read(id,shown)
    if not state.by[id] then reset() return end
    -- Do not carry statistics across an earlier save or a changed anonymity mode.
    local anon=M.anon()
    if h.latest and (h.latest>state.turn or h.anon~=anon) then h=M.new() histories[id]=h end
    h.latest,h.anon=state.turn,anon
    local news=M.capture(state,h)
    if news~="" then
        h.last=news
        C.News:SetText(news)
        C.Alert:SetToolTipString(news)
        C.Alert:SetHide(false)
        ttl=12
    end
    if shown then
        local previous=s and member() and member().id or id
        s=state
        pick=1
        selected(s.by[previous] and previous or id)
        if not kind then setKind() end
        render()
    end
end
open=function()
    if shown then close() return end
    local id=active()
    if not id then return end
    reset()
    me=id
    tab,page,filter,metric,period,sortKey,reverse,kind=1,1,1,1,2,6,false,nil
    shown=true
    refresh()
    C.Window:SetHide(not shown)
end
click(C.Launch,open)
click(C.Alert,function()
    C.Alert:SetHide(true)
    if not shown then open() end
    if shown then choose(6) end
end)
click(C.Close,close)
click(C.Culture,function()
    if ExposedMembers.BBC_OpenCulture then close() ExposedMembers.BBC_OpenCulture() end
end)
click(C.Update,refresh)
click(C.Native,function() close() LuaEvents.PartialScreenHooks_OpenWorldRankings() end)
click(C.Next,function() page=page+1 render() end)
click(C.Prev,function() page=math.max(1,page-1) render() end)
click(C.Watch,function() watch(member()) end)
click(C.Pin,function() h.pin=not h.pin page=1 render() end)
click(C.Notify,function()
    h.alerts=not h.alerts
    if not h.alerts then C.Alert:SetHide(true) end
    render()
end)
for i=1,#tabs do click(C["Tab"..i],function() choose(i) end) end
local function picker(control,fn)
    control:SetToolTipString("ЛКМ вперёд • ПКМ назад")
    local function step(d) fn(d) page=1 render() end
    click(control,function() step(1) end)
    control:RegisterCallback(Mouse.eRClick,function() step(-1) end)
end
picker(C.Filter,function(d) filter=cycle(filter,d,#filters) end)
picker(C.Metric,function(d)
    if tab==6 then h.kind=cycle(h.kind or 1,d,#s.enabled) setKind()
    else metric=cycle(metric,d,#M.metrics) sortKey=metric end
    reverse=false
end)
picker(C.Pick,function(d) pick=cycle(pick,d,#s.rows) end)
picker(C.Period,function(d) period=cycle(period,d,#periods) end)
for i,key in pairs({[3]="BBC_OpenLogistics",[4]="BBC_OpenMilitary"}) do
    click(C["Jump"..i],function()
        local fn=ExposedMembers[key]
        if fn and active()==me then close() fn() end
    end)
end
click(C.Jump5,function() close() LuaEvents.PartialScreenHooks_OpenEspionage() end)
click(C.Jump6,function()
    local id=member().id
    if active()==me and id~=me then close() LuaEvents.DiplomacyRibbon_OpenDiplomacyActionView(id) end
end)
click(C.Jump7,function() metric,period=1,2 h.kind=1 selected(me) choose(tab) end)

-- Keep a fallback launcher if a replacement HUD does not expose the native header.
local function mount()
    local header=ContextPtr:LookUpControl("/InGame/WorldRankings/TabHeader")
    if header then
        C.Launch:ChangeParent(header)
        C.Launch:SetOffsetVal(-120,16)
        click(C.Launch,function() LuaEvents.PartialScreenHooks_CloseWorldRankings() open() end)
    end
    dirty=.5
end
local function begin() reset() dirty=.6 end
local subscriptions={{Events.LoadGameViewStateDone,mount},{Events.LocalPlayerTurnBegin,begin},{Events.LocalPlayerTurnEnd,reset}}
for _,e in ipairs(subscriptions) do e[1].Add(e[2]) end
ContextPtr:SetUpdate(function(dt)
    if me and me~=Game.GetLocalPlayer() then reset() end
    if dirty then dirty=dirty-dt if dirty<=0 then dirty=nil refresh() end end
    if ttl then ttl=ttl-dt if ttl<=0 then ttl=nil C.Alert:SetHide(true) end end
end)
ContextPtr:SetInputHandler(function(e)
    if shown and e:GetMessageType()==KeyEvents.KeyUp and e:GetKey()==Keys.VK_ESCAPE then close() return true end
    return false
end,true)
-- BBC 2.14 opens this report only if its own compatibility criteria passed.
local function fromPeople()
    if not shown then open() end
    if shown then metric=20 choose(1) end
end
ExposedMembers.BBC_PeopleRank=fromPeople
-- BBC 2.15. Open the tourism comparison from the collection.
local function fromCulture(id)
    if not shown then open() end
    if not shown then return end
    metric=5
    choose(5)
end
ExposedMembers.BBC_WorkWorld=fromCulture
ContextPtr:SetShutdown(function()
    if ExposedMembers.BBC_WorkWorld==fromCulture then ExposedMembers.BBC_WorkWorld=nil end
    if ExposedMembers.BBC_PeopleRank==fromPeople then ExposedMembers.BBC_PeopleRank=nil end
    if ExposedMembers.BBC_WorldUI==api then ExposedMembers.BBC_WorldUI=nil end
    for _,e in ipairs(subscriptions) do e[1].Remove(e[2]) end
    reset()
end)
print("BBC 2.12 world analytics ready")
