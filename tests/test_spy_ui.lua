-- Run from the installed mod directory. No actual player orders are issued.
local function noop() end
local function value(x) return function() return x end end
local function control()
    return {SetHide=function(s,v) s.hidden=v end,IsHidden=function(s) return s.hidden end,
        SetText=function(s,v) s.text=v end,SetToolTipString=function(s,v) s.tip=v end,
        GetParent=noop,SetAnchor=noop,SetOffsetVal=noop,SetOffsetY=noop,
        SetParentRelativeSizeY=noop,SetSizeX=noop,CalculateSize=noop,SetScrollValue=noop,
        CalculateInternalSize=noop,RegisterCallback=function(s,_,fn) s.click=fn end}
end
local function panel()
    return setmetatable({},{__index=function(t,k) t[k]=control() return t[k] end})
end
Controls=panel()
local buttons,rows={},{}
ContextPtr={BuildInstanceForControl=function(_,name,t)
    assert(name=="DistrictsFilterInstance")
    t.DistrictsFilterButton=control()
    t.DistrictIcon=control()
    t.DistrictLabel=control()
    buttons[#buttons+1]=t
end}
function include() end
Mouse={eLClick=1}
Locale={Lookup=function(k) return k end,ToUpper=function(k) return k end}
function TruncateStringWithTooltip(c,_,s) c:SetText(s) end
local iran,faith,travel=true,5,true
local spy={GetUnitType=value(1),GetOwner=value(0),GetID=value(3)}
InterfaceModeTypes={SPY_TRAVEL_TO_CITY=1}
UI={GetHeadSelectedUnit=value(spy),GetInterfaceMode=function() return travel and 1 or 2 end}
Game={GetLocalPlayer=value(0),GetReligion=value({GetName=value("Faith")})}
PlayerConfigurations={[0]={GetCivilizationTypeName=function() return iran and "CIVILIZATION_IRAN" or "CIVILIZATION_ENGLAND" end}}
Players={[0]={GetReligion=value({GetReligionTypeCreated=function() return faith end}),
    GetDiplomacy=value({GetSourceTurnsRemaining=function(_,c) return c.intel end})}}
GameInfo={Units={{Spy=true}},UnitOperations={}}
for _,k in ipairs({"SIPHON_FUNDS","STEAL_TECH_BOOST","GREAT_WORK_HEIST","SABOTAGE_PRODUCTION",
    "NEUTRALIZE_GOVERNOR","RECRUIT_PARTISANS","BREACH_DAM","DISRUPT_ROCKETRY",
    "GAIN_SOURCES","LISTENING_POST","FOMENT_UNREST","FABRICATE_SCANDAL"}) do
    GameInfo.UnitOperations["UNITOPERATION_SPY_"..k]={Hash=k,Index=k,Description=k}
end
local function city(n,r,intel)
    return {GetOwner=value(1),GetID=value(n),GetName=value("City"..n),
        GetX=value(n),GetY=value(0),IsCapital=value(false),intel=intel,
        GetReligion=value({GetMajorityReligion=value(r)})}
end
local cities={city(1,5,0),city(2,7,3),city(3,-1,0)}
Map={GetPlot=function(x) return {GetIndex=value(x)} end}
UnitManager={
    GetTravelTime=function(_,c) return ({5,1,7})[c:GetID()] end,
    GetEstablishInCityTime=value(3),GetTimeToComplete=value(6),
    GetOperationDetailText=function(_,_,p) return ({"100","[ICON_Gold]250","?"})[p:GetIndex()] end,
    CanStartOperation=function(_,k,p)
        return k=="SIPHON_FUNDS" or (p:GetIndex()==3 and k=="STEAL_TECH_BOOST")
    end}
function UpdateCityBanner() end
function TeleportToSelectedCity() error("Unexpected order during preview") end
function AddDistrictIcons() end
function AddDestination(c)
    local inst=panel()
    inst.id=c:GetID()
    AddDistrictIcons(inst,c)
    rows[#rows+1]=inst
end
function RefreshDestinationList()
    for _,c in ipairs(cities) do AddDestination(c) end
end
function RefreshBottom()
    rows={}
    if travel then RefreshDestinationList() end
end
function Refresh() RefreshBottom() end
dofile("UI/BBC_IranNetworkChooser.lua")
Refresh()
assert(#buttons==17 and #rows==3)
assert(rows[1].TravelTime.text=="5+0" and rows[2].TravelTime.text=="1+3")
assert(rows[1].BannerBase.tip:find("LOC_BBC_NETWORK_NAME"))
assert(rows[3].BannerBase.tip:find("STEAL_TECH_BOOST"))
local function click(i) buttons[i].DistrictsFilterButton.click() end
click(16) assert(rows[1].id==2)
click(16) assert(rows[1].id==2 and rows[3].id==3)
click(16) assert(rows[1].id==3)
click(14) assert(#rows==1 and rows[1].id==1)
click(13) assert(#rows==0)
click(15) click(2) assert(#rows==1 and rows[1].id==3)
click(15) click(13) assert(#rows==1 and rows[1].id==2)
click(15) iran=false Refresh()
assert(rows[1].TravelTime.text=="5+3")
click(14) assert(#rows==1)
faith=-1 Refresh() assert(#rows==0)
travel=false Refresh()
assert(buttons[1].DistrictsFilterButton.hidden and #buttons==17)

-- A recycled overview row must not retain an earlier agent's information.
local label=control()
label.GetID=value("OperativeRank")
Controls.OperativeStack.GetChildren=value({{GetChildren=value({label})}})
GameInfo.UnitPromotions={[9]={UnitPromotionType="PROMOTION_SPY_TECHNOLOGIST",Name="Tech",Description="Steal boosts"}}
spy.GetExperience=value({GetLevel=value(2),GetPromotions=value({9})})
GetSpyRankNameByLevel=value("Agent")
AddOperative=noop
AddOffMapOperative=noop
dofile("UI/BBC_SpyOverview.lua")
AddOperative(spy)
assert(label.tip:find("Steal boosts") and label.text:find("ICON_Science"))
AddOffMapOperative({})
assert(label.tip=="")
print("PASS: destinations, intel, missions, sorting, faith, travel and promotions")
