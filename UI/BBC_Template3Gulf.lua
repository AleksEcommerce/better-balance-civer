if MapConfiguration.GetValue("MAP_SCRIPT") ~= "BBC_Template3.lua" then return end

local function refresh()
    local visibility = PlayersVisibility[Game.GetLocalPlayer()]
    Controls.Gulf:SetHide(not (visibility and visibility:IsRevealed(35*140+114)))
end

local subscribed=false
local function initialize()
    if subscribed then refresh() return end
    subscribed=true
    local x,y,z = UI.GridToWorld(114,35)
    Controls.Gulf:SetWorldPositionVal(x,y,z or 0)
    refresh()
    Events.PlotVisibilityChanged.Add(refresh)
    Events.LocalPlayerTurnBegin.Add(refresh)
end
Events.LoadScreenClose.Add(initialize)
ContextPtr:SetShutdown(function()
    Events.LoadScreenClose.Remove(initialize)
    if subscribed then
        Events.PlotVisibilityChanged.Remove(refresh)
        Events.LocalPlayerTurnBegin.Remove(refresh)
    end
end)
