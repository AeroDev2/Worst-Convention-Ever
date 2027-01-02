-- Worst Convention Ever | owned and public vending & claw machines | v1.1.43
local HttpService=game:GetService("HttpService")
local ReplicatedStorage=game:GetService("ReplicatedStorage")
local ServerStorage=game:GetService("ServerStorage")
local TextService=game:GetService("TextService")
local Tags=game:GetService("CollectionService")
local U=require(script.Parent.Util)
local D=require(script.Parent.MachineData)
local A=require(script.Parent.AchievementData)
local Feel=require(script.Parent.TransactionFeel)
local Mechanic=require(script.Parent.MachineMechanics)
local Placement=require(script.Parent.ArcadePlacement)
local Native=require(script.Parent.NativeVending)
local Players=game:GetService("Players")
local Machines={}
Machines.__index=Machines
local function token() return HttpService:GenerateGUID(false) end
local function now() return workspace:GetServerTimeNow() end
local function sorted(t)
    local keys={} for k in pairs(t) do table.insert(keys,k) end table.sort(keys) return keys
end
local function rgb(t) return Color3.fromRGB(t[1],t[2],t[3]) end
local function hexColor(v)
    return Color3.fromRGB(tonumber(v:sub(1,2),16),tonumber(v:sub(3,4),16),tonumber(v:sub(5,6),16))
end
local function compatible(site,kind) return site.Allowed=="Any" or site.Allowed==kind end
local function sanitize(model,limit,display,native)
    local objects=model:GetDescendants()
    local count=model:IsA("BasePart") and 1 or 0
    for _,o in ipairs(objects) do if o:IsA("BasePart") then count+=1 end end
    if count>limit or count==0 then return false end
    local function clean(o)
        if o:IsA("BasePart") then
            o.Anchored=true
            if display then o.CanCollide=false o.CanTouch=false o.CanQuery=false end
        end
    end
    for _,o in ipairs(objects) do
        if o:IsA("LuaSourceContainer") or o:IsA("ProximityPrompt") or o:IsA("RemoteEvent") or o:IsA("RemoteFunction")
            or o:IsA("BindableEvent") or o:IsA("BindableFunction")
            or (o:IsA("ClickDetector") and not (native and o:IsDescendantOf(model.Keypad.Buttons))) then o:Destroy() else clean(o) end
    end
    clean(model)
    return true
end
function Machines.new(ctx)
    local self=setmetatable({ctx=ctx,cfg=ctx.config.Machines,sites={},active={},sessions={},attempts={},vends={},clawAt={},brandAt={},rng=Random.new()},Machines)
    local function scenes(name)
        local list,seen={},{}
        local map=ctx.map[name]
        local relocated=U.sceneFolder(name)
        for _,root in ipairs({map,relocated or map}) do
            for _,obj in ipairs(U.children(root)) do
                if not seen[obj] then seen[obj]=true table.insert(list,obj) end
            end
        end
        if name=="Machines" then
            for _,obj in ipairs(Tags:GetTagged("WCE_PublicMachine")) do
                if obj:IsA("Model") and obj:IsDescendantOf(workspace) and not seen[obj] then
                    seen[obj]=true table.insert(list,obj)
                end
            end
        end
        return list
    end
    for _,model in ipairs(scenes("Machines")) do
        local ok,err=pcall(function()
        local part=U.part(model,"Interaction")
        local preset=self.cfg.Presets[model:GetAttribute("Preset")]
        if model:IsA("Model") and part and preset and self.cfg.Types[preset.Type] and #self.sites<self.cfg.MaxSites then
            local site={Part=part,Name=model.Name,Public=true,Allowed=preset.Type,Generation=1,Preset=preset}
            local record=D.make(ctx.config,preset.Type)
            record.Brand=self.cfg.Brands[preset.Brand] and preset.Brand or record.Brand
            record.Palette=self.cfg.Palettes[preset.Palette] and preset.Palette or record.Palette
            record.Logo=self.cfg.Logos[preset.Logo] and preset.Logo or "none"
            site.Current={Site=site,Token=token(),Art=model,Record=record,RefillAt=now()+self.cfg.PublicRefillSeconds,BrandEpoch=0,Rig=Mechanic.inspect(model,preset.Type)}
            if preset.Type=="Vending" then
                site.Current.Native=Native.inspect(model)
                assert(site.Current.Native,"Native vending rig missing; run WorldSetup.nativeVending() in Edit mode")
            end
            for _,key in ipairs(sorted(preset.Stock or {})) do
                local offer=preset.Stock[key]
                if D.product(ctx.config,record,key) and self:productReady(site.Current,key) and type(offer)=="table" and U.integer(offer.Price,1,self.cfg.MaxPrice)
                    and D.room(ctx.config,record,key,offer.Stock) then
                    record.Listings[key]={Price=offer.Price,Stock=offer.Stock}
                end
            end
            if preset.Type=="Claw" and site.Current.Rig then Mechanic.reset(site.Current.Rig) end
            if preset.Type=="Claw" and not site.Current.Rig then U.warn("Claw rig not configured: "..model.Name..". See WorldSetup.machineClawDemo / adoptMachine.") end
            -- Preserve authored preset prices; add genuine prizes only when no configured item fits.
            local hasProduct=false
            for id in pairs(record.Listings) do if self:productReady(site.Current,id) then hasProduct=true break end end
            if not hasProduct and preset.Type=="Claw" then
                for _,id in ipairs({"toy_duck","toy_bear","suspicious_soda"}) do
                    local product=D.product(ctx.config,record,id)
                    if product and self:productReady(site.Current,id) and D.room(ctx.config,record,id,3) then
                        record.Listings[id]={Price=product.Suggested,Stock=3}
                    end
                end
            end
            site.Original={}
            for id,v in pairs(record.Listings) do site.Original[id]=v.Stock end
            self:addSite(site)
            if site.Current.Native then self:bindNative(site.Current) end
        else U.warn("Public machine needs Model, Interaction Part, valid Preset and available site capacity: "..model.Name) end
        end)
        if not ok then U.warn("Public machine skipped: "..model.Name.." | "..tostring(err)) end
    end
    for _,model in ipairs(scenes("MachineSpots")) do
        local ok,err=pcall(function()
        local part,mount=U.part(model,"Interaction"),U.part(model,"Mount")
        local allowed=model:GetAttribute("MachineType") or "Any"
        if model:IsA("Model") and part and mount and (allowed=="Any" or self.cfg.Types[allowed]) and #self.sites<self.cfg.MaxSites then
            local pad=model:GetAttribute("WCE_LobbyMachineSpot")==true and U.part(model,"EditorFootprint") or nil
            self:addSite({Part=part,Mount=mount,Name=model.Name,Allowed=allowed,Generation=1,Model=model,Pad=pad,PadAlpha=pad and pad.Transparency})
        else U.warn("Machine spot needs Model, Mount and Interaction Parts and valid MachineType: "..model.Name) end
        end)
        if not ok then U.warn("Machine spot skipped: "..model.Name.." | "..tostring(err)) end
    end
    task.spawn(function()
        while true do
            task.wait(.5)
            local ok,err=pcall(self.tick,self)
            if not ok and err~=self.LastTickError then self.LastTickError=err U.warn("Machine scheduler: "..tostring(err)) end
        end
    end)
    return self
end
function Machines:addSite(site)
    table.insert(self.sites,site)
    site.Prompt=U.prompt(site.Part,"Use machine",site.Name,function(p) self:open(p,site) end,self.ctx.config.InteractionDistance)
    self:visual(site)
end
function Machines:record(m)
    if not m then return nil,nil end
    if not m.Owner then return m.Record,nil end
    local d=self.ctx.profiles:get(m.Owner)
    return d and d.Machines[m.Id],d
end
function Machines:brand(m,r)
    return m.FilteredBrand or self.cfg.Brands[r.Brand] or self.cfg.Types[r.Type].Name
