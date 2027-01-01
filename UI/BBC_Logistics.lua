-- BBC 2.10. Local UI only. Do not replace CQUI's chooser or issue operations.
include("BBC_LogisticsModel")
local M,C=BBCLogistics,Controls
local lens=UILens.CreateLensLayerHash("TradeRoutes")
local palette={{.15,.88,.36},{1,.82,.16},{.2,.65,1},{.8,.4,1},{1,.18,.12}}
local layers={"Зелёный • внутри","Жёлтый • за рубеж","Синий • к нам","Фиолетовый • в ГГ","Красный • риск"}
local kinds={"Внутренний","Исходящий","Входящий","ГГ"}
local filters={"Все пути","Внутренние","Исходящие","Входящие","С ГГ","С риском","Морские","Сухопутные","Узкие места","Транзит"}
local states={"Все ГГ","С заданием","Без путей","Мой сюзеренитет","Доступен путь","Бонус торговли"}
local orders={"Золото","Производство","Пища","Наука","Культура","Вера","Срок ↑","По имени"}
local hints={
    "ЛКМ — показать путь, ПКМ — перейти к городу. Доход указан для нашей стороны. ≈ оценка CQUI, — нет срока.",
    "Доля от золота всех показанных в сводке путей, включая внутренние. Нажмите на партнёра для детализации.",
    "ЛКМ — перейти к риску или узкому месту. Оценка по видимым угрозам. Транзит сам по себе не означает опасность.",
    "ЛКМ — варианты из первого доступного города. ПКМ — действующие пути. Бонус сюзерена в подсказке.",
    "Выберите город отправления. Срок — оценка полного цикла. Проверьте торговца и свободные места в игре."
}
local titles={"Маршруты","Зависимость","Безопасность","Города-государства","Планирование"}
local routeHead={{248,115,78,79,79,79,79,79,130},{"Путь","Тип","Золото","Произв.","Пища","Наука","Культ.","Вера","Срок"}}
local layouts={routeHead,
    {{295,105,145,145,135,141},{"Партнёр","Путей","Из наших","К нам","Всего","Доля"}},
    {{267,129,161,134,115,160},{"Путь","Среда","Угроза","Транзит","Пролив?","Проверка"}},
    {{208,102,100,131,175,250},{"Город-государство","Задание","Путей","Сюзерен","Откуда","Бонус"}},routeHead}
local me,s,tab,page,sort,filter,source,partner,pref,shown,painted,delay,ttl
local prefs,history,pool,heads,results={},{},{},{},{}
local render,open,close,refresh
local function click(b,f) b:RegisterCallback(Mouse.eLClick,f) end
local function num(n) return (string.format("%.1f",n):gsub("%.0$","")) end
local function cycle(n,d,size) return (n-1+d)%math.max(1,size)+1 end
local function active()
    local id=Game.GetLocalPlayer()
    local p=Players[id]
    if p and p:IsMajor() and p:IsTurnActive() then return id end
end
local function init(id)
    prefs[id]=prefs[id] or {color=true,notify=true,layers={true,true,true,true,true}}
    return prefs[id]
end
local function stopMap()
    if painted and UILens.IsLensActive(lens) then
        UILens.ClearLayerHexes(lens)
        UILens.SetActive("Default")
    end
    painted=false
    C.LaunchText:SetText("Логистика")
end
local function draw(routes,focus)
    if active()~=me then return end
    if UILens.IsLensActive(lens) and not painted then
        C.Hint:SetText("Сначала закройте игровой экран выбора торгового пути.")
        return
    end
    local drawn=false
    for _,r in ipairs(routes) do
        if focus or pref.layers[r.kind] then
            -- Never join visible fragments through unknown land or through portals.
            local rgb=palette[r.risk and pref.layers[5] and 5 or r.kind]
            local tint=pref.color and UI.GetColorValue(rgb[1],rgb[2],rgb[3],1) or UI.GetColorValue(1,1,1,1)
            local segment={}
            local function flush()
                if #segment>1 then
                    if not drawn then
                        UILens.SetActive(lens)
                        UILens.ClearLayerHexes(lens)
                        drawn=true
                    end
                    UILens.SetLayerHexesPath(lens,me,segment,{},tint)
                end
                segment={}
            end
            local function point(idx)
                local p=Map.GetPlotByIndex(idx)
                if p and s.vis:IsRevealed(p:GetX(),p:GetY()) then table.insert(segment,idx)
                else flush() end
            end
            for i,idx in ipairs(r.path) do
                if (r.outs[i] or -1)>=0 then point(r.outs[i]) end
                point(idx)
                if (r.ins[i] or -1)>=0 then point(r.ins[i]) flush() end
            end
            flush()
        end
    end
    if not drawn then C.Hint:SetText("Нет открытых участков для показа. Проверьте переключатели внизу.") return end
    if focus then
        local p=Map.GetPlotByIndex(focus)
        if p and s.vis:IsRevealed(p:GetX(),p:GetY()) then UI.LookAtPlot(p:GetX(),p:GetY()) end
    end
    shown,painted=false,true
    C.Window:SetHide(true)
    C.LaunchText:SetText("Скрыть пути")
