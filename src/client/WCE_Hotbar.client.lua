-- WCE v1.1.28 | Native Tools with a lightweight actual-geometry hotbar.
-- No copy of CoreGui or fake thumbnail images. If the custom view fails,
-- return the native Backpack GUI rather than leaving tools inaccessible.
local Players=game:GetService("Players")
local RS=game:GetService("ReplicatedStorage")
local UIS=game:GetService("UserInputService")
local StarterGui=game:GetService("StarterGui")
local player=Players.LocalPlayer
local shared=RS:WaitForChild("WCE")
local config=require(shared:WaitForChild("Config"))
local cfg=config.Hotbar
if not cfg or not cfg.Enabled then return end
local guiParent=player:WaitForChild("PlayerGui")
local Theme=require(shared:WaitForChild("UITheme"))
local V=Vector3.new
local function create(class,parent,props)
    local o=Instance.new(class)
    for k,v in pairs(props or {}) do o[k]=v end
    Theme.normalizeObject(o)
    o.Parent=parent
    return o
end
local Ink=Theme.White
local Accent=Color3.fromRGB(251,191,65)
local Muted=Color3.fromRGB(188,184,199)
local gui=create("ScreenGui",guiParent,{Name="WCE_Hotbar",ResetOnSpawn=false,DisplayOrder=10,
    IgnoreGuiInset=false,ZIndexBehavior=Enum.ZIndexBehavior.Sibling,Enabled=false})
local width=cfg.SlotSize or 72
local height=width
local expanded=math.ceil(width*(cfg.SelectedScale or 1.16))
local gutter=math.ceil((expanded-width)/2)+2
local rowHeight=expanded+3
local bar=create("ScrollingFrame",gui,{Name="Slots",AnchorPoint=Vector2.new(.5,1),
    Position=UDim2.new(.5,0,1,-5),Size=UDim2.fromOffset(width+2*gutter,rowHeight),
    BackgroundTransparency=1,BorderSizePixel=0,CanvasSize=UDim2.fromOffset(0,0),
    ScrollingDirection=Enum.ScrollingDirection.X,ScrollBarThickness=2,
    ScrollBarImageColor3=Muted,ClipsDescendants=true})
local layout=create("UIListLayout",bar,{FillDirection=Enum.FillDirection.Horizontal,
    SortOrder=Enum.SortOrder.LayoutOrder,Padding=UDim.new(0,5),VerticalAlignment=Enum.VerticalAlignment.Bottom})
create("UIPadding",bar,{PaddingLeft=UDim.new(0,gutter),PaddingRight=UDim.new(0,gutter),PaddingBottom=UDim.new(0,3)})
local dragTarget=create("TextLabel",gui,{Name="DragTarget",AnchorPoint=Vector2.new(.5,1),
    Position=UDim2.new(.5,0,1,-rowHeight-6),Size=UDim2.fromOffset(240,22),
    Text="Release over toolbar to add",BackgroundColor3=Color3.fromRGB(44,41,56),BackgroundTransparency=.1,
    TextColor3=Accent,TextSize=13,Font=Enum.Font.GothamMedium,Visible=false})
local tip=create("TextLabel",gui,{Name="ToolName",AnchorPoint=Vector2.new(.5,1),
    Position=UDim2.new(.5,0,1,-rowHeight-8),Size=UDim2.new(.92,0,0,30),
    BackgroundTransparency=1,TextColor3=Ink,TextStrokeTransparency=.25,TextSize=13,
    Font=Enum.Font.GothamMedium,TextWrapped=true,TextScaled=true,Visible=false})
create("UITextSizeConstraint",tip,{MinTextSize=9,MaxTextSize=13})
local ordered,slots={},{}
local ghost,ghostId
local connections,characterConnections,backpackConnections={},{},{}
local backpack,character
local queued,customReady=false,false
local hovered
local keys={Enum.KeyCode.One,Enum.KeyCode.Two,Enum.KeyCode.Three,Enum.KeyCode.Four,Enum.KeyCode.Five,
    Enum.KeyCode.Six,Enum.KeyCode.Seven,Enum.KeyCode.Eight,Enum.KeyCode.Nine,Enum.KeyCode.Zero}
local function core(enabled)
    return pcall(StarterGui.SetCoreGuiEnabled,StarterGui,Enum.CoreGuiType.Backpack,enabled)
end
local function blocked()
    return guiParent:GetAttribute("WCE_HotbarBlocked")==true
