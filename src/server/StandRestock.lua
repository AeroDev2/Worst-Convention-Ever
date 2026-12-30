-- WCE v1.0.9 | Existing suitcase visuals, per-player SKU cooldowns, claim lifecycle.
local SS=game:GetService("ServerStorage")
local Players=game:GetService("Players")
local U=require(script.Parent.Util)
local T=require(script.Parent.CrowdTuning)
local Rules=require(script.Parent.StandRules)
local R={}
R.__index=R
local function key(p) return p.UserId or p end
local function valid(c,id)
    if type(id)~="string" then return nil end
    local item=c.Items[id]
    -- Return the actual item definition, not a boolean eligibility flag.
    -- Both register() and reason() need WearSlot, Template, etc.
    if type(item)~="table" or item.EarlyReward or item.AttendanceReward or item.AvatarReplica then
        return nil
    end
    return item
end
local function isVisual(node)
    if not node or not (node:IsA("BasePart") or node:IsA("Model")) or not node.Archivable then return false end
    if node:IsA("BasePart") and node.Transparency<.95 then return true end
    for _,part in ipairs(node:GetDescendants()) do
        if part:IsA("BasePart") and part.Transparency<.95 then return true end
    end
    return false
end
local function namedCase(o)
    local name=string.lower(o.Name)
    return o:GetAttribute("WCE_Suitcase")==true or name:find("suitcase",1,true) or name:find("briefcase",1,true)
end
local function pickArt(node)
    if namedCase(node) and isVisual(node) then return node end
    for _,child in ipairs(node:GetDescendants()) do
        if namedCase(child) and isVisual(child) then return child end
    end
    -- Don't guess that a visible marker, hat, or random box is the suitcase.
    -- An existing unmarked/separate suitcase can be registered once in Studio.
end
function R.new(ctx)
    local self=setmetatable({ctx=ctx,stock={},cooldowns={},placed={}},R)
    local c=ctx.config
    local assets=SS:FindFirstChild("WCEAssets")
    local folder=assets and assets:FindFirstChild("DealerRestock")
    local configured=folder and folder:FindFirstChild("Suitcase")
    if isVisual(configured) then self.Template=configured end
    local function register(node)
        local id=node:GetAttribute("ItemId")
        local item=valid(c,id)
        if not item then return end
        local qty=node:GetAttribute("PickupQuantity")
        if not U.integer(qty,1,T.MaxShopBatch) then qty=(item.WearSlot=="Shirt" or item.WearSlot=="Pants") and 3 or 1 end
        self.stock[id]=math.max(self.stock[id] or 0,qty)
    end
    -- Phase 1: inspect and register all sources before mutating the live map.
    -- If validation unexpectedly fails, the old pickups stay in place.
    local pending={}
    for _,f in ipairs({ctx.map.HatSpawns,ctx.map.MerchandiseSpawns}) do
        for _,node in ipairs(f:GetChildren()) do
            if node:GetAttribute("WCE_PublicPickup")~=true and valid(c,node:GetAttribute("ItemId")) then
                register(node)
                if not self.Template then self.Template=pickArt(node) end
                table.insert(pending,{Node=node,Parent=node.Parent})
            end
        end
    end
    if folder then for _,node in ipairs(folder:GetChildren()) do register(node) end end
    -- If no pickups were authored, or the original set omitted clothing types,
    -- default replenishment is deliberately confined to permit-free classic apparel.
    for id,item in pairs(c.Items) do
        if valid(c,id) and not item.Permit and (item.WearSlot=="Shirt" or item.WearSlot=="Pants") then
            self.stock[id]=self.stock[id] or (c.Booth.RestockDefaultQuantity or 3)
        end
    end
    if not self.Template then U.warn("No actual suitcase art found. Select your existing suitcase and run StandSetup.useSelectedSuitcase(); until then restock uses the stand's prompt.") end
    -- Phase 2: archive legacy sources only after the catalogue is ready.
    -- On an exceptional reparent failure, restore anything already moved.
    if #pending>0 then
        local archive=Instance.new("Folder")
        archive.Name="WCE_RuntimeRestockSources"
        local ok,err=pcall(function()
            archive.Parent=SS
            for _,entry in ipairs(pending) do entry.Node.Parent=archive end
        end)
        if not ok then
            local restored=true
            for i=#pending,1,-1 do
                local entry=pending[i]
                if entry.Node.Parent~=entry.Parent then
                    local moved=pcall(function() entry.Node.Parent=entry.Parent end)
                    restored=restored and moved
                end
            end
            if restored then archive:Destroy() end
            error("Restock source archive failed: "..tostring(err)
                ..(restored and " (original pickup parents restored)" or " (partial restore; archive retained)"),0)
        end
    end
    return self
