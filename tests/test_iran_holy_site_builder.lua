-- Regression test: run from the mod directory with Lua.

local originalPrint = print
print = function() end
GameInfo = {Districts = {DISTRICT_HOLY_SITE = {Index = 5}}}
local function Event()
    return {handlers = {}, Add = function(fn) end}
end
Events = {DistrictBuildProgressChanged = Event(), TurnBegin = Event()}
for _, event in pairs(Events) do
    event.Add = function(fn) table.insert(event.handlers, fn) end
end
function Fire(event, ...)
    for _, fn in ipairs(event.handlers) do fn(...) end
end
function City(id, complete)
    local city = {id=id, complete=complete, props={}, blocked=false, originalOwner=1, religion=-1}
    function city:GetOriginalOwner() return self.originalOwner end
    function city:GetReligion() return {GetMajorityReligion = function() return self.religion end} end
    function city:GetID() return self.id end
    function city:GetX() return self.id end
    function city:GetY() return 0 end
    function city:GetProperty(key) return self.props[key] end
    function city:SetProperty(key, value) self.props[key] = value end
    function city:GetDistricts()
        local center = {GetType = function() return 0 end, IsComplete = function() return true end}
        local holy = {GetType = function() return 5 end, IsComplete = function() return city.complete end}
        return {
            GetNumDistricts = function() return 2 end,
            GetDistrictByIndex = function(_, index)
                if index == 0 then return center end
                if index == 1 then return holy end
                error("District index out of bounds")
            end
        }
    end
    return city
end
iranFoundedReligion = -1
function Player(id, cities)
    return {
        GetID = function() return id end,
        GetReligion = function() return {GetReligionTypeCreated = function() return iranFoundedReligion end, GetReligionInMajorityOfCities = function() error("Civilization majority must not be used") end} end,
        GetCities = function()
            return {Members = function() local i=0; return function() i=i+1; if cities[i] then return i, cities[i] end end end}
        end
    }
end
iranReady = City(3,true)
iranBuilding = City(1,false)
iranBlocked = City(2,true); iranBlocked.blocked=true
otherCity = City(4,true)
local cities = {iranReady, iranBlocked, iranBuilding}
local players = {Player(2,{otherCity}),Player(1,cities)}
PlayerManager = {GetAliveMajors = function() return {players[1],players[2]} end}
PlayerConfigurations = {
    [1]={GetCivilizationTypeName=function() return 'CIVILIZATION_IRAN' end},
    [2]={GetCivilizationTypeName=function() return 'CIVILIZATION_RUSSIA' end}
}
grants = {}
UnitManager = {InitUnitValidAdjacentHex = function(player,unit,x,y,radius)
    assert(player==1 and unit=='UNIT_BUILDER' and radius==1)
    for _,city in ipairs(cities) do
        if city.id==x and not city.blocked then
            grants[#grants+1]=city.id
            return {}
        end
    end
    return nil
end}

local script = arg and arg[1] or "iran_holy_site_builder.lua"
assert(iranReady:GetDistricts().IsComplete == nil, "UI-only method must stay unavailable")
dofile(script)
assert(#grants == 1 and grants[1] == 3, "Grant for an existing completed Holy Site")
Fire(Events.TurnBegin)
assert(#grants == 1, "No duplicate at turn start")
iranBuilding.complete = true
Fire(Events.DistrictBuildProgressChanged, 1, 7, 1, 1, 0, 5, 0, 0, 100)
assert(#grants == 2 and grants[2] == 1, "Grant when Holy Site completes")
Fire(Events.DistrictBuildProgressChanged, 1, 7, 1, 1, 0, 5, 0, 0, 100)
assert(#grants == 2, "Repeated completion event must not duplicate the grant")
iranBlocked.blocked = false
Fire(Events.TurnBegin)
assert(#grants == 3 and grants[3] == 2, "Retry a blocked spawn")
dofile(script)
Fire(Events.TurnBegin)
assert(#grants == 3, "Saved city properties prevent repeat grants after reload")
-- A captured city waits for a matching religion founded by Iran.
local captured = City(5, true)
captured.originalOwner = 2
cities[#cities + 1] = captured
Fire(Events.TurnBegin)
assert(#grants == 3, "No religion is not a shared religion")
iranFoundedReligion = 0
captured.religion = 0
Fire(Events.TurnBegin)
assert(#grants == 3, "Pantheon is not a shared religion")
-- A religion present in Iran's cities is insufficient before Iran founds its own.
captured.religion = 2
iranFoundedReligion = -1
Fire(Events.TurnBegin)
assert(#grants == 3, "No founder religion means no captured-city gift")
iranFoundedReligion = 1
captured.religion = 2
Fire(Events.TurnBegin)
assert(#grants == 3, "Different religion must block a captured city")
captured.religion = -1
Fire(Events.TurnBegin)
assert(#grants == 3, "Unconverted city must wait")
captured.religion = 1
captured.blocked = true
Fire(Events.TurnBegin)
assert(#grants == 3, "Matching religion still requires a free tile")
captured.blocked = false
Fire(Events.TurnBegin)
assert(#grants == 4 and grants[4] == 5, "Converted captured city receives its Builder")
captured.religion = 2
Fire(Events.TurnBegin)
captured.religion = 1
dofile(script)
Fire(Events.TurnBegin)
assert(#grants == 4, "Reconversions and reloads must not grant again")
local unfinished = City(6, false)
unfinished.originalOwner = 2
unfinished.religion = 1
cities[#cities + 1] = unfinished
Fire(Events.TurnBegin)
assert(#grants == 4, "Captured city still needs a completed Holy Site")
unfinished.complete = true
Fire(Events.TurnBegin)
assert(#grants == 5 and grants[5] == 6)
print = originalPrint
print("PASS: captured city religion, conversion, pantheon exclusion, blocked retry and repeat protection")
print("PASS: gameplay district APIs, completion, other civ excluded, retry, duplicate events and reload")
