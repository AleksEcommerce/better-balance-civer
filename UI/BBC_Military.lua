-- BBC 2.9. Independent GS context, no UnitPanel replacement.
include("BBC_MilitaryModel")
if not Modding.IsModActive("bb513aed-e274-4bfc-8041-520e6b672f5e") then include("BBC_AidRules") end
local C,M=Controls,BBCMilitary
local me,s,q,tab,page,filter,sort,group,resource,dirty
local prefs,folded={},{}
local render,refresh,open,close
local tabs={"Обзор","Армия","Флот","Авиация","Готовность","Экономика","Помощь","Способности"}
local sorts={"По имени","Здоровье","Опыт","Сила","Содержание","По типу"}
local filters={
    {"Все юниты",function() return true end},
    {"Критично <30%",function(r) return r.hp<30 end},
    {"Ранены <70%",function(r) return r.hp<70 end},
    {"С повреждениями",function(r) return r.hp<100 end},
    {"Повышение",function(r) return r.promote end},
    {"Модернизация",function(r) return r.up end},
    {"Мало золота",function(r) return r.poor end},
    {"Мало ресурсов",function(r) return r.short end},
    {"Спят",function(r) return r.idle end},
    {"Готовы к ходу",function(r) return r.ready end},
    {"Чудеса природы",function(r) return r.wonder end},
    {"Ветераны",function(r) return r.level>1 end},
    {"Арендованы",function(r) return r.leased end},
    {"Получена помощь",function(r) return r.wait>0 end},
    {"Можно передать",function(r) return r.give end},
    {"Собственные",function(r) return not r.leased and r.wait==0 end},
    {"Носители ЯО",function(r) return r.wmd end},
    {"Поддержка",function(r) return r.branch=="Поддержка" end},
    {"Прочие",function(r) return r.branch=="Прочие" end},
    {"Есть способности",function(r) return r.tags~="" end}
}
local function click(b,f) b:RegisterCallback(Mouse.eLClick,f) end
local function build(name,parent)
    local inst={}
    ContextPtr:BuildInstanceForControl(name,inst,parent)
    return inst
end
-- Pool controls so repeated searches do not allocate another unit list.
local function cell(pool,i,parent,w,value,tip,left,right,hp)
    local a=pool[i] or build("BBC_MilitaryCell",parent)
    pool[i]=a
    a.Cell:SetHide(false)
    a.Cell:SetSizeX(w)
    a.Text:SetTruncateWidth(w-8)
    a.Text:SetText(tostring(value or "—"))
    a.Cell:SetToolTipString(tip or "")
    click(a.Cell,left or function() end)
    a.Cell:RegisterCallback(Mouse.eRClick,right or function() end)
    a.Religion:SetHide(true)
    a.Health:SetHide(not hp)
    if hp then
        a.Health:SetSizeX(math.max(1,math.floor((w-8)*hp/100)))
        a.Health:SetColor(hp<30 and 0xff4545dd or hp<70 and 0xff44bbee or 0xff80d16c)
    end
end
local pools={F={head={},lines={}},Q={head={},lines={}},tabs={},stats={}}
local function line(i,widths,values,tip,left,right,hp)
    local pool=pools[q]
    local row=pool.lines[i]
    if not row then
        row=build("BBC_MilitaryRow",C[q.."Rows"])
        row.cells={}
        pool.lines[i]=row
    end
    row.Line:SetHide(false)
    for j,w in ipairs(widths) do
        cell(row.cells,j,row.Line,w,values[j],tip,left,right,j==2 and hp or nil)
    end
    for j=#widths+1,#row.cells do row.cells[j].Cell:SetHide(true) end
    row.Line:CalculateSize()
end
local function change(t,f)
    tab,filter,page,resource=t,f or 1,1,nil
    group=false
    C[q.."Search"]:SetText("")
    render()
end
local function selectUnit(id,stay)
    if not me or me~=Game.GetLocalPlayer() then return end
    local u=Players[me]:GetUnits():FindID(id)
    if not u or u:GetOwner()~=me then refresh() return end
    if not stay then close() end
    UI.SelectUnit(u)
    if u:GetX()>=0 then UI.LookAtPlot(u:GetX(),u:GetY()) end
    if stay then render() end
