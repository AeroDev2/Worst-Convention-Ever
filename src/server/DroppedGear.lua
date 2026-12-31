-- v1.1.11 | One physical, click-only pickup for an NPC's currently held merchandise.
local Players=game:GetService("Players")
local PhysicsService=game:GetService("PhysicsService")
local Art=require(script.Parent.MerchantArt)
local U=require(script.Parent.Util)
local Arrival=require(script.Parent.ArrivalData)
local RS=game:GetService("ReplicatedStorage")
local D={}
D.__index=D
function D.new(ctx)
    local self=setmetatable({ctx=ctx,records={},hint={},cfg=ctx.config.Drops},D)
    self.group=pcall(function()
        if not PhysicsService:IsCollisionGroupRegistered("WCE_DroppedGear") then PhysicsService:RegisterCollisionGroup("WCE_DroppedGear") end
        PhysicsService:CollisionGroupSetCollidable("WCE_DroppedGear","WCE_DroppedGear",false)
        if PhysicsService:IsCollisionGroupRegistered("WCE_AmbientCrowd") then
            PhysicsService:CollisionGroupSetCollidable("WCE_DroppedGear","WCE_AmbientCrowd",false)
        end
    end)
    return self
end
function D:discard(rec)
    self.records[rec.Model]=nil
    if rec.Click then rec.Click:Disconnect() end
    if rec.Model.Parent then rec.Model:Destroy() end
end
function D:claim(rec,p,now)
    local ctx=self.ctx
    local profile=ctx.profiles:get(p)
    if self.records[rec.Model]~=rec or rec.Taken or now>=rec.Expires or not profile
        or not U.canInteract(p,rec.Body,self.cfg.ClickRange) then return false end
    local n=profile.Inventory[rec.Id] or 0
    if n>=ctx.config.MaxItemCount then ctx:notice(p,"No room for that item.") return false end
    rec.Taken=true
    if rec.Spill then
        if not Arrival.spill(profile,ctx.config,rec.Id,os.time()) then rec.Taken=false return false end
    else profile.Inventory[rec.Id]=n+1 end
    self:discard(rec)
    ctx:state(p)
    if ctx.gear then ctx.gear:take(p,rec.Id) end
    ctx:notice(p,"Picked up: "..ctx.config.Items[rec.Id].Name)
    if ctx.attendance then ctx.attendance:touch(p) end
    return true
end
function D:pickup(model,p)
    local rec=self.records[model]
    if rec then return self:claim(rec,p,os.clock()) end
    return false
end
function D:spillCount()
    local n=0
    for _,rec in pairs(self.records) do if rec.Spill then n+=1 end end
    return n
end
-- Persistent across scene cleanup, exact imported art, one physical assembly.
-- New spills pause at the cap rather than deleting existing merchandise.
function D:spawnSpill(id,template,start,landing,playerDrop,classicArt)
    if not playerDrop and self:spillCount()>=self.ctx.config.MiniEvents.MaxSpilledItems then return false end
    local model=Instance.new("Model")
    model.Name=playerDrop and "WCE_DroppedGear" or "WCE_SpilledMerchandise"
    local ok,err=pcall(function()
        local art=template:Clone()
        if art:IsA("Tool") or art:IsA("Accessory") then
            for _,child in ipairs(art:GetChildren()) do child.Parent=model end
            art:Destroy()
        else art.Parent=model end
        local count=Art.sanitize(model,"Visual")
        assert(count>=1 and count<=64,"spill art outside geometry budget")
        local cf,size=model:GetBoundingBox()
        assert(size.Magnitude>.05 and size.Magnitude<(playerDrop and 40 or 12),"drop geometry outside size budget")
        if classicArt then classicArt.Parent=assert(model:FindFirstChildWhichIsA("BasePart",true)) end
        local body=Instance.new("Part")
        body.Name="DropBody" body.Size=Vector3.new(math.max(.15,size.X),math.max(.15,size.Y),math.max(.15,size.Z))
        body.Transparency=1 body.CFrame=cf body.Parent=model
        model.PrimaryPart=body
        model:PivotTo(CFrame.new(start))
        for _,p in ipairs(model:GetDescendants()) do
            if p:IsA("BasePart") then
                p.Anchored=false p.CanCollide=p==body p.CanTouch=false
                p.CanQuery=p~=body p.Massless=p~=body
                if self.group then p.CollisionGroup="WCE_DroppedGear" end
                if p~=body then
                    local w=Instance.new("WeldConstraint") w.Part0=body w.Part1=p w.Parent=body
                end
            end
        end
        local modifier=Instance.new("PathfindingModifier") modifier.PassThrough=true modifier.Parent=body
        local click=Instance.new("ClickDetector") click.MaxActivationDistance=self.cfg.ClickRange click.Parent=model
        model:SetAttribute("WCE_DroppedItem",id) model:SetAttribute("WCE_PersistentSpill",not playerDrop)
        model.Parent=self.ctx.runtime
        pcall(function() body:SetNetworkOwner(nil) end)
        local flight=.4
        body.AssemblyLinearVelocity=(landing-start)/flight+Vector3.new(0,workspace.Gravity*flight/2,0)
        body.AssemblyAngularVelocity=Vector3.new(4,1,3)
        local rec={Model=model,Body=body,Id=id,At=os.clock(),Expires=playerDrop and os.clock()+self.cfg.Lifetime or math.huge,Spill=not playerDrop,PlayerDrop=playerDrop==true}
        rec.Click=click.MouseClick:Connect(function(p)
            local good,why=pcall(self.claim,self,rec,p,os.clock())
            if not good then U.warn("Spill interaction: "..tostring(why)) end
        end)
        self.records[model]=rec
    end)
    if not ok then model:Destroy() if classicArt then classicArt:Destroy() end U.warn("Loose merchandise failed: "..tostring(err)) return false end
    return true
