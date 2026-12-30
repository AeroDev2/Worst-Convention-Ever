-- WCE v1.1.13 | Native Tools with a lightweight actual-geometry hotbar.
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
local V=Vector3.new
local function create(class,parent,props)
    local o=Instance.new(class)
    for k,v in pairs(props or {}) do o[k]=v end
    o.Parent=parent
    return o
end
local Ink=Color3.fromRGB(245,241,237)
local Accent=Color3.fromRGB(251,191,65)
local Muted=Color3.fromRGB(188,184,199)
local gui=create("ScreenGui",guiParent,{Name="WCE_Hotbar",ResetOnSpawn=false,DisplayOrder=10,
    IgnoreGuiInset=false,ZIndexBehavior=Enum.ZIndexBehavior.Sibling,Enabled=false})
local width,height=cfg.SlotWidth or 84,cfg.SlotHeight or 76
local bar=create("ScrollingFrame",gui,{Name="Slots",AnchorPoint=Vector2.new(.5,1),
    Position=UDim2.new(.5,0,1,-8),Size=UDim2.fromOffset(width,height+4),
    BackgroundTransparency=1,BorderSizePixel=0,CanvasSize=UDim2.fromOffset(0,0),
    ScrollingDirection=Enum.ScrollingDirection.X,ScrollBarThickness=2,
    ScrollBarImageColor3=Muted,ClipsDescendants=true})
local layout=create("UIListLayout",bar,{FillDirection=Enum.FillDirection.Horizontal,
    SortOrder=Enum.SortOrder.LayoutOrder,Padding=UDim.new(0,5),VerticalAlignment=Enum.VerticalAlignment.Top})
local tip=create("TextLabel",gui,{Name="ToolName",AnchorPoint=Vector2.new(.5,1),
    Position=UDim2.new(.5,0,1,-height-14),Size=UDim2.new(.92,0,0,20),
    BackgroundTransparency=1,TextColor3=Ink,TextStrokeTransparency=.25,TextSize=13,
    Font=Enum.Font.GothamMedium,TextTruncate=Enum.TextTruncate.AtEnd,Visible=false})
local ordered,slots={},{}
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
local function refreshVisibility()
    gui.Enabled=customReady and #ordered>0 and not blocked()
    if not gui.Enabled then tip.Visible=false hovered=nil end
end
local function sizeBar()
    local content=#ordered*width+math.max(0,#ordered-1)*5
    local available=math.max(width,gui.AbsoluteSize.X-22)
    local w=math.min(content,available)
    bar.Size=UDim2.fromOffset(math.max(1,w),height+4)
    bar.CanvasSize=UDim2.fromOffset(content,height+4)
    bar.ScrollingEnabled=content>w
    bar.ScrollBarThickness=content>w and 3 or 0
end
local function disconnect(list)
    for _,c in ipairs(list) do c:Disconnect() end
    table.clear(list)
end
-- Clone visible geometry only. No source scripts, joints, prompts, sounds,
-- physical forces, particle emitters or actual Tool are inserted into the UI.
local artClasses={SpecialMesh=true,BlockMesh=true,CylinderMesh=true,FileMesh=true,
    SurfaceAppearance=true,Decal=true,Texture=true}
local function preview(tool,viewport)
    local h=tool:FindFirstChild("Handle")
    local reference=h and h:IsA("BasePart") and h.CFrame
    if not reference then
        local first=tool:FindFirstChildWhichIsA("BasePart",true)
        reference=first and first.CFrame
    end
    if not reference then return false end
    local model=Instance.new("Model")
    local count=0
    for _,src in ipairs(tool:GetDescendants()) do
        if src:IsA("BasePart") and src.Archivable then
            local shown=src.Transparency<.99
            if not shown then
                for _,child in ipairs(src:GetChildren()) do
                    if (child:IsA("Decal") or child:IsA("Texture")) and child.Transparency<1 then shown=true break end
                end
            end
            if shown then
                count+=1
                if count>(cfg.MaxPreviewParts or 64) then model:Destroy() return false end
                local clone=src:Clone()
                if clone then
                    for _,child in ipairs(clone:GetDescendants()) do
                        if not artClasses[child.ClassName] then child:Destroy() end
                    end
                    clone.CFrame=reference:ToObjectSpace(src.CFrame)
                    clone.Anchored=true clone.CanCollide=false clone.CanTouch=false clone.CanQuery=false
                    clone.LocalTransparencyModifier=0 clone.Parent=model
                end
            end
        end
    end
    if not model:FindFirstChildWhichIsA("BasePart") then model:Destroy() return false end
    model.WorldPivot=CFrame.identity
    local box,dim=model:GetBoundingBox()
    local kind=tool:GetAttribute("WCE_WeaponKind")
    local itemId=tool:GetAttribute("WCE_ItemId")
    local item=itemId and config.Items[itemId]
    kind=item and item.GearKind or kind
    local axes={{V(1,0,0),dim.X},{V(0,1,0),dim.Y},{V(0,0,1),dim.Z}}
    table.sort(axes,function(a,b)return a[2]>b[2]end)
    local long,side=axes[1][1],axes[2][1]
    local longItem=(kind=="Sword" or kind=="Polearm" or kind=="Magic") and axes[1][2]>2.5
        and axes[1][2]>axes[2][2]*1.5
    local basis
    if longItem then
        -- The original Tool grip point is an approximate base of the blade/
        -- staff. Orient away from that point; single legacy meshes can need
        -- the optional WCE_PreviewFlip override on their original template.
        local grip=h and h:IsA("BasePart") and tool.Grip.Position or V(0,0,0)
        if (box.Position-grip):Dot(long)<0 then long=-long end
        if tool:GetAttribute("WCE_PreviewFlip")==true then long=-long end
        basis=CFrame.fromMatrix(V(0,0,0),side,long)
    elseif kind=="Gun" or kind=="Laser" then
        basis=CFrame.fromMatrix(V(0,0,0),long,side)
    end
    if basis then
        for _,part in ipairs(model:GetChildren()) do part.CFrame=basis:ToObjectSpace(part.CFrame) end
        model.WorldPivot=CFrame.identity
        box,dim=model:GetBoundingBox()
    end
    local center=box.Position
    local frameY=dim.Y
    if longItem then
        -- Crop optically, never scale or change the live tool. Sword preview
        -- shows the grip/lower blade; staffs and polearms show their head.
        local direction=kind=="Sword" and -1 or 1
        center+=V(0,dim.Y*.23*direction,0)
        frameY=dim.Y*.57
    end
    local aspect=math.max(1,(width-8)/(height-27))
    local fov=32
    local extent=math.max(frameY,dim.X/aspect,.18)
    local scale=tool:GetAttribute("WCE_PreviewScale")
    scale=type(scale)=="number" and math.clamp(scale,.5,4) or 1
    local distance=(extent/(2*math.tan(math.rad(fov/2)))*1.16+math.max(0,dim.Z)*.5)*scale
    local camera=create("Camera",viewport,{FieldOfView=fov,CFrame=CFrame.lookAt(center+V(distance*.10,distance*.04,distance),center)})
    model.Parent=viewport viewport.CurrentCamera=camera
    return true
