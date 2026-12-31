-- Keep Gathering Storm's chooser and its alliance/team checks.
include("EspionageChooser_Expansion1")

local baseBanner, baseTravel = UpdateCityBanner, TeleportToSelectedCity
local destination

local function networkSpy(city)
    local id = Game.GetLocalPlayer()
    if not city or id < 0 or city:GetOwner()==id or
        PlayerConfigurations[id]:GetCivilizationTypeName()~="CIVILIZATION_IRAN" then return end
    local spy=UI.GetHeadSelectedUnit()
    if not spy or spy:GetOwner()~=id then return end
    local info=GameInfo.Units[spy:GetUnitType()]
    if not info or not (info.Spy==true or info.Spy==1) then return end
    local religion=Players[id]:GetReligion():GetReligionTypeCreated()
    if religion and religion>0 and city:GetReligion():GetMajorityReligion()==religion then
        return spy
    end
end

function UpdateCityBanner(city)
    baseBanner(city)
    destination=nil
    if UI.GetInterfaceMode()~=InterfaceModeTypes.SPY_TRAVEL_TO_CITY then return end
    destination=city
    local spy=networkSpy(city)
    if spy then
        local turns=UnitManager.GetTravelTime(spy,city)
        Controls.TravelTime:SetText(tostring(turns))
        Controls.BannerBase:SetToolTipString(Locale.Lookup("LOC_ESPIONAGECHOOSER_TRAVEL_TIME_TOOLTIP",turns,0))
    end
end

function TeleportToSelectedCity()
    local spy=networkSpy(destination)
    if not spy then return baseTravel() end
    local id,uid=spy:GetOwner(),spy:GetID()
    local plot=Map.GetPlot(destination:GetX(),destination:GetY())
    local function send(index)
        UI.RequestPlayerOperation(id,PlayerOperations.EXECUTE_SCRIPT,
            {OnStart="BBC_IranDispatch",UnitID=uid,Destination=index})
    end
    -- Queue both changes through the same simulation stream as the order.
    send(plot:GetIndex())
    baseTravel()
    send(-1)
end

-- CQUI owns the panel layout. If its district template is absent, leave the
-- original travel flow above intact rather than attempting to build missing UI.
if not Controls.DistrictsFilterShownButton or not AddDistrictIcons or not AddDestination
    or not RefreshDestinationList or not RefreshBottom then return end

local function L(key) return Locale.Lookup("LOC_BBC_SPY_"..key) end
local nl="[NEWLINE]"
local keys={
    "SIPHON_FUNDS","STEAL_TECH_BOOST","GREAT_WORK_HEIST","SABOTAGE_PRODUCTION",
    "NEUTRALIZE_GOVERNOR","RECRUIT_PARTISANS","BREACH_DAM","DISRUPT_ROCKETRY",
    "GAIN_SOURCES","LISTENING_POST","FOMENT_UNREST","FABRICATE_SCANDAL"
}
local filters,buttons,ops={},{},{}
local sortMode,agentKey=0,nil
local queue,current,visible
local baseList,baseRow,baseIcons=RefreshDestinationList,AddDestination,AddDistrictIcons
local baseBottom,baseTopBanner=RefreshBottom,UpdateCityBanner
local selectedVisible=true
local listed=false
local function reset() filters={} sortMode=0 end

-- Reuse CQUI's button template. No standalone BES XML, textures or callbacks.
local function addButton(key,x,y,width,tip,action)
    local inst={}
    ContextPtr:BuildInstanceForControl("DistrictsFilterInstance",inst,Controls.DestinationPanel:GetParent())
    local b=inst.DistrictsFilterButton
    b:SetAnchor("L,T")
    b:SetOffsetVal(16+x,170+y)
    b:SetSizeX(width)
    inst.DistrictIcon:SetHide(true)
    inst.DistrictLabel:SetAnchor("C,C")
    inst.DistrictLabel:SetOffsetVal(0,0)
    b:SetToolTipString(tip)
    if action then
        b:RegisterCallback(Mouse.eLClick,function()
            action()
            Refresh()
            Controls.DestinationPanel:SetScrollValue(0)
        end)
    end
    buttons[key]=inst
end

