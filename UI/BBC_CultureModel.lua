-- BBC 2.15. Keep the collection local. An empty slot has no work object.
BBCCulture={}
local M=BBCCulture
local function loc(x) return x and Locale.Lookup(x) or "" end
M.loc=loc
local artifact="GREATWORKOBJECT_ARTIFACT"
local art={GREATWORKOBJECT_PORTRAIT=true,GREATWORKOBJECT_LANDSCAPE=true,
    GREATWORKOBJECT_SCULPTURE=true,GREATWORKOBJECT_RELIGIOUS=true}
local names={ART="Искусство",ARTIFACT="Артефакты",CATHEDRAL="Собор",MUSIC="Музыка",
    PALACE="Универсальные",RELIC="Реликвии",WRITING="Литература",HERO="Героические реликвии",PRODUCT="Продукция"}
local db
local function init()
    if db then return end
    db={faith={},extra={},curator={},rules={},valid={},works={},culture={},buildings={}}
    -- The promotion's legacy internal name still says MERCHANT in GS.
    local links={}
    for r in GameInfo.GovernorPromotionModifiers() do
        if r.GovernorPromotionType=="GOVERNOR_PROMOTION_MERCHANT_CURATOR" then links[r.ModifierId]={} end
    end
    for r in GameInfo.ModifierArguments() do
        local pair=links[r.ModifierId]
        if pair then pair[r.Name]=r.Value end
    end
    for _,pair in pairs(links) do
        if pair.GreatWorkObjectType and tonumber(pair.ScalingFactor) then
            db.curator[pair.GreatWorkObjectType]=tonumber(pair.ScalingFactor)/100-1
        end
    end
    for r in GameInfo.GreatWorkModifiers() do
        local tip=GetModifierText(r.ModifierID,"Summary")
        if tip and tip~="" then db.extra[r.GreatWorkType]=(db.extra[r.GreatWorkType] or "").."[NEWLINE]"..loc(tip) end
    end
    for r in GameInfo.GreatWork_ValidSubTypes() do
        local k=r.GreatWorkSlotType
        db.valid[k]=db.valid[k] or {}
        db.valid[k][r.GreatWorkObjectType]=true
    end
    for r in GameInfo.GreatWork_YieldChanges() do
        if r.YieldType=="YIELD_FAITH" then db.faith[r.GreatWorkType]=r.YieldChange end
        if r.YieldType=="YIELD_CULTURE" then db.culture[r.GreatWorkType]=r.YieldChange end
    end
    for d in GameInfo.GreatWorks() do
        local k=d.GreatPersonIndividualType
        if k then
            db.works[k]=db.works[k] or {}
            table.insert(db.works[k],d)
        end
    end
    for r in GameInfo.Building_GreatWorks() do
        db.rules[r.BuildingType]=r
        db.buildings[r.GreatWorkSlotType]=db.buildings[r.GreatWorkSlotType] or {}
        local d=GameInfo.Buildings[r.BuildingType]
        if d then table.insert(db.buildings[r.GreatWorkSlotType],loc(d.Name)) end
    end
end
function M.slotName(k)
    local short=k:gsub("^GREATWORKSLOT_","")
    return names[short] or short
end
function M.work(d,id,me)
    init()
    local kind=d.GreatWorkObjectType
    local obj=GameInfo.GreatWorkObjectTypes[kind]
    local author=d.GreatPersonIndividualType and GameInfo.GreatPersonIndividuals[d.GreatPersonIndividualType]
    local name=loc(d.Name)
    local w={id=id,name=name,kind=kind,key=d.GreatWorkType,genre=obj and loc(obj.Name) or kind,
        who=d.GreatPersonIndividualType,by=author and loc(author.Name) or "",group=kind,
        faith=db.faith[d.GreatWorkType] or 0,extra=db.extra[d.GreatWorkType] or "",
        culture=db.culture[d.GreatWorkType] or 0,tour=d.Tourism or 0}
    if kind==artifact then
        local era=d.EraType and GameInfo.Eras[d.EraType]
        w.genre=era and loc(era.Name) or "Эпоха неизвестна"
        w.group=d.EraType
        w.who=id and Game.GetGreatWorkPlayer(id)
        if w.who and w.who<0 then w.who=nil end
        local origin=w.who
        w.by="Происхождение скрыто"
        local anon=GameConfiguration.GetValue("GAMEMODE_ANONYMOUS")
        if origin and origin>=0 and PlayerConfigurations[origin] and
            (origin==me or ((not anon or anon==0) and Players[me]:GetDiplomacy():HasMet(origin))) then
            w.by=loc(PlayerConfigurations[origin]:GetCivilizationShortDescription())
        end
    end
    return w
end