end
local function choose(tool)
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
    slot.Button:Destroy() slots[tool]=nil
end
local function buildSlot(tool)
    local b=create("TextButton",bar,{Size=UDim2.fromOffset(width,height),Text="",
        BackgroundColor3=Color3.fromRGB(31,29,42),BackgroundTransparency=.13,
        AutoButtonColor=true,BorderSizePixel=0,Active=true,Selectable=true})
    create("UICorner",b,{CornerRadius=UDim.new(0,8)})
    local stroke=create("UIStroke",b,{Color=Muted,Thickness=1,Transparency=.55})
    local viewport=create("ViewportFrame",b,{Name="Item",Position=UDim2.fromOffset(3,2),Size=UDim2.new(1,-6,1,-24),
        BackgroundTransparency=1,Ambient=Color3.fromRGB(205,205,205),LightColor=Color3.fromRGB(255,244,230),
        LightDirection=V(-1,-1,-1),Active=false})
    local number=create("TextLabel",b,{Position=UDim2.fromOffset(5,3),Size=UDim2.fromOffset(16,16),BackgroundTransparency=1,
        Text="",TextColor3=Muted,Font=Enum.Font.GothamBold,TextSize=11,TextXAlignment=Enum.TextXAlignment.Left,ZIndex=3})
    local name=create("TextLabel",b,{Position=UDim2.new(0,4,1,-23),Size=UDim2.new(1,-8,0,21),BackgroundTransparency=1,
        Text=tool.Name,TextColor3=Ink,TextSize=11,Font=Enum.Font.GothamMedium,TextTruncate=Enum.TextTruncate.AtEnd})
    local slot={Button=b,Stroke=stroke,Number=number,Name=name,View=viewport,Connections={}}
    slots[tool]=slot
    local function artwork()
        viewport:ClearAllChildren() viewport.CurrentCamera=nil
        name.Position=UDim2.new(0,4,1,-23) name.Size=UDim2.new(1,-8,0,21) name.TextWrapped=false
        local ok,shown=pcall(preview,tool,viewport)
        if not ok then viewport:ClearAllChildren() viewport.CurrentCamera=nil end
        if not ok or not shown then
            -- Handle-less tools (like Fists) have no item mesh; keep the
            -- genuine name or existing Tool.TextureId, never invent an item.
            if tool.TextureId~="" then
                create("ImageLabel",viewport,{Size=UDim2.fromScale(1,1),BackgroundTransparency=1,Image=tool.TextureId,ScaleType=Enum.ScaleType.Fit})
            else
                name.Position=UDim2.fromOffset(5,17) name.Size=UDim2.new(1,-10,1,-21)
                name.TextWrapped=true
            end
        end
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
    table.insert(slot.Connections,tool:GetPropertyChangedSignal("Name"):Connect(function() name.Text=tool.Name if hovered==tool then tip.Text=tool.Name end end))
    table.insert(slot.Connections,tool:GetPropertyChangedSignal("TextureId"):Connect(scheduleArt))
    table.insert(slot.Connections,tool.DescendantAdded:Connect(scheduleArt))
    table.insert(slot.Connections,tool.DescendantRemoving:Connect(scheduleArt))
    return slot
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
        slot.Button.LayoutOrder=i
        slot.Number.Text=i<=10 and tostring(i%10) or ""
        local equipped=tool.Parent==character
        slot.Stroke.Color=equipped and Accent or Muted
        slot.Stroke.Transparency=equipped and 0 or .55
        slot.Stroke.Thickness=equipped and 2 or 1
        slot.Button.BackgroundTransparency=equipped and .02 or .13
    end
    sizeBar() refreshVisibility()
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
            failed=true customReady=false gui.Enabled=false core(true)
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
    gui:Destroy()
end)
