-- BBC 2.11. Independent interface, no replacement of the diplomacy ribbon.
include("BBC_LogisticsModel")
include("BBC_RelationsModel")
local M,C=BBCRelations,Controls
local tabs={"Схема","Матрица","Соглашения","Торговля","Конфликты","История","Досье"}
local types={"ALLIED","WAR","DECLARED_FRIEND","DENOUNCED","FRIENDLY","UNFRIENDLY","NEUTRAL"}
local modes={"Без нейтральных","Все связи","Союзы","Войны","Дружба","Осуждения","Симпатия","Неприязнь","Нейтралитет","Соглашения"}
local filters={modes,modes,{"Все соглашения","Наши","Скоро истекают","Границы","Посольства","Делегации","Оборонительные пакты"},
    {"Все партнёры","Есть маршруты","Есть сделки"},{"Все конфликты","Войны","Военные связи","Помощь"},
    {"Все события","Войны","Союзы","Соглашения","Торговля","Помощь","ГГ","Шпионаж","Религия","Конгресс","Прочее"},{"Сводка"}}
local hints={
    "ЛКМ на портрете — закрепить, ПКМ — дипломатия. Строка открывает досье.",
    "Строка → столбец. В война, О осуждение, Д дружба, С союз. Наведите для деталей.",
    "Стрелка от отправителя или открывающей границу стороны. Сроки своих договоров.",
    "Доход и доля наших путей. В подсказке только собственные действующие сделки.",
    "Военные связи не гарантируют вступление в войну. Помощь без состава.",
    "Слухи из игры и события сеанса. Ход изменения — когда оно замечено.",
    "Выбор страны вверху. Доступ ограничен известной игроку информацией."}
local periods={10,25,50,0}
local me,s,h,shown,tab,focus,compare,filter,period,page,dirty,ttl,hover
local records,rows,nodes,lines,matrix={},{},{},{},{}
local render,open,close,refresh
local function active()
    local id=Game.GetLocalPlayer()
    if id>=0 and Players[id] and Players[id]:IsMajor() and Players[id]:IsTurnActive() then return id end
end
local function history(id)
    records[id]=records[id] or M.new()
    return records[id]
end
local function click(b,f) b:RegisterCallback(Mouse.eLClick,f) end
local function build(name,parent)
    local inst={}
    ContextPtr:BuildInstanceForControl(name,inst,parent)
    return inst
end
local function color(k)
    local t=M.types[k]
    return UI.GetColorValue(t[3],t[4],t[5],1)
end
local function cycle(n,d,len) return (n-1+d)%len+1 end
local function selected(id) return id==focus or id==compare end
local function applies(a,b)
    return not focus and not compare or selected(a) or selected(b)
end
local function allowed(r)
    if not r or not applies(r.a,r.b) then return false end
    return filter==1 and r.k~="NEUTRAL" or filter==2 or filter==10 and r.agree or r.k==types[filter-2]
end
local function go(t,id)
    tab,page,filter,hover=t,1,1,nil
    if id then focus,compare=id,nil end
    if t==7 and not focus then focus=me end
    if t>2 then compare=nil end
    C.Search:SetText("")
    render()
end
local function diplomacy(id)
    if active()==me and id and id~=me and s.by[id] then
        close()
        LuaEvents.DiplomacyRibbon_OpenDiplomacyActionView(id)
    end
end
local function pin(id)
    if focus==id then focus=nil else focus=id end
    if compare==id then compare=nil end
    page=1
    render()
end
local function cell(pool,i,parent,w,height,text,tip,k,left,right)
    local inst=pool[i] or build("BBC_RelCell",parent)
    pool[i]=inst
    inst.Cell:SetHide(false)
    inst.Cell:SetSizeVal(w,height)
    inst.Text:SetTruncateWidth(w-6)
    inst.Text:SetText(text)
    inst.Cell:SetToolTipString(tip)
    inst.Tint:SetHide(not k)
    if k then inst.Tint:SetSizeX(w) inst.Tint:SetColor(color(k)) end
    click(inst.Cell,left or function() end)
    inst.Cell:RegisterCallback(Mouse.eRClick,right or function() end)
    return inst.Cell
end
local function dim()
    for _,v in ipairs(lines) do
        local alpha=(not hover or v.a==hover or v.b==hover) and 1 or 0.1
        v.Link:SetAlpha(alpha)
        v.Mark:SetAlpha(alpha)
    end
