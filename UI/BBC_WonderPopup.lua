-- Use one CQUI handler instead of recursively including every wonder popup.
include("wonderbuiltpopup_CQUI.lua")
local completed, show, stop = OnWonderCompleted, ShowPopup, StopSound
local current
local bridges = Modding.IsModActive("ccf5951c-1090-4241-8c14-13ab6de30300")
Events.WonderCompleted.Remove(completed)
function OnWonderCompleted(x, y, index, ...)
    local row = GameInfo.Buildings[index]
    if not row or not row.IsWonder then return end
    return completed(x, y, index, ...)
end
-- Preserve Port Lime's multiplayer suppression. Bridge construction must
-- never move the camera or lock a multiplayer client in cinematic mode.
if not (bridges and GameConfiguration.IsAnyMultiplayer()) then
    Events.WonderCompleted.Add(OnWonderCompleted)
end
function ShowPopup(data)
    current = data and data.buildingIndex
    return show(data)
end
function StopSound()
    local row = current and GameInfo.Buildings[current]
    current = nil
    if row and row.BuildingType then
        local suffix = row.BuildingType:match("^BUILDING_(.+)$")
        if suffix then UI.PlaySound("Stop_Wonder_Music" .. suffix) end
    end
    return stop()
end
