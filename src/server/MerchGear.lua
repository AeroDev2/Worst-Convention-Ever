-- WCE v1.1.14 | native-equivalent NPC grip and server-owned merchandise equipment, consumables and cats.
local Players=game:GetService("Players")
local SS=game:GetService("ServerStorage")
local Debris=game:GetService("Debris")
local PhysicsService=game:GetService("PhysicsService")
local Pathfinding=game:GetService("PathfindingService")
local U=require(script.Parent.Util)
local Art=require(script.Parent.MerchantArt)
local Audio=require(script.Parent.EventAudio)
local WeaponAnim=require(script.Parent.WeaponAnimations)
local DroppedGear=require(script.Parent.DroppedGear)
local Projectiles=require(script.Parent.CombatProjectiles)
local Actions=require(script.Parent.MerchActions)
local Access=require(script.Parent.EquipmentAccess)
local G={}
G.__index=G
local V=Vector3.new
local kinds={Sword=true,Polearm=true,Gun=true,Laser=true,Fish=true,Magic=true,Spray=true,Pet=true,Soda=true,Grenade=true,Toy=true,Coil=true,Potion=true}
local weapons={Sword=true,Polearm=true,Gun=true,Laser=true,Fish=true,Magic=true,Grenade=true}
local function living(model)
    local hum=model and model:FindFirstChildOfClass("Humanoid")
    local root=model and U.part(model,"HumanoidRootPart")
    return hum and root and model:IsDescendantOf(workspace) and hum.Health>0 and not U.isDown(model) and hum,root
end
local function cast(origin,delta,exclude)
    local p=RaycastParams.new() p.FilterType=Enum.RaycastFilterType.Exclude
    p.FilterDescendantsInstances=exclude p.IgnoreWater=true
    return workspace:Raycast(origin,delta,p)
end
local function targetModel(part)
    local p=part
    while p and p~=workspace do
        if p:IsA("Model") and p:FindFirstChildOfClass("Humanoid") then return p end
        p=p.Parent
    end
end
local function visual(parent,cf,size,color,life)
    local p=Instance.new("Part") p.Name="WCE_MerchEffect"
    p.Size=size p.CFrame=cf p.Color=color p.Material=Enum.Material.Neon
    p.Anchored=true p.CanCollide=false p.CanTouch=false p.CanQuery=false p.Parent=parent
    Debris:AddItem(p,life) return p
end
function G.new(ctx)
    local self=setmetatable({ctx=ctx,players={},npcs={},pets={},paint={},fish={},petJobs=0},G)
    self.actions=Actions.new(self)
    -- Fish collide with the environment, but never form a solid barrier for
    -- the ambient crowd or other fish. Don't change any character group.
    self.fishCollision=pcall(function()
        if not PhysicsService:IsCollisionGroupRegistered("WCE_ThrownFish") then PhysicsService:RegisterCollisionGroup("WCE_ThrownFish") end
        PhysicsService:CollisionGroupSetCollidable("WCE_ThrownFish","WCE_ThrownFish",false)
        if PhysicsService:IsCollisionGroupRegistered("WCE_AmbientCrowd") then
            PhysicsService:CollisionGroupSetCollidable("WCE_ThrownFish","WCE_AmbientCrowd",false)
        end
    end)
    local dropOK,drops=pcall(DroppedGear.new,ctx)
    if dropOK then self.drops=drops else U.warn("NPC drops unavailable: "..tostring(drops)) end
    local boltOK,bolts=pcall(Projectiles.new,ctx,self)
    if boltOK then self.bolts=bolts else U.warn("Combat projectiles unavailable: "..tostring(bolts)) end
    task.spawn(function()
        while not ctx.profiles.closing do
            task.wait(.25)
            local ok,err=pcall(function() self:tick(os.clock()) end)
            if not ok then U.warn("Merchandise gear recovered: "..tostring(err)) task.wait(1) end
        end
        for _,r in pairs(self.players) do self:clearPlayer(r) self:clear(r,"Pet") end
        for _,r in pairs(self.npcs) do self:clearShowcase(r) self:clear(r,"Tool") self:clear(r,"Pet") end
        if self.drops then self.drops:close() end
        if self.bolts then self.bolts:close() end
    end)
    task.spawn(function()
        while not ctx.profiles.closing do
            task.wait(.045)
            local ok,why=pcall(self.fishTick,self,os.clock())
            if not ok then U.warn("Fish simulation recovered: "..tostring(why)) task.wait(.5) end
        end
        for model in pairs(self.fish) do self:discardFish(model) end
    end)
    return self
end
function G:clear(r,slot,finishAttack)
    local e=r[slot] if not e then return end
    if slot=="Tool" and r.Charge and r.Charge.Entry==e then self:cancelCharge(r) end
    r[slot]=nil
    if r.Player and slot=="Tool" and r.Tools and r.Tools[e.Id]==e then r.Tools[e.Id]=nil end
    if e.EventLoan and r.EventTool==e then r.EventTool=nil end
    if slot=="Tool" then WeaponAnim.clear(e,finishAttack) end
    if e.Conn then e.Conn:Disconnect() end
    if slot=="Pet" then self.pets[e]=nil end
    if e.Model then e.Model:Destroy() end
end
function G:join(p)
    if self.players[p] then return end
    local r={Player=p,Tools={},Selected={}}
    self.players[p]=r
    r.Conn=p.CharacterRemoving:Connect(function() self:clearPlayer(r) self:clear(r,"Pet") end)
end
function G:remove(p)
    local r=self.players[p] if not r then return end
    self:clearPlayer(r) self:clear(r,"Pet")
    if r.Conn then r.Conn:Disconnect() end
    self.players[p]=nil
end
function G:removeNPC(npc)
    local r=self.npcs[npc] if not r then return end
    self.npcs[npc]=nil
    if r.Death then r.Death:Disconnect() r.Death=nil end
    if not npc.ConventionParticipant and npc.Hum.Health<=0 and r.Tool and (r.Tool.Model.Parent==npc.Model or r.Tool.NativeKnight) and self.drops then
        local ok,err=pcall(self.drops.spawn,self.drops,npc,r.Tool)
        if not ok then U.warn("NPC equipment drop: "..tostring(err)) end
    end
    self:clearShowcase(r) self:clear(r,"Tool") self:clear(r,"Pet")
end
-- Only explicitly selected personal equipment gets a hotbar Tool.
-- Consumable tools refer to live stock; durable Tools are non-transferable views.
function G:clearEventWeapon(p)
    local r=self.players[p] local e=r and r.EventTool
    if not e then return end
    r.EventTool=nil
    if r.Tool==e then r.Tool=nil end
    if e.Conn then e.Conn:Disconnect() end
    WeaponAnim.clear(e)
    if e.Model then e.Model:Destroy() end
end
function G:giveEventWeapon(p,id,char)
    local r=self.players[p] local item=self.ctx.config.Items[id]
    local event=self.ctx.conventionEvents
    local member=event and event.byPlayer[p]
    local hum=char and char:FindFirstChildOfClass("Humanoid")
    if not r or not member or member.Model~=char or not event.active or event.active.Phase~="Prep"
        or not event.active.Choices[id] or not item or not hum or hum.Health<=0 or p.Character~=char
        or (item.GearKind~="Sword" and item.GearKind~="Polearm") then return false end
    local tool=Art.tool(item.Template)
    if not tool then return false end
    self:clearEventWeapon(p)
    tool.Name=item.Name tool.CanBeDropped=false
    tool:SetAttribute("WCE_ItemId",id) tool:SetAttribute("WCE_EventLoan",true)
    tool:SetAttribute("WCE_WeaponKind",item.GearKind)
    local e={Model=tool,Id=id,Character=char,Next=0,EventLoan=true}
    r.EventTool=e
    e.Conn=tool.Activated:Connect(function()
        if p.Character~=char or tool.Parent~=char or r.EventTool~=e then return end
        local ok,err=pcall(function()
            if not e.Loaded then e.Loaded=true WeaponAnim.load(self.ctx,e,item,hum) end
            r.Tool=e self:use(r)
        end)
        if not ok then U.warn("Event weapon action: "..tostring(err)) end
    end)
    local backpack=p:FindFirstChildOfClass("Backpack")
    if not backpack then self:clearEventWeapon(p) return false end
    tool.Parent=backpack
    hum:EquipTool(tool)
    return true