end
local function matches(r)
    if resource then return r.resource==resource end
    if tab==2 then return r.branch=="Армия" or r.branch=="Поддержка" end
    if tab==3 or tab==4 then return r.branch==tabs[tab] end
    if tab==7 then return r.branch~="Прочие" or r.kind=="UNIT_BUILDER" or r.wait>0 or r.leased end
    return true
end
local function summary()
    local stats={{"Армия",2,1},{"Флот",3,1},{"Авиация",4,1},{"Поддержка",1,18},
        {"Аренда",7,13},{"Ранены",5,4},{"Повысить",5,5},{"Улучшить",5,6}}
    for i,a in ipairs(stats) do
        local n=0
        for _,r in ipairs(s.rows) do
            if (i<=3 and r.branch==a[1]) or (i>3 and filters[a[3]][2](r)) then n=n+1 end
        end
        cell(pools.stats,i,C.Stats,118,a[1].." "..n,"Показать подразделения",function() change(a[2],a[3]) end)
    end
    for i,t in ipairs(tabs) do
        cell(pools.tabs,i,C.Tabs,118,tab==i and "[COLOR_Yellow]"..t.."[ENDCOLOR]" or t,t,function() change(i) end)
    end
    C.Tabs:CalculateSize()
    C.Stats:CalculateSize()
end
local function entries(query)
    local list={}
    for _,r in ipairs(s.rows) do
        if matches(r) and filters[filter][2](r) and Locale.ToLower(r.name.." "..table.concat(r.notes," ")):find(query,1,true) then
            table.insert(list,r)
        end
    end
    table.sort(list,function(a,b)
        if (group or sort==6) and a.kind~=b.kind then return a.kind<b.kind end
        local k=({"name","hp","xp","strength","fee","name"})[sort]
        if a[k]~=b[k] then
            if k=="name" then return Locale.ToLower(a.name)<Locale.ToLower(b.name) end
            if k=="hp" then return a.hp<b.hp end
            return a[k]>b[k]
        end
        return a.id<b.id
    end)
    if not group then return list end
    local out,last={}
    for _,r in ipairs(list) do
        if not last or last.kind~=r.kind then
            last={kind=r.kind,header=r.base,n=0}
            table.insert(out,last)
        end
        last.n=last.n+1
        if not folded[r.kind] then table.insert(out,r) end
    end
    return out
end
local function unitLine(i,w,r,selected)
    if r.header then
        local function fold() folded[r.kind]=not folded[r.kind] render() end
        line(i,{q=="Q" and 562 or 970},{(folded[r.kind] and "+ " or "− ")..r.header.." • "..r.n.." / "..s.counts[r.kind]},"Свернуть или развернуть",fold)
        return
    end
    local status=(r.promote and "★ " or "")..(r.up and "↑ " or "")..(r.leased and "ГГ " or "")
        ..(r.wait>0 and "П "..r.wait.." " or "")..(r.icon and "    " or "")..(r.charges or "")..(r.wonder and " ◆" or "")
        ..(r.level>1 and " ур."..r.level or "")
    local name=(selected==r.id and "[COLOR_Yellow]› "..r.name.."[ENDCOLOR]" or r.name)
    local v={name,r.hp.."%",r.xp.."/"..(r.next or "—"),r.moves.."/"..r.max,status}
    if r.partial then v[3],v[5]="—","Нет данных" end
    local tip=table.concat(r.notes,"[NEWLINE]")
    if q=="F" then
        v[6],v[7],v[8]=r.partial and "—" or r.strength,r.partial and "—" or r.fee,r.tags
        if tab==3 or tab==4 then v[6],v[7],v[8]=r.range,r.cargo,r.position
        elseif tab==5 then v[6],v[7],v[8]=r.cost,r.short and "Дефицит" or r.poor and "Золото" or r.up and "Можно",r.target
        elseif tab==7 then v[6],v[7],v[8]=r.wait,r.give and "Да" or "—",r.origin end
    end
    line(i,w,v,tip,function() selectUnit(r.id,false) end,function() selectUnit(r.id,true) end,r.hp)
    if r.icon then
        local icon=pools[q].lines[i].cells[5].Religion
        icon:SetIcon(r.icon,22)
        icon:SetHide(false)
    end
end

