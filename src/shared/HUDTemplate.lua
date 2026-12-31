-- WCE v1.1.23: the permanent HUD is a Studio-owned StarterGui template.
-- Invoked once by WorldSetup.hud() in Edit mode. Fallback only for old places.
local H={}
local bg=Color3.fromRGB(29,27,39)
local surface=Color3.fromRGB(44,41,56)
local ink=Color3.fromRGB(255,255,220)
local muted=Color3.fromRGB(188,184,199)
local accent=Color3.fromRGB(251,191,65)
local green=Color3.fromRGB(106,225,145)
local function new(class,parent,name,props)
    local o=Instance.new(class) o.Name=name
    for k,v in pairs(props or {}) do o[k]=v end
    o.Parent=parent return o
end
local function corner(o,n) new("UICorner",o,"Corner",{CornerRadius=UDim.new(0,n or 9)}) end
local function label(parent,name,text,h,size,color,order)
    return new("TextLabel",parent,name,{Text=text,Size=UDim2.new(1,0,0,h),BackgroundTransparency=1,
        TextColor3=color or ink,TextSize=size,Font=Enum.Font.GothamMedium,TextXAlignment=Enum.TextXAlignment.Left,
        TextWrapped=true,LayoutOrder=order or 0})
end
local function button(parent,name,text,x,w,size)
    local b=new("TextButton",parent,name,{Text=text,Position=UDim2.new(x,2,0,0),Size=UDim2.new(w,-4,1,0),
        BackgroundColor3=surface,TextColor3=ink,Font=Enum.Font.GothamBold,TextSize=size or 13,TextWrapped=true})
    corner(b) return b
end
local function row(parent,name,h,order)
    return new("Frame",parent,name,{Size=UDim2.new(1,0,0,h),BackgroundTransparency=1,LayoutOrder=order})
end
function H.valid(gui)
    if not gui or not gui:IsA("ScreenGui") then return false end
    local dock=gui:FindFirstChild("Dock")
    local hud=dock and dock:FindFirstChild("HUD")
    local arrow=dock and dock:FindFirstChild("CollapseArrow")
    if not dock or not dock:IsA("Frame") or not hud or not hud:IsA("Frame") or not arrow or not arrow:IsA("TextButton") then return false end
    for _,name in ipairs({"Clock","Room"}) do
        local label=hud:FindFirstChild(name)
        if not label or not label:IsA("TextLabel") then return false end
    end
    for rowName,names in pairs({WalletRow={"Cash","Earnings"},MenuRow={"Inventory","Panels","Business"},Links={"Guide","Attendance"},Footer={"Travel","Rig"}}) do
        local wallet=gui:FindFirstChild("WalletDock")
        local row=(rowName=="WalletRow" and wallet or hud):FindFirstChild(rowName)
        if not row or not row:IsA("Frame") then return false end
        for _,name in ipairs(names) do
            local child=row:FindFirstChild(name)
            if not child or not child:IsA(rowName=="WalletRow" and "TextLabel" or "TextButton") then return false end
        end
    end
    return true
end
-- One-time migration of the saved v1.1.8 right-hand template.
-- Change only anchor, horizontal placement, arrow and requested copy.
function H.migrateLegacy(gui)
    assert(H.valid(gui),"Invalid WCE HUD")
    if (tonumber(gui:GetAttribute("WCE_HUDTemplate")) or 0)>=2 then return gui end
    local dock=gui.Dock
    local y=dock.Position.Y
    dock.AnchorPoint=Vector2.new(0,dock.AnchorPoint.Y)
    dock.Position=UDim2.new(0,12,y.Scale,y.Offset)
    local arrow=dock.CollapseArrow
    arrow.AnchorPoint=Vector2.new(0,arrow.AnchorPoint.Y)
    arrow.Position=UDim2.new(1,0,arrow.Position.Y.Scale,arrow.Position.Y.Offset)
    arrow.Text="‹"
    dock.HUD.Links.Guide.Text="Tutorial"
    gui:SetAttribute("WCE_HUDTemplate",2)
    return gui