end
function G:clearPlayer(r)
    self:cancelCharge(r)
    self:clearEventWeapon(r.Player)
    for id,e in pairs(r.Tools or {}) do
        if e.Conn then e.Conn:Disconnect() end
        WeaponAnim.clear(e)
        if e.Model then e.Model:Destroy() end
        r.Tools[id]=nil
    end
    r.Tool=nil
    if self.actions then self.actions:coil(r,nil) end
end
function G:playerActive(r)
    if r.EventTool and r.EventTool.Model.Parent==r.Player.Character then return r.EventTool end
    for _,e in pairs(r.Tools or {}) do
        if e.Model.Parent==r.Player.Character then return e end
    end
end
function G:sync(p,data)
    local r=self.players[p] if not r then return end
    local character=p.Character
    local hum=character and character:FindFirstChildOfClass("Humanoid")
    local backpack=p:FindFirstChildOfClass("Backpack")
    local old=r.Tool
    local changed=false
    r.Selected=r.Selected or {}
    Access.remember(data,self.ctx.config)
    for id in pairs(r.Selected) do
        if not Access.canUse(data,self.ctx.config,id) then r.Selected[id]=nil changed=true end
    end
    for id,e in pairs(r.Tools) do
        if not r.Selected[id] or e.Character~=character or not e.Model.Parent then
            if e.Conn then e.Conn:Disconnect() end
            WeaponAnim.clear(e) e.Model:Destroy() r.Tools[id]=nil changed=true
        end
    end
    local pet=r.Pet
    if pet and (not Access.canUse(data,self.ctx.config,pet.Id) or pet.Character~=character or not pet.Model.Parent) then self:clear(r,"Pet") end
    if hum and hum.Health>0 and backpack then
        for id in pairs(r.Selected) do
            local item=self.ctx.config.Items[id]
            if item and kinds[item.GearKind] and item.GearKind~="Pet" and not r.Tools[id] and (not self.ctx.assetReady or self.ctx.assetReady(item)) then
                local tool=Art.tool(item.Template)
                if tool then
                    tool.Name=item.Name
                    tool.CanBeDropped=false
                    tool:SetAttribute("WCE_ItemId",id) tool:SetAttribute("WCE_WeaponKind",item.GearKind)
                    local aimed=item.GearKind=="Gun" or item.GearKind=="Laser" or item.GearKind=="Magic" or item.GearKind=="Grenade"
                    if aimed then tool:SetAttribute("WCE_LaserGun",true) end
                    if item.GearKind=="Gun" then
                        local rig=hum.RigType==Enum.HumanoidRigType.R15 and "R15" or "R6"
                        tool.Grip=WeaponAnim.gunGrip(tool,rig)
                        tool:AddTag("WCE_GunAim")
                    end
                    tool.ToolTip=item.GearKind=="Gun" and "Aim and click to fire • 3.5s reload" or item.GearKind=="Magic" and "Hold to charge • release to cast" or "Select and click to use"
                    local e={Model=tool,Id=id,Character=character,Next=0}
                    r.Tools[id]=e
                    if not aimed then e.Conn=tool.Activated:Connect(function()
                        if tool.Parent~=p.Character then return end
                        local ok,err=pcall(function()
                            if not e.Loaded then e.Loaded=true WeaponAnim.load(self.ctx,e,item,hum) end
                            r.Tool=e self:use(r)
                        end)
                        if not ok then U.warn("Merchandise action recovered: "..tostring(err)) end
                    end) end
                    tool.Parent=backpack
                end
            end
        end
    end
    r.Tool=self:playerActive(r)
    if r.Tool and not r.Tool.Loaded and hum then
        r.Tool.Loaded=true WeaponAnim.load(self.ctx,r.Tool,self.ctx.config.Items[r.Tool.Id],hum)
    end
    for _,e in pairs(r.Tools) do
        if e.Gun then WeaponAnim.update(e,e~=r.Tool or not hum or hum.Health<=0 or U.isDown(character)) end
    end
    if self.actions then self.actions:coil(r,r.Tool and self.ctx.config.Items[r.Tool.Id]) end
    return changed or old~=r.Tool
end
function G:state(p)
    local r=self.players[p] or {}
    local active=r.Tool
    if r.Tools then active=self:playerActive(r) end
    return {Tool=active and active.Id,Pet=r.Pet and r.Pet.Id,Selected=r.Selected or {}}
end
function G:petCount(npcOnly)
    local n=0 for e in pairs(self.pets) do if not npcOnly or e.NPC then n+=1 end end return n
end
local function source(name,folder)
    return Art.template(name)
end
function G:ready(npc,id)
    local item=self.ctx.config.Items[id]
    if not item or not kinds[item.GearKind] then return false end
    if item.GearKind=="Pet" then
        local s=source(item.Template,"Pets")
        return s and s:IsA("Model") and s.Archivable and (self.npcs[npc] and self.npcs[npc].Pet~=nil or (self:petCount()<self.ctx.config.Gear.MaxPets and self:petCount(true)<(self.ctx.config.Gear.MaxNPCPets or 4)))
    end
    local s=source(item.Template,"Tools")
    return s and s:IsA("Tool") and s.Archivable and U.part(s,"Handle")~=nil
end
function G:makePet(r,item,id,character,root)
    if not r.Pet and (self:petCount()>=self.ctx.config.Gear.MaxPets or r.NPC and self:petCount(true)>=(self.ctx.config.Gear.MaxNPCPets or 4)) then return false,"The convention has reached maximum cat capacity." end
    local template=source(item.Template,"Pets")
    if not template or not template:IsA("Model") or not template.Archivable then return false,"Cat unavailable." end
    local m=template:Clone()
    local n=Art.sanitize(m,"Pet")
    if n<1 or n>128 then m:Destroy() return false,"Cat model invalid." end
    local _,size=m:GetBoundingBox()
    local from=root.Position+root.CFrame.RightVector*2.5
    local hit=cast(from+V(0,1,0),V(0,-7,0),{character,self.ctx.runtime})
    local center=hit and hit.Position+V(0,size.Y/2+.06,0)
    if not center or hit.Normal.Y<.65 or cast(root.Position,center-root.Position,{character,self.ctx.runtime}) then m:Destroy() return false,"Find some space for your cat." end
    self:clear(r,"Pet")
    m.Name="WCE_ConventionCat" m:PivotTo(CFrame.new(center)) m.Parent=self.ctx.runtime
    local e={Model=m,Id=id,Character=character,Height=size.Y/2+.06,NextPath=0,NPC=r.NPC~=nil}
    r.Pet=e self.pets[e]=true
    return true
end
-- NPCs need visible original geometry, not a Roblox Tool inserted into a
-- Humanoid's equip state. Mount the pre-sanitized assembly once to the hand.
-- No Humanoid:EquipTool, automatic Tool right-grip, or high-priority carry loop.
-- Native R6 tools are held at the bottom of the arm with a -90 degree X
-- rotation. The R6 accessory RightGripAttachment can instead be unrotated,
-- so using it verbatim makes the very same Tool point through the forearm.
-- R15 provides a genuine hand grip attachment; do not double-rotate it.
function G.npcGripFrames(tool,hand)
    local left=hand.Name=="Left Arm" or hand.Name=="LeftHand"
    local r6=hand.Name=="Right Arm" or hand.Name=="Left Arm"
    local rig=r6 and "R6" or "R15"
    local attachment=hand:FindFirstChild(left and "LeftGripAttachment" or "RightGripAttachment")
    local default=CFrame.new(0,-hand.Size.Y/2,0)*CFrame.Angles(-math.pi/2,0,0)
    local c0=default
    if not r6 and attachment and attachment:IsA("Attachment") then
        c0=attachment.CFrame
    end
    -- Preserve the imported Tool grip. Optional absolute NPC-only C1
    -- overrides let a creator correct an unusually authored/inferred model
    -- without affecting players, stand displays, drops or other merchandise.
    local override=tool:GetAttribute((left and "WCE_NPCLeftGrip" or "WCE_NPCGrip")..rig)
    local gun=not left and tool:GetAttribute("WCE_WeaponKind")=="Gun" and tool:GetAttribute("WCE_GunGrip"..rig)
    local grip=typeof(override)=="CFrame" and override or typeof(gun)=="CFrame" and gun or tool.Grip
    return c0,grip
