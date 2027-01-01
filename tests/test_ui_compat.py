"""Run with python3 tests/test_ui_compat.py <Workshop/289070> and lupa.
Read installed dependencies only. No game files or persistent databases are written.
"""
import re
import sqlite3
import sys
import xml.etree.ElementTree as ET
from pathlib import Path
from lupa.lua54 import LuaRuntime

root = Path(__file__).resolve().parents[1]
ws = Path(sys.argv[1])
cqui = ws / '2115302648/Assets'
mph = ws / '2357532056/ui/Replacements/statusmessagepanel.lua'
suk = ws / '939149009/UI/Common'
mod = ET.parse(root / 'BetterBalance.modinfo')


def read(path):
    return path.read_text(encoding='utf-8-sig')


def active(criterion, mods):
    node = mod.find(f"./ActionCriteria/Criteria[@id='{criterion}']")
    return all((n.text in mods) != (n.get('inverse') == '1') for n in node.findall('ModInUse'))


def mod_id(folder):
    return ET.parse(next((ws / folder).glob('*.modinfo'))).getroot().get('id')


def check_config():
    c, s = mod_id('2115302648'), mod_id('939149009')
    for enabled in (False, True):
        group = {c, s, mod_id('2357532056')}
        if enabled:
            group.add('2778f75d-9c72-4919-a081-620f6482f5d6')
        for crit in ('BBC_ActionGS', 'BBC_SukCquiGS'):
            assert active(crit, group) and not active(crit, group - {c})
            assert active(crit, group - {s}) == (crit == 'BBC_ActionGS')
            imports = mod.findall(f"./InGameActions/ImportFiles[@criteria='{crit}']/File")
            scripts = mod.findall(f"./InGameActions/ReplaceUIScript[@criteria='{crit}']")
            assert len(scripts) == (1 if crit == 'BBC_ActionGS' else 3)
            for script in scripts:
                path = script.findtext('Properties/LuaReplace')
                assert path in [n.text for n in imports] and (root / path).is_file()
                assert int(script.findtext('Properties/LoadOrder')) > 6062
    assert 'plottooltip_CQUI_expansion2.lua' in read(suk / 'Suk_PlotTooltips.lua')
    assert 'UserForced' in read(mph.parents[1] / 'Additions/MPHOptions.lua')


def check_units():
    base, extra = mod_id('1362931045'), '95a19601-3019-43c6-95a9-ee008d52c10f'
    crit = 'BBC_SmallMod_unique_units_all'
    assert active(crit, {base}) and not active(crit, {base, extra}) and not active(crit, set())
    for part, key in [('FrontEndActions','Config'), ('InGameActions','')]:
        table = key + 'EnabledUniqueUnits'
        action = mod.find(f"./{part}/UpdateDatabase[@criteria='{crit}']")
        assert action.findtext('Properties/LoadOrder') == '4'
        settings = ws / '1362931045/Data' / ('MOARUniqueUnits'+key+'UserSettings.sql')
        external = ws / '1832546250/Data' / ('MOARUniqueUnits'+key+'_EnabledAll.sql')
        def result(sql):
            db = sqlite3.connect(':memory:')
            db.executescript(read(settings))
            db.executescript(read(sql))
            assert not db.execute('select * from UnitsToDelete').fetchall()
            assert not db.execute('select * from '+table+' where Enabled<>1').fetchall()
            return db.execute('select * from '+table+' order by Type').fetchall()
        rows = result(root / action.findtext('File'))
        assert rows
        if external.exists():
            assert rows == result(external)
        print(part, len(rows), 'enabled, compared to external:', external.exists())


def lua():
    vm = LuaRuntime()
    vm.execute("""
        function noop() end
        function no() return false end
        function yes() return true end
        function include() end
        function events()
            return setmetatable({}, {__index=function(t,k)
                local list={}
                local e=setmetatable({
                    Add=function(f) assert(f) table.insert(list,f) end,
                    Remove=function(f) for i,v in ipairs(list) do if v==f then table.remove(list,i) return end end end,
                    count=function() return #list end
                },{__call=function(_,...) for _,f in ipairs(list) do f(...) end end})
                t[k]=e
                return e
            end})
        end
        Events,LuaEvents=events(),events()
        ContextPtr={RequestRefresh=noop,SetShutdown=function(_,f) shutdown=f end}
        cfg={}
        GameConfiguration={GetValue=function(k) return cfg[k] end,IsAnyMultiplayer=yes}
        turn=7
        Game={GetLocalPlayer=function() return 0 end, GetCurrentGameTurn=function() return turn end,
            IsAllowStrategicCommands=yes}
        GameCapabilities={HasCapability=yes}
        GameInfo={}
        Locale={Lookup=function(k) return k end}
    """)
    return vm


