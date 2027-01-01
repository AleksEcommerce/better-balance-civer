-- 2.13 estimates. Report one dimension at a time; never add unlike yields.
local M=BBCGovernors
M.strategies={"Наука","Культура","Производство","Золото","Вера","Оборона","Дипломатия","Развитие"}
M.units={"науки","культуры","производства","золота","веры","обороны","послов","пищи"}
M.defaults={EDUCATOR=1,RESOURCE_MANAGER=3,BUILDER=3,MERCHANT=4,CARDINAL=5,DEFENDER=6,AMBASSADOR=7,GOVERNOR_IBRAHIM=3}
local function fmt(n) return n and (string.format("%.1f",n):gsub("%.0$","")) or "—" end
M.fmt=fmt
local function number(n) return n and (n>0 and "+" or "")..fmt(n) or "—" end
M.signed=number
local function contains(k,word) return k:find(word,1,true)~=nil end
function M.effect(g,r,extra,all)
    local function on(k) return g.active[k] or extra==k or all end
    local function amount(k) return on(k) and M.amount(k) or 0 end
    local function percent(k) return amount(k)/100 end
    local e={}
    if not r then return e end
    if r.kind=="minor" and g.role=="AMBASSADOR" then
        local factor=1+percent("AMBASSADOR_PUPPETEER")
        e[7]=(r.base+M.amount("AMBASSADOR_MESSENGER"))*factor-r.base
        return e
    end
    if r.kind~="home" then return e end
    local current=g.est and r.assigned==g.id
    if g.role=="EDUCATOR" then
        -- Approximate the counterfactual base by removing this governor's
        -- existing flat and percentage components from the displayed yield.
        local function pingala(y,k)
            local bonus=percent("EDUCATOR_LIBRARIAN")
            local raw=y
            if current then
                raw=raw/(1+(g.active.EDUCATOR_LIBRARIAN and M.amount("EDUCATOR_LIBRARIAN")/100 or 0))
                if g.active[k] then raw=raw-r.pop*M.amount(k) end
            end
            return math.max(0,raw)*bonus+r.pop*amount(k)*(1+bonus)
        end
        e[1]=pingala(r.science,"EDUCATOR_RESEARCHER")
        e[2]=pingala(r.culture,"EDUCATOR_CONNOISSEUR")
        e[3]=r.space and r.prod*percent("EDUCATOR_SPACE_INITIATIVE") or 0
        e.gpp=r.gpp*percent("EDUCATOR_GRANTS")
    elseif g.role=="RESOURCE_MANAGER" then
        e[3]=(on("RESOURCE_MANAGER_VERTICAL_INTEGRATION") and r.regional or 0)
            +(on("RESOURCE_MANAGER_INDUSTRIALIST") and r.industrial or 0)
        e[8]=math.max(0,r.food)*percent("RESOURCE_MANAGER_SURPLUS_LOGISTICS")
    elseif g.role=="MERCHANT" then
        local adj=r.adj
        if current and g.active.MERCHANT_HARBORMASTER then adj=adj/(1+M.amount("MERCHANT_HARBORMASTER")/100) end
        e[4]=r.pop*amount("MERCHANT_TAX_COLLECTOR")+r.passing*amount("MERCHANT_LAND_ACQUISITION")
            +adj*percent("MERCHANT_HARBORMASTER")+r.natural*amount("MERCHANT_FORESTRY_MANAGEMENT")
            +r.green*amount("MERCHANT_RENEWABLE_ENERGY")
    elseif g.role=="CARDINAL" then
        e[5]=r.districts*M.bishop* (on("CARDINAL_BISHOP") and 1 or 0)
    elseif g.role=="DEFENDER" then
        e[6]=amount("REDOUBT")
        e[3]=r.nuclear and r.prod*percent("EDUCATOR_ARMS_RACE_PROPONENT") or 0
    elseif g.role=="BUILDER" then
        e[3]=r.zoning and r.prod*percent("ZONING_COMMISSIONER") or 0
    elseif g.role=="GOVERNOR_IBRAHIM" then
        e[3]=r.military and r.prod*percent("PASHA") or 0
    elseif contains(g.role,"LOCAL_SOVIETS") then
        e[4]=r.passing*amount("STR_UKRAINE_NESTOR_MAKHNO_LIBERTARIAN_THOUGHT_1C")
    end
    return e
end

