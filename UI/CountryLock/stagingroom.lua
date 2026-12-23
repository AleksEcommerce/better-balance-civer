-- Frontend adapter for the installed Multiplayer Helper 13X staging room.
-- The source snapshot is kept verbatim. Only this Lua context receives a Network proxy.
include("BBC_CountryLock")

local engineNetwork = Network
local popupReason = nil
local dialogOpen = false

local function RefreshCountryLock(showDialog)
    local allowed, code, name, country = BBC_CountryLock.Check()
    if Controls.TitleLabel then
        local title = Locale.ToUpper(Locale.Lookup("LOC_MULTIPLAYER_STAGING_ROOM"))
        if BBC_CountryLock.IsProtectedGame() then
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
        local message = BBC_CountryLock.Message(code, name, country)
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

local function GuardedLaunch(...)
    if not RefreshCountryLock(true) then return false end
    return engineNetwork.LaunchGame(...)
end

-- All five MPH launch paths resolve through this context-local proxy, including force start.
-- The engine's Network table is never modified.
Network = setmetatable({LaunchGame = GuardedLaunch}, {__index = engineNetwork})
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
    originalShow(...)
    RefreshCountryLock(false)
end
ContextPtr:SetShowHandler(OnShow)

Events.PlayerInfoChanged.Add(function() RefreshCountryLock(false) end)
Events.GameConfigChanged.Add(function() RefreshCountryLock(false) end)
Events.MultiplayerPlayerConnected.Add(function() RefreshCountryLock(false) end)
RefreshCountryLock(false)
print("BBC Country Lock: MPH lobby guard loaded")
