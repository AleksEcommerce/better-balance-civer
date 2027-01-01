-- Extend only the GS summary. Retain the game's icons, team handling,
-- tooltip handlers, victory sorting and all native detail tabs.
include("WorldRankings_Expansion2")
local overall,player,team=PopulateOverallInstance,PopulateOverallPlayerIconInstance,PopulateOverallTeamIconInstance
local current
function PopulateOverallInstance(inst,kind,title)
    local api=ExposedMembers.BBC_WorldUI
    if api and not inst.BBCStack then
        local custom=api.stack(inst.ButtonBG)
        inst.PlayerStack:SetHide(true)
        inst.PlayerStack=custom
        inst.BBCStack=true
    end
    current=kind
    overall(inst,kind,title)
    current=nil
    if inst.BBCStack then
        inst.PlayerStack:CalculateSize()
        inst.ButtonBG:SetSizeY(math.max(164,132+inst.PlayerStack:GetSizeY()))
    end
end
local function decorate(inst,kind,data)
    local api=ExposedMembers.BBC_WorldUI
    if api and kind then
        inst.BBCValues=api.values(inst.BBCValues,inst.TopPlayer or inst.CivIconBackingFaded,kind,data,inst.TopPlayer~=nil)
    end
end
function PopulateOverallPlayerIconInstance(inst,kind,data,size)
    local result=player(inst,kind,data,size)
    decorate(inst,kind,data)
    return result
end
function PopulateOverallTeamIconInstance(inst,data,size,ribbon)
    local result=team(inst,data,size,ribbon)
    decorate(inst,current,data)
    return result
end
