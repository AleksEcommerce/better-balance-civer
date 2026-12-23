-- Gameplay-only grants, using shared game state and a stable processing order.
local GRANTED = "BBC_IRAN_HOLY_SITE_BUILDER_GRANTED"
local HOLY_SITE = GameInfo.Districts["DISTRICT_HOLY_SITE"]
local running = false

local function IsIran(playerID)
    local configuration = PlayerConfigurations[playerID]
    return configuration and configuration:GetCivilizationTypeName() == "CIVILIZATION_IRAN"
end

local function HasCompletedHolySite(city)
    local districts = city:GetDistricts()
    -- CityDistricts:IsComplete is UI-only. Inspect District objects in gameplay.
    for index = 0, districts:GetNumDistricts() - 1 do
        local district = districts:GetDistrictByIndex(index)
        if district and district:GetType() == HOLY_SITE.Index and district:IsComplete() then
            return true
        end
    end
    return false
end

local function TryGrant(playerID, city, majorityReligion)
    if city:GetProperty(GRANTED) then return end
    if not HasCompletedHolySite(city) then return end
    if city:GetOriginalOwner() ~= playerID then
        -- A captured city's dominant religion must match Iran's current majority religion.
        -- No religion (-1) and pantheon (0) do not qualify as a shared religion.
        if majorityReligion == nil or majorityReligion <= 0 then return end
        if city:GetReligion():GetMajorityReligion() ~= majorityReligion then return end
    end

    local builder = UnitManager.InitUnitValidAdjacentHex(
        playerID, "UNIT_BUILDER", city:GetX(), city:GetY(), 1)
    if builder then
        city:SetProperty(GRANTED, true)
        print("BBC Iran Builder: granted player=" .. playerID .. " city=" .. city:GetID())
    else
        print("BBC Iran Builder: no free tile, retry next turn player=" .. playerID
            .. " city=" .. city:GetID())
    end
end

local function CheckCities()
    if running or not HOLY_SITE then return end
    running = true
    local players = PlayerManager.GetAliveMajors()
    table.sort(players, function(a, b) return a:GetID() < b:GetID() end)
    for _, player in ipairs(players) do
        local playerID = player:GetID()
        if IsIran(playerID) then
            local cities = {}
            for _, city in player:GetCities():Members() do
                cities[#cities + 1] = city
            end
            table.sort(cities, function(a, b) return a:GetID() < b:GetID() end)
            local majorityReligion = player:GetReligion():GetReligionInMajorityOfCities()
            for _, city in ipairs(cities) do TryGrant(playerID, city, majorityReligion) end
        end
    end
    running = false
end

local function OnDistrictBuildProgressChanged(playerID, districtID, cityID, x, y,
        districtType, era, civilization, percentComplete)
    if not HOLY_SITE or districtType ~= HOLY_SITE.Index then return end
    if percentComplete < 100 or not IsIran(playerID) then return end
    CheckCities()
end

Events.DistrictBuildProgressChanged.Add(OnDistrictBuildProgressChanged)
Events.TurnBegin.Add(CheckCities)
CheckCities()
