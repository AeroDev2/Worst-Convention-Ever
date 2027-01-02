-- Worst Convention Ever | client HUD and contextual interactions | v1.1.41.1
local Players=game:GetService("Players")
local UIS=game:GetService("UserInputService")
local RunService=game:GetService("RunService")
local ReplicatedStorage=game:GetService("ReplicatedStorage")
local player=Players.LocalPlayer
local TweenService=game:GetService("TweenService")
local shared=ReplicatedStorage:WaitForChild("WCE")
local config=require(shared:WaitForChild("Config"))
local remote=shared:WaitForChild("Gameplay")
local playerGui=player:WaitForChild("PlayerGui")
if playerGui:GetAttribute("WCE_ClientBooting") then
    warn("[WCE Startup] Duplicate WCE_Client ignored.")
    return
end
playerGui:SetAttribute("WCE_ClientBooting",true)
playerGui:SetAttribute("WCE_HUDConnected",false)
playerGui:SetAttribute("WCE_AccountSynced",false)
local account=require(shared:WaitForChild("AccountInbox")).new(function(reason)
    warn("[WCE Startup] Account snapshot could not update the HUD: "..reason)
end)
-- Install this listener BEFORE waiting for map replication or building the UI.
-- Other gameplay messages still use the existing contextual handler below.
remote.OnClientEvent:Connect(function(kind,data)
    if kind=="State" then account:receive(data) end
end)
print("[WCE Startup] Client receiver v1.1.41.1 | config="..tostring(config.Version))
if config.Version~="v1.1.41.1" then warn("[WCE Startup] Mixed client/config revisions. Reconnect Rojo and verify source.") end
if not game:IsLoaded() then game.Loaded:Wait() end
local state={Money=0,OwnsHotel=false,Inventory={},Equipment={},Wardrobe={},Permits={},PeerEnabled=false}
local loaded=false
local current, panelData
local placement,stopPlacement
local mirrorAngle=0
local safeRoom=false
local selectedBuyer
local draft
local pendingOffer
local activeRound
local roundGeneration=0
local timerLabel
local jobTimer,jobFill,jobGate,jobTimingLabel
local jobLastSent=-math.huge
local machineTab="Stock"
local machineChoice,machinePending,clawTimer
local boothPrices={}
local bulkQuantity=5
local boothEditing
local boothRestocking=false
local restockReceivedAt=0
local restockButtons={}
local drops={}
local guideData,attendanceData,guideShow,guideMarker,guideRefresh
local monetizationData
local colors
do
    local ok,palette=pcall(function() return require(assert(shared:FindFirstChild("UITheme"),"UITheme not synced")) end)
    if ok then colors=palette
    else
        warn("[WCE UI] Palette unavailable; using signature fallback colors.")
        colors={Bg=Color3.fromRGB(29,27,39),Surface=Color3.fromRGB(44,41,56),
            Accent=Color3.fromRGB(251,191,65),White=Color3.fromRGB(230,230,255),Black=Color3.fromRGB(30,0,30),
            Muted=Color3.fromRGB(188,184,199),Green=Color3.fromRGB(106,225,145),Red=Color3.fromRGB(255,126,124),
            normalize=function() end,normalizeObject=function() end}
    end
    colors.Ink=colors.White
end

local function make(class,parent,props)
    local obj=Instance.new(class)
    for k,v in pairs(props or {}) do obj[k]=v end
    if obj:IsA("GuiObject") and parent and parent:FindFirstChildOfClass("UIListLayout") then
        obj.LayoutOrder=#parent:GetChildren()
    end
    if obj:IsA("GuiObject") or obj:IsA("UIStroke") or obj:IsA("UIGradient") then colors.normalizeObject(obj) end
    obj.Parent=parent
    return obj
end
local function corner(o,r)
    make("UICorner",o,{CornerRadius=UDim.new(0,r or 9)})
end
local function label(parent,text,height,size,color)
    return make("TextLabel",parent,{Text=text,Size=UDim2.new(1,0,0,height),BackgroundTransparency=1,
        TextColor3=color or colors.Ink,TextSize=size,Font=Enum.Font.GothamMedium,
        TextXAlignment=Enum.TextXAlignment.Left,TextWrapped=true})
end
local function button(parent,txt,callback,enabled,transaction)
    local b=make("TextButton",parent,{Text=txt,Size=UDim2.new(1,0,0,45),TextColor3=enabled==false and colors.Muted or colors.Ink,
        BackgroundColor3=enabled==false and colors.Bg or colors.Surface,Font=Enum.Font.GothamBold,
        TextSize=15,TextWrapped=true,AutoButtonColor=enabled~=false,Active=enabled~=false})
    corner(b)
    if enabled~=false and callback then b.Activated:Connect(callback) end
    if transaction and config.TransactionFeel and config.TransactionFeel.Enabled then
        pcall(function() require(script.Parent.TransactionFeel).press(b) end)
    end
    return b
end
-- Stand restock presentation. The countdown is a client estimate of the
-- latest server remaining-seconds snapshot, not a grant/timer authority.
local function restockRemaining(entry)
    return math.max(0,math.ceil((entry.Remaining or 0)-(os.clock()-restockReceivedAt)))
end
local function restockReady(entry)
    return entry and (entry.Quantity or 0)>0 and
        (not entry.Blocked or entry.Blocked=="Restocking soon") and restockRemaining(entry)==0
end
local function restockCategoryReady(data,category)
    local existing,new=0,0
    for id,entry in pairs(data.Restock or {}) do
        if entry.Category==category and entry.BatchEligible~=false and restockReady(entry) then
            if data.Listings and data.Listings[id] then existing+=1 else new+=1 end
        end
    end
    local group=data.Groups and data.Groups[category]
    local free=math.max(0,(config.Booth.MaxListings or 10)-(group and group.Listed or 0))
    return existing+math.min(new,free)
end
local function stockButtonState(b,text,enabled)
    if b.Text~=text then b.Text=text end
    if b.Active~=enabled then b.Active=enabled end
    if b.AutoButtonColor~=enabled then b.AutoButtonColor=enabled end
    b.TextColor3=enabled and colors.Ink or colors.Muted
    b.BackgroundColor3=enabled and colors.Surface or colors.Bg
end
local function updateRestockButtons()
    if current~="Booth" or not panelData or not panelData.IsOwner then return end
    for _,row in ipairs(restockButtons) do
        local b=row.Button or row.Meta
        if not b or not b.Parent then continue end
        if row.Category then
            local ready=restockCategoryReady(panelData,row.Category)
            stockButtonState(b,row.Free and ("Free supplies ("..ready..")") or row.Compact and ("Restock "..row.Category.." ("..ready..")") or (ready>0 and ("Restock all ready • "..ready.." types") or "No batch supplies ready"),ready>0)
        else
            local entry=panelData.Restock and panelData.Restock[row.Id]
            if entry then
                local left=restockRemaining(entry)
                local eligible=restockReady(entry)
                local reason=entry.Blocked and entry.Blocked~="Restocking soon" and entry.Blocked
                    or (left>0 and ("Restocking in "..left.."s") or nil)
                local name=config.Items[row.Id].Name
                local text=(entry.Quantity or 0)>0 and ("Collect "..entry.Quantity.." × "..name) or name
                if reason then text=text.." • "..reason
                elseif entry.BatchEligible==false then text=text.." • individually only" end
                if row.Meta then
                    b.Text=reason or ("+"..(entry.Quantity or 0).." ready")
                    b.TextColor3=eligible and colors.Green or colors.Muted
                elseif row.Compact then
                    stockButtonState(b,reason or ("Collect "..(entry.Quantity or 0)),eligible)
                else stockButtonState(b,text,eligible) end
            else if row.Meta then b.Text="Unavailable" else stockButtonState(b,"Unavailable",false) end end
        end
    end
end
local function boothGroupOrder(groups)
    local categories={}
    for name in pairs(groups or {}) do table.insert(categories,name) end
    table.sort(categories,function(a,b)
        if a=="Clothing" then return b~="Clothing" end
        if b=="Clothing" then return false end
        return a<b
    end)
    return categories
end
local function pad(o,n)
    make("UIPadding",o,{PaddingLeft=UDim.new(0,n),PaddingRight=UDim.new(0,n),PaddingTop=UDim.new(0,n),PaddingBottom=UDim.new(0,n)})
end
local function layout(o,gap)
    return make("UIListLayout",o,{Padding=UDim.new(0,gap or 6),SortOrder=Enum.SortOrder.LayoutOrder})
end
-- Static controls normally arrive from StarterGui. The dynamic panels below
-- continue to create their own data-driven contents.
local template=require(shared:WaitForChild("HUDTemplate"))
-- Give authored StarterGui a chance to arrive; a late copy is suppressed
-- rather than allowed to cover the already-bound runtime interface.
if not playerGui:FindFirstChild("WorstConventionEver") then
    playerGui:WaitForChild("WorstConventionEver",2)
end
local gui
do
local fallback,hidden
gui,fallback,hidden=template.claimRuntime(playerGui)
colors.normalize(gui)
if fallback then
    warn("[WCE HUD] Using fallback; run WorldSetup.hud() in Edit mode and keep the named controls intact.")
end
if hidden>0 then print("[WCE Startup] Suppressed "..hidden.." stale WCE HUD(s).") end
end
-- Preserve the builder's authored wallet even when a late StarterGui copy
-- loses the bootstrap race. Keep the same live Cash/Earnings references.
do
    local applied=setmetatable({},{__mode="k"})
    local scheduled=setmetatable({},{__mode="k"})
    local function adopt(child,force)
        if gui:GetAttribute("WCE_FallbackHUD")~=true or child==gui or child.Name~="WorstConventionEver" or child.Parent~=playerGui then return end
        if applied[child] and not force then return end
        local ok,result=pcall(template.copyWalletStyle,child,gui)
        if ok and result then
            colors.normalize(gui:WaitForChild("WalletDock"))
            if not applied[child] then print("[WCE HUD] Adopted authored wallet styling from late StarterGui copy.") end
            applied[child]=true
        elseif not ok then warn("[WCE HUD] Wallet styling recovery: "..tostring(result)) end
    end
    playerGui.ChildAdded:Connect(function(child)
        if child~=gui and template.isRuntimeHUD(child) then
            adopt(child,false)
            local count=template.suppressDuplicates(playerGui,gui)
            if count>0 then print("[WCE Startup] Suppressed a late WCE HUD copy.") end
            task.defer(function() template.suppressDuplicates(playerGui,gui) end)
            -- Allow the child visual decorators to finish replicating.
            task.delay(1,function() adopt(child,true) end)
        end
    end)
    playerGui.DescendantAdded:Connect(function(child)
        if gui:GetAttribute("WCE_FallbackHUD")~=true then return end
        local authored=child:FindFirstAncestor("WorstConventionEver")
        if authored and authored.Parent==playerGui and not scheduled[authored] then
            scheduled[authored]=true
            task.delay(.25,function() scheduled[authored]=nil adopt(authored,true) end)
        end
    end)
    -- Also cover a copy that arrived between claimRuntime and event wiring.
    task.spawn(function()
        for _=1,20 do
            if gui.Parent~=playerGui or gui:GetAttribute("WCE_FallbackHUD")~=true then return end
            for _,child in ipairs(playerGui:GetChildren()) do adopt(child,false) end
            task.wait(.5)
        end
    end)
end
local dock=gui:WaitForChild("Dock")
local hud=dock:WaitForChild("HUD")
local arrow=dock:WaitForChild("CollapseArrow")
local walletRow=gui:WaitForChild("WalletDock"):WaitForChild("WalletRow")
local cash=walletRow:WaitForChild("Cash")
local earnings=walletRow:WaitForChild("Earnings")
local hudCollapsed=false
local openPosition=dock.Position
local slide
local function slideTarget()
    return hudCollapsed and template.collapsePosition(dock,openPosition) or openPosition
end
arrow.Activated:Connect(function()
    hudCollapsed=not hudCollapsed
    if slide then slide:Cancel() end
    arrow.Text=hudCollapsed and "›" or "‹"
    slide=TweenService:Create(dock,TweenInfo.new(.24,Enum.EasingStyle.Quint,Enum.EasingDirection.Out),{Position=slideTarget()})
    slide:Play()
    if guideRefresh then guideRefresh() end
end)
dock:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
    if hudCollapsed then if slide then slide:Cancel() end dock.Position=slideTarget() end
end)
local earnedTotal,earningsUntil=0,0
local function showEarnings(delta)
    local enabled=config.TransactionFeel and config.TransactionFeel.Enabled
    if delta==0 or (delta<0 and not enabled) then return end
    local now=os.clock()
    if now>=earningsUntil or earnedTotal*delta<=0 then earnedTotal=0 end
    earnedTotal+=delta
    earningsUntil=now+2.6
    earnings.Text=(earnedTotal>0 and "+$" or "−$")..tostring(math.abs(earnedTotal))
    earnings.TextColor3=earnedTotal>0 and colors.Green or colors.Accent
    earnings.Visible=true
    if enabled then pcall(function() require(script.Parent.TransactionFeel).pulse(earnings) end) end
end
local function placeEarnings()
    local offset=math.min(cash.TextBounds.X+9,math.max(0,walletRow.AbsoluteSize.X-108))
    earnings.Position=UDim2.fromOffset(offset,0)
    earnings.Size=UDim2.new(1,-offset,1,0)
end
cash:GetPropertyChangedSignal("TextBounds"):Connect(placeEarnings)
walletRow:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeEarnings)
local clock=hud:WaitForChild("Clock")
local room=hud:WaitForChild("Room")
local menuRow=hud:WaitForChild("MenuRow")
local inventoryButton=menuRow:WaitForChild("Inventory")
local panelsButton=menuRow:WaitForChild("Panels")
local businessButton=menuRow:WaitForChild("Business")
local links=hud:WaitForChild("Links")
local guideButton=links:WaitForChild("Guide")
local attendanceButton=links:WaitForChild("Attendance")
attendanceButton.Text="Rewards"
local footer=hud:WaitForChild("Footer")
local travelButton=footer:WaitForChild("Travel")
if not config.Welcome.Enabled then guideButton.Visible=false attendanceButton.Position=UDim2.new() attendanceButton.Size=UDim2.fromScale(1,1) end
local guideCard=make("Frame",gui,{Position=UDim2.fromOffset(12,210),Size=UDim2.new(0.7,0,0,151),
    BackgroundColor3=colors.Bg,BackgroundTransparency=0.12,Visible=false})
make("UISizeConstraint",guideCard,{MaxSize=Vector2.new(294,151)})
corner(guideCard) pad(guideCard,8) layout(guideCard,3)
local guideTitle=label(guideCard,"Tutorial: How to make money",34,15,colors.Accent)
guideTitle.Font=Enum.Font.GothamBold
local guideText=label(guideCard,"",65,14,colors.Ink)
guideText.TextScaled=true
make("UITextSizeConstraint",guideText,{MinTextSize=11,MaxTextSize=14})
local guideBeside=false
local function fitGuide()
    local v=gui.AbsoluteSize
    local size=dock.AbsoluteSize
    local x=math.max(12,openPosition.X.Scale*v.X+openPosition.X.Offset-dock.AnchorPoint.X*size.X)
    local y=math.max(12,openPosition.Y.Scale*v.Y+openPosition.Y.Offset-dock.AnchorPoint.Y*size.Y)
    local below=y+size.Y+8
    guideCard.AnchorPoint=Vector2.zero
    -- Normal desktop layout is beneath the HUD, not covering it. On
    -- short/wide screens use the space beside the HUD instead.
    guideBeside=below+151>v.Y and v.X-x-size.X-48>=165
    if guideBeside then
        guideCard.Position=UDim2.fromOffset(x+size.X+36,y)
        guideCard.Size=UDim2.fromOffset(math.min(294,v.X-x-size.X-48),151)
    else
        guideCard.Position=UDim2.fromOffset(x,math.min(below,math.max(y,v.Y-155)))
        guideCard.Size=UDim2.new(.7,0,0,151)
    end
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitGuide)
dock:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitGuide)
fitGuide()
local guideActions=make("Frame",guideCard,{Size=UDim2.new(1,0,0,32),BackgroundTransparency=1})
local guidePrimary=make("TextButton",guideActions,{Size=UDim2.new(0.56,-3,1,0),Text="Start",BackgroundColor3=colors.Surface,
    TextColor3=colors.Green,TextSize=14,Font=Enum.Font.GothamBold,TextWrapped=true})
local guideSecondary=make("TextButton",guideActions,{Position=UDim2.new(0.56,3,0,0),Size=UDim2.new(0.44,-3,1,0),Text="Not now",
    BackgroundColor3=colors.Surface,TextColor3=colors.Muted,TextSize=13,Font=Enum.Font.GothamMedium,TextWrapped=true})
corner(guidePrimary) corner(guideSecondary)

local toast=make("TextLabel",gui,{AnchorPoint=Vector2.new(1,1),Position=UDim2.new(1,-12,1,-12),ZIndex=50,
    Size=UDim2.new(0.68,0,0,42),BackgroundColor3=colors.Bg,BackgroundTransparency=0.19,
    TextColor3=colors.Ink,TextSize=13,TextWrapped=true,Font=Enum.Font.GothamBold,Visible=false})
make("UISizeConstraint",toast,{MaxSize=Vector2.new(280,42)}) corner(toast)
local floorNotice=make("TextLabel",gui,{AnchorPoint=Vector2.new(1,1),Position=UDim2.new(1,-12,1,-58),
    Size=UDim2.new(.68,0,0,25),BackgroundTransparency=1,TextColor3=colors.Green,Font=Enum.Font.GothamBold,
    TextSize=13,Visible=false,ZIndex=53,TextWrapped=true,TextXAlignment=Enum.TextXAlignment.Right})
make("UISizeConstraint",floorNotice,{MaxSize=Vector2.new(280,25)})
make("UIStroke",floorNotice,{Color=Color3.fromRGB(30,0,30),Thickness=1.6,Transparency=.12})
local floorUntil=0
local function showFloorCash(amount)
    floorNotice.Text="Floor money  +$"..tostring(amount)
    floorNotice.Visible=true floorUntil=os.clock()+2
end
local toastId=0
local function notice(message,event,receipt)
    toastId+=1
    local id=toastId
    toast.Text=message
    toast.TextColor3=event and colors.Accent or colors.Ink
    toast.Visible=true
    if receipt and config.TransactionFeel and config.TransactionFeel.Enabled then
        pcall(function() require(script.Parent.TransactionFeel).pulse(toast) end)
    end
    task.delay(event and 8 or 4,function()
        if id==toastId then toast.Visible=false end
    end)
end
local announcement=make("TextLabel",gui,{AnchorPoint=Vector2.new(1,0),Position=UDim2.new(1,-12,0,12),
    Size=UDim2.new(0.55,0,0,45),BackgroundTransparency=1,TextColor3=colors.Accent,TextStrokeColor3=Color3.fromRGB(30,0,30),
    TextStrokeTransparency=0.22,TextSize=12,TextWrapped=true,TextXAlignment=Enum.TextXAlignment.Right,
    TextYAlignment=Enum.TextYAlignment.Top,Font=Enum.Font.GothamMedium,Visible=false,ZIndex=40})
make("UISizeConstraint",announcement,{MaxSize=Vector2.new(275,45)})
local function fitAnnouncement()
    local v=gui.AbsoluteSize
    local remaining=v.X-(openPosition.X.Scale*v.X+openPosition.X.Offset+(1-dock.AnchorPoint.X)*dock.AbsoluteSize.X+38)
    if remaining<150 and not hudCollapsed then
        -- Narrow portrait: avoid covering the left-hand HUD and keep above
        -- floor-cash and ordinary bottom-right notices.
        announcement.AnchorPoint=Vector2.new(1,1)
        announcement.Position=UDim2.new(1,-12,1,-90)
        announcement.Size=UDim2.new(.55,0,0,45)
    else
        announcement.AnchorPoint=Vector2.new(1,0)
        local y=guideBeside and guideCard.Visible and math.min(v.Y-45,guideCard.Position.Y.Offset+156) or 12
        announcement.Position=UDim2.new(1,-12,0,math.max(0,y))
        announcement.Size=UDim2.fromOffset(math.min(275,math.max(150,remaining-12)),45)
    end
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitAnnouncement)
dock:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitAnnouncement)
guideCard:GetPropertyChangedSignal("Visible"):Connect(fitAnnouncement)
arrow.Activated:Connect(fitAnnouncement)
fitAnnouncement()
local announcements={}
local announcing=false
local function announce(message)
    if type(message)~="string" then return end
    if #announcements>=3 then table.remove(announcements,1) end
    table.insert(announcements,message)
    if announcing then return end
    announcing=true
    task.spawn(function()
        while #announcements>0 do
            announcement.Text=table.remove(announcements,1)
            announcement.Visible=true task.wait(5)
            announcement.Visible=false task.wait(0.25)
        end
        announcing=false
    end)
end
local panel=make("Frame",gui,{AnchorPoint=Vector2.new(0.5,0.5),Position=UDim2.fromScale(0.5,0.53),
    Size=UDim2.fromScale(0.92,0.86),BackgroundColor3=colors.Bg,Visible=false,ZIndex=5})
local panelLimit=make("UISizeConstraint",panel,{MaxSize=Vector2.new(510,570)})
corner(panel) pad(panel,12)
local header=make("TextLabel",panel,{Position=UDim2.fromOffset(0,0),Size=UDim2.new(1,-56,0,40),
    BackgroundTransparency=1,TextColor3=colors.Accent,TextSize=21,Font=Enum.Font.GothamBold,
    TextXAlignment=Enum.TextXAlignment.Left,TextWrapped=true})
local close=make("TextButton",panel,{AnchorPoint=Vector2.new(1,0),Position=UDim2.new(1,0,0,0),
    Size=UDim2.fromOffset(42,40),Text="×",TextSize=25,TextColor3=colors.Ink,
    BackgroundColor3=colors.Surface,Font=Enum.Font.GothamBold})