local function build()
    if buttons.SORT then return end
    local panel=Controls.DestinationPanel
    panel:SetOffsetY(330)
    panel:SetParentRelativeSizeY(-330)
    for i,k in ipairs(keys) do
        local key=k
        local op=GameInfo.UnitOperations["UNITOPERATION_SPY_"..key]
        if op then
            ops[#ops+1]={key=key,op=op}
            addButton(key,((i-1)%4)*66,math.floor((i-1)/4)*32,64,
                Locale.Lookup(op.Description)..nl..L("FILTER"),
                function() filters[key]=not filters[key] end)
        end
    end
    addButton("BOOST",0,96,65,L("BOOST_TIP"),function() filters.BOOST=not filters.BOOST end)
    addButton("FAITH",67,96,100,L("FAITH_TIP"),function() filters.FAITH=not filters.FAITH end)
    addButton("CLEAR",169,96,93,L("CLR_TIP"),reset)
    addButton("SORT",0,128,154,L("SORT_TIP"),function() sortMode=(sortMode+1)%4 end)
    addButton("COUNT",156,128,106,L("TRAVEL"))
end

local function updateButtons()
    for key,inst in pairs(buttons) do
        local label
        if key=="COUNT" then label=L("CITIES").." "..visible
        elseif key=="SORT" then label=L("SORT"..sortMode)
        else label=L(key) end
        if filters[key] or (key=="SORT" and sortMode~=0) then
            label="[COLOR_POSITIVE_TEXT]"..label.."[ENDCOLOR]"
        end
        inst.DistrictLabel:SetText(label)
        inst.DistrictsFilterButton:SetHide(false)
    end
    buttons.COUNT.DistrictsFilterButton:SetToolTipString(visible==0 and L("NONE") or L("TRAVEL"))
end

-- Only accept an unambiguous integer amount. Do not rank missing estimates
-- as real payouts or mix in success probabilities from another city.
local function amount(text)
    local plain=tostring(text or ""):gsub("%b[]",""):gsub(" "," "):gsub(" "," ")
    plain=plain:match("^%s*(.-)%s*$")
    if plain:match("^%d%d?%d?[ ,.]%d%d%d$") then plain=plain:gsub("[ ,.]","") end
    return tonumber(plain:match("^%s*(%d+)%s*$"))
end

local function describe(city,spy)
    local id=Game.GetLocalPlayer()
    local player=Players[id]
    local religion=city:GetReligion():GetMajorityReligion()
    local own=player:GetReligion():GetReligionTypeCreated()
    local same=own and own>0 and religion==own
    local intel=player:GetDiplomacy():GetSourceTurnsRemaining(city) or 0
    if (filters.FAITH and not same) or (filters.BOOST and intel<=0) then return end
    local fast=networkSpy(city)~=nil
    local travel=UnitManager.GetTravelTime(spy,city)
    local setup=fast and 0 or UnitManager.GetEstablishInCityTime(spy,city)
    local plot=Map.GetPlot(city:GetX(),city:GetY())
    local row={city=city,fast=fast,travel=travel,setup=setup,total=travel+setup,
               count=0,gold=-1,index=plot:GetIndex(),intel=intel}
    local faith=religion and religion>0 and Game.GetReligion():GetName(religion)
    local lines={L("TRAVEL").."  "..travel.." + "..setup.." = "..row.total,
                 L("REL").."  "..(faith and Locale.Lookup(faith) or L("NO_REL"))}
    if fast then
        lines[#lines+1]="[COLOR_POSITIVE_TEXT]"..Locale.Lookup("LOC_BBC_NETWORK_NAME").."[ENDCOLOR]"
        lines[#lines+1]=L("NETWORK")
    end
    if intel>0 then lines[#lines+1]=L("BOOST_LEFT").." "..intel end
    local foreign=city:GetOwner()~=id
    local summary={}
    for _,entry in ipairs(ops) do
        local key,op=entry.key,entry.op
        -- Same preview query as GS. Never request an operation while browsing.
        local ok=foreign and UnitManager.CanStartOperation(spy,op.Hash,plot,false,true)
        if filters[key] and not ok then return end
        if ok then
            row.count=row.count+1
            local turns=UnitManager.GetTimeToComplete(op.Index,spy)
            local detail=Locale.Lookup(op.Description).."  ·  "..tostring(turns or "—").." "..L("TURN")
            if key=="SIPHON_FUNDS" then
                local raw=UnitManager.GetOperationDetailText(op.Index,spy,plot)
                row.gold=amount(raw) or -1
                if row.gold>=0 then detail=detail.."  [ICON_Gold]"..row.gold end
            end
            summary[#summary+1]=detail
        end
    end
    if foreign then
        lines[#lines+1]=L("OPS").."  "..row.count
        for _,s in ipairs(summary) do lines[#lines+1]=s end
        lines[#lines+1]=L("FORECAST")
    else
        lines[#lines+1]=L("COUNTER")
    end
    row.tip=table.concat(lines,nl)
    return row
end

-- Render the city on the existing CQUI row. Keep its district icons and click
-- handler. Travel and setup are separate even when instant setup applies.
local function decorate(inst,row)
    local city=row.city
    local marker=row.fast and "[COLOR_POSITIVE_TEXT][ICON_Faith][ENDCOLOR] " or ""
    if row.intel>0 then marker=marker.."[ICON_Strength] " end
    -- Keep comparisons visible when ranking cities instead of hiding the
    -- values in the tooltip. The timer always remains travel + establishment.
    if sortMode==2 and row.gold>=0 then marker=marker.."[ICON_Gold]"..row.gold.." " end
    if sortMode==3 then marker=marker.."("..row.count..") " end
    if city:IsCapital() and Players[city:GetOwner()]:IsMajor() then marker=marker.."[ICON_Capital] " end
    TruncateStringWithTooltip(inst.CityName,153,marker..Locale.ToUpper(city:GetName()))
    inst.TravelTime:SetText(row.travel.."+"..row.setup)
    inst.BannerBase:SetToolTipString(row.tip)
    inst.TravelTime:SetToolTipString(row.tip)
    inst.CityName:SetToolTipString(Locale.Lookup(city:GetName())..nl..row.tip)
end

function AddDistrictIcons(inst,city)
    baseIcons(inst,city)
    if current and inst~=Controls then decorate(inst,current) end
end

function UpdateCityBanner(city)
    baseTopBanner(city)
    if destination and not Controls.TravelTimeStack:IsHidden() then
        local spy=UI.GetHeadSelectedUnit()
        if spy then
            local row=describe(city,spy)
            if row then decorate(Controls,row) end
        end
    end
end

function AddDestination(city)
    if not queue then return baseRow(city) end
    -- GS and CQUI already checked diplomacy, teams, map visibility and districts.
    local spy=UI.GetHeadSelectedUnit()
    if not spy then return end
    local row=describe(city,spy)
    if row then queue[#queue+1]=row end
end

local function compare(a,b)
    if sortMode==2 and a.gold~=b.gold then return a.gold>b.gold end
    if sortMode==3 and a.count~=b.count then return a.count>b.count end
    if a.total~=b.total then return a.total<b.total end
    return a.index<b.index
end

function RefreshDestinationList()
    listed=true
    build()
    Controls.DestinationPanel:SetHide(false)
    queue={}
    baseList()
    local rows=queue
    queue=nil
    if sortMode~=0 then table.sort(rows,compare) end
    visible=#rows
    selectedVisible=destination==nil
    for _,row in ipairs(rows) do
        if destination and row.city:GetOwner()==destination:GetOwner()
            and row.city:GetID()==destination:GetID() then selectedVisible=true end
        current=row
        baseRow(row.city)
        current=nil
    end
    updateButtons()
    Controls.DestinationStack:CalculateSize()
    Controls.DestinationPanel:CalculateInternalSize()
end

function RefreshBottom()
    local travel=UI.GetInterfaceMode()==InterfaceModeTypes.SPY_TRAVEL_TO_CITY
    if travel then
        local spy=UI.GetHeadSelectedUnit()
        if not spy then return baseBottom() end
        local key=spy:GetOwner().."/"..spy:GetID()
        if key~=agentKey then reset() agentKey=key end
        if Controls.BannerBase:IsHidden() then destination=nil end
    end
    -- Counterspy mode can be entered without a change of interface mode.
    listed=false
    baseBottom()
    if not listed then
        destination=nil
        for _,inst in pairs(buttons) do inst.DistrictsFilterButton:SetHide(true) end
    elseif not selectedVisible then
        Controls.MissionGrid:SetHide(true)
        Controls.BannerBase:SetHide(true)
        Controls.DistrictInfo:SetHide(true)
        Controls.DistrictsScrollLeftButton:SetHide(true)
        Controls.DistrictsScrollRightButton:SetHide(true)
        Controls.SelectACityMessage:SetHide(false)
    end
end
