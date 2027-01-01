-- Shared predicates. The gameplay callback re-evaluates every UI decision.
BBC_Aid = {limit=5, delay=5}
local A = BBC_Aid
local military = {FORMATION_CLASS_LAND_COMBAT=true, FORMATION_CLASS_SUPPORT=true,
    FORMATION_CLASS_NAVAL=true, FORMATION_CLASS_AIR=true}

function A.count(p, turn)
    if p:GetProperty("BBC_AID_TURN") == turn then return p:GetProperty("BBC_AID_COUNT") or 0 end
    return 0
end

local function leased(u, id, turn)
    local start, duration = u:GetProperty("LEVY_TURN"), u:GetProperty("LEVY_DURATION")
    if start and duration then return start + duration > turn end
    local old = Players[u:GetOriginalOwner()]
    if not old or old:GetID() == id or not old:IsMinor() then return false end
    local influence = old:GetInfluence()
    return influence and influence:GetSuzerain() == id and influence:GetLevyTurnCounter() >= 0
        and influence:GetLevyTurnCounter() < influence:GetLevyTurnLimit()
end

function A.check(id, u, target, turn)
    local p, r = Players[id], Players[target]
    if not p or not p:IsAlive() or not p:IsMajor() or not u or u:GetOwner() ~= id
        or not r or not r:IsAlive() or id == target or not (r:IsMajor() or r:IsMinor()) then return "INVALID" end
    -- All peers validate the sender, never their own local player. The global
    -- turn number does not change when one human ends a simultaneous turn.
    if not p.IsTurnActive or not p:IsTurnActive() then return "INVALID" end
    local plot = Map.GetPlot(u:GetX(),u:GetY())
    if not plot or plot:GetOwner() ~= target or not p:GetDiplomacy():HasMet(target) then return "INVALID" end
    local row = GameInfo.Units[u:GetType()]
    if not row or (not military[row.FormationClass] and row.UnitType ~= "UNIT_BUILDER")
        or (row.ReligiousStrength or 0) > 0 or row.UnitType == "UNIT_BBC_AI_GIFT_ANTIAIR" then return "INVALID" end
    if p:GetDiplomacy():IsAtWarWith(target) then return "WAR" end
    if A.count(p,turn) >= A.limit then return "LIMIT" end
    if (u:GetProperty("BBC_AID_READY") or -1) > turn then return "WAIT" end
    if u:GetDamage()*10 > u:GetMaxDamage() then return "DAMAGE" end
    if leased(u,id,turn) then return "LEVY" end
    if u.GetAirUnits and u:GetAirUnits() then return "CARGO" end
    -- Do not create two units of the same stacking class for the recipient.
    if row.Domain ~= "DOMAIN_AIR" then
        for _,v in r:GetUnits():Members() do
            if v:GetX()==u:GetX() and v:GetY()==u:GetY()
                and GameInfo.Units[v:GetType()].FormationClass == row.FormationClass then
                return "STACK"
            end
        end
    end
    return nil
end