corner(close)
local content=make("ScrollingFrame",panel,{Position=UDim2.fromOffset(0,48),Size=UDim2.new(1,0,1,-48),
    BackgroundTransparency=1,CanvasSize=UDim2.new(),AutomaticCanvasSize=Enum.AutomaticSize.Y,
    ScrollBarThickness=5,BorderSizePixel=0,ScrollingDirection=Enum.ScrollingDirection.Y})
pad(content,4)
local function clear()
    for _, child in ipairs(content:GetChildren()) do
        if not child:IsA("UIPadding") then child:Destroy() end
    end
    layout(content,8)
end
local function leaveJob()
    if current=="Job" and panelData then
        remote:FireServer("JobAction",{Shift=panelData.Shift,Action="Leave shift"})
    end
end
local function leaveMachine()
    if current=="Machine" and panelData then
        remote:FireServer("MachineAction",{Session=panelData.Session,Action="Close"})
    end
end
local view={InventoryTab="Items",InventoryCategory="All",BoothCategory="All",RigPending=false}
-- Shared menu state must be declared before any closure that reads it.
-- Release the map synchronously (Destroying signals can be deferred).
function view.releaseMap()
    local root,cleanup=view.MapRoot,view.MapCleanup
    view.MapRoot=nil view.MapCleanup=nil
    if cleanup then
        local ok,err=pcall(cleanup)
        if not ok then warn("[WCE Map] Cleanup: "..tostring(err)) end
    end
    if root and root.Parent then root:Destroy() end
end
local render
local function closePanel()
    if placement and stopPlacement then stopPlacement(false) end
    if current=="PanelRound" and activeRound then
        if activeRound.CancelAt and os.clock()-activeRound.CancelAt<4 then
            remote:FireServer("PanelCancel",activeRound.Id)
            activeRound.CancelAt=nil close.Text="×"
        else
            activeRound.CancelAt=os.clock() close.Text="×?"
            notice(activeRound.Phase=="Gather" and "Cancel this panel? Click again to confirm." or "Abandoning now fails the panel. Click again to confirm.")
            if render then render() end
        end
        return
    end
    leaveJob() leaveMachine()
    if current=="Machine" then
        view.ClawHold=nil view.ClawMove=nil
        local gs=game:GetService("GuiService")
        if gs.SelectedObject and gs.SelectedObject:IsDescendantOf(panel) then gs.SelectedObject=nil end
    end
    current=nil panelData=nil panel.Visible=false
    playerGui:SetAttribute("WCE_MapOpen",false)
    playerGui:SetAttribute("WCE_ConventionCalendarOpen",false)
    playerGui:SetAttribute("WCE_InventoryOpen",false)
    playerGui:SetAttribute("WCE_HotbarBlocked",false)
    view.releaseMap()
    if view.JobControls then view.JobControls:stop() end
end
close.Activated:Connect(closePanel)
local function updateHUD()
    cash.Text=loaded and ("$"..tostring(state.Money)) or "Account loading…"
    room.Text=safeRoom and ("SAFE • Room "..safeRoom) or (state.Room and ("Hotel room "..state.Room)
        or (state.OwnsHotel and "Hotel owned • check in at reception" or "Hotel not purchased"))
    room.TextColor3=safeRoom and colors.Green or colors.Muted
    if state.StaffRole then clock.TextColor3=colors.Green else clock.TextColor3=colors.Accent end
end
local function updateClock(hour)
    local minutes=math.floor(hour*60)
    local h=math.floor(minutes/60)
    local m=minutes%60
    local curfew=(config.CurfewStart<config.CurfewEnd and hour>=config.CurfewStart and hour<config.CurfewEnd)
        or (config.CurfewStart>config.CurfewEnd and (hour>=config.CurfewStart or hour<config.CurfewEnd))
        or config.CurfewStart==config.CurfewEnd
    local dealersOpen=(config.DealerOpen<config.DealerClose and hour>=config.DealerOpen and hour<config.DealerClose)
        or (config.DealerOpen>config.DealerClose and (hour>=config.DealerOpen or hour<config.DealerClose))
        or config.DealerOpen==config.DealerClose
    clock.Text=string.format("%02d:%02d  •  %s",h,m,curfew and "CURFEW" or (dealersOpen and "Dealers open" or "Dealers closed"))
    clock.TextColor3=curfew and colors.Red or colors.Accent
end
local function fitPanel()
    if current=="Inventory" then
        local reserved=math.ceil((config.Hotbar.SlotSize or 72)*(config.Hotbar.SelectedScale or 1.16))+10
        panel.AnchorPoint=Vector2.new(.5,1) panel.Position=UDim2.new(.5,0,1,-reserved)
        panel.Size=UDim2.new(.95,0,1,-reserved-8) panelLimit.MaxSize=Vector2.new(920,720)
        panel.BackgroundTransparency=0
    elseif current=="Map" then
        panel.AnchorPoint=Vector2.new(.5,.5) panel.Position=UDim2.fromScale(.5,.5)
        panel.Size=UDim2.fromScale(.94,.90) panelLimit.MaxSize=Vector2.new(880,680)
        panel.BackgroundTransparency=0
    elseif current=="Attendance" then
        panel.AnchorPoint=Vector2.new(.5,.5) panel.Position=UDim2.fromScale(.5,.58)
        panel.Size=UDim2.fromScale(.94,.80) panelLimit.MaxSize=Vector2.new(820,515)
        panel.BackgroundTransparency=.02
    elseif current=="Job" then
        panel.AnchorPoint=Vector2.new(.5,.5) panel.Position=UDim2.fromScale(.5,.5)
        panel.Size=UDim2.fromScale(.94,.94)
        panelLimit.MaxSize=gui.AbsoluteSize.Y>=700 and Vector2.new(650,620) or Vector2.new(510,520)
        panel.BackgroundTransparency=0
    elseif current=="Machine" and panelData and panelData.Attempt then
        if gui.AbsoluteSize.X>=730 then
            panel.AnchorPoint=Vector2.new(1,.5) panel.Position=UDim2.new(1,-12,.54,0)
            panel.Size=UDim2.new(0,280,0,305) panelLimit.MaxSize=Vector2.new(280,305)
        else
            panel.AnchorPoint=Vector2.new(.5,1) panel.Position=UDim2.new(.5,0,1,-90)
            panel.Size=UDim2.new(.86,0,.48,0) panelLimit.MaxSize=Vector2.new(380,265)
        end
        panel.BackgroundTransparency=.08
    elseif current=="Booth" then
        if gui.AbsoluteSize.X>=730 then
            panel.AnchorPoint=Vector2.new(1,.5) panel.Position=UDim2.new(1,-12,.53,0)
            panel.Size=UDim2.new(0,385,.80,0) panelLimit.MaxSize=Vector2.new(385,520)
        else
            panel.AnchorPoint=Vector2.new(.5,1) panel.Position=UDim2.new(.5,0,1,-8)
            panel.Size=UDim2.new(.96,0,.53,0) panelLimit.MaxSize=Vector2.new(510,470)
        end
        panel.BackgroundTransparency=.06
    else
        panel.AnchorPoint=Vector2.new(.5,.5) panel.Position=UDim2.fromScale(.5,.53)
        panel.Size=UDim2.fromScale(.92,.86) panelLimit.MaxSize=Vector2.new(510,570)
        panel.BackgroundTransparency=0
    end
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitPanel)
local function open(kind,data)
    if activeRound and kind~="PanelRound" then notice("Finish or abandon your panel first.") return end
    close.Text="×"
    if placement and stopPlacement then stopPlacement(false) end
    if current=="Job" and (kind~="Job" or not panelData or panelData.Shift~=data.Shift) then leaveJob() end
    if current=="Machine" and kind~="Machine" then
        leaveMachine() view.ClawHold=nil view.ClawMove=nil
    end
    if kind=="Machine" then machineTab="Stock" machineChoice=nil machinePending=nil end
    if kind=="Mirror" and current~="Mirror" then mirrorAngle=0 end
    if current=="Inventory" and kind~="Inventory" and playerGui:GetAttribute("WCE_InventoryOpen") then playerGui:SetAttribute("WCE_InventoryOpen",false) end
    current=kind panelData=data
    playerGui:SetAttribute("WCE_MapOpen",kind=="Map")
    playerGui:SetAttribute("WCE_ConventionCalendarOpen",kind=="ConventionCalendar")
    playerGui:SetAttribute("WCE_InventoryOpen",kind=="Inventory")
    playerGui:SetAttribute("WCE_HotbarBlocked",kind~="Inventory" and kind~="PanelRound")
    if kind=="PanelRound" then panel.Visible=false else fitPanel() panel.Visible=true end
    content.CanvasPosition=Vector2.zero
    render()
end
local guideTarget
guideRefresh=function()
    local g=guideData
    local show=g and guideShow and not hudCollapsed and not panel.Visible and not activeRound and config.Welcome.Enabled
    guideCard.Visible=show==true
    local target=show and not g.Paused and g.Step>0 and g.Step<4 and g.Target or nil
    if target~=guideTarget then
        if guideMarker then guideMarker:Destroy() guideMarker=nil end
        guideTarget=target
        if typeof(target)=="Instance" and target:IsA("BasePart") and target:IsDescendantOf(workspace) then
            guideMarker=make("BillboardGui",player.PlayerGui,{Name="WCE_GuideMarker",Adornee=target,Size=UDim2.fromOffset(145,45),
                StudsOffset=Vector3.new(0,2.7,0),MaxDistance=config.Welcome.TargetRadius,AlwaysOnTop=false})
            make("TextLabel",guideMarker,{Size=UDim2.fromScale(1,1),BackgroundTransparency=1,Text="▼  Next objective",
                TextColor3=colors.Accent,TextStrokeTransparency=0.15,TextSize=15,Font=Enum.Font.GothamBold})
        end
    end
    if not g then return end
    guideTitle.Text=g.Step==0 and "Tutorial: How to make money" or (g.Step==6 and "Your next objective" or ("Tutorial • "..g.Step.."/5"))
    guideText.Text=g.Text or ""
    if g.Step==3 and not g.Paused then guideText.Text=guideText.Text.." +$"..tostring(g.SamplePay) end
    if g.Step==6 then guidePrimary.Text="Explore" guideSecondary.Text="Hide"
    elseif g.Paused or g.Step==0 then guidePrimary.Text=g.Step==0 and "Start" or "Resume" guideSecondary.Text="Not now"
    elseif g.Step==5 then guidePrimary.Text="Choose goal" guideSecondary.Text="Pause"
    elseif g.Step==1 and g.NoDesk then guidePrimary.Text="Check in" guideSecondary.Text="Pause"
    elseif g.Step==4 then guidePrimary.Text="Continue" guideSecondary.Text="Pause"
    else guidePrimary.Text="Pause" guideSecondary.Text="Skip step" end
end
guideButton.Activated:Connect(function()
    if not loaded or not guideData then return end
    if panel.Visible then return end
    guideShow=not guideShow guideRefresh()
end)
guidePrimary.Activated:Connect(function()
    local g=guideData if not g then return end
    if g.Step==6 then guideShow=false guideRefresh()
    elseif g.Paused or g.Step==0 then remote:FireServer("GuideAction","Start")
    elseif g.Step==5 then open("GuideGoals",{})
    elseif g.Step==1 and g.NoDesk then remote:FireServer("GuideAction","CheckIn")
    elseif g.Step==4 then remote:FireServer("GuideAction","SkipStep")
    else guideShow=false guideRefresh() remote:FireServer("GuideAction","Pause") end
end)
guideSecondary.Activated:Connect(function()
    local g=guideData
    if not g then return end
    if not g.Paused and g.Step>=1 and g.Step<=3 and not (g.Step==1 and g.NoDesk) then
        remote:FireServer("GuideAction","SkipStep")
        return
    end
    guideShow=false guideRefresh()
    if g.Step<6 and not g.Paused then remote:FireServer("GuideAction","Pause") end
end)
attendanceButton.Activated:Connect(function()
    if not loaded or not attendanceData or panel.Visible then return end
    open("Attendance",attendanceData)
end)
panel:GetPropertyChangedSignal("Visible"):Connect(guideRefresh)
local function fmtAttendance(n)
    return string.format("%dh %02dm %02ds",math.floor(n/3600),math.floor(n/60)%60,n%60)
end
local function sortedItems()
    local result={}
    for id,count in pairs(state.Inventory) do
        if count>0 and config.Items[id] then table.insert(result,id) end
    end
    table.sort(result)
    return result
