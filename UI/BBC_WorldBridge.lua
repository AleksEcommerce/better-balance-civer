-- Extend only the GS summary. Retain the game's icons, team handling,
-- tooltip handlers, victory sorting and all native detail tabs.
include("WorldRankings_Expansion2")
local overall,player,team=PopulateOverallInstance,PopulateOverallPlayerIconInstance,PopulateOverallTeamIconInstance
-- The GS instance manager owns PlayerStack for its entire lifetime.
-- Leave all native roots in place, including recycled icons and team ribbons.
local current
function PopulateOverallInstance(inst,kind,title)
    local stack=inst.PlayerStack
    stack:SetHide(false)
    stack:SetStackPadding(8)
    stack:SetWrapWidth(360)
    stack:SetOffsetVal(70,117)
    local frame={kind=kind,icons={}}
    current=frame
    overall(inst,kind,title)
    current=nil
    stack:CalculateSize()
    stack:ReprocessAnchoring()
    local rows=math.ceil(#frame.icons/8)
    -- Scores sit outside the two rows, never between neighboring icons.
    -- Larger lobbies keep native tooltip details for any interior rows.
    for i,values in ipairs(frame.icons) do
        local row=math.ceil(i/8)
        if row==1 then values.Root:SetOffsetVal(0,-34)
        elseif row==rows then values.Root:SetOffsetVal(0,39)
        else values.Root:SetHide(true) end
    end
    -- Wrapped GS stacks can report only the first row during initial layout.
    -- Reserve both caption lines and a margin above the next victory card.
    local iconHeight=math.max(stack:GetSizeY(),rows*44)
    inst.ButtonBG:SetSizeY(math.max(164,117+iconHeight+(rows>1 and 59 or 16)))
end
local function decorate(inst,kind,data)
    local api=ExposedMembers.BBC_WorldUI
    if api and current and kind then
        inst.BBCValues=api.values(inst.BBCValues,inst.TopPlayer or inst.CivIconBackingFaded,kind,data,inst.TopPlayer~=nil)
        if not inst.TopPlayer then table.insert(current.icons,inst.BBCValues) end
    end
end
function PopulateOverallPlayerIconInstance(inst,kind,data,size)
    local result=player(inst,kind,data,size)
    decorate(inst,kind,data)
    return result
end
function PopulateOverallTeamIconInstance(inst,data,size,ribbon)
    local result=team(inst,data,size,ribbon)
    decorate(inst,current and current.kind,data)
    return result
end
