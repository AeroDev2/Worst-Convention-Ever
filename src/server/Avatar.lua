-- Mirror-only game wardrobe overlay on the player's native Roblox avatar | v0.10.0
local Players=game:GetService("Players")
local ReplicatedStorage=game:GetService("ReplicatedStorage")
local U=require(script.Parent.Util)
local A=require(script.Parent.AchievementData)
local Access=require(script.Parent.EquipmentAccess)
local Avatar={}
Avatar.__index=Avatar
function Avatar.new(ctx)
    return setmetatable({ctx=ctx,sessions={},baselines={},connections={}},Avatar)
end
local function cleanWearable(clone)
    for _,d in ipairs(clone:GetDescendants()) do
        if d:IsA("LuaSourceContainer") or d:IsA("ProximityPrompt") or d:IsA("ClickDetector") then d:Destroy()
        elseif d:IsA("BasePart") then d.Anchored=false d.CanCollide=false d.CanTouch=false d.Massless=true end
    end
end
function Avatar:template(item,slot,char)
    local assets=ReplicatedStorage.WCE:FindFirstChild("Assets")
    local folder=assets and assets:FindFirstChild("Wearables")
    local asset=folder and folder:FindFirstChild(item.Template)
    if not asset then return nil end
    if slot=="Shirt" or slot=="Pants" then
        if self.ctx.clothing then return self.ctx.clothing:template(item) end
        return asset:IsA(slot) and asset or nil
    end
    if slot=="Hat" and asset:IsA("Accessory") then
        local handle=asset:FindFirstChild("Handle")
        if not handle or not handle:IsA("BasePart") then return nil end
        for _,attachment in ipairs(handle:GetChildren()) do
            if attachment:IsA("Attachment") then
                for _,part in ipairs(char:GetChildren()) do
                    if part:IsA("BasePart") and part:FindFirstChild(attachment.Name) and part[attachment.Name]:IsA("Attachment") then return asset end
                end
            end
        end
    end
    return nil
end
function Avatar:discard(p)
    local b=self.baselines[p]
    if b then
        -- Detached native instances belong only to this character; never reuse on respawn.
        for _,list in pairs(b.Native) do
            for _,obj in ipairs(list) do if obj.Parent==nil then obj:Destroy() end end
        end
        for _,obj in ipairs(b.NativeColors) do if obj.Parent==nil then obj:Destroy() end end
    end
    self.baselines[p]=nil self.sessions[p]=nil
end
function Avatar:capture(p,char)
    local old=self.baselines[p]
    if old and old.Char==char then return old end
    self:discard(p)
    if p.Character~=char or not char:FindFirstChildOfClass("Humanoid") then return nil end
    local b={Char=char,Native={Hat={},Shirt={},Pants={}},NativeColors={},Colors={},Custom={}}
    for _,obj in ipairs(char:GetChildren()) do
        if obj:IsA("Shirt") then table.insert(b.Native.Shirt,obj)
        elseif obj:IsA("Pants") then table.insert(b.Native.Pants,obj)
        elseif obj:IsA("Accessory") and obj.AccessoryType==Enum.AccessoryType.Hat then table.insert(b.Native.Hat,obj)
        elseif obj:IsA("BodyColors") then table.insert(b.NativeColors,obj)
        elseif obj:IsA("BasePart") then b.Colors[obj]=obj.Color end
    end
    self.baselines[p]=b
    return b
