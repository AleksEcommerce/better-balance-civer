-- The GS chain loads CQUI's ActionPanel. Always use its normal DoEndTurn,
-- even when Policy Change Reminder is installed (its replacement runs earlier).
include("ActionPanel_Expansion2.lua")
if not CQUI_CheckPolicyCanBeChanged then
    print("BBC 2.7 CQUI ActionPanel unavailable, leaving GS controls unchanged")
    return
end

local normal, auto = DoEndTurn, AllowAutoEndTurn_Expansion
local open, dismissed, owner, turn
local function sync()
    local id, now = Game.GetLocalPlayer(), Game.GetCurrentGameTurn()
    if id ~= owner or now ~= turn then
        owner, turn, open, dismissed = id, now, false, false
    end
    return Players[id]
end

-- Also cover civics without new cards. CQUI normally prompts only for
-- unlockable policies, while a free reshuffle can still be useful.
function CQUI_CheckPolicyCanBeChanged()
    local p = sync()
    local enabled = GameConfiguration.GetValue("CQUI_ShowPolicyReminder")
    if not p or dismissed or turn == 1 or not p:IsTurnActive()
        or not enabled or enabled == 0
        or not Game.IsAllowStrategicCommands(owner) then return false end
    local culture = p:GetCulture()
    if not culture or not culture:CivicCompletedThisTurn() or culture:PolicyChangeMade() then return false end
    local civic = GameInfo.Civics[culture:GetCivicCompletedThisTurn()]
    return civic ~= nil and civic.CivicType ~= "CIVIC_FUTURE_CIVIC"
end

local function shown(id)
    sync()
    if id == owner then open = true end
end
local function dismiss()
    sync()
    open, dismissed = false, true
    ContextPtr:RequestRefresh()
end

function DoEndTurn(blocker)
    local p = sync()
    -- Do not queue another popup on repeated Enter. The engine still owns
    -- unready, timed turns, pending orders, unit selection and all blockers.
    if open and p and not p:CanUnreadyTurn() then return end
    return normal(blocker)
end

function AllowAutoEndTurn_Expansion()
    return auto() and not CQUI_CheckPolicyCanBeChanged()
end

-- Do not intercept Shift+Enter or MPH's forced-end-turn request.
LuaEvents.CQUI_ShowPolicyReminderPopup.Add(shown)
LuaEvents.OnCQUIPolicyReminderClose.Add(dismiss)
LuaEvents.OnCQUIPolicyReminderOpenedChangePolicy.Add(dismiss)
ContextPtr:SetShutdown(function()
    LuaEvents.CQUI_ShowPolicyReminderPopup.Remove(shown)
    LuaEvents.OnCQUIPolicyReminderClose.Remove(dismiss)
    LuaEvents.OnCQUIPolicyReminderOpenedChangePolicy.Remove(dismiss)
end)
print("BBC 2.7 action panel ready")
