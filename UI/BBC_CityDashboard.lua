-- BBC 2.8. The dashboard owns only local display state. All actionable
-- diplomacy goes through the existing CQUI/GS screens and their confirmations.
include("BBC_CityModel")
local M,C=BBCStates,Controls
local titles={"Обзор","Влияние","Бонусы","Ресурсы","Армия","Задания","Державы"}
local widths={38,174,157,150,150,150,147}
local headings={
    {"★","Государство","Тип","Сюзерен","Наши","Соперники","До цели"},
    {"★","Государство","Сюзерен","Мы","","","Другие"},
    {"★","Государство","Тип","1 / 3 / 6","Сюзерен","Бонус","Связи"},
    {"★","Государство","Сюзерен","Добыча","Новая роскошь","Уже есть","Риск"},
    {"★","Государство","Сюзерен","Состояние","Аренда","Стоимость","Срок"},
    {"★","Государство","Задание","Шпион","Амани","Торговля","Наши"},
    {"","Держава","Сюзеренитеты","Влияние","Наука / вера","Армия / пром.","Торг. / культ."}
}
local help={
    "До цели — оценка отправок. Для своего ГГ показан отрыв. Наведите на ячейку, чтобы увидеть расчёт.",
    "Нажимайте на заголовки двух держав для смены сравнения. Справа — наибольшее оставшееся влияние.",
    "Полный бонус и пороги влияния — в подсказках. Поиск учитывает текст бонуса.",
    "! — отрицательный баланс или пустой запас. Риск рассчитан по добыче ГГ, фактические поставки могут отличаться.",
    "Аренда доступна в карточке ГГ. Для помощи заведите подходящий юнит на территорию ГГ и выберите подарок.",
    "Наведите на задание для подробностей. Время операций и перемещения показано только для своих шпионов.",
    "Сводка по известным городам-государствам. Наведите на числа для расшифровки."
}
local types={"SCIENTIFIC","INDUSTRIAL","TRADE","CULTURE","RELIGIOUS","MILITARISTIC"}
local modes={"Все ГГ","Мои","Под угрозой","Хватит послов","Один посол","С заданием","Мой шпион","Новая роскошь","Нужный ресурс","Есть аренда","Доступна аренда","Война","Новый бонус"}
local orders={"По типу","По имени","До цели","По влиянию","По угрозе"}
local me,state,pref,tab,page,filter,extra,sort,star,shown,dirty,ttl
local settings,history,messages={},{},{}
local tabs,head,rows={},{},{}
local render,open,close,update
local function click(control,f) control:RegisterCallback(Mouse.eLClick,f) end
local function build(name,parent)
    local inst={}
    ContextPtr:BuildInstanceForControl(name,inst,parent)
    return inst
end
local function cell(parent,w)
    local c=build("BBC_CSCell",parent)
    c.Cell:SetSizeX(w)
    c.Text:SetTruncateWidth(w-10)
    return c
end
local function label(c,v,tip)
    v=(v==nil or v=="") and "—" or tostring(v)
    c.Text:SetText(v)
    c.Cell:SetToolTipString(tip and tip~="" and tip or v)
end
local function cycle(n,size) return n%size+1 end
local function localSettings(id)
    if not settings[id] then settings[id]={fav={},pins={},notify=true} end
    return settings[id]
end
local function notice(s)
    C.Hint:SetText(s)
    C.Hint:SetToolTipString(s)
end
local function pending()
    local api=ExposedMembers.BBC_CityPanel
    if not api then return true end
    if api.pending()>0 then
        notice("Сначала подтвердите или отмените распределение послов на боковой панели.")
        return true
    end
    return false