end
local function build(name,parent)
    local inst={}
    ContextPtr:BuildInstanceForControl(name,inst,parent)
    return inst
end
local function cells(parent,cache,values,tip,left,right)
    for i,w in ipairs(layouts[tab][1]) do
        local a=cache[i] or build("BBC_LogCell",parent)
        cache[i]=a
        a.Cell:SetHide(false)
        a.Cell:SetSizeX(w)
        a.Text:SetTruncateWidth(w-9)
        a.Text:SetText(tostring(values[i] or "—"))
        a.Cell:SetToolTipString(tip or "")
        click(a.Cell,left or function() end)
        a.Cell:RegisterCallback(Mouse.eRClick,right or function() end)
    end
    for i=#layouts[tab][1]+1,#cache do cache[i].Cell:SetHide(true) end
    parent:CalculateSize()
end
local function go(t,id,origin)
    tab,page,filter,partner=t,1,1,id
    source=origin or source
    C.Search:SetText("")
    render()
end
local function bonusText(r)
    if not r.bonus then return "" end
    local text=Locale.ToLower(r.bonus)
    return (text:find("торгов",1,true) or text:find("trade",1,true) or text:find("торгів",1,true)) and "Торговля" or "Подробнее"
end
local function match(r)
    if tab==2 then return true end
    if tab==4 then
        return filter==1 or filter==2 and r.quest or filter==3 and r.n==0 or filter==4 and r.mine
            or filter==5 and r.source or filter==6 and bonusText(r)=="Торговля"
    end
    if partner and r.partner~=partner then return false end
    return filter==1 or filter==2 and r.kind==1 or filter==3 and r.a==me and r.c~=me
        or filter==4 and r.incoming or filter==5 and r.minor or filter==6 and r.risk
        or filter==7 and r.sea or filter==8 and not r.sea and not r.unknown
        or filter==9 and r.narrow or filter==10 and r.transit
end
local function before(a,b)
    if tab==4 then
        if (not not a.quest)~=(not not b.quest) then return not not a.quest end
    elseif tab==2 or sort<=6 then
        local k=tab==2 and 1 or sort
        if a[k]~=b[k] then return a[k]>b[k] end
    elseif sort==7 and a.turns~=b.turns then return (a.turns or math.huge)<(b.turns or math.huge) end
    if a.label~=b.label then return a.label<b.label end
    return (a.key or a.id)<(b.key or b.id)
