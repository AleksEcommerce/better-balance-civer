-- BBC 2.4. One local query at a time. Never reuse another screen's session.
BBCTrade = {}
local T,D,A = BBCTrade,DealItemTypes,DealProposalAction
local job
local function working(j)
    return DealManager.GetWorkingDeal(DealDirection.OUTGOING,j.me,j.ai)
end
local function valid(d) return d and d:Validate()==DealValidationResult.VALID end
local function empty(me,id)
    if DiplomacyManager.FindOpenSessionID(me,id)~=nil then return false end
    local d=DealManager.GetWorkingDeal(DealDirection.OUTGOING,me,id)
    return not d or d:GetItemCount()==0
end
function T.partners(me)
    local list={}
    local dip=Players[me]:GetDiplomacy()
    for _,p in ipairs(PlayerManager.GetAliveMajors()) do
        local id=p:GetID()
        if id~=me and p:IsAI() and dip:HasMet(id) and not dip:IsAtWarWith(id) and empty(me,id) then
            list[#list+1]=id
        end
    end
    table.sort(list)
    return list
end

-- List only items exposed by the engine's trade rules, including mod resources.
function T.catalog(me,buy)
    local map,list={},{}
    for _,id in ipairs(T.partners(me)) do
        local from,to=buy and id or me,buy and me or id
        local d=DealManager.GetWorkingDeal(DealDirection.OUTGOING,me,id)
        for _,k in ipairs({D.RESOURCES,D.FAVOR,D.GREATWORK,D.AGREEMENTS}) do
            for _,e in ipairs(DealManager.GetPossibleDealItems(from,to,k,d) or {}) do
                local v,name,days,cap,group=e.ForType,nil,0,e.MaxAmount or 1,1
                if k==D.RESOURCES then
                    local r=GameInfo.Resources[v]
                    if r and r.ResourceClassType=="RESOURCECLASS_LUXURY" then
                        name,days,cap,group=Locale.Lookup(r.Name),30,1,2
                    elseif r and r.ResourceClassType=="RESOURCECLASS_STRATEGIC" then
                        name=Locale.Lookup(r.Name)
                    end
                elseif k==D.FAVOR then
                    name,v,group="Дипломатическое влияние",1,3
                elseif k==D.GREATWORK then
                    local w=GameInfo.GreatWorks[e.ForTypeDescriptionID]
                    if w then name,cap,group=Locale.Lookup(w.Name),1,4 end
                elseif e.SubType==DealAgreementTypes.OPEN_BORDERS then
                    name,v,days,cap,group="Открытые границы",e.SubType,30,1,3
                end
                if name and cap>0 then
                    local key=k.."/"..v
                    local item=map[key]
                    if not item then
                        item={k=k,v=v,name=name,days=days,desc=e.ForTypeDescriptionID,group=group,limits={},max=0,key=key}
                        list[#list+1]=item
                        map[key]=item
                    end
                    item.limits[id]=cap
                    item.max=math.max(item.max,cap)
                end
            end
        end
    end
    table.sort(list,function(a,b)
        if a.group~=b.group then return a.group<b.group end
        if a.name==b.name then return a.key<b.key end
        return a.name<b.name
    end)
    return list
end

function T.balance(me,r,reserve)
    local stock=Players[me]:GetResources()
    local key=r.ResourceType
    local n=stock:GetResourceAmount(key)
    local net=stock:GetResourceAccumulationPerTurn(key)+stock:GetResourceImportPerTurn(key)
        +stock:GetBonusResourcePerTurn(key)-stock:GetUnitResourceDemandPerTurn(key)-stock:GetPowerResourceDemandPerTurn(key)
    return n,net,net<0 and 0 or math.max(0,n-reserve)
end

local function gold(d,who,n,days)
    if n==0 then return true end
    local g=d:AddItemOfType(D.GOLD,who)
    if not g then return false end
    g:SetDuration(days)
    if n>g:GetMaxAmount() then return false end
    g:SetAmount(n)
    return g:IsValid()
end
local function build(j,price)
    DealManager.ClearWorkingDeal(DealDirection.OUTGOING,j.me,j.ai)
    local d=working(j)
    if not d then return end
    local x=j.item
    local i=d:AddItemOfType(x.k,j.from)
    if not i then return end
    if x.k==D.AGREEMENTS then i:SetSubType(x.v)
    else
        if x.k~=D.GOLD then i:SetValueType(x.v) end
        if x.k==D.GREATWORK then i:SetSubType(x.desc) end
        i:SetAmount(j.n)
    end
    i:SetDuration(x.days)
    if not i:IsValid() then return end
    if price and not (gold(d,j.to,price.cash,0) and gold(d,j.to,price.rate,30)) then return end
    if valid(d) then return d end
end

-- Whitelist both sides. A counteroffer adding a city, another work or a different
-- quantity is not a quote for the requested lot and must never be accepted.
function T.read(j,d)
    if not valid(d) then return end
    local x=j.item
    local p={ai=j.ai,cash=0,rate=0,n=j.n}
    local found=false
    for i in d:Items() do
        local k,days=i:GetType(),i:GetDuration()
        if not i:IsValid() then return end
        if i:GetFromPlayerID()==j.from then
            if found or k~=x.k or days~=x.days then return end
            if k==D.AGREEMENTS then
                if i:GetSubType()~=x.v then return end
            else
                if k~=D.GOLD and k~=D.FAVOR and i:GetValueType()~=x.v then return end
                if k==D.GREATWORK then
                    if i:GetSubType()~=x.desc then return end
                elseif i:GetAmount()~=j.n then return end
            end
            found=true
        elseif i:GetFromPlayerID()==j.to and k==D.GOLD and (days==0 or days==30) and i:GetAmount()>0 then
            if x.k==D.GOLD and days==x.days then return end
            if days==0 then p.cash=p.cash+i:GetAmount() else p.rate=p.rate+i:GetAmount() end
        else return end
    end
    if found and p.cash+p.rate>0 then return p end
end

local function release(j,except)
    local sid=j.sid
    j.sid=nil
    if sid and sid~=except and DiplomacyManager.FindOpenSessionID(j.me,j.ai)==sid then
        DealManager.ClearWorkingDeal(DealDirection.OUTGOING,j.me,j.ai)
        DiplomacyManager.CloseSession(sid)
    end
end
function T.stop(except)
    local j=job
    job=nil
    if j then release(j,except) end
end
function T.busy() return job~=nil end
function T.sent() return job and job.phase==A.ACCEPTED end
local function finish(j,msg)
    T.stop()
    j.done(j.results,msg)
end
local function advance(j,p)
    if p then j.results[#j.results+1]=p end
    j.phase="next"
    release(j)
end
local function request(j,action)
    j.phase,j.elapsed=action,0
    DealManager.SendWorkingDeal(action,j.me,j.ai)
end
local function nextPartner(j)
    j.ai=table.remove(j.queue,1)
    if not j.ai then
        finish(j,j.confirm and "Условия изменились. Обновите предложения." or "Поиск завершён")
        return
    end
    if not empty(j.me,j.ai) then return end
    j.from,j.to=j.buy and j.ai or j.me,j.buy and j.me or j.ai
    j.phase,j.elapsed=0,0
    j.best,j.lo,j.hi=nil,1,nil
    DiplomacyManager.RequestSession(j.me,j.ai,"MAKE_DEAL")
    -- Some builds allocate the session before delivering its initial event.
    if job==j and j.phase==0 then j.sid=DiplomacyManager.FindOpenSessionID(j.me,j.ai) end
end
function T.start(me,x,n,buy,confirm,done)
    if job or not x or n<1 or n~=math.floor(n) or not Players[me]:IsTurnActive() then return false end
    local q={}
    for _,id in ipairs(T.partners(me)) do
        if (not confirm or (id==confirm.ai and n==confirm.n)) and (not x.limits or (x.limits[id] or 0)>=n) then
            q[#q+1]=id
        end
    end
    job={me=me,item=x,n=n,buy=buy,confirm=confirm,done=done,queue=q,results={},phase="next",turn=Game.GetCurrentGameTurn()}
    return true
end
function T.tick(dt)
    local j=job
    if not j then return end
    if j.me~=Game.GetLocalPlayer() or j.turn~=Game.GetCurrentGameTurn() or not Players[j.me]:IsTurnActive() then
        finish(j,"Поиск остановлен")
    elseif j.phase=="next" then nextPartner(j)
    else
        j.elapsed=j.elapsed+dt
        if j.elapsed>10 then
            if j.phase==A.ACCEPTED then finish(j,"Проверьте сделку в отчёте перед повтором.")
            elseif not j.sid then finish(j,"Нет ответа на запрос переговоров.")
            else advance(j) end
        end
    end
end

-- For gold swaps, INSPECT only. Find the largest acceptable return for the
-- exact amount supplied, within the counterparty's current gold limit.
local function probe(j)
    if j.lo>j.hi then advance(j,j.best) return end
    j.mid=math.floor((j.lo+j.hi)/2)
    local p={cash=0,rate=0}
    p[j.item.days==0 and "rate" or "cash"]=j.mid
    if build(j,p) then request(j,A.INSPECT)
    else j.hi=j.mid-1 probe(j) end
end
function T.route(from,to,s)
    local j=job
    if not j or j.phase=="next" or not s.SessionID or DiplomacyManager.GetKeyName(s.StatementType)~="MAKE_DEAL" then return false end
    if j.sid and s.SessionID~=j.sid then return false end
    if from==j.me and to==j.ai then return j.sid==s.SessionID or j.phase==0 end
    if from~=j.ai or to~=j.me then return false end
    if j.phase==A.ACCEPTED then
        local sub=DiplomacyManager.GetKeyName(s.StatementSubType)
        if sub=="HUMAN_ACCEPT_DEAL" then finish(j,"Сделка заключена")
        elseif sub~="NONE" then finish(j,"Проверьте статус сделки в отчёте.") end
        return true
    end
    if s.RespondingToDealAction~=j.phase then return false end
    if j.phase==0 then
        if s.DealAction==A.PROPOSED and A.PROPOSED~=nil then return false end
        if DiplomacyManager.FindOpenSessionID(j.me,j.ai)~=s.SessionID then return false end
        j.sid=s.SessionID
        local current=working(j)
        if current and current:GetItemCount()>0 then return false end
        local d=build(j,j.confirm)
        if not d then advance(j)
        elseif j.item.k==D.GOLD and not j.confirm then
            local g=d:AddItemOfType(D.GOLD,j.to)
            if not g then advance(j) return true end
            g:SetDuration(j.item.days==0 and 30 or 0)
            j.hi=math.min(100000,g:GetMaxAmount())
            probe(j)
        else request(j,A.INSPECT) end
    elseif j.phase==A.INSPECT then
        if j.confirm then
            local p=T.read(j,working(j))
            if s.DealAction==A.ACCEPTED and p and p.cash==j.confirm.cash and p.rate==j.confirm.rate then
                request(j,A.ACCEPTED)
            else advance(j) end
        elseif j.item.k==D.GOLD then
            if s.DealAction==A.ACCEPTED then
                j.best=T.read(j,working(j))
                j.lo=j.mid+1
            else j.hi=j.mid-1 end
            probe(j)
        else request(j,A.EQUALIZE) end
    elseif j.phase==A.EQUALIZE then
        if s.DealAction~=A.EQUALIZE_FAILED then
            DealManager.CopyIncomingToOutgoingWorkingDeal(j.me,j.ai)
            advance(j,T.read(j,working(j)))
        else advance(j) end
    end
    return true
end