end
local function passiveTool(tool,hand)
    local handle=U.part(tool,"Handle")
    if not hand or not handle then return nil end
    local c0,grip=G.npcGripFrames(tool,hand)
    local model=Instance.new("Model")
    model.Name=tool.Name
    for name,value in pairs(tool:GetAttributes()) do model:SetAttribute(name,value) end
    for _,child in ipairs(tool:GetChildren()) do child.Parent=model end
    tool:Destroy()
    local goal=hand.CFrame*c0*grip:Inverse()
    -- Transform the unparented assembly as a whole, then attach once.
    model:PivotTo(goal*handle.CFrame:Inverse()*model:GetPivot())
    for _,part in ipairs(model:GetDescendants()) do
        if part:IsA("BasePart") then
            part.Anchored=false part.CanCollide=false part.CanTouch=false part.CanQuery=false part.Massless=true
        end
    end
    local joint=Instance.new("Weld") joint.Name="WCE_NPCGrip"
    joint.Part0=hand joint.Part1=handle joint.C0=c0 joint.C1=grip joint.Parent=handle
    -- Do not parent to the live rig until the complete passive assembly exists.
    return model
end
-- Server-only temporary loan. The actual Tool is held in escrow while the
-- owner displays harmless art; no inventory/permission/stock changes occur.
function G:beginInspection(player,e,character,owner,vault)
    local r=self.players[player]
    local item=e and self.ctx.config.Items[e.Id]
    local data=self.ctx.profiles:get(player)
    if not r or not item or (item.GearKind~="Sword" and item.GearKind~="Polearm") or not data
        or not Access.canUse(data,self.ctx.config,e.Id) or r.Tools[e.Id]~=e or e.Inspection
        or player.Character~=character or e.Character~=character or e.Model.Parent~=character then return end
    local tool=Art.tool(item.Template)
    if not tool then return end
    tool.Name=item.Name
    local art=passiveTool(tool,U.part(owner,"RightHand") or U.part(owner,"Right Arm"))
    if not art then tool:Destroy() return end
    local enabled=e.Model.Enabled
    e.Inspection=true
    e.Model.Enabled=false
    -- Unequip only the actual validated Tool, never another player's item.
    e.Model.Parent=vault
    art.Name="WCE_InspectionVisual" art.Parent=owner
    pcall(function() U.part(owner,"HumanoidRootPart"):SetNetworkOwner(nil) end)
    local visual={Model=art,Id=e.Id,Character=owner,NPC=true,Next=0}
    -- Existing stock carrying clip raises the display prop into view. This
    -- visual entry is never registered in gear.npcs and is never activated.
    WeaponAnim.load(self.ctx,visual,item,owner:FindFirstChildOfClass("Humanoid"))
    return art,enabled,visual
end
function G:clearInspectionArt(visual)
    if visual then WeaponAnim.clear(visual) end
end
function G:inspectionCurrent(player,e,character,vault)
    local r=self.players[player]
    local data=self.ctx.profiles:get(player)
    return r and data and player.Character==character and living(character) and r.Tools[e.Id]==e
        and r.Selected[e.Id] and Access.canUse(data,self.ctx.config,e.Id) and e.Inspection and e.Model.Parent==vault
end
function G:returnInspection(player,e,character,vault,enabled)
    local valid=self:inspectionCurrent(player,e,character,vault)
    e.Inspection=nil
    if e.Model.Parent~=vault then return false end
    local backpack=player:FindFirstChildOfClass("Backpack")
    if not valid or not backpack then
        e.Model:Destroy() -- normal gear sync rebuilds a selected, authorized view if appropriate
        return false
    end
    e.Model.Enabled=enabled
    e.Model.Parent=backpack
    local hum=living(character)
    if hum and not character:FindFirstChildOfClass("Tool") then
        pcall(function() hum:EquipTool(e.Model) end)
    end
    return true
end
function G:equip(r,id,character)
    local item=self.ctx.config.Items[id]
    local hum,root=living(character)
    if not hum or not item or not kinds[item.GearKind] then return false,"Item or character unavailable." end
    if item.GearKind=="Pet" then return self:makePet(r,item,id,character,root) end
    local tool=Art.tool(item.Template)
    if not tool then return false,"Equipment model unavailable." end
    tool.Name=item.Name
    local p=r.Player
    -- The event knight previously used the exact native Roblox Tool grip.
    -- Restore that particular proven visual path; ordinary buyers still use
    -- passive equipment so their walking/nav controllers remain independent.
    local nativeKnight=r.NPC and r.NPC.Kind=="Knight" and id=="classic_sword"
    local passive=not p and not nativeKnight
    if passive then
        local hand=U.part(character,"RightHand") or U.part(character,"Right Arm")
        local m=passiveTool(tool,hand)
        if not m then tool:Destroy() return false,"NPC has no compatible hand." end
        tool=m
    end
    self:clear(r,"Tool")
    local e={Model=tool,Id=id,Character=character,NPC=r.NPC~=nil,NativeKnight=nativeKnight==true,Next=0,
        AmbientAt=os.clock()+(item.GearKind=="Soda" and math.random(5,13) or math.random(18,40))}
    r.Tool=e
    if p then
        tool:SetAttribute("WCE_ItemId",id)
        tool:SetAttribute("WCE_WeaponKind",item.GearKind)
        tool.ToolTip=item.GearKind=="Gun" and "Click to fire • 3.5s reload" or item.GearKind=="Soda" and (item.NativeSnack and "Use to eat one snack" or "Click to drink one soda") or item.GearKind=="Fish" and "Click to throw one fish" or "Face your target and click"
        local backpack=p:FindFirstChildOfClass("Backpack")
        if not backpack then self:clear(r,"Tool") return false,"Backpack unavailable." end
        if item.GearKind=="Laser" or item.GearKind=="Magic" then
            tool:SetAttribute("WCE_LaserGun",true)
            tool.ToolTip=item.GearKind=="Magic" and "Hold to charge • release to cast" or "Aim and click to fire"
        end
        tool.Parent=backpack hum:EquipTool(tool)
        if item.GearKind~="Laser" and item.GearKind~="Magic" then e.Conn=tool.Activated:Connect(function()
            local ok,err=pcall(function() self:use(r) end)
            if not ok then U.warn("Merchandise action recovered: "..tostring(err)) end
        end) end
    elseif nativeKnight then
        -- Same equip order as the pre-v1.1.11 chase scene. No forced tool grip
        -- correction or generic arm-holding pose for this asset.
        tool.Name="Questionably Appropriate Sword"
        tool.Parent=character
        local ok,err=pcall(hum.EquipTool,hum,tool)
        if not ok or tool.Parent~=character then
            self:clear(r,"Tool")
            return false,"Knight's native sword equip failed: "..tostring(err)
        end
        pcall(function() root:SetNetworkOwner(nil) end)
    elseif passive then
        tool.Parent=character
        -- Adding a welded assembly must not switch ownership to a nearby client.
        pcall(function() root:SetNetworkOwner(nil) end)
    end
    if item.GearKind=="Gun" then tool:AddTag("WCE_GunAim") end
    WeaponAnim.load(self.ctx,e,item,hum)
    return true
