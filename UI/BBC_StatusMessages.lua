-- CQUI includes StatusMessagePanel once. MPH supplies that base file when
-- installed, including spectator, anonymous and network connection handling.
include("StatusMessagePanel_CQUI.lua")
local cqui, start, stop = OnStatusMessage, LateInitialize, OnShutdown
local active = false

local function flag(key)
    local pref = key and GameInfo.CQUI_Settings[key]
    if not pref then return nil end
    local value = GameConfiguration.GetValue(key)
    if value == nil then value = pref.Value end
    return value ~= false and value ~= 0
end

function OnStatusMessage(message, seconds, kind, subtype)
    if kind == ReportingStatusTypes.GOSSIP and subtype ~= nil then
        local row = GameInfo.Gossips[subtype]
        local key = row and row.Message and ("CQUI_" .. row.Message)
        -- Prefer the engine's gossip ID over matching a translated sentence.
        -- Spy reports with separate detected/undetected strings use CQUI below.
        local enabled = flag(key)
        if enabled == nil and row and row.GossipType == "GOSSIP_SPY_GREAT_WORK_HEIST" then
            local known = flag("CQUI_LOC_GOSSIP_SPY_GREAT_WORK_HEIST_DETECTED")
            local unknown = flag("CQUI_LOC_GOSSIP_SPY_GREAT_WORK_HEIST_UNDETECTED")
            if known == unknown then enabled = known end
        end
        if enabled ~= nil then
            if not enabled then return end
            if flag("CQUI_TrimGossip") then
                message = CQUI_TrimGossipMessage(message) or message
            end
            return BASE_CQUI_OnStatusMessage(message, seconds and seconds > 0 and seconds or 10, kind, subtype)
        end
    end
    return cqui(message, seconds, kind, subtype)
end

-- Sukritact posts map and custom messages on separate channels.
local function world(kind, subtype, x, y, message)
    OnStatusMessage(message, 7, kind, subtype)
end

function LateInitialize()
    if active then return end
    active = true
    start()
    CQUI_OnSettingsUpdate()
    Events.WorldTextMessage.Add(world)
    LuaEvents.Custom_StatusMessage.Add(OnStatusMessage)
    print("BBC 2.7 status messages ready")
end

if GameCapabilities.HasCapability("CAPABILITY_DISPLAY_HUD_GOSSIP_LIST") then
    ContextPtr:SetShutdown(function()
        if active then
            Events.WorldTextMessage.Remove(world)
            LuaEvents.Custom_StatusMessage.Remove(OnStatusMessage)
            active = false
        end
        LuaEvents.CQUI_SettingsUpdate.Remove(CQUI_OnSettingsUpdate)
        LuaEvents.CQUI_SettingsInitialized.Remove(CQUI_OnSettingsUpdate)
        LuaEvents.CQUI_AddStatusMessage.Remove(CQUI_OnStatusMessage)
        stop()
    end)
end