end
local function row(i,r)
    local inst=pool[i] or build("BBC_LogRow",C.Rows)
    pool[i]=inst
    inst.cells=inst.cells or {}
    inst.Line:SetHide(false)
    local values,tip,left,right
    if tab==2 then
        values={r.label,r.n,num(r.out),num(r.inc),num(r[1]),num(r.share).."%"}
        tip=r.label.." • золото за ход по текущим маршрутам. Соглашения и доходы зданий не включены."
        left=function() go(1,r.id) end
    elseif tab==4 then
        local city=r.source and s.cities[r.source]
        values={r.label,r.quest and "Да" or "—",r.n,r.mine and "Мы" or "—",city and Locale.Lookup(city:GetName()),bonusText(r)}
        tip=r.label.."[NEWLINE]"..(r.bonus or "Описание бонуса недоступно")
        left=function() if r.source then go(5,r.id,r.source) else go(1,r.id) end end
        right=function() go(1,r.id) end
    else
        local kind=kinds[r.kind]
        local medium=r.sea and "С морем" or r.unknown and "?" or "Суша"
        local turns=r.turns and (r.estimate and "≈" or "")..r.turns or "—"
        local title=r.risk and "[COLOR_Red]! "..r.label.."[ENDCOLOR]" or r.label
        if tab==3 then
            values={title,medium,r.why,r.via,r.narrow and "Да" or "—",r.unknown and "Часть скрыта" or "Открытый путь"}
        else
            values={title,kind,num(r[1]),num(r[2]),num(r[3]),num(r[4]),num(r[5]),num(r[6]),turns}
        end
        tip=r.label.." • "..r.country.." • "..medium.."[NEWLINE]"..(r.why or "Видимых угроз не обнаружено")
            ..(r.via and " • транзит через "..r.via or "")..(r.narrow and " • суша с двух сторон" or "")
            ..(r.unknown and " • часть пути неизвестна" or "")
        local focus=r.risk or r.narrow or r.transit or r.path[#r.path]
        left=function() draw({r},focus) end
        right=function() draw({r},r.path[#r.path]) end
    end
    cells(inst.Line,inst.cells,values,tip,left,right)
end
render=function()
    if not shown or not s or me~=active() then return end
    local list=tab==2 and s.partners or tab==4 and s.states or tab==5 and M.plan(s,source) or s.rows
    local query=Locale.ToLower(C.Search:GetText() or "")
    results={}
    for _,r in ipairs(list) do
        if match(r) and Locale.ToLower(r.label.." "..(r.country or "").." "..(r.bonus or "")):find(query,1,true) then
            table.insert(results,r)
        end
    end
    table.sort(results,before)
    local pages=math.max(1,math.ceil(#results/9))
    page=math.min(pages,page)
    for i,title in ipairs(titles) do
        C["Tab"..i.."Text"]:SetText(tab==i and "[COLOR_Yellow]"..title.."[ENDCOLOR]" or title)
    end
    cells(C.Head,heads,layouts[tab][2])
    for i=1,9 do
        local r=results[(page-1)*9+i]
        if r then row(i,r) elseif pool[i] then pool[i].Line:SetHide(true) end
    end
    C.Rows:CalculateSize()
    C.Empty:SetHide(#results>0)
    C.Page:SetText(page.." / "..pages)
    C.Prev:SetDisabled(page==1)
    C.Next:SetDisabled(page==pages)
    C.Filter:SetHide(tab==2)
    C.FilterText:SetText((tab==4 and states or filters)[filter])
    C.Origin:SetHide(tab~=5)
    C.OriginText:SetText(s.cities[source] and Locale.Lookup(s.cities[source]:GetName()) or "Нет городов")
    C.Sort:SetHide(tab==2 or tab==4)
    C.SortText:SetText(orders[sort])
    C.Draw:SetHide(tab==2 or tab==4)
    C.Draw:SetDisabled(#results==0)
    C.ColorsText:SetText(pref.color and "Цвета вкл." or "Цвета выкл.")
    C.NotifyText:SetText(pref.notify and "Сводка включена" or "Сводка отключена")
    local count=0
    for _ in pairs(s.idle) do count=count+1 end
    C.IdleText:SetText("Свободно • "..count)
    C.Idle:SetDisabled(count==0)
    C.Summary:SetText("Путей "..#s.rows.."    Доход "..num(s.total).." [ICON_Gold]/ход    Найдено "..#results
        ..(partner and "    "..Locale.Lookup(PlayerConfigurations[partner]:GetCivilizationShortDescription()) or ""))
    C.Hint:SetText(hints[tab])
    C.Hint:SetToolTipString(hints[tab])
    for i,label in ipairs(layers) do
        C["Layer"..i.."Text"]:SetText((pref.layers[i] and "+ " or "− ")..label)
    end
end

close=function()
    stopMap()
    shown,s,results=false,nil,{}
    C.Window:SetHide(true)
    C.Search:SetText("")
end
refresh=function()
    if not shown or active()~=me then close() return end
    s=M.read(me,true)
    source=math.min(source,math.max(1,#s.cities))
    render()
end
open=function()
    close()
    me=active()
    if not me then return end
    pref=init(me)
    shown,tab,filter,source,page,sort,partner=true,1,1,1,1,1,nil
    C.Alert:SetHide(true)
    refresh()
    C.Window:SetHide(false)
end
click(C.Launch,function() if shown or painted then close() else open() end end)
click(C.Close,close)
click(C.Alert,open)
click(C.Refresh,refresh)
click(C.Draw,function() draw(results) end)
for i=1,5 do
    local button=C["Layer"..i]
    button:SetToolTipString(i==5 and "Красная подсветка рисков на карте" or "Показывать группу при общем показе на карте")
    click(button,function() pref.layers[i]=not pref.layers[i] render() end)
end
click(C.Reset,function() sort=1 go(tab) end)
click(C.Prev,function() page=math.max(1,page-1) render() end)
click(C.Next,function() page=page+1 render() end)
click(C.Colors,function() pref.color=not pref.color render() end)
click(C.Notify,function() pref.notify=not pref.notify render() end)
click(C.Idle,function()
    if active()~=me then return end
    local units=Players[me]:GetUnits()
    for id in pairs(s.idle) do
        local u=units:FindID(id)
        if u then close() UI.SelectUnit(u) UI.LookAtPlot(u:GetX(),u:GetY()) return end
    end
end)
for i=1,#titles do click(C["Tab"..i],function() go(i) end) end
local function picker(b,fn)
    b:SetToolTipString("ЛКМ — следующий вариант, ПКМ — предыдущий")
    local function step(delta) fn(delta) page=1 render() end
    click(b,function() step(1) end)
    b:RegisterCallback(Mouse.eRClick,function() step(-1) end)
end
picker(C.Sort,function(d) sort=cycle(sort,d,#orders) end)
picker(C.Filter,function(d) filter=cycle(filter,d,tab==4 and #states or #filters) end)
picker(C.Origin,function(d) source=cycle(source,d,#s.cities) end)
C.Search:RegisterStringChangedCallback(function() page=1 render() end)

-- Store only the comparison fields across turns, never engine city objects.
local function snapshot(announce)
    local id=active()
    if not id then return end
    me=id
    local now=M.read(id,false)
    local text=M.alerts(history[id],now)
    history[id]={idle=now.idle,busy=now.busy,total=now.total,opportunities=now.opportunities}
    if announce and text~="" and init(id).notify then
        C.News:SetText(text)
        C.Alert:SetToolTipString(text)
        C.Alert:SetHide(false)
        ttl=12
    end
end
local function reset()
    close()
    C.Alert:SetHide(true)
    me,ttl,delay=nil,nil,nil
end
local function begin()
    reset()
    delay=0.8
end
local function finish()
    reset()
end
local function changed()
    if painted then close() end
    delay=0.65
end
local function yieldLens()
    -- The chooser has already claimed the layer. Do not clear its drawing.
    painted=false
    close()
end
local subscriptions={{Events.LoadGameViewStateDone,begin},{Events.LocalPlayerTurnBegin,begin},
    {Events.LocalPlayerTurnEnd,finish},{Events.TradeRouteActivityChanged,changed},
    {Events.QuestChanged,changed},{LuaEvents.TradeRouteChooser_Open,yieldLens},
    {Events.InterfaceModeChanged,function() if painted then close() end end}}
for _,e in ipairs(subscriptions) do e[1].Add(e[2]) end
ContextPtr:SetUpdate(function(dt)
    if me and me~=Game.GetLocalPlayer() then reset() end
    if delay then
        delay=delay-dt
        if delay<=0 then delay=nil snapshot(true) if shown then refresh() end end
    end
    if ttl then ttl=ttl-dt if ttl<=0 then ttl=nil C.Alert:SetHide(true) end end
end)
ContextPtr:SetInputHandler(function(e)
    if (shown or painted) and e:GetMessageType()==KeyEvents.KeyUp and e:GetKey()==Keys.VK_ESCAPE then close() return true end
    return false
end,true)
-- BBC 2.11 opens this view without simulating a click or toggling it closed.
local function fromRelations()
    if not shown then open() end
end
ExposedMembers.BBC_OpenLogistics=fromRelations
ContextPtr:SetShutdown(function()
    if ExposedMembers.BBC_OpenLogistics==fromRelations then ExposedMembers.BBC_OpenLogistics=nil end
    for _,e in ipairs(subscriptions) do e[1].Remove(e[2]) end
    reset()
end)
print("BBC 2.10 logistics ready")