end
function G:take(p,id,carryOnly)
    local d=self.ctx.profiles:get(p)
    if not d or not U.str(id) or not Access.canUse(d,self.ctx.config,id) then return false end
    local item=self.ctx.config.Items[id]
    if not item or not kinds[item.GearKind] or self.ctx.assetReady and not self.ctx.assetReady(item) then self.ctx:notice(p,"This equipment asset is unavailable.") return false end
    if self.ctx.panels and self.ctx.panels:blocksEquipment(p) then return false end
    self:join(p)
    local r=self.players[p]
    if item.GearKind=="Pet" then
        if not r.Pet or r.Pet.Id~=id then
            local ok,why=self:equip(r,id,p.Character)
            if not ok then self.ctx:notice(p,why) return false end
        end
    else
        if not r.Selected[id] then
            local n=0 for _ in pairs(r.Selected) do n+=1 end
            if n>=(self.ctx.config.Gear.MaxPersonalSlots or 8) then self.ctx:notice(p,"Hotbar full. Remove personal equipment first.") return false end
            r.Selected[id]=true
        end
        self:sync(p,d)
        local e=r.Tools[id]
        local hum=living(p.Character)
        if not e or not hum then r.Selected[id]=nil self:sync(p,d) self.ctx:state(p) return false end
        if e.Inspection then self.ctx:notice(p,"The venue owner is admiring that weapon.") return false end
        if not carryOnly then
            if e.Model.Parent~=p.Character then hum:EquipTool(e.Model) end
            r.Tool=e
        end
    end
    self.ctx:state(p)
    return true
end
function G:removeSelection(p,id)
    if not U.str(id) or self.ctx.panels and self.ctx.panels:blocksEquipment(p) then return false end
    local r=self.players[p]
    local d=self.ctx.profiles:get(p)
    if not r or not d then return false end
    if r.Pet and r.Pet.Id==id then self:clear(r,"Pet")
    elseif r.Selected[id] then r.Selected[id]=nil self:sync(p,d)
    else return false end
    self.ctx:state(p)
    return true
end
function G:toggle(p,id)
    local r=self.players[p]
    if r and r.Pet and r.Pet.Id==id then self:clear(r,"Pet") self.ctx:state(p)
    elseif r and r.Selected and r.Selected[id] then
        r.Selected[id]=nil
        self.ctx:state(p)
    else self:take(p,id) end
end
-- Temporary receipt art cannot be activated, dropped or added to inventory.
-- A second actual Tool is never equipped by Humanoid:EquipTool.
function G:clearShowcase(r)
    local display=r.Showcase
    if display then
        r.Showcase=nil
        if display.Model then display.Model:Destroy() end
    end
    if r.NPC then r.NPC.PurchaseShowUntil=nil end
end
function G:makePurchaseVisual(npc,item)
    local hand=U.part(npc.Model,"LeftHand") or U.part(npc.Model,"Left Arm")
    if not hand then return nil end
    local tool=Art.tool(item.Template)
    if not tool then return nil end
    local ok,model=pcall(passiveTool,tool,hand)
    if not ok or not model then
        pcall(function() tool:Destroy() end)
        return nil
    end
    model.Name="WCE_PurchaseShowcase"
    model.Parent=npc.Model
    pcall(function() npc.Root:SetNetworkOwner(nil) end)
    return model
end
function G:npcPurchase(npc,id)
    local item=self.ctx.config.Items[id]
    if not item then return false,"Unknown merchandise" end
    local r=self.npcs[npc]
    local previous=r and r.Tool
    if previous and previous.Model.Parent~=npc.Model then previous=nil end
    local cfg=self.ctx.config.TransactionFeel
    if not cfg or not cfg.Enabled or item.GearKind=="Pet" then return self:npcEquip(npc,id) end
    local prior=previous and self.ctx.config.Items[previous.Id]
    -- A musket may need both hands. Fall back to its normal equip path rather
    -- than creating a conflicting second weapon grip.
    if previous and prior and prior.GearKind~="Gun" and living(npc.Model) then
        self:clearShowcase(r)
        r.PurchaseEquip=nil
        local model=self:makePurchaseVisual(npc,item)
        if model then
            local now=os.clock()
            local duration=math.clamp(cfg.CustomerShowSeconds or 1.1,.5,1.5)
            r.Showcase={Model=model,Until=now+duration}
            npc.PurchaseShowUntil=now+duration
            -- The NPC really owns the purchase after checkout. Later, during
            -- an ordinary idle moment, it may equip and use it normally.
            if previous.Id~=id then
                r.PurchaseEquip={Id=id,At=now+duration+4,Expires=now+25}
            end
            return true,"Offhand"
        end
    end
    local ok,why=self:npcEquip(npc,id)
    if ok and not previous then
        npc.PurchaseShowUntil=os.clock()+.58
        return true,"Reach"
    end
    return ok,why
end
function G:showcaseStep(npc,r,now)
    local interrupted=npc.Rage or npc.Panel or npc.ChaosPanel or npc.PanelDimension or npc.ConventionParticipant
        or npc.Hum.Health<=0 or not npc.Model.Parent or U.isDown(npc.Model)
    if r.Showcase and (interrupted or now>=r.Showcase.Until or not r.Showcase.Model.Parent) then self:clearShowcase(r) end
    local pending=r.PurchaseEquip
    if not pending then return end
    if interrupted or now>=pending.Expires or ((npc.Owned and npc.Owned[pending.Id]) or 0)<1 then r.PurchaseEquip=nil return end
    if now>=pending.At and not r.Showcase and not npc.Booth and not npc.Machine and not npc.RestingSeat
        and not npc.Hum.SeatPart and npc.Root.AssemblyLinearVelocity.Magnitude<1 and npc.NavState~="Moving" then
        r.PurchaseEquip=nil
        -- No transaction here: simply select merchandise already bought.
        self:npcEquip(npc,pending.Id)
    end
end
function G:npcEquip(npc,id)
    local r=self.npcs[npc]
    if not r then
        r={NPC=npc} self.npcs[npc]=r
        r.Death=npc.Hum.Died:Connect(function() self:removeNPC(npc) end)
    end
    self:clearShowcase(r)
    r.PurchaseEquip=nil
    local previous=r.Tool and r.Tool.Id
    if previous==id and r.Tool.Model.Parent==npc.Model then return true end
    local newKind=self.ctx.config.Items[id].GearKind
    local isSoda=newKind=="Soda" or newKind=="Potion"
    local ok,why=self:equip(r,id,npc.Model)
    if ok and isSoda and previous and self.ctx.config.Items[previous].GearKind~="Soda" then r.ReturnTool=previous
    elseif ok and not isSoda then r.ReturnTool=nil end
    return ok,why
end
function G:restoreNPCGear(r)
    local id=r.ReturnTool r.ReturnTool=nil
    if r.NPC and id and (r.NPC.Owned[id] or 0)>0 then self:equip(r,id,r.NPC.Model) end
end
function G:paintMark(hit)
    local c=self.ctx.config.Gear
    if not hit or not hit.Instance:IsA("BasePart") or not hit.Instance.Anchored
        or hit.Instance.Transparency>=.9 or hit.Instance:IsDescendantOf(self.ctx.runtime) or targetModel(hit.Instance) then return end
    while #self.paint>=c.MaxPaintMarks do local old=table.remove(self.paint,1) old:Destroy() end
    local normal=hit.Normal
    local cf=CFrame.lookAt(hit.Position+normal*.025,hit.Position+normal,math.abs(normal.Y)>.95 and V(0,0,1) or V(0,1,0))
    local p=visual(self.ctx.runtime,cf,V(1.1,.8,.035),Color3.fromHSV(math.random(),.75,.95),c.PaintLifetime)
    p.Material=Enum.Material.SmoothPlastic p.Transparency=.18
    table.insert(self.paint,p)
end
function G:effect(kind,root,finish,hit,e,origin)
    if kind=="Gun" then
        local id=e.Model:GetAttribute("WCE_ShotSoundId")
        if type(id)=="string" and id:match("^rbxassetid://%d+$") then
            local snd=Instance.new("Sound") snd.SoundId=id snd.Volume=.55 snd.RollOffMaxDistance=65
            snd.Parent=root snd:Play() Debris:AddItem(snd,4)
        else Audio.play(self.ctx,"Gun",root,4) end
    else Audio.play(self.ctx,kind=="Polearm" and "Sword" or kind,root,4) end
    local from=origin or root.Position+root.CFrame.LookVector*1.4+V(0,.3,0)
    if kind=="Gun" and not origin then
        local muzzle=e.Model:FindFirstChild("WCE_Muzzle",true) or e.Model:FindFirstChild("Muzzle",true)
        if muzzle and muzzle:IsA("Attachment") and (muzzle.WorldPosition-root.Position).Magnitude<8 then
            from=muzzle.WorldPosition
        end
    end
    local length=(finish-from).Magnitude
    if kind=="Gun" and length>.1 then
        -- Brief stylized in-game indicator distinct from the laser. No fake pose.
        visual(self.ctx.runtime,CFrame.lookAt(from:Lerp(finish,.5),finish),V(.045,.045,length),Color3.fromRGB(255,210,130),.08)
    elseif kind=="Spray" then self:paintMark(hit) end
