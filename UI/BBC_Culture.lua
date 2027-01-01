-- Separate analysis window. The standard Great Works screen still owns drag/drop.
include("GameEffectsText")
include("BBC_CultureModel")
local M,C,E=BBCCulture,Controls,ExposedMembers
local tabs={"Галерея","Музеи","Оптимизация","Доходы","Торговля","Планирование","Безопасность"}
local profiles={}
local s,me,pref,tab,page,kind,sort,mode,shown,selection,ticket,waiting,delay,ttl,future,plan,offers,message
local render,refresh,open
local function active()
    local id=Game.GetLocalPlayer()
    if id>=0 and Players[id] and Players[id]:IsMajor() and Players[id]:IsTurnActive() then return id end
end
local function bind(b,f) b:RegisterCallback(Mouse.eLClick,f) end
local function cancel() ticket=nil C.Confirm:SetHide(true) end
-- Standalone access when both BBC entry panels are replaced.
local function entry()
    C.CultureEntry:SetHide(shown or not active() or E.BBC_WorkArtist~=nil or E.BBC_WorkWorld~=nil)
end
local function close()
    cancel()
    shown=false
    C.Window:SetHide(true)
    entry()
end
local function reset()
    close()
    C.CultureEntry:SetHide(true)
    C.Alert:SetHide(true)
    me,pref,s,future,plan,offers,selection,waiting,delay,ttl,message=nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil
end
local colors={"COLOR_FLOAT_FOOD","COLOR_FLOAT_SCIENCE","COLOR_FLOAT_CULTURE","COLOR_FLOAT_GOLD","COLOR_FLOAT_PRODUCTION"}
local function tint(w)
    local hash=0
    for i=1,#(w.group or "") do hash=(hash*31+w.group:byte(i))%#colors end
    return "["..colors[hash+1].."]"..w.genre.."[ENDCOLOR]"
end
local function label(a)
    local w=a.w
    if not w then return a.unknown and "Недоступно" or "Свободно • "..M.slotName(a.kind) end
    return (w.pin and "[ICON_Locked] " or "")..w.name.." • "..tint(w).." • "..w.by..(w.lock and " • замок "..w.lock or "")
end
local function room(b) return b.city.name.." • "..b.name end
local function state(b)
    if b.themed then return "[COLOR_Green]Тема готова[ENDCOLOR]" end
    if not b.standard then return b.damaged and "Повреждено" or "По правилам здания" end
    return b.score.."/3 • "..b.genre
end
local function detail(a)
    local w=a.w
    local text=room(a.b).." • "..M.slotName(a.kind).."[NEWLINE]"..label(a)
    if w then text=text.."[NEWLINE]База • культура "..w.culture.." • туризм "..w.tour.." • вера "..w.faith..w.extra end
    if a.b.museum then text=text.."[NEWLINE]"..state(a.b) end
    return text
end
local function clear()
    kind,mode,page,selection,message=1,1,1,nil,nil
    cancel()
    C.Search:SetText("")
end
local function choose(i)
    tab=i
    clear()
    render()
end
local function bridge(fn,...)
    if fn and me==active() then close() fn(...) end
end
local function ask()
    if ticket or waiting or not plan or not plan[1] or me~=active() then return end
    local step=plan[1]
    ticket=M.ticket(s,step)
    C.Question:SetText("Перестановка • только первый шаг[NEWLINE]"..step.title.."[NEWLINE]"..step.note.."[NEWLINE]После подтверждения план будет пересчитан.")
    C.Confirm:SetHide(false)
end
local function confirm()
    if not ticket or waiting or not shown then return end
    local t=ticket
    cancel()
    if active()~=t.me then reset() return end
    local params=M.params(M.read(me,pref.pins),t)
    if not params then message="Условия изменились. План обновлён." refresh() return end
    waiting=3
    message="Ожидаем результат перемещения…"
    render()
    UI.RequestPlayerOperation(me,PlayerOperations.MOVE_GREAT_WORK,params)
end
local function allKinds()
    local kinds={{title="Все ячейки"}}
    for d in GameInfo.GreatWorkSlotTypes() do
        table.insert(kinds,{title=M.slotName(d.GreatWorkSlotType),slot=d.GreatWorkSlotType})
    end
    for d in GameInfo.GreatWorkObjectTypes() do
        table.insert(kinds,{title=M.loc(d.Name),obj=d.GreatWorkObjectType})
    end
    return kinds