end
local visualClass={Model=true,Folder=true,Part=true,MeshPart=true,UnionOperation=true,WedgePart=true,CornerWedgePart=true,
    SpecialMesh=true,BlockMesh=true,CylinderMesh=true,Decal=true,Texture=true,SurfaceAppearance=true,Attachment=true,Bone=true}
local function cloneVisual(template)
    if not template then return nil end
    local obj=template:Clone()
    if not obj then return nil end
    local wrapper=Instance.new("Model") wrapper.Name="WCE_RestockSuitcase"
    for _,o in ipairs(obj:GetDescendants()) do if not visualClass[o.ClassName] then o:Destroy() end end
    if not visualClass[obj.ClassName] then obj:Destroy() wrapper:Destroy() return nil end
    obj.Parent=wrapper
    local n=0
    for _,part in ipairs(wrapper:GetDescendants()) do
        if part:IsA("BasePart") then n+=1 part.Anchored=true part.CanCollide=false part.CanTouch=false part.CanQuery=false end
    end
    if n==0 or n>150 then wrapper:Destroy() return nil end
    return wrapper
end
function R:clear(s)
    self.placed[s]=nil
    if s.RestockPrompt then s.RestockPrompt:Destroy() end
    if s.RestockVisual then s.RestockVisual:Destroy() end
    s.RestockVisual=nil s.RestockPrompt=nil s.RestockAnchor=nil
end
function R:spawn(s,activate)
    self:clear(s)
    if not s.Owner or not s.Part:IsDescendantOf(workspace) then return end
    local part=s.Part
    local visual=cloneVisual(self.Template)
    local anchor
    if visual then
        local box,size=visual:GetBoundingBox()
        -- Preserve the real model's proportions and size; reject a prop that
        -- cannot plausibly fit near a stand rather than invent a replacement.
        if size.X<=8 and size.Z<=8 and size.Y<=6 and size.Y>.05 then
            local authored=part:FindFirstChild("SuitcaseSpot")
            local candidates={}
            if authored and authored:IsA("Attachment") then table.insert(candidates,authored.WorldPosition) end
            local rear=part.Size.Z/2+size.Z/2+0.35
            local side=math.max(0,part.Size.X/2-size.X/2)
            for _,x in ipairs({0,-side,side}) do
                table.insert(candidates,(part.CFrame*CFrame.new(x,0,rear)).Position)
            end
            for _,x in ipairs({-1,1}) do
                table.insert(candidates,(part.CFrame*CFrame.new(x*(part.Size.X/2+size.X/2+.35),0,0)).Position)
            end
            local excludes={}
            if self.ctx.runtime then table.insert(excludes,self.ctx.runtime) end
            for _,p in ipairs(Players:GetPlayers()) do if p.Character then table.insert(excludes,p.Character) end end
            if self.ctx.npcs then for _,r in ipairs(self.ctx.npcs.records or {}) do table.insert(excludes,r.Model) end end
            local ray=RaycastParams.new() ray.FilterType=Enum.RaycastFilterType.Exclude
            ray.FilterDescendantsInstances=excludes ray.RespectCanCollide=true
            local overlap=OverlapParams.new() overlap.FilterType=Enum.RaycastFilterType.Exclude
            overlap.FilterDescendantsInstances=excludes overlap.RespectCanCollide=true overlap.MaxParts=1
            for _,pos in ipairs(candidates) do
                local hit=workspace:Raycast(pos+Vector3.new(0,2,0),Vector3.new(0,-10,0),ray)
                local tableY=s.Access and s.Access.WorldPosition.Y or part.Position.Y+.75
                if hit and hit.Normal.Y>=.75 and tableY-hit.Position.Y>=1.4 and tableY-hit.Position.Y<=6 then
                    local cf=CFrame.new(hit.Position+Vector3.new(0,size.Y/2+.05,0))*part.CFrame.Rotation
                    local extent=math.sqrt(size.X^2+size.Z^2)/2
                    local crowded=false
                    for other,space in pairs(self.placed) do
                        if other~=s and math.abs(space.Pos.Y-cf.Position.Y)<4 then
                            local d=space.Pos-cf.Position
                            if math.sqrt(d.X^2+d.Z^2)<space.Radius+extent+.15 then crowded=true break end
                        end
                    end
                    if not crowded and #workspace:GetPartBoundsInBox(cf,Vector3.new(math.max(.05,size.X-.08),math.max(.05,size.Y-.09),math.max(.05,size.Z-.08)),overlap)==0 then
                        visual:PivotTo(cf*box:ToObjectSpace(visual:GetPivot()))
                        visual.Parent=part s.RestockVisual=visual self.placed[s]={Pos=cf.Position,Radius=extent}
                        for _,o in ipairs(visual:GetDescendants()) do if o:IsA("BasePart") and o.Transparency<.95 then anchor=o break end end
                        break
                    end
                end
            end
        end
        if not anchor then visual:Destroy() s.RestockVisual=nil self.placed[s]=nil
            U.warn("No clear nearby suitcase placement at "..s.Name.."; use the stand restock menu or add a SuitcaseSpot.")
        end
    end
    -- Missing/blocked art never prevents a player's business; the stand menu
    -- still restocks. No extra placeholder mesh or permanent world prompt.
    anchor=anchor or s.Access or part
    s.RestockAnchor=anchor
    if s.RestockVisual then
        local prompt=Instance.new("ProximityPrompt")
        prompt.Name="WCE_RestockPrompt" prompt.ActionText="Restock merchandise" prompt.ObjectText="Your stand supplies"
        prompt.RequiresLineOfSight=false prompt.MaxActivationDistance=10 prompt.HoldDuration=0
        prompt.Parent=anchor s.RestockPrompt=prompt
        prompt.Triggered:Connect(function(p)
            if s.Owner==p and self:near(p,s) and prompt.Parent==anchor then activate(p) end
        end)
    end