end
-- Physical launch velocity solves for the desired target at t seconds under
-- Roblox gravity; after that there is NO artificial path or transform animation.
function G.fishVelocity(start,finish,seconds,gravity)
    return (finish-start)*(1/seconds)+V(0,gravity*seconds*.5,0)
end
function G:discardFish(model)
    local f=self.fish[model]
    self.fish[model]=nil
    if f and f.Touch then f.Touch:Disconnect() end
    if model.Parent then model:Destroy() end
end
function G:fishCapacity(now)
    local cap=self.ctx.config.Gear.MaxFlyingFish or 20
    local count,oldest,age=0,nil,math.huge
    for m,f in pairs(self.fish) do
        if not m.Parent or now>=f.Expires then self:discardFish(m)
        else
            count+=1
            if (f.Hit or now>=f.DamageUntil) and f.At<age then oldest=m age=f.At end
        end
    end
    if count<cap then return true end
    -- Old litter makes room for new throws. Do not silently delete live shots.
    if oldest then self:discardFish(oldest) return true end
    return false
end
-- All real weapon hits use the same non-policing retaliation rule. For a
-- projectile, pass the original firing character so a respawn cannot inherit
-- the old character's fight. Unrelated NPCs and staff are never alerted.
function G:canPlayerHurt(target)
    if not target or Players:GetPlayerFromCharacter(target) or target:GetAttribute("WCE_VisualActor")==true or target:GetAttribute("WCE_Corpse")==true or target:GetAttribute("WCE_NPCRole")=="Tutorial" then return false end
    if self.ctx.npcs and self.ctx.npcs.byModel[target] then return true end
    for _,staff in ipairs(self.ctx.staff and self.ctx.staff.staff or {}) do
        if staff.Model==target then return true end
    end
    return false
end
function G:canHit(target,player,character,intended,ambient)
    if not target or target==character or target:GetAttribute("WCE_VisualActor")==true
        or target:GetAttribute("WCE_Corpse")==true or target:GetAttribute("WCE_NPCRole")=="Tutorial" then return false end
    local event=self.ctx.conventionEvents
    local verdict=event and event:policy(character,target)
    if verdict~=nil then return verdict end
    local victim=Players:GetPlayerFromCharacter(target)
    if player then
        if ambient or player.Character~=character or not self.ctx.profiles:get(player) then return false end
        if victim then return self.ctx.panels and self.ctx.panels:canPvP(character,target) or false end
        return self:canPlayerHurt(target)
    end
    -- Only registered real NPC attackers, including event actors/staff.
    local n=self.ctx.npcs
    if not n or not n:actor(character) then return false end
    if victim then
        return not ambient and intended==target and self.ctx.profiles:get(victim)~=nil
    end
    return n:actor(target)~=nil
end
function G:damage(target,hum,damage,player,character)
    if damage<=0 or self.ctx.specialNPCs and self.ctx.specialNPCs:record(target) then return false end
    local event=self.ctx.conventionEvents
    local verdict=event and event:policy(character,target)
    if verdict==false then return false end
    local before=hum.Health
    hum:TakeDamage(damage)
    if hum.Health>=before then return false end
    -- Only actual health loss earns a marker. Coalesce simultaneous area hits.
    if player and player.Character==character and self.ctx.send then
        local r=self.players and self.players[player]
        local now=os.clock()
        if not r or now-(r.HitFeedbackAt or -math.huge)>=.075 then
            if r then r.HitFeedbackAt=now end
            self.ctx:send(player,"CombatHit",{Defeated=hum.Health<=0})
        end
    end
    if self.ctx.specialNPCs then self.ctx.specialNPCs:observeFight(target,character) end
    if hum.Health>0 then
        if self.ctx.punch then self.ctx.punch:react(target) end
        if verdict==true then return true end
        if player and character and player.Character==character and self.ctx.npcs then
            self.ctx.npcs:provoked(target,player,character)
        elseif not player and character and self.ctx.npcs then
            self.ctx.npcs:provokedNPC(target,character)
        end
    end
    return true
end
function G:fishImpact(model,f,part)
    if self.fish[model]~=f or f.Hit or os.clock()>f.DamageUntil or not part or not part.Parent then return end
    if part:IsDescendantOf(model) or (f.Character and part:IsDescendantOf(f.Character)) then return end
    local other=part:FindFirstAncestor("WCE_ThrownFish")
    if other and self.fish[other] then return end
    local target=targetModel(part)
    if not target and (not part:IsA("BasePart") or not part.CanCollide) and part~=workspace.Terrain then return end
    f.Hit=true
    if f.Touch then f.Touch:Disconnect() f.Touch=nil end
    f.Body.CanTouch=false
    local th,tr=living(target)
    if th and not self.ctx.hotel:anyRoomAt(tr.Position)
        and self:canHit(target,f.Player,f.Character,f.Target,f.Ambient) then
        self:damage(target,th,self.ctx.config.Gear.FishDamage or 2,f.Player,f.Character)
    end
    if f.Body.Parent then Audio.play(self.ctx,"Fish",f.Body,1.5) end
end
function G:launchFish(r,e,root,aim,target,ambient)
    self.fish=self.fish or {}
    local now=os.clock()
    local cfg=self.ctx.config.Gear
    if not self:fishCapacity(now) then return false end
    -- Keep the real fish mesh, at exactly its equipped size, with a single
    -- physical handle and welded visual children. Strip original scripts/joints.
    local clone=e.Model:Clone()
    if not clone then return false end
    local m=Instance.new("Model") m.Name="WCE_ThrownFish"
    for _,child in ipairs(clone:GetChildren()) do child.Parent=m end
    clone:Destroy()
    local ok,result=pcall(function()
        local n=Art.sanitize(m,"Visual")
        local body=m:FindFirstChild("Handle",true)
        if n<1 or n>64 or not body or not body:IsA("BasePart") then return false end
        local size=m:GetExtentsSize()
        if size.Magnitude>12 then return false end -- reject unsuitable physical art, don't resize it
        local start=root.Position+aim*(1.75+math.min(size.Z,size.X)*.25)+V(0,.4,0)
        local distance=cfg.FishRange or 22
        local from=root.Position+V(0,.4,0)
        local wall=cast(from,start-from,{e.Character,m})
        if wall and wall.Instance.CanCollide then return false end -- cannot spawn through a wall
        local finish=start+aim*distance
        if target then
            local _,tr=living(target)
            if tr then
                local delta=tr.Position-start
                if delta.Magnitude>.1 then finish=start+delta.Unit*math.min(delta.Magnitude,distance) end
            end
        end
        local seconds=math.clamp((finish-start).Magnitude/((cfg.FishRange or 22)/(cfg.FishFlightSeconds or .4)),.16,cfg.FishFlightSeconds or .4)
        m.PrimaryPart=body
        m:PivotTo(CFrame.lookAt(start,start+aim))
        for _,p in ipairs(m:GetDescendants()) do
            if p:IsA("BasePart") then
                p.Anchored=false p.CanCollide=p==body p.CanTouch=p==body p.CanQuery=p==body
                p.Massless=p~=body
                if self.fishCollision then p.CollisionGroup="WCE_ThrownFish" end
                if p~=body then
                    local w=Instance.new("WeldConstraint") w.Part0=body w.Part1=p w.Parent=body
                end
            end
        end
        body.CustomPhysicalProperties=PhysicalProperties.new(.22,.55,.32,1,1)
        local pass=Instance.new("PathfindingModifier") pass.PassThrough=true pass.Parent=body
        -- Ignore the thrower's own body during the release (not their accessories).
        for _,p in ipairs(e.Character:GetChildren()) do
            if p:IsA("BasePart") then
                local nc=Instance.new("NoCollisionConstraint") nc.Part0=body nc.Part1=p nc.Parent=body
            end
        end
        local f={Body=body,At=now,Last=body.Position,Expires=now+(cfg.FishLifetime or 20),
            DamageUntil=now+math.max(.8,seconds+.3),Character=e.Character,Player=r.Player,Target=target,Ambient=ambient==true}
        m.Parent=self.ctx.runtime
        body:SetNetworkOwner(nil)
        body.AssemblyLinearVelocity=G.fishVelocity(start,finish,seconds,workspace.Gravity)
        body.AssemblyAngularVelocity=V(4,6,9)
        self.fish[m]=f
        f.Touch=body.Touched:Connect(function(part)
            local good,err=pcall(self.fishImpact,self,m,f,part)
            if not good then U.warn("Fish impact recovered: "..tostring(err)) end
        end)
        Debris:AddItem(m,cfg.FishLifetime or 20)
        return true
    end)
    if not ok or not result then
        self.fish[m]=nil m:Destroy()
        if not ok then U.warn("Fish launch recovered: "..tostring(result)) end
        return false
    end
    -- Playback is optional; throwing/consuming the unit is not contingent on audio.
    pcall(Audio.play,self.ctx,"Fish",root,2)
    return true