end
local function options()
    if tab==1 then return {"Все места","Свободные","Занятые","Заблокированы","Защищённые"} end
    if tab==5 then return {"Покупка у ИИ","Обмен • свои"} end
    return {"Все"}
end
local function collect()
    local rows={}
    local q=Locale.ToLower(C.Search:GetText() or "")
    local function row(text,tip,obj)
        if tab==3 or Locale.ToLower(text.." "..(tip or "")):find(q,1,true) then
            table.insert(rows,{text=text,tip=tip or text,obj=obj})
        end
    end
    local hint,summary="Выберите строку. Подробности при наведении.",""
    local kinds=allKinds()
    local filter=kinds[kind]
    C.KindText:SetText(filter.title)
    if tab==1 then
        hint="Город • здание • произведение • жанр или эпоха • автор или происхождение"
        local slots={}
        for _,a in ipairs(s.slots) do
            local w=a.w
            if (not filter.slot or filter.slot==a.kind) and (not filter.obj or w and filter.obj==w.kind)
                and (mode==1 or mode==2 and not w and not a.unknown or mode==3 and w or mode==4 and w and w.lock or mode==5 and w and w.pin) then
                table.insert(slots,a)
            end
        end
        local function key(a)
            if sort==2 then return a.b.name..room(a.b) end
            if sort==3 then return a.w and a.w.genre..a.w.by or "~" end
            return room(a.b)
        end
        table.sort(slots,function(a,b) if key(a)==key(b) then return a.key<b.key end return key(a)<key(b) end)
        for _,a in ipairs(slots) do
            row((a.b.themed and "[COLOR_Green]+[ENDCOLOR] " or "")..room(a.b).." • "..label(a),detail(a),a)
        end
    elseif tab==2 then
        hint="Лучший набор • один жанр у разных авторов или одна эпоха у разных цивилизаций. Статус темы сообщает игра."
        for _,b in ipairs(s.rooms) do
            if b.museum or b.themed then
                local lines={room(b),state(b)}
                for _,a in ipairs(b.slots) do table.insert(lines,label(a)) end
                if b.standard and b.score>0 then
                    table.insert(lines,"Нужно ещё "..(3-b.score).." • "..b.genre..(b.museum=="art" and " • другие авторы" or " • другое происхождение"))
                    for _,a in ipairs(s.slots) do
                        if a.b~=b and a.w and not a.w.pin and not a.b.themed and M.need(s,a.w,b)~="" and a.w.genre==b.genre then
                            local _,_,used=M.score(b)
                            if not used[a.w.who] then table.insert(lines,"Проверить • "..a.b.city.name.." • "..label(a)) end
                        end
                    end
                end
                row(room(b).." • "..state(b),table.concat(lines,"[NEWLINE]"),b)
            end
        end
    elseif tab==3 then
        hint="План до 12 шагов. Прогноз бонуса темы по базовому туризму без общих множителей. Подтверждение по одному шагу."
        plan=plan or M.plan(s)
        local bonus=0
        for i,p in ipairs(plan) do
            bonus=bonus+p.tour
            row(i..". "..p.title.." • "..p.note,p.title.."[NEWLINE]"..p.note.."[NEWLINE]Бонус темы ≈ +"..p.tour,p)
        end
        summary="Шагов "..#plan.." • потенциальный бонус тем ≈ +"..bonus.." туризма. Готовые темы и защищённые работы сохранены."
    elseif tab==4 or tab==7 then
        hint=tab==4 and "Город • занято / свободно • культура • туризм • готовые темы. В подсказке — база и вклад зданий."
            or "Приоритет контрразведки по произведениям в театральных площадях. Наличие чужого шпиона неизвестно."
        local list={}
        for _,c in ipairs(s.cities) do table.insert(list,c) end
        table.sort(list,function(a,b) if tab==4 then return a.tour>b.tour end return a.risk>b.risk end)
        local y,t,best,current=0,0,nil,0
        for _,c in ipairs(list) do
            y,t=y+c.culture,t+c.tour
            if c.hasCurator then current=c.curator end
            if c.curator>0 and (not best or c.curator>best.curator) then best=c end
            local text=c.name.." • "..c.n.." / "..c.free.." • культура "..c.culture.." • туризм "..c.tour.." • тем "..c.theme
            if tab==7 then text=c.name.." • работ "..c.n.." • в театральных площадях "..c.risk.." • "..(c.risk>=4 and "Высокий" or c.risk>0 and "Проверить" or "Обычный") end
            row(text,"База произведений • культура "..c.base.." • туризм "..c.bt.." • вера по зданиям "..c.faith.."[NEWLINE]Куратор • оценка по базе +"..c.curator..(c.hasCurator and " • работает" or "").."[NEWLINE]"..table.concat(c.lines,"[NEWLINE]"),c)
        end
        summary=tab==4 and "Итого по зданиям • культура "..y.." • туризм "..t..(best and " • Куратор в "..best.name.." ≈ +"..(best.curator-current).." к текущей базе" or "")
            or (pref.last or "Изменения коллекции появятся здесь.")
    elseif tab==5 then
        hint="Только доступные сделки с ИИ. Выберите работу и запросите цены. Для людей используйте дипломатию."
        if not offers then offers={} end
        if not offers[mode] then offers[mode]=E.BBC_WorkCatalog and E.BBC_WorkCatalog(mode==1) or {} end
        for _,x in ipairs(offers[mode]) do
            local d=GameInfo.GreatWorks[x.desc]
            local a=s.works[x.v]
            if d and (mode==1 or a and not a.w.pin and not a.b.themed) then
                local w=mode==1 and M.work(d,x.v,me) or a.w
                local note=""
                if mode==1 then
                    local need=M.need(s,w)
                    note=need~="" and " • комплект в "..need or ""
                else
                    for _,other in pairs(s.works) do
                        if other~=a and other.w.group==w.group and w.who and w.who==other.w.who then note=" • повтор автора / происхождения" break end
                    end
                end
                local text=w.name.." • "..w.genre.." • "..w.by..note
                row(text,text,x)
            end
        end
        table.sort(rows,function(a,b)
            local x,y=a.text:find(" • комплект") or a.text:find(" • повтор"),b.text:find(" • комплект") or b.text:find(" • повтор")
            if (not x)~=(not y) then return x~=nil end
            return a.text<b.text
        end)
    elseif tab==6 then
        hint="Вместимость по типу ячейки. Прогноз для каждого кандидата отдельно. Выберите автора для добавления в избранное."
        for k,r in pairs(s.cap) do
            row(M.slotName(k).." • свободно "..r.free.." из "..r.n,"Здания с такими местами • "..M.capacity(k))
        end
        for _,f in ipairs(future) do row(f.line,f.tip,f) end
    end
    return rows,hint,summary