end
local function act(i,k)
    local r=rows[i].data
    if not r or tab==7 or me~=Game.GetLocalPlayer() then return end
    if k==1 then
        pref.fav[r.id]=not pref.fav[r.id]
        local api=ExposedMembers.BBC_CityPanel
        if api and api.renderList then api.renderList() end
        render()
        return
    end
    if pending() then return end
    local minor=Players[r.id]
    if not minor or not minor:IsAlive() or not Players[me]:GetDiplomacy():HasMet(r.id) then update() return end
    close()
    local api=ExposedMembers.BBC_CityPanel
    if k==0 then api.focus(r.id) else api.detail(r.id) end
end
local function pin(slot)
    if #state.known<2 then return end
    local current=pref.pins[slot]
    local index=1
    for i,id in ipairs(state.known) do if current==id then index=i end end
    for _=1,#state.known do
        index=cycle(index,#state.known)
        local id=state.known[index]
        if id~=me and id~=pref.pins[3-slot] then pref.pins[slot]=id break end
    end
    render()
end
local function resetFilters()
    page,filter,extra,sort,star=1,1,1,1,false
    C.Search:SetText("")
    render()
end
for n,title in ipairs(titles) do
    local c=cell(C.Tabs,134)
    tabs[n]=c
    label(c,title)
    click(c.Cell,function() tab=n resetFilters() end)
end
for k,w in ipairs(widths) do
    head[k]=cell(C.Head,w)
    click(head[k].Cell,function() if k==5 or k==6 then pin(k-4) end end)
end
for i=1,9 do
    local line=build("BBC_CSRow",C.Rows)
    rows[i]=line
    for k,w in ipairs(widths) do
        line[k]=cell(line.Line,w)
        click(line[k].Cell,function() act(i,k) end)
        line[k].Cell:RegisterCallback(Mouse.eRClick,function() act(i,0) end)
    end
    line.Line:CalculateSize()
end
C.Head:CalculateSize()
C.Tabs:CalculateSize()

local function choices()
    local list={{name="Все типы"}}
    for _,k in ipairs(types) do list[#list+1]={name=M.types[k],kind=k} end
    if tab==6 then
        local quests={}
        for _,r in ipairs(state.rows) do for k in pairs(r.questTypes) do quests[k]=true end end
        for q in GameInfo.Quests() do
            if quests[q.QuestType] then list[#list+1]={name=Locale.Lookup(q.Name),quest=q.QuestType} end
        end
    elseif tab==4 then
        for r in GameInfo.Resources() do
            if r.ResourceClassType=="RESOURCECLASS_STRATEGIC" or r.ResourceClassType=="RESOURCECLASS_LUXURY" then
                list[#list+1]={name=Locale.Lookup(r.Name),resource=r.ResourceType}
            end
        end
    elseif tab==3 then
        for _,pair in ipairs({{"Флот","мор,побереж,флот,кораб,океан,naval,coast"},
            {"Торговые пути","торгов,маршрут,trade route"},{"Улучшения","улучшен,improvement"},
            {"Юниты","юнит,войск,отряд,unit"}}) do
            list[#list+1]={name=pair[1],words=pair[2]}
        end
    end
    return list
end
local function match(r,opt)
    if star and not pref.fav[r.id] then return false end
    if opt.kind and opt.kind~=r.type or opt.quest and not r.questTypes[opt.quest]
        or opt.resource and not r.goods[opt.resource] then return false end
    if opt.words then
        local found=false
        for term in opt.words:gmatch("[^,]+") do
            if Locale.ToLower(r.bonus):find(term,1,true) then found=true break end
        end
        if not found then return false end
    end
    return ({true,r.mine,r.threat,r.possible,r.possible and r.need==1,r.quest~="",r.spy,
        r.fresh,r.low,r.remaining,r.levy,r.war,r.canTier})[filter]
end
local function compare(a,b)
    if tab==7 then
        if a.n~=b.n then return a.n>b.n end
    else
        local fa,fb=not not pref.fav[a.id],not not pref.fav[b.id]
        if fa~=fb then return fa end
        if sort==1 and a.kind~=b.kind then return a.kind<b.kind end
        if sort==3 then
            local x=a.canSend and not a.mine and a.need or 999
            local y=b.canSend and not b.mine and b.need or 999
            if x~=y then return x<y end
        end
        if sort==4 and a.tokens~=b.tokens then return a.tokens>b.tokens end
        if sort==5 and a.threat~=b.threat then return a.threat end
    end
    return a.name<b.name
end

local function fill(line,r)
    line.data=r
    if tab==7 then
        label(line[1],"")
        label(line[2],r.name)
        label(line[3],r.n)
        label(line[4],r.envoys)
        for k=5,7 do
            local a,b
            if k==5 then a,b="SCIENTIFIC","RELIGIOUS" elseif k==6 then a,b="MILITARISTIC","INDUSTRIAL"
            else a,b="TRADE","CULTURE" end
            label(line[k],(r.types[a] or 0).." / "..(r.types[b] or 0),M.types[a].." / "..M.types[b])
        end
        return
    end
    label(line[1],pref.fav[r.id] and "[COLOR_Yellow]★[ENDCOLOR]" or "☆","Закрепить вверху")
    label(line[2],r.name,r.name.." · "..r.kind.."[NEWLINE]"..r.bonus.."[NEWLINE]ЛКМ — карточка, ПКМ — на карте")
    local target=r.war and "[COLOR_Civ6Red]Война[ENDCOLOR]" or r.mine and
        ((r.threat and "[COLOR_Civ6Red]" or "[COLOR_Green]").."+"..r.margin.."[ENDCOLOR]") or
        (r.canSend and r.need>0 and ((r.possible and "[COLOR_Yellow]" or "").."≈ "..r.need..(r.possible and "[ENDCOLOR]" or "")) or "—")
    local goal="Не хватает влияния: "..r.gap..". Отправок по оценке: "..r.need..
        ".[NEWLINE]Учтены видимое влияние, Дипломатическая лига, известное сдерживание и Амани. Особые бонусы могут изменить расчёт."
    if r.partial then
        target=r.war and target or "≥ "..r.need.." *"
        if r.mine then target="Запас ≤ "..r.margin.." *" end
        goal="Только знакомые соперники. Скрытые очки не учитываются. Итог может измениться."
    end
    if r.canTier then goal=goal.."[NEWLINE]Хватает послов до бонуса за "..r.nextTier.." влияния по оценке." end
    local values,tips
    if tab==1 then
        values={r.kind,r.owner,r.tokens,r.rivals,target}
        tips={[3]=r.tiers.."[NEWLINE]"..goal,[5]=goal}
    elseif tab==2 then
        local a,b=pref.pins[1],pref.pins[2]
        local top=0
        for id,v in pairs(r.influence) do if id~=me and id~=a and id~=b then top=math.max(top,v) end end
        values={r.owner,r.tokens,r.influence[a] or "—",r.influence[b] or "—",top}
        tips={[2]=goal,[5]="Максимум среди остальных знакомых держав"}
    elseif tab==3 then
        local levels={}
        for _,v in ipairs({1,3,6}) do levels[#levels+1]=r.tokens>=v and "[COLOR_Green]"..v.."[ENDCOLOR]" or tostring(v) end
        values={r.kind,table.concat(levels," / "),r.disabled and "Отключён" or r.mine and "Ваш" or r.owner,r.bonus,r.link}
        tips={[2]=r.tiers,[4]=r.bonus}
    elseif tab==4 then
        values={r.owner,r.strategic,r.lux,r.owned,r.risk}
        tips={[2]=r.stockInfo,[3]=r.stockInfo,[4]=r.stockInfo,[5]="Возможный дефицит без добычи ГГ: "..r.risk}
    elseif tab==5 then
        values={r.owner,r.war and "Война" or "Мир",r.remaining and "Активна" or r.levy and "Доступна" or "—",
            r.cost and r.cost.." [ICON_Gold]" or "—",r.remaining and r.remaining.." ост." or r.mine and r.duration.." ход." or "—"}
        tips={[2]=r.war and "Военная помощь невозможна" or help[5],[3]=r.threat and "Под угрозой потеря сюзеренитета" or ""}
    else
        values={r.quest,r.spy or "",r.amani or "",r.link,r.tokens}
        tips={[1]=r.questInfo,[5]=r.tiers}
    end
    for k=1,5 do label(line[k+2],values[k],tips[k]) end
end
render=function()
    if not shown or not state then return end
    local opts=choices()
    if not opts[extra] then extra=1 end
    local query=Locale.ToLower(C.Search:GetText() or "")
    local result={}
    for _,r in pairs(tab==7 and state.world or state.rows) do
        if (tab==7 or match(r,opts[extra])) and (r.search or Locale.ToLower(r.name)):find(query,1,true) then
            result[#result+1]=r
        end
    end
    table.sort(result,compare)
    for k,c in ipairs(tabs) do c.Cell:SetDisabled(k==tab) end
    for _,control in ipairs({C.Filter,C.Extra,C.Fav,C.Sort}) do control:SetDisabled(tab==7) end
    C.FilterText:SetText(modes[filter])
    C.Filter:SetToolTipString("ЛКМ вперёд, ПКМ назад · "..table.concat(modes,", "))
    C.ExtraText:SetText(opts[extra].name)
    C.Extra:SetToolTipString(opts[extra].name.." · ЛКМ вперёд, ПКМ назад")
    C.SortText:SetText(orders[sort])
    C.FavText:SetText(star and "★ Только мои" or "☆ Избранное")
    C.NoteText:SetText(pref.notify and "Сигналы: вкл." or "Сигналы: выкл.")
    for i,c in ipairs(head) do
        local pinning=tab==2 and (i==5 or i==6)
        local s=pinning and (state.names[pref.pins[i-4]] or "—") or headings[tab][i]
        label(c,s,pinning and s.." · Сменить державу" or nil)
    end
    local pages=math.max(1,math.ceil(#result/9))
    page=math.min(page,pages)
    C.Page:SetText(page.." / "..pages.." · "..#result)
    C.Prev:SetDisabled(page==1)
    C.Next:SetDisabled(page==pages)
    C.Empty:SetHide(#result~=0)
    for i,line in ipairs(rows) do
        local r=result[(page-1)*9+i]
        line.Line:SetHide(not r)
        line.data=nil
        if r then fill(line,r) end
    end
    C.Rows:CalculateSize()
    C.Summary:SetText(string.format("Известно %d   ·   Наши %d   ·   Под угрозой %d   ·   Доступно %d   ·   Задания %d",
        #state.rows,state.count,state.rivals,state.ready,state.quests))
    C.Foot:SetText("Влияние "..state.total.."    ·    Свободных послов "..state.free..
        "    ·    До пополнения: "..(state.turns or "—").." ход.    ·    ЛКМ — карточка, ПКМ — карта")
    notice(help[tab])
end

close=function()
    shown=false
    C.Window:SetHide(true)
end
local function resetLocal()
    close()
    C.Alert:SetHide(true)
    ttl,dirty,state,me=0,nil,nil,nil
end
update=function()
    local id=Game.GetLocalPlayer()
    if id~=me then resetLocal() end
    local api=ExposedMembers.BBC_CityPanel
    if not api or id<0 then resetLocal() return end
    me,pref=id,localSettings(id)
    state=M.snapshot(id,api)
    if not state then close() return end
    for i=1,2 do
        if not state.names[pref.pins[i]] then pref.pins[i]=nil pin(i) end
    end
    local news
    history[id],news=M.changes(state,history[id] or {})
    render()
    if #news>0 and pref.notify then
        messages[id]=table.concat(news,"[NEWLINE]")
        C.News:SetText(news[1]..(#news>1 and "  (+"..(#news-1)..")" or ""))
        C.Alert:SetToolTipString(messages[id])
        if shown then notice(table.concat(news,"   ·   "))
        else ttl=12 C.Alert:SetHide(false) end
    end
end
open=function()
    if shown then close() return end
    ContextPtr:SetHide(false)
    tab=1
    if Game.GetLocalPlayer()~=me then resetLocal() me=Game.GetLocalPlayer() end
    C.News:SetText("Обзор ГГ · загрузка данных городов-государств…")
    C.Alert:SetHide(false)
    ttl=8
    update()
    if not state then
        C.News:SetText("Обзор ГГ недоступен. Проверьте загрузку панели городов-государств.")
        C.Alert:SetHide(false)
        ttl=8
        return
    end
    C.Alert:SetHide(true)
    C.Window:SetHide(false)
    shown=true
    resetFilters()
    if messages[me] then notice(messages[me]:gsub("%[NEWLINE%]","   ·   ")) messages[me]=nil end
end
local function switch(f)
    if pending() then return end
    close()
    f()
end
click(C.Send,function() switch(function() ExposedMembers.BBC_CityPanel.envoys() end) end)
click(C.Spies,function() switch(function()
    LuaEvents.PartialScreenHooks_CloseCityStates()
    LuaEvents.PartialScreenHooks_OpenEspionage()
end) end)
click(C.Close,close)
click(C.Alert,open)
click(C.Prev,function() page=math.max(1,page-1) render() end)
click(C.Next,function() page=page+1 render() end)
click(C.Filter,function() filter=cycle(filter,#modes) page=1 render() end)
C.Filter:RegisterCallback(Mouse.eRClick,function() filter=filter==1 and #modes or filter-1 page=1 render() end)
click(C.Sort,function() sort=cycle(sort,#orders) page=1 render() end)
click(C.Fav,function() star=not star page=1 render() end)
click(C.Extra,function() extra=cycle(extra,#choices()) page=1 render() end)
C.Extra:RegisterCallback(Mouse.eRClick,function() extra=extra==1 and #choices() or extra-1 page=1 render() end)
click(C.Reset,resetFilters)
click(C.Update,update)
click(C.Notes,function()
    pref.notify=not pref.notify
    if not pref.notify then messages[me]=nil end
    render()
end)
C.Search:RegisterStringChangedCallback(function() page=1 render() end)
-- Anchor outside the list, below the ribbon. The list owns visibility and
-- slides the button away with it. Keep the dashboard above the side panel.
-- Shared favorites are per local player, like the full BBC dashboard.
local side
local function attachList(api,panel)
    if not api or not api.controls or side then return end
    local ui=api.controls
    local bar=build("BBC_SideList",panel)
    side=bar
    local kinds={"","SCIENTIFIC","CULTURE","RELIGIOUS","MILITARISTIC","INDUSTRIAL","TRADE"}
    local names={"Все типы","Научные","Культурные","Религиозные","Военные","Промышленные","Торговые"}
    local orders={"По названию","Послы ↓","Послы ↑"}
    local bonus,kind,order,owner=false,1,1,nil
    local offsets,labels={},{}
    local function remember()
        local scroll=bonus and bar.Items or ui.CityStateScroll
        offsets[bonus]=scroll:GetScrollValue()
    end
    local function redraw(reset)
        local id=Game.GetLocalPlayer()
        if not api.rows or id<0 or api.owner~=id then return end
        if id~=owner then
            owner,bonus,kind,order,offsets=id,false,1,1,{}
            bar.Find:SetText("")
        end
        -- Reserve space before processing any row. CQUI restores the split
        -- view on every envoy refresh, even after the tabs are mounted.
        bar.CitiesLabel:SetText("Города")
        bar.BenefitsLabel:SetText("Бонусы")
        bar.Cities:SetDisabled(not bonus)
        bar.Benefits:SetDisabled(bonus)
        bar.SortByLabel:SetText(orders[order])
        bar.KindLabel:SetText(names[kind])
        ui.BonusArea:SetHide(true)
        ui.CityStateScroll:SetHide(bonus)
        bar.Items:SetHide(not bonus)
        local scroll=bonus and bar.Items or ui.CityStateScroll
        local stack=bonus and bar.Lines or ui.CityStateStack
        if not bonus then scroll:SetOffsetVal(12,232) end
        scroll:SetSizeY(math.max(60,panel:GetSizeY()-232-(ui.ConfirmFrame:IsHidden() and 16 or 80)))
        local fav=localSettings(id).fav
        local query=Locale.ToLower(bar.Find:GetText() or "")
        local visible,index={},{}
        for _,entry in ipairs(api.rows) do
            local d,row=entry.data,entry.ui
            local key=d.iPlayer
            local match=(kind==1 or kinds[kind]==d.Type) and Locale.ToLower(entry.name):find(query,1,true)
            row.CityStateBase:SetHide(not match)
            if match then visible[#visible+1]=entry end
            -- Mark a one-token gap using the same publicly displayed threshold as GS.
            local near=d.isAlive and d.CanReceiveTokensFrom and not d.isAtWar
                and not d.isBonusSuzerain and d.SuzerainTokensNeeded==d.Tokens+1
            local prefix=(fav[key] and "[COLOR_Yellow]★[ENDCOLOR] " or "")..
                (near and "[COLOR_Green]+1[ENDCOLOR] " or "")
            local title=Locale.ToUpper(entry.name)
            if not d.isAlive then title=title.." ("..Locale.Lookup("LOC_CITY_STATES_DESTROYED")..")" end
            -- The standalone BBC context does not inherit CQUI's SupportFunctions.
            row.NameLabel:SetTruncateWidth(row.NameButton:GetSizeX()-12)
            row.NameLabel:SetText(prefix..title)
            row.NameButton:SetToolTipString(title.."[NEWLINE]ПКМ — "..(fav[key] and "открепить" or "закрепить вверху")..
                (near and "[NEWLINE]+1 до порога сюзеренства по текущим данным" or ""))
            row.NameButton:RegisterCallback(Mouse.eRClick,function()
                fav[key]=not fav[key]
                redraw(true)
            end)
        end
        table.sort(visible,function(a,b)
            local x,y=a.data,b.data
            local fa,fb=not not fav[x.iPlayer],not not fav[y.iPlayer]
            if fa~=fb then return fa end
            if order~=1 and x.Tokens~=y.Tokens then
                if order==2 then return x.Tokens>y.Tokens end
                return x.Tokens<y.Tokens
            end
            if a.name~=b.name then return a.name<b.name end
            return x.iPlayer<y.iPlayer
        end)
        for i,e in ipairs(visible) do index[tostring(e.ui.CityStateBase)]=i end
        ui.CityStateStack:SortChildren(function(a,b)
            return (index[tostring(a)] or 999)<(index[tostring(b)] or 999)
        end)
        -- Reuse earned bonus descriptions even on turns with no spare envoy.
        local count=0
        if bonus then
            for _,e in ipairs(visible) do
                local d=e.data
                local lines={}
                for _,tier in ipairs({1,3,6,"Suzerain"}) do
                    local detail=d.Bonuses[tier]
                    if d["isBonus"..tier] and detail then
                        lines[#lines+1]=(detail.Title or "").."  "..(detail.Details or "")
                    end
                end
                if #lines>0 then
                    count=count+1
                    local label=labels[count] or build("BBC_SideBenefit",bar.Lines).Description
                    labels[count]=label
                    label:SetHide(false)
                    label:SetText("[COLOR_Yellow]"..e.name.."[ENDCOLOR][NEWLINE]"..table.concat(lines,"[NEWLINE]"))
                end
            end
        end
        for i=count+1,#labels do labels[i]:SetHide(true) end
        bar.CitiesLabel:SetText("Города ("..#visible..")")
        bar.EmptyList:SetText(bonus and "Нет полученных бонусов" or "Города не найдены")
        bar.EmptyList:SetHide((bonus and count or #visible)>0 or #api.rows==0)
        stack:CalculateSize()
        scroll:CalculateSize()
        scroll:CalculateInternalSize()
        if reset then offsets={} end
        scroll:SetScrollValue(offsets[bonus] or 0)
    end
    local function flip()
        remember()
        bonus=not bonus
        redraw()
    end
    click(bar.Cities,flip)
    click(bar.Benefits,flip)
    click(bar.SortBy,function() order=order%#orders+1 redraw(true) end)
    click(bar.Kind,function() kind=kind%#kinds+1 redraw(true) end)
    bar.Kind:RegisterCallback(Mouse.eRClick,function() kind=(kind-2)%#kinds+1 redraw(true) end)
    bar.FindLabel:SetText("Поиск")
    bar.ClearLabel:SetText("Сброс")
    bar.Cities:SetToolTipString("ПКМ по названию закрепляет город. +1 — до сюзеренства один посол.")
    bar.Find:RegisterStringChangedCallback(function() redraw(true) end)
    click(bar.Clear,function() kind,order=1,1 bar.Find:SetText("") redraw(true) end)
    api.renderList=function() remember() redraw() end
    if api.rows then redraw() end
end
local launcher={}
local function mount()
    dirty=0.5
    if launcher.Hook then
        if not side then attachList(ExposedMembers.BBC_CityPanel,launcher.panel) end
        return
    end
    local panel=ContextPtr:LookUpControl("/InGame/CityStates/ListOfCityStates")
    if not panel then return end
    local screens=ContextPtr:LookUpControl("/InGame/Screens")
    if screens then ContextPtr:ChangeParent(screens) end
    ContextPtr:BuildInstanceForControl("BBC_CSLauncher",launcher,panel)
    launcher.panel=panel
    click(launcher.Hook,open)
    attachList(ExposedMembers.BBC_CityPanel,panel)
end
-- Batch simultaneous envoy changes. No map scans on idle frames.
local function schedule() dirty=0.35 end
local function beginTurn() resetLocal() mount() schedule() end
local subscriptions={
    {Events.LoadGameViewStateDone,mount},{Events.LocalPlayerTurnBegin,beginTurn},
    {Events.LocalPlayerTurnEnd,resetLocal},{Events.InfluenceChanged,schedule},
    {Events.InfluenceGiven,schedule},{Events.QuestChanged,schedule},
    {Events.DiplomacyStatement,function(from,to)
        if me and (from==me or to==me) then close() end
    end}
}
for _,pair in ipairs(subscriptions) do pair[1].Add(pair[2]) end
ContextPtr:SetUpdate(function(dt)
    if dirty then
        dirty=dirty-dt
        if dirty<=0 then
            dirty=nil
            local player=Players[Game.GetLocalPlayer()]
            if player and player:IsTurnActive() then update() end
        end
    end
    if ttl and ttl>0 then ttl=ttl-dt if ttl<=0 then C.Alert:SetHide(true) end end
end)
ContextPtr:SetInputHandler(function(e)
    if shown and e:GetMessageType()==KeyEvents.KeyUp and e:GetKey()==Keys.VK_ESCAPE then close() return true end
    return false
end,true)
-- Other BBC panels open this view without simulating a click or toggling it closed.
local function fromPanel()
    if not shown then open() end
end
ExposedMembers.BBC_OpenCities=fromPanel
ContextPtr:SetShutdown(function()
    local api=ExposedMembers.BBC_CityPanel
    if side and api then api.renderList=nil end
    if ExposedMembers.BBC_OpenCities==fromPanel then ExposedMembers.BBC_OpenCities=nil end
    for _,pair in ipairs(subscriptions) do pair[1].Remove(pair[2]) end
    resetLocal()
end)
print("BBC 2.8 city dashboard ready")