end
function Machines:filter(p,raw)
    local ok,result=pcall(function()
        return TextService:FilterStringAsync(raw,p.UserId,Enum.TextFilterContext.PublicChat):GetNonChatStringForBroadcastAsync()
    end)
    if ok and type(result)=="string" and #result>0 then return result end
    return nil
end
function Machines:restoreBrand(m)
    local r=self:record(m)
    if not r or r.BrandText=="" then return end
    local raw,epoch=r.BrandText,m.BrandEpoch
    task.spawn(function()
        local filtered=self:filter(m.Owner,raw)
        local fresh=self:record(m)
        if filtered and m.Site.Current==m and fresh and fresh.BrandText==raw and m.BrandEpoch==epoch then
            m.FilteredBrand=filtered self:visual(m.Site)
        end
    end)
end
function Machines:placeholder(kind,mount)
    local model=Instance.new("Model")
    model.Name="WCE_Placeholder_"..kind
    local function part(name,size,cf,parent,material)
        local p=Instance.new("Part") p.Name=name p.Size=size p.CFrame=mount.CFrame*cf
        p.Anchored=true p.Material=material or Enum.Material.SmoothPlastic p.Parent=parent return p
    end
    local bodyFolder=Instance.new("Folder") bodyFolder.Name="MainColor" bodyFolder.Parent=model
    local accentFolder=Instance.new("Folder") accentFolder.Name="AccentColor" accentFolder.Parent=model
    part("Body",Vector3.new(4,7,3),CFrame.new(0,3.5,0),bodyFolder)
    part("Front",Vector3.new(3.65,0.9,0.15),CFrame.new(0,6.25,-1.55),accentFolder)
    local sign=part("BrandSign",Vector3.new(3.55,0.85,0.08),CFrame.new(0,6.24,-1.65),model)
    sign.CanCollide=false sign.Transparency=1
    local slots=Instance.new("Folder") slots.Name="DisplaySlots" slots.Parent=model
    for i=1,3 do
        local mark=part(string.format("%02d",i),Vector3.new(0.1,0.1,0.1),CFrame.new((i-2)*1.1,4.4,-1.66),slots)
        mark.CanCollide=false mark.CanQuery=false mark.CanTouch=false mark.Transparency=1
    end
    return model
end
function Machines:template(kind)
    local assets=ServerStorage:FindFirstChild("WCEAssets")
    local templates=assets and assets:FindFirstChild("Machines")
    local template=templates and templates:FindFirstChild(self.cfg.Types[kind].Template)
    if template and template:IsA("Model") and template.Archivable then
        if kind=="Vending" then return Native.inspect(template) and template or nil end
        local rig=Mechanic.inspect(template,kind)
        if rig and (kind=="Claw" or rig.From) then return template end
    end
    -- Vending requires the empty, explicitly prepared original template.
    -- Never clone a stocked public cabinet (or generated placeholder).
end
function Machines:build(site,kind)
    local template=self:template(kind)
    if not template then
        if not self.ctx and kind=="Vending" then return self:placeholder(kind,site.Mount) end
        return nil
    end
    if not template:IsA("Model") then return nil end
    local model=template:Clone()
    if not model then return nil end
    for _,o in ipairs(model:GetDescendants()) do
        if o.Name=="WCE_ProductDisplay" or o.Name=="WCE_MachineSign" or o.Name=="WCE_MachineDelivery" or o.Name=="WCE_Logo" then o:Destroy() end
    end
    local native=kind=="Vending" and Native.inspect(model)
    if kind=="Vending" and not native then model:Destroy() return nil end
    if native then
        for _,lane in pairs(native.Lanes) do lane.Stock:ClearAllChildren() end
    end
    if not sanitize(model,256,false,native) then model:Destroy() return nil end
    model:PivotTo(site.Mount.CFrame)
    return model
