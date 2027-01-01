-- Retain CQUI's GS amenities, power, loyalty, trade posts and great works.
-- Only Sukritact draws the district and wonder rows. Never edit shared city data.
include("citypaneloverview_expansion2_CQUI.lua")
local draw = ViewPanelBreakdown
function ViewPanelBreakdown(data)
    local id = Game.GetLocalPlayer()
    if id < 0 or not Controls.BuildingAndDistrictsStack or not Controls.WondersStack then
        return draw(data)
    end
    local rest = {}
    for k,v in pairs(data) do rest[k] = v end
    rest.BuildingsAndDistricts, rest.Wonders = {}, {}
    draw(rest)
    local enabled = GameCapabilities.HasCapability("CAPABILITY_CITY_HUD_WONDERS")
    local any = next(data.Wonders) ~= nil
    Controls.NoWondersArea:SetHide(not enabled or any)
    Controls.WondersArea:SetHide(not enabled or not any)
    LuaEvents.Suk_CityPanelOverview_Districts(id, data)
    LuaEvents.Suk_CityPanelOverview_Wonders(id, data, enabled and any)
end