function M.describe(g,r,all)
    local e=M.effect(g,r,nil,all)
    local info={r.name.." • "..g.name}
    local function line(t) table.insert(info,t) end
    local function on(k) return g.active[k] or all end
    if r.kind=="minor" then
        line("Влияние сейчас "..r.tokens.." • среди знакомых "..r.high.." • без Амани ≈ "..r.base)
        line("С Амани ≈ "..r.after..(r.partial and " • неполные данные" or " • экономия обычных отправок ≈ "..(r.without-r.need)))
        if r.loss then line("Уход Амани может лишить нас сюзеренитета") end
        line(r.goods or "") line(r.bonus or "")
    elseif r.kind=="home" then
        line("Население "..r.pop.." • постройка "..r.build.." • производство "..fmt(r.prod))
        line("Наука "..fmt(r.science).." • культура "..fmt(r.culture).." • золото "..fmt(r.gold).." • вера "..fmt(r.faith))
        if g.role=="EDUCATOR" then
            line("Базовые очки великих людей "..r.gpp.." • дополнительно ≈ "..number(e.gpp))
            line("Произведения для куратора "..r.works.." • туризм произведений "..fmt(r.tourism))
            line(r.space and "Космический проект" or "Космический проект не строится")
        elseif g.role=="RESOURCE_MANAGER" then
            line("Сбор и вырубка • действий до "..r.harvest.." • база без масштабирования • "..r.harvestInfo.." • бонус "..(on("RESOURCE_MANAGER_GROUNDBREAKER") and M.amount("RESOURCE_MANAGER_GROUNDBREAKER") or 0).."%")
            line("Внутренних путей сюда "..r.internal.." • избыток пищи "..fmt(r.food))
            line("Электростанция • "..(r.plant or "нет").." • повторных региональных зданий "..r.extras.." • база ≈ "..r.regional)
            if on("RESOURCE_MANAGER_EXPEDITION") then line("Поселенцы без расхода населения") end
        elseif g.role=="MERCHANT" then
            line("Известные иностранные пути через центр "..r.passing.." • золото районов "..r.adj)
            line("Обрабатываемые особенности без улучшений "..r.natural.." • возобновляемые источники "..r.green)
            if on("MERCHANT_CONTRACTOR") then line("Покупка районов за золото") end
        elseif g.role=="BUILDER" then
            line("Вода "..r.water.." • рыбные хозяйства "..r.fish.." • парки "..r.parks.." • поймы и вулканические клетки "..r.hazard)
            line("Для «Гидротехники» • жильё +"..r.housing.." • довольство +"..r.amenity)
            if on("BUILDER_GUILDMASTER") then line("Дополнительный заряд новых строителей") end
        elseif g.role=="DEFENDER" then
            line("Оборона "..r.defense.." • стены "..r.walls.." • видимые враги в радиусе 3 • "..r.threats)
            line("Подключено / видно • "..r.resourceInfo)
            line("Лагерь "..(r.DISTRICT_ENCAMPMENT and "+" or "—").." • аэродром "..(r.DISTRICT_AERODROME and "+" or "—").." • гавань "..(r.DISTRICT_HARBOR and "+" or "—"))
            if on("DEFENSE_LOGISTICS") then line("Возможная доп. добыча ≈ "..r.resources*M.amount("DEFENSE_LOGISTICS").." при применимости ко всем источникам") end
        elseif g.role=="CARDINAL" then
            line("Районы "..r.districts.." • здания священного места • "..table.concat(r.holy,", "))
            line("Религия • "..(r.religion>0 and Game.GetReligion():GetName(r.religion) or "нет большинства").." • исходящее давление "..fmt(r.pressure))
            line("Покупка апостола сейчас • "..(r.apostle and "да" or "нет"))
            if on("CARDINAL_PATRON_SAINT") then line("Повышение новых апостолов") end
            if on("CARDINAL_DIVINE_ARCHITECT") then line("Покупка районов за веру") end
            line("Видимые соседние города • "..table.concat(r.targets,", "))
        end
        for i,k in ipairs(M.units) do if e[i] then line("≈ "..number(e[i]).." "..k) end end
        line("Лояльность "..fmt(r.loyal).." • "..number(r.rate).."/ход • без базового бонуса ≈ "..number(r.bare))
    end
    for _,a in ipairs(g.promos) do if on(a.key) then line(a.name.." • "..a.desc) end end
    return table.concat(info,"[NEWLINE]")
end

function M.compare(s,g,r,k,all)
    local old=s.by[g.source]
    local displaced=s.gov[r.assigned]
    local gain=M.effect(g,r,nil,all)[k]
    local loss=old and g.est and M.effect(g,old,nil,all)[k] or 0
    local other=displaced and displaced~=g and displaced.est and M.effect(displaced,r)[k] or 0
    if not gain or r.key==g.source then return end
    local delta=gain-loss-other
    local missed=(loss+other)*g.turns
    local pay=delta>0 and math.ceil(missed/delta) or nil
    return gain,loss+other,delta,missed,pay
end
function M.alerts(s,previous,arrival)
    local now,news={},{}
    local function mark(k,text,native)
        now[k]=true
        if not (previous and previous[k]) and not (native and NotificationManager.FindType(native,s.me)) then table.insert(news,text) end
    end
    for _,r in ipairs(s.cities) do
        if r.revolt and r.revolt<=5 then mark("revolt"..r.id,r.name.." • риск восстания через "..r.revolt.." х.") end
    end
    for _,r in ipairs(s.minors) do if r.gain then mark("envoy"..r.owner,"Амани • "..r.name) end end
    for _,g in ipairs(s.list) do
        if g.source and not g.est then now["move"..g.id]=g.source end
        if g.est and arrival and previous and previous["move"..g.id]==g.source and g.source and not (NotificationTypes.GOVERNOR_ESTABLISHED_IN_CITY and NotificationManager.FindType(NotificationTypes.GOVERNOR_ESTABLISHED_IN_CITY,s.me)) then table.insert(news,g.name.." • "..g.city) end
        if g.disabled>0 then mark("spy"..g.id,g.name.." • нейтрализован",NotificationTypes.SPY_ENEMY_NEUTRALIZE_GOVERNOR)
        elseif g.appointed and not g.source then mark("idle"..g.id,g.name.." • без назначения",NotificationTypes.GOVERNOR_IDLE) end
    end
    return now,table.concat(news,"   •   ")
end
