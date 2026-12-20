-- Runs only in the front-end StagingRoom context. No gameplay callbacks,
-- save-file editing, polling during loading, or changes to the engine Network table.
local OPTION = "BBC_REQUIRE_ORIGINAL_TRIO"
local ROSTER = "BBC_ORIGINAL_TRIO_V1"
local engineNetwork = Network
local installed = false

local function Enabled(value)
    return value == true or value == 1 or value == "1"
end

local function NetworkID(config)
    local id = config:GetNetworkIdentifer() -- Firaxis spelling, also used by MPH.
    if type(id) ~= "string" and type(id) ~= "number" then return nil end
    id = tostring(id)
    if id == "" or id == "0" or id == "-1" then return nil end
    return id
end

local function Encode(value)
    return (value:gsub("([^%w_%-%.])", function(c)
        return string.format("%%%02X", string.byte(c))
    end))
end

local function Decode(value)
    return (value:gsub("%%(%x%x)", function(hex)
        return string.char(tonumber(hex, 16))
    end))
end

local function ParseRoster(value)
    if type(value) ~= "string" or value:sub(1, 3) ~= "v1|" then return nil end
    local roster, slots, ids = {}, {}, {}
    for token in value:sub(4):gmatch("[^|]+") do
        local slot, encoded = token:match("^(%d+):(.+)$")
        if not slot then return nil end
        slot = tonumber(slot)
        local id = Decode(encoded)
        if slot > 63 or slots[slot] or ids[id] or id == "" then return nil end
        roster[#roster + 1] = {slot = slot, id = id}
        slots[slot], ids[id] = true, true
    end
    if #roster ~= 3 then return nil end
    -- Reject malformed, truncated or noncanonical records rather than re-enrol.
    local tokens = {"v1"}
    for _, player in ipairs(roster) do
        tokens[#tokens + 1] = player.slot .. ":" .. Encode(player.id)
    end
    if table.concat(tokens, "|") ~= value then return nil end
    return roster
end

local function OnlineLobby()
    return GameConfiguration.IsNetworkMultiplayer()
        and not GameConfiguration.IsHotseat()
        and not GameConfiguration.IsPlayByCloud()
end

local function GetHumans()
    local humans, knownIDs, valid = {}, {}, true
    for _, slot in ipairs(GameConfiguration.GetMultiplayerPlayerIDs()) do
        local config = PlayerConfigurations[slot]
        if config and config:GetSlotStatus() == SlotStatus.SS_TAKEN
            and config:GetCivilizationLevelTypeID() == CivilizationLevelTypes.CIVILIZATION_LEVEL_FULL_CIV
            and engineNetwork.IsPlayerConnected(slot) then
            local id = NetworkID(config)
            if not id or knownIDs[id] then valid = false end
            if id then knownIDs[id] = true end
            humans[#humans + 1] = {slot = slot, id = id}
        end
    end
    table.sort(humans, function(a, b) return a.slot < b.slot end)
    return humans, valid
end

-- Purely reads lobby state. In particular it never learns a new roster from a save.
local function Check()
    if not OnlineLobby() then return true end
    local saved = GameConfiguration.IsSavedGame()
    local raw = GameConfiguration.GetValue(ROSTER)
    local hasRoster = raw ~= nil and raw ~= ""
    if not Enabled(GameConfiguration.GetValue(OPTION)) and not (saved and hasRoster) then
        return true
    end
    local humans, valid = GetHumans()
    if saved then
        local roster = ParseRoster(raw)
        if not roster then return false, "LOC_BBC_TRIO_NO_ROSTER" end
        for _, expected in ipairs(roster) do
            local config = PlayerConfigurations[expected.slot]
            if not config or config:GetSlotStatus() ~= SlotStatus.SS_TAKEN
                or not engineNetwork.IsPlayerConnected(expected.slot)
                or NetworkID(config) ~= expected.id then
                return false, "LOC_BBC_TRIO_MISSING", expected.slot + 1
            end
        end
    end
    if #humans ~= 3 then return false, "LOC_BBC_TRIO_COUNT", #humans end
    if not valid then return false, "LOC_BBC_TRIO_NO_ID" end
    return true, nil, nil, humans
end

local function ShowBlock(reason, detail)
    local tooltip = Locale.Lookup(reason, detail or "")
    Controls.StartLabel:SetText(Locale.Lookup("LOC_BBC_TRIO_WAITING"))
    for _, name in ipairs({"ReadyButton", "ReadyCheck"}) do
        local control = Controls[name]
        control:SetDisabled(true)
        control:SetToolTipString(tooltip)
    end
    if GetPlayerEntry then
        local entry = GetPlayerEntry(engineNetwork.GetLocalPlayerID())
        if entry and entry.ReadyImage then
            entry.ReadyImage:SetDisabled(true)
            entry.ReadyImage:SetToolTipString(tooltip)
        end
    end
end

local function CanProceed()
    local ok, reason, detail = Check()
    if not ok then
        if StopCountdown then StopCountdown() end
        ShowBlock(reason, detail)
    end
    return ok
end

-- A context-local facade catches every launch path, including MPH Force Start.
-- The original shared engine API and other Lua contexts are left untouched.
local function PrepareRoster()
    if OnlineLobby() and Enabled(GameConfiguration.GetValue(OPTION))
        and not GameConfiguration.IsSavedGame() then
        -- Broadcast before launching, then let everyone acknowledge the updated
        -- configuration. Firaxis OnGameConfigChanged resets Ready, so publishing
        -- and launching in the same callback would race the native ready logic.
        if not engineNetwork.IsNetSessionHost() then return true end
        local ok, _, _, humans = Check()
        if not ok or not humans then return false end
        local tokens = {"v1"}
        for _, player in ipairs(humans) do
            tokens[#tokens + 1] = player.slot .. ":" .. Encode(player.id)
        end
        local candidate = table.concat(tokens, "|")
        if GameConfiguration.GetValue(ROSTER) ~= candidate then
            if SetLocalReady then SetLocalReady(false) end
            if StopCountdown then StopCountdown() end
            GameConfiguration.SetValue(ROSTER, candidate)
            engineNetwork.BroadcastGameConfig()
            print("[BBC Trio] Three player slots registered; confirm Ready again.")
            return false
        end
    end
    return true
end

local lobbyNetwork = setmetatable({}, {__index = engineNetwork})
function lobbyNetwork.LaunchGame(...)
    if not CanProceed() then return end
    if not engineNetwork.IsNetSessionHost() and OnlineLobby() then return end
    if not PrepareRoster() then return end
    return engineNetwork.LaunchGame(...)
end
Network = lobbyNetwork

-- The common connection helper is included before StagingRoom defines its
-- functions. Install wrappers on its first icon update, once the room is built.
function BBC_TrioLobby_Install()
    if installed or type(UpdateReadyButton) ~= "function" then return end
    installed = true
    local originalUpdate = UpdateReadyButton
    function UpdateReadyButton(...)
        originalUpdate(...)
        local ok, reason, detail = Check()
        if not ok then ShowBlock(reason, detail) end
    end
    local originalReady = OnReadyButton
    function OnReadyButton(...)
        if CanProceed() then return originalReady(...) end
    end
    local originalSetReady = SetLocalReady
    function SetLocalReady(ready, ...)
        if not ready or CanProceed() then return originalSetReady(ready, ...) end
    end
    local originalAutoStart = CheckGameAutoStart
    function CheckGameAutoStart(...)
        if CanProceed() then return originalAutoStart(...) end
    end
    if StartLaunchCountdown then
        local originalCountdown = StartLaunchCountdown
        function StartLaunchCountdown(...)
            if CanProceed() and PrepareRoster() then return originalCountdown(...) end
        end
    end
    -- These callbacks were registered before the first player icon was built.
    Controls.ReadyButton:RegisterCallback(Mouse.eLClick, OnReadyButton)
    Controls.ReadyCheck:RegisterCallback(Mouse.eLClick, OnReadyButton)
    -- Native room handlers recalculate auto-start. These extra handlers ensure
    -- the explanatory button state also refreshes on reconnect/config changes.
    local function Refresh()
        if not ContextPtr:IsHidden() then UpdateReadyButton() end
    end
    Events.GameConfigChanged.Add(Refresh)
    Events.PlayerInfoChanged.Add(Refresh)
    Events.MultiplayerPlayerConnected.Add(Refresh)
    Events.MultiplayerPrePlayerDisconnected.Add(Refresh)
    print("[BBC Trio] Lobby launch guard installed.")
end
