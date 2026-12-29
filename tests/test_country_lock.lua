-- Run from the installed mod directory with Lua 5.4.
local core = "UI/CountryLock/BBC_CountryLock.lua"
local wrapper = "UI/CountryLock/stagingroom.lua"
local cases = 0
local roster = {
    dok = {ID = "76561198431888766", Country = "CIVILIZATION_ENGLAND"},
    al_veri = {ID = "76561198107360916", Country = "CIVILIZATION_RUSSIA"},
    Napoleon_Dynamite = {ID = "76561198089424608", Country = "CIVILIZATION_IRAN"}
}
local slots, connected, localID, gameSeed, mapSeed, state
local function Player(name, country, id)
    local player = {name = name, country = country, id = id, observer = false, human = true}
    function player:GetNetworkIdentifer() return self.id end
    function player:GetValue(key)
        assert(key == "NETWORK_NAME")
        if self.networkName ~= nil then return self.networkName end
        if self.id then return self.name .. "@" .. self.id end
    end
    function player:GetNickName() return self.name end
    function player:GetCivilizationTypeName() return self.country end
    function player:GetSlotStatus() return self.observer and 3 or 1 end
    function player:IsHuman() return self.human end
    return player
end
local function Reset()
    slots, connected, localID = {}, {}, 0
    gameSeed, mapSeed, state = 3296256256, 3296256257, 2
    PlayerConfigurations = slots
    GameStateTypes = {GAMESTATE_PREGAME = 0}
    SlotStatus = {SS_OBSERVER = 3}
    GameConfiguration = {
        GetGameState = function() return state end,
        GetValue = function(key) assert(key == "GAME_SYNC_RANDOM_SEED"); return gameSeed end,
        GetMultiplayerPlayerIDs = function()
            local result = {}
            for id in pairs(slots) do result[#result + 1] = id end
            return result
        end
    }
    MapConfiguration = {GetValue = function(key) assert(key == "RANDOM_SEED"); return mapSeed end}
    Network = {
        IsPlayerConnected = function(id) return connected[id] or false end,
        GetLocalPlayerID = function() return localID end
    }
    Locale = {Lookup = function(key, ...) return key .. " " .. table.concat({...}, " ") end,
        ToUpper = function(text) return text end}
    dofile(core)
end
local function Add(id, name, country)
    local person = roster[name]
    slots[id] = Player(name, country or person.Country, person.ID)
    connected[id] = true
    return slots[id]
end
local function Check(expected, code)
    local allowed, actual = BBC_CountryLock.Check()
    assert(allowed == expected, "Unexpected country-lock result")
    if code then assert(actual == code, tostring(actual)) end
    cases = cases + 1
end
Reset(); Add(0, "dok"); Add(1, "al_veri"); Add(2, "Napoleon_Dynamite"); Check(true)
Reset(); Add(0, "dok", "CIVILIZATION_IRAN"); Check(false, "WRONG_COUNTRY")
Reset(); Add(0, "dok", "CIVILIZATION_RUSSIA"); Check(false, "WRONG_COUNTRY")
Reset(); Add(0, "dok", "CIVILIZATION_FRANCE"); Check(false, "WRONG_COUNTRY")
Reset(); Add(0, "dok"); Check(true) -- Opponents may be absent.
Reset(); Add(0, "dok"); local absent = Add(1, "al_veri", "CIVILIZATION_IRAN"); connected[1] = false; Check(true)
Reset(); localID = 4; Add(4, "dok"); Add(6, "al_veri"); Add(8, "Napoleon_Dynamite"); Check(true)
Reset(); local person = Add(0, "dok"); person.name = "renamed account"; Check(true)
Reset(); person = Add(0, "dok"); connected[0] = false; person.country = "CIVILIZATION_IRAN"; Check(false, "WRONG_COUNTRY")
Reset(); slots[0] = Player("dok", "CIVILIZATION_ENGLAND", "76561198000000000"); connected[0] = true; Check(false, "RESERVED_COUNTRY")
Reset(); slots[0] = Player("guest", "CIVILIZATION_FRANCE", "76561198000000000"); connected[0] = true; Check(true)
Reset(); slots[0] = Player("guest", "CIVILIZATION_IRAN", "76561198000000000"); slots[0].observer = true; connected[0] = true; Check(true)
Reset(); person = Add(0, "dok"); person.id = nil; Check(false, "IDENTITY_UNAVAILABLE")
Reset(); person = Add(0, "dok"); person.networkName = "dok@" .. roster.al_veri.ID; Check(false, "IDENTITY_UNAVAILABLE")
Reset(); person = Add(0, "dok"); person.id = 471623038; person.networkName = "dok@" .. roster.dok.ID; Check(true)
Reset(); person = Add(0, "dok"); person.id = nil; person.name = "dok@" .. roster.dok.ID; Check(false, "IDENTITY_UNAVAILABLE")
Reset(); Add(0, "dok", "CIVILIZATION_IRAN"); state = 0; Check(true) -- New game.
Reset(); Add(0, "dok", "CIVILIZATION_IRAN"); gameSeed = 123; Check(true)
Reset(); Add(0, "dok", "CIVILIZATION_IRAN"); mapSeed = 123; Check(true)
Reset(); Add(0, "dok"); gameSeed = -998711040; mapSeed = -998711039; Check(true)

-- Exercise the adapter around the MPH launch entry points.
Reset(); person = Add(0, "dok", "CIVILIZATION_IRAN")
local launches, ready, stops, popupCount = 0, 0, 0, 0
local engine = Network
engine.LaunchGame = function() launches = launches + 1; return "launched" end
local engineLaunch = engine.LaunchGame
local function Event()
    local event = {handlers = {}}
    event.Add = function(fn) event.handlers[#event.handlers + 1] = fn end
    event.Remove = function(fn)
        for i, handler in ipairs(event.handlers) do
            if handler == fn then table.remove(event.handlers,i); return end
        end
        error("Unknown handler")
    end
    return event
end
Events = {LeaveGameComplete = Event(), PlayerInfoChanged = Event(), GameConfigChanged = Event(), MultiplayerPlayerConnected = Event()}
local function Control()
    return {SetText = function() end, RegisterCallback = function(self, event, fn) self.callback = fn end}
end
Controls = {TitleLabel = Control(), ReadyButton = Control(), ReadyCheck = Control()}
Mouse = {eLClick = 1}
local shutdown, closed
ContextPtr = {SetShowHandler = function() end, IsHidden = function() return false end,
    SetShutdown = function(_,fn) shutdown=fn end}
OnShutdown = function() closed=true end
PopupDialog = {
    Close = function() end, AddTitle = function() end, AddText = function() end,
    AddButton = function() end, Open = function() popupCount = popupCount + 1 end
}
include = function(name)
    if name == "BBC_CountryLock" then dofile(core)
    elseif name == "BBC_StagingRoom_MPH_13X" then
        OnReadyButton = function() ready = ready + 1 end
        CheckGameAutoStart = function() return "auto" end
        OnShow = function() end
        StopCountdown = function() stops = stops + 1 end
    else error("Unexpected include " .. name) end
end
dofile(wrapper)
assert(Network == engine and engine.LaunchGame == engineLaunch, "Engine table must remain intact")
local mph = assert(io.open("UI/CountryLock/BBC_StagingRoom_MPH_13X.lua"))
local source = mph:read("*a")
mph:close()
local _,paths = source:gsub("BBC_LaunchGame%(%)","")
assert(paths==5 and not source:find("Network.LaunchGame",1,true))
for i = 1, paths do BBC_LaunchGame() end
assert(launches == 0 and popupCount == 1 and stops > 0)
Controls.ReadyButton.callback()
assert(ready == 0)
person.country = "CIVILIZATION_ENGLAND"
for _, handler in ipairs(Events.PlayerInfoChanged.handlers) do handler() end
assert(BBC_LaunchGame() == "launched" and launches == 1)
Controls.ReadyButton.callback()
assert(ready == 1)
assert(CheckGameAutoStart() == "auto")
print("PASS: " .. cases .. " roster cases; guarded launch, readiness, popup and recovery; native Network intact")

-- Reopen in place, then recreate the UI in the same Lua environment.
Events.LeaveGameComplete.handlers[1]()
state = 0
OnShow()
assert(BBC_LaunchGame()=="launched" and launches==2)
local oldLaunch = BBC_LaunchGame
local oldContext = ContextPtr
-- Simulate returning to the lobby after the frontend globals were cleared.
BBC_CountryLock = nil
local queued = Events.MultiplayerPlayerConnected.handlers[1]
queued()
for _,event in pairs(Events) do event.handlers[1]() end
shutdown()
assert(closed)
for _,event in pairs(Events) do assert(#event.handlers==0) end
ContextPtr=nil
queued()
assert(BBC_LaunchGame()==false)
print("PASS: stale lobby callbacks, guard lifetime and MPH shutdown")

ContextPtr = oldContext
dofile(wrapper)
assert(Network==engine and Network.LaunchGame==engineLaunch)
for _,event in pairs(Events) do assert(#event.handlers==1) end
queued()
assert(oldLaunch()==false)
OnShow()
assert(BBC_LaunchGame()=="launched" and launches==3)
Reset(); person=Add(0,"dok","CIVILIZATION_IRAN")
assert(BBC_LaunchGame()==false and launches==3)
shutdown()
print("PASS: new session, frontend reload, then protected save")
