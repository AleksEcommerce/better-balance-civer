-- Extend the GS overview in place, keeping CQUI's mission history and filters.
include("EspionageOverview_Expansion1")

-- Use existing game glyphs. No dependency on BES promotion textures.
local icons = {
    TECHNOLOGIST="Science", CAT_BURGLAR="Culture", DEMOLITIONS="Production",
    CON_ARTIST="Gold", GUERILLA_LEADER="Strength", ROCKET_SCIENTIST="Science",
    SEDUCTION="Strength", DISGUISE="Movement", LINGUIST="Turn",
    QUARTERMASTER="Strength", ACE_DRIVER="Movement", SMEAR_CAMPAIGN="Culture",
    COVERT_ACTION="Culture", LICENSE_TO_KILL="Strength", SATCHEL_CHARGES="Production",
    SURVEILLANCE="Strength", POLYGRAPH="Science"
}

-- InstanceManager puts each acquired row at the end of its stack, even on reuse.
-- Read that row after CQUI has filled it. Never retain controls across refreshes.
local function rankLabel()
    local rows = Controls.OperativeStack:GetChildren()
    local last = rows[#rows]
    if last then
        for _,child in ipairs(last:GetChildren()) do
            if child:GetID()=="OperativeRank" then return child end
        end
    end
end

local function decorate(spy)
    local label=rankLabel()
    if not label then return end
    label:SetToolTipString("")
    if not spy then return end
    local xp=spy:GetExperience()
    local rank=Locale.Lookup(GetSpyRankNameByLevel(xp:GetLevel()))
    local badges,lines={}, {rank}
    local promotions=xp:GetPromotions() or {}
    if #promotions>0 then lines[#lines+1]=Locale.Lookup("LOC_BBC_SPY_RANK") end
    for _,id in ipairs(promotions) do
        local p=GameInfo.UnitPromotions[id]
        if p then
            local key=p.UnitPromotionType:gsub("^PROMOTION_SPY_","")
            local icon="[ICON_"..(icons[key] or "Strength").."]"
            badges[#badges+1]=icon
            lines[#lines+1]=icon.." "..Locale.Lookup(p.Name).."[NEWLINE]"..Locale.Lookup(p.Description)
        end
    end
    label:SetText(table.concat(badges).." "..rank)
    label:SetToolTipString(table.concat(lines,"[NEWLINE][NEWLINE]"))
end

local function wrap(base,show)
    if not base then return nil end
    return function(spy,...)
        base(spy,...)
        decorate(show and spy or nil)
    end
end
if Controls.OperativeStack then
    AddOperative=wrap(AddOperative,true)
    AddCapturedOperative=wrap(AddCapturedOperative,false)
    AddOffMapOperative=wrap(AddOffMapOperative,false)
end
