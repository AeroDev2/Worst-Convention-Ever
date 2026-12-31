-- v1.1.26 | Convention inventory: occupied cards, avatar, contextual actions.
local Players=game:GetService("Players")
local UIS=game:GetService("UserInputService")
local GuiService=game:GetService("GuiService")
local RS=game:GetService("ReplicatedStorage")
local player=Players.LocalPlayer
local Preview=require(assert(script.Parent:FindFirstChild("ItemPreview"),"ItemPreview not synced"))
local shared=RS:WaitForChild("WCE")
local config=require(shared.Config)
local I={}
I.__index=I
local bg=Color3.fromRGB(27,25,36)
local surface=Color3.fromRGB(43,40,54)
local edge=Color3.fromRGB(76,70,89)
local Theme=require(shared:WaitForChild("UITheme"))
local ink=Theme.White
local muted=Color3.fromRGB(181,175,192)
local gold=Color3.fromRGB(251,191,65)
local green=Color3.fromRGB(106,225,145)
local function make(class,parent,props)
    local o=Instance.new(class)
    for k,v in pairs(props or {}) do o[k]=v end
    Theme.normalizeObject(o)
    o.Parent=parent return o
end
local function round(o,n) make("UICorner",o,{CornerRadius=UDim.new(0,n or 8)}) end
local function text(parent,txt,size,color,pos,dim)
    return make("TextLabel",parent,{Position=pos or UDim2.new(),Size=dim or UDim2.fromScale(1,1),
        Text=txt,Font=Enum.Font.GothamMedium,TextColor3=color or ink,TextSize=size or 14,TextWrapped=true,
        TextXAlignment=Enum.TextXAlignment.Left,BackgroundTransparency=1})
end
local function button(parent,txt,fn,enabled)
    local b=make("TextButton",parent,{Text=txt,Size=UDim2.new(1,0,0,32),Font=Enum.Font.GothamBold,
        TextSize=12,TextWrapped=true,BackgroundColor3=enabled==false and bg or surface,
        TextColor3=enabled==false and muted or ink,AutoButtonColor=enabled~=false,Active=enabled~=false,BorderSizePixel=0})
    round(b,6)
    if enabled~=false then b.Activated:Connect(fn) end
    return b
end
local function list(parent,vertical,padding)
    return make("UIListLayout",parent,{FillDirection=vertical and Enum.FillDirection.Vertical or Enum.FillDirection.Horizontal,
        SortOrder=Enum.SortOrder.LayoutOrder,Padding=UDim.new(0,padding or 5)})
end
local function inside(o,ancestor)
    return o and ancestor and (o==ancestor or o:IsDescendantOf(ancestor))
end
local function hit(guiParent,point,object)
    if not object then return false end
    local inset=GuiService:GetGuiInset()
    local localPoint=point-inset
    for _,gui in ipairs(guiParent:GetGuiObjectsAtPosition(localPoint.X,localPoint.Y)) do
        if inside(gui,object) then return true end
    end
    return false
end
local function source(id,item)
    return Preview.source(id,item,player,shared)
end
local function viewport(parent,pos,dim)
    return make("ViewportFrame",parent,{Position=pos,Size=dim,BackgroundTransparency=1,
        Ambient=Color3.fromRGB(202,202,202),LightColor=Color3.fromRGB(255,242,222),
        LightDirection=Vector3.new(-1,-1,-1),Active=false})
end
local function avatarPreview(frame)
    frame:ClearAllChildren() frame.CurrentCamera=nil
    local char=player.Character
    if not char then return end
    local original=char.Archivable
    char.Archivable=true
    local ok,model=pcall(char.Clone,char)
    char.Archivable=original
    if not ok or not model then return end
    for _,o in ipairs(model:GetDescendants()) do
        if o:IsA("LuaSourceContainer") or o:IsA("Tool") or o:IsA("Sound") or o:IsA("BillboardGui")
            or o:IsA("ParticleEmitter") or o:IsA("Trail") or o:IsA("Beam") or o:IsA("Highlight") then o:Destroy()
        elseif o:IsA("BasePart") then o.Anchored=true o.CanCollide=false o.CanQuery=false o.CanTouch=false o.LocalTransparencyModifier=0
        elseif o:IsA("Humanoid") then o.DisplayDistanceType=Enum.HumanoidDisplayDistanceType.None
        elseif o:IsA("Animator") then o:Destroy() end
    end
    local world=make("WorldModel",frame,{})
    model.Parent=world
    model:PivotTo(CFrame.identity)
    local box,size=model:GetBoundingBox()
    local d=math.max(size.Y,size.X*1.1,1)*1.85+size.Z*.5
    local center=box.Position
    local cam=make("Camera",frame,{FieldOfView=34,CFrame=CFrame.lookAt(center+Vector3.new(d*.26,d*.06,-d),center)})
    frame.CurrentCamera=cam
