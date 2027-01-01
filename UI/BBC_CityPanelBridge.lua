-- Extend the GS/CQUI side panel. Opening the dashboard must not call GetData:
-- the game rebuilds the pending envoy allocations each time GetData runs.
include("citystates_CQUI_expansion2.lua")
local api = {
    kind=GetCityStateType, quests=GetQuests, bonus=GetBonusText,
    suzerain=GetSuzerainBonusText, pending=SumEnvoyChanges,
    focus=LookAtCityState, detail=OpenSingleViewCityState, envoys=OnOpenSendEnvoys
}
-- Capture CQUI's actual instances after it has assigned quests and callbacks.
-- Refiltering never calls GetData or ViewList: both can reset pending envoys.
local baseRow,baseList=AddCityStateRow,ViewList
local collecting
function AddCityStateRow(data)
    local row=baseRow(data)
    if collecting then
        collecting[#collecting+1]={data=data,ui=row,name=Locale.Lookup(data.Name)}
    end
    return row
end
function ViewList()
    collecting={}
    baseList()
    api.owner=Game.GetLocalPlayer()
    api.rows,collecting=collecting,nil
    if api.renderList then api.renderList() end
end
api.controls=Controls
ExposedMembers.BBC_CityPanel = api
local shutdown=OnShutdown
ContextPtr:SetShutdown(function()
    if ExposedMembers.BBC_CityPanel==api then ExposedMembers.BBC_CityPanel=nil end
    shutdown()
end)