def source(path, *functions):
    # Civ VI adds type annotations to Lua. Exercise the installed handlers in memory.
    s = read(path)
    if functions:
        s = '\n'.join(re.search(r'^function '+name+r'\s*\(.*?^end\b',s,re.M|re.S)[0] for name in functions)
    return re.sub(r':\s*(number|string|boolean|table|object)\b','',s)


def test_turn():
    vm = lua()
    vm.execute(source(cqui/'UI/actionpanel.lua','CQUI_CheckPolicyCanBeChanged','DoEndTurn','OnInputHandler'))
    vm.execute("""
        p={IsTurnActive=yes,CanUnreadyTurn=no,CivicCompletedThisTurn=yes,PolicyChangeMade=no,
           GetCivicCompletedThisTurn=function() return 2 end,GetCulture=function(self) return self end}
        Players={[0]=p}
        GameInfo.Civics={[2]={CivicType="NEW"}}
        cfg.CQUI_ShowPolicyReminder=true
        EndTurnBlockingTypes={NO_ENDTURN_BLOCKING=0,ENDTURN_BLOCKING_UNITS=1}
        NotificationManager={GetFirstEndTurnBlocking=function() return 0 end}
        InterfaceModeTypes={SELECTION=1}
        ActionTypes={ACTION_ENDTURN=1,ACTION_UNREADYTURN=2}
        pop,actions,units=0,0,0
        UI={IsTurnTimerElapsed=no, IsProcessingMessages=no,GetInterfaceMode=function()return 1 end,
            PlaySound=noop,RequestAction=function(a) actions=actions+1 last=a end,
            SelectNextReadyUnit=function() units=units+1 end}
        CheckUnitsHaveMovesState=no CheckCityRangeAttackState=no CQUI_CheckEncampmentRangeAttackState=no
        AllowAutoEndTurn_Expansion=function() return not congress end
        LuaEvents.CQUI_ShowPolicyReminderPopup.Add(function() pop=pop+1 end)
    """)
    vm.execute(read(root/'UI/BBC_ActionPanel.lua'))
    vm.execute("""
        DoEndTurn(1) assert(units==1 and pop==0)
        assert(not AllowAutoEndTurn_Expansion())
        DoEndTurn() DoEndTurn() assert(pop==1 and actions==0)
        LuaEvents.OnCQUIPolicyReminderClose()
        DoEndTurn() assert(actions==1 and last==1 and AllowAutoEndTurn_Expansion())
        congress=true assert(not AllowAutoEndTurn_Expansion())
        turn=8 p.CanUnreadyTurn=yes DoEndTurn() assert(last==2 and actions==2)
        p.CanUnreadyTurn=no DoEndTurn() assert(pop==2)
        LuaEvents.OnCQUIPolicyReminderOpenedChangePolicy()
        assert(not CQUI_CheckPolicyCanBeChanged())
        turn=9 p.PolicyChangeMade=yes assert(not CQUI_CheckPolicyCanBeChanged())
        p.PolicyChangeMade=no cfg.CQUI_ShowPolicyReminder=false assert(not CQUI_CheckPolicyCanBeChanged())
        cfg.CQUI_ShowPolicyReminder=true GameInfo.Civics[2].CivicType="CIVIC_FUTURE_CIVIC"
        assert(not CQUI_CheckPolicyCanBeChanged())
        Keys={VK_RETURN=13} KeyEvents={KeyUp=1} IsTutorialRunning=no
        OnInputHandler({GetMessageType=function()return 1 end,GetKey=function()return 13 end,IsShiftDown=yes})
        assert(actions==3 and last==1)
        shutdown() assert(LuaEvents.CQUI_ShowPolicyReminderPopup.count()==1)
    """)