end
-- Only finite unlisted stock can be transferred. A reusable personal unlock
-- is not merchandise. The client never supplies a model, quantity or pose.
function D:dropPlayer(p,id)
    local ctx=self.ctx
    local d=ctx.profiles:get(p)
    local item=U.str(id) and ctx.config.Items[id]
    local root=U.root(p)
    local hum=p.Character and p.Character:FindFirstChildOfClass("Humanoid")
    if not d or not item or not root or not hum or hum.Health<=0 or U.isDown(p.Character) or ctx.panels and ctx.panels.hosts[p] then return false end
    local n=d.Inventory[id] or 0
    if n<1 then ctx:notice(p,"Only actual stock can be dropped. Free equipment stays in your library.") return false end
    local total=0
    for _,r in pairs(self.records) do if not r.Spill then total+=1 end end
    if total>=self.cfg.MaxDrops then ctx:notice(p,"Too many dropped items nearby. Pick something up first.") return false end
    local template,folded
    local temporary
    if item.WearSlot=="Shirt" or item.WearSlot=="Pants" then
        local Booth=require(script.Parent.BoothPresentation)
        folded=Booth.topArt(ctx,item)
        if folded then
            temporary=Instance.new("Part") temporary.Size=Vector3.new(2,.2,2)
            temporary.Color=Booth.foldedColor(id,item) temporary.Name="Folded clothing"
            template=temporary
        end
    elseif item.GearKind and item.GearKind~="Pet" then
        template=Art.template(item.Template)
    else
        local assets=RS.WCE:FindFirstChild("Assets")
        local displays=assets and assets:FindFirstChild("StandDisplays")
        local wear=assets and assets:FindFirstChild("Wearables")
        template=displays and (displays:FindFirstChild(id) or displays:FindFirstChild(item.Template or ""))
            or wear and wear:FindFirstChild(item.Template or "") or Art.template(item.Template)
    end
    if not template or not template.Archivable then ctx:notice(p,"No physical item model is available to drop.") return false end
    local origin=root.Position
    local direction=root.CFrame.LookVector
    local params=RaycastParams.new() params.FilterType=Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances={p.Character,ctx.runtime} params.RespectCanCollide=true
    local hit=workspace:Raycast(origin,direction*3,params)
    local start=origin+direction*(hit and math.max(.4,hit.Distance-.6) or 2.8)
    local floor=workspace:Raycast(start,Vector3.new(0,-9,0),params)
    if not floor then
        if temporary then temporary:Destroy() end
        if folded then folded:Destroy() end
        ctx:notice(p,"Find a floor to drop the item onto.") return false
    end
    local landing=floor.Position+Vector3.new(0,.5,0)
    -- spawnSpill is synchronous; no remote quantity or free-copy transaction.
    local ok=self:spawnSpill(id,template,start,landing,true,folded)
    if temporary then temporary:Destroy() end
    if not ok then ctx:notice(p,"Could not drop that item. Your stock was unchanged.") return false end
    d.Inventory[id]=n>1 and n-1 or nil
    if ctx.gear then ctx.gear:sync(p,d) end
    ctx:state(p)
    ctx:notice(p,"Dropped: "..item.Name)
    return true
