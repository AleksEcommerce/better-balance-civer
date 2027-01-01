-- This panel is built under the game's popup, not queued as another popup.
-- All player operations remain with the native recruitment tab.
function BBCMakePeopleTabs(M,profile)
    local bar,parent,s,stars,tab,pick
    local page,kind,era,state=1,1,1,1
    local rows,classes,eras={},{},{}
    local paint
    local states={"Все статусы","Сейчас","Возможные","У соперников","У вас","Недоступны"}
    -- Civ VI colors are ABGR. Text also identifies each state without color.
    local colors={0,0xFF91EB74,0xFF65D7FF,0xFF888AFF,0xFFFFC479,0xFFB5B5B5}
    local headings={"Все великие люди","Гонка","Избранное"}
    local function build(name,where)
        local result={}
        ContextPtr:BuildInstanceForControl(name,result,where)
        return result
    end
    local function mark(label,n,text)
        label:SetColor(UI.GetColorValueFromHexLiteral(colors[n]))
        label:SetText(text)
    end
    local function status(a)
        if a.owner~=nil then
            return a.owner==s.me and 5 or 4,(s.known[a.owner] or "Неизвестная держава")..
                (a.granted and " · ход "..a.granted or "")
        end
        if a.entry then
            if a.mine and a.mine.blocked then return 6,"Лимит класса" end
            return 2,a.ready and "Доступен найм" or "Текущий кандидат"
        end
        if a.state=="Кандидат" and a.era.Index>=(s.latest[a.class.Index] or -1) then
            return 3,"Возможный кандидат"
        end
        return 6,a.state=="Выбыл" and "Пропущен" or "Вне найма"
    end
    local function eta(r)
        if r.blocked then return "лимит" end
        if not r.turns then return "нет прироста" end
        return r.turns==0 and "порог достигнут" or "≈ "..r.turns.." х."
    end
    local function detail(a)
        bar.GPDetail:SetHide(not a)
        if not a then return end
        bar.GPName:SetText(a.name)
        bar.GPClassEra:SetText(M.loc(a.class.Name).." · "..M.loc(a.era.Name))
        local n,caption=status(a)
        mark(bar.GPStatus,n,caption)
        bar.GPStatus:SetToolTipString(caption)
        bar.GPStarText:SetText(stars[a.key] and "Убрать из избранного" or "В избранное")
        local icon="ICON_"..a.key
        local _,_,texture=IconManager:FindIconAtlas(icon,160)
        if not texture and a.data.Gender then
            icon="ICON_GENERIC_"..a.class.GreatPersonClassType:gsub("_CLASS","_INDIVIDUAL").."_"..a.data.Gender
            texture=select(3,IconManager:FindIconAtlas(icon,160))
        end
        bar.GPArt:SetHide(not texture)
        if texture then bar.GPArt:SetIcon(icon,160) end
        local lines={}
        if tab==2 and a.entry then
            lines[1]="Цель — "..a.entry.Cost.." очк.  ·  "..(a.note or "")
            for _,r in ipairs(a.race) do
                lines[#lines+1]=r.name.."   "..string.format("%g (+%g) · ",r.points,r.rate)..eta(r)
            end
            lines[#lines+1]=""
        end
        lines[#lines+1]=M.description(a)
        bar.GPBio:SetText(table.concat(lines,"[NEWLINE]"))
        bar.GPScroll:CalculateInternalSize()
        bar.GPScroll:SetScrollValue(0)
    end
    local function changeStar(a)
        if not a or not s or s.me~=Game.GetLocalPlayer() then return end
        stars[a.key]=not stars[a.key] or nil
        paint()
    end
    local function control(i)
        if not rows[i] then
            local row=build("BBC_GPRosterRow",bar.GPList)
            rows[i]=row
            row.GPButton:RegisterCallback(Mouse.eLClick,function() pick=row.person.id paint() end)
            row.GPButton:RegisterCallback(Mouse.eRClick,function() changeStar(row.person) end)
        end
        return rows[i]
    end
    paint=function()
        if not s or s.me~=Game.GetLocalPlayer() then return end
        local filtered={}
        local q=Locale.ToLower(bar.GPQuery:GetText() or "")
        for _,a in ipairs(tab==2 and s.live or s.people) do
            if (tab~=3 or stars[a.key]) and (kind==1 or a.class.Index==classes[kind].Index)
                and (era==1 or a.era.Index==eras[era].Index) and (state==1 or state==status(a))
                and Locale.ToLower(a.name):find(q,1,true) then
                filtered[#filtered+1]=a
            end
        end
        local size=math.max(1,math.floor((parent:GetSizeY()-100-168)/36))
        local pages=math.max(1,math.ceil(#filtered/size))
        page=math.min(pages,math.max(1,page))
        local start=(page-1)*size
        local chosen=filtered[start+1]
        for j=start+1,math.min(#filtered,start+size) do
            if filtered[j].id==pick then chosen=filtered[j] end
        end
        pick=chosen and chosen.id
        bar.GPHeading:SetText(headings[tab])
        bar.GPCount:SetText("Найдено  "..#filtered)
        bar.GPClassText:SetText(kind==1 and "Все классы" or M.loc(classes[kind].Name))
        bar.GPEraText:SetText(era==1 and "Все эпохи" or M.loc(eras[era].Name))
        bar.GPStateText:SetText(states[state])
        bar.GPHelp:SetText("ЛКМ — карточка   ·   ПКМ — в избранное")
        bar.GPEmpty:SetHide(#filtered>0)
        bar.GPEmpty:SetText(tab==3 and not next(stars) and "Добавьте людей правой кнопкой на вкладке «Все великие люди»." or "Совпадений нет. Сбросьте фильтры.")
        bar.GPNote:SetText(tab==2 and "Прогноз при текущем приросте очков" or "Будущие кандидаты возможны в любом порядке")
        bar.GPPage:SetText(page.." / "..pages)
        bar.GPPrev:SetDisabled(page==1)
        bar.GPNext:SetDisabled(page==pages)
        for i=1,math.max(#rows,math.min(size,#filtered-start)) do
            local a=i<=size and filtered[start+i]
            local row=control(i)
            row.person=a
            row.GPButton:SetHide(not a)
            if a then
                local n,caption=status(a)
                if tab==2 and a.mine then
                    caption=string.format("%g/%g · ",a.mine.points,a.entry.Cost)..eta(a.mine)
                end
                row.GPWho:SetText((a==chosen and "► " or "")..(stars[a.key] and "★ " or "")..(a.class.IconString or "").." "..a.name)
                row.GPWhen:SetText(M.loc(a.era.Name))
                mark(row.GPResult,n,caption)
                row.GPButton:SetToolTipString(M.description(a).."[NEWLINE]"..caption)
            end
        end
        bar.GPList:CalculateSize()
        detail(chosen)
    end
    local function clear()
        kind,era,state,page,pick=1,1,1,1,nil
        bar.GPQuery:SetText("")
        paint()
    end
    local function init()
        bar=build("BBC_GPRoster",parent)
        bar.GPClass:SetToolTipString("ЛКМ — следующий класс, ПКМ — предыдущий")
        bar.GPEra:SetToolTipString("ЛКМ — следующая эпоха, ПКМ — предыдущая")
        bar.GPState:SetToolTipString("Текущие, возможные, нанятые другими, ваши и выбывшие")
        local function cycle(button,fn)
            local function change(d) fn(d) page=1 paint() end
            button:RegisterCallback(Mouse.eLClick,function() change(1) end)
            button:RegisterCallback(Mouse.eRClick,function() change(-1) end)
        end
        cycle(bar.GPClass,function(d) kind=(kind-1+d)%#classes+1 end)
        cycle(bar.GPEra,function(d) era=(era-1+d)%#eras+1 end)
        cycle(bar.GPState,function(d) state=(state-1+d)%#states+1 end)
        bar.GPQuery:RegisterStringChangedCallback(function() page=1 paint() end)
        bar.GPClear:RegisterCallback(Mouse.eLClick,clear)
        bar.GPNext:RegisterCallback(Mouse.eLClick,function() page=page+1 paint() end)
        bar.GPPrev:RegisterCallback(Mouse.eLClick,function() page=page-1 paint() end)
        bar.GPStar:RegisterCallback(Mouse.eLClick,function() changeStar(s and s.by[pick]) end)
    end
    local function hide()
        if bar then bar.GPBody:SetHide(true) end
        s,stars,pick=nil,nil,nil
    end
    local function show(container,index)
        local id=Game.GetLocalPlayer()
        if id<0 or not Players[id] or not Players[id]:IsMajor() then hide() return false end
        if parent~=container then
            hide()
            parent,rows=container,{}
            init()
        end
        local reset=not s or s.me~=id or tab~=index
        tab,s,stars=index,M.read(id),profile(id).stars
        if reset then
            classes,eras={false},{false}
            local seen,dates={},{}
            for _,a in ipairs(s.people) do
                if not seen[a.class.Index] then classes[#classes+1]=a.class seen[a.class.Index]=true end
                if not dates[a.era.Index] then eras[#eras+1]=a.era dates[a.era.Index]=true end
            end
            clear()
        else paint() end
        bar.GPBody:SetHide(false)
        return true
    end
    return {show=show,hide=hide}
end