end
local function matrixView()
    -- Seventeen columns fit at native size. Extra leaders use blocks of 17 x 17.
    local blocks=math.ceil(#s.people/17)
    local ix,iy=(page-1)%blocks,math.floor((page-1)/blocks)
    local count=0
    for y=0,17 do
        local a=s.people[iy*17+y]
        for x=0,17 do
            local b=s.people[ix*17+x]
            if (y==0 or a) and (x==0 or b) then
                local text,tip,k,id,second="",""
                if x==0 and y==0 then text="Страна →"
                elseif x==0 or y==0 then
                    local p=x==0 and a or b
                    text=x==0 and (iy*17+y).." "..p.name or tostring(ix*17+x)
                    tip,id=p.name,p.id
                elseif a.id==b.id then text="•"
                else
                    local r=s.grid[a.id][b.id]
                    if allowed(r) then text,tip,k=r.symbol,r.detail,r.k end
                    id,second=a.id,b.id
                end
                local function pick()
                    if not id then return end
                    if second then focus,compare=id,second go(1) else go(7,id) end
                end
                count=count+1
                local c=cell(matrix,count,C.Matrix,x==0 and 153 or 47,23,text,tip,k,pick,function() diplomacy(second or id) end)
                c:SetOffsetVal(x==0 and 0 or 154+(x-1)*49,y*24)
            end
        end
    end
    for j=count+1,#matrix do matrix[j].Cell:SetHide(true) end
    return blocks*blocks
end
local function diagram()
    local positions={}
    for i,p in ipairs(s.people) do
        local id=p.id
        local n=nodes[i] or build("BBC_RelNode",C.Nodes)
        nodes[i]=n
        local angle=2*math.pi*(i-1)/#s.people-math.pi/2
        local x,y=math.floor(254+223*math.cos(angle)),math.floor(214+184*math.sin(angle))
        positions[id]={x,y}
        n.Node:SetHide(false)
        n.Node:SetOffsetVal(x-25,y-25)
        n.Node:SetToolTipString(i.." • "..p.name)
        n.Number:SetText(selected(id) and "[COLOR_Yellow]"..i.."[ENDCOLOR]" or tostring(i))
        n.Portrait:SetIcon("ICON_"..PlayerConfigurations[id]:GetLeaderTypeName())
        click(n.Node,function() pin(id) end)
        n.Node:RegisterCallback(Mouse.eRClick,function() diplomacy(id) end)
        n.Node:RegisterCallback(Mouse.eMouseEnter,function() hover=id dim() end)
        n.Node:RegisterCallback(Mouse.eMouseExit,function() hover=nil dim() end)
    end
    for i=#s.people+1,#nodes do nodes[i].Node:SetHide(true) end
    local j=0
    for _,r in ipairs(s.edges) do
        local reverse=s.grid[r.b][r.a]
        local edge=allowed(r) and r or allowed(reverse) and reverse
        if edge then
            j=j+1
            local v=lines[j] or build("BBC_RelLink",C.Links)
            lines[j]=v
            v.a,v.b=edge.a,edge.b
            local a,b=positions[v.a],positions[v.b]
            v.Link:SetHide(false)
            v.Link:SetStartVal(a[1],a[2])
            v.Link:SetEndVal(b[1],b[2])
            v.Link:SetColor(color(edge.k))
            v.Mark:SetHide(not edge.alliance)
            if edge.alliance then
                v.Mark:SetOffsetVal(math.floor(.67*a[1]+.33*b[1])-9,math.floor(.67*a[2]+.33*b[2])-9)
                v.Mark:SetText(edge.symbol)
            end
        end
    end
    for i=j+1,#lines do lines[i].Link:SetHide(true) lines[i].Mark:SetHide(true) end
    dim()
end
local function number(n) return string.format("%.1f",n) end
local function trade(p)
    local r=p.route
    return r and (r.n.." пут. • "..number(r[1]).." [ICON_Gold]/ход • "..number(r.share).."%") or "Нет учтённых путей"
end
local function recent(e,id)
    return not id or e.ids[id] or e.gossip and Locale.ToLower(e.text):find(Locale.ToLower(s.by[id].name),1,true)
end
local function data()
    local list={}
    local term=Locale.ToLower(C.Search:GetText() or "")
    local function add(text,tip,id,k)
        if term=="" or Locale.ToLower(text.." "..(tip or "")):find(term,1,true) then
            table.insert(list,{text=text,tip=tip or text,id=id,k=k})
        end
    end
    if tab==1 or tab==3 or tab==5 then
        -- Group direct military ties per country, without assuming transitivity.
        if tab==5 and (filter==1 or filter==3) then
            for _,p in ipairs(s.people) do
                if not focus or p.id==focus then
                    local allies={}
                    for _,other in ipairs(s.people) do
                        local edge=s.grid[p.id][other.id]
                        if edge and (edge.pact or edge.alliance=="ALLIANCE_MILITARY") then
                            table.insert(allies,other.name)
                        end
                    end
                    if #allies>0 then add("Военные связи • "..p.name.." — "..table.concat(allies,", "),nil,p.id,"ALLIED") end
                end
            end
        end
        for _,edge in ipairs(s.edges) do
            local r=edge
            local reverse=s.grid[r.b][r.a]
            if tab==1 and not allowed(r) and allowed(reverse) then r=reverse end
            if applies(r.a,r.b) then
                local id=r.b==focus and r.a or r.b
                if tab==1 and allowed(r) then
                    add(r.pair.." • "..r.title,r.detail,id,r.k)
                    if reverse and reverse.k~=r.k and allowed(reverse) then add(reverse.pair.." • "..reverse.title,reverse.detail,id,reverse.k) end
                elseif tab==3 and (r.agree or r.k=="ALLIED" or r.k=="DECLARED_FRIEND") then
                    local pass={true,r.a==me,r.left and r.left<=5,r.border~="—",r.embassy~="—",r.delegation~="—",r.pact}
                    if pass[filter] then
                        add(r.pair.." • "..r.title.."   Границы "..r.border.."   Посольство "..r.embassy.."   Делегация "..r.delegation
                            ..(r.pact and "   Пакт" or "")..(r.left and "   "..r.left.." х." or ""),r.detail,id,r.k)
                    end
                elseif tab==5 then
                    if filter<=2 and r.k=="WAR" then
                        add("Война • "..r.pair..(r.start and "   С хода "..r.start.." • "..(s.turn-r.start).." х." or "   Начало неизвестно"),r.detail,id,r.k)
                    end
                end
            end
        end
    elseif tab==4 then
        for _,p in ipairs(s.people) do
            if (not focus or focus==p.id) and (filter==1 or filter==2 and p.route or filter==3 and #p.items>0) then
                local text=p.name.." • "..trade(p).."   Условий сделок "..#p.items
                local rt=p.route
                local tip=text..(rt and "[NEWLINE]Отправление "..number(rt.out).." • приём "..number(rt.inc) or "")
                if rt and p.id~=me then tip=tip.."[NEWLINE]При прекращении всех путей под риском "..number(rt.share).."% дохода маршрутов." end
                add(text,tip.."[NEWLINE]"..table.concat(p.items,"[NEWLINE]"),p.id)
            end
        end
    elseif tab==7 then
        local p=s.by[focus]
        local ours=s.grid[me][focus]
        add(p.name.." • Доступ • "..p.access)
        if ours then
            add(ours.pair.." • "..ours.title.." • Границы "..ours.border.." • Посольство "..ours.embassy,ours.detail,nil,ours.k)
            if ours.progress then add(ours.progress.." • до конца "..(ours.left or "?").." х.") end
        end
        for _,kind in ipairs({"ALLIED","WAR","DECLARED_FRIEND","DENOUNCED"}) do
            local names={}
            for _,other in ipairs(s.people) do
                local r=s.grid[focus][other.id]
                if r and r.k==kind then table.insert(names,r.symbol.." "..other.name) end
            end
            if #names>0 then add(M.types[kind][1].." • "..table.concat(names,", "),nil,nil,kind) end
        end
        add("Известные сюзеренитеты • "..#p.cities.."   "..table.concat(p.cities,", "))
        add("Торговые пути • "..trade(p))
        for _,text in ipairs(p.items) do add(text) end
    end
    if tab==6 or tab==7 or tab==5 and (filter==1 or filter==4) then
        local count,seen=0,{}
        for _,e in ipairs(h.events) do
            if recent(e,focus) and (tab~=6 or (filter==1 or filters[6][filter]==e.category)
                and (periods[period]==0 or s.turn-e.turn<periods[period])) and (tab~=5 or e.category=="Помощь" and not seen[e.text]) then
                seen[e.text]=true
                add("Ход "..e.turn.." • "..e.category.." • "..e.text,nil,nil)
                count=count+1
                if tab==7 and count==5 then break end
            end
        end
    end
    return list
end

render=function()
    if not shown or not s or active()~=me then return end
    for i,title in ipairs(tabs) do C["Tab"..i.."Text"]:SetText(tab==i and "[COLOR_Yellow]"..title.."[ENDCOLOR]" or title) end
    C.FocusText:SetText(focus and s.by[focus].name or "Все державы")
    C.Compare:SetHide(tab>2)
    C.CompareText:SetText(compare and s.by[compare].name or "Сравнить с…")
    C.FilterText:SetText(filters[tab][filter])
    C.Filter:SetHide(tab==7)
    C.Range:SetHide(tab~=6)
    C.RangeText:SetText(period==4 and "Все ходы" or periods[period].." ходов")
    C.Search:SetHide(tab==2)
    C.Matrix:SetHide(tab~=2)
    C.Diagram:SetHide(tab~=1)
    C.Rows:SetHide(tab==2)
    C.Empty:SetHide(true)
    local pages=1
    if tab==2 then pages=matrixView()
    else
        if tab==1 then diagram() end
        local list=data()
        local w=tab==1 and 470 or 986
        local x=tab==1 and 531 or 16
        C.Rows:SetOffsetVal(x,130)
        C.Empty:SetOffsetVal(x+6,150)
        C.Empty:SetHide(#list>0)
        pages=math.max(1,math.ceil(#list/14))
        page=math.min(page,pages)
        for i=1,14 do
            local r=list[(page-1)*14+i]
            if r then
                local id=r.id
                cell(rows,i,C.Rows,w,28,r.text,r.tip,r.k,
                    function() if id then go(7,id) end end,function() diplomacy(id) end)
            elseif rows[i] then rows[i].Cell:SetHide(true) end
        end
        C.Rows:CalculateSize()
    end
    C.Page:SetText(page.." / "..pages)
    C.Prev:SetDisabled(page<=1)
    C.Next:SetDisabled(page>=pages)
    C.Hint:SetText(hints[tab])
    C.Hint:SetToolTipString(hints[tab])
    C.Summary:SetText(s.anon and "Анонимный режим • только своя держава" or "Известно держав • "..#s.people.."    Ход "..s.turn)
    C.Jump1:SetDisabled(not focus or focus==me)
    for i,key in pairs({[2]="BBC_OpenTradePanel",[4]="BBC_OpenCities",[5]="BBC_OpenMilitary",[6]="BBC_OpenLogistics"}) do
        C["Jump"..i]:SetDisabled(not ExposedMembers[key])
    end
end
close=function()
    shown,s,hover=false,nil,nil
    C.Window:SetHide(true)
    C.Search:SetText("")
end
local function warn(state,history)
    if #state.warnings==0 then return end
    for _,r in ipairs(state.edges) do
        if r.a==state.me and r.k=="ALLIED" and r.left and r.left>=0 and r.left<=3 then history.warned[r.b]=state.turn+r.left end
    end
    local text="Истекает союз • "..table.concat(state.warnings,"   ")
    C.News:SetText(text)
    C.Alert:SetToolTipString(text)
    C.Alert:SetHide(false)
    ttl=12
end
refresh=function()
    local id=active()
    if not id then close() return end
    if me~=id then close() me=id end
    h=history(id)
    if M.anonymous() then records[id]=M.new() h=records[id] end
    local state=M.read(id,h,shown)
    warn(state,h)
    if not shown then return end
    if not state.by[id] then close() return end
    s=state
    if not s.by[focus] then focus=tab==7 and me or nil end
    if not s.by[compare] then compare=nil end
    M.gossip(s,h)
    table.sort(h.events,function(a,b)
        if a.turn==b.turn then return a.text<b.text end
        return a.turn>b.turn
    end)
    render()
end
open=function()
    if shown then close() return end
    me=active()
    if not me then return end
    tab,page,filter,period,focus,compare=1,1,1,4,nil,nil
    shown=true
    refresh()
    C.Window:SetHide(not shown)
end
click(C.Launch,open)
click(C.Close,close)
click(C.Update,refresh)
click(C.Alert,function()
    C.Alert:SetHide(true)
    if not shown then open() end
    if shown then go(3,me) filter=3 render() end
end)
click(C.Reset,function() focus,compare,period=nil,nil,4 go(tab) end)
click(C.Next,function() page=page+1 render() end)
click(C.Prev,function() page=math.max(1,page-1) render() end)
for i=1,#tabs do click(C["Tab"..i],function() go(i) end) end
local function picker(button,fn)
    button:SetToolTipString("ЛКМ — следующий вариант, ПКМ — предыдущий")
    local function step(d) fn(d) page=1 render() end
    click(button,function() step(1) end)
    button:RegisterCallback(Mouse.eRClick,function() step(-1) end)
end
local function nextID(id,d,all)
    local n=0
    for i,p in ipairs(s.people) do if id==p.id then n=i end end
    n=(n+d)%(#s.people+1)
    if n==0 and not all then n=d==1 and 1 or #s.people end
    return n~=0 and s.people[n].id or nil
end
picker(C.Focus,function(d)
    focus=nextID(focus,d,tab~=7)
    if focus==compare then compare=nil end
end)
picker(C.Compare,function(d)
    compare=nextID(compare,d,true)
    if compare and compare==focus then compare=nextID(compare,d,true) end
end)
picker(C.Range,function(d) period=cycle(period,d,#periods) end)
picker(C.Filter,function(d) filter=cycle(filter,d,#filters[tab]) end)
C.Search:RegisterStringChangedCallback(function() page=1 render() end)
click(C.Jump1,function() diplomacy(focus) end)
click(C.Jump3,function() close() LuaEvents.PartialScreenHooks_OpenEspionage() end)
click(C.Jump7,function() go(6) end)
for i,key in pairs({[2]="BBC_OpenTradePanel",[4]="BBC_OpenCities",[5]="BBC_OpenMilitary",[6]="BBC_OpenLogistics"}) do
    click(C["Jump"..i],function()
        local fn=ExposedMembers[key]
        if active()==me and fn then close() fn(focus) end
    end)
end

-- Capture only aid notifications actually addressed to the local observer.
-- Validate the whole localized announcement before adding a pair to the log.
local function notification(id,n)
    if id<0 or id~=Game.GetLocalPlayer() or M.anonymous() then return end
    local note=NotificationManager.Find(id,n)
    if not note or note:GetType()~=NotificationTypes.USER_DEFINED_1 then return end
    local title=Locale.Lookup("LOC_BBC_AID_MIL_TITLE")
    local msg,summary=note:GetMessage(),note:GetSummary()
    if msg~=title and summary~=title then return end
    local dip=Players[id]:GetDiplomacy()
    local known={}
    for _,p in ipairs(Game.GetPlayers{Alive=true}) do
        local k=p:GetID()
        if (p:IsMinor() or p:IsMajor()) and (k==id or dip:HasMet(k)) then
            known[k]=Locale.Lookup(PlayerConfigurations[k]:GetCivilizationShortDescription())
        end
    end
    for a,from in pairs(known) do
        for b,to in pairs(known) do
            local text=Locale.Lookup("LOC_BBC_AID_MIL",from,to)
            if a~=b and (text==msg or text==summary) then
                M.record(history(id),Game.GetCurrentGameTurn(),"Помощь",text,a,b)
                dirty=.25
                return
            end
        end
    end
end
local function reset()
    close()
    me,h,dirty,ttl=nil,nil,nil,nil
    C.Alert:SetHide(true)
end
local function begin() reset() dirty=.6 end
local function schedule() dirty=.45 end
local action=Input.GetActionId("BBC_OpenRelations")
local function key(k) if k==action and k~=-1 then open() end end
local subscriptions={{Events.LoadGameViewStateDone,begin},{Events.LocalPlayerTurnBegin,begin},
    {Events.LocalPlayerTurnEnd,reset},{Events.NotificationAdded,notification},
    {Events.DiplomacyDeclareWar,schedule},{Events.DiplomacyMakePeace,schedule},
    {Events.DiplomacyRelationshipChanged,schedule},{Events.InfluenceChanged,schedule},
    {Events.TradeRouteActivityChanged,schedule},{Events.InputActionTriggered,key}}
for _,e in ipairs(subscriptions) do if e[1] then e[1].Add(e[2]) end end
ContextPtr:SetUpdate(function(dt)
    if me and me~=Game.GetLocalPlayer() then reset() end
    if dirty then dirty=dirty-dt if dirty<=0 then dirty=nil refresh() end end
    if ttl then ttl=ttl-dt if ttl<=0 then ttl=nil C.Alert:SetHide(true) end end
end)
ContextPtr:SetInputHandler(function(e)
    if shown and e:GetMessageType()==KeyEvents.KeyUp and e:GetKey()==Keys.VK_ESCAPE then close() return true end
    return false
end,true)
-- Rankings may request a dossier or the focused graph of a met player.
local function fromWorld(id,graph)
    if not shown then open() end
    if shown and s and s.by[id] then go(graph and 1 or 7,id) end
end
ExposedMembers.BBC_OpenDossier=fromWorld
ContextPtr:SetShutdown(function()
    if ExposedMembers.BBC_OpenDossier==fromWorld then ExposedMembers.BBC_OpenDossier=nil end
    for _,e in ipairs(subscriptions) do if e[1] then e[1].Remove(e[2]) end end
    reset()
end)
print("BBC 2.11 relations ready")
