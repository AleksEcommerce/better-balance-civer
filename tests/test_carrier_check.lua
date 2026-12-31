-- Observe the provider's formation events without changing any ability counts.
local messages={}
local function event()
    local e={}
    e.Add=function(fn) e.fire=fn end
    return e
end
Events={UnitFormCorps=event(),UnitFormArmy=event(),TurnBegin=event()}
MilitaryFormationTypes={CORPS_FORMATION=1,ARMY_FORMATION=2}
GameInfo={UnitAbilities={},Units={[1]={UnitType="UNIT_FORD_CARRIER",AirSlots=5,
    PromotionClass="PROMOTION_CLASS_NAVAL_CARRIER"}}}
dofile("carrier_check.lua")
assert(not Events.UnitFormArmy.fire) -- mod disabled
local fleet="ABILITY_AIRCRAFT_CARRIER_FLEET_AIRCRAFT_SLOT"
local armada="ABILITY_AIRCRAFT_CARRIER_ARMADA_AIRCRAFT_SLOT"
GameInfo.UnitAbilities={[fleet]={},[armada]={}}
local counts={[fleet]=1,[armada]=0}
local phase,slots=1,6
local unit={
    GetType=function() return 1 end,
    GetAbility=function() return {GetAbilityCount=function(_,k) return counts[k] end} end,
    GetAirSlots=function() return slots end,
    GetMilitaryFormation=function() return phase end
}
UnitManager={GetUnit=function() return unit end}
local write=print
print=function(...) messages[#messages+1]=select(-1,...) end
dofile("carrier_check.lua")
Events.UnitFormCorps.fire(0,22)
Events.TurnBegin.fire()
phase=2
Events.UnitFormArmy.fire(0,22) -- old fleet bonus until provider handles event
counts[fleet],counts[armada],slots=0,1,7
Events.TurnBegin.fire()
slots=6
Events.UnitFormArmy.fire(0,22)
unit=nil
Events.TurnBegin.fire()
assert(table.concat(messages,",")=="OK,OK,CHECK,OK,CHECK")
print=write
print("PASS: missing provider, formation, delayed update, slot mismatch and removed ship")