end
function G:fishTick(now)
    for m,f in pairs(self.fish or {}) do
        if not m.Parent or not f.Body.Parent or now>=f.Expires then self:discardFish(m)
        elseif not f.Hit and now<f.DamageUntil then
            -- Sweep the actual replicated physics positions to catch fast hits
            -- even if the ambient NPC's collision group doesn't emit Touched.
            local pos=f.Body.Position
            local delta=pos-f.Last
            if delta.Magnitude>.001 then
                local excluded={f.Character,m}
                for other in pairs(self.fish) do if other~=m then table.insert(excluded,other) end end
                for _=1,8 do
                    local hit=cast(f.Last,delta,excluded)
                    if not hit then break end
                    local target=targetModel(hit.Instance)
                    if target or hit.Instance==workspace.Terrain or (hit.Instance:IsA("BasePart") and hit.Instance.CanCollide) then
                        self:fishImpact(m,f,hit.Instance) break
                    end
                    table.insert(excluded,hit.Instance)
                end
            end
            f.Last=pos
        elseif not f.Hit then
            f.Hit=true
            if f.Touch then f.Touch:Disconnect() f.Touch=nil end
            f.Body.CanTouch=false
        end
    end
end
function G.chargeFraction(elapsed,cfg)
    if elapsed<0 or elapsed>(cfg.MaxChargeHold or 15) then return nil end
    return math.clamp(elapsed/(cfg.ChargeSeconds or 1.4),0,1)
end
function G:cancelCharge(r)
    local c=r and r.Charge
    if not c then return end
    r.Charge=nil
    if c.Entry.Model.Parent then c.Entry.Model:SetAttribute("WCE_ChargeAt",nil) end
    if c.Unequip then c.Unequip:Disconnect() end
    if c.Death then c.Death:Disconnect() end
end
function G:staffCharge(p,tool,action,point)
    local r=self.players[p]
    if not r then return false end
    if action=="Cancel" then
        if r.Charge and r.Charge.Entry.Model==tool then self:cancelCharge(r) end
        return false
    end
    local e=self:playerActive(r)
    local item=e and self.ctx.config.Items[e.Id]
    if not e or e.Model~=tool or e.Character~=p.Character or not item or item.GearKind~="Magic" then return false end
    local hum=living(e.Character)
    if not hum or self.ctx.jobs and self.ctx.jobs.shifts[p] or self.ctx.panels and self.ctx.panels:blocksEquipment(p) then
        self:cancelCharge(r) return false
    end
    if action=="Start" then
        if r.Charge or os.clock()<(e.Next or 0) then return false end
        local c={Entry=e,Started=os.clock()} r.Charge=c
        c.Unequip=tool.Unequipped:Connect(function() if r.Charge==c then self:cancelCharge(r) end end)
        c.Death=hum.Died:Connect(function() if r.Charge==c then self:cancelCharge(r) end end)
        tool:SetAttribute("WCE_ChargeAt",workspace:GetServerTimeNow())
        return true
    elseif action=="Release" and r.Charge and r.Charge.Entry==e then
        local fraction=G.chargeFraction(os.clock()-r.Charge.Started,self.ctx.config.Projectiles)
        self:cancelCharge(r)
        if fraction==nil then return false end
        return self:fireLaser(p,point,fraction)
    end
    return false
end
function G:fireLaser(p,point,charge)
    if self.ctx.jobs and self.ctx.jobs.shifts[p] then return false end
    local r=self.players[p]
    local e=r and self:playerActive(r)
    if r then r.Tool=e end
    local item=e and self.ctx.config.Items[e.Id]
    if not item or (item.GearKind~="Gun" and item.GearKind~="Laser" and item.GearKind~="Magic" and item.GearKind~="Grenade") or e.Character~=p.Character or typeof(point)~="Vector3"
        or point.X~=point.X or point.Y~=point.Y or point.Z~=point.Z or point.Magnitude>1000000 then return false end
    if item.GearKind=="Magic" and charge==nil then return false end
    if not e.Loaded then
        local hum=living(e.Character)
        if not hum then return false end
        e.Loaded=true WeaponAnim.load(self.ctx,e,item,hum)
    end
    return self:use(r,nil,false,point,charge)
