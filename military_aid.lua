-- BBC 2.3. Only this synchronized gameplay handler creates or removes units.
include("BBC_AidRules")
local A = BBC_Aid
local function copyState(old,new,turn)
    assert(new:GetX()==old:GetX() and new:GetY()==old:GetY() and new:GetType()==old:GetType())
    if old:GetMilitaryFormation() ~= new:GetMilitaryFormation() then
        new:SetMilitaryFormation(old:GetMilitaryFormation())
        assert(new:GetMilitaryFormation()==old:GetMilitaryFormation())
    end
    local source,dest = old:GetExperience(),new:GetExperience()
    if source and dest then
        for promotion in GameInfo.UnitPromotions() do
            local i = promotion.Index
            if source:HasPromotion(i) and not dest:HasPromotion(i) then
                dest:SetPromotion(i)
                assert(dest:HasPromotion(i))
            end
        end
        local delta = source:GetExperiencePoints()-dest:GetExperiencePoints()
        if delta ~= 0 then dest:ChangeExperience(delta) end
        assert(source:GetExperiencePoints()==dest:GetExperiencePoints())
    end
    if old:GetName() ~= new:GetName() and new.SetName then new:SetName(old:GetName()) end
    -- Action charges and build charges are independent in Gathering Storm.
    local charges = old:GetBuildCharges()-new:GetBuildCharges()
    if charges ~= 0 then
        assert(math.abs(charges)<=16)
        new:AttachModifierByID("BBC_AID_CHARGE_"..charges)
        assert(old:GetBuildCharges()==new:GetBuildCharges(),"build charges could not be preserved")
    end
    if old.GetActionCharges and old:GetActionCharges() ~= new:GetActionCharges() then
        new:SetActionCharges(old:GetActionCharges())
        assert(old:GetActionCharges()==new:GetActionCharges())
    end
    if old:GetDamage() ~= new:GetDamage() then new:SetDamage(old:GetDamage()) end
    assert(new:GetDamage()==old:GetDamage())
    new:SetProperty("BBC_AID_READY",turn+A.delay)
    UnitManager.FinishMoves(new)
end

local function tell(id,key,...)
    NotificationManager.SendNotification(id,NotificationTypes.USER_DEFINED_1,
        Locale.Lookup("LOC_BBC_AID_"..key.."_TITLE"),Locale.Lookup("LOC_BBC_AID_"..key,...))
end

local function majors()
    local t={}
    for _,p in ipairs(PlayerManager.GetAliveMajors()) do t[#t+1]=p:GetID() end
    table.sort(t)
    return t
end

-- Leader requirements are safe only when a single living player has this leader.
-- Attach once per sign, so repeated deliveries cannot farm relationship points.
local function opinion(observer,id,sign,ids)
    local leader=PlayerConfigurations[id]:GetLeaderTypeName()
    for _,other in ipairs(ids) do
        if id~=other and PlayerConfigurations[other]:GetLeaderTypeName()==leader then return end
    end
    local key="BBC_AID_"..sign.."_"..leader
    if not observer:GetProperty(key) and GameInfo.Modifiers[key] and observer.AttachModifierByID then
        observer:AttachModifierByID(key)
        observer:SetProperty(key,1)
    end
end

local function announce(id,to,turn,kind)
    local p=Players[id]
    local key="BBC_AID_NEWS_"..to
    if p:GetProperty(key)==turn then return end
    p:SetProperty(key,turn)
    local ids=majors()
    local fromName=Locale.Lookup(PlayerConfigurations[id]:GetCivilizationShortDescription())
    local toName=Locale.Lookup(PlayerConfigurations[to]:GetCivilizationShortDescription())
    for _,n in ipairs(ids) do
        local observer=Players[n]
        local d=observer:GetDiplomacy()
        if n~=id and observer:IsHuman() and (n==to or (d:HasMet(id) and d:HasMet(to))) then
            -- No coordinates, unit ID, count or inventory in the notification.
            tell(n,kind,fromName,toName)
        elseif n~=id and not observer:IsHuman() and kind=="MIL" then
            if n==to then
                opinion(observer,id,"THANKS",ids)
            elseif d:HasMet(id) and d:HasMet(to) and d:IsAtWarWith(to) then
                local history="BBC_AID_ENEMY_"..id.."_"..to
                local last=observer:GetProperty(history)
                if last and last<turn and turn-last<=10 then opinion(observer,id,"OPPOSE",ids) end
                observer:SetProperty(history,turn)
            end
        end
    end
end

-- Delay builder news until turn end. Mixed deliveries generate just military news.
local function flushCivil()
    local turn=Game.GetCurrentGameTurn()
    for _,id in ipairs(majors()) do
        local p=Players[id]
        for i=1,A.limit do
            local key="BBC_AID_CIV_"..i
            local to=p:GetProperty(key)
            if to then
                p:SetProperty(key,nil)
                if A.count(p,turn)>0 then announce(id,to,turn,"CIV") end
            end
        end
    end
end

local function send(id,args)
    local turn=Game.GetCurrentGameTurn()
    if not Players[id] or not Players[id]:IsHuman() or not args or args.turn~=turn or type(args.unit)~="number" or type(args.target)~="number" then return end
    local to=args.target
    local old=Players[id]:GetUnits():FindID(args.unit)
    if not old or old:GetX()~=args.x or old:GetY()~=args.y or A.check(id,old,to,turn) then return end
    local p,row=Players[id],GameInfo.Units[old:GetType()]
    local count=A.count(p,turn)+1
    -- Create first. A blocked tile or incompatible mod unit must not cost the donor its unit.
    local new=UnitManager.InitUnit(Players[to],row.UnitType,args.x,args.y)
    local ok,err=false,"spawn failed"
    if new then ok,err=pcall(copyState,old,new,turn) end
    if not ok then
        if new then UnitManager.Kill(new) end
        print("BBC aid cancelled",err)
        tell(id,"FAIL")
        return
    end
    UnitManager.Kill(old)
    p:SetProperty("BBC_AID_TURN",turn)
    p:SetProperty("BBC_AID_COUNT",count)
    if row.UnitType=="UNIT_BUILDER" then
        p:SetProperty("BBC_AID_CIV_"..count,to)
    else
        announce(id,to,turn,"MIL")
    end
end
GameEvents.BBC_SendAid.Add(send)
Events.TurnEnd.Add(flushCivil)
print("BBC 2.3 military aid ready")