render=function()
    if not q or not s or me~=Game.GetLocalPlayer() then return end
    local full=q=="F"
    local economy=tab==6
    local query=Locale.ToLower(C[q.."Search"]:GetText() or "")
    local list={}
    local w=full and {207,70,88,68,125,75,84,253} or {202,65,84,65,146}
    local h={"Юнит","ОЗ","Опыт","ОД","Статус","Сила","≈ зол.","Способности"}
    if economy then
        w={270,135,150,180,235}
        h={"Ресурс","Запас","За ход","На войска","До исчерпания"}
        for _,r in ipairs(s.resources) do
            if Locale.ToLower(r.name):find(query,1,true) then table.insert(list,r) end
        end
    else
        list=entries(query)
        if tab==3 or tab==4 then h[6],h[7],h[8]="Дальн.","Авиам.","Город / координаты"
        elseif tab==5 then h[6],h[7],h[8]="Золото","Статус","Модернизация"
        elseif tab==7 then h[6],h[7],h[8]="Ждать","Отдать","Происхождение" end
    end
    local pool=pools[q]
    for j,width in ipairs(w) do cell(pool.head,j,C[q.."Head"],width,h[j],h[j]) end
    for j=#w+1,#pool.head do pool.head[j].Cell:SetHide(true) end
    C[q.."Head"]:CalculateSize()
    local n=full and 10 or 8
    local pages=math.max(1,math.ceil(#list/n))
    page=math.min(page,pages)
    local selected=UI.GetHeadSelectedUnit()
    local id=selected and selected:GetOwner()==me and selected:GetID()
    for i=1,n do
        local r=list[(page-1)*n+i]
        if r and economy then
            line(i,w,{"[ICON_"..r.key.."] "..r.name,r.stock,r.net,r.demand,r.days and r.days.." х." or "—"},
                "Показать юниты с базовым содержанием в этом ресурсе. Прогноз при постоянном балансе.",
                function() change(1) resource=r.key render() end)
        elseif r then unitLine(i,w,r,id)
        elseif pool.lines[i] then pool.lines[i].Line:SetHide(true) end
    end
    C[q.."Rows"]:CalculateSize()
    C[q.."Empty"]:SetHide(#list>0)
    C[q.."Page"]:SetText(page.." / "..pages)
    C[q.."Prev"]:SetDisabled(page<=1)
    C[q.."Next"]:SetDisabled(page>=pages)
    C[q.."SortLabel"]:SetText(sorts[sort])
    C[q.."FilterLabel"]:SetText(filters[filter][1])
    C[q.."GroupLabel"]:SetText(group and "Разгруппировать" or "По типам")
    for _,key in ipairs({"Group","Sort","Filter"}) do C[q..key]:SetHide(economy) end
    local title="Юниты • "..#s.rows
    local hint="ЛКМ — перейти, ПКМ — оставить список. ★ повышение   ↑ улучшение   ◆ чудо"
    if full then
        summary()
        title="Штаб • "..#s.rows.." юн.    Мощь "..math.floor(s.power).."    ≈ "..s.total.." [ICON_Gold]/ход    Улучшения "..s.cost.." [ICON_Gold]"
        if resource then title=title.."    [ICON_"..resource.."]" end
        if economy then
            local parts={}
            for _,k in ipairs({"Армия","Поддержка","Флот","Авиация","Прочие"}) do table.insert(parts,k.." ≈ "..(s.fees[k] or 0)) end
            hint=table.concat(parts,"   ").." [ICON_Gold]/ход • Нажмите на ресурс для списка потребителей"
        elseif tab==3 or tab==4 or filter==17 then hint=table.concat(s.weapons,"    ").." • Носители по фильтру «Носители ЯО»"
        elseif tab==7 then hint=BBC_Aid and "Передача проверяется на текущей клетке. Полученная помощь видна до конца срока ограничения." or "Правила передачи BBC отключены. Показаны сведения об аренде."
        elseif tab==8 then hint="◆ Бонус чуда природы. Наведите на строку для описания способностей и повышений."
        elseif tab==5 then hint="Наведите на строку для стоимости и причин запрета. Сумма улучшений рассчитана для каждого юнита отдельно." end
    end
    C[q.."Title"]:SetText(title)
    C[q.."Hint"]:SetText(hint)
    C[q.."Hint"]:SetToolTipString(hint)
end

close=function()
    q,me,s,dirty,folded=nil,nil,nil,nil,{}
    for _,k in ipairs({"Q","F"}) do
        C[k.."Window"]:SetHide(true)
        C[k.."Search"]:SetText("")
    end
end
refresh=function()
    if not q then return end
    if me~=Game.GetLocalPlayer() or not Players[me] or not Players[me]:IsTurnActive() then close() return end
    dirty=nil
    s=M.read(me,q=="Q")
    render()
end
open=function(k)
    if q==k then close() return end
    close()
    me=Game.GetLocalPlayer()
    if me<0 or not Players[me] then return end
    q,tab,page,filter,sort,group,resource=k,1,1,1,prefs[me] or 1,false,nil
    -- Keep the window above the HUD and give feedback before inspecting units.
    C[k.."Title"]:SetText("Юниты")
    C[k.."Hint"]:SetText("Загрузка списка…")
    C[k.."Window"]:SetHide(false)
    refresh()
end
local function bind(k)
    local function step(delta)
        filter=(filter-1+delta)%#filters+1
        page=1
        render()
    end
    click(C[k.."Filter"],function() step(1) end)
    C[k.."Filter"]:RegisterCallback(Mouse.eRClick,function() step(-1) end)
    C[k.."Filter"]:SetToolTipString("ЛКМ — следующий фильтр, ПКМ — предыдущий")
    click(C[k.."Sort"],function()
        sort=sort%#sorts+1
        prefs[me]=sort
        page=1
        render()
    end)
    click(C[k.."Close"],close)
    click(C[k.."Refresh"],refresh)
    click(C[k.."Switch"],function() open(k=="F" and "Q" or "F") end)
    click(C[k.."Prev"],function() page=math.max(1,page-1) render() end)
    click(C[k.."Next"],function() page=page+1 render() end)
    click(C[k.."Group"],function() group=not group page=1 render() end)
    click(C[k.."Reset"],function() folded={} change(tab) end)
    click(C[k.."Spy"],function() close() LuaEvents.PartialScreenHooks_OpenEspionage() end)
    C[k.."Search"]:RegisterStringChangedCallback(function() page=1 render() end)
end
bind("F")
bind("Q")
click(C.Launch,function() open("F") end)
click(C.Quick,function() open("Q") end)
local function mount()
    local screens=ContextPtr:LookUpControl("/InGame/Screens")
    if screens then ContextPtr:ChangeParent(screens) end
    C.QuickIcon:SetIcon("ICON_UNITCOMMAND_FORM_ARMY",38)
    C.Quick:SetToolTipString("Список юнитов")
    local stack=ContextPtr:LookUpControl("/InGame/UnitPanel/SecondaryActionsStack")
    if stack then
        C.Quick:ChangeParent(stack)
        C.Quick:SetOffsetVal(0,0)
        click(C.Quick,function() open("Q") end)
        stack:CalculateSize()
        stack:ReprocessAnchoring()
    end
end
-- Batch map events only while a list is open.
local function schedule(owner)
    if q and owner==me then dirty=0.15 end
end
local events={{Events.LoadGameViewStateDone,mount},{Events.LocalPlayerTurnEnd,close},
    {Events.LocalPlayerTurnBegin,close},{Events.UnitSelectionChanged,schedule},
    {Events.UnitAddedToMap,schedule},{Events.UnitRemovedFromMap,schedule},
    {Events.UnitMoved,schedule},{Events.UnitDamageChanged,schedule}}
for _,pair in ipairs(events) do if pair[1] then pair[1].Add(pair[2]) end end
ContextPtr:SetUpdate(function(dt)
    if q and me~=Game.GetLocalPlayer() then close()
    elseif dirty then dirty=dirty-dt if dirty<=0 then refresh() end end
end)
ContextPtr:SetInputHandler(function(e)
    if q and e:GetMessageType()==KeyEvents.KeyUp and e:GetKey()==Keys.VK_ESCAPE then close() return true end
    return false
end,true)
-- Other BBC panels open this view without simulating a click or toggling it closed.
local function fromPanel()
    if not q then open("F") end
end
ExposedMembers.BBC_OpenMilitary=fromPanel
ContextPtr:SetShutdown(function()
    if ExposedMembers.BBC_OpenMilitary==fromPanel then ExposedMembers.BBC_OpenMilitary=nil end
    for _,pair in ipairs(events) do if pair[1] then pair[1].Remove(pair[2]) end end
    close()
end)
print("BBC 2.9 military overview ready")
