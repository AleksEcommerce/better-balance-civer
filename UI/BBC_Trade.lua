-- Local-only UI. Recommendations do not schedule offers, write game settings
-- or transmit the user's inventory, preferences or other players' prices.
include("BBC_TradeEngine")
local T,C,D=BBCTrade,Controls,DealItemTypes
local prefs,seen,alerts={},{},{}
local defaults={HORSES=20,IRON=30,NITER=30,COAL=40,OIL=60,GAS=40,ALUMINUM=40,URANIUM=30}
local me,mode,page,sheet,qty=-1,1,1,1,1
local list,quotes={},{}
local item,review,each,shown,toast=nil,nil,false,false,0
local render,reload
local function preference()
    if not prefs[me] then prefs[me]={} end
    return prefs[me]
end
local function reserve(r,profile)
    return (profile or preference())[r.ResourceType] or defaults[r.ResourceType:sub(10)] or 30
end
local function name(id) return Locale.Lookup(PlayerConfigurations[id]:GetCivilizationShortDescription()) end
local function text(k,v) C[k]:SetText(tostring(v)) end
local function status(s) text("Status",s) C.Status:SetToolTipString(s) end
local function bind(k,f) C[k]:RegisterCallback(Mouse.eLClick,f) end
local function notify(s)
    alerts[me]=s
    if shown then status(s) return end
    text("News",s)
    C.Alert:SetToolTipString(s)
    C.Alert:SetHide(false)
    toast=12