end
local function equipmentIds()
    local ids={}
    for id in pairs(state.Equipment or {}) do
        local item=config.Items[id]
        if item and item.GearKind and not item.WearSlot then ids[#ids+1]=id end
    end
    return ids
end
local function wardrobeIds()
    local ids={}
    for id in pairs(state.Wardrobe or {}) do
        if config.Items[id] and config.Items[id].WearSlot then ids[#ids+1]=id end
    end
    return ids
end
local function allItems()
    local result={}
    for id in pairs(config.Items) do table.insert(result,id) end
    table.sort(result)
    return result
end
local function licensed(id)
    local permit=config.Items[id].Permit
    return not (config.Items[id].EarlyReward or config.Items[id].AttendanceReward) and (not permit or state.Permits[permit]=="Granted")
end
local function field(text,callback)
    local f=make("TextBox",content,{Text=tostring(text or ""),ClearTextOnFocus=false,
        Size=UDim2.new(1,0,0,38),BackgroundColor3=colors.Surface,TextSize=16,Font=Enum.Font.Gotham,
        TextColor3=colors.Ink,PlaceholderText="0"})
    corner(f)
    f:GetPropertyChangedSignal("Text"):Connect(function() callback(f.Text) end)
    return f
end
local function terms(d)
    local cash=tonumber(d.Cash)
    if not cash or cash<0 or cash>config.MaxTradeCash or cash%1~=0 then return nil end
    local result={Cash=cash,Items={}}
    local count=0
    for id,value in pairs(d.Items) do
        local n=value=="" and 0 or tonumber(value)
        if not n or n<0 or n>config.MaxTradeQuantity or n%1~=0 then return nil end
        if n>0 then
            if not config.Items[id] or (config.Items[id].EarlyReward or config.Items[id].AttendanceReward) then return nil end
            result.Items[id]=n count+=1
        end
    end
    if count>config.TradeMaxLines then return nil end
    return result
end
local function describe(t)
    local result={}
    if t.Cash>0 then table.insert(result,"$"..t.Cash) end
    for id,n in pairs(t.Items) do table.insert(result,n.." × "..config.Items[id].Name) end
    table.sort(result)
    return #result==0 and "Nothing" or table.concat(result,", ")
end
local function root(p)
    local character=p.Character
    return character and character:FindFirstChild("HumanoidRootPart")
end
-- Click/tap a surface, then rotate and explicitly confirm. The local ghost
-- is only a footprint preview; server checks all bounds and obstructions.
local bar=make("Frame",gui,{AnchorPoint=Vector2.new(0.5,1),Position=UDim2.new(0.5,0,1,-78),
    Size=UDim2.new(0.92,0,0,150),BackgroundColor3=colors.Bg,Visible=false,ZIndex=12})
make("UISizeConstraint",bar,{MaxSize=Vector2.new(480,150)}) corner(bar) pad(bar,8) layout(bar,4)
local placeStatus=label(bar,"",42,15,colors.Accent)
local row=make("Frame",bar,{Size=UDim2.new(1,0,0,42),BackgroundTransparency=1})
make("UIGridLayout",row,{CellSize=UDim2.new(1/3,-5,1,0),CellPadding=UDim2.fromOffset(5,0),FillDirectionMaxCells=3})
local rotateBtn,confirmBtn,cancelBtn
local arrows=make("Frame",bar,{Size=UDim2.new(1,0,0,42),BackgroundTransparency=1})
make("UIGridLayout",arrows,{CellSize=UDim2.new(0.25,-4,1,0),CellPadding=UDim2.fromOffset(4,0),FillDirectionMaxCells=4})
local function gridLimit(p)
    local d=config.Items[p.Item].Decor
    local x,z=d.X,d.Z
    if p.Rotation%2==1 then x,z=z,x end
    return math.floor((p.Surface.Size.X-x)/(2*config.Decor.Grid)+0.001),math.floor((p.Surface.Size.Z-z)/(2*config.Decor.Grid)+0.001)
end
local function updateGhost()
    local p=placement
    if not p then return end
    local d=config.Items[p.Item].Decor
    local mx,mz=gridLimit(p)
    p.Fits=mx>=0 and mz>=0
    if p.Fits then
        p.X=math.clamp(p.X,-math.min(mx,config.Decor.MaxIndex),math.min(mx,config.Decor.MaxIndex))
        p.Z=math.clamp(p.Z,-math.min(mz,config.Decor.MaxIndex),math.min(mz,config.Decor.MaxIndex))
    else p.X=0 p.Z=0 end
    p.Ghost.Size=Vector3.new(d.X,d.H,d.Z)
    p.Ghost.CFrame=p.Surface.CFrame*CFrame.new(p.X*config.Decor.Grid,p.Surface.Size.Y/2+0.015,p.Z*config.Decor.Grid)
        *CFrame.Angles(0,p.Rotation*math.pi/2,0)*CFrame.new(0,d.H/2,0)
    p.Ghost.Color=p.Fits and Color3.fromRGB(125,190,238) or colors.Red
    placeStatus.Text=p.Waiting and "Checking placement…" or (p.Fits and (config.Items[p.Item].Name.." • "..p.Surface.Id.." • "..(p.Rotation*90).."°")
        or "Too large for this surface. Choose another or rotate.")
    confirmBtn.Active=p.Fits and not p.Waiting confirmBtn.AutoButtonColor=confirmBtn.Active
    confirmBtn.TextColor3=confirmBtn.Active and colors.Ink or colors.Muted
end
stopPlacement=function(reopen)
    if placement then placement.Ghost:Destroy() end
    placement=nil bar.Visible=false
    if reopen and current=="Decor" and panelData then panel.Visible=true render() end
end
rotateBtn=button(row,"Rotate 90°",function()
    if placement and not placement.Waiting then placement.Rotation=(placement.Rotation+1)%4 updateGhost() end
end)
confirmBtn=button(row,"Place",function()
    local p=placement
    if not p or not p.Fits or p.Waiting then return end
    p.Waiting=true updateGhost()
    remote:FireServer("DecorPlace",{Item=p.Item,Surface=p.Surface.Id,X=p.X,Z=p.Z,Rotation=p.Rotation,Move=p.Move})
    task.delay(5,function() if placement==p and p.Waiting then p.Waiting=false updateGhost() end end)
end)
cancelBtn=button(row,"Cancel",function() if placement and not placement.Waiting then stopPlacement(true) end end)
for i,direction in ipairs({{-1,0,"←"},{1,0,"→"},{0,-1,"↑"},{0,1,"↓"}}) do
    button(arrows,direction[3],function()
        local p=placement
        if p and not p.Waiting then p.X+=direction[1] p.Z+=direction[2] updateGhost() end
    end)
end
local function startPlacement(itemId,surface,move)
    stopPlacement(false)
    local ghost=make("Part",workspace,{Name="WCE_LocalFurniturePreview",Anchored=true,CanCollide=false,CanTouch=false,
        CanQuery=false,Transparency=0.5,Material=Enum.Material.ForceField})
    placement={Item=itemId,Surface=surface,Move=move and move.Id or nil,
        X=move and move.Surface==surface.Id and move.X or 0,Z=move and move.Surface==surface.Id and move.Z or 0,
        Rotation=move and move.Rotation or 0,Ghost=ghost,Waiting=false}
    panel.Visible=false bar.Visible=true updateGhost()
    notice("Tap/click a compatible surface or adjust with arrows. Confirm to place.")
end
UIS.InputBegan:Connect(function(input,processed)
    local p=placement
    if processed or not p or p.Waiting or (input.UserInputType~=Enum.UserInputType.MouseButton1 and input.UserInputType~=Enum.UserInputType.Touch) then return end
    local cam=workspace.CurrentCamera
    if not cam then return end
    local ray=cam:ViewportPointToRay(input.Position.X,input.Position.Y)
    local best,bx,bz,bt
    local d=config.Items[p.Item].Decor
    for _,s in ipairs(panelData.Surfaces) do
        if s.Kind==d.Surface then
            local origin=s.CFrame:PointToObjectSpace(ray.Origin)
            local direction=s.CFrame:VectorToObjectSpace(ray.Direction)
            if math.abs(direction.Y)>0.0001 then
                local t=(s.Size.Y/2-origin.Y)/direction.Y
                local pos=origin+direction*t
                if t>0 and math.abs(pos.X)<=s.Size.X/2 and math.abs(pos.Z)<=s.Size.Z/2 and (not bt or t<bt) then
                    best,bx,bz,bt=s,pos.X,pos.Z,t
                end
            end
        end
    end
    if best then
        p.Surface=best p.X=math.round(bx/config.Decor.Grid) p.Z=math.round(bz/config.Decor.Grid) updateGhost()
    end
end)
player.CharacterRemoving:Connect(function() if placement then stopPlacement(false) closePanel() end end)

local function avatarPreview()
    local viewport=make("ViewportFrame",content,{Size=UDim2.new(1,0,0,192),BackgroundColor3=colors.Surface,
        Ambient=Color3.fromRGB(190,190,190),LightColor=Color3.fromRGB(240,240,240)})
    corner(viewport)
    local function draw()
        if not viewport.Parent or not player.Character then return end
        viewport:ClearAllChildren()
        local char=player.Character
        local old=char.Archivable char.Archivable=true
        local ok,clone=pcall(function() return char:Clone() end)
        char.Archivable=old
        if not ok or not clone then return end
        for _,d in ipairs(clone:GetDescendants()) do
            if d:IsA("LuaSourceContainer") or d:IsA("Tool") or d:IsA("ProximityPrompt") then d:Destroy()
            elseif d:IsA("BasePart") then d.Anchored=true d.CanCollide=false end
        end
        local world=make("WorldModel",viewport,{})
        clone.Parent=world
        local cf,size=clone:GetBoundingBox()
        local cam=make("Camera",viewport,{FieldOfView=42})
        local distance=math.max(size.X,size.Y,size.Z)*1.8
        local pivot=clone:GetPivot()
        local direction=pivot.LookVector*math.cos(mirrorAngle)+pivot.RightVector*math.sin(mirrorAngle)
        cam.CFrame=CFrame.lookAt(cf.Position+direction*distance+Vector3.new(0,size.Y*0.07,0),cf.Position)
        viewport.CurrentCamera=cam
    end
    draw() task.delay(0.25,draw)
    button(content,"Rotate preview",function() mirrorAngle+=math.pi/4 draw() end)
end
-- Single selection + shared actions. Rows are buttons only for selection;
-- quantities, prices and status are independent, low-emphasis text.
local actions=make("Frame",panel,{AnchorPoint=Vector2.new(0,1),Position=UDim2.new(0,0,1,0),
    Size=UDim2.new(1,0,0,100),BackgroundColor3=colors.Bg,Visible=false})
local function actionArea(height)
    actions.Visible=true actions.Size=UDim2.new(1,0,0,height)
    content.Size=UDim2.new(1,0,1,-48-height-5)
    return actions
end
local function compactButton(parent,text,callback,enabled,transaction)
    local b=button(parent,text,callback,enabled,transaction)
    b.TextSize=13 b.Size=UDim2.new(1,0,0,34)
    return b
end
local function strip(parent,values)
    local frame=make("Frame",parent,{BackgroundTransparency=1,Size=UDim2.new(1,0,0,34)})
    for i,value in ipairs(values) do
        local b=compactButton(frame,value[1],value[2],value[3],value[5])
        b.Position=UDim2.new((i-1)/#values,2,0,0)
        b.Size=UDim2.new(1/#values,-4,1,0)
        if value[4] then b.BackgroundColor3=Color3.fromRGB(68,61,53) b.TextColor3=colors.Accent end
    end
    return frame
end
local function selectRow(id,name,meta,selected,callback,tint)
    local b=compactButton(content,"",callback,true)
    b.Size=UDim2.new(1,0,0,36)
    b.BackgroundColor3=selected and Color3.fromRGB(68,61,53) or colors.Surface
    local title=label(b,name,36,13,selected and colors.Accent or colors.Ink)
    title.Position=UDim2.fromOffset(9,0) title.Size=UDim2.new(.61,-10,1,0)
    title.TextWrapped=false title.TextTruncate=Enum.TextTruncate.AtEnd
    local status=label(b,meta,36,12,tint or colors.Muted)
    status.Position=UDim2.new(.61,0,0,0) status.Size=UDim2.new(.39,-8,1,0)
    status.TextXAlignment=Enum.TextXAlignment.Right status.TextTruncate=Enum.TextTruncate.AtEnd
    status.TextWrapped=false
    return status
end
local function categoriesFor(ids,getCategory)
    local seen={} local out={"All"}
    for _,id in ipairs(ids) do seen[getCategory(id) or "Other"]=true end
    for _,category in ipairs(boothGroupOrder(seen)) do table.insert(out,category) end
    return out
end
local function filter(ids,key,getCategory)
    local cats=categoriesFor(ids,getCategory)
    if not table.find(cats,view[key]) then view[key]="All" end
    compactButton(content,"Category: "..view[key].."  ▾",function()
        if view.FilterOpen==key then view.FilterOpen=nil else view.FilterOpen=key end
        render()
    end)
    if view.FilterOpen==key then
        for _,category in ipairs(cats) do
            local choice=category
            local b=compactButton(content,choice,function()
                view[key]=choice view.FilterOpen=nil content.CanvasPosition=Vector2.zero render()
            end)
            if choice==view[key] then b.TextColor3=colors.Accent end
        end
    end
    local result={}
    for _,id in ipairs(ids) do
        if view[key]=="All" or getCategory(id)==view[key] then table.insert(result,id) end
    end
    return result
end
local function titleAt(parent,txt,y,h,color)
    local l=label(parent,txt,h or 22,13,color or colors.Muted)
    l.Position=UDim2.fromOffset(4,y) l.Size=UDim2.new(1,-8,0,h or 22)
    l.TextTruncate=Enum.TextTruncate.AtEnd l.TextWrapped=false
    return l
end
local function footerStrip(parent,y,values)
    local s=strip(parent,values) s.Position=UDim2.fromOffset(0,y) return s
end
local function itemSort(a,b)
    return config.Items[a].Name<config.Items[b].Name or (config.Items[a].Name==config.Items[b].Name and a<b)
end
local function refreshRig()
    local char=player.Character
    local hum=char and char:FindFirstChildOfClass("Humanoid")
    view.Rig=hum and hum.RigType.Name or nil
    if not view.RigPending then
        local left=math.max(0,math.ceil((view.RigReadyAt or 0)-os.clock()))
        local text=view.Rig and ("Rig: "..view.Rig..(left>0 and (" · "..left.."s") or " ↔")) or "Rig —"
        if view.RigButton.Text~=text then view.RigButton.Text=text end
    end
    view.RigButton.Visible=true
end
view.RigButton=footer:WaitForChild("Rig")
view.RigButton.Activated:Connect(function()
    if view.RigPending or not loaded or not view.Rig then return end
    local left=math.max(0,math.ceil((view.RigReadyAt or 0)-os.clock()))
    if left>0 then notice("Wait "..left.." second"..(left==1 and "" or "s").." before switching rigs again.") return end
    local ps=player:FindFirstChild("PlayerScripts")
    local action=ps and ps:FindFirstChild("WCE_LocalAction")
    if action and action:IsA("BindableEvent") then action:Fire("RigBegin") end
    view.RigPending=true view.RigSerial=(view.RigSerial or 0)+1 local serial=view.RigSerial view.RigButton.Text="Switching…"
    remote:FireServer("RigToggle",view.Rig=="R6" and "R15" or "R6")
    task.delay(20,function() if view.RigPending and view.RigSerial==serial then view.RigPending=false refreshRig() end end)
end)
player.CharacterAdded:Connect(function(char)
    task.spawn(function()
        char:WaitForChild("Humanoid",8)
        if player.Character==char then refreshRig() end
    end)
end)
-- A visible modal button unlocks stock Roblox camera capture. The render
-- priority guard also covers shift-lock/custom camera scripts re-locking it.
close.Modal=false
local cursorBound=false
panel:GetPropertyChangedSignal("Visible"):Connect(function()
    close.Modal=panel.Visible
    playerGui:SetAttribute("WCE_HotbarBlocked",panel.Visible and current~="Inventory" or placement~=nil)
    playerGui:SetAttribute("WCE_InventoryOpen",panel.Visible and current=="Inventory")
    playerGui:SetAttribute("WCE_MenuOpen",panel.Visible)
    if not panel.Visible and view.InventoryUI then view.InventoryUI:close() end
    refreshRig()
    if panel.Visible and UIS.MouseEnabled then
        if not cursorBound then
            cursorBound=true
            RunService:BindToRenderStep("WCE_MenuCursor",Enum.RenderPriority.Camera.Value+1,function()
                if panel.Visible then UIS.MouseBehavior=Enum.MouseBehavior.Default UIS.MouseIconEnabled=true end
            end)
        end
    elseif cursorBound then
        cursorBound=false RunService:UnbindFromRenderStep("WCE_MenuCursor")
        -- Don't change CameraMode or zoom. Camera scripts resume ownership.
    end
end)
refreshRig()

-- HUD directory also works from first person via P, without locking the player
-- into a central menu while walking to a room.
local function pendingCerts()
    local ids={}
    for id,permit in pairs(config.Permits) do
        if state.Permits[id]=="Pending" and permit.MissionKind=="PanelSuccess" and permit.Topic then table.insert(ids,id) end
    end
    table.sort(ids) return ids
end
local function certificationIds()
    local ids={}
    for id,permit in pairs(config.Permits) do
        if permit.MissionKind=="PanelSuccess" and permit.Topic then table.insert(ids,id) end
    end
    table.sort(ids,function(a,b)
        local x,y=state.Permits[a]=="Pending",state.Permits[b]=="Pending"
        if x~=y then return x end
        return a<b
    end)
    return ids
end
local function permitName(id)
    local names={garments="Hats",medieval_armor="Medieval armor",medieval_weapons="Medieval weapons",lasers="Laser guns",magic="Magical staffs",fish="Throwable fish",paint="Spray paint",spacegear="Space gear",pets="Pets",furnishings="Furnishings"}
    return names[id] or config.Permits[id].Name
end
local function categoryName(cat)
    local names={Weapon="Medieval weapons",Hat="Hats",Armor="Medieval armor",Laser="Laser guns",Magic="Magical staffs",Grenade="Grenades",Toy="Toys",Coil="Coils",Potion="Potions",Fish="Throwable fish",Paint="Spray paint",Space="Space gear",Pet="Pets",Decor="Furnishings",Snack="Snacks",Prize="Prizes"}
    return names[cat] or cat
end
-- A missing paid order does not mean unavailable merchandise: the stand
-- may be full, the inventory stocked, or only its permit may be pending.
function view.standCategoryStatus(data,g,supply)
    local full=(g.Listed or 0)==0 and #(data.Categories or {})>=(data.CategorySlots or 1)
    local ready=(g.EligibleOwned or 0)>0 or (g.FreePotential or 0)>0 or (supply and (supply.Ready or 0)>0)
    if (g.Listed or 0)>0 then return g.Units.." stocked · "..g.Listed.." listed",false,false end
    if full and ready then return "Switch category",true,true end
    if (g.Listable or 0)>0 then return g.Listable.." ready to list",full,false end
    if supply and supply.Ready>0 and supply.Orders and (supply.Orders["3"] or supply.Orders["1"]) then return "Order stock",full,false end
    if (g.FreePotential or 0)>0 then return "Free supplies",full,false end
    if supply and supply.Locked>0 then return "Permit needed",full,false end
    if supply and supply.Ready>0 then return "Stock already owned",full,false end
    if supply and supply.Missing>0 then return "Models unavailable",full,false end
    if (g.Owned or 0)>0 then return "Stock locked",full,false end
    return "No supply configured",full,false
end
function view.standStockQuote(supply,money)
    local orders=supply and supply.Orders or {}
    local mixed,single=orders["3"],orders["1"]
    if single and (not mixed or money<mixed.Cost) then return single,1 end
    return mixed,3
end
local function permitStatus(id)
    local permit=config.Permits[id]
    local status=state.Permits[id]
    if status=="Granted" then return "Approved",false end
    if status=="Pending" then return "Ready to certify",false end
    if permit.Requires and state.Permits[permit.Requires]~="Granted" then return "Requires "..permitName(permit.Requires),false end
    return "Apply $"..permit.Fee,state.Money>=permit.Fee
end
local function requestPanels(cert,preferred,permitId)
    if not loaded then notice("Your account is loading.") return end
    if activeRound then notice("Your panel is already in progress.") return end
    if placement or current=="Job" or current=="Machine" and panelData and panelData.Attempt then
        notice("Finish or close your current activity first.") return
    end
    if cert then
        local ids=pendingCerts()
        view.PanelMode="Certification"
        local selected=permitId or ids[1] or certificationIds()[1]
        if selected then view.PanelTopic="permit:"..selected end
    end
    remote:FireServer("PanelDirectory",preferred or view.PanelGuide and view.PanelGuide.Room.Id)
end
businessButton.Activated:Connect(function()
    if not loaded then notice("Your account is loading.") return end
    if current=="Business" then closePanel() else open("Business",{}) end
end)
local function clearPanelGuide()
    if view.PanelGuide then
        if view.PanelGuide.Billboard then view.PanelGuide.Billboard:Destroy() end
        if view.PanelGuide.Anchor then view.PanelGuide.Anchor:Destroy() end
        view.PanelGuide=nil
    end
    panelsButton.Text="Panels [P]"
end
local function guideToPanel(room)
    clearPanelGuide()
    local anchor=make("Part",workspace,{Name="WCE_LocalPanelWaypoint",Size=Vector3.new(.2,.2,.2),Position=room.Position,
        Anchored=true,CanCollide=false,CanTouch=false,CanQuery=false,Transparency=1,CastShadow=false})
    local marker=make("BillboardGui",player.PlayerGui,{Name="WCE_PanelWaypoint",Adornee=anchor,
        Size=UDim2.fromOffset(150,42),StudsOffset=Vector3.new(0,3.4,0),AlwaysOnTop=true,MaxDistance=1000})
    local text=make("TextLabel",marker,{Size=UDim2.fromScale(1,1),Text="▼  "..room.Name,BackgroundColor3=colors.Bg,
        BackgroundTransparency=.13,TextColor3=colors.Accent,TextSize=13,Font=Enum.Font.GothamBold,TextWrapped=true})
    corner(text,6)
    view.PanelGuide={Room=room,Anchor=anchor,Billboard=marker,Label=text}
    view.PanelRoom=room.Id
    closePanel()
    notice("Follow the "..room.Name.." marker. Enter through a doorway, then open Panels [P].")
end
local function updatePanelGuide()
    local g=view.PanelGuide
    if not g then return end
    local char=player.Character local root=char and char:FindFirstChild("HumanoidRootPart")
    if not root then return end
    local room=g.Room
    local distance=math.floor((root.Position-room.Position).Magnitude+.5)
    local here=distance<=config.InteractionDistance
    if room.RoomCFrame and room.RoomSize then
        local pos=room.RoomCFrame:PointToObjectSpace(root.Position)
        local size=room.RoomSize*.5
        here=math.abs(pos.X)<=size.X and math.abs(pos.Y)<=size.Y and math.abs(pos.Z)<=size.Z
    end
    if here then
        clearPanelGuide() panelsButton.Text="Host panel [P]"
        notice("You're in "..room.Name..". Use Host panel if the room is free.")
        return
    end
    panelsButton.Text="Panels · "..distance.." studs"
    g.Label.Text="▼  "..room.Name.."\n"..distance.." studs"
end
local function roomSignature(d)
    local parts={tostring(d.Blocked)}
    for _,r in ipairs(d.Rooms or {}) do
        table.insert(parts,table.concat({tostring(r.Id),tostring(r.Here),tostring(r.Busy),tostring(r.CanHost),
            tostring(r.CanAttend),tostring(r.Host),tostring(r.Topic),tostring(r.Gathering),tostring(r.NPCs),tostring(r.Players),
            tostring(r.Distance and math.floor(r.Distance/5))},"|"))
    end
    return table.concat(parts,";")
end
local function audienceText(r)
    return tostring(r.NPCs or 0).." NPCs arrived · "..tostring(r.Players or 0).." player attendees"
end
panelsButton.Activated:Connect(function()
    if current=="PanelHost" then closePanel() else requestPanels(false) end
end)
UIS.InputBegan:Connect(function(input,processed)
    if processed or UIS:GetFocusedTextBox() or input.KeyCode~=Enum.KeyCode.P then return end
    if current=="PanelHost" then closePanel() else requestPanels(false) end
end)
do
    local CAS=game:GetService("ContextActionService")
    local Gui=game:GetService("GuiService")
    CAS:BindActionAtPriority("WCE_PanelDirectory",function(_,inputState)
        if Gui.MenuIsOpen or UIS:GetFocusedTextBox() or activeRound or panel.Visible then return Enum.ContextActionResult.Pass end
        if inputState==Enum.UserInputState.Begin then
            requestPanels(false)
        end
        return Enum.ContextActionResult.Sink
    end,false,Enum.ContextActionPriority.High.Value+80,Enum.KeyCode.DPadDown)
    CAS:BindActionAtPriority("WCE_EntertainmentBack",function(_,inputState)
        if Gui.MenuIsOpen or UIS:GetFocusedTextBox() or not activeRound or not activeRound.Entertainment then return Enum.ContextActionResult.Pass end
        if inputState==Enum.UserInputState.Begin then closePanel() end
        return Enum.ContextActionResult.Sink
    end,false,Enum.ContextActionPriority.High.Value+80,Enum.KeyCode.ButtonB)
end

-- Independent bottom strip. Unlike the main inventory/menu frame, it never
-- captures the cursor, locks the camera or changes zoom. Keyboard responses
-- work in first person; clickable/touch buttons work normally in third person.
do
    local card=make("Frame",gui,{Name="WCE_PanelChallenge",AnchorPoint=Vector2.new(.5,1),
        Position=UDim2.new(.5,0,1,-100),Size=UDim2.new(.96,0,0,112),BackgroundColor3=colors.Bg,
        BackgroundTransparency=.16,Visible=false,ZIndex=20})
    make("UISizeConstraint",card,{MaxSize=Vector2.new(620,150)}) corner(card,9)
    local title=make("TextLabel",card,{Position=UDim2.fromOffset(10,4),Size=UDim2.new(1,-112,0,20),BackgroundTransparency=1,
        TextColor3=colors.Accent,TextSize=14,Font=Enum.Font.GothamBold,TextXAlignment=Enum.TextXAlignment.Left,ZIndex=21})
    local info=make("TextLabel",card,{Position=UDim2.fromOffset(10,25),Size=UDim2.new(1,-20,0,18),BackgroundTransparency=1,
        TextColor3=colors.Muted,TextSize=11,Font=Enum.Font.GothamMedium,TextXAlignment=Enum.TextXAlignment.Left,ZIndex=21})
    local prompt=make("TextLabel",card,{Position=UDim2.fromOffset(10,45),Size=UDim2.new(1,-20,0,36),TextWrapped=true,
        BackgroundTransparency=1,TextColor3=colors.Ink,TextSize=14,Font=Enum.Font.GothamBold,ZIndex=21})
    local cancel=make("TextButton",card,{AnchorPoint=Vector2.new(1,0),Position=UDim2.new(1,-8,0,5),Size=UDim2.fromOffset(93,22),
        Text="Abandon",TextColor3=colors.Muted,TextSize=11,Font=Enum.Font.GothamMedium,BackgroundColor3=colors.Surface,ZIndex=22,Modal=false})
    corner(cancel,5) cancel.Activated:Connect(closePanel)
    local buttons={}
    local function submit(i)
        local r=activeRound
        if not r or r.Phase~="Answer" or (r.Mode~="Choice" and r.Mode~="Timing") or workspace:GetServerTimeNow()>r.Deadline then return end
        if r.Mode=="Timing" and workspace:GetServerTimeNow()<(r.StartAt or 0) then return end
        r.Phase="Submitted"
        remote:FireServer("PanelAnswer",r.Id,r.Round,i)
        view.RenderChallenge()
    end
    for i=1,3 do
        local index=i
        local b=make("TextButton",card,{Position=UDim2.new((i-1)/3,6,0,83),Size=UDim2.new(1/3,-12,0,44),
            TextColor3=colors.Ink,TextSize=12,TextWrapped=true,Font=Enum.Font.GothamBold,BackgroundColor3=colors.Surface,ZIndex=22,Modal=false})
        corner(b,6) b.Activated:Connect(function() submit(index) end) buttons[i]=b
    end
    local meter=make("Frame",card,{Position=UDim2.fromOffset(10,84),Size=UDim2.new(1,-20,0,8),BackgroundColor3=colors.Surface,ZIndex=22,Visible=false})
    local zone=make("Frame",meter,{BackgroundColor3=colors.Green,ZIndex=23,BorderSizePixel=0})
    local cursor=make("Frame",meter,{Size=UDim2.fromOffset(4,12),Position=UDim2.fromScale(0,-.25),BackgroundColor3=colors.Ink,ZIndex=24,BorderSizePixel=0})
    UIS.InputBegan:Connect(function(input,processed)
        if processed or UIS:GetFocusedTextBox() or not activeRound or activeRound.Phase~="Answer" then return end
        local r=activeRound
        if r.Mode=="Timing" and input.KeyCode==Enum.KeyCode.F then submit(1)
        elseif r.Mode=="Choice" then
            for i,key in ipairs({Enum.KeyCode.J,Enum.KeyCode.K,Enum.KeyCode.L}) do if input.KeyCode==key then submit(i) end end
        end
    end)
    function view.UpdateChallengeTimer()
        local r=activeRound if not r then return end
        local t=workspace:GetServerTimeNow()
        local left=math.max(0,math.ceil((r.PhaseEnd or 0)-t))
        info.Text=(r.Phase=="Gather" and "Audience gathering" or r.Entertainment and "Entertainment panel" or ("Round "..r.Round.."/"..r.Rounds.." · Mistakes "..r.Failures.."/"..r.MaxFailures))..
            "  |  "..left.."s"..(r.Goal and ("  |  "..(r.Progress or 0).."/"..r.Goal) or "")
        if r.Mode=="Timing" and r.Phase=="Answer" then
            local phase=t>=r.StartAt and ((t-r.StartAt)%r.Period)/r.Period or 0
            cursor.Position=UDim2.fromScale(phase,-.25)
        end
    end
    game:GetService("RunService").RenderStepped:Connect(function() if meter.Visible and card.Visible then view.UpdateChallengeTimer() end end)
    function view.RenderChallenge()
        local r=activeRound card.Visible=r~=nil
        if not r then return end
        title.Text=r.Topic cancel.Text=r.CancelAt and "Confirm?" or "Abandon"
        cancel.Size=UDim2.fromOffset(93,r.Entertainment and 44 or 22)
        info.Size=UDim2.new(1,r.Entertainment and -112 or -20,0,18)
        prompt.Position=UDim2.fromOffset(10,r.Entertainment and 51 or 45)
        view.UpdateChallengeTimer()
        prompt.Text=r.Phase=="Gather" and (r.Entertainment and (r.Prompt or "Stay in the room until the event starts.") or "Get ready for the live demonstration. Stay in this room.") or
            r.Phase=="Feedback" and (r.Correct and "Demonstration passed!" or "Demonstration failed. The audience is getting angry.") or
            r.Phase=="Submitted" and "The audience is judging…" or r.Prompt or ""
        local choice=r.Phase=="Answer" and r.Mode=="Choice"
        local timing=r.Phase=="Answer" and r.Mode=="Timing"
        meter.Visible=timing
        if timing then zone.Position=UDim2.fromScale(r.WindowStart,0) zone.Size=UDim2.fromScale(r.WindowEnd-r.WindowStart,1) end
        for i,b in ipairs(buttons) do
            b.Visible=choice and r.Choices and r.Choices[i]~=nil or timing and i==1
            b.Position=timing and UDim2.new(.33,0,0,100) or UDim2.new((i-1)/3,6,0,83)
            b.Text=timing and "Fold [F]" or choice and r.Choices and r.Choices[i] and (({"J","K","L"})[i].."  "..r.Choices[i]) or ""
        end
        prompt.TextColor3=r.Phase=="Feedback" and (r.Correct and colors.Green or colors.Red) or colors.Ink
        card.Size=UDim2.new(.96,0,0,timing and 150 or choice and 134 or r.Entertainment and 98 or 86)
    end
end
-- Optional spectator reactions are small, nonmodal, and never open the
-- inventory panel. Entering and leaving the room are what control membership.
do
    local card=make("Frame",gui,{Name="WCE_PanelAudience",AnchorPoint=Vector2.new(1,1),
        Position=UDim2.new(1,-12,1,-96),Size=UDim2.new(.62,0,0,61),BackgroundColor3=colors.Bg,
        BackgroundTransparency=.23,Visible=false,ZIndex=18})
    make("UISizeConstraint",card,{MaxSize=Vector2.new(275,94)}) corner(card,7)
    local text=make("TextLabel",card,{Position=UDim2.fromOffset(7,2),Size=UDim2.new(1,-14,0,26),
        TextColor3=colors.Ink,TextSize=11,Font=Enum.Font.GothamMedium,TextWrapped=true,BackgroundTransparency=1,ZIndex=19})
    local cheer=make("TextButton",card,{Position=UDim2.new(0,5,0,30),Size=UDim2.new(.5,-7,0,26),
        Text="Cheer",TextSize=12,TextColor3=colors.Green,BackgroundColor3=colors.Surface,ZIndex=19,Modal=false})
    local boo=make("TextButton",card,{Position=UDim2.new(.5,2,0,30),Size=UDim2.new(.5,-7,0,26),
        Text="Boo",TextSize=12,TextColor3=colors.Red,BackgroundColor3=colors.Surface,ZIndex=19,Modal=false})
    corner(cheer,5) corner(boo,5)
    local function react(positive)
        local a=view.Audience
        if a and not a.Reacted and not a.Sent then a.Sent=true remote:FireServer("PanelReact",a.Id,positive) view.RenderAudience() end
    end
    cheer.Activated:Connect(function()
        local a=view.Audience
        if a and a.Exchange then remote:FireServer("PanelExchange",a.Id) else react(true) end
    end) boo.Activated:Connect(function() react(false) end)
    function view.RenderAudience()
        local a=view.Audience
        card.Visible=a~=nil and not panel.Visible and not activeRound and not view.ContextActionVisible
        if not a then return end
        text.Text=a.EventText and (a.EventText.." · "..math.max(0,math.ceil((a.EndsAt or 0)-workspace:GetServerTimeNow())).."s") or "Attending: "..a.Topic
        text.Size=UDim2.new(1,-14,0,a.EventText and 56 or 26)
        cheer.Visible=a.Exchange or not a.Entertainment and not a.Reacted and not a.Sent
        boo.Visible=cheer.Visible and not a.Exchange
        cheer.Text=a.Exchange and (a.Offered and "Cancel offer" or "Offer held stock") or "Cheer"
        cheer.Size=UDim2.new(a.Exchange and 1 or .5,a.Exchange and -10 or -7,0,a.Exchange and 44 or 26)
        card.Size=UDim2.new(.62,0,0,a.Exchange and 80 or a.EventText and 60 or cheer.Visible and 61 or 31)
    end
    panel:GetPropertyChangedSignal("Visible"):Connect(view.RenderAudience)
end

render=function()
    if current~="Job" and current~="Map" and current~="ConventionCalendar" and current~="PanelHost" and view.JobControls then view.JobControls:stop() end
    view.releaseMap()
    if current=="PanelRound" then view.RenderChallenge() return end
    actions.Visible=false
    for _,child in ipairs(actions:GetChildren()) do child:Destroy() end
    local inventory=current=="Inventory"
    local top=inventory and 30 or 48
    local panelPad=panel:FindFirstChildWhichIsA("UIPadding")
    if panelPad then
        panelPad.PaddingTop=UDim.new(0,(inventory or current=="Job") and 5 or 12)
        panelPad.PaddingBottom=UDim.new(0,(inventory or current=="Job") and 5 or 12)
    end
    header.Size=UDim2.new(1,-50,0,inventory and 25 or current=="Job" and 32 or 40)
    header.TextSize=(inventory or current=="Job") and 18 or 21
    close.Size=UDim2.fromOffset(inventory and 29 or (current=="Job" or current=="Map") and 48 or 42,inventory and 25 or (current=="Job" or current=="Map") and 44 or 40)
    close.TextSize=inventory and 19 or 25
    content.Position=UDim2.fromOffset(0,top)
    content.Size=UDim2.new(1,0,1,-top)
    restockButtons={}
    if current=="Inventory" then
        header.Text="Inventory"
        -- Catch failures in construction AND painting. Equipment still works
        -- from a compact list while an incomplete client sync is repaired.
        if not view.InventoryFailed then
            local ok,err=pcall(function()
                if not view.InventoryUI then
                    local module=script.Parent:FindFirstChild("InventoryUI")
                    assert(module,"InventoryUI not synced")
                    local library=require(module)
                    view.InventoryUI=library.new(content,panel,playerGui,{
                        send=function(...) remote:FireServer(...) end,notice=notice,
                        open=function(kind) open(kind,{}) end,
                        panels=function() requestPanels(true) end,
                        trade=function()
                            if pendingOffer then open("Trade",pendingOffer) else
                                selectedBuyer=nil draft={Give={Cash="0",Items={}},Want={Cash="0",Items={}}} open("Offer",{})
                            end
                        end,
                        robux=function() open("RobuxShop",{}) remote:FireServer("Monetization","Open") end,
                    })
                end
                if not view.InventoryUI.root then clear() end
                view.InventoryUI:render(state,pendingOffer)
            end)
            if ok then return end
            warn("[WCE Menu] Visual inventory failed: "..tostring(err))
            if view.InventoryUI then pcall(function() view.InventoryUI:destroy() end) view.InventoryUI=nil end
            view.InventoryFailed=true
        end
        clear()
        label(content,"Visual inventory unavailable. Basic inventory is active.",38,13,colors.Accent)
        strip(content,{{"Retry visual view",function() view.InventoryFailed=false render() end,true},
            {"Settings",function() open("Settings",{}) end,true},{"Business",function() open("Business",{}) end,true}})
        local tab=view.BasicInventoryTab or "Equipment"
        local tabs={}
        for _,name in ipairs({"Equipment","Stock","Wardrobe"}) do
            tabs[#tabs+1]={name,function() view.BasicInventoryTab=name render() end,tab~=name}
        end
        strip(content,tabs)
        local ids=tab=="Equipment" and equipmentIds() or tab=="Wardrobe" and wardrobeIds() or sortedItems()
        table.sort(ids)
        if #ids==0 then label(content,"Nothing here yet.",35,14,colors.Muted) end
        for _,id in ipairs(ids) do
            local item=config.Items[id]
            if tab=="Equipment" then
                local gear=state.ActiveGear or {}
                local pet=item.GearKind=="Pet"
                local selected=pet and gear.Pet==id or not pet and (gear.Selected or {})[id]
                button(content,item.Name.." • "..(selected and "Remove" or pet and "Bring pet" or "Add to hotbar"),function()
                    remote:FireServer(selected and "GearRemove" or pet and "GearEquip" or "GearAdd",id)
                end)
            elseif tab=="Wardrobe" then
                local worn=(state.Equipped or {})[item.WearSlot]==id
                button(content,item.Name.." • "..(worn and "Restore native" or "Wear"),function()
                    if worn then remote:FireServer("QuickWear","Native",item.WearSlot) else remote:FireServer("QuickWear",id) end
                end)
            else
                label(content,item.Name.." × "..tostring(state.Inventory[id]),30,14,colors.Ink)
            end
        end
        return
    elseif view.InventoryUI then view.InventoryUI:close() end
    if current=="Attendance" then
        header.Text="Return rewards"
        if not content:FindFirstChild("ReturnCalendar") then clear() end
        local ok,painted=pcall(function()
            local library=require(assert(script.Parent:FindFirstChild("ReturnCalendar"),"ReturnCalendar not synced"))
            local fresh=not content:FindFirstChild("ReturnCalendar")
            local success=library.render(content,playerGui,panelData or {},config)
            if success and fresh then
                label(content,"Lifetime milestones",26,15,colors.Accent)
                for _,r in ipairs(config.Attendance.Rewards) do
                    local item=r.Item and config.Items[r.Item]
                    label(content,"Visit "..r.Day.."  •  "..(r.Cash and ("$"..r.Cash) or (item and item.Name or "Reward")),27,13)
                end
                label(content,"Visit 7 & 100  •  Loyalty badges",28,13)
            end
            return success
        end)
        if ok and painted then return end
        if not ok then warn("[WCE Rewards] Calendar unavailable: "..tostring(painted)) end
        -- Older/incomplete Rojo sync: retain the existing attendance page.
    end
    clear()
    local data=panelData or {}
    if current=="ConventionCalendar" then
        header.Text="Convention calendar"
        local calendar=view.ConventionCalendar
        view.CalendarTimer=nil
        local rows={}
        local function action(title,key,callback)
            local b=button(content,title,callback) rows[#rows+1]={{Button=b,Key=key}}
        end
        if calendar then
            local active=calendar.Active
            if active then
                label(content,active.Name.."  •  "..active.Location,44,17,colors.Accent)
                if active.Phase=="Signup" then
                    view.CalendarTimer=label(content,"Registration open · "..active.Remaining.."s · "..active.Queue.."/"..active.Capacity.." players",40,14,colors.Ink)
                    if active.Queued then action("Leave registration","leave",function() remote:FireServer("ConventionLeave",active.Id) end)
                    elseif active.Queue<active.Capacity then action("Join in main area","join",function() remote:FireServer("ConventionJoin",active.Id) end) end
                else
                    label(content,active.Phase:sub(1,5)=="Dance" and ("Round "..active.Round.."/5") or active.Phase=="Prep" and "Choosing weapons" or "Battle in progress",34,15,colors.Ink)
                    if active.Joined then action("Leave event","leave",function() remote:FireServer("ConventionLeave",active.Id) end) end
                end
            end
            if calendar.SiteIssue then label(content,calendar.SiteIssue,48,13,colors.Muted) end
            label(content,calendar.Enabled and "Schedule · convention time" or "Events disabled",32,15,colors.Muted)
            if calendar.Enabled and not calendar.Automatic then
                label(content,"Automatic hosting paused for testing.",36,13,colors.Muted)
            end
            if calendar.Enabled then
                for _,slot in ipairs(calendar.Rows or {}) do
                    label(content,string.format("%02d:00    %s",slot.Hour,slot.Name).."\nMain area"..((slot.DayOffset or 0)>0 and " · tomorrow" or ""),60,15,colors.Ink)
                end
            end
        else label(content,"Loading schedule…",42,15,colors.Muted) end
        action("Refresh","refresh",function() remote:FireServer("ConventionCalendar") end)
        local ok,err=pcall(function()
            if not view.JobControls then
                view.JobControls=require(assert(script.Parent:FindFirstChild("JobControls"),"JobControls not synced")).new(panel,content,close,closePanel)
            end
            view.JobControls:apply(rows,"convention-calendar")
        end)
        if not ok then warn("[WCE Calendar] Controller navigation: "..tostring(err)) end
    elseif current=="Map" then
        header.Text="Convention map · First floor"
        local ok,err=pcall(function()
            view.MapRoot,view.MapCleanup=require(assert(script.Parent:FindFirstChild("FloorMapUI"),"FloorMapUI not synced")).mount(content,player)
            if not view.JobControls then
                view.JobControls=require(assert(script.Parent:FindFirstChild("JobControls"),"JobControls not synced")).new(panel,content,close,closePanel)
            end
            view.JobControls:apply({},"map")
        end)
        if not ok then
            view.releaseMap()
            clear()
            warn("[WCE Map] "..tostring(err))
            label(content,"Map unavailable. Try reconnecting or rejoining.",55,15,colors.Muted)
        end
    elseif current=="Settings" then
        header.Text="Settings"
        local v=playerGui:GetAttribute("WCE_MusicVolume")
        v=type(v)=="number" and math.clamp(v,0,1) or 1
        label(content,"Music volume",28,17,colors.Ink)
        label(content,tostring(math.floor(v*100+.5)).."%  •  Regional speaker music",30,14,colors.Muted)
        strip(content,{{"− 10%",function() playerGui:SetAttribute("WCE_MusicVolume",math.max(0,v-.1)) render() end,v>0},
            {v==0 and "Unmute" or "Mute",function()
                if v>0 then view.PreMuteVolume=v playerGui:SetAttribute("WCE_MusicVolume",0)
                else playerGui:SetAttribute("WCE_MusicVolume",view.PreMuteVolume or 1) end
                render()
            end},
            {"+ 10%",function() playerGui:SetAttribute("WCE_MusicVolume",math.min(1,v+.1)) render() end,v<1}})
        label(content,"Music changes only for you. Sound effects and Roblox master volume remain separate.",55,13,colors.Muted)
    elseif current=="Business" then
        header.Text="Business"
        button(content,"Buy wholesale stock",function() view.ShopDetails=false remote:FireServer("OpenWholesale") end)
        button(content,"Apply for permits / certification",function() open("Permits",{}) end)
        button(content,"Manage my dealer stand",function() view.BoothDetails=false boothRestocking=false remote:FireServer("OpenOwnedStand") end)
        label(content,"Claim or rent a table in the dealers den. Manage it from here after claiming.",45,13,colors.Muted)
    elseif current=="Travel" then
        header.Text="Fast travel"
        if not playerGui:GetAttribute("WCE_MapIcon") then button(content,"Convention map",function() open("Map",{}) end) end
        button(content,state.Room and ("My hotel room • "..state.Room) or "My hotel room • check in first",function() remote:FireServer("FastTravel","Hotel") end,state.Room~=nil and state.Room~=false)
        for _,destination in ipairs({{"DealersDen","Dealers den"},{"PanelRoom1","Panel room 1"},{"PanelRoom2","Panel room 2"}}) do
            local id=destination[1]
            button(content,destination[2],function() remote:FireServer("FastTravel",id) end)
        end
    elseif current=="GuideGoals" then
        header.Text="What do you want to do next?"
        label(content,"This is only a suggestion. You can change direction whenever you like.",59,15,colors.Muted)
        for _,goal in ipairs({{"Hotel","Get comfortable • purchase a hotel room"},{"Business","Start a business • clothing or machine"},
            {"Job","Make money • coffee shop or food truck"},{"Explore","Explore • find opportunities and chaos"}}) do
            local id=goal[1]
            button(content,goal[2],function() remote:FireServer("GuideAction","Choose",id) end)
        end
    elseif current=="Attendance" then
        header.Text="Return rewards"
        if data.Return then label(content,tostring(data.Return.Streak or 0).." visit streak",36,20,colors.Accent) end
        label(content,"Total active attendance: "..fmtAttendance(data.Total),44,17,colors.Green)
        label(content,"This week: "..fmtAttendance(data.Week),34,15)
        label(content,"Qualified days: "..data.Days.." • "..(data.Title or "Attendee"),44,16,colors.Accent)
        label(content,data.Qualified and "Today's attendance is recorded." or ("Today's progress: "..data.Daily.." / "..data.Qualify.." active seconds"),48,15)
        label(content,data.Active and "Active time is counting." or "Extended inactivity pauses playtime.",36,14,colors.Muted)
        label(content,"Days are cumulative (UTC), not consecutive. No progress is lost by missing a day.",60,14,colors.Muted)
        label(content,"Loyalty rewards",32,17,colors.Accent)
        for _,r in ipairs(config.Attendance.Rewards) do
            local item=r.Item and config.Items[r.Item]
            local reward=r.Cash and ("$"..r.Cash) or (item and item.Name or "Configured reward")
            label(content,"Day "..r.Day.."   •   "..reward,34,14,data.Days>=r.Day and colors.Green or colors.Ink)
        end
        label(content,"Day 7 • Questionable Dedication badge",36,14,data.Days>=7 and colors.Green or colors.Ink)
        label(content,"Day 100 • Practically a Resident badge",36,14,data.Days>=100 and colors.Green or colors.Ink)
    elseif current=="Hotel" then
        header.Text="Hotel reception"
        if data.Assigned then label(content,"Checked into room "..data.Assigned,50,19,colors.Green) return end
        label(content,data.OwnsHotel and "Your reservation is paid. Choose a free room." or
            ("One-time room entitlement: $"..tostring(data.Price)),52,16)
        if #data.Rooms==0 then label(content,"No configured hotel rooms yet.",48,15,colors.Muted) end
        for _, option in ipairs(data.Rooms) do
            local id=option.Id
            local enabled=option.Available and (data.OwnsHotel or state.Money>=data.Price)
            button(content,"Room "..id..(option.Available and (data.OwnsHotel and "  •  Claim free" or "  •  $"..data.Price) or "  •  Occupied"),
                function() remote:FireServer("ClaimRoom",id) end,enabled)
        end
    elseif current=="RoomControl" then
        header.Text="Your hotel room "..data.Room
        label(content,"Your personal haven. Manage access and decorate.",42,16,colors.Muted)
        button(content,"Decorate your room",function() remote:FireServer("OpenDecor") end)
        label(content,"Ongoing access",35,16,colors.Accent)
        if #data.Trusted==0 then label(content,"No trusted guests yet.",30,14,colors.Muted) end
        for _,g in ipairs(data.Trusted) do
            button(content,g.Name.." • Revoke access",function() remote:FireServer("HotelGuest",g.Id,"Revoke") end)
        end
        label(content,"One-visit invitations",35,16,colors.Accent)
        for _,g in ipairs(data.Invited) do
            button(content,g.Name..(g.Entered and " • Visiting" or " • Invited").." • Revoke",function() remote:FireServer("HotelGuest",g.Id,"Revoke") end)
        end
        label(content,"Players in this server",35,16,colors.Accent)
        for _,g in ipairs(data.Online) do
            label(content,g.Display.." (@"..g.Name..")",28,15)
            button(content,"Invite for one visit",function() remote:FireServer("HotelGuest",g.Id,"Invite") end)
            button(content,"Grant ongoing access",function() remote:FireServer("HotelGuest",g.Id,"Trust") end)
        end
        button(content,"Refresh guest list",function() remote:FireServer("RoomManage") end)
    elseif current=="Decor" then
        header.Text="Decorate room "..data.Room
        label(content,tostring(#data.Placed).."/"..config.Decor.MaxPlaced.." decorations reserved from inventory.",42,15,colors.Muted)
        button(content,"Back to room controls",function() remote:FireServer("RoomManage") end)
        if #data.Surfaces==0 then label(content,"No decoration surfaces configured in this room.",52,15,colors.Red) end
        label(content,"Already placed / saved",35,17,colors.Accent)
        for _,entry in ipairs(data.Placed) do
            local item=config.Items[entry.Item]
            label(content,(item and item.Name or entry.Item).." • "..(entry.Rendered and entry.Surface or "Stored: does not fit here"),48,15)
            if item and item.Decor then
                for _,surface in ipairs(data.Surfaces) do
                    if surface.Kind==item.Decor.Surface then
                        button(content,"Move to "..surface.Id,function() startPlacement(entry.Item,surface,entry) end)
                    end
                end
            end
            button(content,"Return to inventory",function() remote:FireServer("DecorStore",entry.Id) end)
        end
        label(content,"Place from inventory",35,17,colors.Accent)
        for _,id in ipairs(sortedItems()) do
            local item=config.Items[id]
            if item.Decor then
                label(content,item.Name.." ×"..state.Inventory[id],36,15)
                for _,surface in ipairs(data.Surfaces) do
                    if surface.Kind==item.Decor.Surface then button(content,"Place on "..surface.Id,function() startPlacement(id,surface,nil) end) end
                end
            end
        end
    elseif current=="Mirror" then
        header.Text="Hotel mirror"
        avatarPreview()
        label(content,"Personal clothing and hats only change your appearance in this game.",52,15,colors.Muted)
        for _,slot in ipairs(config.Avatar.Slots) do
            local equipped=data.Appearance.Wearing[slot]
            label(content,slot.." • "..(equipped and (config.Items[equipped] and config.Items[equipped].Name or equipped) or "Native avatar"),45,16,colors.Accent)
            if equipped then button(content,"Restore native "..slot,function() remote:FireServer("AvatarWear",slot,"Native") end) end
            for _,id in ipairs(wardrobeIds()) do
                local item=config.Items[id]
                if item.WearSlot==slot then
                    button(content,item.Name..(data.Available[id] and "" or " • Asset unavailable"),
                        function() remote:FireServer("AvatarWear",slot,id) end,data.Available[id]==true)
                end
            end
        end
        label(content,"Body color • "..(data.Appearance.BodyColor=="Native" and "Native avatar" or config.Avatar.BodyColors[data.Appearance.BodyColor].Name),45,16,colors.Accent)
        button(content,"Restore native body colors",function() remote:FireServer("AvatarColor","Native") end)
        for id,palette in pairs(config.Avatar.BodyColors) do
            local b=button(content,palette.Name,function() remote:FireServer("AvatarColor",id) end)
            b.BackgroundColor3=Color3.fromRGB(palette.R,palette.G,palette.B)
            b.TextColor3=colors.Black
        end
    elseif current=="Elevator" then
        header.Text="Elevator • "..data.Name
        local status=data.State=="Moving" and ("Travelling to "..tostring(data.Target or "floor")) or data.State
        label(content,status..(data.Current and (" • "..data.Current) or ""),44,16,colors.Accent)
        if data.State=="Fault" then label(content,"Out of order. Use the emergency exit prompt at the cabin panel.",64,15,colors.Muted) end
        for _,f in ipairs(data.Floors) do
            button(content,f.Label..(f.Queued and " • requested" or ""),function()
                remote:FireServer("ElevatorRequest",data.Token,f.Id)
            end,data.State~="Fault" and not f.Queued)
        end
    elseif current=="Shop" then
        header.Text="Wholesale stock"
        local groups=data.Categories or {}
        local cats=boothGroupOrder(groups)
        if not groups[view.ShopCategory] then view.ShopCategory=cats[1] end
        local category=view.ShopCategory
        local group=category and groups[category]
        strip(content,{
            {"Categories",function() view.ShopDetails=false render() end,true,not view.ShopDetails},
            {"Individual items",function() view.ShopDetails=true render() end,true,view.ShopDetails==true},
            {"Business",function() open("Business",{}) end},
        })
        if not view.ShopDetails then
            for _,cat in ipairs(cats) do
                local g=groups[cat]
                local meta=g.Ready>0 and (g.Ready.." varieties") or g.Locked>0 and "Permit needed" or "Assets unavailable"
                selectRow(cat,categoryName(cat),meta,category==cat,function() view.ShopCategory=cat render() end,g.Ready>0 and colors.Green or colors.Muted)
            end
            if not group then label(content,"No stock is configured.",35,14,colors.Muted) return end
            if (group.Missing or 0)>0 then
                label(content,tostring(group.Missing).." item type(s) unavailable because their asset models are missing.",35,13,colors.Muted)
            end
            local size=view.ShopSize or 3
            local quote=group.Orders and group.Orders[tostring(size)]
            local f=actionArea(112)
            titleAt(f,categoryName(category)..(quote and (" · "..quote.Units.." units / "..quote.Variants.." varieties") or group.Locked>0 and " · Permit required" or group.Missing>0 and " · Models unavailable" or " · No eligible stock"),0,24,colors.Ink)
            footerStrip(f,25,{{"3",function() view.ShopSize=3 render() end,true,size==3},
                {"5",function() view.ShopSize=5 render() end,true,size==5},
                {"10",function() view.ShopSize=10 render() end,true,size==10},
                {"All types",function() view.ShopSize="all" render() end,true,size=="all"}})
            footerStrip(f,63,{
                {quote and ((size=="all" and "Buy all types · $" or "Buy mixed stock · $")..quote.Cost) or group.Locked>0 and "Apply for permit" or group.Missing>0 and "Models unavailable" or "No order available",function()
                    if quote then remote:FireServer("BuyCategory",category,size,quote.Key)
                    elseif group.Permit then view.PermitId=group.Permit open("Permits",{}) end
                end,(quote and state.Money>=quote.Cost) or (not quote and group.Locked>0 and group.Permit~=nil),nil,quote~=nil},
                {"Manage stand",function() view.BoothDetails=false boothRestocking=false remote:FireServer("OpenOwnedStand") end}
            })
        else
            local ids={}
            for id in pairs(data.Stock or {}) do if config.Items[id] then table.insert(ids,id) end end
            table.sort(ids,itemSort)
            local function catOf(id) local item=config.Items[id] return item.StandCategory or ((item.WearSlot=="Shirt" or item.WearSlot=="Pants") and "Clothing") or item.Category end
            local filtered=filter(ids,"ShopItemCategory",catOf)
            if not table.find(filtered,view.ShopItem) then view.ShopItem=filtered[1] end
            local n=type(view.ShopSize)=="number" and view.ShopSize or 3
            for _,id in ipairs(filtered) do
                local q=data.Quotes[id]
                selectRow(id,config.Items[id].Name,"$"..q.Retail.." · ×"..(state.Inventory[id] or 0),view.ShopItem==id,function() view.ShopItem=id render() end)
            end
            local id=view.ShopItem
            if not id then label(content,"No available products.",35,14,colors.Muted) return end
            local q=data.Quotes[id]
            local price
            if data.Wholesale and n>=(data.BulkMin or 5) then price=q.Bulk else price=q.Retail end
            local f=actionArea(104)
            titleAt(f,config.Items[id].Name..(q.ResaleLocked and " · Resale permit required" or ""),0,22,colors.Ink)
            footerStrip(f,23,{{"1",function() view.ShopSize=1 render() end,true,n==1},{"3",function() view.ShopSize=3 render() end,true,n==3},
                {"5",function() view.ShopSize=5 render() end,true,n==5},{"10",function() view.ShopSize=10 render() end,true,n==10}})
            footerStrip(f,62,{{price and ("Buy "..n.." · $"..price*n) or "Permit required for bulk",function() remote:FireServer("ShopBuy",{Id=id,Quantity=n},price) end,
                price~=nil and state.Money>=price*n and (state.Inventory[id] or 0)+n<=config.MaxItemCount,nil,true}})
        end
    elseif current=="Dealer" then
        header.Text="Dealer's den"
        label(content,"Sell clothing in lots. Customers buy as many as their budget allows.",52,15,colors.Muted)
        if data.Bulk then
            button(content,"Sell up to "..bulkQuantity.." at once  •  change",function()
                bulkQuantity=bulkQuantity==1 and 5 or bulkQuantity==5 and 10 or 1
                render()
            end)
        end
        local ids=sortedItems()
        if #ids==0 then label(content,"No merchandise. Buy stock or find pickups around the convention.",55,15) end
        for _,id in ipairs(ids) do
            local item=config.Items[id]
            local n=math.min(state.Inventory[id],data.Bulk and bulkQuantity or 1,data.MaxBatch or 1)
            button(content,"Sell "..(data.Bulk and "up to " or "")..n.." × "..item.Name.." • $"..tostring(item.SellPrice or 0).." each"..((item.EarlyReward or item.AttendanceReward) and " • Account-bound" or item.NPCShop==false and " • Player sales only" or (licensed(id) and "" or " • Permit required")),
                function() if data.Bulk then remote:FireServer("SellItem",{Id=id,Quantity=n}) else remote:FireServer("SellItem",id) end end,
                licensed(id) and item.NPCShop~=false,true)
        end
    elseif current=="RobuxShop" then
        header.Text="Convention Robux shop"
        button(content,"Back to inventory",function() open("Inventory",{}) end)
        local m=monetizationData
        if not m then label(content,"Checking purchase availability…",42,15,colors.Muted) return end
        label(content,"Roblox displays the actual Robux price before you confirm. These purchases are optional.",64,14,colors.Muted)
        if m.Studio then label(content,"Studio preview: real purchases are disabled.",38,14,colors.Accent) end
        label(content,"Staff credentials • permanent pass",36,17,colors.Accent)
        label(content,"Access staff-only areas and avoid NPC staff hostility while on duty. No moderation powers, hotel access, or protection from disasters.",84,14)
        if m.Staff=="Owned" then
            button(content,m.Active and "On duty — switch to attendee" or "Off duty — become staff",function()
                remote:FireServer("Monetization","Staff",not m.Active)
            end)
        else button(content,m.StaffBuy and "Buy staff credentials" or ("Staff: "..m.Staff..(m.Staff=="Not owned" and " • shop disabled" or "")),function()
            remote:FireServer("Monetization","Prompt","Staff")
        end,m.StaffBuy) end
        label(content,"Convention money • repeatable purchases",42,17,colors.Accent)
        for _,pack in ipairs(m.Packs) do
            button(content,pack.Name.." — $"..pack.Amount..(pack.Available and "" or " • unavailable"),function()
                remote:FireServer("Monetization","Prompt",pack.Key)
            end,pack.Available)
        end
        if m.Reserve>0 then
            label(content,"Unclaimed purchased funds: $"..m.Reserve,40,15,colors.Green)
            button(content,"Move reserved funds into wallet",function() remote:FireServer("Monetization","Release") end,state.Money<config.MaxMoney)
        end
        label(content,"Avatar merchandise license • permanent pass",46,17,colors.Accent)
        label(content,"Make in-game hats, classic shirts and pants from approved items you own and wear on your Roblox avatar. Copies cost convention dollars; no actual Roblox item is transferred.",100,14)
        if m.Approved then button(content,"Check my equipped avatar items",function() remote:FireServer("Monetization","AvatarOffers") end) end
        if m.Vendor=="Owned" then
            label(content,"Today's copies: "..m.Copies.." / "..m.DailyLimit,36,15)
            for _,offer in ipairs(m.Offers) do
                button(content,"Make "..offer.Name.." — $"..offer.Cost,function()
                    remote:FireServer("Monetization","Copy",offer.Asset)
                end,m.Copies<m.DailyLimit and state.Money>=offer.Cost and (state.Inventory[offer.Item] or 0)<config.MaxItemCount)
            end
            if #m.Offers==0 then label(content,"No eligible items found yet. Check your avatar and the approved catalog.",54,14,colors.Muted) end
        else
            for _,offer in ipairs(m.Offers) do label(content,"Eligible: "..offer.Name.." • materials $"..offer.Cost,38,14,colors.Green) end
            if m.Approved and #m.Offers==0 then label(content,"Check your avatar for eligible items before buying the license.",48,14,colors.Muted) end
            button(content,m.VendorBuy and "Buy avatar merchandise license" or ("Avatar license: "..m.Vendor..(not m.Approved and " • catalog not ready" or "")),function()
                remote:FireServer("Monetization","Prompt","AvatarVendor")
            end,m.VendorBuy)
        end
        button(content,"Refresh purchase status",function() remote:FireServer("Monetization","Open") end)
    elseif current=="Offer" then
        header.Text="Make a ridiculous deal"
        label(content,"1. Choose a nearby player",30,16,colors.Accent)
        local r=root(player)
        local count=0
        for _,other in ipairs(Players:GetPlayers()) do
            local otherRoot=root(other)
            if other~=player and r and otherRoot and (r.Position-otherRoot.Position).Magnitude<=config.PeerDistance then
                count+=1
                button(content,(selectedBuyer==other.UserId and "✓ " or "")..other.DisplayName.." (@"..other.Name..")",
                    function() selectedBuyer=other.UserId render() end)
            end
        end
        if count==0 then label(content,"No nearby players. Move closer and refresh.",44,14,colors.Muted) end
        button(content,"Refresh nearby players",function() render() end)
        for _,side in ipairs({"Give","Want"}) do
            local d=draft[side]
            label(content,side=="Give" and "2. You give" or "3. You request",36,17,colors.Accent)
            label(content,"Cash ($)",25,14)
            field(d.Cash,function(t) d.Cash=t end)
            local ids=side=="Give" and sortedItems() or allItems()
            for _,id in ipairs(ids) do
                if not (config.Items[id].EarlyReward or config.Items[id].AttendanceReward) then
                    label(content,config.Items[id].Name..(side=="Give" and " (own "..state.Inventory[id]..")" or ""),30,14)
                    field(d.Items[id] or "0",function(t) d.Items[id]=t end)
                end
            end
        end
        button(content,"Send offer",function()
            local give,want=terms(draft.Give),terms(draft.Want)
            if not selectedBuyer or not give or not want then notice("Choose a player and valid whole-number terms.") return end
            remote:FireServer("TradeOffer",selectedBuyer,give,want)
            closePanel()
        end)
    elseif current=="Trade" then
        header.Text="Review exchange"
        label(content,"From "..data.Sender,36,16,colors.Accent)
        label(content,"You receive: "..describe(data.Give),85,16)
        label(content,"You give: "..describe(data.Want),85,16)
        button(content,"Accept exchange",function()
            remote:FireServer("ReplyOffer",data.Id,true)
            pendingOffer=nil inventoryButton.Text="Inventory" playerGui:SetAttribute("WCE_TradeOffer",false) closePanel()
        end,true,true)
        button(content,"Decline",function()
            remote:FireServer("ReplyOffer",data.Id,false)
            pendingOffer=nil inventoryButton.Text="Inventory" playerGui:SetAttribute("WCE_TradeOffer",false) closePanel()
        end)
    elseif current=="Permits" then
        header.Text="Business permits"
        label(content,"Clothing needs no permit. Apply, then pass a certification panel.",39,14,colors.Muted)
        local ids=certificationIds()
        if not table.find(ids,view.PermitId) then view.PermitId=ids[1] end
        for _,id in ipairs(ids) do
            local status=permitStatus(id)
            selectRow(id,permitName(id),status,view.PermitId==id,function() view.PermitId=id render() end,state.Permits[id]=="Granted" and colors.Green or nil)
        end
        local id=view.PermitId
        local permit=id and config.Permits[id]
        if permit then
            local status,canApply=permitStatus(id)
            local f=actionArea(105)
            label(f,permit.Name,39,13,colors.Ink)
            titleAt(f,status,40,19,colors.Muted)
            footerStrip(f,65,{
                {state.Permits[id]=="Pending" and "Host certification" or state.Permits[id]=="Granted" and "Approved" or ("Apply · $"..permit.Fee),function()
                    if state.Permits[id]=="Pending" then requestPanels(true,nil,id)
                    elseif canApply then remote:FireServer("ApplyOnlinePermit",id) end
                end,state.Permits[id]=="Pending" or canApply},
                {"All panels",function() requestPanels(true,nil,id) end},
            })
        end
    elseif current=="Booth" then
        header.Text=data.IsOwner and (data.Large and "Your large dealer stand" or "Your dealer stand") or data.Owner and "Browse stand" or (data.Large and "Large dealer stand" or "Available stand")
        local function suggest(id)
            local offer=data.Offers and data.Offers[id]
            if offer and offer.Suggested then return offer.Suggested end
            local item=config.Items[id]
            local base=math.max(1,item.SellPrice or 1)
            local price=math.max(base,math.ceil((item.ShopPrice or base)*1.15))
            if item.NPCShop~=false then price=math.min(price,math.floor(base*config.Booth.NPCPriceMultiplier)) end
            return math.clamp(price,1,config.Booth.MaxPrice)
        end
        if not data.Owner then
            if data.HasOtherStand then
                local fee=data.MoveFee or 0
                local choices=data.MoveChoices or {}
                local suffix=fee>0 and (" · $"..fee) or ""
                label(content,"Move your existing stand here. Stock and custom prices carry over.",48,15)
                if #choices>0 then
                    label(content,"This table fits one category. Choose which to keep listed; the other stock stays in your inventory.",56,14,colors.Muted)
                    for _,cat in ipairs(choices) do
                        button(content,"Move & keep "..categoryName(cat)..suffix,function()
                            remote:FireServer("MoveBooth",data.StandId,cat,fee)
                        end,state.Money>=fee)
                    end
                else
                    button(content,"Move stand here"..suffix,function()
                        remote:FireServer("MoveBooth",data.StandId,nil,fee)
                    end,state.Money>=fee)
                end
            else
                label(content,data.Large and ("Two merchandise categories, double listing space. $"..data.Rent.." rental until release or departure. No refund.") or "Free to claim. One merchandise category; shirts and pants share Clothing.",68,16)
                button(content,data.Large and ("Rent for $"..data.Rent) or "Claim free stand",function()
                    remote:FireServer("ClaimBooth",data.StandId)
                end,state.Money>=(data.Rent or 0))
            end
        elseif data.IsOwner then
            local count=0
            for _,entry in pairs(data.Listings or {}) do count+=(entry.Stock or 0) end
            local sales=data.Sales
            label(content,string.format("%d in stock  ·  %d/%d categories%s",count,#(data.Categories or {}),data.CategorySlots or 1,
                sales and ("  ·  $"..sales.Gross.." sales") or ""),30,14,count>0 and colors.Green or colors.Muted)
            if (data.DisplayOverflow or 0)>0 then label(content,tostring(data.DisplayOverflow).." in stock not displayed (space or art).",24,12,colors.Muted) end
            if data.LaserDemand and data.LaserDemand~="Laser buyers available" and table.find(data.Categories or {},"Laser") then
                label(content,data.LaserDemand,24,12,colors.Muted)
            end
            if sales then
                label(content,sales.Units.." sold · "..sales.NPCOrders.." NPC / "..sales.PeerOrders.." player orders"..
                    (sales.Rent>0 and (" · net $"..(sales.Gross-sales.Rent).." before stock costs") or ""),25,12,colors.Muted)
            end
            strip(content,{
                {"Categories",function() view.BoothDetails=false boothRestocking=false boothEditing=nil view.FilterOpen=nil view.ReleaseConfirm=nil render() end,true,not view.BoothDetails},
                {"Item details",function() view.BoothDetails=true boothRestocking=false boothEditing=nil view.FilterOpen=nil view.BoothId=nil view.ReleaseConfirm=nil render() end,true,view.BoothDetails and not boothRestocking},
                {view.ReleaseConfirm and "Confirm release" or "Release",function()
                    if view.ReleaseConfirm then view.ReleaseConfirm=nil boothEditing=nil remote:FireServer("CloseBooth") closePanel()
                    else view.ReleaseConfirm=true render() end
                end},
            })
            if not view.BoothDetails then
                local groups={}
                for cat,g in pairs(data.Groups or {}) do groups[cat]=g end
                for cat,g in pairs(data.Wholesale or {}) do
                    if not groups[cat] then groups[cat]={Listed=0,Units=0,Listable=0,Restock=0,EligibleOwned=0,FreePotential=0} end
                end
                local cats=boothGroupOrder(groups)
                if not groups[view.StandCategory] then view.StandCategory=(data.Categories or {})[1] or cats[1] end
                local cat=view.StandCategory
                local group=groups[cat]
                for _,name in ipairs(cats) do
                    local g=groups[name]
                    local supply=data.Wholesale and data.Wholesale[name]
                    local meta=view.standCategoryStatus(data,g,supply)
                    selectRow(name,categoryName(name),meta,name==cat,function() view.StandCategory=name render() end,g.Listed>0 and colors.Green or nil)
                end
                if not group then label(content,"No stock available.",35,14,colors.Muted) return end
                local supply=data.Wholesale and data.Wholesale[cat]
                local status,full,canReplace=view.standCategoryStatus(data,group,supply)
                local f=actionArea(106)
                if full and canReplace then
                    titleAt(f,categoryName(cat).." · Replace a listed category",0,23,colors.Ink)
                    local replacements={}
                    for _,old in ipairs(data.Categories or {}) do
                        table.insert(replacements,{"Replace "..categoryName(old),function()
                            remote:FireServer("SwitchBoothCategory",cat,old,data.RentalKey)
                        end})
                    end
                    footerStrip(f,25,replacements)
                    titleAt(f,"Previous stock stays in your inventory.",67,25,colors.Muted)
                    return
                end
                local quote,size=view.standStockQuote(supply,state.Money)
                if quote and state.Money<quote.Cost then status="Need $"..(quote.Cost-state.Money).." more for stock" end
                titleAt(f,categoryName(cat).." · "..status,0,23,colors.Ink)
                footerStrip(f,25,{
                    {"List category",function() remote:FireServer("ListBoothCategory",cat) end,group.Listable>0},
                    {group.Listed>0 and "Clear category" or "Buy wholesale",function()
                        if group.Listed>0 then remote:FireServer("ClearBoothCategory",cat) else view.ShopCategory=cat view.ShopDetails=false remote:FireServer("OpenWholesale") end
                    end},
                })
                local permit=supply and supply.Locked>0 and supply.Permit
                local priceText=quote and ((group.Listed>0 and "Refill" or "Buy & list")..(size==1 and " 1" or "").." · $"..quote.Cost)
                    or permit and "Apply for permit" or supply and supply.Ready>0 and "No paid refill needed" or status
                local bottom=footerStrip(f,65,{
                    {priceText,function()
                        if quote then remote:FireServer("StockBoothCategory",cat,quote.Key,size)
                        elseif permit then view.PermitId=permit open("Permits",{}) end
                    end,(not full and quote~=nil and state.Money>=quote.Cost) or (not quote and permit~=nil and permit~=false),nil,quote~=nil},
                    {"Free supplies",nil,true,nil,true},
                })
                local buttons={}
                for _,child in ipairs(bottom:GetChildren()) do if child:IsA("TextButton") then table.insert(buttons,child) end end
                for _,b in ipairs(buttons) do
                    if b.Text=="Free supplies" then
                        b.Activated:Connect(function()
                            if current=="Booth" and panelData and restockCategoryReady(panelData,cat)>0 then remote:FireServer("RestockBoothCategory",cat) end
                        end)
                        table.insert(restockButtons,{Button=b,Category=cat,Free=true})
                    end
                end
                updateRestockButtons()
                return
            end
            strip(content,{
                {"Listings",function() boothRestocking=false boothEditing=nil view.FilterOpen=nil view.BoothId=nil render() end,true,not boothRestocking},
                {"Free supplies",function() boothRestocking=true boothEditing=nil view.FilterOpen=nil view.BoothId=nil render() end,true,boothRestocking},
            })
            local ids={} local seen={}
            if boothRestocking then
                for id,entry in pairs(data.Restock or {}) do if config.Items[id] then table.insert(ids,id) end end
            else
                for id in pairs(data.Listings or {}) do
                    if config.Items[id] then table.insert(ids,id) seen[id]=true end
                end
                for _,id in ipairs(sortedItems()) do
                    local item=config.Items[id]
                    if not seen[id] and data.Offers and data.Offers[id] and not (item.EarlyReward or item.AttendanceReward) then
                        table.insert(ids,id)
                    end
                end
            end
            table.sort(ids,itemSort)
            local function categoryOf(id)
                local entry=boothRestocking and data.Restock and data.Restock[id] or data.Listings and data.Listings[id] or data.Offers and data.Offers[id]
                return entry and entry.Category or config.Items[id].Category or "Other"
            end
            local filtered=filter(ids,"BoothCategory",categoryOf)
            if not view.BoothId or not table.find(filtered,view.BoothId) then view.BoothId=filtered[1] end
            label(content,boothRestocking and "SUPPLIES · STATUS" or "ITEMS · LISTING",20,11,colors.Muted)
            for _,id in ipairs(filtered) do
                local entry=data.Listings and data.Listings[id]
                local n=entry and entry.Stock or state.Inventory[id] or 0
                local offer=data.Offers and data.Offers[id]
                local meta=entry and (n>0 and ("×"..n.." · $"..entry.Price) or "Sold out") or ("×"..n.." · "..(offer and offer.CanList and "Unlisted" or "Locked"))
                local status=selectRow(id,config.Items[id].Name,boothRestocking and "" or meta,view.BoothId==id,function()
                    view.BoothId=id view.ReleaseConfirm=nil boothEditing=nil render()
                end,entry and n>0 and not boothRestocking and colors.Green or nil)
                if boothRestocking then table.insert(restockButtons,{Meta=status,Id=id}) end
            end
            if #filtered==0 then label(content,boothRestocking and "No supplies configured." or "No stock here. Open Supplies or buy merchandise.",45,13,colors.Muted) end
            local id=view.BoothId
            local category=view.BoothCategory~="All" and view.BoothCategory or id and categoryOf(id)
            local group=category and data.Groups and data.Groups[category]
            if boothRestocking then
                local f=actionArea(65)
                titleAt(f,id and config.Items[id].Name or "Restock",0,25,colors.Ink)
                local row=make("Frame",f,{Position=UDim2.fromOffset(0,27),Size=UDim2.new(1,0,0,34),BackgroundTransparency=1})
                local single=compactButton(row,"Collect selected",function()
                    local entry=current=="Booth" and boothRestocking and panelData.Restock and panelData.Restock[id]
                    if restockReady(entry) then remote:FireServer("RestockBooth",id) end
                end)
                single.Size=UDim2.new(.45,-3,1,0)
                local batch=compactButton(row,"Restock category",function()
                    if current=="Booth" and boothRestocking and category and restockCategoryReady(panelData,category)>0 then remote:FireServer("RestockBoothCategory",category) end
                end)
                batch.Size=UDim2.new(.55,-3,1,0) batch.Position=UDim2.new(.45,3,0,0)
                if id then table.insert(restockButtons,{Button=single,Id=id,Compact=true}) else stockButtonState(single,"Select an item",false) end
                if category then table.insert(restockButtons,{Button=batch,Category=category,Compact=true}) else stockButtonState(batch,"No category",false) end
                updateRestockButtons()
            else
                local entry=id and data.Listings and data.Listings[id]
                local offer=id and data.Offers and data.Offers[id]
                local enabled=id and (state.Inventory[id] or 0)>0 and offer and offer.CanList==true
                local f=actionArea(132)
                titleAt(f,id and config.Items[id].Name or "Select merchandise",0,21,colors.Ink)
                titleAt(f,id and (not enabled and (offer and offer.Blocked or "Out of stock") or offer.NPCMax and offer.NPCMax>0 and ("Price per item · NPC max $"..offer.NPCMax) or "Price per item") or "Select a row above",21,16,colors.Muted)
                local row=make("Frame",f,{Position=UDim2.fromOffset(0,41),Size=UDim2.new(1,0,0,34),BackgroundTransparency=1})
                if id then
                    local price=make("TextBox",row,{Size=UDim2.new(.27,-3,1,0),Text=boothPrices[id] or tostring(entry and entry.Price or suggest(id)),ClearTextOnFocus=false,
                        TextSize=15,Font=Enum.Font.GothamMedium,TextColor3=colors.Ink,BackgroundColor3=colors.Surface,PlaceholderText="Price ($)"})
                    corner(price)
                    price.Focused:Connect(function() boothEditing=id end)
                    price.FocusLost:Connect(function() if boothEditing==id then boothEditing=nil end end)
                    price:GetPropertyChangedSignal("Text"):Connect(function() boothPrices[id]=price.Text end)
                    local save=compactButton(row,entry and "Save price" or "List item",function()
                        local n=tonumber(price.Text)
                        if n and n%1==0 and n>=1 and n<=config.Booth.MaxPrice then
                            boothEditing=nil boothPrices[id]=nil remote:FireServer("ListBooth",id,n)
                        else notice("Enter a valid whole-dollar price.") end
                    end,enabled==true)
                    save.Position=UDim2.new(.27,3,0,0) save.Size=UDim2.new(.43,-6,1,0)
                    local remove=compactButton(row,"Delist",function() boothEditing=nil boothPrices[id]=nil remote:FireServer("ListBooth",id,0) end,entry~=nil)
                    remove.Position=UDim2.new(.7,3,0,0) remove.Size=UDim2.new(.3,-3,1,0)
                end
                titleAt(f,category and (category.."  ·  "..(group and group.Listed or 0).."/"..config.Booth.MaxListings.." listings") or "Choose a category",77,19)
                footerStrip(f,96,{
                    {"List category",function() boothEditing=nil remote:FireServer("ListBoothCategory",category) end,group~=nil and group.Listable>0},
                    {"Clear category",function() boothEditing=nil remote:FireServer("ClearBoothCategory",category) end,group~=nil and group.Listed>0},
                })
            end
        else
            label(content,data.Owner.."'s stand",40,16,colors.Accent)
            local ids={}
            for id in pairs(data.Listings) do if config.Items[id] then table.insert(ids,id) end end
            table.sort(ids)
            if #ids==0 then label(content,"The owner hasn't listed anything yet.",48,15,colors.Muted) end
            for _,id in ipairs(ids) do
                local entry=data.Listings[id]
                label(content,config.Items[id].Name.." • "..(entry.Stock>0 and (entry.Stock.." in stock") or "Sold out"),38,15)
                button(content,"Buy for $"..entry.Price,function() remote:FireServer("BuyBooth",id,entry.Price) end,
                    state.PeerEnabled and entry.Stock>0 and state.Money>=entry.Price,true)
            end
            if not state.PeerEnabled then label(content,"Player checkout disabled or unavailable for your account.",55,14,colors.Muted) end
        end
    elseif current=="Machine" then
        header.Text=data.Name
        clawTimer=nil view.ClawStatus=nil view.ClawMove=nil view.ClawHold=nil view.ClawDirections={}
        fitPanel()
        local function send(action,fields)
            if current~="Machine" or panelData~=data or machinePending==data.Session then return end
            machinePending=data.Session
            local request=fields or {}
            request.Session=data.Session request.Action=action
            remote:FireServer("MachineAction",request)
            -- Reopen via the physical prompt if a response is lost.
            local sent=data.Session
            task.delay(3,function()
                if machinePending==sent then machinePending=nil end
            end)
        end
        if data.Vacant then
            label(content,"Owned machines: "..data.OwnedCount.."/"..data.MaxOwned,34,16,colors.Accent)
            if #data.Stored>0 then
                label(content,"Redeploy a stored machine for free",42,16)
                for _,m in ipairs(data.Stored) do
                    button(content,m.Name.." • "..m.Type.." • "..m.Stock.." in stock",function() send("Deploy",{Id=m.Id}) end)
                end
            end
            label(content,"Buy a new machine",38,18,colors.Accent)
            for _,m in ipairs(data.Types) do
                button(content,m.Name.." • $"..m.Cost..(m.Ready and "" or " • not configured"),function() send("BuyMachine",{Kind=m.Id,Price=m.Cost}) end,
                    m.Ready and state.Money>=m.Cost and data.OwnedCount<data.MaxOwned,true)
            end
            label(content,"Machine ownership, design and stock are saved. Start with an empty machine, then restock and set prices.",62,15,colors.Muted)
        elseif not data.Available then
            label(content,"Machine is temporarily unavailable.",50,16)
            button(content,"Refresh",function() send("Refresh") end)
        elseif data.Attempt then
            local a=data.Attempt
            header.Text="Claw controls"
            clawTimer=label(content,"",23,13,colors.Muted)
            view.ClawStatus=label(content,a.Status or "Aim at a prize",38,15,colors.Accent)
            if a.Phase=="Aim" then
                local function move(x,z)
                    if current~="Machine" or panelData~=data or machinePending==data.Session then return end
                    if os.clock()-(view.ClawMoveAt or 0)<.21 then return end
                    view.ClawMoveAt=os.clock()
                    remote:FireServer("MachineAction",{Session=data.Session,Action="MoveClaw",Attempt=a.Id,X=x,Z=z})
                end
                view.ClawMove=move
                local controls=make("Frame",content,{Size=UDim2.new(1,0,0,48),BackgroundTransparency=1})
                make("UIGridLayout",controls,{CellSize=UDim2.new(.25,-4,1,0),CellPadding=UDim2.fromOffset(5,0),FillDirectionMaxCells=4})
                local function direction(text,x,z)
                    local b=button(controls,text,nil)
                    local rec={X=x,Z=z,Button=b}
                    view.ClawDirections[b]=rec
                    b.InputBegan:Connect(function(input)
                        if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then
                            view.ClawHold={Input=input,Direction=rec,At=os.clock()+.28}
                        end
                    end)
                    b.Activated:Connect(function()
                        if current~="Machine" or panelData~=data then return end
                        if not rec.Repeated then move(x,z) end
                        rec.Repeated=false
                    end)
                    return b
                end
                local first=direction("←",-1,0)
                direction("↑",0,1)
                direction("↓",0,-1)
                direction("→",1,0)
                if UIS.PreferredInput==Enum.PreferredInput.Gamepad then
                    task.defer(function()
                        if current=="Machine" and panelData==data and first.Parent then game:GetService("GuiService").SelectedObject=first end
                    end)
                end
                button(content,"Drop claw",function() send("DropClaw",{Attempt=a.Id}) end,true,true)
                if UIS.PreferredInput==Enum.PreferredInput.KeyboardAndMouse then
                    label(content,"Arrow keys also move the claw.",22,12,colors.Muted)
                end
                label(content,"Only pay if the prize reaches the chute.",28,13,colors.Muted)
            else
                label(content,a.Phase=="Checkout" and "Completing checkout…" or "Watch the claw grab and deliver your prize.",46,15,colors.Ink)
            end

        elseif data.Owns then
            label(content,data.Stock.."/"..data.Capacity.." stock • "..data.Sold.." sold • $"..data.Revenue.." lifetime revenue",48,16,colors.Green)
            if data.Busy then label(content,"A customer is using this machine. Refresh when finished.",55,15,colors.Muted) end
            local tabs=make("Frame",content,{Size=UDim2.new(1,0,0,42),BackgroundTransparency=1})
            make("UIGridLayout",tabs,{CellSize=UDim2.new(1/3,-5,1,0),CellPadding=UDim2.fromOffset(5,0),FillDirectionMaxCells=3})
            button(tabs,"Stock",function() machineTab="Stock" machineChoice=nil render() end)
            button(tabs,"Design",function() machineTab="Design" render() end)
            button(tabs,"Settings",function() machineTab="Settings" render() end)
            if machineTab=="Design" then
                label(content,"Preset brands",34,17,colors.Accent)
                for id,name in pairs(config.Machines.Brands) do
                    button(content,name,function() send("Brand",{Value=id}) end,not data.Busy)
                end
                label(content,"Or create your own brand (filtered)",38,16)
                local brand=""
                field("",function(v) brand=v end)
                button(content,"Apply custom name",function() send("CustomBrand",{Value=brand}) end,not data.Busy)
                if data.HasColorAreas then
                label(content,"Machine colors",36,17,colors.Accent)
                for id,scheme in pairs(config.Machines.Palettes) do
                    local b=button(content,scheme.Name..(data.Palette==id and " • Selected" or ""),function() send("Palette",{Value=id}) end,not data.Busy)
                    b.BackgroundColor3=Color3.fromRGB(table.unpack(scheme.Main))
                end
                label(content,"Custom body and accent colors (hex)",40,16)
                local scheme=config.Machines.Palettes[data.Palette] or config.Machines.Palettes.cherry
                local main=data.CustomMain or string.format("%02X%02X%02X",table.unpack(scheme.Main))
                local accent=data.CustomAccent or string.format("%02X%02X%02X",table.unpack(scheme.Accent))
                label(content,"Body color",25,14) field("#"..main,function(v) main=v end)
                label(content,"Accent color",25,14) field("#"..accent,function(v) accent=v end)
                button(content,"Apply custom colors",function() send("CustomColors",{Main=main,Accent=accent}) end,not data.Busy)
                end
                label(content,"Approved logo designs",36,17,colors.Accent)
                for id,logo in pairs(config.Machines.Logos) do
                    button(content,logo.Name..(data.Logo==id and " • Selected" or ""),function() send("Logo",{Value=id}) end,not data.Busy)
                end
            elseif machineTab=="Settings" then
                label(content,"Pack up to store this machine, including all unsold products. Redeploy it at an empty compatible location for free.",82,15)
                button(content,"Pack up machine",function() send("Pack") end,not data.Busy)
            else
                local chosen,line
                for _,item in ipairs(data.Catalog) do if item.Id==machineChoice then chosen=item end end
                for _,listing in ipairs(data.Listings) do if listing.Id==machineChoice then line=listing end end
                if machineChoice and (chosen or line) then
                    button(content,"‹ All products",function() machineChoice=nil render() end)
                    label(content,(chosen and chosen.Name or line.Name),38,19,colors.Accent)
                    label(content,(line and line.Code and "Slot "..line.Code.." • " or "").."Machine stock: "..(line and line.Stock or 0).." • In inventory: "..(state.Inventory[machineChoice] or 0),38,15)
                    if chosen then label(content,"NPCs pay up to $"..chosen.Demand..(chosen.Allowed and "" or " • Merchandise permit required"),40,15,colors.Muted) end
                    local quantity="1"
                    label(content,"Units to add or withdraw",26,14)
                    field("1",function(v) quantity=v end)
                    local function stock(action)
                        local n=tonumber(quantity)
                        if n and n%1==0 and n>=1 and n<=config.Machines.MaxStock then send(action,{Id=machineChoice,Quantity=n})
                        else notice("Enter a whole-number quantity.") end
                    end
                    if chosen then
                        button(content,"Stock from inventory",function() stock("StockInventory") end,not data.Busy and chosen.Allowed and chosen.Inventory>0)
                        if chosen.Wholesale then
                            button(content,"Buy wholesale • $"..chosen.Wholesale.." per unit",function() stock("StockWholesale") end,
                                not data.Busy and chosen.Allowed and state.Money>=chosen.Wholesale,true)
                        end
                    end
                    if line then
                        button(content,"Withdraw stock",function() stock("Withdraw") end,not data.Busy and line.Stock>0)
                        if chosen then
                            local price=tostring(line.Price)
                            label(content,"Price per "..(data.Type=="Claw" and "successful grab" or "item"),30,15)
                            field(price,function(v) price=v end)
                            button(content,"Set selling price",function()
                                local n=tonumber(price)
                                if n and n%1==0 and n>=1 and n<=config.Machines.MaxPrice then send("Price",{Id=machineChoice,Price=n})
                                else notice("Enter a valid whole-dollar price.") end
                            end,not data.Busy)
                        end
                        button(content,"Remove empty listing",function() send("Remove",{Id=machineChoice}) end,not data.Busy and line.Stock==0)
                    end
                else
                    label(content,"Stock and pricing",35,17,colors.Accent)
                    if data.Restock then
                        local q=data.Restock
                        local title=q.Quantity>0 and ("Restock all • +"..q.Quantity.." • $"..q.Cost) or (data.Stock>=data.Capacity and "Machine fully stocked" or "No restock supply")
                        if q.FromInventory>0 then title=title.." • "..q.FromInventory.." from inventory" end
                        button(content,title,function() send("RestockAll") end,not data.Busy and q.Quantity>0 and q.Affordable,true)
                        if not q.Affordable then label(content,"Not enough cash for a full restock.",30,13,colors.Muted) end
                    end
                    label(content,"Items in your inventory that fit this machine, plus available wholesale supply.",44,13,colors.Muted)
                    local listed={}
                    for _,v in ipairs(data.Listings) do
                        listed[v.Id]=true
                        button(content,(v.Code and v.Code.."  •  " or "")..v.Name.." • "..v.Stock.." in stock • $"..v.Price,function() machineChoice=v.Id render() end)
                    end
                    for _,v in ipairs(data.Catalog) do
                        if not listed[v.Id] then
                            button(content,"+ "..v.Name..(v.Allowed and "" or " • permit needed"),function() machineChoice=v.Id render() end)
                        end
                    end
                end
            end
            button(content,"Refresh machine",function() send("Refresh") end)
        else
            label(content,data.Owner and ("Operated by "..data.Owner) or "Convention-operated machine",36,15,colors.Muted)
            if data.Type=="Claw" then
                label(content,data.ClawReady and ("Move the claw over a prize. Misses are free."..((data.VisiblePrizes or 0)>0 and " "..data.VisiblePrizes.." on display." or "")) or "Claw mechanism not installed.",48,15)
                local canPlay=false
                for _,line in ipairs(data.Listings) do
                    if line.Valid and line.Stock>0 and state.Money>=line.Price and (state.Inventory[line.Id] or 0)<config.MaxItemCount then canPlay=true break end
                end
                button(content,"Play claw machine",function() send("StartClaw") end,
                    canPlay and data.ClawReady and (data.VisiblePrizes or 0)>0 and not data.Busy and not data.PeerBusy and (not data.Owner or data.PeerEnabled),true)
            end
            if data.Owner and not data.PeerEnabled then label(content,"Player-machine checkout disabled or unavailable for your account.",54,15,colors.Muted) end
            if data.Busy then label(content,"Another customer is currently using this machine.",42,15,colors.Muted) end
            if data.PeerBusy then label(content,"The owner or customer is working or hosting a panel. Refresh shortly.",48,15,colors.Muted) end
            if #data.Listings==0 then label(content,"No products stocked yet.",42,15,colors.Muted) end
            for _,line in ipairs(data.Listings) do
                local text=line.Name.." • $"..line.Price..(line.Stock>0 and " • "..line.Stock.." left" or " • SOLD OUT")
                if not line.Valid then text=text.." • Unavailable" end
                if data.Type=="Claw" then label(content,text,35,14,line.Valid and colors.Ink or colors.Muted)
                else
                    button(content,text,function() send("Purchase",{Id=line.Id,Price=line.Price}) end,
                        not data.Busy and not data.PeerBusy and line.Valid and line.Stock>0 and state.Money>=line.Price and (not data.Owner or data.PeerEnabled)
                        and (state.Inventory[line.Id] or 0)<config.MaxItemCount,true)
                end
            end
            button(content,"Refresh stock",function() send("Refresh") end)
        end
        if UIS.PreferredInput==Enum.PreferredInput.Gamepad and not data.Attempt then
            task.defer(function()
                if current~="Machine" or panelData~=data then return end
                local gs=game:GetService("GuiService")
                if gs.SelectedObject and gs.SelectedObject:IsDescendantOf(panel) and gs.SelectedObject.Visible then return end
                for _,obj in ipairs(content:GetDescendants()) do
                    if obj:IsA("GuiButton") and obj.Active and obj.Selectable and obj.Visible then gs.SelectedObject=obj return end
                end
                gs.SelectedObject=close
            end)
        end
    elseif current=="Job" then
        header.Text=data.Name
        jobTimer=nil jobFill=nil jobGate=nil jobTimingLabel=nil
        local rows={}
        -- Large-display focus navigation must also be readable from a TV.
        -- Small phones retain larger tap targets instead of a shrunk desktop UI.
        local factor=gui.AbsoluteSize.Y>=700 and 1.2 or 1
        if factor>1 then header.TextSize=22 end
        local function jobLabel(txt,h,size,color)
            return label(content,txt,math.ceil(h*factor),math.ceil(size*factor),color)
        end
        local function send(action)
            if current~="Job" or panelData~=data then return end
            local t=workspace:GetServerTimeNow()
            if action=="Next order" and t<data.NextAt then return end
            if action=="Serve" and t<data.ReadyAt then return end
            if os.clock()-jobLastSent<config.Jobs.ActionInterval+0.08 then return end
            jobLastSent=os.clock()
            remote:FireServer("JobAction",{Shift=data.Shift,Order=data.Order,Revision=data.Revision,Action=action})
        end
        local function action(txt,key,callback)
            local b=button(content,txt,callback)
            b.Size=UDim2.new(1,0,0,math.ceil(48*factor)) b.TextSize=math.ceil(15*factor)
            rows[#rows+1]={{Button=b,Key=key}}
            return b
        end
        if not data.Order then
            jobLabel(data.Status,46,17,colors.Ink)
            jobLabel("Orders arrive automatically. Stay near the workstation.",42,14,colors.Muted)
            jobGate=button(content,data.Automatic and "Next customer arriving…" or "Take next order",function() send("Next order") end)
            if not data.Automatic then rows[#rows+1]={{Button=jobGate,Key="next"}}
            else jobGate.Selectable=false end
            action("End shift","end",closePanel)
        else
            -- Actions/ticket precede the pay summary, even on a short phone.
            -- Timing controls are immediately reachable without scrolling.
            if data.Mode=="Timing" then
                jobLabel(data.EquipmentLabel or data.Prompt,25,16,colors.Accent)
                jobTimingLabel=jobLabel("Wait for the green zone…",26,15,colors.Muted)
                local timing=data.Timing
                local scale=timing.Max+0.3
                local meter=make("Frame",content,{Size=UDim2.new(1,0,0,26),BackgroundColor3=colors.Surface,ClipsDescendants=true})
                corner(meter,5)
                make("Frame",meter,{Position=UDim2.fromScale(timing.Min/scale,0),Size=UDim2.fromScale((timing.Max-timing.Min)/scale,1),
                    BackgroundColor3=colors.Green,BorderSizePixel=0})
                jobFill=make("Frame",meter,{AnchorPoint=Vector2.new(0.5,0),Position=UDim2.fromScale(0,0),Size=UDim2.new(0,5,1,0),
                    BackgroundColor3=colors.Ink,BorderSizePixel=0,ZIndex=2})
                action(timing.Action,"timing",function() send(timing.Action) end)
                jobLabel(data.Item,28,16,colors.Accent)
                jobLabel(data.Ticket,46,14)
            else
                jobLabel(data.Item,26,16,colors.Accent)
                jobLabel(data.Ticket,48,14)
                jobLabel(data.EquipmentLabel and data.EquipmentLabel.."  •  "..(data.Prompt or "Serve") or data.Prompt or "Serve order",30,15,colors.Ink)
                if data.Mode=="Serve" then
                    jobGate=action("Serve order","serve",function() send("Serve") end)
                else
                    if data.Mode=="Count" then
                        local lines={}
                        for _,option in ipairs(data.Options) do
                            if data.Needs[option] then
                                table.insert(lines,option.." "..(data.Added[option] or 0).."/"..data.Needs[option])
                            end
                        end
                        jobLabel(table.concat(lines,"   •   "),math.max(32,math.ceil(#lines/2)*22),14,colors.Green)
                    end
                    local columns=#data.Options<=3 and #data.Options or 2
                    local choices=make("Frame",content,{Size=UDim2.new(1,0,0,math.ceil(#data.Options/columns)*(math.ceil(48*factor)+6)-6),BackgroundTransparency=1})
                    make("UIGridLayout",choices,{CellSize=UDim2.new(1/columns,-5,0,math.ceil(48*factor)),CellPadding=UDim2.fromOffset(6,6),
                        FillDirectionMaxCells=columns,SortOrder=Enum.SortOrder.LayoutOrder})
                    for i,option in ipairs(data.Options) do
                        local b=button(choices,option,function() send(option) end)
                        b.LayoutOrder=i b.TextSize=math.ceil(15*factor)
                        local row=math.ceil(i/columns)
                        rows[row]=rows[row] or {}
                        table.insert(rows[row],{Button=b,Key=option})
                    end
                end
            end
            jobTimer=jobLabel("",24,14,colors.Accent)
            jobLabel("Step "..data.Step.."/"..data.TotalSteps.."  •  $"..data.Pay.." + $"..(data.Tip+(data.StreakBonus or 0)).." bonus  •  Mistakes "..data.Mistakes.."/"..data.MaxMistakes,34,14)
            jobLabel(data.Status,32,14,data.Mistakes>0 and colors.Accent or colors.Muted)
        end
        jobLabel("Served "..data.Served.."  •  Shift earnings $"..data.Earned..((data.Streak or 0)>1 and ("  •  Streak "..data.Streak) or ""),28,14,colors.Green)
        local ok,err=pcall(function()
            if not view.JobControls then
                local module=assert(script.Parent:FindFirstChild("JobControls"),"JobControls not synced")
                view.JobControls=require(module).new(panel,content,close,closePanel)
            end
            view.JobControls:apply(rows,data.Shift..":"..tostring(data.Order)..":"..tostring(data.Step))
        end)
        if not ok and not view.JobControlsWarned then view.JobControlsWarned=true warn("[WCE Job] Controller navigation: "..tostring(err)) end
    elseif current=="PanelHost" then
        header.Text="Convention panels"
        local rows={}
        local function addRow(b,key)
            rows[#rows+1]={{Button=b,Key=key}}
            b.Size=UDim2.new(1,0,0,44)
        end
        local function addStrip(frame,key)
            local candidates={}
            for _,b in ipairs(frame:GetChildren()) do
                if b:IsA("TextButton") and b.Active then candidates[#candidates+1]=b end
            end
            table.sort(candidates,function(a,b) return a.Position.X.Scale<b.Position.X.Scale end)
            local entries={}
            for i,b in ipairs(candidates) do entries[#entries+1]={Button=b,Key=key..i} end
            frame.Size=UDim2.new(1,0,0,44)
            if #entries>0 then rows[#rows+1]=entries end
        end
        local function focus()
            local ok,err=pcall(function()
                if not view.JobControls then
                    view.JobControls=require(assert(script.Parent:FindFirstChild("JobControls"),"JobControls not synced")).new(panel,content,close,closePanel)
                end
                view.JobControls:apply(rows,"panel-directory")
            end)
            if not ok and not view.PanelControlsWarned then view.PanelControlsWarned=true warn("[WCE Panel] Controller navigation: "..tostring(err)) end
        end
        addRow(button(content,"Convention calendar",function()
            view.ConventionCalendar=nil
            open("ConventionCalendar",{})
            remote:FireServer("ConventionCalendar")
        end),"calendar")
        local rooms=data.Rooms or {}
        if #rooms==0 then
            label(content,"No panel rooms are configured in this server yet.",46,15,colors.Muted)
            focus() return
        end
        local chosen
        for _,r in ipairs(rooms) do if r.Id==view.PanelRoom then chosen=r break end end
        if not chosen then
            for _,r in ipairs(rooms) do if r.Id==data.Preferred then chosen=r break end end
            chosen=chosen or rooms[1] view.PanelRoom=chosen.Id
        end
        label(content,"1. Choose a room",24,14,colors.Accent)
        for _,r in ipairs(rooms) do
            local row=selectRow(r.Id,r.Name,r.Busy and (r.Here and "Occupied · here" or "Occupied") or
                r.Here and "Available · here" or ("Free · "..tostring(r.Distance or "—").." studs"),
                chosen.Id==r.Id,function() view.PanelRoom=r.Id render() end,r.Busy and colors.Muted or r.Here and colors.Green or nil)
            addRow(row.Parent,"room:"..r.Id)
        end
        if chosen.Busy then
            label(content,chosen.Topic.."  ·  "..chosen.Host,42,15,colors.Ink)
            label(content,(chosen.Gathering and "Audience gathering" or "In progress").." · "..audienceText(chosen),32,12,colors.Muted)
            local f=actionArea(76)
            titleAt(f,chosen.Here and "You attend automatically while inside." or "Enter the selected room to attend automatically.",0,24,colors.Muted)
            addStrip(footerStrip(f,26,{
                {chosen.Here and "Return to panel" or "Find room",function()
                    if chosen.Here then closePanel() else guideToPanel(chosen) end
                end,true},
                {view.PanelGuide and "Clear marker" or "Choose another room",function()
                    if view.PanelGuide then clearPanelGuide() render() else notice("Select an available room above.") end
                end,true},
            }),"busy")
            focus() return
        end
        label(content,"2. Choose a topic",24,14,colors.Accent)
        local choices={}
        if not view.PanelMode then view.PanelMode="Certification" end
        addStrip(strip(content,{
            {"Certification",function() view.PanelMode="Certification" view.PanelTopic=nil render() end,true,view.PanelMode=="Certification"},
            {"Ordinary",function() view.PanelMode="Ordinary" view.PanelTopic=nil render() end,true,view.PanelMode=="Ordinary"},
            {"Absurd panels",function() view.PanelMode="Absurd" view.PanelTopic=nil render() end,true,view.PanelMode=="Absurd"},
        }),"mode")
        if view.PanelMode=="Certification" then
        for _,id in ipairs(certificationIds()) do
            local permit=config.Permits[id]
            local status,canApply=permitStatus(id)
            table.insert(choices,{Key="permit:"..id,Name=permitName(id),Permit=id,Index=1,Meta=status,CanApply=canApply,TopicName=permit.Topic.Name})
        end
        else
        for index,topic in ipairs(config.Panel.Topics) do
            if (topic.Entertainment==true)==(view.PanelMode=="Absurd") then
                table.insert(choices,{Key="topic:"..index,Name=topic.Name,Index=index,Meta="+$"..config.Panel.Reward,Description=topic.Description,Entertainment=topic.Entertainment})
            end
        end
        end
        local topic
        for _,option in ipairs(choices) do if option.Key==view.PanelTopic then topic=option break end end
        topic=topic or choices[1]
        if topic then view.PanelTopic=topic.Key end
        for _,option in ipairs(choices) do
            local row=selectRow(option.Key,option.Name,option.Meta,topic and topic.Key==option.Key,
                function() view.PanelTopic=option.Key render() end,option.Permit and colors.Green or nil)
            addRow(row.Parent,option.Key)
        end
        if view.PanelLastResult then
            label(content,"Last panel: "..view.PanelLastResult.Headline,37,12,view.PanelLastResult.Success and colors.Green or colors.Muted)
        end
        if topic and topic.Entertainment then label(content,topic.Description or "",66,13,colors.Ink) end
        local f=actionArea(topic and topic.Entertainment and 100 or 116)
        local pid=topic and topic.Permit
        local status=pid and state.Permits[pid]
        local needs=pid~=nil and status~="Pending"
        titleAt(f,topic and (pid and topic.TopicName or ("Reward: $"..config.Panel.Reward.." for a successful panel")) or "Select a topic",0,24,colors.Ink)
        titleAt(f,needs and topic.Meta or data.Blocked or (chosen.Here and "Ready. No fee to host." or "Enter "..chosen.Name.." to start."),25,20,(needs or data.Blocked) and colors.Muted or colors.Green)
        if not (topic and topic.Entertainment) then titleAt(f,config.Panel.Rounds.." interactive demonstrations · Equipment loaned when needed",45,17,colors.Muted) end
        addStrip(footerStrip(f,topic and topic.Entertainment and 48 or 65,{
            {needs and (status=="Granted" and "Already certified" or "Apply · $"..config.Permits[pid].Fee) or (chosen.Here and "Start panel" or "Find room"),function()
                if needs then
                    if topic.CanApply then remote:FireServer("ApplyOnlinePermit",pid) end
                elseif not chosen.Here then guideToPanel(chosen)
                elseif topic then remote:FireServer("StartPanel",topic.Index,topic.Permit,chosen.Id) end
            end,(needs and topic.CanApply==true) or (not needs and (not chosen.Here or chosen.CanHost and topic~=nil))},
            {view.PanelGuide and "Clear marker" or "Refresh",function()
                if view.PanelGuide then clearPanelGuide() render() else remote:FireServer("PanelDirectory",chosen.Id,"Refresh") end
            end,true}
        }),"action")
        focus()

    end
end
travelButton.Activated:Connect(function()
    if not loaded or activeRound then return end
    if current=="Travel" then closePanel() else open("Travel",{}) end
end)
do
    local function toggleMenu(kind,source)
        if kind~="Inventory" and kind~="Settings" and kind~="Trade" and kind~="RobuxShop" and kind~="Map" and kind~="ConventionCalendar" then return end
        if kind~="Settings" and kind~="Map" and not loaded then notice("Your account is loading.") return end
        if activeRound then notice("Finish your demonstration first.") return end
        if (kind=="Map" or kind=="ConventionCalendar") and (current=="Job" or current=="Machine" or placement) then
            notice("Finish or close your current activity first.") return
        end
        local ok,err=pcall(function()
            if kind=="Trade" then
                if panel.Visible and (current=="Offer" or current=="Trade") then closePanel()
                elseif pendingOffer then open("Trade",pendingOffer)
                elseif state.PeerEnabled then
                    selectedBuyer=nil draft={Give={Cash="0",Items={}},Want={Cash="0",Items={}}} open("Offer",{})
                else notice("Player trading is not available right now.") end
            elseif current==kind and panel.Visible then closePanel()
            else
                open(kind,{})
                if kind=="RobuxShop" then remote:FireServer("Monetization","Open") end
                if kind=="ConventionCalendar" then remote:FireServer("ConventionCalendar") end
            end
        end)
        if not ok then
            warn("[WCE Menu] "..kind.." failed via "..source..": "..tostring(err))
            notice("The menu could not open. See Studio Output for details.")
            return
        end
        if RunService:IsStudio() then
            print("[WCE Menu] "..kind..(panel.Visible and current==kind and " opened" or " closed").." via "..source)
        end
    end
    player.CharacterRemoving:Connect(function() if current=="Map" or current=="ConventionCalendar" then closePanel() end end)
    inventoryButton.Activated:Connect(function() toggleMenu("Inventory","hub") end)
    playerGui:SetAttribute("WCE_TopbarInventory",false)
    do
        local cas=game:GetService("ContextActionService")
        cas:BindActionAtPriority("WCE_ConventionCalendarToggle",function(_,inputState)
            if UIS:GetFocusedTextBox() or game:GetService("GuiService").MenuIsOpen
                or playerGui:GetAttribute("WCE_MenuOpen") and current~="ConventionCalendar" then return Enum.ContextActionResult.Pass end
            if inputState==Enum.UserInputState.Begin then toggleMenu("ConventionCalendar","shortcut") end
            return Enum.ContextActionResult.Sink
        end,false,Enum.ContextActionPriority.High.Value+100,Enum.KeyCode.C,Enum.KeyCode.DPadRight)
    end
    task.defer(function()
        local ok,binder=pcall(function()
            local module=script.Parent:WaitForChild("MenuControls",5)
            assert(module,"MenuControls not synced")
            return require(module).bind(playerGui,game:GetService("GuiService"),UIS,
                game:GetService("ContextActionService"),toggleMenu)
        end)
        if not ok then
            warn("[WCE Menu] Topbar binding failed: "..tostring(binder))
            -- Keep I and the original inventory button usable in a partial sync.
            playerGui:SetAttribute("WCE_TopbarInventory",false)
            UIS.InputBegan:Connect(function(input)
                if input.KeyCode==Enum.KeyCode.I and not UIS:GetFocusedTextBox() and not game:GetService("GuiService").MenuIsOpen then
                    toggleMenu("Inventory","fallback keyboard")
                end
            end)
            return
        end
        task.delay(12,function()
            if not binder.isBound() then
                warn("[WCE Menu] Authored controls missing; check StarterGui.WCE_Topbar and WCE_InventoryDock. Hub and I remain available.")
            end
        end)
    end)
    local function equalRow(buttons)
        local n=#buttons
        for i,b in ipairs(buttons) do
            b.Position=UDim2.new((i-1)/n,2,0,0)
            b.Size=UDim2.new(1/n,-4,1,0)
        end
    end
    local function topbar()
        local ready=playerGui:GetAttribute("WCE_TopbarInventory")==true
        inventoryButton.Visible=not ready
        equalRow(ready and {panelsButton,businessButton} or {inventoryButton,panelsButton,businessButton})
        equalRow(guideButton.Visible and {guideButton,attendanceButton} or {attendanceButton})
        equalRow({travelButton,view.RigButton})
        for _,r in ipairs({menuRow,links,footer}) do r.Size=UDim2.new(1,0,0,34) end
    end
    playerGui:GetAttributeChangedSignal("WCE_TopbarInventory"):Connect(topbar)
    topbar()
end
local folder=make("Folder",workspace,{Name="WCE_LocalCash_"..player.UserId})
view.CashFeel=require(script.Parent.CashFeel).new(drops,not config.TransactionFeel or config.TransactionFeel.Enabled)
local function removeDrop(id) view.CashFeel:remove(id) end
local warnedMissingCash=false
local function addDrop(data)
    if drops[data.Id] then return end
    -- Only an invisible positioning anchor: NEVER render a replacement green bill.
    local anchor=make("Part",folder,{Name="Cash_"..data.Id,Size=Vector3.new(1.6,0.13,0.85),
        CFrame=CFrame.new(data.Position)*CFrame.Angles(0,math.random()*math.pi*2,0),
        Anchored=true,CanCollide=false,CanQuery=false,CanTouch=false,Transparency=1})
    drops[data.Id]=anchor
    local assets=shared:WaitForChild("Assets",5)
    local template=assets and assets:WaitForChild("MoneyBill",5)
    if drops[data.Id]~=anchor then return end -- expired/collected while art replicated
    if not template or template:GetAttribute("WCE_SourceAssetId")~=37885243 or template:GetAttribute("WCE_AssetRevision")~=2
        or not template.Archivable or not (template:IsA("Model") or template:IsA("BasePart")) then
        removeDrop(data.Id)
        if not warnedMissingCash then
            warnedMissingCash=true warn("[WCE Exact Assets] MoneyBill 37885243 missing on client; no substitute drawn.")
        end
        return
    end
    local visual=template:Clone()
    if not visual then removeDrop(data.Id) return end
    for _,desc in ipairs(visual:GetDescendants()) do
        if desc:IsA("LuaSourceContainer") or desc:IsA("ProximityPrompt") then desc:Destroy() end
        if desc:IsA("BasePart") then desc.Anchored=true desc.CanCollide=false desc.CanQuery=false desc.CanTouch=false end
    end
    if visual:IsA("Model") then
        local box,size=visual:GetBoundingBox()
        visual:PivotTo(anchor.CFrame*CFrame.new(0,math.max(0,size.Y/2-.065),0)*box:ToObjectSpace(visual:GetPivot()))
    else
        visual.Anchored=true visual.CanCollide=false visual.CanQuery=false visual.CanTouch=false
        visual:PivotTo(anchor.CFrame*CFrame.new(0,math.max(0,visual.Size.Y/2-.065),0))
    end
    visual.Parent=anchor
    view.CashFeel:attach(data.Id,visual)
end
-- Contextual action: centered low, visible and away from the merchandise.
-- Keyboard F and mobile/controller button still use native ProximityPrompt
-- validation. E / click a highlighted sample equips it without opening a menu.
do
    local PPS=game:GetService("ProximityPromptService")
    local shown={}
    local chosen
    local manage=compactButton(gui,"",function()
        if view.RoomContext and view.RoomContext.Available then
            requestPanels(false,view.RoomContext.Id)
        elseif chosen and chosen.Parent and chosen.Enabled then
            chosen:InputHoldBegin() chosen:InputHoldEnd()
        end
    end)
    manage.AnchorPoint=Vector2.new(.5,1)
    manage.Position=UDim2.new(.5,0,1,config.Hotbar and config.Hotbar.Enabled and -96 or -62)
    manage.Size=UDim2.new(.76,0,0,46)
    make("UISizeConstraint",manage,{MaxSize=Vector2.new(275,46)})
    manage.TextSize=16 manage.BackgroundTransparency=.06 manage.Visible=false
    PPS.PromptShown:Connect(function(prompt)
        if prompt:GetAttribute("WCE_StandPrompt")==true then shown[prompt]=true end
    end)
    PPS.PromptHidden:Connect(function(prompt) shown[prompt]=nil end)
    local highlight=make("Highlight",folder,{Name="WCE_MerchandiseHover",FillTransparency=.78,
        OutlineTransparency=.05,FillColor=colors.Green,OutlineColor=colors.Green,DepthMode=Enum.HighlightDepthMode.Occluded,Enabled=false})
    local selected=nil
    local mouse=player:GetMouse()
    local hint=make("TextButton",gui,{AnchorPoint=Vector2.new(.5,1),Position=UDim2.new(.5,0,1,config.Hotbar and config.Hotbar.Enabled and -148 or -114),
        Size=UDim2.new(.75,0,0,34),BackgroundTransparency=1,TextColor3=colors.Ink,Font=Enum.Font.GothamBold,
        TextSize=15,TextWrapped=true,Visible=false,AutoButtonColor=false})
    make("UIStroke",hint,{Color=Color3.fromRGB(30,0,30),Thickness=1.4})
    local function equipSelected()
        if selected and selected.Parent and not panel.Visible and not activeRound then remote:FireServer(selected:GetAttribute("WCE_DroppedItem") and "DroppedPickup" or "StandPickup",selected) end
    end
    hint.Activated:Connect(equipSelected)
    local function targetSample(part,root)
        local obj=part
        while obj and obj~=workspace do
            if obj:IsA("Model") and obj:GetAttribute("WCE_DroppedItem") then
                local item=config.Items[obj:GetAttribute("WCE_DroppedItem")]
                if item and (root.Position-obj:GetPivot().Position).Magnitude<=config.Drops.ClickRange then return obj,item end
            end
            if obj:IsA("Model") and obj:GetAttribute("WCE_DisplayOwner")==player.UserId then
                local id=obj:GetAttribute("WCE_DisplayItem")
                local item=id and config.Items[id]
                if item and item.GearKind and (root.Position-obj:GetPivot().Position).Magnitude<=14 then return obj,item end
            end
            obj=obj.Parent
        end
    end
    UIS.InputBegan:Connect(function(input,processed)
        if processed or panel.Visible or activeRound or UIS:GetFocusedTextBox() or not selected then return end
        if input.KeyCode==Enum.KeyCode.E or input.KeyCode==Enum.KeyCode.ButtonY then equipSelected()
        elseif input.UserInputType==Enum.UserInputType.MouseButton1 then
            -- Don't trigger an equipped weapon simultaneously with a pickup.
            local char=player.Character
            -- Native ClickDetector handles mouse clicks on physical drops.
            if not selected:GetAttribute("WCE_DroppedItem") and not (char and char:FindFirstChildOfClass("Tool")) then equipSelected() end
        end
    end)
    local nextCheck=0
    RunService.RenderStepped:Connect(function()
        local now=os.clock() if now<nextCheck then return end nextCheck=now+.06
        local char=player.Character local root=char and char:FindFirstChild("HumanoidRootPart")
        chosen=nil local nearest=math.huge
        if root and not panel.Visible and not activeRound then
            for p in pairs(shown) do
                if not p.Parent then shown[p]=nil
                elseif p.Enabled then
                    local parent=p.Parent
                    local pos=parent:IsA("Attachment") and parent.WorldPosition or parent:IsA("BasePart") and parent.Position
                    local d=pos and (root.Position-pos).Magnitude
                    if d and d<nearest then nearest=d chosen=p end
                end
            end
        end
        local roomAction=root and not panel.Visible and not activeRound and view.RoomContext and view.RoomContext.Available
        manage.Visible=roomAction==true or chosen~=nil
        local narrow=gui.AbsoluteSize.X<900
        local lift=narrow and activeRound and 204 or narrow and manage.Visible and 113 or 12
        toast.Position=UDim2.new(1,-12,1,-lift)
        floorNotice.Position=UDim2.new(1,-12,1,-(lift+46))
        if view.ContextActionVisible~=manage.Visible then
            view.ContextActionVisible=manage.Visible
            view.RenderAudience()
        end
        if roomAction then
            manage.Text="Host panel"..(UIS.KeyboardEnabled and " [P]" or "")
        elseif chosen then
            local tablePart=chosen.Parent:IsA("Attachment") and chosen.Parent.Parent or chosen.Parent
            local own=tablePart and tablePart:GetAttribute("WCE_StandOwnerId")==player.UserId
            local text=own and "Manage stand" or chosen.ActionText
            manage.Text=text..(UIS.KeyboardEnabled and " [F]" or UIS.GamepadEnabled and " [X]" or "")
        end
        selected=nil local item
        local cam=workspace.CurrentCamera
        if root and cam and not panel.Visible and not activeRound and not char:GetAttribute("WCE_Ragdolled") then
            local ray
            if UIS.MouseEnabled then
                ray=mouse.UnitRay
            else
                local v=cam.ViewportSize ray=cam:ViewportPointToRay(v.X/2,v.Y/2)
            end
            local params=RaycastParams.new()
            params.FilterType=Enum.RaycastFilterType.Exclude params.FilterDescendantsInstances={char,folder}
            local h=workspace:Raycast(ray.Origin,ray.Direction*60,params)
            if h then selected,item=targetSample(h.Instance,root) end
        end
        highlight.Adornee=selected highlight.Enabled=selected~=nil
        hint.Visible=selected~=nil
        if selected then hint.Text=(UIS.KeyboardEnabled and "[E] " or UIS.GamepadEnabled and "[Y] " or "")..(selected:GetAttribute("WCE_DroppedItem") and "Pick up " or "Equip ")..item.Name end
    end)
end
local function applyAccount(data)
    if gui.Parent~=playerGui or not cash:IsDescendantOf(gui) then return false end
    local previous=loaded and state.Money or nil
    state=data
    loaded=true
    updateHUD()
    placeEarnings()
    if not playerGui:GetAttribute("WCE_AccountSynced") then
        playerGui:SetAttribute("WCE_AccountSynced",true)
        print("[WCE Startup] Account snapshot applied to "..gui.Name)
    end
    -- Contextual rendering and earnings effects are optional. A bad panel
    -- must not prevent acknowledging an already-updated authoritative wallet.
    local ok,err=pcall(function()
        if previous then showEarnings(data.Money-previous) end
        if current=="Booth" then
            if not boothEditing then render() end
        elseif current=="Inventory" or current=="Dealer" or current=="Trade" or current=="Permits" or current=="Shop" or current=="RobuxShop" or current=="PanelHost" or current=="Travel" then render() end
    end)
    if not ok then warn("[WCE HUD] Account display effect recovered: "..tostring(err)) end
    return true
end
function view.renderConventionStatus()
    local data=view.ConventionStatus
    local card=view.EventCard
    if type(data)~="table" then
        if card then card:Destroy() view.EventCard=nil end
        return
    end
    if not card or not card.Parent then
        card=make("Frame",gui,{Name="ConventionEventStatus",AnchorPoint=Vector2.new(.5,0),
            Position=UDim2.new(.5,0,0,45),Size=UDim2.new(.72,0,0,56),BackgroundColor3=colors.Bg,
            BackgroundTransparency=.13,BorderSizePixel=0,Active=false})
        make("UISizeConstraint",card,{MaxSize=Vector2.new(360,56)})
        corner(card)
        local title=label(card,"",24,15,colors.Accent) title.Name="Title" title.TextXAlignment=Enum.TextXAlignment.Center
        local detail=label(card,"",32,13,colors.Ink) detail.Name="Detail" detail.Position=UDim2.fromOffset(0,24)
        detail.TextXAlignment=Enum.TextXAlignment.Center
        view.EventCard=card
    end
    card.Title.Text=data.Title card.Detail.Text=data.Detail
end
function view.calendarSignature(calendar)
    if not calendar then return "" end
    local active=calendar.Active
    local keys={tostring(calendar.Enabled),tostring(calendar.Automatic),calendar.SiteIssue or ""}
    if active then
        for _,key in ipairs({"Id","Phase","Queue","Capacity","Queued","Joined","Round"}) do
            keys[#keys+1]=tostring(active[key])
        end
    end
    for _,slot in ipairs(calendar.Rows or {}) do keys[#keys+1]=slot.Key..":"..slot.DayOffset end
    return table.concat(keys,"|")
end
player.CharacterRemoving:Connect(function() view.ConventionStatus=false view.renderConventionStatus() end)
remote.OnClientEvent:Connect(function(kind,data)
    if kind=="ConventionCalendar" then
        local changed=view.calendarSignature(view.ConventionCalendar)~=view.calendarSignature(data)
        view.ConventionCalendar=data
        if current=="ConventionCalendar" then
            if changed then
                local pos=content.CanvasPosition
                render() content.CanvasPosition=pos
            elseif view.CalendarTimer and view.CalendarTimer.Parent and data.Active then
                local active=data.Active
                view.CalendarTimer.Text="Registration open · "..active.Remaining.."s · "..active.Queue.."/"..active.Capacity.." players"
            end
        end
    elseif kind=="ConventionStatus" then
        view.ConventionStatus=data view.renderConventionStatus()
    elseif kind=="PanelRoomContext" then
        view.RoomContext=data.Id and data or nil
    elseif kind=="PanelAttending" then
        local first=not view.Audience or view.Audience.Id~=data.Id
        if first then notice("Attending: "..data.Topic) end
        view.Audience=data view.RenderAudience()
    elseif kind=="PanelDirectoryUpdate" then
        if current=="PanelHost" then
            local changed=roomSignature(panelData)~=roomSignature(data)
            panelData=data if changed then render() end
        end
    elseif kind=="TravelResult" then
        if current=="Travel" then closePanel() end
    elseif kind=="RigStatus" then
        view.RigPending=data.Busy==true
        view.RigReadyAt=os.clock()+math.max(0,tonumber(data.Remaining) or 0)
        if view.RigPending then view.RigButton.Text="Switching…" else refreshRig() end
    elseif kind=="Monetization" then
        monetizationData=data
        if current=="RobuxShop" then render() end
    elseif kind=="Guide" then
        local initial=guideData==nil
        guideData=data
        if initial then guideShow=not data.Paused and data.Step<6 end
        if data.Step==6 and current=="GuideGoals" then guideShow=false closePanel() end
        guideRefresh()
    elseif kind=="Attendance" then
        attendanceData=data
        if current=="Attendance" then panelData=data render() end
    elseif kind=="HotelSafety" then safeRoom=data updateHUD()
    elseif kind=="Clock" then updateClock(data)
    elseif kind=="FloorCash" then showFloorCash(data)
    elseif kind=="CommerceReceipt" then
        if type(data)=="table" and type(data.Text)=="string" then notice(data.Text,false,true) end
    elseif kind=="CommerceScene" then
        if config.TransactionFeel and config.TransactionFeel.Enabled then
            pcall(function() require(script.Parent.TransactionFeel).scene(playerGui,data) end)
        end
    elseif kind=="Notice" then notice(data)
    elseif kind=="Event" then notice(data,true)
    elseif kind=="Announcement" then announce(data)
    elseif kind=="ElevatorUpdate" then
        if current=="Elevator" and panelData.Token==data.Token then panelData=data render() end
    elseif kind=="ClawStatus" then
        if current=="Machine" and panelData and panelData.Attempt and panelData.Attempt.Id==data.Attempt then
            panelData.Attempt.Status=data.Text
            if view.ClawStatus and view.ClawStatus.Parent then view.ClawStatus.Text=data.Text end
        end
    elseif kind=="MachineUpdate" then
        if current=="Machine" and panelData.Session==data.Previous then
            if panelData.Vacant~=data.Vacant or data.Attempt or panelData.Attempt then content.CanvasPosition=Vector2.zero end
            machinePending=nil panelData=data render()
        end
    elseif kind=="JobOpen" then
        if current=="PanelRound" and activeRound then
            remote:FireServer("JobAction",{Shift=data.Shift,Action="Leave shift"})
        else
            jobLastSent=-math.huge
            open("Job",data)
        end
    elseif kind=="JobUpdate" then
        if current=="Job" and panelData.Shift==data.Shift then
            if panelData.Order~=data.Order or panelData.Step~=data.Step or data.Mode=="Timing" then content.CanvasPosition=Vector2.zero end
            panelData=data render()
        end
    elseif kind=="JobEnded" then
        if current=="Job" and panelData.Shift==data.Shift then
            current=nil panelData=nil panel.Visible=false
        end
        if data.Reason then notice(data.Reason.." Shift earned $"..data.Earned..".") end
    elseif kind=="BoothUpdate" then
        if current=="Booth" and panelData and panelData.StandId==data.StandId then
            restockReceivedAt=os.clock()
            panelData=data
            if not boothEditing then render() end
        end
    elseif kind=="Panel" then
        if current~="PanelRound" or not activeRound then
            if data.Kind=="Booth" then
                restockReceivedAt=os.clock()
                local same=current=="Booth" and panelData and panelData.StandId==data.StandId
                if same then
                    if data.OpenRestock then boothEditing=nil boothRestocking=false view.BoothDetails=false view.BoothId=nil content.CanvasPosition=Vector2.zero end
                    if not data.IsOwner then boothRestocking=false end
                    panelData=data if not boothEditing then render() end
                else
                    view.BoothId=nil view.BoothCategory="All" view.FilterOpen=nil view.ReleaseConfirm=nil
                    boothPrices={} boothEditing=nil boothRestocking=false view.BoothDetails=false view.StandCategory=nil open(data.Kind,data)
                end
            elseif data.Kind=="Shop" then
                if current=="Shop" then panelData=data render() else view.ShopDetails=false open(data.Kind,data) end
            elseif data.Kind=="PanelAudience" then
                view.Audience=data view.RenderAudience()
            elseif data.Kind=="PanelHost" then
                view.PanelRoom=data.Preferred
                view.PanelRefreshAt=0
                open(data.Kind,data)
            else open(data.Kind,data) end
        end
    elseif kind=="DecorResult" then
        if placement then if data then stopPlacement(false) else placement.Waiting=false updateGhost() end end
    elseif kind=="MoneyAdd" then addDrop(data)
    elseif kind=="MoneyRemove" then removeDrop(data)
    elseif kind=="MoneyCollected" then view.CashFeel:collect(data)
    elseif kind=="TradeOffer" then
        pendingOffer=data inventoryButton.Text="Inventory • Offer" playerGui:SetAttribute("WCE_TradeOffer",true)
        announce(data.Sender.." sent a trade offer. Open Inventory to review.")
        if current=="Inventory" then render() end
    elseif kind=="TradeClosed" then
        if pendingOffer and pendingOffer.Id==data then pendingOffer=nil inventoryButton.Text="Inventory" playerGui:SetAttribute("WCE_TradeOffer",false) end
        if current=="Trade" and panelData.Id==data then closePanel() elseif current=="Inventory" then render() end
    elseif kind=="PanelGather" then
        clearPanelGuide() roundGeneration+=1
        activeRound=data activeRound.Phase="Gather" activeRound.PhaseEnd=data.EndsAt
        open("PanelRound",data) view.RenderAudience()
    elseif kind=="PanelRound" then
        clearPanelGuide() roundGeneration+=1
        activeRound=data activeRound.Phase="Answer" activeRound.PhaseEnd=data.Deadline
        playerGui:SetAttribute("WCE_PanelId",data.Id) playerGui:SetAttribute("WCE_PanelRound",data.Round)
        open("PanelRound",data) view.RenderAudience()
    elseif kind=="PanelProgress" then
        if activeRound and activeRound.Id==data.Id and activeRound.Round==data.Round then
            activeRound.Progress=data.Progress activeRound.Goal=data.Goal view.RenderChallenge()
        end
    elseif kind=="PanelFeedback" then
        if activeRound and activeRound.Id==data.Id and activeRound.Round==data.Round then
            roundGeneration+=1
            activeRound.Phase="Feedback" activeRound.Correct=data.Correct activeRound.Failures=data.Failures activeRound.PhaseEnd=data.EndsAt
            if current=="PanelRound" then render() end
        end
    elseif kind=="PanelAttendance" then
        if activeRound and activeRound.Id==data.Id then
            activeRound.NPCs=data.NPCs activeRound.Players=data.Players
            if current=="PanelRound" then view.UpdateChallengeTimer() end
        end
    elseif kind=="PanelResult" then
        view.PanelLastResult=data
        notice(data.Headline,true)
        -- Do not trap someone in a result modal if angry NPCs are approaching.
    elseif kind=="AudienceUpdate" and view.Audience and view.Audience.Id==data.Id then
        for k,v in pairs(data) do view.Audience[k]=v end
        view.RenderAudience()
    elseif kind=="PanelEnded" then
        if activeRound and activeRound.Id==data then
            playerGui:SetAttribute("WCE_PanelId",nil) playerGui:SetAttribute("WCE_PanelRound",nil)
            activeRound=nil roundGeneration+=1 close.Text="×"
            view.RenderChallenge()
            if current=="PanelRound" then closePanel() end
        end
        if view.Audience and view.Audience.Id==data then view.Audience=nil end
        view.RenderAudience()

    end
end)
task.spawn(function()
    while true do
        task.wait(0.2)
        local hideHotbar=panel.Visible and current~="Inventory" or placement~=nil
        if playerGui:GetAttribute("WCE_HotbarBlocked")~=hideHotbar then playerGui:SetAttribute("WCE_HotbarBlocked",hideHotbar) end
        if not view.RigPending then refreshRig() end
        if earnings.Visible and os.clock()>=earningsUntil then earnings.Visible=false earnedTotal=0 end
        if floorNotice.Visible and os.clock()>=floorUntil then floorNotice.Visible=false end
        if current=="Booth" and #restockButtons>0 then updateRestockButtons() end
        updatePanelGuide()
        if current=="PanelHost" and os.clock()>=(view.PanelRefreshAt or 0) then
            view.PanelRefreshAt=os.clock()+2
            remote:FireServer("PanelDirectory",view.PanelRoom,"Refresh")
        end
        if current=="PanelRound" and activeRound then
            if activeRound.CancelAt and os.clock()-activeRound.CancelAt>=4 then
                activeRound.CancelAt=nil close.Text="×" render()
            end
            view.UpdateChallengeTimer()
        end
    end
end)
RunService.RenderStepped:Connect(function()
    if current~="Job" or not panelData then return end
    local data=panelData
    local t=workspace:GetServerTimeNow()
    if jobTimer and jobTimer.Parent and data.Deadline then
        local left=math.max(0,math.ceil(data.Deadline-t))
        local txt="Customer patience: "..left.."s"
        if jobTimer.Text~=txt then jobTimer.Text=txt end
        jobTimer.TextColor3=left<=7 and colors.Red or colors.Accent
    end
    if jobFill and jobFill.Parent and data.Timing then
        local timing=data.Timing
        local elapsed=t-timing.Start
        jobFill.Position=UDim2.fromScale(math.clamp(elapsed/(timing.Max+0.3),0,1),0)
        if jobTimingLabel and jobTimingLabel.Parent then
            local text=elapsed<timing.Min and "Wait for the green zone…" or (elapsed<=timing.Max and ("NOW! "..timing.Action) or "Too late!")
            if jobTimingLabel.Text~=text then jobTimingLabel.Text=text end
            jobTimingLabel.TextColor3=elapsed>=timing.Min and elapsed<=timing.Max and colors.Green or colors.Muted
        end
    end
    if jobGate and jobGate.Parent then
        local remaining=(data.Order and data.ReadyAt or data.NextAt)-t
        local ready=remaining<=0
        local text=ready and (data.Order and "Serve order" or data.Automatic and "Customer arriving…" or "Take next order")
            or ((data.Order and "Ready in " or "Next customer in ")..math.ceil(remaining).."s")
        if jobGate.Text~=text then jobGate.Text=text end
        local actionable=ready and (data.Order~=nil or not data.Automatic)
        jobGate.Active=actionable jobGate.AutoButtonColor=actionable
        jobGate.TextColor3=ready and colors.Ink or colors.Muted
    end
end)
-- Active-only repeat; touch and gamepad use the same four directional buttons.
do
    local cas=game:GetService("ContextActionService")
    local gs=game:GetService("GuiService")
    cas:BindActionAtPriority("WCE_ClawBack",function(_,inputState)
        if current~="Machine" or gs.MenuIsOpen or UIS:GetFocusedTextBox() then return Enum.ContextActionResult.Pass end
        if inputState==Enum.UserInputState.Begin then closePanel() end
        return Enum.ContextActionResult.Sink
    end,false,Enum.ContextActionPriority.High.Value+110,Enum.KeyCode.ButtonB)
    cas:BindActionAtPriority("WCE_ClawArrowKeys",function()
        if current=="Machine" and panelData and panelData.Attempt and panelData.Attempt.Phase=="Aim"
            and not gs.MenuIsOpen and not UIS:GetFocusedTextBox() then return Enum.ContextActionResult.Sink end
        return Enum.ContextActionResult.Pass
    end,false,Enum.ContextActionPriority.High.Value+110,Enum.KeyCode.Left,Enum.KeyCode.Right,Enum.KeyCode.Up,Enum.KeyCode.Down)
    UIS.InputBegan:Connect(function(input)
        if current~="Machine" or not view.ClawMove or input.KeyCode~=Enum.KeyCode.ButtonA then return end
        local dir=view.ClawDirections and view.ClawDirections[gs.SelectedObject]
        if dir then view.ClawHold={Input=input,Direction=dir,At=os.clock()+.28} end
    end)
    UIS.InputEnded:Connect(function(input)
        local hold=view.ClawHold
        if hold and hold.Input==input then
            view.ClawHold=nil
            -- If a held press was released outside, don't suppress the next tap.
            task.delay(.08,function() hold.Direction.Repeated=false end)
        end
    end)
    UIS:GetPropertyChangedSignal("PreferredInput"):Connect(function()
        view.ClawHold=nil
        if current=="Machine" and panelData and UIS.PreferredInput==Enum.PreferredInput.Gamepad then
            local b
            for _,obj in ipairs(content:GetDescendants()) do
                if obj:IsA("GuiButton") and obj.Active and obj.Selectable and obj.Visible then b=obj break end
            end
            gs.SelectedObject=b or close
        end
    end)
    player.CharacterRemoving:Connect(function() if current=="Machine" then closePanel() end end)
end
RunService.RenderStepped:Connect(function()
    if current~="Machine" or not panelData or not panelData.Attempt then return end
    local a=panelData.Attempt
    if clawTimer and clawTimer.Parent then
        clawTimer.Text=a.Phase=="Aim" and ("Aim • "..math.max(0,math.ceil(a.Deadline-workspace:GetServerTimeNow())).."s") or "Delivery"
    end
    if a.Phase~="Aim" or not view.ClawMove or UIS:GetFocusedTextBox() or game:GetService("GuiService").MenuIsOpen then return end
    local hold=view.ClawHold
    if hold and hold.Direction.Button.Parent and os.clock()>=hold.At then
        hold.Direction.Repeated=true
        view.ClawMove(hold.Direction.X,hold.Direction.Z)
        hold.At=os.clock()+.23
    end
    if UIS:IsKeyDown(Enum.KeyCode.Left) then view.ClawMove(-1,0)
    elseif UIS:IsKeyDown(Enum.KeyCode.Right) then view.ClawMove(1,0)
    elseif UIS:IsKeyDown(Enum.KeyCode.Up) then view.ClawMove(0,1)
    elseif UIS:IsKeyDown(Enum.KeyCode.Down) then view.ClawMove(0,-1) end
end)
playerGui:SetAttribute("WCE_HUDConnected",true)
account:bind(applyAccount)
print("[WCE Startup] Interface listeners ready: "..config.Version)
-- Even if an early State was buffered, ask for the other initial UI state
-- now that all the handlers are installed. Only the client-local receipt
-- plus server acknowledgement can finish the handshake.
task.spawn(function()
    remote:FireServer("Ready")
    local started=os.clock()
    local warned=false
    while player.Parent==Players do
        account:flush()
        local action=account:nextAction(playerGui:GetAttribute("WCE_AccountSynced")==true,
            player:GetAttribute("WCE_AccountConfirmed")==true)
        if not action then
            print("[WCE Startup] Account handshake complete.")
            break
        end
        remote:FireServer(action)
        if not warned and os.clock()-started>=15 then
            warned=true
            warn("[WCE Startup] Waiting for "..action.." | server join stage="..tostring(player:GetAttribute("WCE_JoinStage")))
        end
        task.wait((config.Startup or {}).ReadyRetry or 2)
    end
end)
-- Separate watchdog: survive late StarterGui replication and respawn copies.
task.spawn(function()
    while player.Parent==Players and gui.Parent==playerGui do
        local count=template.suppressDuplicates(playerGui,gui)
        if count>0 then print("[WCE Startup] Suppressed "..count.." additional stale WCE HUD(s).") end
        if loaded and playerGui:GetAttribute("WCE_AccountSynced") and cash.Text~="$"..tostring(state.Money) then
            cash.Text="$"..tostring(state.Money)
        end
        task.wait(1)
    end
    if player.Parent==Players then warn("[WCE Startup] Active HUD was removed unexpectedly.") end
end)