end
local shownWidth=0
local Preview=require(script.Parent:WaitForChild("ItemPreview"))
local function refreshVisibility()
    gui.Enabled=customReady and (#ordered>0 or guiParent:GetAttribute("WCE_InventoryDragging")==true) and not blocked()
    guiParent:SetAttribute("WCE_HotbarWidth",gui.Enabled and shownWidth or 0)
    if not gui.Enabled then tip.Visible=false hovered=nil end
end
local function sizeBar()
    local count=#ordered+(ghost and 1 or 0)
    local content=math.max(guiParent:GetAttribute("WCE_InventoryDragging")==true and width or 0,count*width+math.max(0,count-1)*5)+2*gutter
    -- Reserve space on both sides for the adjacent authored inventory button.
    local available=math.max(width+2*gutter,gui.AbsoluteSize.X-110)
    local w=math.min(content,available)
    shownWidth=w
    bar.Size=UDim2.fromOffset(math.max(1,w),rowHeight)
    bar.CanvasSize=UDim2.fromOffset(content,rowHeight)
    bar.ScrollingEnabled=content>w
    bar.ScrollBarThickness=content>w and 3 or 0
    local dragging=guiParent:GetAttribute("WCE_InventoryDragging")==true
    dragTarget.Visible=dragging and ghost~=nil
    bar.BackgroundTransparency=dragging and ghost~=nil and .45 or 1
    bar.BackgroundColor3=Color3.fromRGB(44,41,56)
    if gui.Enabled then guiParent:SetAttribute("WCE_HotbarWidth",shownWidth) end
end
local function disconnect(list)
    for _,c in ipairs(list) do c:Disconnect() end
    table.clear(list)
end
-- Clone visible geometry only. No source scripts, joints, prompts, sounds,
-- physical forces, particle emitters or actual Tool are inserted into the UI.
local function choose(tool)
    if guiParent:GetAttribute("WCE_InventoryOpen")==true then return end
    if not customReady or blocked() or UIS:GetFocusedTextBox() or not tool then return end
    local char=player.Character
    local hum=char and char:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health<=0 or char:GetAttribute("WCE_Ragdolled") then return end
    -- Use native Tool equip methods (same inventory instances). The server
    -- continues to authenticate every merchandise/fist action.
    if tool.Parent==char then hum:UnequipTools()
    elseif tool.Parent==backpack and backpack and backpack.Parent==player then
        hum:EquipTool(tool)
    end
end
local function removeSlot(tool)
    local slot=slots[tool]
    if not slot then return end
    disconnect(slot.Connections)
    if hovered==tool then hovered=nil tip.Visible=false end
    slot.Holder:Destroy() slots[tool]=nil
end
local function buildSlot(tool)
    -- Layout uses a fixed square holder. The selected child grows above
    -- it and across the padding without changing any neighboring positions.
    local holder=create("Frame",bar,{Size=UDim2.fromOffset(width,height),BackgroundTransparency=1,ClipsDescendants=false})
    local b=create("TextButton",holder,{AnchorPoint=Vector2.new(.5,1),Position=UDim2.fromScale(.5,1),Size=UDim2.fromOffset(width,height),Text="",
        BackgroundColor3=Color3.fromRGB(31,29,42),BackgroundTransparency=.13,
        AutoButtonColor=true,BorderSizePixel=0,Active=true,Selectable=true})
    create("UICorner",b,{CornerRadius=UDim.new(0,8)})
    local stroke=create("UIStroke",b,{Color=Muted,Thickness=1,Transparency=.55})
    local viewport=create("ViewportFrame",b,{Name="Item",Position=UDim2.fromOffset(2,2),Size=UDim2.new(1,-4,1,-4),
        BackgroundTransparency=1,Ambient=Color3.fromRGB(205,205,205),LightColor=Color3.fromRGB(255,244,230),
        LightDirection=V(-1,-1,-1),Active=false})
    local number=create("TextLabel",b,{Position=UDim2.fromOffset(5,3),Size=UDim2.fromOffset(16,16),BackgroundTransparency=1,
        Text="",TextColor3=Ink,Font=Enum.Font.GothamBold,TextSize=13,TextXAlignment=Enum.TextXAlignment.Left,ZIndex=3})
    create("UIStroke",number,{Color=Theme.Black,Thickness=1.5,Transparency=0})
    local fallback=create("TextLabel",b,{Size=UDim2.fromScale(1,1),BackgroundTransparency=1,
        Text=tool:GetAttribute("WCE_Fists")==true and "✊" or "◇",TextColor3=Ink,TextSize=26,Font=Enum.Font.GothamBold,Visible=false})
    local slot={Holder=holder,Button=b,Stroke=stroke,Number=number,View=viewport,Connections={}}
    slots[tool]=slot
    local function artwork()
        fallback.Visible=not Preview.draw(tool,viewport,width-4,height-4)
    end
    artwork()
    local artQueued=false
    local function scheduleArt()
        if artQueued then return end
        artQueued=true
        task.defer(function()
            artQueued=false
            if slots[tool]==slot then artwork() end
        end)
    end
    table.insert(slot.Connections,b.Activated:Connect(function() choose(tool) end))
    table.insert(slot.Connections,b.MouseEnter:Connect(function() hovered=tool tip.Text=tool.Name tip.Visible=gui.Enabled end))
    table.insert(slot.Connections,b.MouseLeave:Connect(function() if hovered==tool then hovered=nil tip.Visible=false end end))
    table.insert(slot.Connections,tool:GetPropertyChangedSignal("Name"):Connect(function() if hovered==tool then tip.Text=tool.Name end end))
    table.insert(slot.Connections,tool:GetPropertyChangedSignal("TextureId"):Connect(scheduleArt))
    table.insert(slot.Connections,tool.DescendantAdded:Connect(scheduleArt))
    table.insert(slot.Connections,tool.DescendantRemoving:Connect(scheduleArt))
    return slot
end
-- A drag preview is purely local. The normal GearAdd response still
-- creates the actual native Tool; a rejected or cancelled drop adds nothing.
local function refreshGhost()
    local id=guiParent:GetAttribute("WCE_DragItemId")
    if guiParent:GetAttribute("WCE_InventoryDragging")~=true then id=nil end
    local item=type(id)=="string" and config.Items[id]
    if not item then id=nil end
    for _,tool in ipairs(ordered) do
        if tool:GetAttribute("WCE_ItemId")==id then id=nil break end
    end
    if ghost and ghostId~=id then ghost:Destroy() ghost=nil ghostId=nil end
    if id and not ghost then
        ghost=create("Frame",bar,{Name="DragPreviewSlot",Size=UDim2.fromOffset(width,height),BackgroundTransparency=1,ClipsDescendants=false})
        ghostId=id
        local b=create("Frame",ghost,{Name="Preview",Size=UDim2.fromScale(1,1),BackgroundColor3=Color3.fromRGB(31,29,42),BackgroundTransparency=.13,BorderSizePixel=0})
        create("UICorner",b,{CornerRadius=UDim.new(0,8)})
        create("UIStroke",b,{Color=Accent,Thickness=2,Transparency=.22})
        local view=create("ViewportFrame",b,{Name="Item",Position=UDim2.fromOffset(2,2),Size=UDim2.new(1,-4,1,-4),
            BackgroundTransparency=1,Ambient=Color3.fromRGB(205,205,205),LightColor=Color3.fromRGB(255,244,230),LightDirection=V(-1,-1,-1)})
        if not Preview.draw(Preview.source(id,item,player,shared),view,width-4,height-4,item) then
            create("TextLabel",b,{Size=UDim2.fromScale(1,1),BackgroundTransparency=1,Text="◇",TextColor3=Ink,TextSize=26})
        end
        local n=create("TextLabel",b,{Name="Number",Position=UDim2.fromOffset(5,3),Size=UDim2.fromOffset(16,16),BackgroundTransparency=1,
            TextColor3=Ink,Font=Enum.Font.GothamBold,TextSize=13,TextXAlignment=Enum.TextXAlignment.Left,ZIndex=3})
        create("UIStroke",n,{Color=Theme.Black,Thickness=1.5})
    end
    if ghost then
        ghost.LayoutOrder=#ordered+1
        ghost.Preview.Number.Text=#ordered<10 and tostring((#ordered+1)%10) or ""
    end
    sizeBar()
    if ghost then bar.CanvasPosition=Vector2.new(math.max(0,bar.CanvasSize.X.Offset-bar.AbsoluteSize.X),0) end
    refreshVisibility()
end
local function reconcile()
    local present={}
    local function gather(parent)
        if parent then for _,o in ipairs(parent:GetChildren()) do if o:IsA("Tool") then present[o]=true end end end
    end
    gather(backpack) gather(character)
    for i=#ordered,1,-1 do
        local tool=ordered[i]
        if not present[tool] then removeSlot(tool) table.remove(ordered,i) end
    end
    -- Existing slot positions survive native Backpack <-> Character moves.
    -- Stable arrival order for new tools, with Fists first on a new spawn.
    local added={}
    for tool in pairs(present) do if not slots[tool] then added[#added+1]=tool end end
    table.sort(added,function(a,b)
        local af,bf=a:GetAttribute("WCE_Fists")==true,b:GetAttribute("WCE_Fists")==true
        if af~=bf then return af end
        return a.Name<b.Name
    end)
    for _,tool in ipairs(added) do
        if tool:GetAttribute("WCE_Fists")==true then table.insert(ordered,1,tool)
        else table.insert(ordered,tool) end
        buildSlot(tool)
    end
    for i,tool in ipairs(ordered) do
        local slot=slots[tool]
        slot.Holder.LayoutOrder=i
        slot.Number.Text=i<=10 and tostring(i%10) or ""
        local equipped=tool.Parent==character
        slot.Stroke.Color=equipped and Accent or Muted
        slot.Stroke.Transparency=equipped and 0 or .55
        slot.Stroke.Thickness=equipped and 2 or 1
        slot.Button.BackgroundTransparency=equipped and .02 or .13
        slot.Holder.ZIndex=equipped and 5 or 1
        slot.Button.Size=UDim2.fromOffset(equipped and expanded or width,equipped and expanded or height)
    end
    refreshGhost()
end
local failed=false
local function schedule()
    if queued then return end
    queued=true
    task.defer(function()
        queued=false
        local ok,err=pcall(reconcile)
        if not ok then
            if not failed then warn("[WCE Hotbar] Restoring native inventory: "..tostring(err)) end
            failed=true customReady=false gui.Enabled=false guiParent:SetAttribute("WCE_HotbarWidth",0) core(true)
        elseif not customReady and not failed then
            if core(false) then customReady=true refreshVisibility() end
        end
    end)
end
local function watchBackpack()
    disconnect(backpackConnections)
    backpack=player:FindFirstChildOfClass("Backpack")
    if backpack then
        table.insert(backpackConnections,backpack.ChildAdded:Connect(schedule))
        table.insert(backpackConnections,backpack.ChildRemoved:Connect(schedule))
    end
    schedule()
end
local function watchCharacter(char)
    disconnect(characterConnections)
    character=char
    if char then
        table.insert(characterConnections,char.ChildAdded:Connect(schedule))
        table.insert(characterConnections,char.ChildRemoved:Connect(schedule))
    end
    watchBackpack()
end
table.insert(connections,player.ChildAdded:Connect(function(o) if o:IsA("Backpack") then watchBackpack() end end))
table.insert(connections,player.ChildRemoved:Connect(function(o) if o==backpack then watchBackpack() end end))
table.insert(connections,player.CharacterAdded:Connect(watchCharacter))
table.insert(connections,player.CharacterRemoving:Connect(function() watchCharacter(nil) end))
table.insert(connections,guiParent:GetAttributeChangedSignal("WCE_HotbarBlocked"):Connect(refreshVisibility))
table.insert(connections,guiParent:GetAttributeChangedSignal("WCE_InventoryDragging"):Connect(refreshGhost))
table.insert(connections,guiParent:GetAttributeChangedSignal("WCE_DragItemId"):Connect(refreshGhost))
table.insert(connections,gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(sizeBar))
table.insert(connections,UIS.InputBegan:Connect(function(input,processed)
    if processed or not customReady or blocked() or UIS:GetFocusedTextBox() then return end
    local i=table.find(keys,input.KeyCode)
    if i then choose(ordered[i]) return end
    if input.KeyCode==Enum.KeyCode.ButtonL1 or input.KeyCode==Enum.KeyCode.ButtonR1 then
        if #ordered==0 then return end
        local selected=0
        for j,tool in ipairs(ordered) do if tool.Parent==character then selected=j break end end
        local nextIndex=(selected-1+(input.KeyCode==Enum.KeyCode.ButtonR1 and 1 or -1))%#ordered+1
        if selected==0 then nextIndex=1 end
        choose(ordered[nextIndex])
        bar.CanvasPosition=Vector2.new(math.max(0,(nextIndex-1)*(width+5)-bar.AbsoluteSize.X+width),0)
    end
end))
watchCharacter(player.Character)
-- CoreGui can be unavailable during initial client startup; retry in a
-- bounded manner rather than an endless ownership fight with other scripts.
task.spawn(function()
    for _=1,10 do
        if customReady or failed then return end
        schedule() task.wait(.15)
    end
end)
script.Destroying:Connect(function()
    disconnect(connections) disconnect(characterConnections) disconnect(backpackConnections)
    for tool in pairs(slots) do removeSlot(tool) end
    if customReady then core(true) end
    guiParent:SetAttribute("WCE_HotbarWidth",0)
    gui:Destroy()
end)