end
-- The wallet is outside the animated Dock, retaining the builder's labels.
function H.migrate(gui)
    H.migrateLegacy(gui)
    if (tonumber(gui:GetAttribute("WCE_HUDTemplate")) or 0)>=3 and gui:FindFirstChild("WalletDock") then return gui end
    local dock=gui.Dock
    local hud=dock.HUD
    if not gui:FindFirstChild("WalletDock") then
        local wallet=hud:FindFirstChild("WalletRow")
        assert(wallet,"Missing wallet row")
        local height=wallet.Size.Y.Offset+14
        local position=dock.Position
        local dockHeight=dock.Size.Y.Offset
        local fixed=new("Frame",gui,"WalletDock",{AnchorPoint=dock.AnchorPoint,Position=position,
            Size=UDim2.new(dock.Size.X.Scale,dock.Size.X.Offset,0,height),BackgroundColor3=hud.BackgroundColor3,
            BackgroundTransparency=hud.BackgroundTransparency})
        corner(fixed)
        new("UIPadding",fixed,"Padding",{PaddingLeft=UDim.new(0,10),PaddingRight=UDim.new(0,10),PaddingTop=UDim.new(0,7),PaddingBottom=UDim.new(0,7)})
        local limit=dock:FindFirstChildWhichIsA("UISizeConstraint")
        if limit then
            new("UISizeConstraint",fixed,"SizeLimit",{MaxSize=Vector2.new(limit.MaxSize.X,height)})
            limit.MaxSize=Vector2.new(limit.MaxSize.X,math.max(1,limit.MaxSize.Y-wallet.Size.Y.Offset-3))
        end
        local reduce=wallet.Size.Y.Offset+3
        wallet.Parent=fixed wallet.Position=UDim2.new(0,0,0,0) wallet.Size=UDim2.new(1,0,1,0)
        dock.Position=UDim2.new(position.X.Scale,position.X.Offset,position.Y.Scale,position.Y.Offset+height+5)
        dock.Size=UDim2.new(dock.Size.X.Scale,dock.Size.X.Offset,dock.Size.Y.Scale,math.max(1,dockHeight-reduce))
    end
    gui:SetAttribute("WCE_HUDTemplate",3)
    return gui
end
function H.collapsePosition(dock,openPosition)
    -- Leftmost edge slides to -width; only the tab on its right remains.
    local x=-dock.AbsoluteSize.X*(1-dock.AnchorPoint.X)
    return UDim2.new(0,x,openPosition.Y.Scale,openPosition.Y.Offset)
end
function H.create(parent,name)
    -- Preserve a builder's layout; only migrate the prior template once.
    name=name or "WorstConventionEver"
    local existing=parent and parent:FindFirstChild(name)
    if existing then
        assert(H.valid(existing),"Existing WorstConventionEver ScreenGui is not the WCE HUD template. Rename it or migrate explicitly.")
        return H.migrate(existing)
    end
    local gui=new("ScreenGui",nil,name,{ResetOnSpawn=false,DisplayOrder=15,IgnoreGuiInset=false,ZIndexBehavior=Enum.ZIndexBehavior.Sibling})
    gui:SetAttribute("WCE_HUDTemplate",2)
    local dock=new("Frame",gui,"Dock",{AnchorPoint=Vector2.new(0,0),Position=UDim2.new(0,12,0,12),Size=UDim2.new(.7,0,0,226),BackgroundTransparency=1,ClipsDescendants=false})
    new("UISizeConstraint",dock,"SizeLimit",{MaxSize=Vector2.new(294,226)})
    local hud=new("Frame",dock,"HUD",{Size=UDim2.fromScale(1,1),BackgroundColor3=bg,BackgroundTransparency=.07})
    corner(hud)
    new("UIPadding",hud,"Padding",{PaddingLeft=UDim.new(0,10),PaddingRight=UDim.new(0,10),PaddingTop=UDim.new(0,10),PaddingBottom=UDim.new(0,10)})
    new("UIListLayout",hud,"Layout",{Padding=UDim.new(0,3),SortOrder=Enum.SortOrder.LayoutOrder})
    local wallet=row(hud,"WalletRow",28,1)
    local cash=label(wallet,"Cash","Account loading…",28,21,green) cash.TextWrapped=false cash.Size=UDim2.fromScale(1,1)
    local earnings=label(wallet,"Earnings","",28,16,green)
    earnings.Visible=false earnings.Font=Enum.Font.GothamBold earnings.Size=UDim2.new(.45,0,1,0)
    new("UIStroke",earnings,"Stroke",{Color=Color3.fromRGB(30,0,30),Thickness=1.2,Transparency=.18})
    label(hud,"Clock","09:00  •  Dealers open",22,15,accent,2)
    label(hud,"Room","Hotel not purchased",30,14,muted,3)
    local menu=row(hud,"MenuRow",39,4)
    button(menu,"Inventory","Inventory",0,.37) button(menu,"Panels","Panels [P]",.37,.30) button(menu,"Business","Business",.67,.33)
    local links=row(hud,"Links",34,5)
    button(links,"Guide","Tutorial",0,.58,14) button(links,"Attendance","Rewards",.58,.42)
    local footer=row(hud,"Footer",30,6)
    button(footer,"Travel","Travel",0,.61,14) button(footer,"Rig","Rig: R6 ↔",.61,.39,12)
    local tab=new("TextButton",dock,"CollapseArrow",{Position=UDim2.new(1,0,0,4),Size=UDim2.fromOffset(29,31),
        Text="‹",TextColor3=ink,TextSize=24,Font=Enum.Font.GothamBold,BackgroundColor3=bg,BackgroundTransparency=.08,ZIndex=3})
    corner(tab,6)
    H.migrate(gui)
    -- New/fallback versions match the builder's transparent wallet.
    gui.WalletDock.BackgroundTransparency=1
    cash.Font=Enum.Font.GothamMedium
    pcall(function() cash.FontFace=Font.new("rbxasset://fonts/families/GothamSSm.json",Enum.FontWeight.SemiBold) end)
    new("UIStroke",cash,"Stroke",{Color=Color3.fromRGB(30,0,30),Thickness=1.5,Transparency=.10})
    gui.Parent=parent
    return gui
