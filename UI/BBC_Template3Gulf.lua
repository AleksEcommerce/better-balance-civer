if MapConfiguration.GetValue("MAP_SCRIPT") ~= "BBC_Template3.lua" then return end

local function refresh()
    local visibility = PlayersVisibility[Game.GetLocalPlayer()]
    Controls.Gulf:SetHide(not (visibility and visibility:IsRevealed(35*140+114)))
end

local function initialize()
    local x,y,z = UI.GridToWorld(114,35)
    Controls.Gulf:SetWorldPositionVal(x,y,z or 0)
    refresh()
    Events.PlotVisibilityChanged.Add(refresh)
    Events.LocalPlayerTurnBegin.Add(refresh)
end
Events.LoadScreenClose.Add(initialize)
