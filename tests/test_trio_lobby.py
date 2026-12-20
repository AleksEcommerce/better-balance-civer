"""Run with Python + lupa. Uses the installed mod by default, or argv[1]."""
from pathlib import Path
import re
import sys
from lupa import LuaRuntime

ROOT = Path(sys.argv[1]) if len(sys.argv) > 1 else Path.home() / (
    "Library/Application Support/Sid Meier's Civilization VI/"
    "Sid Meier's Civilization VI/Mods/Better Balance Civer"
)
code = (ROOT / 'Integrated/TrioLobby/BBC_TrioLobby.lua').read_text()
lua = LuaRuntime()
lua.execute('''
values = {BBC_REQUIRE_ORIGINAL_TRIO = 1}
saved, online, hotseat, cloud, host = false, true, false, false, true
launches, writes, broadcasts, stops, nativeReady, autoStarts = 0, 0, 0, 0, 0, 0
SlotStatus = {SS_TAKEN=3, SS_COMPUTER=1, SS_OBSERVER=4}
CivilizationLevelTypes = {CIVILIZATION_LEVEL_FULL_CIV=0}
GameConfiguration = {
    IsNetworkMultiplayer=function() return online end,
    IsHotseat=function() return hotseat end,
    IsPlayByCloud=function() return cloud end,
    IsSavedGame=function() return saved end,
    GetValue=function(k) return values[k] end,
    SetValue=function(k,v) writes=writes+1; values[k]=v end,
    GetMultiplayerPlayerIDs=function() return {0,1,2,3,4} end,
}
function Player(id, status)
    return {id=id, status=status or 3, connected=true,
        GetNetworkIdentifer=function(self) return self.id end,
        GetSlotStatus=function(self) return self.status end,
        GetCivilizationLevelTypeID=function() return 0 end}
end
PlayerConfigurations = {
    [0]=Player('76561198000000001'), [1]=Player('76561198000000002'),
    [2]=Player('76561198000000003'), [3]=Player('AI',1), [4]=Player('observer',4)
}
Network = {
    IsPlayerConnected=function(slot) return PlayerConfigurations[slot].connected end,
    IsNetSessionHost=function() return host end,
    GetLocalPlayerID=function() return 0 end,
    BroadcastGameConfig=function() broadcasts=broadcasts+1 end,
    LaunchGame=function() launches=launches+1 end,
}
engineNetwork = Network
Locale = {Lookup=function(key, arg) return key .. ':' .. tostring(arg or '') end}
Mouse = {eLClick=1}
function Control()
    return {SetDisabled=function(self,v) self.disabled=v end,
        SetToolTipString=function(self,v) self.tooltip=v end,
        SetText=function(self,v) self.text=v end,
        RegisterCallback=function(self,_,f) self.callback=f end}
end
Controls = {ReadyButton=Control(), ReadyCheck=Control(), StartLabel=Control()}
ContextPtr = {IsHidden=function() return false end}
Events = setmetatable({}, {__index=function(t,k)
    local event={handlers={},Add=function(f) end}; t[k]=event; return event
end})
function StopCountdown() stops=stops+1 end
function UpdateReadyButton()
    Controls.ReadyButton:SetDisabled(false); Controls.ReadyCheck:SetDisabled(false)
end
function SetLocalReady(v) nativeReady=nativeReady+1 end
function OnReadyButton() SetLocalReady(true) end
countdowns=0
function StartLaunchCountdown() countdowns=countdowns+1 end
function CheckGameAutoStart() autoStarts=autoStarts+1 end
''')
lua.execute(code)
lua.execute('''
BBC_TrioLobby_Install()
assert(Network ~= engineNetwork) -- Context-local facade; engine stays untouched.
assert(Network.IsPlayerConnected == engineNetwork.IsPlayerConnected)
assert(writes==0)
-- Ready does not commit the initial roster.
Controls.ReadyButton.callback()
assert(nativeReady==1 and writes==0)
PlayerConfigurations[2].connected=false
UpdateReadyButton()
assert(Controls.ReadyButton.disabled and Controls.ReadyCheck.disabled)
Controls.ReadyButton.callback(); SetLocalReady(true); CheckGameAutoStart(); Network.LaunchGame()
assert(nativeReady==1 and autoStarts==0 and launches==0 and writes==0)
SetLocalReady(false); assert(nativeReady==2) -- Unready remains possible.
-- Exactly three connected humans, observers and AI do not count.
PlayerConfigurations[2].connected=true
UpdateReadyButton(); assert(not Controls.ReadyButton.disabled)
StartLaunchCountdown()
assert(launches==0 and writes==1 and broadcasts==1 and countdowns==0)
StartLaunchCountdown(); assert(countdowns==1 and writes==1)
Network.LaunchGame() -- Acknowledge the published roster before launch.
assert(launches==1 and writes==1 and broadcasts==1)
originalRoster=values.BBC_ORIGINAL_TRIO_V1
assert(originalRoster=='v1|0:76561198000000001|1:76561198000000002|2:76561198000000003')
saved=true
Network.LaunchGame(); assert(launches==2 and writes==1)
-- Renaming has no effect; replacing a missing person with AI or another human blocks.
PlayerConfigurations[2].name='changed nickname'
Network.LaunchGame(); assert(launches==3)
PlayerConfigurations[2].connected=false
Network.LaunchGame(); assert(launches==3)
PlayerConfigurations[2].connected=true; PlayerConfigurations[2].status=1
Network.LaunchGame(); assert(launches==3)
PlayerConfigurations[2].status=3; PlayerConfigurations[2].id='someone else'
Network.LaunchGame(); assert(launches==3 and writes==1)
-- A saved roster cannot be disabled by toggling the visible setting.
values.BBC_REQUIRE_ORIGINAL_TRIO=0
Network.LaunchGame(); assert(launches==3)
values.BBC_REQUIRE_ORIGINAL_TRIO=1
PlayerConfigurations[2].id='76561198000000003'
-- All three present but in somebody else's slots: blocked.
PlayerConfigurations[0].id,PlayerConfigurations[1].id=PlayerConfigurations[1].id,PlayerConfigurations[0].id
Network.LaunchGame(); assert(launches==3)
PlayerConfigurations[0].id,PlayerConfigurations[1].id=PlayerConfigurations[1].id,PlayerConfigurations[0].id
Network.LaunchGame(); assert(launches==4)
-- Fourth human is not silently enrolled.
PlayerConfigurations[3].status=3
Network.LaunchGame(); assert(launches==4)
PlayerConfigurations[3].status=1
-- Missing/corrupt saved metadata never learns a replacement roster.
for _,bad in ipairs({'', 'v1|0:x|1:y', 'v1|0:x|1:y|1:z',
    'v1|0:x|1:x|2:z', 'v1|64:x|1:y|2:z', originalRoster..'|'}) do
    values.BBC_ORIGINAL_TRIO_V1=bad
    Network.LaunchGame(); assert(launches==4 and writes==1)
end
-- Unrestricted old saves and solo/network tests still launch normally.
values.BBC_ORIGINAL_TRIO_V1=nil; values.BBC_REQUIRE_ORIGINAL_TRIO=0
Network.LaunchGame(); assert(launches==5)
-- New game ignores a previous game's stale metadata; invalid IDs still block.
saved=false; values.BBC_REQUIRE_ORIGINAL_TRIO=1
PlayerConfigurations[2].id=nil
Network.LaunchGame(); assert(launches==5 and writes==1)
PlayerConfigurations[2].id='76561198000000002'
Network.LaunchGame(); assert(launches==5 and writes==1)
PlayerConfigurations[2].id='76561198000000003'
host=false; Network.LaunchGame(); assert(launches==5 and writes==1)
host=true; Network.LaunchGame(); assert(launches==5 and writes==2)
Network.LaunchGame(); assert(launches==6 and writes==2)
-- No guard in hotseat/cloud/single player, and no callbacks in the loaded world.
PlayerConfigurations[2].connected=false
hotseat=true; Network.LaunchGame(); assert(launches==7)
hotseat=false; cloud=true; Network.LaunchGame(); assert(launches==8)
cloud=false; online=false; Network.LaunchGame(); assert(launches==9)
''')

# The compatibility helper retains the installed game's stock icon/label logic.
helper = (ROOT / 'Integrated/TrioLobby/netconnectioniconlogic.lua').read_text()
source = Path('/Volumes/KINGSTON/Games/SteamRegular/steamapps/common/') / (
    "Sid Meier's Civilization VI/Civ6.app/Contents/Assets/Base/Assets/UI/"
    'Scripts/NetConnectionIconLogic.lua'
)
if source.exists():
    assert helper.startswith(source.read_text())
# Check syntax after removing Firaxis's optional Lua type annotations.
helper = re.sub(r':\s*(?:number|table|string|boolean)\b', '', helper)
compiled = lua.eval('load')(helper)
assert compiled is not None and not isinstance(compiled, tuple), compiled
# The helper must attach only to the lobby, not another front-end context.
lua.execute("ContextPtr.GetID=function() return 'JoiningRoom' end; include=function() error('unexpected include') end")
compiled()
lua.execute("ContextPtr.GetID=function() return 'StagingRoom' end; included=0; include=function(n) assert(n=='BBC_TrioLobby'); included=included+1 end")
compiled()
assert lua.globals().included == 1
print('PASS: trio identity/slot validation, reconnect, countdown/direct launch, metadata, opt-out and context isolation')