end
local function pages(t) return math.max(1,math.ceil(#t/8)) end
local function amount(x)
    return Players[me]:GetResources():GetResourceAmount(GameInfo.Resources[x.v].ResourceType)
end
local function info(x)
    if x.group==1 then
        local r=GameInfo.Resources[x.v]
        local n,net,extra=T.balance(me,r,reserve(r))
        return x.name.."   "..n.."   ("..(net>0 and "+" or "")..net..")    "..reserve(r).."    "..extra,extra
    end
    if x.group==2 and mode==1 then
        return x.name.."   × "..amount(x),math.max(0,amount(x)-1)
    end
    return x.name,0
end
local function warning()
    if mode~=1 then return "" end
    if item.group==1 then
        local r=GameInfo.Resources[item.v]
        local n,net=T.balance(me,r,reserve(r))
        local a=net<0 and "Расход превышает поступление. " or ""
        return a..(n-qty<reserve(r) and "После продажи запас окажется ниже резерва." or "")
    elseif item.group==2 and amount(item)<=qty then return "Вы продаёте последний экземпляр роскоши."
    elseif item.k==D.FAVOR and Players[me]:GetFavor()<=qty then
        local wc=Game.GetWorldCongress()
        local session=wc and wc:GetMeetingStatus()
        local left=session and session.TurnsLeft
        return "Вы отдаёте всё влияние."..(left and left>=0 and " До Конгресса осталось ходов: "..(left+1) or "")
    end
    return ""
end
local function cost(p)
    local s=p.cash>0 and p.cash.." [ICON_Gold]" or ""
    if p.rate>0 then s=s..(s~="" and " + " or "")..p.rate.." [ICON_Gold]/ход × 30" end
    return s
end
local function total(p) return (p.cash+30*p.rate)/(each and p.n or 1) end
local function sortPrices()
    table.sort(quotes,function(a,b)
        if total(a)==total(b) then return a.ai<b.ai end
        if mode==2 then return total(a)<total(b) end
        return total(a)>total(b)
    end)
end
local function row(k,s)
    C[k]:SetHide(not s)
    if s then text(k.."Text",s) C[k]:SetToolTipString(s) end
end
render=function()
    local lock=T.busy()
    for i=1,4 do C["Mode"..i]:SetDisabled(i==mode or lock) end
    text("NotifyText",preference().news and "Новые покупатели: вкл." or "Новые покупатели: выкл.")
    text("Left",mode==4 and "Ресурс    Запас (баланс)    Резерв    Излишек" or "Выберите товар или услугу")
    text("Right",mode==4 and "Рекомендации при продаже" or "Партнёр и цена   ·   "..(mode==2 and "вы платите" or "вы получаете"))
    local tips={"Личный резерв остаётся на вашем устройстве.","Измените его кнопками − и + ниже.","При дефиците рекомендация равна нулю.","Расход учитывает армию и энергетику.","Резерв можно нарушить вручную.","Поиск не заключает сделок.","Срок оплаты в рассрочку — 30 ходов.","Сумма за срок указана без дисконтирования."}
    for i=1,8 do
        local x=list[(page-1)*8+i]
        local p=quotes[(sheet-1)*8+i]
        local desc
        if x then
            desc=mode==2 and x.name or info(x)
            desc=(item==x and "► " or "")..desc
        end
        row("Item"..i,desc)
        C["Item"..i]:SetDisabled(lock)
        local offer
        if p then offer=name(p.ai).."   "..cost(p).."   ·   "..string.format("%.2f",total(p)) end
        row("Offer"..i,mode==4 and tips[i] or offer)
        C["Offer"..i]:SetDisabled(mode==4 or lock)
    end
    text("Pages",page.." / "..pages(list))
    text("Sheet",sheet.." / "..pages(quotes))
    text("SortText",each and "Сортировка за единицу" or "Сортировка по сумме")
    text("Qty",item and qty or "—")
    local label=item and item.name or "Товар не выбран"
    if item and mode==4 then label=label.."    ·    Личный резерв" end
    if item and mode~=4 then
        label=label.."    ·    "..(item.days>0 and "30 ходов" or "разово").."    "..warning()
    end
    text("Selected",label)
    C.Selected:SetToolTipString(label)
    C.Search:SetHide(mode==4)
    text("SearchText",lock and "Остановить поиск" or "Найти предложения")
    C.Search:SetDisabled(not item)
    C.Suggested:SetHide(mode~=1)
    C.Sort:SetHide(mode==4)
    C.Max:SetHide(mode==4 or mode==3)
    for _,k in ipairs({"Minus","Minus10","Plus","Plus10","Max","Suggested","Refresh"}) do
        C[k]:SetDisabled(lock or (k~="Refresh" and not item))
    end
end

local function selectItem(x)
    item,qty,quotes,sheet=x,1,{},1
    if x and mode==4 then qty=reserve(GameInfo.Resources[x.v]) end
    status(mode==4 and "Резервы действуют до выхода из партии." or "Укажите количество. Нажмите на цену для проверки условий.")
    render()
end
reload=function()
    list,page={},1
    if mode==4 then
        for r in GameInfo.Resources() do
            if r.ResourceClassType=="RESOURCECLASS_STRATEGIC" then
                list[#list+1]={v=r.Index,name=Locale.Lookup(r.Name),group=1,max=9999}
            end
        end
        table.sort(list,function(a,b) return a.name<b.name end)
    elseif mode==3 then
        list={{k=D.GOLD,name="Отдать золото сразу за выплаты по ходам",days=0,max=100000},
              {k=D.GOLD,name="Платить каждый ход за золото сразу",days=30,max=100000}}
    else list=T.catalog(me,mode==2) end
    selectItem(list[1])
    if not item then status("Нет доступных товаров. Проверьте контакты с ИИ и открытые переговоры.") end
end
local function adjust(n)
    if not item or T.busy() then return end
    qty=math.max(mode==4 and 0 or 1,math.min(item.max,math.floor(n)))
    quotes,sheet={},1
    if mode==4 then preference()[GameInfo.Resources[item.v].ResourceType]=qty end
    render()
end
local function reviewOffer(p)
    if not p or T.busy() then return end
    review=p
    local lot=item.name.." × "..qty..(item.days>0 and " (30 ходов)" or "")
    if mode==3 then lot=qty.." [ICON_Gold]"..(item.days>0 and "/ход × 30" or "") end
    text("Review","Сделка с ИИ  ·  "..name(p.ai))
    text("Give","Вы отдаёте   "..(mode==2 and cost(p) or lot))
    text("Take","Вы получаете   "..(mode==2 and lot or cost(p)))
    text("Risk",warning())
    C.Confirm:SetHide(false)
end
local function run(p)
    if not item or T.busy() then return end
    quotes,sheet={},1
    if T.sent() then return end
    local ok=T.start(me,item,qty,mode==2,p,function(results,msg)
        if not shown then return end
        if p then reload() status(msg) return end
        quotes=results
        sortPrices()
        if mode==1 and preference().news then
            local fresh={}
            seen[me]=seen[me] or {}
            local old=seen[me][item.key] or {}
            local buyers={}
            for _,v in ipairs(quotes) do
                buyers[v.ai]=true
                if not old[v.ai] then fresh[#fresh+1]=name(v.ai) end
            end
            seen[me][item.key]=buyers
            if #fresh>0 then msg="Новые покупатели: "..table.concat(fresh,", ") end
        end
        status(msg.."    ·    Предложений: "..#quotes)
        render()
    end)
    status(ok and (p and "Проверка выбранной сделки…" or "Запрашиваем цены у ИИ…") or "Дождитесь своего хода.")
    render()
end
local function close(except)
    T.stop(except)
    shown,review,quotes,item=false,nil,{},nil
    C.Confirm:SetHide(true)
    C.Window:SetHide(true)
end
local function toggle()
    if shown then close() return end
    me=Game.GetLocalPlayer()
    if me<0 or not Players[me] or not Players[me]:IsTurnActive() then return end
    shown=true
    C.Alert:SetHide(true)
    C.Window:SetHide(false)
    reload()
    if alerts[me] then status(alerts[me]) alerts[me]=nil end
end

-- Keep local reminders out of the multiplayer simulation and the network log.
local function onTurn()
    close()
    me=Game.GetLocalPlayer()
    if me<0 or not Players[me] then return end
    local messages={}
    for r in GameInfo.Resources() do
        if r.ResourceClassType=="RESOURCECLASS_STRATEGIC" then
            local _,net=T.balance(me,r,0)
            if net<0 then messages[#messages+1]=Locale.Lookup(r.Name).." ("..net..")" end
        end
    end
    if #messages>0 then messages={"Дефицит: "..table.concat(messages,", ")} end
    local now=Game.GetCurrentGameTurn()
    for _,p in ipairs(PlayerManager.GetAliveMajors()) do
        local id=p:GetID()
        if id~=me then
            for _,d in ipairs(DealManager.GetPlayerDeals(me,id) or {}) do
                for i in d:Items() do
                    if i:GetDuration()>0 and i:GetDuration()+i:GetEnactedTurn()-now==3 then
                        messages[#messages+1]="Через 3 хода истекает договор: "..name(id)
                        break
                    end
                end
            end
        end
    end
    alerts[me]=nil
    if #messages>0 then notify(table.concat(messages,"   ·   ")) end
end

bind("Launch",toggle)
bind("Alert",toggle)
bind("Close",function() close() end)
for i=1,4 do bind("Mode"..i,function() mode=i reload() end) end
for i=1,8 do
    bind("Item"..i,function() selectItem(list[(page-1)*8+i]) end)
    bind("Offer"..i,function() reviewOffer(quotes[(sheet-1)*8+i]) end)
end
bind("Refresh",reload)
bind("Prev",function() page=math.max(1,page-1) render() end)
bind("Next",function() page=math.min(pages(list),page+1) render() end)
bind("Back",function() sheet=math.max(1,sheet-1) render() end)
bind("Forward",function() sheet=math.min(pages(quotes),sheet+1) render() end)
bind("Sort",function() each=not each sheet=1 sortPrices() render() end)
bind("Notify",function() preference().news=not preference().news render() end)
bind("Minus",function() adjust(qty-1) end)
bind("Minus10",function() adjust(qty-10) end)
bind("Plus",function() adjust(qty+1) end)
bind("Plus10",function() adjust(qty+10) end)
bind("Max",function() if item then adjust(item.max) end end)
bind("Suggested",function()
    if not item then return end
    local _,n=info(item)
    if n>0 then adjust(n) else status("Нет излишков для продажи. Вы можете указать количество вручную.") end
end)
bind("Search",function()
    if T.sent() then status("Подтверждение уже отправлено. Дождитесь ответа.") return end
    if T.busy() then T.stop() status("Поиск остановлен") render() else run() end
end)
bind("Cancel",function() review=nil C.Confirm:SetHide(true) end)
bind("Accept",function()
    local p=review
    review=nil
    C.Confirm:SetHide(true)
    if p then run(p) end
end)

-- Prefer the actual LaunchBar over the fallback position on layouts without it.
local function mount()
    local stack=ContextPtr:LookUpControl("/InGame/LaunchBar/ButtonStack")
    if not stack then return end
    C.Launch:SetOffsetVal(0,0)
    C.Launch:ChangeParent(stack)
    stack:CalculateSize()
    LuaEvents.LaunchBar_Resize(stack:GetSizeX())
end
Events.LoadGameViewStateDone.Add(mount)
local action=Input.GetActionId("BBC_OpenTrade")
local function hotkey(k) if k==action and action~=-1 then toggle() end end
local function endTurn() close() C.Alert:SetHide(true) end
-- DiplomacyActionView calls this before the base game, synchronously.
local function intercept(from,to,s)
    if not shown then return false end
    if T.route(from,to,s) then return true end
    close(s.SessionID)
    return false
end
ExposedMembers.BBCTradeIntercept=intercept
-- The city dashboard reads only the current local player's reserve.
-- Do not depend on the trading window being opened first (or on its last owner).
local function cityStock(index)
    local id,r=Game.GetLocalPlayer(),GameInfo.Resources[index]
    local saved=prefs[id]
    local limit=reserve(r,saved or {})
    local n,net=T.balance(id,r,limit)
    return n,net,limit
end
ExposedMembers.BBC_TradeStock=cityStock
Events.InputActionTriggered.Add(hotkey)
Events.LocalPlayerTurnBegin.Add(onTurn)
Events.LocalPlayerTurnEnd.Add(endTurn)
ContextPtr:SetUpdate(function(dt)
    if T.busy() then
        if T.sent() then text("SearchText","Ждём подтверждения") end
        T.tick(dt)
    end
    if toast>0 then toast=toast-dt if toast<=0 then C.Alert:SetHide(true) end end
end)
ContextPtr:SetInputHandler(function(e)
    if shown and e:GetMessageType()==KeyEvents.KeyUp and e:GetKey()==Keys.VK_ESCAPE then
        if review then review=nil C.Confirm:SetHide(true) else close() end
        return true
    end
    return false
end,true)
-- BBC 2.11 opens this view without simulating a click or toggling it closed.
local function fromRelations()
    if not shown then toggle() end
end
ExposedMembers.BBC_OpenTradePanel=fromRelations
ContextPtr:SetShutdown(function()
    if ExposedMembers.BBC_OpenTradePanel==fromRelations then ExposedMembers.BBC_OpenTradePanel=nil end
    close()
    if ExposedMembers.BBC_TradeStock==cityStock then ExposedMembers.BBC_TradeStock=nil end
    if ExposedMembers.BBCTradeIntercept==intercept then ExposedMembers.BBCTradeIntercept=nil end
    Events.LoadGameViewStateDone.Remove(mount)
    Events.InputActionTriggered.Remove(hotkey)
    Events.LocalPlayerTurnBegin.Remove(onTurn)
    Events.LocalPlayerTurnEnd.Remove(endTurn)
end)
print("BBC 2.4 trade ready")
