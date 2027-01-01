include("PopupDialog")
include("BBC_AidRules")
local A, stack, prompt = BBC_Aid
local function loc(key,...) return Locale.Lookup("LOC_BBC_AID_"..key,...) end

local function selection()
    local id,u = Game.GetLocalPlayer(), UI.GetHeadSelectedUnit()
    if not stack or id < 0 or not u or u:GetOwner() ~= id then return end
    local plot = Map.GetPlot(u:GetX(),u:GetY())
    if not plot or plot:GetOwner() < 0 then return end
    local target,turn = plot:GetOwner(),Game.GetCurrentGameTurn()
    local reason = A.check(id,u,target,turn)
    if reason == "INVALID" then return end
    return u,target,turn,reason
end

local function refresh()
    if not stack then return end
    local u,target,turn,reason = selection()
    Controls.AidStack:SetHide(not u)
    if u then
        Controls.AidButton:SetDisabled(reason ~= nil)
        Controls.AidButton:SetAlpha(reason and 0.4 or 1)
        Controls.AidButton:SetToolTipString(loc(reason or "BUTTON"))
        Controls.AidStack:CalculateSize()
    end
    stack:CalculateSize()
    stack:ReprocessAnchoring()
end

local function ask()
    local u,to,turn,reason = selection()
    if prompt or not u or reason then return end
    local id,uid,x,y = u:GetOwner(),u:GetID(),u:GetX(),u:GetY()
    local row = GameInfo.Units[u:GetType()]
    local text = loc("CONFIRM",Locale.Lookup(row.Name),
        Locale.Lookup(PlayerConfigurations[to]:GetCivilizationShortDescription()),A.count(Players[id],turn)+1)
    -- Base the warning on upkeep only. Never read a foreign player's hidden reserves.
    local xp = GameInfo.Units_XP2[row.UnitType]
    if xp and xp.ResourceMaintenanceType and (xp.ResourceMaintenanceAmount or 0)>0 then
        text = text.."[NEWLINE]"..loc("UPKEEP",Locale.Lookup(GameInfo.Resources[xp.ResourceMaintenanceType].Name))
    end
    prompt = PopupDialogInGame:new("UnitPanelPopup")
    local dialog=prompt
    prompt:ShowYesNoDialog(text,function()
        if prompt~=dialog then return end
        prompt = nil
        local current,owner,now,blocked = selection()
        if current and current:GetID()==uid and owner==to and now==turn and not blocked
            and current:GetX()==x and current:GetY()==y and Game.GetLocalPlayer()==id then
            UI.RequestPlayerOperation(id,PlayerOperations.EXECUTE_SCRIPT,
                {OnStart="BBC_SendAid",unit=uid,target=to,turn=turn,x=x,y=y})
        end
        refresh()
    end,function() if prompt==dialog then prompt=nil end end)
end

local function attach()
    if stack then return end
    stack = ContextPtr:LookUpControl("/InGame/UnitPanel/SecondaryActionsStack")
    if not stack then return end
    Controls.AidStack:ChangeParent(stack)
    Controls.AidIcon:SetIcon("ICON_UNITCOMMAND_GIFT")
    Controls.AidButton:RegisterCallback(Mouse.eLClick,ask)
    refresh()
end
-- Ignore callbacks from a previous dialog, even if the same turn resumes.
local function selectionChanged() attach() refresh() end
local function endTurn()
    prompt=nil
    Controls.AidStack:SetHide(true)
end
local events={{Events.LoadGameViewStateDone,attach},{Events.UnitSelectionChanged,selectionChanged},
    {Events.UnitMoveComplete,refresh},{Events.LocalPlayerTurnBegin,refresh},
    {Events.LocalPlayerTurnEnd,endTurn},{Events.UnitDamageChanged,refresh}}
for _,e in ipairs(events) do e[1].Add(e[2]) end
ContextPtr:SetShutdown(function()
    for _,e in ipairs(events) do e[1].Remove(e[2]) end
    prompt,stack=nil,nil
end)