end
function R:near(p,s)
    local anchor=s.RestockAnchor
    local root=U.root(p)
    if not anchor or not anchor:IsDescendantOf(workspace) or not root or U.isDown(p.Character) then return false end
    local pos=anchor:IsA("Attachment") and anchor.WorldPosition or anchor.Position
    return (root.Position-pos).Magnitude<=12
end
function R:reason(p,s,id,t)
    local ctx=self.ctx
    local data=ctx.profiles:get(p)
    local item=valid(ctx.config,id)
    if s.Owner~=p or not data or not item or not self.stock[id] then return "Unavailable" end
    if not ctx.permits:canSell(data,id) then return "Permit required" end
    if ctx.assetReady and not ctx.assetReady(item) or ctx.clothing and not ctx.clothing:ready(item) then return "Asset unavailable" end
    if (data.Inventory[id] or 0)>=ctx.config.MaxItemCount then return "Inventory full" end
    local blocked=Rules.block(ctx.config,s,id)
    if blocked then return blocked end
    if ((self.cooldowns[key(p)] or {})[id] or 0)>t then return "Restocking soon" end
    return nil
end
function R:offers(p,s)
    local result={}
    if s.Owner~=p then return result end
    local now=os.clock()
    local data=self.ctx.profiles:get(p)
    if not data then return result end
    for id,qty in pairs(self.stock) do
        local item=valid(self.ctx.config,id)
        if item then
            local reason=self:reason(p,s,id,now)
            local remaining=math.max(0,math.ceil(((self.cooldowns[key(p)] or {})[id] or 0)-now))
            local grant=math.min(qty,math.max(0,self.ctx.config.MaxItemCount-(data.Inventory[id] or 0)))
            result[id]={Quantity=grant,Blocked=reason,Remaining=remaining,Category=Rules.category(item),
                BatchEligible=not (s.ManualRemoved and s.ManualRemoved[id])}
        end
    end
    return result
end
function R:collect(p,s,id)
    if not U.str(id) or not self:near(p,s) then return false,"Use your stand or nearby suitcase." end
    local t=os.clock()
    local reason=self:reason(p,s,id,t)
    if reason then return false,reason end
    local data=self.ctx.profiles:get(p)
    local qty=math.min(self.stock[id],self.ctx.config.MaxItemCount-(data.Inventory[id] or 0))
    data.Inventory[id]=(data.Inventory[id] or 0)+qty
    self:remove(p)
    local cd=self.cooldowns[key(p)] or {} self.cooldowns[key(p)]=cd
    cd[id]=t+self.ctx.config.HatPickupCooldown
    return true,qty
end
function R:remove(p)
    -- Retain recent SKU cooldowns on rejoin within this server; prune expired
    -- records as players leave/collect, not a permanent account data field.
    local now=os.clock()
    for user,entries in pairs(self.cooldowns) do
        for id,expiry in pairs(entries) do if expiry<=now then entries[id]=nil end end
        if not next(entries) then self.cooldowns[user]=nil end
    end
end
return R
