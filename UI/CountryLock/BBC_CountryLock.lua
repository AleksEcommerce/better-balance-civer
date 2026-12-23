-- Lobby-only country binding for the agreed existing campaign.
-- IDs were read from the original manual save, not from nicknames.
BBC_CountryLock = {}
local Lock = BBC_CountryLock
local GAME_SEED = 3296256256
local MAP_SEED = 3296256257
local ROSTER = {
    ["76561198431888766"] = {Name = "dok", Country = "CIVILIZATION_ENGLAND"},
    ["76561198107360916"] = {Name = "al_veri", Country = "CIVILIZATION_RUSSIA"},
    ["76561198089424608"] = {Name = "Napoleon_Dynamite", Country = "CIVILIZATION_IRAN"}
}
local COUNTRY_OWNERS = {
    CIVILIZATION_ENGLAND = ROSTER["76561198431888766"],
    CIVILIZATION_RUSSIA = ROSTER["76561198107360916"],
    CIVILIZATION_IRAN = ROSTER["76561198089424608"]
}

local function UnsignedSeed(value)
    local number = tonumber(value)
    if number then return number % 4294967296 end
    return nil
end

function Lock.IsProtectedGame()
    return GameConfiguration.GetGameState() ~= GameStateTypes.GAMESTATE_PREGAME
        and UnsignedSeed(GameConfiguration.GetValue("GAME_SYNC_RANDOM_SEED")) == GAME_SEED
        and UnsignedSeed(MapConfiguration.GetValue("RANDOM_SEED")) == MAP_SEED
end

local function SteamID(value)
    local text = tostring(value or "")
    if #text == 17 and text:match("^%d+$") then return text end
    return nil
end

local function PlayerSteamID(configuration)
    local direct = SteamID(configuration:GetNetworkIdentifer())
    -- NETWORK_NAME is the engine's serialized name@SteamID, not the editable nickname.
    local networkName = configuration:GetValue("NETWORK_NAME")
    local saved = type(networkName) == "string" and SteamID(networkName:match("@(%d+)$")) or nil
    if direct and saved and direct ~= saved then return nil end
    return direct or saved
end

function Lock.Check()
    if not Lock.IsProtectedGame() then return true end
    local slots = GameConfiguration.GetMultiplayerPlayerIDs()
    local ordered = {}
    for _, slot in ipairs(slots) do ordered[#ordered + 1] = slot end
    table.sort(ordered)
    for _, slot in ipairs(ordered) do
        local configuration = PlayerConfigurations[slot]
        if configuration then
            local connected = Network.IsPlayerConnected(slot)
                or (slot == Network.GetLocalPlayerID() and configuration:IsHuman())
            if connected and configuration:GetSlotStatus() ~= SlotStatus.SS_OBSERVER then
                local steamID = PlayerSteamID(configuration)
                if not steamID then
                    return false, "IDENTITY_UNAVAILABLE", configuration:GetNickName()
                end
                local expected = ROSTER[steamID]
                local chosen = configuration:GetCivilizationTypeName()
                if expected then
                    if chosen ~= expected.Country then
                        return false, "WRONG_COUNTRY", expected.Name, expected.Country
                    end
                else
                    local owner = COUNTRY_OWNERS[chosen]
                    if owner then
                        return false, "RESERVED_COUNTRY", owner.Name, owner.Country
                    end
                end
            end
        end
    end
    return true
end

function Lock.Message(code, name, country)
    if code == "WRONG_COUNTRY" then
        return Locale.Lookup("LOC_BBC_COUNTRY_LOCK_WRONG_COUNTRY", name,
            Locale.Lookup("LOC_" .. country .. "_NAME"))
    end
    if code == "RESERVED_COUNTRY" then
        return Locale.Lookup("LOC_BBC_COUNTRY_LOCK_RESERVED_COUNTRY",
            Locale.Lookup("LOC_" .. country .. "_NAME"), name)
    end
    return Locale.Lookup("LOC_BBC_COUNTRY_LOCK_IDENTITY_UNAVAILABLE", name or "?")
end