end
function Machines:visual(site)
    local m=site.Current
    local r=self:record(m)
    local part=site.Part
    if not part.Parent then return end
    part:SetAttribute("WCE_MachineType",r and r.Type or nil)
    part:SetAttribute("WCE_MachineOwner",m and m.Owner and m.Owner.UserId or nil)
    part:SetAttribute("WCE_MachineStock",r and D.stock(r) or 0)
    part:SetAttribute("WCE_ClawAxis",nil)
    part:SetAttribute("WCE_ClawStart",nil)
    part:SetAttribute("WCE_ClawTarget",nil)
    if not m then
        part:SetAttribute("WCE_LastSoldItem",nil)
        part:SetAttribute("WCE_SaleSerial",nil)
    end
    if site.Prompt then
        site.Prompt.Enabled=not (m and m.Native and site.Public)
        if m and m.Native and m.Owner then
            site.Prompt:SetAttribute("WCE_PromptOwner",m.Owner.UserId)
            Tags:AddTag(site.Prompt,"WCE_OwnedVendingPrompt")
        elseif Tags:HasTag(site.Prompt,"WCE_OwnedVendingPrompt") then
            Tags:RemoveTag(site.Prompt,"WCE_OwnedVendingPrompt")
            site.Prompt:SetAttribute("WCE_PromptOwner",nil)
        end
        site.Prompt.ActionText=m and (m.Native and "Manage machine" or r and r.Type=="Claw" and "Play / manage claw" or "Buy / manage merchandise") or "Install a machine"
        site.Prompt.ObjectText=r and self:brand(m,r) or site.Name
    end
    if site.Pad and site.Pad.Parent then site.Pad.Transparency=m and 1 or site.PadAlpha end
    if not m or not r or not m.Art or not m.Art.Parent then return end
    local art=m.Art
    local colors=self.cfg.Palettes[r.Palette]
    if not (site.Public and art:GetAttribute("WCE_KeepPublicLook")==true) and (colors or (r.CustomMain and r.CustomAccent)) then
        for _,key in ipairs({"MainColor","AccentColor"}) do
            local folder=art:FindFirstChild(key)
            local custom=key=="MainColor" and r.CustomMain or r.CustomAccent
            local color=custom and hexColor(custom) or rgb(key=="MainColor" and colors.Main or colors.Accent)
            if folder then
                for _,o in ipairs(folder:GetDescendants()) do if o:IsA("BasePart") then o.Color=color end end
                if folder:IsA("BasePart") then folder.Color=color end
            end
            for _,o in ipairs(art:GetDescendants()) do
                if o:IsA("BasePart") and o:GetAttribute("WCE_MachineColorRole")==key then
                    o.Color=color
                    if o:IsA("UnionOperation") then o.UsePartColor=true end
                end
            end
        end
    end
    local logoPart=U.part(art,"LogoSurface")
    local logo=self.cfg.Logos[r.Logo]
    if logoPart and m.LogoKey~=r.Logo then
        m.LogoKey=r.Logo
        local old=logoPart:FindFirstChild("WCE_Logo")
        if old then old:Destroy() end
        if logo and U.integer(logo.AssetId,1,9007199254740991) then
            local decal=Instance.new("Decal") decal.Name="WCE_Logo" decal.Face=Enum.NormalId.Front
            decal.Texture="rbxassetid://"..string.format("%.0f",logo.AssetId) decal.Parent=logoPart
        end
    end
    if m.Native then
        Native.refresh(m,r,self.ctx.config,self:brand(m,r))
        return
    end
    local originalLook=site.Public and art:GetAttribute("WCE_KeepPublicLook")==true
    if not originalLook and not (m.Sign and m.Sign.Parent) then
        local signPart=U.part(art,"BrandSign")
        local gui
        if signPart then
            gui=Instance.new("SurfaceGui") gui.Face=Enum.NormalId.Front gui.PixelsPerStud=55 gui.Parent=signPart
        else
            gui=Instance.new("BillboardGui") gui.Size=UDim2.fromOffset(200,55)
            gui.StudsOffset=Vector3.new(0,3,0) gui.AlwaysOnTop=false gui.MaxDistance=40
            gui.Adornee=part gui.Parent=part
        end
        gui.Name="WCE_MachineSign" m.SignGui=gui
        local label=Instance.new("TextLabel") label.Size=UDim2.fromScale(1,1)
        label.BackgroundTransparency=0.1 label.BackgroundColor3=Color3.fromRGB(26,26,35)
        label.TextColor3=Color3.fromRGB(230,230,255) label.TextScaled=true label.TextWrapped=true
        label.Font=Enum.Font.GothamBold label.RichText=false label.Parent=gui m.Sign=label
    end
    if m.Sign and m.Sign.Parent then m.Sign.Text=self:brand(m,r).."\n"..(D.stock(r)>0 and tostring(D.stock(r)).." in stock" or "SOLD OUT") end
    -- A grab holds references to these exact units; never rebuild mid-attempt.
    if m.Attempt then return end
    local keys,signature={},{}
    for _,id in ipairs(sorted(r.Listings)) do
        local line=r.Listings[id]
        if line.Stock>0 and D.product(self.ctx.config,r,id) and self:productReady(m,id) then
            table.insert(keys,id)
            table.insert(signature,id..":"..line.Stock)
        end
    end
    signature=table.concat(signature,"|")
    if signature==m.DisplaySignature then return end
    m.DisplaySignature=signature
    local old=art:FindFirstChild("WCE_ProductDisplay") if old then old:Destroy() end
    local folder=Instance.new("Folder") folder.Name="WCE_ProductDisplay" folder.Parent=art
    local slots=Mechanic.slots(art,r.Type,m.Rig)
    m.DisplayUnits={}
    -- Round robin by product type, so the first stocked variety can't hide all others.
    local queue={}
    for layer=1,(r.Type=="Claw" and #slots or 1) do
        for _,id in ipairs(keys) do if r.Listings[id].Stock>=layer and #queue<#slots then table.insert(queue,id) end end
    end
    for i,id in ipairs(queue) do
        local at=slots[i]
        local template=Mechanic.source(self.ctx.config.Items[id],id)
        local clone,size=Mechanic.clone(template,folder,at)
        if clone then
            if r.Type=="Claw" then clone:PivotTo(clone:GetPivot()+Vector3.new(0,size.Y/2,0)) end
            table.insert(m.DisplayUnits,{Art=clone,Id=id,Size=size,Center=at.Position+(r.Type=="Claw" and Vector3.new(0,size.Y/2,0) or Vector3.zero)})
        end
    end
end
function Machines:productReady(m,id)
    local r=self:record(m)
    local item=self.ctx.config.Items[id]
    if not r or not item or (self.ctx.assetReady and not self.ctx.assetReady(item)) then return false end
    local source=Mechanic.source(item,id)
    if m.Native then return Native.fit(source)~=nil end
    return Mechanic.fit(m.Art,r.Type,source,m.Rig)
end
-- The public machine may have been registered before the Studio asset repair.
-- Add a missing preset only once, using the original validated preset stock.
function Machines:assetRecovered(id)
    for _,site in ipairs(self.sites) do
        local m=site.Current
        local r=self:record(m)
        local offer=site.Public and site.Preset and site.Preset.Stock and site.Preset.Stock[id]
        local changed=r and r.Listings[id]~=nil
        if r and offer and not r.Listings[id] and not site.Original[id]
            and D.product(self.ctx.config,r,id) and self:productReady(m,id)
            and U.integer(offer.Price,1,self.cfg.MaxPrice) and D.room(self.ctx.config,r,id,offer.Stock) then
            r.Listings[id]={Price=offer.Price,Stock=offer.Stock}
            site.Original[id]=offer.Stock changed=true
        end
        if m and r and site.Public and r.Type=="Claw" and not r.Listings[id]
            and (id=="toy_duck" or id=="toy_bear" or id=="suspicious_soda") then
            local product=D.product(self.ctx.config,r,id)
            if product and self:productReady(m,id) and D.room(self.ctx.config,r,id,3) then
                r.Listings[id]={Price=product.Suggested,Stock=3} site.Original[id]=3 changed=true
            end
        end
        if m and changed then m.DisplaySignature=nil pcall(self.visual,self,site) end
    end
end
function Machines:cancel(p)
    local a=self.attempts[p]
    if not a then return end
    self.attempts[p]=nil
    if a.Delivery then a.Delivery:Destroy() end
    if a.Machine.Attempt==a then
        a.Machine.Attempt=nil
        a.Machine.DisplaySignature=nil
        pcall(Mechanic.reset,a.Machine.Rig)
        pcall(self.visual,self,a.Machine.Site)
    end
    self.clawAt[p]=now()+self.cfg.ClawCooldown
end
function Machines:open(p,site)
    if not self.ctx.profiles:get(p) or not U.canInteract(p,site.Part,self.ctx.config.InteractionDistance+2) then return end
    if site.Current and site.Current.Native and site.Current.Owner~=p then
        self.ctx:notice(p,"Use the machine's physical keypad: row, letter, Enter.") return
    end
    local a=self.attempts[p]
    if a and a.Machine.Site~=site then if a.Phase=="Checkout" then return end self:cancel(p) end
    self:show(p,site,true)
end
function Machines:peerEnabled(p)
    local ctx=self.ctx
    return ctx.profiles:peerAllowed("Machine") and (not ctx.monetization or ctx.monetization:canPeer(p))
end
function Machines:peerBusy(p,m)
    local ctx=self.ctx
    return m.Owner~=nil and ((ctx.jobs and (ctx.jobs.shifts[p] or ctx.jobs.shifts[m.Owner]))~=nil
        or (ctx.panels and (ctx.panels.hosts[p] or ctx.panels.hosts[m.Owner]))~=nil)
end
function Machines:show(p,site,opening,old)
    local d=self.ctx.profiles:get(p)
    if not d or not site.Part.Parent or (old and self.sessions[p]~=old) then return end
    local m=site.Current
    if m and m.Native and m.Owner~=p then return end
    local r,owner=self:record(m)
    local session={Site=site,Token=token(),Generation=site.Generation,Expires=now()+self.cfg.SessionSeconds,Character=p.Character}
    self.sessions[p]=session
    local data={Kind="Machine",Session=session.Token,Previous=old and old.Token,Name=site.Name,Vacant=m==nil,
        Owns=m and m.Owner==p or false,Available=r~=nil,PeerEnabled=self:peerEnabled(p),Listings={},Catalog={},Stored={},Types={}}
    if m==nil then
        local active=self.active[p] or {}
        for _,id in ipairs(sorted(d.Machines)) do
            local record=d.Machines[id]
            if not active[id] and compatible(site,record.Type) then
                table.insert(data.Stored,{Id=id,Type=record.Type,Name=self.cfg.Brands[record.Brand],Stock=D.stock(record)})
            end
        end
        for _,kind in ipairs(sorted(self.cfg.Types)) do
            if compatible(site,kind) then table.insert(data.Types,{Id=kind,Name=self.cfg.Types[kind].Name,Cost=self.cfg.Types[kind].Cost,Ready=self:template(kind)~=nil}) end
        end
        data.OwnedCount=D.count(d.Machines) data.MaxOwned=self.cfg.MaxOwned
    elseif r then
        data.Name=self:brand(m,r) data.Type=r.Type data.Owner=m.Owner and m.Owner.DisplayName or nil
        data.Brand=r.Brand data.Palette=r.Palette data.Logo=r.Logo data.CustomMain=r.CustomMain data.CustomAccent=r.CustomAccent data.Stock=D.stock(r) data.Capacity=self.cfg.Types[r.Type].Capacity
        if data.Owns then
            data.Revenue=r.Revenue data.Sold=r.Sold
            data.HasColorAreas=m.Art:FindFirstChild("MainColor")~=nil or m.Art:FindFirstChild("AccentColor")~=nil
            if not data.HasColorAreas then
                for _,o in ipairs(m.Art:GetDescendants()) do
                    if o:IsA("BasePart") and o:GetAttribute("WCE_MachineColorRole") then data.HasColorAreas=true break end
                end
            end
        end
        data.Busy=m.Busy==true or m.Attempt~=nil or m.Vend~=nil
        data.Native=m.Native~=nil
        data.ClawReady=r.Type~="Claw" or m.Rig~=nil
        data.VisiblePrizes=r.Type=="Claw" and #(m.DisplayUnits or {}) or nil
        data.PeerBusy=not data.Owns and self:peerBusy(p,m) or false
        for _,id in ipairs(sorted(r.Listings)) do
            local line=r.Listings[id]
            local item=self.ctx.config.Items[id]
            local canSell=D.product(self.ctx.config,r,id)~=nil and self:productReady(m,id) and (not m.Owner or self.ctx.permits:canSell(owner,id))
            local code
            if m.Native then for k,v in pairs(m.Native.Slots) do if v==id then code=k break end end end
            table.insert(data.Listings,{Id=id,Name=item and item.Name or id,Price=line.Price,Stock=line.Stock,Valid=canSell,Code=code})
        end
        if data.Owns then
            if m.Native then
                local plan=self:restockPlan(m,r,owner)
                session.RestockQuote=plan.Signature
                data.Restock={Quantity=plan.Quantity,Cost=plan.Cost,FromInventory=plan.FromInventory,Affordable=owner.Money>=plan.Cost}
            end
            for _,id in ipairs(sorted(self.ctx.config.Items)) do
                local product=D.product(self.ctx.config,r,id)
                if product and (product.Wholesale or (d.Inventory[id] or 0)>0 or r.Listings[id]) and self:productReady(m,id) then table.insert(data.Catalog,{Id=id,Name=self.ctx.config.Items[id].Name,
                    Wholesale=product.Wholesale,Suggested=product.Suggested,Demand=product.Demand,
                    Inventory=d.Inventory[id] or 0,Allowed=self.ctx.permits:canSell(d,id)}) end
            end
        end
        local a=self.attempts[p]
        if a and m.Attempt==a then
            data.Attempt={Id=a.Id,Phase=a.Phase,Deadline=a.Expires,Status=a.Status or "Aim at a prize."}
        end
    end
    self.ctx:send(p,opening and "Panel" or "MachineUpdate",data)
end
function Machines:deploy(p,s,kind,id,expected)
    local site=s.Site
    local ctx,c=self.ctx,self.ctx.config
    local d=ctx.profiles:get(p)
    if not d or site.Public or site.Current then return false,"Spot is occupied." end
    local active=self.active[p] or {}
    self.active[p]=active
    local r
    if id then
        if not U.str(id) or active[id] then return false,"Machine not stored." end
        r=d.Machines[id] kind=r and r.Type
    else
        if not U.str(kind) or not self.cfg.Types[kind] or expected~=self.cfg.Types[kind].Cost
            or d.Money<expected or D.count(d.Machines)>=math.min(self.cfg.MaxOwned,64) then return false,"Purchase unavailable." end
    end
    if not kind or not compatible(site,kind) or not self.cfg.Types[kind] then return false,"This machine does not fit here." end
    if not site.Mount:IsDescendantOf(workspace) then return false,"Mount missing." end
    -- Construct art before debit; no yield between validating and committing ownership.
    local ok,art=pcall(function() return self:build(site,kind) end)
    if not ok or not art then return false,"Machine template invalid. Ask the developer to inspect it." end
    local rig=Mechanic.inspect(art,kind)
    local native=kind=="Vending" and Native.inspect(art) or nil
    if (kind=="Vending" and not native) or (kind=="Claw" and not rig) then
        art:Destroy() return false,"Machine template needs its original physical controls." end
    local spot=site.Model
    if spot and spot:GetAttribute("WCE_LobbyMachineSpot")==true then
        local room={CFrame=spot:GetAttribute("WCE_LobbyRoomCF"),Size=spot:GetAttribute("WCE_LobbyRoomSize"),FloorY=spot:GetAttribute("WCE_LobbyFloorY")}
        local box,size=Placement.measure(art,site.Mount.CFrame)
        local reservedSize=spot:GetAttribute("WCE_CabinetSize")
        local valid,clear=pcall(function()
            return typeof(room.CFrame)=="CFrame" and typeof(room.Size)=="Vector3" and type(room.FloorY)=="number"
                and box and size and typeof(reservedSize)=="Vector3"
                and (Placement.floorFrame(box,size).Position-site.Mount.Position).Magnitude<=.15
                and size.X<=reservedSize.X+.15 and size.Z<=reservedSize.Z+.15 and size.Y<=reservedSize.Y+.15
                and Placement.validate(room,site.Mount.CFrame,size,nil,{p.Character})
        end)
        if not valid or not clear then
            art:Destroy()
            return false,"Installation area is obstructed or no longer fits. No money spent."
        end
    end
    if not id then
        id=token() r=D.make(c,kind)
        d.Money-=expected d.Machines[id]=r
    end
    local m={Site=site,Owner=p,Id=id,Token=token(),Art=art,Rig=rig,Native=native,BrandEpoch=0,NextNPC=now()+self.cfg.NPCMinSeconds}
    site.Current=m site.Generation+=1 active[id]=m
    art.Name="WCE_Machine_"..id art.Parent=ctx.runtime
    self:visual(site)
    if native then self:bindNative(m) end
    self:restoreBrand(m)
    ctx:state(p)
    return true,"Installed! Restock and customize at this spot."
end
function Machines:pack(m)
    if not m or not m.Owner then return end
    local site=m.Site
    if site.Current~=m then return end
    if m.Attempt then self:cancel(m.Attempt.Player) end
    if m.Vend then
        if m.Vend.NPC then self:finishNPCVend(m.Vend,false) else self:finishNative(m.Vend,true) end
    end
    m.NPCVisitor=nil
    local active=self.active[m.Owner] if active then active[m.Id]=nil end
    site.Current=nil site.Generation+=1
    if m.SignGui then m.SignGui:Destroy() end
    if m.Art then m.Art:Destroy() end
    self:visual(site)
end
function Machines:available(m,id,price)
    local r,d=self:record(m)
    if not r or m.Site.Current~=m or m.Busy or not D.product(self.ctx.config,r,id) or not self:productReady(m,id) then return nil end
    local line=r.Listings[id]
    if not line or line.Stock<1 or line.Price~=price or not U.integer(price,1,self.cfg.MaxPrice) then return nil end
    if m.Owner and not self.ctx.permits:canSell(d,id) then return nil end
    return r,line,d
end
function Machines:pay(p,m,id,price,deliveryToken)
    local ctx,c=self.ctx,self.ctx.config
    local r,line,seller=self:available(m,id,price)
    local buyer=ctx.profiles:get(p)
    local selfVend=p==m.Owner and m.Native~=nil and deliveryToken~=nil
    if not r or (p==m.Owner and not selfVend) or not buyer or (not selfVend and buyer.Money<price) or (buyer.Inventory[id] or 0)>=c.MaxItemCount
        or (deliveryToken and buyer.PendingVending) then
        return false,"Stock, cash, price or inventory changed."
    end
    if selfVend then
        -- A self-checkout moves one's own stock into the same pending
        -- delivery ledger, with no net cash transfer, revenue or achievement.
        if not D.reserve(buyer,id,deliveryToken) then return false,"Collect your previous purchase first." end
        line.Stock-=1
        ctx:state(p)
    elseif not m.Owner then
        if deliveryToken then
            if not D.reserve(buyer,id,deliveryToken) then return false,"Collect your previous purchase first." end
        else buyer.Inventory[id]=(buyer.Inventory[id] or 0)+1 end
        buyer.Money-=price line.Stock-=1
        A.add(buyer,r.Type=="Claw" and "ClawWin" or "VendingPurchase",1)
        ctx:state(p)
    else
        if not self:peerEnabled(p) or not self:peerEnabled(m.Owner) then return false,"Player machine checkout awaits persistent transfer validation." end
        -- A durable trade freezes both accounts. Don't interrupt realtime
        -- orders or panel minigames. NPC sales are single-profile and continue.
        if self:peerBusy(p,m) then
            return false,"One participant is busy with a shift or panel. Try again shortly."
        end
        if seller.Money+price>c.MaxMoney then return false,"Seller wallet full." end
        local a,b=ctx.profiles:clean(buyer),ctx.profiles:clean(seller)
        local saved=b.Machines[m.Id] and b.Machines[m.Id].Listings[id]
        if not saved or saved.Stock<1 or saved.Price~=price then return false,"Machine snapshot changed." end
        if deliveryToken then
            if not D.reserve(a,id,deliveryToken) then return false,"Collect your previous purchase first." end
        else a.Inventory[id]=(a.Inventory[id] or 0)+1 end
        a.Money-=price
        A.add(a,r.Type=="Claw" and "ClawWin" or "VendingPurchase",1)
        saved.Stock-=1 b.Money+=price D.stats(c,b.Machines[m.Id],price)
        m.Busy=true
        local ok,msg=ctx.profiles:transaction(p,m.Owner,a,b,"Machine")
        m.Busy=false
        ctx:state(p) ctx:state(m.Owner)
        if not ok then return false,msg or "Transfer unavailable." end
        Feel.receipt(ctx,m.Owner,"Machine sale: +$"..price)
    end
    if not selfVend and ctx.attendance then ctx.attendance:touch(p) end
    if selfVend then return true,"Your own stock. Collect from the tray (no net charge)." end
    if m.Site.Current==m then
        local visualOK,err=pcall(self.saleVisual,self,m,id)
        if not visualOK then U.warn("Machine sale display: "..tostring(err)) end
    end
    return true,(deliveryToken and "Paid $"..price..". Collect from the tray." or "Received "..c.Items[id].Name.." for $"..price..".")
end
function Machines:saleVisual(m,id)
    local part=m.Site.Part
    if part.Parent then
        m.SaleSerial=(m.SaleSerial or 0)+1
        part:SetAttribute("WCE_LastSoldItem",id)
        part:SetAttribute("WCE_SaleSerial",m.SaleSerial)
    end
    local r=self:record(m)
    if r and r.Type=="Vending" and not m.Native then pcall(Mechanic.dispense,m,Mechanic.source(self.ctx.config.Items[id],id)) end
    self:visual(m.Site)
end
-- Original mechanical vending checkout, separate from buyer GUI and the
-- generic claw transaction. Price comes from a server-owned keypad quote.
function Machines:bindNative(m)
    Native.bind(m,self,function(p,machine,code,id,price,button)
        self:beginNative(p,machine,code,id,price,button)
    end)
end
function Machines:claimNative(p,expected,automatic)
    local data=self.ctx.profiles:get(p)
    local id=data and D.claim(self.ctx.config,data,expected)
    if not id then return false end
    self.ctx:state(p)
    if not automatic and self.ctx.gear then self.ctx.gear:take(p,id) end
    if p.Parent==Players then
        local name=self.ctx.config.Items[id].Name
        Feel.receipt(self.ctx,p,(automatic and "Purchase saved: " or "Collected: ")..name)
    end
    return true
end
function Machines:finishNative(a,automatic)
    local m,p=a.Machine,a.Player
    if self.vends[p]~=a then return end
    self.vends[p]=nil
    if a.Touch then a.Touch:Disconnect() a.Touch=nil end
    if a.PickTouch then a.PickTouch:Disconnect() end
    if a.Prompt then a.Prompt:Destroy() end
    if a.Art then a.Art:Destroy() end
    if m.Vend==a then
        m.Vend=nil
        if m.Site.Current==m and m.Art.Parent then
            Native.reset(m,a.Code)
            local ok,err=pcall(self.visual,self,m.Site)
            if not ok then U.warn("Native vending display reset: "..tostring(err)) end
        end
    end
    -- If closing/frozen or full, the pending record remains saved and the
    -- scheduler retries later. Never discard an item already paid for.
    self:claimNative(p,a.Token,automatic)
end
function Machines:beginNative(p,m,code,id,price,button)
    local n=m.Native
    local d=self.ctx.profiles:get(p)
    local units=n and n.Units[code]
    if not n or m.Site.Current~=m or m.Vend or self.vends[p] or not d or d.PendingVending
        or n.Slots[code]~=id or not units or not units[1] or not units[1].Art.Parent
        or not U.canInteract(p,button,12) or not self:available(m,id,price) then
        self.ctx:notice(p,"Machine, stock or account unavailable. Try again.") return
    end
    local a={Token=token(),Code=code,Player=p,Machine=m,Character=p.Character,Phase="Checkout",Expires=now()+12}
    self.vends[p]=a m.Vend=a
    n.Text.Text="Checking..."
    local executed,paid,msg=pcall(self.pay,self,p,m,id,price,a.Token)
    if not executed then U.warn("Native vending checkout: "..tostring(paid)) end
    if self.vends[p]~=a then return end -- player or cabinet left during settlement
    if not executed or not paid then
        self:finishNative(a,true)
        if m.Art.Parent then n.Text.Text="Not available" end
        self.ctx:notice(p,executed and msg or "Checkout interrupted. Purchase recovery is automatic.")
        return
    end
    a.Phase="Dispensing" a.Expires=now()+12
    self.ctx:notice(p,msg)
    local function alive()
        return self.vends[p]==a and m.Vend==a and m.Site.Current==m and m.Art.Parent~=nil
            and p.Character==a.Character and now()<a.Expires
    end
    local function landed(root)
        if not alive() then return end
        a.Phase="Collect" a.Expires=now()+30
        local function collect(player)
            if player~=p or not alive() or not U.canInteract(p,n.Delivery,10) then return end
            if self:claimNative(p,a.Token,false) then self:finishNative(a,false) end
        end
        -- Actual collection tray, no purchase screen. Click the physical
        -- package, touch it, or use the tray's native cross-device prompt.
        root:SetAttribute("WCE_NativeVendingKey",true)
        local detector=Instance.new("ClickDetector") detector.MaxActivationDistance=10 detector.Parent=root
        detector.MouseClick:Connect(collect)
        a.PickTouch=root.Touched:Connect(function(hit)
            if p.Character and hit:IsDescendantOf(p.Character) then collect(p) end
        end)
        a.Prompt=U.prompt(n.Delivery,"Collect purchase",self.ctx.config.Items[id].Name,collect,9)
        a.Prompt:SetAttribute("WCE_PromptOwner",p.UserId)
        Tags:AddTag(a.Prompt,"WCE_OwnedVendingPrompt")
    end
    task.spawn(function()
        local ok,reached=pcall(Native.vend,m,code,a,alive,landed)
        if not ok then U.warn("Native vending mechanism: "..tostring(reached)) end
        if self.vends[p]==a and (not ok or not reached) then self:finishNative(a,true) end
    end)
end
function Machines:restockPlan(m,r,d)
    local visible={}
    for _,id in pairs(m.Native.Slots) do visible[id]=true end
    local existing=D.count(r.Listings)>0
    return D.restockPlan(self.ctx.config,r,d,Native.Items,function(id)
        return (not existing or visible[id]) and self:productReady(m,id) and self.ctx.permits:canSell(d,id)
    end)
end
function Machines:restockAll(p,m,quote)
    local r,d=self:record(m)
    if not r or m.Owner~=p or not m.Native or m.Busy or m.Vend or m.Site.Current~=m then return false,"Machine unavailable." end
    local plan=self:restockPlan(m,r,d)
    if plan.Quantity==0 then return false,"Full or no eligible restock supply." end
    if quote~=plan.Signature then return false,"Stock or supply changed. Review the updated restock quote." end
    if d.Money<plan.Cost then return false,"Not enough cash for a full restock." end
    -- All validation precedes any mutation. No yielding or partial debit.
    for _,row in ipairs(plan.Lines) do
        local line=r.Listings[row.Id]
        if not line then line={Stock=0,Price=row.Price} r.Listings[row.Id]=line end
        line.Stock+=row.Quantity
        if row.UnitCost==0 then
            d.Inventory[row.Id]-=row.Quantity
            if d.Inventory[row.Id]==0 then d.Inventory[row.Id]=nil end
        end
    end
    d.Money-=plan.Cost
    self.ctx:state(p) self:visual(m.Site)
    return true,"Restocked "..plan.Quantity.." items"..(plan.Cost>0 and (" • $"..plan.Cost) or "").."."
end
function Machines:stock(p,m,id,n,mode)
    local ctx,c=self.ctx,self.ctx.config
    local r,d=self:record(m)
    if not r or m.Owner~=p or not U.str(id) or not U.integer(n,1,self.cfg.MaxStock) then return false,"Invalid stock request." end
    local line=r.Listings[id]
    if mode=="Withdraw" then
        if not line or line.Stock<n or (d.Inventory[id] or 0)+n>c.MaxItemCount then return false,"Insufficient stock or inventory space." end
        line.Stock-=n d.Inventory[id]=(d.Inventory[id] or 0)+n
    else
        local product=D.product(c,r,id)
        if not product or not self:productReady(m,id) or not ctx.permits:canSell(d,id) or not D.room(c,r,id,n) then return false,"Capacity, permit or product unavailable." end
        if mode=="Wholesale" then
            if not U.integer(product.Wholesale,1,self.cfg.MaxPrice) or d.Money<product.Wholesale*n then return false,"Wholesale supply or cash unavailable." end
            d.Money-=product.Wholesale*n
        elseif mode=="Inventory" then
            if (d.Inventory[id] or 0)<n then return false,"Not enough in inventory." end
            d.Inventory[id]-=n if d.Inventory[id]==0 then d.Inventory[id]=nil end
        else return false,"Invalid supply." end
        if not line then line={Stock=0,Price=product.Suggested} r.Listings[id]=line end
        line.Stock+=n
    end
    ctx:state(p) self:visual(m.Site)
    return true,"Stock updated."
end
function Machines:clawStatus(a)
    local m=a.Machine
    local d=self.ctx.profiles:get(a.Player)
    local u=Mechanic.nearest(m.DisplayUnits,Mechanic.aim(m.Rig,a.X,a.Z))
    local r,l
    if u then
        local rec=self:record(m)
        if rec and rec.Listings[u.Id] then r,l=self:available(m,u.Id,rec.Listings[u.Id].Price) end
    end
    a.Status=l and (self.ctx.config.Items[u.Id].Name.." • $"..l.Price..(d and d.Money<l.Price and " (not enough cash)" or "")) or "Move over a prize"
    self.ctx:send(a.Player,"ClawStatus",{Attempt=a.Id,Text=a.Status})
end
function Machines:startClaw(p,m)
    if self.ctx.conventionEvents and self.ctx.conventionEvents:busy(p) then return false,"Finish or leave the event first." end
    if (self.ctx.jobs and self.ctx.jobs.shifts[p]) or (self.ctx.panels and self.ctx.panels.hosts[p]) or self:peerBusy(p,m) then
        return false,"Finish your shift or panel first."
    end
    local r=self:record(m)
    local d=self.ctx.profiles:get(p)
    if not r or r.Type~="Claw" or not m.Rig or m.Owner==p or m.Attempt or self.attempts[p] or not d
        or now()<(self.clawAt[p] or 0) or D.count(self.attempts)>=self.cfg.MaxActiveClaws
        or (m.Owner and (not self:peerEnabled(p) or not self:peerEnabled(m.Owner))) then return false,"Claw unavailable or cooling down." end
    if not m.DisplayUnits or #m.DisplayUnits==0 then return false,"No physical prizes available." end
    local canPlay=false
    for _,u in ipairs(m.DisplayUnits) do
        local l=r.Listings[u.Id]
        if l and self:available(m,u.Id,l.Price) and d.Money>=l.Price and (d.Inventory[u.Id] or 0)<self.ctx.config.MaxItemCount then canPlay=true break end
    end
    if not canPlay then return false,"No affordable prize or inventory space." end
    local a={Id=token(),Player=p,Machine=m,Character=p.Character,Phase="Aim",X=0,Z=0,
        Expires=now()+self.cfg.ClawAimSeconds,LastMove=0}
    self.attempts[p]=a m.Attempt=a
    self:clawStatus(a)
    local function alive()
        return self.attempts[p]==a and m.Attempt==a and m.Site.Current==m and m.Art.Parent~=nil
            and a.Character==p.Character and now()<a.Expires and self.ctx.profiles:get(p)~=nil
    end
    local function choose(u)
        local buyer=self.ctx.profiles:get(p)
        local rec=self:record(m)
        local line=u and rec and rec.Listings[u.Id]
        if not line or not buyer or not self:available(m,u.Id,line.Price) or buyer.Money<line.Price
            or (buyer.Inventory[u.Id] or 0)>=self.ctx.config.MaxItemCount then return nil end
        a.Price=line.Price
        return u
    end
    local function finish(u)
        if not alive() or not U.canInteract(p,m.Site.Part,self.ctx.config.InteractionDistance+2) then return end
        a.Phase="Checkout"
        local ok,msg
        if u then ok,msg=self:pay(p,m,u.Id,a.Price) else ok,msg=false,"Missed! No money charged." end
        self:cancel(p)
        if ok then Feel.receipt(self.ctx,p,msg) else self.ctx:notice(p,msg) end
        local session=self.sessions[p]
        if session and session.Site==m.Site then self:show(p,m.Site,false,session) end
    end
    task.spawn(function()
        local ok,err=pcall(Mechanic.run,a,alive,choose,finish)
        if not ok then U.warn("Claw runtime: "..tostring(err)) end
        if self.attempts[p]==a then
            self:cancel(p)
            self.ctx:notice(p,"Claw stopped. Review the updated stock.")
            local session=self.sessions[p]
            if session and session.Site==m.Site then self:show(p,m.Site,false,session) end
        end
    end)
    return true,"Move the claw over a prize. Misses are free."
end
function Machines:moveClaw(p,m,req)
    local a=self.attempts[p]
    if not a or a.Machine~=m or a.Id~=req.Attempt or a.Phase~="Aim" or now()-a.LastMove<.19
        or not U.integer(req.X,-1,1) or not U.integer(req.Z,-1,1) or math.abs(req.X)+math.abs(req.Z)~=1 then return end
    a.LastMove=now()
    a.X,a.Z=Mechanic.nudge(a.X,a.Z,req.X,req.Z,m.Rig.Bay.Size)
    self:clawStatus(a)
end
function Machines:dropClaw(p,m,req)
    local a=self.attempts[p]
    if not a or a.Machine~=m or a.Id~=req.Attempt or a.Phase~="Aim" then return false,"Attempt changed." end
    a.Phase="Grab" a.Status="Grabbing and delivering…" a.Expires=now()+7
    return true
end
function Machines:act(p,req)
    if type(req)~="table" or not U.str(req.Action) then return end
    local s=self.sessions[p]
    if not s or s.Token~=req.Session then return end
    if req.Action=="Close" then local a=self.attempts[p] if not a or a.Phase~="Checkout" then self:cancel(p) end self.sessions[p]=nil return end
    if s.Used then return end
    if s.Expires<now() or s.Character~=p.Character or not U.canInteract(p,s.Site.Part,self.ctx.config.InteractionDistance+2) then
        self:cancel(p) self.sessions[p]=nil self.ctx:notice(p,"Return to the machine first.") return
    end
    if req.Action=="MoveClaw" then
        if s.Generation==s.Site.Generation and s.Site.Current then self:moveClaw(p,s.Site.Current,req) end
        return
    end
    s.Used=true -- one mutation per issued session token, including failed requests.
    local site,m,action=s.Site,s.Site.Current,req.Action
    local function done(ok,msg)
        if msg then
            if ok and (action=="Purchase" or action=="BuyMachine" or action=="StockWholesale" or action=="RestockAll") then
                Feel.receipt(self.ctx,p,msg)
            else self.ctx:notice(p,msg) end
        end
        self:show(p,site,false,s)
    end
    if s.Generation~=site.Generation then done(false,"Machine changed. Review the refreshed menu.") return end
    local d=self.ctx.profiles:get(p)
    if not d then return end
    if action=="Refresh" then done(true) return end
    if not m then
        if action=="BuyMachine" then done(self:deploy(p,s,req.Kind,nil,req.Price))
        elseif action=="Deploy" then done(self:deploy(p,s,nil,req.Id,nil))
        else done(false,"Install a machine first.") end
        return
    end
    local r=self:record(m)
    if not r or m.Busy then done(false,"Machine is temporarily unavailable.") return end
    if action=="Purchase" and r.Type=="Vending" and not m.Attempt then
        done(false,"Use the physical keypad to buy.")
        return
    end
    if action=="StartClaw" then done(self:startClaw(p,m)) return end
    if action=="DropClaw" then done(self:dropClaw(p,m,req)) return end
    if action=="CancelClaw" then
        local a=self.attempts[p]
        if a and a.Machine==m and a.Phase~="Checkout" then self:cancel(p) done(true,"Attempt cancelled. No fee.") else done(false,"No cancellable attempt.") end
        return
    end
    if m.Owner~=p or m.Attempt or m.Vend then done(false,"Owner controls are unavailable during a customer attempt.") return end
    if action=="Pack" then self:pack(m) done(true,"Machine stored with all stock and earnings history.") return end
    if action=="RestockAll" then done(self:restockAll(p,m,s.RestockQuote)) return end
    if action=="StockInventory" or action=="StockWholesale" or action=="Withdraw" then
        done(self:stock(p,m,req.Id,req.Quantity,action=="StockInventory" and "Inventory" or action=="StockWholesale" and "Wholesale" or "Withdraw")) return
    end
    if action=="Price" then
        local line=U.str(req.Id) and r.Listings[req.Id]
        if not line or not D.product(self.ctx.config,r,req.Id) or not U.integer(req.Price,1,self.cfg.MaxPrice) then done(false,"Invalid price.") return end
        line.Price=req.Price
    elseif action=="Remove" then
        local line=U.str(req.Id) and r.Listings[req.Id]
        if not line or line.Stock~=0 then done(false,"Withdraw stock before removing a listing.") return end
        r.Listings[req.Id]=nil
    elseif action=="Palette" and U.str(req.Value) and self.cfg.Palettes[req.Value] then
        r.Palette=req.Value r.CustomMain=nil r.CustomAccent=nil
    elseif action=="CustomColors" then
        local main,accent=D.hex(req.Main),D.hex(req.Accent)
        if not main or not accent then done(false,"Enter two six-digit hex colors.") return end
        r.CustomMain=main r.CustomAccent=accent
    elseif action=="Logo" and U.str(req.Value) and self.cfg.Logos[req.Value] then r.Logo=req.Value
    elseif action=="Brand" and U.str(req.Value) and self.cfg.Brands[req.Value] then
        r.Brand=req.Value r.BrandText="" m.FilteredBrand=nil m.BrandEpoch+=1
    elseif action=="CustomBrand" then
        local raw=req.Value
        if not D.text(raw,self.cfg.BrandMaxBytes) or raw:match("^%s*$") or now()<(self.brandAt[p] or 0) then
            done(false,"Use a short valid name and wait before renaming again.") return
        end
        self.brandAt[p]=now()+self.cfg.BrandCooldown
        local filtered=self:filter(p,raw) -- yields; never broadcast unfiltered text
        local fresh=self:record(m)
        if not filtered then done(false,"Name filtering unavailable. Use a preset brand.") return end
        if self.sessions[p]~=s or site.Current~=m or not fresh or m.Busy or m.Attempt or m.Vend or s.Expires<now() or s.Character~=p.Character
            or not U.canInteract(p,site.Part,self.ctx.config.InteractionDistance+2) then done(false,"Machine or account changed.") return end
        fresh.BrandText=raw m.FilteredBrand=filtered m.BrandEpoch+=1
    else done(false,"Unknown machine action.") return end
    self:visual(site) done(true,"Machine updated.")
end
function Machines:npcOptions(m,rNPC)
    local r,d=self:record(m)
    local options={}
    if not r or not m.Owner or m.Busy or m.Attempt or m.Vend or m.Site.Current~=m or not m.Site.Part:IsDescendantOf(workspace)
        or now()<m.NextNPC then return options end
    if m.Native and (not rNPC or m.Native.Input or (m.NPCVisitor and m.NPCVisitor~=rNPC)) then return options end
    for id,line in pairs(r.Listings) do
        local product=D.product(self.ctx.config,r,id)
        if product and self:productReady(m,id) and line.Stock>0 and U.integer(line.Price,1,self.cfg.MaxPrice) and line.Price<=product.Demand and d.Money+line.Price<=self.ctx.config.MaxMoney
            and self.ctx.permits:canSell(d,id) and (not rNPC or self.ctx.npcs:machineAfford(rNPC,id,line.Price))
            and (not m.Native or Native.stockedCode(m,id)) then
            table.insert(options,id)
        end
    end
    return options
end
-- Only an actual nearby attendee may buy native vending stock. Reuse
-- the original mechanism, and settle only once the physical package lands.
function Machines:npcAlive(a)
    local m,r=a.Machine,a.NPC
    return m.Vend==a and m.NPCVisitor==r and r.Machine==m and m.Site.Current==m
        and m.Art.Parent~=nil and m.Site.Part:IsDescendantOf(workspace) and now()<a.Expires
        and not r.Panel and not r.Rage and not r.ChaosPanel and not r.PanelDimension and not r.ConventionParticipant
        and self.ctx.npcs:alive(r) and not U.isDown(r.Model)
        and (r.Root.Position-Native.approach(m)).Magnitude<=5
end
function Machines:finishNPCVend(a,sold)
    local m=a.Machine
    if m.Vend~=a then return end
    -- Invalidate the attempt before deleting the physical product/callbacks.
    m.Vend=nil m.NPCVisitor=nil m.NPCVisitUntil=nil
    m.NextNPC=now()+(sold and self.rng:NextNumber(self.cfg.NPCMinSeconds,self.cfg.NPCMaxSeconds) or 10)
    if a.Touch then a.Touch:Disconnect() a.Touch=nil end
    if a.Art then a.Art:Destroy() a.Art=nil end
    if m.Site.Current==m and m.Art.Parent then
        Native.reset(m,a.Code)
        local ok,err=pcall(function()
            if sold then self:saleVisual(m,a.Id) else self:visual(m.Site) end
        end)
        if not ok then U.warn("NPC vending display reset: "..tostring(err)) end
    end
end
function Machines:releaseNPC(m,r)
    if m.NPCVisitor~=r then return end
    if m.Vend and m.Vend.NPC==r then self:finishNPCVend(m.Vend,false)
    else
        m.NPCVisitor=nil m.NPCVisitUntil=nil
        m.NextNPC=math.max(m.NextNPC or 0,now()+10)
    end
end
function Machines:settleNPCVend(a)
    if not self:npcAlive(a) or not a.Delivered then return false end
    local m,rNPC,id,price=a.Machine,a.NPC,a.Id,a.Price
    local r,line,d=self:available(m,id,price)
    local product=r and D.product(self.ctx.config,r,id)
    if not product or price>product.Demand or d.Money+price>self.ctx.config.MaxMoney
        or not self.ctx.npcs:machineAfford(rNPC,id,price) then return false end
    -- The real attendee receives/uses the actual item before seller credit.
    if not self.ctx.npcs:purchase(rNPC,id,price) then return false end
    line.Stock-=1 d.Money+=price D.stats(self.ctx.config,r,price)
    self:finishNPCVend(a,true)
    if rNPC.Machine==m then self.ctx.npcs:releaseShop(rNPC,false) end
    self.ctx:state(m.Owner)
    Feel.receipt(self.ctx,m.Owner,"Machine sale: "..self.ctx.config.Items[id].Name.." +$"..price)
    return true
end
function Machines:npcBuy(m,rNPC)
    local opts=self:npcOptions(m,rNPC)
    local r,d=self:record(m)
    if not r or #opts==0 then return false end
    local id=opts[self.rng:NextInteger(1,#opts)]
    local line=r.Listings[id]
    local price=line.Price
    if m.Native then
        if not rNPC or m.NPCVisitor~=rNPC or rNPC.Machine~=m then return false end
        local code=Native.stockedCode(m,id)
        if not code or not self:npcArrived(m,rNPC) then return false end
        local a={Machine=m,NPC=rNPC,Code=code,Id=id,Price=price,Expires=now()+14}
        m.Vend=a
        task.spawn(function()
            local function alive() return self:npcAlive(a) end
            local ok,err=pcall(function()
                if not alive() then return end
                Native.selectNPC(m,code,price)
                task.wait(.55)
                if not alive() then return end
                local reached=Native.vend(m,code,a,alive,function() a.Delivered=true end)
                if reached then self:settleNPCVend(a) end
            end)
            if not ok then U.warn("NPC vending checkout: "..tostring(err)) end
            if m.Vend==a then self:finishNPCVend(a,false) end
        end)
        return true,"Dispensing"
    end
    -- Preserve the existing claw/passive economy.
    if rNPC and not self.ctx.npcs:purchase(rNPC,id,price) then return false end
    line.Stock-=1 d.Money+=price D.stats(self.ctx.config,r,price)
    m.NextNPC=now()+self.rng:NextNumber(self.cfg.NPCMinSeconds,self.cfg.NPCMaxSeconds)
    self:saleVisual(m,id) self.ctx:state(m.Owner)
    Feel.receipt(self.ctx,m.Owner,"Machine sale: "..self.ctx.config.Items[id].Name.." +$"..price)
    return true
end
function Machines:findFor(rNPC,nativeOnly)
    local best,dist=nil,self.cfg.NPCShopRadius
    local visits=0
    for _,site in ipairs(self.sites) do
        if site.Current and site.Current.NPCVisitor then visits+=1 end
    end
    for _,site in ipairs(self.sites) do
        local m=site.Current
        if m and m.Owner and site.Part:IsDescendantOf(workspace)
            and ((m.Native and not m.NPCVisitor and visits<(self.cfg.MaxNPCVendingVisits or 2))
                or (not m.Native and not nativeOnly and self.cfg.NPCMode=="Walking")) then
            local goal=m.Native and Native.approach(m) or site.Part.Position
            local distance=(rNPC.Root.Position-goal).Magnitude
            if distance<dist and self.ctx.npcs.nav:allows(rNPC,goal) and #self:npcOptions(m,rNPC)>0 then best,dist=m,distance end
        end
    end
    if best and best.Native then
        best.NPCVisitor=rNPC best.NPCVisitUntil=now()+35
    end
    return best
end
function Machines:npcGoal(m)
    return m.Native and Native.approach(m) or m.Site.Part.Position
end
function Machines:npcArrived(m,r)
    local p,g=r.Root.Position,self:npcGoal(m)
    local flat=Vector3.new(g.X,p.Y,g.Z)
    if m.Native then
        return (p-flat).Magnitude<=2.2 and math.abs(p.Y-g.Y)<=3.8
            and U.isClear(p,flat,{r.Model,m.Site.Part})
    end
    return (p-g).Magnitude<=8 and U.isClear(p,g,{r.Model,m.Site.Part})
end
function Machines:tick()
    local t=now()
    for p,a in pairs(self.vends) do
        if a.Phase~="Checkout" and (t>=a.Expires or not a.Machine.Art.Parent or a.Machine.Site.Current~=a.Machine or p.Character~=a.Character) then
            self:finishNative(a,true)
        end
    end
    for _,p in ipairs(Players:GetPlayers()) do
        if not self.vends[p] then
            local d=self.ctx.profiles:get(p)
            if d and d.PendingVending then self:claimNative(p,d.PendingVending.Token,true) end
        end
    end
    for p,a in pairs(self.attempts) do
        if a.Phase~="Checkout" and (t>a.Expires or p.Character~=a.Character or not self.ctx.profiles:get(p)
            or a.Machine.Site.Current~=a.Machine or not U.canInteract(p,a.Machine.Site.Part,self.ctx.config.InteractionDistance+2)) then
            self:cancel(p)
            local session=self.sessions[p]
            if session and session.Site==a.Machine.Site and not session.Used then
                self.ctx:notice(p,"Claw attempt ended. No fee.") self:show(p,session.Site,false,session)
            end
        end
    end
    for p,s in pairs(self.sessions) do if t>s.Expires then self.sessions[p]=nil local a=self.attempts[p] if not a or a.Phase~="Checkout" then self:cancel(p) end end end
    for _,site in ipairs(self.sites) do
        local m=site.Current
        if m and not site.Part:IsDescendantOf(workspace) then
            if m.Owner then self:pack(m) else if m.Attempt then self:cancel(m.Attempt.Player) end site.Current=nil site.Generation+=1 end
        elseif m then
            if m.Vend and m.Vend.NPC and not self:npcAlive(m.Vend) then self:finishNPCVend(m.Vend,false) end
            if m.NPCVisitor and not m.Vend and (t>=(m.NPCVisitUntil or 0) or m.NPCVisitor.Machine~=m
                or not self.ctx.npcs:alive(m.NPCVisitor)) then self:releaseNPC(m,m.NPCVisitor) end
            if m.Native and not m.Vend then
                local r=self:record(m)
                local input=m.Native.Input
                if input and (t>=input.Expires or not input.Player.Parent or not U.near(input.Player,site.Part,15)) then
                    m.Native.Input=nil if r then Native.idle(m,self:brand(m,r)) end
                end
            end
            if site.Public and not m.Attempt and not m.Vend and t>=m.RefillAt then
                m.RefillAt=t+self.cfg.PublicRefillSeconds
                for id,n in pairs(site.Original) do m.Record.Listings[id].Stock=n end
                self:visual(site)
            elseif m.Owner and not m.Native and self.cfg.NPCMode=="Simulated" and t>=m.NextNPC then
                if self.rng:NextNumber()<self.cfg.NPCProbability then self:npcBuy(m,nil) end
                -- No catch-up, even when out of stock, busy, or temporarily unavailable.
                if t>=m.NextNPC then m.NextNPC=t+self.rng:NextNumber(self.cfg.NPCMinSeconds,self.cfg.NPCMaxSeconds) end
            end
        end
    end
end
function Machines:remove(p)
    if self.vends[p] then self:finishNative(self.vends[p],true) end
    self:cancel(p) self.sessions[p]=nil self.clawAt[p]=nil self.brandAt[p]=nil
    local active=self.active[p]
    if active then
        for _,m in pairs(active) do self:pack(m) end
        self.active[p]=nil
    end
end
return Machines
-- Worst Convention Ever v1.1.43