end
function Avatar:slot(p,b,slot,id)
    if p.Character~=b.Char then return false end
    local char=b.Char
    local old=b.Custom[slot]
    if id=="Native" then
        if old then old:Destroy() b.Custom[slot]=nil end
        for _,obj in ipairs(b.Native[slot]) do
            if obj.Parent==nil then obj.Parent=char end
        end
        return true
    end
    local item=self.ctx.config.Items[id]
    local template=item and item.WearSlot==slot and self:template(item,slot,char)
    if not template then return false end
    local clone
    local ok=pcall(function()
        clone=template:Clone() cleanWearable(clone) clone.Name="WCE_Worn_"..slot
        if slot=="Hat" then
            local handle=clone:FindFirstChild("Handle")
            local stale=handle and handle:FindFirstChild("AccessoryWeld")
            if stale then stale:Destroy() end
            local rigid=clone:FindFirstChild("AccessoryRigidConstraint",true)
            if rigid then rigid:Destroy() end
            char:FindFirstChildOfClass("Humanoid"):AddAccessory(clone)
            assert(handle:FindFirstChild("AccessoryWeld") or clone:FindFirstChild("AccessoryRigidConstraint",true),"Accessory failed to attach")
        else clone.Parent=char end
    end)
    if not ok then if clone then clone:Destroy() end return false end
    if old then old:Destroy() end
    for _,obj in ipairs(b.Native[slot]) do if obj.Parent==char then obj.Parent=nil end end
    b.Custom[slot]=clone
    return true
end
function Avatar:color(p,b,id)
    if p.Character~=b.Char then return false end
    local palette=self.ctx.config.Avatar.BodyColors[id]
    if id~="Native" and not palette then return false end
    if b.CustomColors then b.CustomColors:Destroy() b.CustomColors=nil end
    if id=="Native" then
        for part,color in pairs(b.Colors) do if part.Parent==b.Char then part.Color=color end end
        for _,obj in ipairs(b.NativeColors) do if obj.Parent==nil then obj.Parent=b.Char end end
    else
        for _,obj in ipairs(b.NativeColors) do if obj.Parent==b.Char then obj.Parent=nil end end
        local color=Color3.fromRGB(palette.R,palette.G,palette.B)
        local appearance=Instance.new("BodyColors")
        appearance.HeadColor3=color appearance.TorsoColor3=color
        appearance.LeftArmColor3=color appearance.RightArmColor3=color
        appearance.LeftLegColor3=color appearance.RightLegColor3=color
        appearance.Parent=b.Char b.CustomColors=appearance
    end
    return true
end
function Avatar:restore(p,char)
    local data=self.ctx.profiles:get(p)
    if not data or p.Character~=char then return end
    local b=self:capture(p,char)
    if not b then return end
    for _,slot in ipairs(self.ctx.config.Avatar.Slots) do
        local id=data.Appearance.Wearing[slot]
        if id and not self:slot(p,b,slot,id) then self.ctx:notice(p,"A saved "..slot.." cannot attach. It remains in your wardrobe.") end
    end
    if data.Appearance.BodyColor~="Native" then self:color(p,b,data.Appearance.BodyColor) end
end
-- Defaults may arrive asynchronously after CharacterAppearanceLoaded.
-- Retry a still-reserved saved slot, never an item the player has unequipped.
function Avatar:refreshClothingTemplate(name)
    for p,b in pairs(self.baselines) do
        local data=self.ctx.profiles:get(p)
        if data and p.Character==b.Char and b.Char.Parent then
            for _,slot in ipairs({"Shirt","Pants"}) do
                local id=data.Appearance.Wearing[slot]
                local item=id and self.ctx.config.Items[id]
                if item and item.Template==name and not b.Custom[slot] then self:slot(p,b,slot,id) end
            end
        end
    end
end
function Avatar:watch(p)
    if self.connections[p] then return end
    self.connections[p]={
        p.CharacterAppearanceLoaded:Connect(function(char) self:restore(p,char) end),
        p.CharacterRemoving:Connect(function(char)
            if self.baselines[p] and self.baselines[p].Char==char then self:discard(p) end
        end)
    }
    if p.Character and p:HasAppearanceLoaded() then self:restore(p,p.Character) end
end
function Avatar:show(p)
    local data=self.ctx.profiles:get(p)
    if not data then return end
    local available={}
    for id,item in pairs(self.ctx.config.Items) do
        if item.WearSlot and Access.canUse(data,self.ctx.config,id) and p.Character and self:template(item,item.WearSlot,p.Character) then available[id]=true end
    end
    self.ctx:send(p,"Panel",{Kind="Mirror",Appearance=data.Appearance,Available=available})