end
function G:use(r,npcTarget,ambient,aimPoint,charge)
    if r.Player and self.ctx.jobs and self.ctx.jobs.shifts[r.Player] then return false end
    if r.Player and self.ctx.panels and self.ctx.panels:blocksEquipment(r.Player) then return false end
    local e=r.Tool if not e or e.Inspection then return false end
    local character=e.Character
    local hum,root=living(character)
    if not hum or e.Model.Parent~=character or os.clock()<e.Next then return false end
    local item=self.ctx.config.Items[e.Id] local kind=item.GearKind
    local event=self.ctx.conventionEvents
    if event and not event:allowUse(character,e) then return false end
    local inventory=r.Player and self.ctx.profiles:get(r.Player)
    local owned=r.Player and inventory and inventory.Inventory or r.NPC and r.NPC.Owned
    if e.EventLoan then
        if not event or not event:validLoan(r.Player,e,character) then return false end
    elseif not owned or (r.Player and (not r.Selected[e.Id] or r.Tools[e.Id]~=e or not Access.canUse(inventory,self.ctx.config,e.Id)))
        or (r.NPC and (owned[e.Id] or 0)<1) then self:clear(r,"Tool") return false end
    if kind=="Potion" or kind=="Coil" or kind=="Toy" or kind=="Grenade" then
        local used,consumed=self.actions:use(r,e,item,hum,root,npcTarget,ambient,aimPoint)
        if not used then return false end
        if kind=="Grenade" and r.Player and self.ctx.send then self.ctx:send(r.Player,"CombatShot",{}) end
        if kind=="Grenade" and r.Player and not ambient and self.ctx.specialNPCs then self.ctx.specialNPCs:observeWeapon(r.Player,character) end
        WeaponAnim.play(e)
        if consumed then
            owned[e.Id]-=1
            if owned[e.Id]<=0 then owned[e.Id]=nil self:clear(r,"Tool",true) if r.NPC then self:restoreNPCGear(r) end end
            if r.Player then self.ctx:state(r.Player) end
        end
        return true
    end
    if kind=="Soda" then
        if npcTarget then return false end -- drinking is not an attack
        local t=os.clock()
        e.Next=t+(self.ctx.config.Gear.SodaDrinkSeconds or 1.2)+1
        local tool=e.Model local grip=r.Player and tool.Grip
        -- Native player tool grip; NPC passive assembly does not manipulate the rig.
        if grip then tool.Grip=grip*CFrame.Angles(-math.rad(70),0,0) end
        task.delay(self.ctx.config.Gear.SodaDrinkSeconds or 1.2,function()
            if r.Tool~=e or not tool.Parent then return end
            if grip then tool.Grip=grip end
            local h=living(character)
            if not h or tool.Parent~=character or r.Player and r.Player.Character~=character then return end
            local d=r.Player and self.ctx.profiles:get(r.Player)
            local stock=r.Player and d and d.Inventory or r.NPC and r.NPC.Owned
            if not stock or (stock[e.Id] or 0)<1 then self:clear(r,"Tool") return end
            -- Consume only after completed animation. Re-read current account
            -- inventory; never mutate a stale transactional profile snapshot.
            stock[e.Id]-=1
            if stock[e.Id]<=0 then stock[e.Id]=nil self:clear(r,"Tool") if r.NPC then self:restoreNPCGear(r) end end
            h.Health=math.min(h.MaxHealth,h.Health+(self.ctx.config.Gear.SodaHeal or 10))
            Audio.play(self.ctx,"Drink",root,2)
            if r.Player then self.ctx:state(r.Player) self.ctx:notice(r.Player,item.NativeSnack and "Snack eaten!" or "Refreshed! One soda consumed.") end
        end)
        return true
    end
    if self.ctx.hotel:anyRoomAt(root.Position) then return false end
    local spec=(kind=="Laser" or kind=="Magic") and Projectiles.spec(kind=="Magic" and item.Spell or kind,self.ctx.config.Projectiles,self.ctx.config.Gear.LaserDamage)
    local limit=G.rangeFor(item,self.ctx.config,spec) if not limit then return false end
    local from=root.Position+V(0,.25,0)
    local aim=root.CFrame.LookVector
    if kind=="Gun" or kind=="Laser" or kind=="Magic" then
        local muzzle=e.Model:FindFirstChild("WCE_Muzzle",true) or e.Model:FindFirstChild("Muzzle",true)
        local handle=e.Model:FindFirstChild("Handle",true)
        local barrel=muzzle and muzzle:IsA("Attachment") and muzzle.WorldPosition or handle and handle:IsA("BasePart") and handle.Position
        if kind=="Magic" and not muzzle and handle and handle:IsA("BasePart") then
            -- Prefer the upward end of the longest staff-handle axis.
            local axes={{handle.CFrame.RightVector,handle.Size.X},{handle.CFrame.UpVector,handle.Size.Y},{handle.CFrame.LookVector,handle.Size.Z}}
            table.sort(axes,function(a,b)return a[2]>b[2]end)
            local axis,length=axes[1][1],axes[1][2]
            if axis.Y<0 then axis=-axis end
            barrel=handle.Position+axis*(length*.46)
        end
        if kind=="Gun" then
            -- The missing stock hold clip means the server's resting handle
            -- position can differ from the client's live two-hand aim.
            -- Use a bounded shoulder origin; never fire through nearby walls.
            local shoulder=root.Position+root.CFrame.RightVector*.35+V(0,.6,0)
            if not U.firstBlocker(root.Position,shoulder,{character}) then from=shoulder end
        elseif barrel and (barrel-root.Position).Magnitude<8 and not U.firstBlocker(root.Position,barrel,{character}) then from=barrel end
        if aimPoint then local delta=aimPoint-from if delta.Magnitude<.05 then return false end aim=delta.Unit end
    end
    if npcTarget then
        local th,tr=living(npcTarget)
        if not th or (tr.Position-from).Magnitude>limit or (tr.Position-from).Magnitude<.05 or self.ctx.hotel:anyRoomAt(tr.Position) then return false end
        aim=(tr.Position-from).Unit aimPoint=tr.Position
    end
    if r.NPC and npcTarget and (kind=="Gun" or kind=="Laser" or kind=="Magic") then
        local spread=math.rad(self.ctx.config.AttendeeCombat.AimSpreadDegrees or 7)
        local aimFrame=CFrame.lookAt(Vector3.zero,aim)
        local angle=math.random()*2*math.pi
        local radius=math.sqrt(math.random())*math.tan(spread)
        aim=(aim+aimFrame.RightVector*(math.cos(angle)*radius)+aimFrame.UpVector*(math.sin(angle)*radius)).Unit
        aimPoint=from+aim*(aimPoint-from).Magnitude
    end
    if spec then
        if not self.bolts or not self.bolts:shoot(kind=="Magic" and item.Spell or kind,from,aim,character,r.Player,npcTarget,ambient,aimPoint,charge) then return false end
        e.Next=os.clock()+spec.Cooldown
        if r.Player then e.Model:SetAttribute("WCE_CombatReadyAt",workspace:GetServerTimeNow()+spec.Cooldown) end
        WeaponAnim.play(e)
        Audio.play(self.ctx,"Laser",root,2)
        if r.Player and self.ctx.send then self.ctx:send(r.Player,"CombatShot",{Charged=(charge or 0)>=.8}) end
        -- Projectile tracing reports the observation only after establishing
        -- whether the actual shot was aimed at the venue owner.
        if r.Player and not ambient and self.ctx.specialNPCs then
            self.ctx.specialNPCs:observeRanged(r.Player,character,from,aim,limit)
        end
        return true
    end
    if kind=="Fish" then
        if not self:launchFish(r,e,root,aim,npcTarget,ambient) then return false end
        e.Next=os.clock()+1.1
        if r.Player and self.ctx.send then self.ctx:send(r.Player,"CombatShot",{}) end
        WeaponAnim.play(e)
        owned[e.Id]-=1
        if owned[e.Id]<=0 then owned[e.Id]=nil self:clear(r,"Tool",true) end
        if r.Player then self.ctx:state(r.Player) end
        return true
    end
    local hit,dodged
    if kind=="Gun" then
        local excluded={character}
        for _=1,24 do
            hit=cast(from,aim*limit,excluded)
            if not hit then break end
            local target=targetModel(hit.Instance)
            if target and self.ctx.specialNPCs and self.ctx.specialNPCs:dodge(target,character,aim) then
                excluded[#excluded+1]=target hit=nil dodged=true
            elseif target or hit.Instance==workspace.Terrain or hit.Instance.CanCollide then break
            else excluded[#excluded+1]=hit.Instance hit=nil end
        end
    else hit=cast(from,aim*limit,{character}) end
    local target=hit and targetModel(hit.Instance)
    local finish=hit and hit.Position or from+aim*limit
    e.Next=os.clock()+(kind=="Gun" and 3.5 or kind=="Polearm" and 1.35 or kind=="Sword" and .95 or kind=="Fish" and 1.1 or .72)
    if r.Player then e.Model:SetAttribute("WCE_CombatReadyAt",workspace:GetServerTimeNow()+math.max(0,e.Next-os.clock())) end
    if kind=="Gun" then
        e.Model:SetAttribute("WCE_GunShotAt",workspace:GetServerTimeNow())
        if r.NPC then e.Model:SetAttribute("WCE_GunAimPitch",math.asin(math.clamp(aim.Y,-1,1))) end
    end
    if weapons[kind] then WeaponAnim.play(e) end
    self:effect(kind,root,finish,hit,e,kind=="Gun" and from or nil)
    if r.Player and weapons[kind] and self.ctx.send then self.ctx:send(r.Player,"CombatShot",{}) end
    local special=self.ctx.specialNPCs
    if special and not e.EventLoan and not (r.NPC and r.NPC.ConventionParticipant) and (kind=="Sword" or kind=="Polearm") and target and special:meleeContact(target,r.Player,character,e) then return true end
    if special and r.Player and not ambient and not dodged and weapons[kind] then special:observeWeapon(r.Player,character) end
    local th,tr=living(target)
    if th and not self.ctx.hotel:anyRoomAt(tr.Position) and
        self:canHit(target,r.Player,character,npcTarget,ambient) then
        local c=self.ctx.config.Gear
        local damage=kind=="Gun" and 18 or kind=="Polearm" and 15 or kind=="Sword" and c.SwordDamage or kind=="Laser" and c.LaserDamage or kind=="Fish" and c.FishDamage or 0
        if damage>0 then self:damage(target,th,damage,r.Player,character) end
    end
    return true
end
-- Keep a currently carried weapon. Otherwise an angry customer can equip
-- a weapon they actually bought (most recent purchase first), once per
-- retry interval. A soda, spray can or a pet is not a combat weapon.
function G:prepareCombat(npc,now)
    local r=self.npcs[npc]
    if r and r.Showcase then self:clearShowcase(r) r.PurchaseEquip=nil end
    local e=r and r.Tool
    local item=e and self.ctx.config.Items[e.Id]
    if item and weapons[item.GearKind] and e.Model.Parent==npc.Model and (npc.Owned[e.Id] or 0)>0 then return true end
    if now<(npc.CombatEquipAt or 0) then return false end
    npc.CombatEquipAt=now+2
    local options={}
    for id,count in pairs(npc.Owned) do
        local candidate=self.ctx.config.Items[id]
        if count>0 and candidate and weapons[candidate.GearKind] then
            options[#options+1]=id
        end
    end
    table.sort(options,function(a,b)
        local x,y=(npc.LastPurchase or {})[a] or 0,(npc.LastPurchase or {})[b] or 0
        return x==y and a<b or x>y
    end)
    for _,id in ipairs(options) do
        if self:ready(npc,id) and self:npcEquip(npc,id) then return true end
    end
    return false
end
function G:npcSpeed(npc,base)
    local r=self.npcs[npc] local e=r and r.Tool local item=e and self.ctx.config.Items[e.Id]
    if item and item.GearKind=="Coil" and (npc.Owned[e.Id] or 0)>0 and e.Model.Parent==npc.Model and not U.isDown(npc.Model) then
        return math.min(32,base+(item.Effect=="Fusion" and 9 or item.Effect=="Speed" and 12 or 0))
    end
    return base
end
function G.rangeFor(item,cfg,spec)
    if not item then return end
    local kind=item.GearKind
    local p=cfg.Projectiles
    if kind=="Gun" then return p.GunRange end
    if kind=="Laser" or kind=="Magic" then
        local s=spec or Projectiles.spec(kind=="Magic" and item.Spell or kind,p,cfg.Gear.LaserDamage)
        return s and s.Range
    end
    return ({Sword=6,Polearm=9,Fish=22,Spray=9,Grenade=20})[kind]
end
function G:attackRange(npc)
    local r=self.npcs[npc]
    local e=r and r.Tool
    local item=e and self.ctx.config.Items[e.Id]
    if item and e.Model.Parent==npc.Model and (npc.Owned[e.Id] or 0)>0 then
        local range=G.rangeFor(item,self.ctx.config)
        -- Keep a small positional allowance for the offset muzzle and aim.
        local approach=({Sword=5.5,Polearm=8,Fish=18,Grenade=20})[item.GearKind]
        return approach or range and math.max(1,range-3) or self.ctx.config.AttendeeCombat.PunchRange
    end
    return self.ctx.config.AttendeeCombat.PunchRange
end
function G:npcAttack(npc,target,hum)
    local r=self.npcs[npc]
    if not r or not r.Tool or not target.Character then return false end
    local e=r.Tool
    if not e then return false end
    local kind=self.ctx.config.Items[e.Id].GearKind
    if weapons[kind] then
        -- A loaded/equipped weapon owns this combat turn, even during cooldown.
        -- Never replace a waiting gun shot or missed thrust with free punch damage.
        if e.Model.Parent~=npc.Model or (npc.Owned[e.Id] or 0)<1 then return false end
        local root=U.part(npc.Model,"HumanoidRootPart")
        local tr=U.root(target)
        if os.clock()<(e.Next or 0) then return true end
        if root and tr then
            local flat=V(tr.Position.X,root.Position.Y,tr.Position.Z)
            if (flat-root.Position).Magnitude>.1 then root.CFrame=CFrame.lookAt(root.Position,flat) end
        end
        self:use(r,target.Character)
        return true
    end
    return false
end
function G:eventAttack(npc,target)
    local r=self.npcs[npc]
    local e=r and r.Tool
    if not e or not target or not target.Model.Parent or target.Hum.Health<=0 then return false end
    local item=self.ctx.config.Items[e.Id]
    if not item or not weapons[item.GearKind] or (npc.Owned[e.Id] or 0)<1 then return false end
    return self:use(r,target.Model,false)
end
function G:petStep(e,t)
    local hum,root=living(e.Character)
    if not hum or not e.Model.Parent then return end
    local pos=e.Model:GetPivot().Position
    local goal=root.Position-root.CFrame.LookVector*3+root.CFrame.RightVector*1.4
    local d=V(goal.X-pos.X,0,goal.Z-pos.Z)
    if d.Magnitude<2.3 then e.Route=nil return end
    local step=d.Unit*math.min(2.2,d.Magnitude)
    local function walk(delta)
        if delta.Magnitude<.05 then return false end
        local dest=pos+delta
        local floor=cast(dest+V(0,1.1,0),V(0,-3.3,0),{e.Character,e.Model})
        if not floor or floor.Normal.Y<.65 then return false end
        dest=floor.Position+V(0,e.Height,0)
        if math.abs(dest.Y-pos.Y)>.65 or cast(pos,dest-pos,{e.Character,e.Model}) then return false end
        e.Model:PivotTo(CFrame.lookAt(dest,dest+V(delta.X,0,delta.Z))) return true
    end
    if walk(step) then e.Route=nil return end
    if e.Route then
        local wp=e.Route[e.Index]
        if wp then
            local delta=V(wp.Position.X-pos.X,0,wp.Position.Z-pos.Z)
            if delta.Magnitude<1 then e.Index+=1 return end
            if walk(delta.Unit*math.min(2.2,delta.Magnitude)) then return end
        end
        e.Route=nil
    end
    if e.Pending or t<e.NextPath or self.petJobs>=1 then return end
    e.Pending=true e.NextPath=t+3 self.petJobs+=1
    task.spawn(function()
        local path
        local ok,points=pcall(function()
            path=Pathfinding:CreatePath({AgentRadius=.8,AgentHeight=1.6,AgentCanJump=false,WaypointSpacing=3})
            path:ComputeAsync(pos,goal)
            if path.Status==Enum.PathStatus.Success then return path:GetWaypoints() end
        end)
        if path then path:Destroy() end
        e.Pending=false self.petJobs-=1
        if ok and points and self.pets[e] then e.Route=points e.Index=2 end
    end)
end
function G:tick(t)
    if self.drops then
        local ok,err=pcall(self.drops.tick,self.drops,t)
        if not ok and t>=(self.DropWarnAt or 0) then self.DropWarnAt=t+10 U.warn("Dropped gear tick: "..tostring(err)) end
    end
    for p,r in pairs(self.players) do
        if r.Charge and (self:playerActive(r)~=r.Charge.Entry or not living(r.Charge.Entry.Character)
            or t-r.Charge.Started>(self.ctx.config.Projectiles.MaxChargeHold or 15)) then self:cancelCharge(r) end
        local d=self.ctx.profiles:get(p)
        if d then
            if self:sync(p,d) then self.ctx:state(p) end
        elseif p.Parent~=Players then self:remove(p) end
    end
    if self.actions then self.actions:tick(t) end
    for npc,r in pairs(self.npcs) do
        self:showcaseStep(npc,r,t)
        if self.actions then self.actions:coil(r,r.Tool and self.ctx.config.Items[r.Tool.Id]) end
        if r.Tool then WeaponAnim.update(r.Tool,U.isDown(npc.Model)) end
        if not npc.Model.Parent or npc.Hum.Health<=0 then self:removeNPC(npc)
        elseif not npc.ConventionParticipant and r.Tool and t>=r.Tool.AmbientAt and t>=(self.NextAmbient or 0)
            and not (npc.Booth or npc.Panel or npc.Rage or npc.Machine or npc.RestingSeat or npc.Hum.SeatPart or npc.ChaosPanel or npc.PanelDimension)
            and npc.Root.AssemblyLinearVelocity.Magnitude<1 and npc.NavState~="Moving" then
            r.Tool.AmbientAt=t+math.random(22,55)
            for _,p in ipairs(Players:GetPlayers()) do
                local root=U.root(p)
                if root and (root.Position-npc.Root.Position).Magnitude<55 then
                    self.NextAmbient=t+1.5 self:use(r,nil,true) break
                end
            end
        end
    end
    for e in pairs(self.pets) do self:petStep(e,t) end
    for i=#self.paint,1,-1 do if not self.paint[i].Parent then table.remove(self.paint,i) end end
end
return G