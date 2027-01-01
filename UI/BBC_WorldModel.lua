-- BBC 2.12. Snapshots contain plain numbers only. No synchronized state.
BBCWorld={}
local M=BBCWorld
M.victories={"TECHNOLOGY","CULTURE","CONQUEST","RELIGIOUS","DIPLOMATIC","SCORE"}
M.metrics={"Наука","Культура","Вера","Армия","Туризм","Счёт","Технологии","Сюзеренитеты","Дипл. очки","Институты","Города*","Население*","Иностр. туристы","Внутр. туристы","Города веры","Столицы*","Великие • очки","Чудеса • очки","Эпохи • очки","Великие люди","Чудеса*","Текущая эпоха"}
local stages={"EARTH_SATELLITE","MOON_LANDING","MARS_BASE","EXOPLANET_EXPEDITION"}
local categories={CATEGORY_GREAT_PEOPLE=17,CATEGORY_WONDER=18,CATEGORY_ERA_SCORE=19}
local function loc(key) return Locale.Lookup(key) end
function M.anon()
    local a=GameConfiguration.GetValue("GAMEMODE_ANONYMOUS")
    return a==true or a==1
end
function M.known(me,id)
    return id==me or not M.anon() and Players[me]:GetDiplomacy():HasMet(id)
end
function M.capitals(id)
    local own,n,owners=false,0,{}
    local me=Game.GetLocalPlayer()
    local vis=PlayersVisibility[me]
    for _,c in Players[id]:GetCities():Members() do
        if (id==me or (vis and vis:IsVisible(c:GetX(),c:GetY()))) and c:IsOriginalCapital() then
            local old=c:GetOriginalOwner()
            if old==id then own=true
            elseif Players[old] and Players[old]:IsMajor() and M.known(me,old) then
                n=n+1
                owners[old]=true
            end
        end
    end
    return own,n,owners
end
-- Accept only the localized engine header with both integral values. Reject
-- ambiguous separators and inconsistent totals instead of reading arbitrary digits.
function M.forecast(tip,base,count,price)
    if not tip or not price or price<=0 then return end
    local function clean(text)
        return (text:gsub(" ",""):gsub(" ",""):gsub("%s",""))
    end
    local template=clean(Locale.Lookup("LOC_WORLD_RANKINGS_CULTURE_TOURIST_TOOLTIP_HEADER",123,456))
    if not template:find("123",1,true) or not template:find("456",1,true) then return end
    local pattern=template:gsub("(%W)","%%%1"):gsub("123","(%%d+)"):gsub("456","(%%d+)")
    local a,b=clean(tip):match("^"..pattern)
    local rate,total=tonumber(a),tonumber(b)
    if not rate or not total or total<rate then return end
    local mod=base>0 and math.floor(100*rate/base-99.5) or nil
    if rate>0 and total>=count*price and total<(count+1)*price then
        return mod,math.ceil(((count+1)*price-total)/rate)
    end
    return mod