end
function I.new(content,panel,guiParent,callbacks)
    local self=setmetatable({content=content,panel=panel,guiParent=guiParent,callbacks=callbacks,
        tab="Stock",category="All",page=1,query="",selected=nil,connections={}},I)
    self.connections[#self.connections+1]=UIS.InputChanged:Connect(function(input)
        if self.drag and input.UserInputType==Enum.UserInputType.MouseMovement then self:move(UIS:GetMouseLocation()) end
    end)
    self.connections[#self.connections+1]=UIS.InputEnded:Connect(function(input)
        if self.drag and input.UserInputType==Enum.UserInputType.MouseButton1 then self:finish(UIS:GetMouseLocation()) end
    end)
    self.connections[#self.connections+1]=UIS.WindowFocusReleased:Connect(function() self:cancelDrag() end)
    local function watchCharacter(char)
        self:cancelDrag()
        for _,c in ipairs(self.avatarConnections or {}) do c:Disconnect() end
        self.avatarConnections={}
        local function refresh(obj)
            if obj and not (obj:IsA("Accessory") or obj:IsA("Shirt") or obj:IsA("Pants") or obj:IsA("Humanoid")) then return end
            if self.avatarPending then return end
            self.avatarPending=true
            task.delay(.25,function()
                self.avatarPending=false
                if self.root and self.avatar then pcall(avatarPreview,self.avatar) end
            end)
        end
        if char then
            self.avatarConnections={char.ChildAdded:Connect(refresh),char.ChildRemoved:Connect(refresh)}
        end
        refresh()
    end
    self.connections[#self.connections+1]=player.CharacterAdded:Connect(watchCharacter)
    watchCharacter(player.Character)
    self.connections[#self.connections+1]=player.CharacterAppearanceLoaded:Connect(function()
        if self.root and self.avatar then pcall(avatarPreview,self.avatar) end
    end)
    -- Update on a responsive viewport resize, not on every account packet.
    self.connections[#self.connections+1]=content:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
        if self.root and not self.drag then
            if math.abs(content.AbsoluteSize.X-(self.width or 0))>12 then self:build()
            else self:fitHeight() end
        end
    end)
    -- A late asset repair should replace a text fallback without restarting.
    self.connections[#self.connections+1]=shared.DescendantAdded:Connect(function(obj)
        local parent=obj.Parent
        if not self.root or not parent or (parent.Name~="InventoryPreviews" and parent.Name~="Wearables" and parent.Name~="StandDisplays") then return end
        if self.assetRefresh then return end
        self.assetRefresh=true
        task.delay(.4,function()
            self.assetRefresh=false
            if self.root and not self.drag then self:cards() end
        end)
    end)
    self.connections[#self.connections+1]=guiParent:GetAttributeChangedSignal("WCE_UtilityIcons"):Connect(function()
        if self.root and not self.drag then self:build() end
    end)
    return self
end
function I:cancelDrag()
    self.drag=nil
    if self.ghost then self.ghost:Destroy() self.ghost=nil end
    self.guiParent:SetAttribute("WCE_DragItemId",nil)
    self.guiParent:SetAttribute("WCE_InventoryDragging",false)
end
function I:close()
    self:cancelDrag()
    if self.root then self.root:Destroy() self.root=nil end
    self.signature=nil self.avatar=nil self.rootLayout=nil
end
-- Used only when a visual renderer fails; normal closes retain the controller.
function I:destroy()
    self:close()
    for _,c in ipairs(self.connections) do c:Disconnect() end
    for _,c in ipairs(self.avatarConnections or {}) do c:Disconnect() end
    self.connections={} self.avatarConnections={}
end
function I:gear(id)
    local item=config.Items[id]
    if not item or not (self.state.Equipment or {})[id] or item.GearKind=="Pet" then return false end
    local selected=(self.state.ActiveGear or {}).Selected or {}
    if not selected[id] then self.callbacks.send("GearAdd",id) end
    return true
end
function I:select(id,add)
    if self.selected~=id then self.confirm=nil end
    self.selected=id
    if add then self:gear(id) end
    self:detail()
    self:updateSelection()
end
function I:move(point)
    local drag=self.drag
    if not drag then return end
    if not drag.active and (point-drag.start).Magnitude>=10 then
        drag.active=true
        local item=config.Items[drag.id]
        local selected=(self.state.ActiveGear or {}).Selected or {}
        if item and item.GearKind~="Pet" and (self.state.Equipment or {})[drag.id] and not selected[drag.id] then
            self.guiParent:SetAttribute("WCE_DragItemId",drag.id)
        end
        self.guiParent:SetAttribute("WCE_InventoryDragging",true)
        self.ghost=make("ScreenGui",self.guiParent,{Name="WCE_InventoryDrag",ResetOnSpawn=false,DisplayOrder=99,
            ScreenInsets=Enum.ScreenInsets.None,IgnoreGuiInset=true})
        local card=make("Frame",self.ghost,{Size=UDim2.fromOffset(68,68),BackgroundColor3=surface,BackgroundTransparency=.15,BorderSizePixel=0})
        round(card)
        local view=viewport(card,UDim2.fromOffset(2,2),UDim2.new(1,-4,1,-4))
        if not Preview.draw(source(drag.id,item),view,64,64,item) then
            local t=text(card,item.Category or "Item",13,ink) t.TextXAlignment=Enum.TextXAlignment.Center
        end
        make("UIStroke",card,{Color=gold,Thickness=1.5,Transparency=.1})
        drag.ghost=card
    end
    if drag.active and drag.ghost then drag.ghost.Position=UDim2.fromOffset(point.X+14,point.Y+12) end
end
function I:finish(point)
    local drag=self.drag
    if not drag then return end
    if not self.root or not self.root.Parent or self.guiParent:GetAttribute("WCE_InventoryOpen")~=true then self:cancelDrag() return end
    if drag.active then
        local hotbar=self.guiParent:FindFirstChild("WCE_Hotbar")
        local slots=hotbar and hotbar:FindFirstChild("Slots")
        local target=hotbar and hotbar:FindFirstChild("DragTarget")
        if hit(self.guiParent,point,slots) or hit(self.guiParent,point,target) then
            if not self:gear(drag.id) then self.callbacks.notice("Only usable tools can go in the hotbar.") end
        elseif not hit(self.guiParent,point,self.panel) and not hit(self.guiParent,point,self.guiParent:FindFirstChild("WCE_Topbar")) and not hit(self.guiParent,point,self.guiParent:FindFirstChild("WCE_InventoryDock")) then
            if (self.state.Inventory[drag.id] or 0)>0 then self.callbacks.send("InventoryDrop",drag.id)
            else self.callbacks.notice("Free equipment cannot be dropped as merchandise.") end
        end
    elseif hit(self.guiParent,point,drag.card) then self:select(drag.id,true) end
    self:cancelDrag()
    if self.dirty then self.dirty=false self:refresh() end
end
function I:updateSelection()
    for id,stroke in pairs(self.strokes or {}) do
        stroke.Color=id==self.selected and gold or edge
        stroke.Thickness=id==self.selected and 2 or 1
    end
end
function I:detail()
    if not self.details then return end
    self.details:ClearAllChildren()
    local details=self.details
    local item=self.selected and config.Items[self.selected]
    local id=self.selected
    local stock=item and (self.state.Inventory[id] or 0) or 0
    local gear=self.state.ActiveGear or {}
    local equipped=gear.Selected and gear.Selected[id]
    local wearable=item and (self.state.Wardrobe or {})[id]
    local access=item and (self.state.Equipment or {})[id]
    list(details,true,4)
    local function line(txt,height,col,size)
        local t=text(details,txt,size or 12,col or muted,nil,UDim2.new(1,0,0,height))
        t.LayoutOrder=#details:GetChildren() return t
    end
    local function action(txt,fn,on)
        local b=button(details,txt,fn,on) b.LayoutOrder=#details:GetChildren()
        b.Size=UDim2.new(1,0,0,27) return b
    end
    if self.tab=="Permits" then
        line("Business certification",23,gold,15)
        action("Apply for a permit",function() self.callbacks.open("Permits") end)
        action("Host certification panel",self.callbacks.panels)
        return
    end
    if not item then
        line("Your convention kit",24,gold,15)
        line("Select an item to inspect it. Click usable gear to add it to the hotbar.",55)
        action("Business",function() self.callbacks.open("Business") end)
        return
    end
    local heading=line(item.Name,34,ink,14) heading.TextScaled=true
    make("UITextSizeConstraint",heading,{MinTextSize=8,MaxTextSize=14})
    line(tostring(stock).." in sellable stock"..((access=="Free" or wearable=="Free") and "  •  Free personal use" or ""),24,muted,11)
    if access and item.GearKind=="Pet" then
        action(gear.Pet==id and "Dismiss pet" or "Bring pet along",function() self.callbacks.send(gear.Pet==id and "GearRemove" or "GearEquip",id) end)
    elseif access then
        action(equipped and "Remove from hotbar" or "Add to hotbar",function() self.callbacks.send(equipped and "GearRemove" or "GearAdd",id) end)
    elseif wearable then
        local wearing=(self.state.Equipped or {})[item.WearSlot]==id
        action(wearing and "Restore native "..item.WearSlot or "Wear",function()
            if wearing then self.callbacks.send("QuickWear","Native",item.WearSlot) else self.callbacks.send("QuickWear",id) end
        end)
    end
    if stock>0 then
        action(self.confirm==id and "Confirm drop 1" or "Drop 1 on floor",function()
            if self.confirm==id then self.confirm=nil self.callbacks.send("InventoryDrop",id) self:detail()
            else self.confirm=id self:detail() task.delay(3,function() if self.confirm==id then self.confirm=nil if self.root then self:detail() end end end) end
        end)
    end
    if stock==0 and access=="Free" then line("Personal access only — not transferable.",28,muted,11) end
end
function I:ids()
    local map=self.tab=="Stock" and self.state.Inventory or self.tab=="Wardrobe" and self.state.Wardrobe
        or self.tab=="Equipment" and self.state.Equipment or self.state.Permits
    if self.tab=="Permits" then
        map={} for id in pairs(config.Permits) do map[id]=(self.state.Permits or {})[id] or "Not applied" end
    end
    local ids,categories={},{}
    local query=self.query:lower()
    for id,n in pairs(map or {}) do
        local item=self.tab=="Permits" and config.Permits[id] or config.Items[id]
        if item and n~=0 and n~=false then
            local cat=item.Category or item.WearSlot or "Other"
            categories[cat]=true
            if (self.category=="All" or self.category==cat) and (query=="" or item.Name:lower():find(query,1,true)) then ids[#ids+1]=id end
        end
    end
    table.sort(ids,function(a,b)
        local catalog=self.tab=="Permits" and config.Permits or config.Items
        local an,bn=catalog[a].Name,catalog[b].Name
        return an==bn and a<b or an<bn
    end)
    local cats={"All"}
    local sorted={}
    for c in pairs(categories) do sorted[#sorted+1]=c end
    table.sort(sorted)
    for _,c in ipairs(sorted) do cats[#cats+1]=c end
    return ids,cats
end
function I:cards()
    if not self.grid then return end
    self.grid:ClearAllChildren() self.strokes={}
    local ids,cats=self:ids()
    if self.categoryButton then self.categoryButton.Text=self.category.." ▾" end
    self.categories=cats
    local columns=math.clamp(math.floor(((self.width or 600)-10)/102),2,8)
    local perPage=columns*3
    local maxPage=math.max(1,math.ceil(#ids/perPage))
    self.page=math.clamp(self.page,1,maxPage)
    local count=math.min(perPage,math.max(0,#ids-(self.page-1)*perPage))
    local cardWidth=math.floor(((self.width or 600)-12-(columns-1)*6)/columns)
    local height=cardWidth
    self.grid.Size=UDim2.new(1,0,0,math.max(38,math.ceil(count/columns)*(height+6)))
    self.pager.Size=UDim2.new(1,0,0,maxPage>1 and 30 or 0)
    self.pager.Visible=maxPage>1
    self.pageLabel.Text=self.page.." / "..maxPage
    self.prev.Active=self.page>1 self.next.Active=self.page<maxPage
    if count==0 then
        local t=text(self.grid,self.tab=="Equipment" and "No matching personal gear. Unlock a permit or acquire equipment." or "No matching items.",13,muted)
        t.TextXAlignment=Enum.TextXAlignment.Center
    else
        make("UIGridLayout",self.grid,{CellSize=UDim2.fromOffset(cardWidth,height),CellPadding=UDim2.fromOffset(6,6),
            SortOrder=Enum.SortOrder.LayoutOrder,FillDirectionMaxCells=columns})
        for idx=(self.page-1)*perPage+1,(self.page-1)*perPage+count do
            local id=ids[idx]
            local permit=self.tab=="Permits"
            local item=permit and config.Permits[id] or config.Items[id]
            local card=make("TextButton",self.grid,{Name="Item_"..id,Text="",BackgroundColor3=surface,BorderSizePixel=0,
                AutoButtonColor=true,LayoutOrder=idx,Selectable=true})
            round(card,7)
            local stroke=make("UIStroke",card,{Color=edge,Thickness=1})
            self.strokes[id]=stroke
            local available=(self.state.Inventory or {})[id] or 0
            if permit then
                local status=text(card,(self.state.Permits or {})[id] or "Not applied",12,gold,UDim2.fromOffset(5,6),UDim2.new(1,-10,0,54))
                status.TextXAlignment=Enum.TextXAlignment.Center
            else
                local view=viewport(card,UDim2.fromOffset(2,2),UDim2.new(1,-4,1,-4))
                local shown=Preview.draw(source(id,item),view,cardWidth-4,height-4,item)
                if not shown then local t=text(card,item.Category or "Item",11,muted,UDim2.fromOffset(5,13),UDim2.new(1,-10,0,40)) t.TextXAlignment=Enum.TextXAlignment.Center end
                local onbar=((self.state.ActiveGear or {}).Selected or {})[id]
                local worn=item.WearSlot and (self.state.Equipped or {})[item.WearSlot]==id
                local status=available>0 and ("×"..available..((onbar or worn) and " ✓" or "")) or (onbar or worn) and "✓" or nil
                if status then
                    local t=text(card,status,13,(onbar or worn) and green or ink,UDim2.fromOffset(4,3),UDim2.fromOffset(55,17))
                    t.TextXAlignment=Enum.TextXAlignment.Left t.ZIndex=3
                    make("UIStroke",t,{Color=Theme.Black,Thickness=1.5,Transparency=0})
                end
            end
            local name=text(card,item.Name,11,ink,UDim2.new(0,4,1,-28),UDim2.new(1,-8,0,26))
            name.TextXAlignment=Enum.TextXAlignment.Center name.TextScaled=true name.ZIndex=5
            name.Visible=permit
            if not permit then
                -- Names appear only while hovered/focused; the full square
                -- belongs to the artwork. The selected detail is accessible.
                name.BackgroundColor3=Theme.Black name.BackgroundTransparency=.18
                name.Size=UDim2.new(1,-4,0,32) name.Position=UDim2.new(0,2,1,-34)
                round(name,4)
                card.MouseEnter:Connect(function() name.Visible=true end)
                card.MouseLeave:Connect(function() name.Visible=false end)
                card.SelectionGained:Connect(function() name.Visible=true end)
                card.SelectionLost:Connect(function() name.Visible=false end)
            end
            make("UIStroke",name,{Color=Theme.Black,Thickness=1.25,Transparency=.08})
            make("UITextSizeConstraint",name,{MinTextSize=7,MaxTextSize=12})
            if permit then
                card.Activated:Connect(function() self.callbacks.open("Permits") end)
            else
                card.InputBegan:Connect(function(input)
                    if input.UserInputType==Enum.UserInputType.MouseButton1 then
                        self:cancelDrag()
                        self.drag={id=id,card=card,start=UIS:GetMouseLocation(),active=false}
                    end
                end)
                card.Activated:Connect(function(input)
                    if not input or input.UserInputType~=Enum.UserInputType.MouseButton1 then self:select(id,true) end
                end)
            end
        end
    end
    self:updateSelection()
end
function I:fitHeight()
    if not self.root or not self.root.Parent or not self.rootLayout or self.guiParent:GetAttribute("WCE_InventoryOpen")~=true then return end
    local measured=self.rootLayout.AbsoluteContentSize.Y
    if measured<1 then return end
    local parent=self.panel.Parent
    if not parent or parent.AbsoluteSize.Y<1 then return end
    local hotbar=config.Hotbar
    local reserve=math.ceil((hotbar.SlotSize or 72)*(hotbar.SelectedScale or 1.16))+18
    local maxHeight=math.max(120,math.min(720,parent.AbsoluteSize.Y-reserve))
    local desired=math.floor(math.clamp(measured+48,math.min(200,maxHeight),maxHeight))
    local size=self.panel.Size
    if size.Y.Scale~=0 or size.Y.Offset~=desired then
        self.panel.Size=UDim2.new(size.X.Scale,size.X.Offset,0,desired)
    end
end
function I:build()
    if self.root then self.root:Destroy() end
    self.width=math.max(220,self.content.AbsoluteSize.X-8)
    local root=make("Frame",self.content,{Name="ConventionInventory",Size=UDim2.new(1,-5,0,0),AutomaticSize=Enum.AutomaticSize.Y,BackgroundTransparency=1})
    self.root=root
    self.rootLayout=list(root,true,4)
    self.rootLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        if self.root==root then self:fitHeight() end
    end)
    local tabs=make("Frame",root,{LayoutOrder=1,Size=UDim2.new(1,0,0,28),BackgroundTransparency=1}) list(tabs,false,4)
    for index,tab in ipairs({"Equipment","Stock","Wardrobe","Permits"}) do
        local b=button(tabs,tab,function() self.tab=tab self.category="All" self.page=1 self.selected=nil self.confirm=nil self:build() end)
        b.Size=UDim2.new(.25,-3,1,0) b.LayoutOrder=index
        if self.tab==tab then b.TextColor3=gold b.BackgroundColor3=edge end
    end
    local hero=make("Frame",root,{Size=UDim2.new(1,0,0,156),BackgroundColor3=bg,BorderSizePixel=0,LayoutOrder=2})
    round(hero)
    local avatarWidth=math.clamp(math.floor(self.width*.39),94,230)
    self.avatar=viewport(hero,UDim2.fromOffset(0,0),UDim2.new(0,avatarWidth,1,0))
    pcall(avatarPreview,self.avatar)
    self.details=make("Frame",hero,{Position=UDim2.fromOffset(avatarWidth+7,5),Size=UDim2.new(1,-avatarWidth-14,1,-10),BackgroundTransparency=1})
    self:detail()
    local tools=make("Frame",root,{Size=UDim2.new(1,0,0,34),BackgroundTransparency=1,LayoutOrder=3})
    local search=make("TextBox",tools,{PlaceholderText="Search items",Text=self.query,TextSize=13,Font=Enum.Font.GothamMedium,
        TextColor3=ink,PlaceholderColor3=muted,BackgroundColor3=surface,ClearTextOnFocus=false,
        Size=UDim2.new(.64,-3,1,0),BorderSizePixel=0}) round(search)
    self.categoryButton=button(tools,self.category.." ▾",function()
        local picker=self.categoryPicker
        if picker.Visible then picker.Visible=false picker.Size=UDim2.new(1,0,0,0) return end
        picker:ClearAllChildren() list(picker,true,3)
        for index,cat in ipairs(self.categories or {"All"}) do
            local b=button(picker,cat,function()
                self.category=cat self.page=1 picker.Visible=false picker.Size=UDim2.new(1,0,0,0) self:cards()
            end)
            b.Size=UDim2.new(1,-5,0,27) b.LayoutOrder=index
            if cat==self.category then b.TextColor3=gold end
        end
        picker.Size=UDim2.new(1,0,0,math.min(120,#(self.categories or {"All"})*30))
        picker.Visible=true
    end)
    self.categoryButton.Position=UDim2.new(.64,3,0,0) self.categoryButton.Size=UDim2.new(.36,-3,1,0)
    search:GetPropertyChangedSignal("Text"):Connect(function() self.query=search.Text self.page=1 self:cards() end)
    self.categoryPicker=make("ScrollingFrame",root,{Size=UDim2.new(1,0,0,0),BackgroundTransparency=1,
        Visible=false,LayoutOrder=4,ScrollBarThickness=4,CanvasSize=UDim2.new(),AutomaticCanvasSize=Enum.AutomaticSize.Y})
    self.grid=make("Frame",root,{Size=UDim2.new(1,0,0,38),BackgroundTransparency=1,LayoutOrder=5})
    self.pager=make("Frame",root,{Size=UDim2.new(1,0,0,30),BackgroundTransparency=1,LayoutOrder=6})
    self.prev=button(self.pager,"‹",function() self.page-=1 self:cards() end) self.prev.Size=UDim2.fromOffset(45,30)
    self.next=button(self.pager,"›",function() self.page+=1 self:cards() end) self.next.AnchorPoint=Vector2.new(1,0) self.next.Position=UDim2.fromScale(1,0) self.next.Size=UDim2.fromOffset(45,30)
    self.pageLabel=text(self.pager,"",12,muted,UDim2.fromOffset(46,0),UDim2.new(1,-92,1,0)) self.pageLabel.TextXAlignment=Enum.TextXAlignment.Center
    -- Utility shortcuts live in the native-safe top-left bar; use a
    -- compact fallback only when they cannot fit or were not synced.
    if self.guiParent:GetAttribute("WCE_UtilityIcons")~=true then
        local actions=make("Frame",root,{Size=UDim2.new(1,0,0,30),BackgroundTransparency=1,LayoutOrder=7})
        list(actions,false,4)
        for index,v in ipairs({{self.pending and "Review offer" or "Trade / give",self.callbacks.trade,self.pending~=nil or self.state.PeerEnabled},
            {"Robux shop",self.callbacks.robux,true},{"Settings",function() self.callbacks.open("Settings") end,true}}) do
            local b=button(actions,v[1],v[2],v[3]) b.LayoutOrder=index b.Size=UDim2.new(1/3,-3,1,0)
        end
    end
    self:cards()
    task.defer(function() if self.root==root then self:fitHeight() end end)
end
function I:refresh()
    if not self.root or not self.root.Parent then self:build() else
        self:detail() self:cards()
        if self.avatar then pcall(avatarPreview,self.avatar) end
    end
end
function I:render(state,pending)
    local parts={}
    for _,map in ipairs({state.Inventory or {},state.Equipment or {},state.Wardrobe or {},state.Permits or {},state.Equipped or {},(state.ActiveGear or {}).Selected or {}}) do
        local entries={}
        for k,v in pairs(map) do entries[#entries+1]=tostring(k)..":"..tostring(v) end
        table.sort(entries) parts[#parts+1]=table.concat(entries,"|")
    end
    parts[#parts+1]=tostring((state.ActiveGear or {}).Pet)
    parts[#parts+1]=tostring(state.PeerEnabled)
    parts[#parts+1]=tostring(pending and pending.Id)
    local sig=table.concat(parts,";")
    local rebuild=self.pending~=pending or not self.state or self.state.PeerEnabled~=state.PeerEnabled
    self.state=state self.pending=pending
    if self.signature==sig and self.root and self.root.Parent then return end
    self.signature=sig
    if self.drag then self.dirty=true return end
    if rebuild then self:build() else self:refresh() end
end
return I
