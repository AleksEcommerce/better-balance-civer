-- BBC 2.13. Local report, independent of ReportsList and its Workshop loaders.
include("BBC_GovernorModel")
include("BBC_GovernorEffects")
local M,C=BBCGovernors,Controls
local num,sign=M.fmt,M.signed
local titles={"Обзор","Эффекты","Амани","Мокша","Сравнение","Повышения","Лояльность"}
local hints={
    "Выберите губернатора. В подсказке его специализация и изученные повышения.",
    "Приблизительные эффекты без гарантии суммирования с политиками. Подробности при наведении.",
    "Послы с учётом повышений Амани. До цели — обычные отправки без удвоения от политик.",
    "Показаны видимые иностранные города в базовом радиусе. Это не гарантия обращения.",
    "Потери включают замену. Окупаемость после переезда. Прочерк — нет расчёта или прироста.",
    "ЛКМ на повышении — оценка в выбранном городе. Титул расходуется только в штатной панели.",
    "Прогноз по текущему темпу. Влияние губернатора учитывает только базовую лояльность."}
local heads={
    {"Губернатор","Должность","Город","Повышения","Состояние","Переезд"},
    {"Город","Насел.","Наука","Культура","Произв.","Золото","Вера","Эффект ≈"},
    {"ГГ","Послы","Лидер","Без неё","С ней","До цели","Экономия","Итог"},
    {"Город","Вера","Давление","Районы","Св. место","Апостол","Рядом","Иная вера"},
    {"Назначение","Прирост","Потеря","Разница","Простой","Окупится","Замена"},
    {"Повышение","Уровень","Статус","Добавит ≈","Лучший город","Максимум ≈"},
    {"Город","Сейчас","За ход","Без губ.","С новым","Восстание","Губернатор"}}
local widths={{184,186,164,119,215,118},{193,85,110,114,106,108,102,168},
    {166,91,92,93,91,94,105,254},{184,92,125,109,118,116,100,142},
    {190,106,108,107,114,140,221},{211,94,167,134,206,174},{191,104,101,110,107,128,245}}
local me,s,g,r,tab,page,pref,all,shown,ticket,waiting,delay,ttl,reason
local settings,previous,pool={},{},{}
local render,open,close,refresh
local function active()
    local id=Game.GetLocalPlayer()
    local p=Players[id]
    if id>=0 and p and p:IsMajor() and p:IsTurnActive() and p:GetGovernors() then return id end
end
local function click(b,f) b:RegisterCallback(Mouse.eLClick,f) end
local function build(name,parent)
    local inst={}
    ContextPtr:BuildInstanceForControl(name,inst,parent)
    return inst
end
local function cycle(n,d,size) return (n-1+d)%math.max(1,size)+1 end
local function strategy() return pref.strategy[g.id] or M.defaults[g.role] or 1 end
local function current(row) return row and s.gov[row.assigned] end
local function targets()
    local list={}
    local function append(t) for _,v in ipairs(t) do table.insert(list,v) end end
    if tab==6 and g.role=="AMBASSADOR" and strategy()==7 then return s.minors end
    if tab~=3 then append(s.cities) end
    if tab==3 or (tab==5 and g and (g.role=="AMBASSADOR" or g.foreign or g.role:find("LOCAL_SOVIETS"))) then append(s.minors) end
    if tab==5 and g and g.foreign then append(s.foreign) end
    return list
end
local function target()
    local list=targets()
    for _,v in ipairs(list) do if v==r then return end end
    r=list[1]
    for _,v in ipairs(list) do if v.key==g.source then r=v end end
end
local function choose(t)
    tab,page,reason=t,1,nil
    if tab==3 then g=s.roles.AMBASSADOR or g
    elseif tab==4 then g=s.roles.CARDINAL or g end
    if g then target() end
    render()
end
local function label(v)
    if type(v)=="number" then return num(v) end
    return v or "—"
