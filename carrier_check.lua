-- Aircraft Carriers Perfected owns the formation bonus. Observe it, never
-- grant it a second time. No gameplay writes and no local-player decisions.
local fleet = "ABILITY_AIRCRAFT_CARRIER_FLEET_AIRCRAFT_SLOT"
local armada = "ABILITY_AIRCRAFT_CARRIER_ARMADA_AIRCRAFT_SLOT"
if not GameInfo.UnitAbilities[fleet] or not GameInfo.UnitAbilities[armada] then return end

local pending = {}
local function inspect(playerID, unitID, phase)
    local unit = UnitManager.GetUnit(playerID, unitID)
    if not unit then return false end
    local entry = GameInfo.Units[unit:GetType()]
    if not entry or entry.PromotionClass ~= "PROMOTION_CLASS_NAVAL_CARRIER" then return false end

    local formation = unit:GetMilitaryFormation()
    local expected = formation == MilitaryFormationTypes.ARMY_FORMATION and 2
        or formation == MilitaryFormationTypes.CORPS_FORMATION and 1 or 0
    local abilities = unit:GetAbility()
    local f = abilities:GetAbilityCount(fleet)
    local a = abilities:GetAbilityCount(armada)
    -- Promotions may add slots too. Only the lower bound is fixed.
    local minimum = entry.AirSlots + expected
    local slots = unit.GetAirSlots and unit:GetAirSlots() or nil
    local ok = f == (expected == 1 and 1 or 0) and a == (expected == 2 and 1 or 0)
        and (slots == nil or slots >= minimum)
    print("BBC carrier", phase, playerID, unitID, entry.UnitType,
          "fleet", f, "armada", a, "minimum", minimum, "actual", slots or "unavailable",
          ok and "OK" or "CHECK")
    return true
end

local function formed(playerID, unitID)
    -- Another listener may apply the ability later in the same event.
    if inspect(playerID, unitID, "formation") then
        pending[#pending+1] = {playerID, unitID}
    end
end
Events.UnitFormCorps.Add(formed)
Events.UnitFormArmy.Add(formed)
Events.TurnBegin.Add(function()
    for _, pair in ipairs(pending) do inspect(pair[1], pair[2], "next turn") end
    pending = {}
end)