end
local function readPlayer(s,p,full)
    local id=p:GetID()
    local st,c,rel=p:GetStats(),p:GetCulture(),p:GetReligion()
    local cfg=PlayerConfigurations[id]
    local r={id=id,name=loc(cfg:GetCivilizationShortDescription()),team=p:GetTeam(),human=cfg:IsHuman(),
        religion=rel:GetReligionTypeCreated(),majority=rel:GetReligionInMajorityOfCities(),converted=0,details={},projects={},
        distance=st:GetScienceVictoryPoints(),goal=st:GetScienceVictoryPointsTotalNeeded(),speed=st:GetScienceVictoryPointsPerTurn(),
        p:GetTechs():GetScienceYield(),c:GetCultureYield(),rel:GetFaithYield(),
        st:GetMilitaryStrengthWithoutTreasury(),st:GetTourism(),p:GetScore(),st:GetNumTechsResearched(),0,st:GetDiplomaticVictoryPoints(),
        0,0,0,c:GetTouristsTo(),c:GetStaycationers(),st:GetNumCitiesFollowingReligion()}
    r.progress={}
    if full and Game.GetVictoryProgressForTeam then
        for _,k in ipairs(s.enabled) do
            local progress=Game.GetVictoryProgressForTeam("VICTORY_"..k,r.team)
            if type(progress)=="number" then r.progress[k]=progress end
        end
    end
    r.own,r[16],r.captured=M.capitals(id)
    if id==s.me then
        for d in GameInfo.Civics() do if c:HasCivic(d.Index) then r[10]=r[10]+1 end end
    else r[10]=nil end
    for d in GameInfo.ScoringCategories() do
        local score=p:GetCategoryScore(d.Index)
        if categories[d.CategoryType] then r[categories[d.CategoryType]]=score end
        if full and (d.Multiplier>0 or score~=0) then table.insert(r.details,loc(d.Name).." • "..score) end
    end
    for i,k in ipairs(stages) do
        local d=GameInfo.Projects["PROJECT_LAUNCH_"..k]
        r.projects[i]=d and st:GetNumProjectsAdvanced(d.Index)>0 or false
    end
    if (r.projects[4] or r.distance>0) and r.speed>0 and r.goal>r.distance then r.eta=math.ceil((r.goal-r.distance)/r.speed) end
    r[20],r[21],r[22]=0,0,Game.GetEras():GetPlayerCurrentScore(id)
    if full and s.enabled.DIPLOMATIC and st.GetDiplomaticVictoryPointsTooltip then r.dipTip=st:GetDiplomaticVictoryPointsTooltip() end
    r.cities={}
    r.faithCities={}
    for _,city in p:GetCities():Members() do
        if id==s.me or s.vis:IsVisible(city:GetX(),city:GetY()) then
            r[11]=r[11]+1
            r[12]=r[12]+city:GetPopulation()
            for _,index in ipairs(s.wonders) do
                if city:GetBuildings():HasBuilding(index) then r[21]=r[21]+1 end
            end
            if full then
                local religion=city:GetReligion():GetMajorityReligion()
                if religion and religion>0 then
                    r.cities[religion]=(r.cities[religion] or 0)+1
                    if religion==s.localFaith and id~=s.me then table.insert(r.faithCities,loc(city:GetName())) end
                end
            end
        end
    end
    if id~=s.me and r[11]==0 then r[11],r[12],r[21]=nil,nil,nil end
    if full and id~=s.me then
        local localCulture=Players[s.me]:GetCulture()
        r.from=localCulture:GetTouristsFrom(id)
        r.tip=localCulture:GetTouristsFromTooltip(id)
        r.mod,r.next=M.forecast(r.tip,Players[s.me]:GetStats():GetTourism(),r.from,s.price)
        r.border=Players[s.me]:GetDiplomacy():HasOpenBordersFrom(id)
        r.trading=s.routes[id]~=nil
        r.over=localCulture:IsDominantOver(id)
        r.under=c:IsDominantOver(s.me)
    end
    return r
end
function M.read(me,full)
    local alive=PlayerManager.GetAliveMajors()
    local ever=PlayerManager.GetWasEverAliveMajorsCount()
    local s={me=me,turn=Game.GetCurrentGameTurn(),rows={},by={},enabled={},vis=PlayersVisibility[me],
        alive=#alive,ever=ever,price=tonumber(GlobalParameters.TOURISM_TOURISM_TO_MOVE_CITIZEN)*ever,
        dipGoal=tonumber(GlobalParameters.DIPLOMATIC_VICTORY_POINTS_REQUIRED),
        routes=full and not M.anon() and BBCLogistics.read(me,false).by or {}}
    for _,k in ipairs(M.victories) do
        if Game.IsVictoryEnabled("VICTORY_"..k) then table.insert(s.enabled,k) s.enabled[k]=true end
    end
    s.localFaith=Players[me]:GetReligion():GetReligionTypeCreated()
    s.wonders={}
    for d in GameInfo.Buildings() do if d.IsWonder==true or d.IsWonder==1 then table.insert(s.wonders,d.Index) end end
    -- Only the public resolution result, never individual ballots or proposals.
    s.congress={}
    if full and not M.anon() and s.enabled.DIPLOMATIC and Game.GetWorldCongress then
        local wc=Game.GetWorldCongress()
        local review=wc and wc:GetReview(me)
        for _,entry in pairs(review and review.Resolutions or {}) do
            if type(entry)=="table" and entry.Type and entry.ChosenOption then
                local d=GameInfo.Resolutions[entry.Type]
                if d then table.insert(s.congress,loc(d.Name).." • "..loc(entry.ChosenOption)) end
            end
        end
    end
    for _,p in ipairs(alive) do
        if M.known(me,p:GetID()) then
            local r=readPlayer(s,p,full)
            s.by[r.id]=r
            table.insert(s.rows,r)
        end
    end
    for _,entry in ipairs(Game.GetGreatPeople():GetPastTimeline() or {}) do
        local owner=s.by[entry.Claimant]
        if owner then owner[20]=owner[20]+1 end
    end
    for _,p in ipairs(Game.GetPlayers{Alive=true}) do
        if p:IsMinor() and Players[me]:GetDiplomacy():HasMet(p:GetID()) then
            local owner=s.by[p:GetInfluence():GetSuzerain()]
            if owner then owner[8]=owner[8]+1 end
        end
    end
    s.complete=#s.rows==s.alive
    for _,r in ipairs(s.rows) do
        r.missing={}
        r.wars={}
        local dip=Players[r.id]:GetDiplomacy()
        for _,v in ipairs(s.rows) do
            if r.religion>0 and v.majority==r.religion then r.converted=r.converted+1 end
            if r.id~=v.id and dip:IsAtWarWith(v.id) then table.insert(r.wars,v.name) end
            if v.team~=r.team and (not r.need or v[14]>=r.need) then r.need=v[14]+1 r.blocker=v.name end
            if v.id~=r.id and not r.captured[v.id] then table.insert(r.missing,v.name) end
        end
        if not s.complete then r.need,r.blocker=nil,nil end
        if r.need then r.cultureProgress=r[13]/r.need end
        if r.religion>0 then r.religionProgress=r.converted end
        r.left=r.id==me and math.max(0,ever-r[16]-(r.own and 1 or 0)) or nil
    end
    return s