-- Largest compatible subset, not necessarily the subset containing slot zero.
function M.score(b)
    if not b.museum then return 0,"",{} end
    local groups,best,label,used={},0,"",{}
    for _,a in ipairs(b.slots) do
        local w=a.w
        if w and w.group and w.who and ((b.museum=="art" and art[w.kind]) or (b.museum=="dig" and w.kind==artifact)) then
            local g=groups[w.group] or {n=0}
            groups[w.group]=g
            if not g[w.who] then
                g[w.who]=true
                g.n=g.n+1
                if g.n>best then best,label,used=g.n,w.genre,g end
            end
        end
    end
    return best,label,used
end
function M.read(id,pins)
    init()
    local s={me=id,turn=Game.GetCurrentGameTurn(),cities={},rooms={},slots={},by={},works={},cap={},count=0,free=0}
    local player=Players[id]
    for _,city in player:GetCities():Members() do
        if city:GetOwner()==id then
            local c={name=loc(city:GetName()),id=city:GetID(),curator=0,faith=0,culture=0,tour=0,base=0,bt=0,n=0,free=0,theme=0,risk=0,lines={}}
            local promotion=GameInfo.GovernorPromotions.GOVERNOR_PROMOTION_MERCHANT_CURATOR
            local gov=promotion and player:GetGovernors():GetAssignedGovernor(city)
            c.hasCurator=gov and gov:IsEstablished() and gov:HasPromotion(promotion.Hash)
            local built=city:GetBuildings()
            for d in GameInfo.Buildings() do
                local i=d.Index
                local n=built:HasBuilding(i) and built:GetNumGreatWorkSlots(i)
                if n and n>0 then
                    local b={i=i,city=c,name=loc(d.Name),key=c.id.."/"..i,slots={},full=true,
                        themed=built:IsBuildingThemedCorrectly(i),damaged=built:IsPillaged(i)}
                    if d.BuildingType=="BUILDING_MUSEUM_ART" then b.museum="art"
                    elseif d.BuildingType=="BUILDING_MUSEUM_ARTIFACT" then b.museum="dig" end
                    local y=built:GetBuildingYieldFromGreatWorks(GameInfo.Yields.YIELD_CULTURE.Index,i) or 0
                    local t=(built:GetBuildingTourismFromGreatWorks(false,i) or 0)+(built:GetBuildingTourismFromGreatWorks(true,i) or 0)
                    if GameInfo.Yields.YIELD_FAITH then c.faith=c.faith+(built:GetBuildingYieldFromGreatWorks(GameInfo.Yields.YIELD_FAITH.Index,i) or 0) end
                    c.culture,c.tour=c.culture+y,c.tour+t
                    if b.themed then c.theme=c.theme+1 end
                    table.insert(c.lines,b.name.." • культура "..y.." • туризм "..t)
                    table.insert(s.rooms,b)
                    for j=0,n-1 do
                        local typ=GameInfo.GreatWorkSlotTypes[built:GetGreatWorkSlotType(i,j)]
                        local k=typ and typ.GreatWorkSlotType or "?"
                        local a={b=b,key=b.key.."/"..j,j=j,kind=k,valid=db.valid[k] or {}}
                        table.insert(b.slots,a)
                        table.insert(s.slots,a)
                        s.by[a.key]=a
                        local cap=s.cap[k] or {free=0,n=0}
                        s.cap[k]=cap
                        cap.n=cap.n+1
                        local idx=built:GetGreatWorkInSlot(i,j)
                        if idx and idx>=0 then
                            local def=GameInfo.GreatWorks[built:GetGreatWorkTypeFromIndex(idx)]
                            if def then
                                local w=M.work(def,idx,id)
                                a.w=w
                                s.works[idx]=a
                                w.pin=pins[idx]
                                c.n,s.count=c.n+1,s.count+1
                                c.curator=c.curator+w.tour*(db.curator[w.kind] or 0)
                                c.base,c.bt=c.base+w.culture,c.bt+w.tour
                                if d.PrereqDistrict=="DISTRICT_THEATER" and (art[w.kind] or w.kind=="GREATWORKOBJECT_WRITING" or w.kind=="GREATWORKOBJECT_MUSIC") then
                                    c.risk=c.risk+1
                                end
                                if art[w.kind] then
                                    local wait=built:GetTurnFromIndex(idx)+(tonumber(GlobalParameters.GREATWORK_ART_LOCK_TIME) or 10)-s.turn
                                    if wait>0 then w.lock=wait.." х." end
                                end
                            else a.unknown=true b.damaged=true end
                        else
                            b.full=false
                            c.free,s.free=c.free+1,s.free+1
                            if not b.damaged then cap.free=cap.free+1 end
                        end
                    end
                    for _,a in ipairs(b.slots) do
                        if a.w and a.w.kind==artifact and not b.full then a.w.lock="Неполный музей" end
                    end
                    b.score,b.genre=M.score(b)
                    -- Do not infer rules for unusual museums or automatic themes.
                    local rule=db.rules[d.BuildingType]
                    local function yes(v) return v==1 or v==true end
                    local normal=rule and ((b.museum=="art" and yes(rule.ThemingUniquePerson) and yes(rule.ThemingSameObjectType)) or
                        (b.museum=="dig" and yes(rule.ThemingUniqueCivs) and yes(rule.ThemingSameEras)))
                    b.bonus=rule and rule.ThemingTourismMultiplier or 0
                    b.standard=normal and n==3 and not b.damaged and not b.themed and b.score<3
                end
            end
            if #c.lines>0 then table.insert(s.cities,c) end
        end
    end
    return s