end
-- A late StarterGui clone must never cover the active HUD with its original
-- placeholder cash label. Keep exactly one visible, persistent WCE HUD in
-- PlayerGui; the authored StarterGui template itself is never modified here.
local runtimeNames={WorstConventionEver=true,WCE_HUDFallback=true,WCE_RuntimeHUD=true}
function H.isRuntimeHUD(gui)
    return gui and gui:IsA("ScreenGui") and runtimeNames[gui.Name]==true
end
-- If StarterGui replicates late, preserve the bound controls and live wallet
-- values. Copy the builder's visual properties/decorations, never their Text
-- (the authored Text is a placeholder, not authoritative account state).
local styleClasses={UIStroke=true,UICorner=true,UIGradient=true}
local frameProperties={"BackgroundTransparency","BackgroundColor3","BorderSizePixel","BorderColor3"}
local textProperties={"FontFace","TextColor3","TextStrokeColor3","TextStrokeTransparency","TextSize",
    "TextScaled","TextWrapped","TextXAlignment","TextYAlignment","TextTransparency","RichText"}
local function copyStyle(from,to)
    if not from or not to then return end
    for _,key in ipairs(frameProperties) do pcall(function() to[key]=from[key] end) end
    if from:IsA("TextLabel") then
        for _,key in ipairs(textProperties) do pcall(function() to[key]=from[key] end) end
    end
    for _,child in ipairs(to:GetChildren()) do if styleClasses[child.ClassName] then child:Destroy() end end
    for _,child in ipairs(from:GetChildren()) do
        if styleClasses[child.ClassName] and child.Archivable then child:Clone().Parent=to end
    end
end
function H.copyWalletStyle(authored,active)
    if not authored or authored==active or not H.valid(authored) or not H.valid(active) then return false end
    local source=authored:FindFirstChild("WalletDock")
    local target=active:FindFirstChild("WalletDock")
    if not source or not target then return false end
    local sr,tr=source.WalletRow,target.WalletRow
    copyStyle(source,target)
    copyStyle(sr,tr)
    copyStyle(sr.Cash,tr.Cash)
    copyStyle(sr.Earnings,tr.Earnings)
    return true
end
function H.suppressDuplicates(parent,active)
    if not active or active.Parent~=parent then return 0 end
    local hidden=0
    for _,child in ipairs(parent:GetChildren()) do
        if child~=active and H.isRuntimeHUD(child) then
            if child:GetAttribute("WCE_ActiveHUD")==true then child:SetAttribute("WCE_ActiveHUD",nil) end
            if child.Enabled then child.Enabled=false hidden+=1 end
        end
    end
    return hidden
end
function H.claimRuntime(parent)
    local gui
    -- Prefer the editable authored template if it has arrived intact.
    for _,name in ipairs({"WorstConventionEver","WCE_RuntimeHUD","WCE_HUDFallback"}) do
        for _,child in ipairs(parent:GetChildren()) do
            if child.Name==name and H.valid(child) then gui=child break end
        end
        if gui then break end
    end
    local fallback=not gui
    if not gui then gui=H.create(nil,"WCE_RuntimeHUD") else H.migrate(gui) end
    gui.Name="WCE_RuntimeHUD"
    gui.ResetOnSpawn=false
    gui:SetAttribute("WCE_ActiveHUD",true)
    gui:SetAttribute("WCE_FallbackHUD",fallback)
    gui.Enabled=true
    gui.Parent=parent
    local hidden=H.suppressDuplicates(parent,gui)
    return gui,fallback,hidden
end
return H