end

local function act()
    local o=selection and selection.obj
    if not shown or active()~=me then return end
    if tab==3 then ask()
    elseif tab==2 then choose(3)
    elseif tab==1 and o and o.w then
        local fresh=M.read(me,pref.pins).by[o.key]
        if fresh and fresh.w and fresh.w.id==o.w.id then
            local city=CityManager.GetCity(me,o.b.city.id)
            if city then close() LuaEvents.GreatWorksOverview_ViewGreatWork(city,o.b.i,o.w.id) end
        else refresh() end
    elseif tab==4 then bridge(E.BBC_PeopleGov)
    elseif tab==5 and o then bridge(E.BBC_WorkPrice,o.v,mode==1)
    elseif tab==6 and o then bridge(E.BBC_WorkArtist,o.id)
    elseif tab==7 then close() LuaEvents.PartialScreenHooks_OpenEspionage() end
end
local function pin()
    if tab==1 and selection and selection.obj.w and active()==me then
        local w=selection.obj.w
        pref.pins[w.id]=not w.pin or nil
        refresh()
    end
end
local function layout()
    local width,height=UIManager:GetScreenSizeVal()
    local n=math.min(14,math.max(7,math.floor((height-360)/35)))
    local w=math.max(1020,math.min(1520,width-80))
    -- Fit the original 1020-wide layout on compact screens.
    if C.Window.SetScale then C.Window:SetScale(math.min(1,(width-20)/w,(height-20)/(335+n*35))) end
    C.Window:SetSizeVal(w,335+n*35)
    C.Footer:SetOffsetVal(0,160+n*35)
    for i=1,14 do
        C["Row"..i]:SetSizeX(w-40)
        C["Row"..i.."Text"]:SetTruncateWidth(w-54)
    end
    return n