end

function M.legal(a,b)
    if not a or not b or not a.w or a.b==b.b or a.b.damaged or b.b.damaged then return false end
    if a.w.pin or a.w.lock or not b.valid[a.w.kind] then return false end
    if a.w.kind==artifact and (not b.w or not b.b.full or not a.b.full) then return false end
    if b.w and (b.w.pin or b.w.lock or not a.valid[b.w.kind]) then return false end
    if b.w and b.w.kind==artifact and (not a.b.full or not b.b.full) then return false end
    return not a.b.themed and not b.b.themed
end
local function swap(a,b) a.w,b.w=b.w,a.w end
local function value(b)
    if not b.standard then return 0,0 end
    local n=M.score(b)
    if n<3 then return n,0 end
    local gain=0
    for _,a in ipairs(b.slots) do gain=gain+a.w.tour end
    return 100,gain*(b.bonus or 100)/100
end
-- Greedy, monotone plan. Simulate swaps locally and restore the snapshot.
-- Only the first move is actionable. Re-plan after every engine update.
function M.plan(s)
    local steps={}
    for round=1,math.min(12,#s.slots) do
        local best
        -- Trial swaps are undone. Baselines change only after a chosen move.
        local scores={}
        for _,room in ipairs(s.rooms) do scores[room]=value(room) end
        for _,b in ipairs(s.rooms) do
            if b.standard and scores[b]<100 then
                local before=scores[b]
                for _,src in ipairs(s.slots) do
                    local other=src.b
                    if src.w and not other.themed and (not other.museum or other.standard and scores[other]<100) then
                        local prev=scores[other]
                        for _,dst in ipairs(b.slots) do
                            if M.legal(src,dst) then
                                swap(src,dst)
                                local now,t=value(b)
                                local after,u=value(other)
                                swap(src,dst)
                                local delta=now+after-before-prev
                                local rank=delta*1000+t+u
                                if now>before and delta>0 and (not best or rank>best.rank) then
                                    best={a=src,b=dst,rank=rank,tour=t+u,finished=now==100,
                                        title=src.w.name.." • "..other.city.name.." → "..b.city.name,
                                        note=(dst.w and "Взамен • "..dst.w.name or "В свободную ячейку")..
                                        " • "..b.name.." • "..(now==100 and "комплект" or "совместимо "..now.."/3")}
                                end
                            end
                        end
                    end
                end
            end
        end
        if not best then break end
        table.insert(steps,best)
        swap(best.a,best.b)
    end
    for i=#steps,1,-1 do swap(steps[i].a,steps[i].b) end
    return steps
end
-- A third work can change the promised theme without moving either
-- clicked work. Compare both complete rooms, including empty slots.
local function roomState(room)
    local parts={room.key,tostring(room.bonus),tostring(room.themed),tostring(room.damaged)}
    for _,a in ipairs(room.slots) do
        local w=a.w
        parts[#parts+1]=a.kind
        parts[#parts+1]=w and table.concat({tostring(w.id),tostring(w.key),tostring(w.who),
            tostring(w.group),tostring(w.tour)},":") or "-"
    end
    return table.concat(parts,"/")
end
function M.ticket(s,step)
    local a,b=step.a,step.b
    return {me=s.me,turn=s.turn,src=a.key,dst=b.key,sourceRoom=roomState(a.b),targetRoom=roomState(b.b),id=a.w.id,old=b.w and b.w.id}
end
function M.params(s,t)
    if not t or t.me~=s.me or s.turn~=t.turn then return end
    local a,b=s.by[t.src],s.by[t.dst]
    if not M.legal(a,b) or a.w.id~=t.id or (b.w and b.w.id)~=t.old then return end
    if roomState(a.b)~=t.sourceRoom or roomState(b.b)~=t.targetRoom then return end
    if not b.b.standard or (a.b.museum and not a.b.standard) then return end
    local before=value(a.b)+value(b.b)
    swap(a,b)
    local after=value(a.b)+value(b.b)
    swap(a,b)
    if after<=before then return end
    local P=PlayerOperations
    return {[P.PARAM_PLAYER_ONE]=s.me,[P.PARAM_CITY_SRC]=a.b.city.id,[P.PARAM_CITY_DEST]=b.b.city.id,
        [P.PARAM_BUILDING_SRC]=a.b.i,[P.PARAM_BUILDING_DEST]=b.b.i,[P.PARAM_GREAT_WORK_INDEX]=a.w.id,[P.PARAM_SLOT]=b.j}
end

-- A compatible work is a lead, not a promise that a deal or relocation is legal.
function M.need(s,w,target)
    if not w or not w.who or not w.group then return "" end
    local result={}
    for _,b in ipairs(s.rooms) do
        if (not target or target==b) and b.standard and b.score==2 then
            local _,_,used=M.score(b)
            if not used[w.who] then
                for _,a in ipairs(b.slots) do
                    if a.w and a.w.group==w.group and a.valid[w.kind] then
                        table.insert(result,b.city.name)
                        break
                    end
                end
            end
        end
    end
    return table.concat(result,", ")
end
function M.capacity(k)
    return table.concat(db.buildings[k] or {},", ")
end
-- Match each future work to a distinct compatible slot, including palace slots.
function M.future(s)
    local result={}
    local gp=Game.GetGreatPeople()
    for _,e in ipairs(gp:GetTimeline() or {}) do
        local d=e.Individual and GameInfo.GreatPersonIndividuals[e.Individual]
        local works=d and db.works[d.GreatPersonIndividualType]
        if works and not e.Claimant then
            local occupied,lines={},{}
            local n,helps=0,false
            local function reserve(kind,seen)
                for _,a in ipairs(s.slots) do
                    if not a.w and not a.b.damaged and a.valid[kind] and not seen[a] then
                        seen[a]=true
                        if not occupied[a] or reserve(occupied[a],seen) then occupied[a]=kind return true end
                    end
                end
            end
            for _,work in ipairs(works) do
                local w=M.work(work,nil,s.me)
                if reserve(w.kind,{}) then n=n+1
                else
                    local suggestions={}
                    for slot,types in pairs(db.valid) do
                        if types[w.kind] then
                            for _,name in ipairs(db.buildings[slot] or {}) do table.insert(suggestions,name) end
                        end
                    end
                    if #suggestions>0 then table.insert(lines,"Здания для "..w.genre.." • "..table.concat(suggestions,", ")) end
                end
                local need=M.need(s,w)
                if need~="" then helps=true end
                table.insert(lines,w.name.." • "..w.genre..(need~="" and " • комплект в "..need or ""))
            end
            local p=Players[s.me]:GetGreatPeoplePoints()
            local rate=p:GetPointsPerTurn(e.Class)
            local left=(e.Cost or 0)-p:GetPointsTotal(e.Class)
            local turns=left<=0 and 0 or rate>0 and math.ceil(left/rate)
            table.insert(result,{id=d.Index,name=loc(d.Name),key=d.GreatPersonIndividualType,
                line=loc(d.Name).." • "..(turns and turns.." х." or "∞").." • мест "..n.."/"..#works..(helps and " • поможет музею" or ""),
                tip=table.concat(lines,"[NEWLINE]"),helps=helps,short=n<#works})
        end
    end
    return result
end
function M.alerts(s,prev,future)
    local now,news={},{}
    local function flag(k,text)
        now[k]=text
        if prev and not prev[k] then table.insert(news,text) end
    end
    for id,a in pairs(s.works) do
        local w=a.w
        flag("w"..id,w.name)
        if w.lock then now["l"..id]=true
        elseif prev and prev["l"..id] then table.insert(news,"Можно переместить • "..w.name) end
    end
    for key,text in pairs(prev or {}) do
        if key:sub(1,1)=="w" and not now[key] then table.insert(news,"Выбыло • "..text) end
    end
    for _,b in ipairs(s.rooms) do
        if b.themed then flag("t"..b.key,"Готовая тема • "..b.city.name)
        elseif b.standard and b.score==2 then
            for _,a in ipairs(s.slots) do
                if a.w and not a.b.themed then
                    local fits=false
                    for _,dst in ipairs(b.slots) do
                        if M.legal(a,dst) then
                            swap(a,dst)
                            fits=M.score(b)==3
                            swap(a,dst)
                            if fits then break end
                        end
                    end
                    if fits then flag("m"..b.key,"Комплект доступен • "..b.city.name) break end
                end
            end
        end
    end
    for k,c in pairs(s.cap) do if c.free==0 then flag("c"..k,"Нет мест • "..M.slotName(k)) end end
    for _,f in ipairs(future) do
        if f.short or f.helps then flag("p"..f.key..tostring(f.short)..tostring(f.helps),f.line) end
    end
    return now,table.concat(news,"[NEWLINE]")
end