end
local function line(n,values,tip,handler,highlight)
    local instance=pool[n] or build("BBC_GRow",C.Rows)
    pool[n]=instance
    instance.cells=instance.cells or {}
    instance.Line:SetHide(false)
    for i,w in ipairs(widths[tab]) do
        local cell=instance.cells[i] or build("BBC_GCell",instance.Line)
        instance.cells[i]=cell
        cell.Cell:SetHide(false)
        cell.Cell:SetSizeX(w)
        cell.Text:SetTruncateWidth(w-8)
        local text=label(values[i])
        if highlight then text="[COLOR_Yellow]"..text.."[ENDCOLOR]" end
        cell.Text:SetText(text)
        cell.Cell:SetToolTipString(tip)
        click(cell.Cell,function()
            if ticket or waiting then return end
            if n==1 then
                local old=pref.order[tab]
                pref.order[tab]=old==i and -i or i
                page=1
                render()
            elseif handler then handler() end
        end)
    end
    for i=#widths[tab]+1,#instance.cells do instance.cells[i].Cell:SetHide(true) end
    instance.Line:CalculateSize()
end

local function promotionGain(a,v,k)
    if not v or a.owned then return end
    local old=M.effect(g,v)
    local nextValue=M.effect(g,v,a.key)
    if nextValue[k] then return nextValue[k]-(old[k] or 0) end
