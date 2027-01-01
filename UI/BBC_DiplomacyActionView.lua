-- BBC 2.2. MPH loads Gathering Storm and supplies the alliance tab.
-- Include only CQUI's extension: its expansion wrapper would initialize GS twice.
include("diplomacyactionview_MPH.lua")
include("diplomacyactionview_CQUI.lua")

local baseLate, baseStatement, baseShutdown = LateInitialize, OnDiplomacyStatement, OnShutdown
local initialized, gift = false, false
local giftSession

local function skipGift(active)
    gift, giftSession = active == true, nil
end
local function reset()
    skipGift(false)
end

-- GS subscribes to this global during LateInitialize. Keep a single subscriber.
function OnDiplomacyStatement(sender, recipient, statement)
    local me = Game.GetLocalPlayer()
    if sender ~= me and recipient ~= me then return end
    local other = Players[sender == me and recipient or sender]
    local ai = other and not other:IsHuman()
    local deal = DiplomacyManager.GetKeyName(statement.StatementType) == "MAKE_DEAL"

    -- Gift It To Me simulates an accepted trade for AI opinion. It owns the
    -- transfer and sends false on session close. Never hide a human offer.
    if gift and ai and (giftSession == nil or giftSession == statement.SessionID) then
        if deal or giftSession ~= nil then
            giftSession = statement.SessionID
            return
        end
    end

    return baseStatement(sender, recipient, statement)
end

function LateInitialize()
    if initialized then return end
    initialized = true
    baseLate()
    LuaEvents.SkipDiplomaticStatement.Add(skipGift)
    Events.LocalPlayerTurnEnd.Add(reset)
    print("BBC 2.2 DiplomacyActionView ready (MPH, CQUI, optional GITM)")
end

-- The base context already owns its own subscriptions and shutdown logic.
ContextPtr:SetShutdown(function()
    if initialized then
        LuaEvents.SkipDiplomaticStatement.Remove(skipGift)
        Events.LocalPlayerTurnEnd.Remove(reset)
        initialized = false
    end
    reset()
    baseShutdown()
end)
