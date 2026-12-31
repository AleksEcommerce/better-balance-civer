-- Shared gameplay state. Never derive effects from local player or visibility.
local FAST, ARRIVE = "ABILITY_BBC_IRAN_NETWORK", "ABILITY_BBC_IRAN_ARRIVAL"
local PRESSURE = 50
local function iran(id)
    local cfg = PlayerConfigurations[id]
    if cfg and cfg:GetCivilizationTypeName() == "CIVILIZATION_IRAN" then return Players[id] end
end

local function faith(player)
    local r = player:GetReligion():GetReligionTypeCreated()
    if r and r > 0 then return r end
end

-- Mission plots may be districts, not the city centre.
local function foreignCity(id, plot)
    if not plot then return end
    local owner = plot:GetOwner()
    if not owner or owner == id or owner < 0 or not Players[owner] then return end
    local cities = Players[owner]:GetCities()
    if plot.GetPurchasedByCityID then
        local cityID = plot:GetPurchasedByCityID()
        local city = cityID and cities:FindID(cityID)
        if city then return city end
    end
    if Cities and Cities.GetPlotPurchaseCity then
        local city = Cities.GetPlotPurchaseCity(plot)
        if city then return city end
    end
    for _, city in cities:Members() do
        if city:GetX()==plot:GetX() and city:GetY()==plot:GetY() then return city end
        local districts = city:GetDistricts()
        for n=0,districts:GetNumDistricts()-1 do
            local d = districts:GetDistrictByIndex(n)
            if d and d:GetX()==plot:GetX() and d:GetY()==plot:GetY() then return city end
        end
    end
end

local function qualifies(id, player, plot)
    local religion = faith(player)
    local city = religion and foreignCity(id, plot)
    return city and city:GetReligion():GetMajorityReligion()==religion
end

local function isSpy(unit)
    if not unit then return false end
    local info = GameInfo.Units[unit:GetType()]
    return info and (info.Spy==true or info.Spy==1)
end

local function toggle(unit, key, active)
    local abilities = unit:GetAbility()
    local delta = (active and 1 or 0) - abilities:GetAbilityCount(key)
    if delta~=0 then abilities:ChangeAbilityCount(key,delta) end
end

local function refresh(id, unit)
    local player = iran(id)
    if not player or not isSpy(unit) then return end
    local plot = unit:GetX()>=0 and Map.GetPlot(unit:GetX(),unit:GetY())
    toggle(unit, FAST, plot and qualifies(id,player,plot))
end

local function updateUnit(id,uid)
    local player=iran(id)
    if player then refresh(id,player:GetUnits():FindID(uid)) end
end

local function updateAll()
    for _,player in ipairs(PlayerManager.GetAliveMajors()) do
        local id=player:GetID()
        if iran(id) then
            for _,unit in player:GetUnits():Members() do
                if isSpy(unit) then
                    refresh(id,unit)
                    toggle(unit,ARRIVE,false)
                end
            end
        end
    end
end

-- The engine calculates travel + establishment on dispatch, before moving the
-- unit. The chooser queues the validated temporary ability around that order.
local function dispatch(id,params)
    local player=iran(id)
    if not player or not params or not params.UnitID then return end
    local unit=player:GetUnits():FindID(params.UnitID)
    if not isSpy(unit) then return end
    local dest=params.Destination
    local plot=dest and dest>=0 and Map.GetPlotByIndex(dest)
    toggle(unit,ARRIVE,plot and plot:IsCity() and qualifies(id,player,plot))
end

local function completed(id,missionID)
    local player=iran(id)
    local religion=player and faith(player)
    if not religion then return end
    local diplo=player:GetDiplomacy()
    if not diplo.GetMission then
        print("BBC Iran Network: GetMission unavailable in gameplay")
        return
    end
    local m=diplo:GetMission(id,missionID)
    if type(m)~="table" or not m.PlotIndex or m.PlotIndex<0 then return end
    local op=GameInfo.UnitOperations[m.Operation]
    if not op or not op.OperationType:match("^UNITOPERATION_SPY_") or not (op.Offensive==true or op.Offensive==1) then return end
    -- Discovery and the subsequent escape are separate from the operation.
    if m.InitialResult~=EspionageResultTypes.SUCCESS_UNDETECTED and
       m.InitialResult~=EspionageResultTypes.SUCCESS_MUST_ESCAPE then return end
    local city=foreignCity(id,Map.GetPlotByIndex(m.PlotIndex))
    if not city then return end
    local key="BBC_NETWORK_"..id.."_"..missionID
    local turn=m.CompletionTurn or Game.GetCurrentGameTurn()
    if Game.GetProperty(key)==turn then return end
    Game.SetProperty(key,turn)
    city:GetReligion():AddReligiousPressure(0,religion,PRESSURE,id)
    print("BBC Iran Network: mission",missionID,"city",city:GetID(),"pressure",PRESSURE)
end

GameEvents.BBC_IranDispatch.Add(dispatch)
Events.SpyMissionCompleted.Add(completed)
Events.UnitAddedToMap.Add(updateUnit)
Events.UnitMoved.Add(updateUnit)
if Events.UnitTeleported then Events.UnitTeleported.Add(updateUnit) end
if Events.UnitMoveComplete then Events.UnitMoveComplete.Add(updateUnit) end
Events.CityReligionChanged.Add(updateAll)
Events.TurnBegin.Add(updateAll)
updateAll()
