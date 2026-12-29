-- HostGame only. Keep the source game's slot order, including the English host.
local leaders = {
    "LEADER_JOHNSON",
    "LEADER_RB_LUK",
    "LEADER_STR_UKRAINE_VOLODYMYR_ZELENSKYY",
    "LEADER_MOON",
    "LEADER_ROUHANI",
    "LEADER_BOLSONARO",
    "LEADER_MACRON",
    "LEADER_ERDOGAN",
    "LEADER_SALMAN",
    "LEADER_MODI",
    "LEADER_KIM",
    "LEADER_PUTIN",
    "LEADER_XI",
    "LEADER_MERKEL",
    "LEADER_TRUMP",
    "LEADER_NETANYAHU",
    "LEADER_ABE"
}
local previous, busy

local function configure(confirm)
    if Network.IsInSession() or GameConfiguration.GetGameState() ~= GameStateTypes.GAMESTATE_PREGAME then
        previous = nil
        return true
    end
    if MapConfiguration.GetValue("MAP_SCRIPT") ~= "BBC_Template1.lua" then
        -- A different map size manages its own counts. Undo only our leader picks.
        if previous then
            for id, old in pairs(previous) do
                local p = PlayerConfigurations[id]
                if p:GetLeaderTypeName() == leaders[id+1] then
                    p:SetLeaderName(old.name)
                    p:SetLeaderTypeName(old.type)
                    p:SetLeaderRandomPoolID(old.pool)
                end
            end
            previous = nil
        end
        return true
    end
    if not confirm and previous then return true end

    local names = {}
    for _, row in ipairs(CachedQuery("SELECT LeaderType, LeaderName FROM Players WHERE Domain = ?", "Players:Expansion2_Players")) do
        names[row.LeaderType] = row.LeaderName
    end
    for i, leader in ipairs(leaders) do
        if not names[leader] then return false, leader end
        if not PlayerConfigurations[i-1] then return false, "Slot "..i end
    end

    -- MPH caps the network default at eight. Apply after its map-size update.
    previous = previous or {}
    GameConfiguration.SetParticipatingPlayerCount(#leaders + GameConfiguration.GetHiddenPlayerCount())
    GameConfiguration.SetValue("CITY_STATE_COUNT", 24)
    for i, leader in ipairs(leaders) do
        local id = i-1
        local p = PlayerConfigurations[id]
        previous[id] = previous[id] or {
            name = p:GetLeaderName(), type = p:GetLeaderTypeName(), pool = p:GetLeaderRandomPoolID()
        }
        if p:GetSlotStatus() ~= SlotStatus.SS_TAKEN and id > 0 then
            p:SetSlotStatus(SlotStatus.SS_COMPUTER)
        end
        p:SetMajorCiv()
        p:SetLeaderRandomPoolID(LeaderRandomPoolTypes.LEADER_RANDOM_POOL_DEFAULT)
        p:SetLeaderName(names[leader])
        p:SetLeaderTypeName(leader)
    end
    Network.BroadcastGameConfig(true)
    local active = {}
    for _, id in ipairs(GameConfiguration.GetParticipatingPlayerIDs()) do active[id] = true end
    for i, leader in ipairs(leaders) do
        local p = PlayerConfigurations[i-1]
        if not active[i-1] or p:GetLeaderTypeName() ~= leader then return false, leader end
    end
    if GameConfiguration.GetValue("CITY_STATE_COUNT") ~= 24 then return false, "CITY_STATE_COUNT" end
    print("BBC Template 1: 17 leaders, 24 city-states")
    return true
end

local function apply(confirm)
    if busy then return false end
    busy = true
    local result, detail = configure(confirm)
    busy = false
    if result then return true end
    local message = "BBC Template 1 (17 + 24): " .. tostring(detail)
    print(message)
    if confirm then LuaEvents.MultiplayerPopup(message, "LOC_BBC_TEMPLATE1_NAME") end
    return false
end

function BBC_TemplateRefresh()
    apply(false)
end

function BBC_TemplateConfirm()
    return apply(true)
end