def test_messages():
    vm = lua()
    vm.execute("""
        ReportingStatusTypes={GOSSIP=1,DEFAULT=0}
        PlayerConfigurations={[0]={GetLeaderTypeName=function()return leader end}}
        function CQUI_TrimGossipMessage(s) return s:match('^src (.*)') end
        RealizeMainAreaPosition=noop OnLocalTurnEnd=noop
        OnMultplayerPlayerConnected=noop OnMultiplayerPrePlayerDisconnected=noop
        received=0
        function AddDefault(m) received=received+1 last=m end
        function AddGossip(_,m) AddDefault(m) end
        GameInfo.Gossips={[1]={Message='LOC_GOSSIP_TRADE_DEAL'},[2]={Message='LOC_GOSSIP_PILLAGE'},
            [3]={GossipType='GOSSIP_SPY_GREAT_WORK_HEIST'}}
        GameInfo.CQUI_Settings={CQUI_TrimGossip={Value=1}}
    """)
    db=sqlite3.connect(':memory:')
    db.executescript(read(cqui/'cqui_databaseschema.sql'))
    db.executescript(read(cqui/'cqui_settings.sql'))
    db.executescript(read(root/'trade_gossip.sql'))
    for key,v in db.execute("select Setting,Value from CQUI_Settings where Setting like 'CQUI_LOC_GOSSIP_%'"):
        vm.globals().GameInfo.CQUI_Settings[key]=vm.table(Value=v)
    for suffix in ('TRADE_DEAL','TRADE_RENEGE','DELEGATION','EMBASSY','INQUISITION_LAUNCHED',
                   'RELIC_RECEIVED','RESEARCH_AGREEMENT','PROJECT_STARTED',
                   'SPY_GREAT_WORK_HEIST_DETECTED','SPY_GREAT_WORK_HEIST_UNDETECTED'):
        assert vm.globals().GameInfo.CQUI_Settings['CQUI_LOC_GOSSIP_'+suffix].Value == 1
    vm.execute('local g_spec=false\n'+source(mph,'OnStatusMessage','LateInitialize','OnShutdown'))
    vm.execute(source(cqui/'UI/Panels/StatusMessagePanel_CQUI.lua'))
    vm.execute(read(root/'UI/BBC_StatusMessages.lua'))
    vm.execute("""
        LateInitialize() LateInitialize()
        assert(Events.StatusMessage.count()==1 and Events.MultiplayerPlayerConnected.count()==1)
        Events.StatusMessage("src Iran and Russia",7,1,1)
        assert(received==1 and last=="Iran and Russia")
        Events.StatusMessage("raid",7,1,2) assert(received==1)
        Events.StatusMessage("theft",7,1,3) assert(received==2)
        cfg.CQUI_LOC_GOSSIP_TRADE_DEAL=false
        Events.StatusMessage("trade",7,1,1) assert(received==2)
        Events.WorldTextMessage(0,nil,1,2,"map")
        LuaEvents.Custom_StatusMessage("custom",7,0)
        LuaEvents.CQUI_AddStatusMessage("tech",7,4)
        assert(received==5 and last=="[ICON_SCIENCE]tech")
        leader="LEADER_SPECTATOR" cfg.CQUI_LOC_GOSSIP_TRADE_DEAL=true
        Events.StatusMessage("trade",7,1,1) assert(received==5)
        shutdown()
        assert(Events.StatusMessage.count()==0 and Events.WorldTextMessage.count()==0)
        assert(LuaEvents.Custom_StatusMessage.count()==0 and Events.MultiplayerPlayerConnected.count()==0)
    """)


def test_city_and_wonders():
    vm = lua()
    vm.execute("""
        Controls={BuildingAndDistrictsStack={},WondersStack={},
            NoWondersArea={SetHide=noop},WondersArea={SetHide=noop}}
        data={BuildingsAndDistricts={1},Wonders={2},TradingPosts={3},GreatWorks={4}}
        function ViewPanelBreakdown(d)
            assert(#d.BuildingsAndDistricts==0 and #d.Wonders==0)
            assert(d.GreatWorks[1]==4 and d.TradingPosts[1]==3)
        end
        LuaEvents.Suk_CityPanelOverview_Districts.Add(function(id,d)
            assert(id==0 and d==data and d.BuildingsAndDistricts[1]==1) districts=true
        end)
        LuaEvents.Suk_CityPanelOverview_Wonders.Add(function(id,d,show)
            assert(id==0 and d==data and show and d.Wonders[1]==2) wonders=true
        end)
    """)
    vm.execute(read(root/'UI/BBC_CityOverview.lua'))
    vm.execute('ViewPanelBreakdown(data) assert(districts and wonders)')
    for mp, bridges in ((False,True),(True,True),(True,False)):
        vm=lua()
        vm.globals().mp,vm.globals().bridgesActive=mp,bridges
        vm.execute("""
            Modding={IsModActive=function() return bridgesActive end}
            GameConfiguration.IsAnyMultiplayer=function() return mp end
            GameInfo.Buildings={{IsWonder=false},{IsWonder=true,BuildingType='BUILDING_TEST'}}
            count=0
            function OnWonderCompleted() count=count+1 end
            Events.WonderCompleted.Add(OnWonderCompleted)
            ShowPopup=noop StopSound=noop
            UI={PlaySound=function(s) sound=s end}
        """)
        vm.execute(read(root/'UI/BBC_WonderPopup.lua'))
        vm.execute("""
            Events.WonderCompleted(0,0,1)
            Events.WonderCompleted(0,0,2)
            assert(count==((bridgesActive and mp) and 0 or 1))
            ShowPopup({buildingIndex=2}) StopSound()
            assert(sound=='Stop_Wonder_MusicTEST')
        """)


check_config()
test_city_and_wonders()
check_units()
test_turn()
test_messages()
print('BBC 2.7 UI compatibility OK')
