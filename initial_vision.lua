-- Expanded Initial Vision by TC (Workshop 970242434), adapted for multiplayer.
-- Reveal each human's starting area once, with no local-player state.
local RADIUS = 10
local THREE_CONTINENTS_RADIUS = 200
local REVEALED = "BBC_INITIAL_VISION_REVEALED"

-- Visit each tile once, including wonders and occupied tiles. Remove the
-- temporary sight immediately so subsequent movement stays under fog of war.
local function RevealThreeContinents(start, visibility)
    local origin = start:GetIndex()
    local width, height = Map.GetGridSize()
    for index = 0, width * height - 1 do
        if Map.GetPlotDistance(origin, index) <= THREE_CONTINENTS_RADIUS then
            visibility:ChangeVisibilityCount(index, 1)
            visibility:ChangeVisibilityCount(index, -1)
        end
    end
end

local function RevealStartingAreas()
    if Game.GetCurrentGameTurn() ~= GameConfiguration.GetStartTurn() then return end

    local script = tostring(MapConfiguration.GetValue("MAP_SCRIPT") or "")
    if script:lower():match("bbc_template3%.lua$") then
        local test=MapConfiguration.GetValue("BBC_TEST_VISION")
        if test~=true and tonumber(test)~=1 and tostring(test):lower()~="true" then return end
    end
    local threeContinents = script:lower():match("bbc_threecontinents%.lua$") ~= nil
        or script:lower():match("bbc_template[123]%.lua$") ~= nil
    local players = PlayerManager.GetAliveMajors()
    table.sort(players, function(a, b) return a:GetID() < b:GetID() end)
    for _, player in ipairs(players) do
        if player:IsHuman() and not player:GetProperty(REVEALED) then
            local start = player:GetStartingPlot()
            local visibility = PlayersVisibility[player:GetID()]
            if start and visibility then
                if threeContinents then
                    RevealThreeContinents(start, visibility)
                else
                    local visited = {}
                    for dx = -RADIUS, RADIUS do
                        for dy = -RADIUS, RADIUS do
                            local plot = Map.GetPlotXYWithRangeCheck(
                                start:GetX(), start:GetY(), dx, dy, RADIUS)
                            if plot and not visited[plot:GetIndex()] then
                                local index = plot:GetIndex()
                                visited[index] = true
                                -- Leave natural wonders for ordinary exploration.
                                if not plot:IsNaturalWonder() then
                                    if plot:GetUnitCount() > 0 or plot:IsCity() then
                                        visibility:ChangeVisibilityCount(index, 0)
                                    else
                                        visibility:ChangeVisibilityCount(index, 1)
                                        visibility:ChangeVisibilityCount(index, -1)
                                    end
                                end
                            end
                        end
                    end
                end
                player:SetProperty(REVEALED, true)
            end
        end
    end
end

Events.TurnBegin.Add(RevealStartingAreas)
RevealStartingAreas()
