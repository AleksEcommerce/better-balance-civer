-- Extend the GS/CQUI side panel. Opening the dashboard must not call GetData:
-- the game rebuilds the pending envoy allocations each time GetData runs.
include("citystates_CQUI_expansion2.lua")
local api = {
    kind=GetCityStateType, quests=GetQuests, bonus=GetBonusText,
    suzerain=GetSuzerainBonusText, pending=SumEnvoyChanges,
    focus=LookAtCityState, detail=OpenSingleViewCityState, envoys=OnOpenSendEnvoys
}
ExposedMembers.BBC_CityPanel = api
local shutdown=OnShutdown
ContextPtr:SetShutdown(function()
    if ExposedMembers.BBC_CityPanel==api then ExposedMembers.BBC_CityPanel=nil end
    shutdown()
end)