end
function Avatar:open(p,room)
    local root=U.root(p)
    if not root or not self.ctx.profiles:get(p) or not self.ctx.hotel:canAccess(p,room)
        or not U.inside(room.Bounds,root.Position) or not room.Mirror or not U.canInteract(p,room.Mirror,self.ctx.config.InteractionDistance+2) then return end
    if not self.baselines[p] or self.baselines[p].Char~=p.Character then
        if not p:HasAppearanceLoaded() then self.ctx:notice(p,"Wait for your native avatar to load.") return end
        self:restore(p,p.Character)
    end
    if not self.baselines[p] then return end
    self.sessions[p]={Room=room,Character=p.Character,Expires=os.clock()+self.ctx.config.Avatar.MirrorSeconds}
    self:show(p)
end
function Avatar:session(p)
    local s=self.sessions[p]
    local root=U.root(p)
    local b=self.baselines[p]
    if s and b and b.Char==p.Character and s.Character==p.Character and s.Expires>=os.clock() and root
        and self.ctx.hotel:canAccess(p,s.Room) and U.inside(s.Room.Bounds,root.Position)
        and U.canInteract(p,s.Room.Mirror,self.ctx.config.InteractionDistance+4) and self.ctx.profiles:get(p) then return b end
    self.ctx:notice(p,"Return to an authorized hotel mirror.") return nil
end
function Avatar:wear(p,slot,id,quick)
    local b
    if quick then
        if self.ctx.panels and self.ctx.panels.hosts[p] or not U.root(p) or U.isDown(p.Character) then return end
        b=self.baselines[p]
        if not b or b.Char~=p.Character then self.ctx:notice(p,"Wait for your avatar to load.") return end
    else b=self:session(p) end
    local data=self.ctx.profiles:get(p)
    if not b or not data or not U.str(slot) or not U.str(id) or not b.Native[slot] then return end
    Access.remember(data,self.ctx.config)
    data.Appearance.Personal=data.Appearance.Personal or {}
    local old=data.Appearance.Wearing[slot]
    local reserved=old and not data.Appearance.Personal[slot]
    if old==id or (not old and id=="Native") then return end
    if reserved and (data.Inventory[old] or 0)>=self.ctx.config.MaxItemCount then self.ctx:notice(p,"Free an inventory slot before removing this item.") return end
    if id~="Native" then
        local item=self.ctx.config.Items[id]
        if not item or item.WearSlot~=slot or not Access.canUse(data,self.ctx.config,id) then self.ctx:notice(p,"That wearable is not unlocked.") return end
    end
    if not self:slot(p,b,slot,id) then self.ctx:notice(p,"Wearable asset is missing or incompatible with this rig.") return end
    if reserved then data.Inventory[old]=(data.Inventory[old] or 0)+1 end
    if id=="Native" then data.Appearance.Wearing[slot]=nil data.Appearance.Personal[slot]=nil else
        data.Appearance.Wearing[slot]=id
        data.Appearance.Personal[slot]=true
        A.add(data,"Wardrobe",1)
    end
    if self.ctx.attendance then self.ctx.attendance:touch(p) end
    self.ctx:state(p)
    if not quick then self:show(p) end
end
function Avatar:setColor(p,id)
    local b=self:session(p)
    local data=self.ctx.profiles:get(p)
    if not b or not data or not U.str(id) or not self:color(p,b,id) then return end
    data.Appearance.BodyColor=id
    if id~="Native" then A.add(data,"Wardrobe",1) end
    if self.ctx.attendance then self.ctx.attendance:touch(p) end
    self.ctx:state(p) self:show(p)
end
function Avatar:remove(p)
    for _,connection in ipairs(self.connections[p] or {}) do connection:Disconnect() end
    self.connections[p]=nil self:discard(p)
end
return Avatar