end
function D:spawn(npc,e)
    local item=self.ctx.config.Items[e.Id]
    if not item or (npc.Owned[e.Id] or 0)<1 then return false end
    local hand=e.Model and e.Model:FindFirstChild("Handle",true)
    -- The native knight Tool may be detached by the engine during death.
    -- Retain exactly one canonical sword drop at the body in that case.
    if (not hand or not hand:IsA("BasePart")) and e.NativeKnight then
        hand=U.part(npc.Model,"RightHand") or U.part(npc.Model,"Right Arm") or npc.Root
    end
    if not hand or not hand:IsA("BasePart") then return false end
    local pose=hand.CFrame
    local tool=Art.tool(item.Template)
    if not tool then return false end
    local body=tool:FindFirstChild("Handle")
    local model=Instance.new("Model")
    model.Name="WCE_DroppedGear"
    for _,child in ipairs(tool:GetChildren()) do child.Parent=model end
    tool:Destroy()
    if not body then model:Destroy() return false end
    local ok,err=pcall(function()
        local count=Art.sanitize(model,"Tool")
        assert(count>=1 and count<=64,"drop geometry outside budget")
        model.PrimaryPart=body
        model:PivotTo(pose*body.CFrame:Inverse()*model:GetPivot())
        for _,part in ipairs(model:GetDescendants()) do
            if part:IsA("BasePart") then
                part.Anchored=false part.CanCollide=part==body part.CanTouch=false
                part.CanQuery=true part.Massless=part~=body
                if self.group then part.CollisionGroup="WCE_DroppedGear" end
                if part~=body then
                    local weld=Instance.new("WeldConstraint") weld.Part0=body weld.Part1=part weld.Parent=body
                end
            end
        end
        local modifier=Instance.new("PathfindingModifier") modifier.PassThrough=true modifier.Parent=body
        local click=Instance.new("ClickDetector") click.MaxActivationDistance=self.cfg.ClickRange click.Parent=model
        model:SetAttribute("WCE_DroppedItem",e.Id)
        model.Parent=self.ctx.runtime
        pcall(function() body:SetNetworkOwner(nil) end)
        body.AssemblyLinearVelocity=Vector3.new(0,-1,0)
        local now=os.clock()
        local rec={Model=model,Body=body,Id=e.Id,At=now,Expires=now+self.cfg.Lifetime}
        rec.Click=click.MouseClick:Connect(function(p)
            local good,why=pcall(self.claim,self,rec,p,os.clock())
            if not good then U.warn("Dropped gear interaction: "..tostring(why)) end
        end)
        self.records[model]=rec
    end)
    if not ok then model:Destroy() U.warn("Dropped gear failed: "..tostring(err)) return false end
    npc.Owned[e.Id]-=1
    if npc.Owned[e.Id]<=0 then npc.Owned[e.Id]=nil end
    local n,oldest=0,nil
    for _,r in pairs(self.records) do
        if not r.Spill then
            n+=1
            if r.Model~=model and not r.PlayerDrop and (not oldest or r.At<oldest.At) then oldest=r end
        end
    end
    if n>self.cfg.MaxDrops then self:discard(oldest or self.records[model]) end
    return true
end
function D:tick(now)
    for _,rec in pairs(self.records) do
        if not rec.Model.Parent or not rec.Body.Parent or now>=rec.Expires then self:discard(rec) end
    end
    local present={}
    for _,p in ipairs(Players:GetPlayers()) do
        present[p]=true
        if now>=(self.hint[p] or 0) then
            local root=U.root(p)
            if root and not U.isDown(p.Character) then
                for _,rec in pairs(self.records) do
                    if (root.Position-rec.Body.Position).Magnitude<=self.cfg.HintRange
                        and U.canInteract(p,rec.Body,self.cfg.ClickRange) then
                        self.hint[p]=now+self.cfg.HintCooldown
                        self.ctx:notice(p,"Click the "..self.ctx.config.Items[rec.Id].Name.." on the ground to pick it up.")
                        break
                    end
                end
            end
        end
    end
    for p in pairs(self.hint) do if not present[p] then self.hint[p]=nil end end
end
function D:close()
    for _,rec in pairs(self.records) do self:discard(rec) end
end
return D
