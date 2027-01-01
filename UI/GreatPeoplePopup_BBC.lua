-- Gathering Storm and CQUI both load GreatPeoplePopup_* before Initialize.
-- Extend their tab registry, retaining notification, recruitment and Heroes hooks.
local addBase,resetBase=AddCustomTabs,ResetTabButtons
local labels={"LOC_BBC_UI_ALL_PEOPLE","LOC_BBC_UI_RACE","LOC_BBC_UI_FAVORITES"}
local selected
function ResetTabButtons()
    local view=ExposedMembers.BBC_PeopleTabs
    if view then view.hide() end
    selected=nil
    resetBase()
end
local function redraw()
    local view=ExposedMembers.BBC_PeopleTabs
    if selected and view and view.show(Controls.PopupContainer,selected) then
        Controls.PeopleScroller:SetHide(true)
        Controls.RecruitedArea:SetHide(true)
    end
end
function AddCustomTabs()
    addBase()
    for i,label in ipairs(labels) do
        AddTabInstance(label,function(button)
            if not ExposedMembers.BBC_PeopleTabs then return end
            ResetTabButtons()
            SetTabButtonsSelected(button)
            ResetGreatPeopleInstances()
            selected=i
            Refresh(redraw)
        end)
    end
end