end
local function entries()
    local out={}
    local k=strategy()
    local function push(cells,tip,handler,highlight,values)
        table.insert(out,{cells=cells,tip=tip,handler=handler,highlight=highlight,sort=values or cells,index=#out+1})
    end
    if tab==1 then
        for _,v in ipairs(s.list) do
            local notes={v.title}
            for _,a in ipairs(v.promos) do table.insert(notes,(a.owned and "+ " or "· ")..a.name.." • "..a.desc) end
            push({v.name,v.title,v.city,v.count.."/"..#v.promos,v.status,v.turns},table.concat(notes,"[NEWLINE]"),
                function() g=v r=s.by[v.source] or s.cities[1] reason=nil render() end,v==g)
        end
    elseif tab==6 then
        for _,a in ipairs(g.promos) do
            local state=a.owned and "Изучено" or a.available and "Доступно" or a.base and "При найме" or "Закрыто"
            local delta=promotionGain(a,r,k)
            local best,city
            local candidates=g.role=="AMBASSADOR" and s.minors or s.cities
            for _,v in ipairs(candidates) do
                local x=promotionGain(a,v,k)
                if x and x>0 and (not best or x>best) then best,city=x,v end
            end
            local tip=a.name.." • "..a.desc.."[NEWLINE]"..state.." • "..M.units[k]
            if city then tip=tip.."[NEWLINE]"..city.name.." • "..sign(best) end
            push({a.name,a.level,state,sign(delta),city and city.name,sign(best)},tip,
                function() reason=a.name.." • "..a.desc render() end,a.owned,
                {a.name,a.level,state,delta,city and city.name,best})
        end
    else
        for _,v in ipairs(targets()) do
            local function pick() r=v reason=nil render() end
            local tip=M.describe(g,v,all)
            local old=current(v)
            local name=v.name
            if v.key==g.source then name="★ "..name end
            if tab==2 then
                local effect=M.effect(g,v,nil,all)[k]
                push({name,v.pop,v.science,v.culture,v.prod,v.gold,v.faith,effect},tip,pick,v==r)
            elseif tab==3 then
                local verdict=v.partial and "Неполные данные" or v.loss and "Риск при уходе" or v.mine and "Мы сюзерен" or v.gain and "Получим контроль"
                    or v.deny and "Возможна ничья" or not v.can[g.id] and "Недоступно" or "Нужны послы"
                push({name,v.tokens,v.high,v.base,v.after,v.partial and "—" or v.need,v.partial and "—" or v.without-v.need,verdict},tip,pick,v==r)
            elseif tab==4 then
                push({name,v.faith,v.pressure,v.districts,v.DISTRICT_HOLY_SITE and "Да" or "Нет",v.apostle and "Да" or "Нет",v.near,v.convert},tip,pick,v==r)
            elseif tab==5 then
                local gain,loss,diff,miss,pay=M.compare(s,g,v,k,all)
                if not v.can[g.id] then tip=tip.."[NEWLINE]Назначение сейчас недоступно" end
                local replace=old and old.name or v.kind=="capital" and "Столица" or "—"
                push({name,gain,loss,sign(diff),miss,pay and pay.." х.",replace},tip,pick,v==r,
                    {name,gain,loss,diff,miss,pay,replace})
            elseif tab==7 then
                push({name,v.loyal,sign(v.rate),sign(v.bare),sign(v.bare+g.pressure),v.revolt and v.revolt.." х.",old and old.name},
                    tip,pick,v==r,{name,v.loyal,v.rate,v.bare,v.bare+g.pressure,v.revolt,old and old.name})
            end
        end
    end
    local key=pref.order[tab] or (tab==2 and 8 or tab==5 and 4 or tab==7 and -6 or -1)
    local col=math.abs(key)
    table.sort(out,function(a,b)
        local x,y=a.sort[col],b.sort[col]
        if x==y then return a.index<b.index end
        if x==nil then return false elseif y==nil then return true end
        if type(x)~=type(y) then x,y=tostring(x),tostring(y) end
        if key<0 then return x<y end
        return x>y
    end)
    return out,key
end
local function details()
    if reason then return reason end
    if not r then return g.status end
    if tab==4 then
        local iran=PlayerConfigurations[me]:GetCivilizationTypeName()=="CIVILIZATION_IRAN"
        return "Радиус "..s.range.." • "..table.concat(r.targets,", ")
            ..(iran and s.faith>0 and " • Проверьте «Свой среди чужих» после обращения в нашу веру" or "")
    end
    if tab==3 and r.kind=="minor" then return r.name.." • "..r.goods.." • "..r.bonus end
    if tab==5 then
        return (g.city or "Без города").." → "..r.name.." • "..g.turns.." х. • "..M.units[strategy()].." • простой до вступления в должность"
    end
    if tab==7 then return "Базовая лояльность от назначения • "..sign(g.pressure).." • особые повышения и политики могут изменить результат" end
    return g.name.." • "..g.status.." • "..(g.city or "—").." • "..(r.build or r.name).." • "..M.units[strategy()]
end
render=function()
    if not shown or active()~=me then return end
    for i,title in ipairs(titles) do C["Tab"..i.."Text"]:SetText(tab==i and "[COLOR_Yellow]"..title.."[ENDCOLOR]" or title) end
    C.Tab3:SetDisabled(not s.roles.AMBASSADOR)
    C.Tab4:SetDisabled(not s.roles.CARDINAL)
    C.Summary:SetText("Свободно титулов • "..s.titles.."     Назначено • "..s.assigned.."     Городов • "..#s.cities)
    C.GovernorText:SetText(g.name)
    C.Governor:SetDisabled(tab==3 or tab==4)
    C.StrategyText:SetText(M.strategies[strategy()])
    C.CityText:SetText(r and r.name or "—")
    C.ModeText:SetText(all and "Все повышения" or "Действующие")
    C.Mode:SetDisabled(tab~=2 and tab~=5)
    local list,key=entries()
    C.OrderText:SetText("Сортировка • "..heads[tab][math.abs(key)]..(key<0 and " ↑" or " ↓"))
    line(1,heads[tab],"Нажмите заголовок для смены сортировки")
    local pages=math.max(1,math.ceil(#list/9))
    page=math.min(page,pages)
    for i=1,9 do
        local item=list[(page-1)*9+i]
        if item then line(i+1,item.cells,item.tip,item.handler,item.highlight)
        elseif pool[i+1] then pool[i+1].Line:SetHide(true) end
    end
    C.Rows:CalculateSize()
    C.Empty:SetHide(#list>0)
    C.Page:SetText(page.." / "..pages)
    C.Prev:SetDisabled(page==1)
    C.Next:SetDisabled(page>=pages)
    C.Hint:SetText(hints[tab])
    C.Hint:SetToolTipString(hints[tab])
    local text=details()
    C.Details:SetText((text:gsub("%[NEWLINE%]"," ")))
    C.Details:SetToolTipString(text)
    C.NotifyText:SetText(pref.alert and "Сводка включена" or "Сводка отключена")
    C.ArrivalText:SetText(pref.arrival and "Прибытие вкл." or "Прибытие выкл.")
    C.States:SetDisabled(not ExposedMembers.BBC_OpenCities)
    C.Action1:SetDisabled(not r)
    C.Action5:SetDisabled(not r or not r.can[g.id] or waiting~=nil)
    C.Action5Text:SetText(waiting and "Ожидание" or "Назначить")
end

-- A two-step confirmation. No orders on selection, tab change, or refresh.
local function cancel()
    ticket=nil
    C.Confirm:SetHide(true)
end
local function ask()
    if ticket or waiting or not shown or active()~=me or not r or not r.can[g.id] then return end
    local old=current(r)
    local src=s.by[g.source]
    local lines={g.name.." → "..r.name.." • вступление через "..g.turns.." х."}
    if g.city then table.insert(lines,"Покидает город • "..g.city) end
    if old then table.insert(lines,"Будет снят губернатор • "..old.name) end
    if src and src.kind=="home" then
        table.insert(lines,"Лояльность в исходном городе ≈ "..sign(src.bare).."/ход")
    elseif src and src.loss then
        table.insert(lines,"[COLOR_Red]Возможна потеря сюзеренитета • "..src.name.."[ENDCOLOR]")
        if src.goods~="" then table.insert(lines,"Под риском • "..src.goods) end
    end
    if r.kind=="minor" and g.role=="AMBASSADOR" then
        table.insert(lines,"Влияние после прибытия ≈ "..r.after.." • среди знакомых "..r.high)
    elseif r.kind=="home" then
        table.insert(lines,"Лояльность в новом городе ≈ "..sign(r.bare+g.pressure).."/ход")
    end
    table.insert(lines,"Подтвердить назначение?")
    ticket={me=me,turn=Game.GetCurrentGameTurn(),gov=g.id,owner=r.owner,city=r.id,source=g.source,old=r.assigned}
    C.Question:SetText(table.concat(lines,"[NEWLINE]"))
    C.Confirm:SetHide(false)
end
local function confirm()
    if not ticket or not shown or waiting then return end
    local params=M.request(ticket)
    cancel()
    if not params then refresh() return end
    waiting=3
    render()
    UI.RequestPlayerOperation(me,PlayerOperations.ASSIGN_GOVERNOR,params)
end
close=function()
    cancel()
    C.Window:SetHide(true)
    shown,s,g,r=false,nil,nil,nil
end
local function reset()
    close()
    me,pref,delay,ttl,waiting,reason=nil,nil,nil,nil,nil,nil
    C.Alert:SetHide(true)
end
local function setting(id)
    settings[id]=settings[id] or {alert=true,arrival=false,order={},strategy={}}
    return settings[id]
end
refresh=function()
    local id=active()
    if not id then reset() return end
    if id~=me then reset() me=id end
    pref=setting(id)
    local data=M.read(id,shown)
    local state,news=M.alerts(data,previous[id],pref.arrival)
    previous[id]=state
    if pref.alert and news~="" then
        C.News:SetText(news)
        C.Alert:SetToolTipString(news)
        C.Alert:SetHide(false)
        ttl=12
    end
    if not shown then return end
    cancel()
    local gid,city=g and g.id,r and r.key
    s=data
    g=s.gov[gid] or s.list[1]
    if not g then close() return end
    s.assigned=0
    for _,v in ipairs(s.list) do if v.source then s.assigned=s.assigned+1 end end
    r=s.by[city] or s.by[g.source]
    target()
    render()
end
open=function()
    if shown then close() return end
    local id=active()
    if not id then return end
    me=id
    tab,page,shown,all,reason=1,1,true,false,nil
    C.Alert:SetHide(true)
    refresh()
    C.Window:SetHide(not shown)
end
click(C.Launch,open)
click(C.Alert,function() if not shown then open() end C.Alert:SetHide(true) end)
click(C.Close,close)
click(C.Cancel,cancel)
click(C.Yes,confirm)
click(C.Update,refresh)
click(C.Prev,function() page=math.max(1,page-1) render() end)
click(C.Next,function() page=page+1 render() end)
click(C.Mode,function() all=not all render() end)
click(C.Order,function() pref.order[tab]=nil render() end)
click(C.Notify,function() pref.alert=not pref.alert C.Alert:SetHide(true) render() end)
click(C.Arrival,function() pref.arrival=not pref.arrival render() end)
click(C.Esp,function() close() LuaEvents.PartialScreenHooks_OpenEspionage() end)
click(C.States,function() if ExposedMembers.BBC_OpenCities then close() ExposedMembers.BBC_OpenCities() end end)
click(C.Action1,function()
    if r and active()==me then local x,y=r.x,r.y close() UI.LookAtPlot(x,y) end
end)
click(C.Action2,function() close() LuaEvents.GovernorPanel_Open() end)
click(C.Action3,function()
    if active()~=me then return end
    local id=g.id
    close()
    LuaEvents.GovernorPanel_Open()
    LuaEvents.GovernorDetailsPanel_OpenDetails(id,false,-1,-1)
end)
click(C.Action4,function() choose(5) end)
click(C.Action5,ask)
for i=1,#titles do click(C["Tab"..i],function() choose(i) end) end
local function picker(b,fn)
    b:SetToolTipString("ЛКМ вперёд • ПКМ назад")
    local function step(d) fn(d) page=1 reason=nil render() end
    click(b,function() step(1) end)
    b:RegisterCallback(Mouse.eRClick,function() step(-1) end)
end
local function nextItem(list,v,d)
    for i,item in ipairs(list) do if item==v then return list[cycle(i,d,#list)] end end
    return list[1]
end
picker(C.Governor,function(d) g=nextItem(s.list,g,d) r=s.by[g.source] target() end)
picker(C.City,function(d) r=nextItem(targets(),r,d) end)
picker(C.Strategy,function(d) pref.strategy[g.id]=cycle(strategy(),d,#M.strategies) target() end)
local function begin() reset() delay=.7 end
local function changed(owner)
    if owner==me then delay=.35 end
end
local function assigned(owner)
    if owner==me then waiting=nil delay=.25 end
end
local events={{Events.LoadGameViewStateDone,begin},{Events.LocalPlayerTurnBegin,begin},{Events.LocalPlayerTurnEnd,reset},
    {Events.GovernorAssigned,assigned},{Events.GovernorAppointed,changed},{Events.GovernorChanged,changed},
    {Events.GovernorPointsChanged,changed},{Events.GovernorPromoted,changed},{Events.InfluenceChanged,function() if shown then delay=.4 end end}}
for _,e in ipairs(events) do if e[1] then e[1].Add(e[2]) end end
ContextPtr:SetUpdate(function(dt)
    if me and me~=Game.GetLocalPlayer() then reset() end
    if waiting then waiting=waiting-dt if waiting<=0 then waiting=nil delay=0 end end
    if delay then delay=delay-dt if delay<=0 then delay=nil refresh() end end
    if ttl then ttl=ttl-dt if ttl<=0 then ttl=nil C.Alert:SetHide(true) end end
end)
ContextPtr:SetInputHandler(function(e)
    if shown and e:GetMessageType()==KeyEvents.KeyUp and e:GetKey()==Keys.VK_ESCAPE then
        if ticket then cancel() else close() end
        return true
    end
    return false
end,true)
-- BBC 2.14 opens this report only if its own compatibility criteria passed.
local function fromPeople()
    if not shown then open() end
    if shown and s.roles.EDUCATOR then g=s.roles.EDUCATOR r=s.by[g.source] choose(2) end
end
ExposedMembers.BBC_PeopleGov=fromPeople
ContextPtr:SetShutdown(function()
    if ExposedMembers.BBC_PeopleGov==fromPeople then ExposedMembers.BBC_PeopleGov=nil end
    for _,e in ipairs(events) do if e[1] then e[1].Remove(e[2]) end end
    reset()
end)
print("BBC 2.13 governor inspector ready")