end

function M.new()
    return {turns={},sent={},watch={},alerts=true,pin=true,first=nil}
end
function M.delta(h,r,k,turn,period)
    local before=h.turns[turn-period]
    local old=before and before[r.id] and before[r.id][k]
    if old and r[k] then return r[k]-old,old end
end
function M.capture(s,h)
    local t=s.turn
    h.first=h.first or t
    local snapshot,news={},{}
    local function alert(r,k,message)
        local id=r.id.."/"..k
        if not h.sent[id] and h.alerts then table.insert(news,r.name.." • "..message) end
        h.sent[id]=true
    end
    local function threshold(r,key,level,text)
        if level and level>0 then
            if level==2 then h.sent[r.id.."/"..key.."1"]=true end
            alert(r,key..level,text)
        end
    end
    for _,r in ipairs(s.rows) do
        local values={}
        for i=1,#M.metrics do values[i]=r[i] end
        snapshot[r.id]=values
        local e=s.enabled
        if e.CULTURE and r.need then
            local ratio=r[13]/r.need
            threshold(r,"culture",ratio>=.95 and 2 or ratio>=.8 and 1,"туристы "..r[13].."/"..r.need)
        end
        if e.RELIGIOUS and s.complete and r.religion>0 then
            local ratio=r.converted/s.alive
            threshold(r,"faith",ratio>=.9 and 2 or ratio>=.75 and 1,"обращено "..r.converted.."/"..s.alive)
        end
        if e.DIPLOMATIC and s.dipGoal then
            local n=math.max(0,s.dipGoal-r[9])
            threshold(r,"dip",n<=2 and 2 or n<=5 and 1,"до дипломатической победы "..n)
        end
        if e.CONQUEST and r.id==s.me and r[16]>0 then
            threshold(r,"war",r.left<=1 and 2 or r.left<=3 and 1,"осталось столиц "..r.left)
        end
        if e.TECHNOLOGY and (r.projects[4] or r.distance>0) then
            threshold(r,"space",r.eta and r.eta<=10 and 2 or 1,r.eta and r.eta<=10 and "экспедиция ≈ "..r.eta.." х." or "экспедиция запущена")
        end
        if r.id~=s.me then
            local d,old=M.delta(h,r,4,t,10)
            local key=r.id.."/swing"
            if d and old>0 and math.abs(d)>=100 and math.abs(d)>.30*old and t>=(h.sent[key] or -10)+10 then
                alert(r,"swing"..t,"мощь "..string.format("%+.0f%%",100*d/old).." за 10 х.")
                h.sent[key]=t
            end
            local prev=h.turns[t-1]
            if h.watch[r.id] and prev and prev[r.id] and prev[s.me] and prev[r.id][4]<=prev[s.me][4] and r[4]>s.by[s.me][4] then
                alert(r,"ahead"..t,"обошла нас по военной мощи")
            end
        end
    end
    h.turns[t]=snapshot
    return table.concat(news,"   •   ")
end
