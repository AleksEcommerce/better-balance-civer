-- Frontend adapter for the installed Multiplayer Helper 13X staging room.
-- Leave the native Network table untouched across frontend reloads.
include("BBC_CountryLock")

-- A lobby reload can clear the Lua globals before queued events finish.
local lock = BBC_CountryLock
local active = true
local popupReason = nil
local dialogOpen = false

local function RefreshCountryLock(showDialog)
    if not active then return false end
    local allowed, code, name, country = lock.Check()
    if Controls.TitleLabel then
        local title = Locale.ToUpper(Locale.Lookup("LOC_MULTIPLAYER_STAGING_ROOM"))
        if lock.IsProtectedGame() then
            title = title .. " | " .. Locale.Lookup("LOC_BBC_COUNTRY_LOCK_ACTIVE")
        end
        Controls.TitleLabel:SetText(title)
    end
    if allowed then
        popupReason = nil
        if dialogOpen then
            PopupDialog:Close()
            dialogOpen = false
        end
        return true
    end
    if StopCountdown then StopCountdown() end
    if showDialog then
        local message = lock.Message(code, name, country)
        if not dialogOpen or popupReason ~= message then
            PopupDialog:Close()
            PopupDialog:AddTitle(Locale.Lookup("LOC_BBC_COUNTRY_LOCK_BLOCKED"))
            PopupDialog:AddText(message)
            PopupDialog:AddButton(Locale.Lookup("LOC_OK"), function() dialogOpen = false end)
            PopupDialog:Open()
            popupReason = message
            dialogOpen = true
        end
    end
    return false
end

-- All five MPH launch paths, including force start, call this guard.
function BBC_LaunchGame(...)
    if not RefreshCountryLock(true) then return false end
    return Network.LaunchGame(...)
end

include("BBC_StagingRoom_MPH_13X")

-- Preserve the existing handlers and prevent invalid readiness/countdowns in the lobby.
local originalReady = OnReadyButton
function OnReadyButton(...)
    if RefreshCountryLock(true) then return originalReady(...) end
end
Controls.ReadyButton:RegisterCallback(Mouse.eLClick, OnReadyButton)
Controls.ReadyCheck:RegisterCallback(Mouse.eLClick, OnReadyButton)

local originalAutoStart = CheckGameAutoStart
function CheckGameAutoStart(...)
    if RefreshCountryLock(false) then return originalAutoStart(...) end
end

local originalShow = OnShow
function OnShow(...)
    if not active then return end
    print("BBC lobby: show")
    originalShow(...)
    RefreshCountryLock(false)
end
ContextPtr:SetShowHandler(OnShow)

-- Keep callback identities so reopening the lobby never calls a retired UI.
local function OnRosterChanged()
    if active and not ContextPtr:IsHidden() then RefreshCountryLock(false) end
end

local function OnSessionEnded()
    if not active then return end
    popupReason = nil
    if dialogOpen then PopupDialog:Close() end
    dialogOpen = false
    print("BBC lobby: session ended")
end

local originalShutdown = OnShutdown
ContextPtr:SetShutdown(function(...)
    if not active then return end
    active = false
    print("BBC lobby: shutdown")
    Events.LeaveGameComplete.Remove(OnSessionEnded)
    Events.PlayerInfoChanged.Remove(OnRosterChanged)
    Events.GameConfigChanged.Remove(OnRosterChanged)
    Events.MultiplayerPlayerConnected.Remove(OnRosterChanged)
    return originalShutdown(...)
end)

Events.LeaveGameComplete.Add(OnSessionEnded)
Events.PlayerInfoChanged.Add(OnRosterChanged)
Events.GameConfigChanged.Add(OnRosterChanged)
Events.MultiplayerPlayerConnected.Add(OnRosterChanged)
RefreshCountryLock(false)
print("BBC Country Lock: MPH lobby guard loaded")