end
local size
local function selectRow(r)
    selection=r
    local obj=r and r.obj
    C.Sub:SetText(r and r.text or "Выберите строку")
    C.Sub:SetToolTipString(r and r.tip or "")
    C.Pin:SetHide(tab~=1)
    C.Pin:SetDisabled(not obj or not obj.w)
    C.PinText:SetText(obj and obj.w and obj.w.pin and "Снять защиту" or "Защитить")
    local actions={"Посмотреть","Подобрать комбинации","Выполнить первый шаг","К губернаторам","Запросить цены","В избранное и к автору","К контрразведке"}
    C.ActionText:SetText(actions[tab])
    C.Action:SetDisabled((tab==1 and not (obj and obj.w)) or (tab==3 and (not plan or not plan[1] or waiting~=nil))
        or (tab==4 and not E.BBC_PeopleGov) or (tab==5 and (not obj or not E.BBC_WorkPrice))
        or (tab==6 and (not obj or not E.BBC_WorkArtist)) or false)
end
render=function()
    if not shown or not s then return end
    local rows,hint,summary=collect()
    local pages=math.max(1,math.ceil(#rows/size))
    page=math.min(page,pages)
    C.Heading:SetText("Культура / "..tabs[tab].."   •   работ "..s.count.."   •   свободно "..s.free)
    C.Hint:SetText(#rows==0 and (tab==3 and "Нет доступных улучшений в рамках текущих ограничений." or "Нет записей. Проверьте фильтры и доступность работ.") or hint)
    C.Hint:SetToolTipString(hint)
    C.Kind:SetDisabled(tab~=1)
    C.Order:SetDisabled(tab~=1)
    C.OrderText:SetText(({"По городу","По зданию","По жанру"})[sort])
    C.Mode:SetDisabled(#options()==1)
    C.ModeText:SetText(options()[mode])
    C.Search:SetHide(tab==3)
    C.Page:SetText(page.." / "..pages)
    C.Prev:SetDisabled(page==1)
    C.Next:SetDisabled(page==pages)
    C.NotifyText:SetText(pref.notify and "Оповещения +" or "Оповещения −")
    C.People:SetDisabled(not E.BBC_WorkArtist)
    C.Governors:SetDisabled(not E.BBC_PeopleGov)
    C.Trade:SetDisabled(not E.BBC_OpenTradePanel)
    C.World:SetDisabled(not E.BBC_WorkWorld)
    for i=1,14 do
        local b=C["Row"..i]
        local r=i<=size and rows[(page-1)*size+i]
        b:SetHide(not r)
        if r then
            C["Row"..i.."Text"]:SetText(r.text)
            b:SetToolTipString(r.tip)
            bind(b,function() selectRow(r) end)
        end
    end
    local text=message or (summary~="" and summary or "Для перемещения вручную откройте экран шедевров. Защита действует в рекомендациях BBC.")
    C.Summary:SetText((text:gsub("%[NEWLINE%]"," • ")))
    C.Summary:SetToolTipString(text)
    -- Keep selection by identity across refreshes. If a selected work
    -- disappeared, require another explicit click, never select its neighbour.
    local previous=selection and selection.obj
    local nextRow=rows[(page-1)*size+1]
    if previous and tab~=3 then
        local function identity(o)
            if not o then return end
            return o.w and "work/"..o.w.id or o.key or o.id or o.v
        end
        nextRow=nil
        for i=(page-1)*size+1,math.min(page*size,#rows) do
            if identity(rows[i].obj)==identity(previous) then nextRow=rows[i] break end
        end
    end
    selectRow(nextRow)
end
refresh=function()
    local id=active()
    if not id then reset() return end
    if me~=id then reset() me=id end
    cancel()
    profiles[id]=profiles[id] or {pins={},notify=true}
    pref=profiles[id]
    entry()
    -- With notifications off no closed dashboard needs a city scan.
    if not shown and not pref.notify then pref.prev=nil return end
    s=M.read(id,pref.pins)
    future=M.future(s)
    plan,offers=nil,nil
    local now,news=M.alerts(s,pref.prev,future)
    pref.prev=now
    if news~="" then
        pref.last=news
        if pref.notify then
            C.News:SetText((news:gsub("%[NEWLINE%]"," • ")))
            C.Alert:SetToolTipString(news)
            C.Alert:SetHide(false)
            ttl=12
        end
    end
    render()
end
open=function()
    local id=active()
    if not id then return end
    if me~=id then reset() me=id end
    close()
    tab,sort,size=1,1,layout()
    clear()
    shown=true
    refresh()
    C.Window:SetHide(not shown)
end
-- Namespaced entry points expose no inventory for remote players.
E.BBC_OpenCulture=open
local function advice(id,idx)
    if active()~=id then return "" end
    local p=profiles[id]
    local a=M.read(id,p and p.pins or {}).works[idx]
    if not a then return "" end
    return (a.b.themed and "Продажа нарушит тему музея. " or "")..(a.w.pin and "Работа защищена в BBC." or "")
end
E.BBC_WorkWarning=advice
bind(C.CultureEntry,open)
bind(C.Alert,function() open() if shown then choose(7) end C.Alert:SetHide(true) end)
bind(C.Close,close)
bind(C.Clear,function() clear() render() end)
bind(C.Update,function() message=nil refresh() end)
bind(C.Notify,function() pref.notify=not pref.notify C.Alert:SetHide(true) render() end)
bind(C.Action,act)
bind(C.Pin,pin)
bind(C.Cancel,cancel)
bind(C.Yes,confirm)
bind(C.Native,function() close() LuaEvents.LaunchBar_OpenGreatWorksOverview() end)
bind(C.People,function() bridge(E.BBC_WorkArtist) end)
bind(C.Governors,function() bridge(E.BBC_PeopleGov) end)
bind(C.World,function() bridge(E.BBC_WorkWorld) end)
bind(C.Spy,function() close() LuaEvents.PartialScreenHooks_OpenEspionage() end)
bind(C.Trade,function() bridge(E.BBC_OpenTradePanel) end)
bind(C.Prev,function() selection=nil page=math.max(1,page-1) render() end)
bind(C.Next,function() selection=nil page=page+1 render() end)
for i=1,7 do bind(C["Tab"..i],function() choose(i) end) end
local function picker(b,fn)
    local function step(d) selection=nil fn(d) page=1 render() end
    bind(b,function() step(1) end)
    b:RegisterCallback(Mouse.eRClick,function() step(-1) end)
end
picker(C.Kind,function(d) kind=1+(kind-1+d)%#allKinds() end)
picker(C.Order,function(d) sort=1+(sort-1+d)%3 end)
picker(C.Mode,function(d) mode=1+(mode-1+d)%#options() end)
C.Search:RegisterStringChangedCallback(function() page=1 render() end)
local function dirty() delay=delay or .45 end
local function moved(a,_,b)
    if a==me or b==me then
        cancel()
        waiting,message,plan=nil,nil,nil
        C.Action:SetDisabled(true)
        dirty()
    end
end
local function begin() reset() dirty() end
local function production(owner)
    if owner==Game.GetLocalPlayer() then dirty() end
end
local events={{Events.LocalPlayerTurnBegin,begin},{Events.LocalPlayerTurnEnd,reset},{Events.LoadGameViewStateDone,begin},
    {Events.GreatWorkMoved,moved},{Events.GreatWorkCreated,dirty},{Events.GreatPersonRecruited,dirty},{Events.CityProductionCompleted,production}}
for _,e in ipairs(events) do if e[1] then e[1].Add(e[2]) end end
ContextPtr:SetUpdate(function(dt)
    if me and Game.GetLocalPlayer()~=me then reset() end
    if waiting then waiting=waiting-dt if waiting<=0 then waiting=nil message="Проверьте результат в обновлённом списке." dirty() end end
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
ContextPtr:SetShutdown(function()
    for _,e in ipairs(events) do if e[1] then e[1].Remove(e[2]) end end
    if E.BBC_OpenCulture==open then E.BBC_OpenCulture=nil end
    if E.BBC_WorkWarning==advice then E.BBC_WorkWarning=nil end
    reset()
end)
print("BBC 2.15 culture ready")
