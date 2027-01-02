-- Worst Convention Ever | owned and public vending & claw machines | v0.10.0
local HttpService=game:GetService("HttpService")
local ReplicatedStorage=game:GetService("ReplicatedStorage")
local ServerStorage=game:GetService("ServerStorage")
local TextService=game:GetService("TextService")
local U=require(script.Parent.Util)
local D=require(script.Parent.MachineData)
local A=require(script.Parent.AchievementData)
local Feel=require(script.Parent.TransactionFeel)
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
local function sanitize(model,limit,display)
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
        if o:IsA("LuaSourceContainer") or o:IsA("ProximityPrompt") then o:Destroy() else clean(o) end
    end
    clean(model)
    return true
end
function Machines.new(ctx)
    local self=setmetatable({ctx=ctx,cfg=ctx.config.Machines,sites={},active={},sessions={},attempts={},clawAt={},brandAt={},rng=Random.new()},Machines)
    for _,model in ipairs(U.children(ctx.map.Machines)) do
        local part=U.part(model,"Interaction")
        local preset=self.cfg.Presets[model:GetAttribute("Preset")]
        if model:IsA("Model") and part and preset and self.cfg.Types[preset.Type] and #self.sites<self.cfg.MaxSites then
            local site={Part=part,Name=model.Name,Public=true,Allowed=preset.Type,Generation=1,Preset=preset}
            local record=D.make(ctx.config,preset.Type)
            record.Brand=self.cfg.Brands[preset.Brand] and preset.Brand or record.Brand
            record.Palette=self.cfg.Palettes[preset.Palette] and preset.Palette or record.Palette
            record.Logo=self.cfg.Logos[preset.Logo] and preset.Logo or "none"
            for _,key in ipairs(sorted(preset.Stock or {})) do
                local offer=preset.Stock[key]
                if D.product(ctx.config,record,key) and (not ctx.assetReady or ctx.assetReady(ctx.config.Items[key])) and type(offer)=="table" and U.integer(offer.Price,1,self.cfg.MaxPrice)
                    and D.room(ctx.config,record,key,offer.Stock) then
                    record.Listings[key]={Price=offer.Price,Stock=offer.Stock}
                end
            end
            site.Current={Site=site,Token=token(),Art=model,Record=record,RefillAt=now()+self.cfg.PublicRefillSeconds,BrandEpoch=0}
            site.Original={}
            for id,v in pairs(record.Listings) do site.Original[id]=v.Stock end
            self:addSite(site)
        else U.warn("Public machine needs Model, Interaction Part, valid Preset and available site capacity: "..model.Name) end
    end
    for _,model in ipairs(U.children(ctx.map.MachineSpots)) do
        local part,mount=U.part(model,"Interaction"),U.part(model,"Mount")
        local allowed=model:GetAttribute("MachineType") or "Any"
        if model:IsA("Model") and part and mount and (allowed=="Any" or self.cfg.Types[allowed]) and #self.sites<self.cfg.MaxSites then
            self:addSite({Part=part,Mount=mount,Name=model.Name,Allowed=allowed,Generation=1})
        else U.warn("Machine spot needs Model, Mount and Interaction Parts and valid MachineType: "..model.Name) end
    end
    task.spawn(function()
        while true do task.wait(0.5) self:tick() end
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
function Machines:build(site,kind)
    local assets=ServerStorage:FindFirstChild("WCEAssets")
    local templates=assets and assets:FindFirstChild("Machines")
    local template=templates and templates:FindFirstChild(self.cfg.Types[kind].Template)
    if not template then return self:placeholder(kind,site.Mount) end
    if not template:IsA("Model") then return nil end
    local model=template:Clone()
    if not model or not sanitize(model,256,false) then if model then model:Destroy() end return nil end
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
    part:SetAttribute("WCE_ClawAxis",m and m.Attempt and m.Attempt.Axis or nil)
    part:SetAttribute("WCE_ClawStart",m and m.Attempt and m.Attempt.Start or nil)
    part:SetAttribute("WCE_ClawTarget",m and m.Attempt and m.Attempt.Target or nil)
    if not m then
        part:SetAttribute("WCE_LastSoldItem",nil)
        part:SetAttribute("WCE_SaleSerial",nil)
    end
    if site.Prompt then
        site.Prompt.ActionText=m and "Use / manage machine" or "Install a machine"
        site.Prompt.ObjectText=r and self:brand(m,r) or site.Name
    end
    if not m or not r or not m.Art or not m.Art.Parent then return end
    local art=m.Art
    local colors=self.cfg.Palettes[r.Palette]
    if colors or (r.CustomMain and r.CustomAccent) then
        for _,key in ipairs({"MainColor","AccentColor"}) do
            local folder=art:FindFirstChild(key)
            if folder then
                local custom=key=="MainColor" and r.CustomMain or r.CustomAccent
                local color=custom and hexColor(custom) or rgb(key=="MainColor" and colors.Main or colors.Accent)
                for _,o in ipairs(folder:GetDescendants()) do if o:IsA("BasePart") then o.Color=color end end
                if folder:IsA("BasePart") then folder.Color=color end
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
    if not m.Sign or not m.Sign.Parent then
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
    m.Sign.Text=self:brand(m,r).."\n"..(D.stock(r)>0 and tostring(D.stock(r)).." in stock" or "SOLD OUT")
    -- Only rebuild display models when the set of stocked product IDs changes.
    local keys={}
    for _,id in ipairs(sorted(r.Listings)) do
        if r.Listings[id].Stock>0 and D.product(self.ctx.config,r,id) then table.insert(keys,id) end
    end
    local signature=table.concat(keys,"|")
    if signature==m.DisplaySignature then return end
    m.DisplaySignature=signature
    local old=art:FindFirstChild("WCE_ProductDisplay") if old then old:Destroy() end
    local folder=Instance.new("Folder") folder.Name="WCE_ProductDisplay" folder.Parent=art
    local marks=art:FindFirstChild("DisplaySlots")
    local slots={}
    for _,o in ipairs(U.children(marks)) do if o:IsA("BasePart") then table.insert(slots,o) end end
    table.sort(slots,function(a,b) return a.Name<b.Name end)
    local assets=ReplicatedStorage.WCE:FindFirstChild("Assets")
    local products=assets and assets:FindFirstChild("MachineProducts")
    for i,mark in ipairs(slots) do
        local id=keys[i]
        local item=id and self.ctx.config.Items[id]
        local template=item and products and products:FindFirstChild(item.Template)
        if require(script.Parent.ExactAssets).productReady(item,template) then
            local clone=template:Clone()
            if clone and sanitize(clone,32,true) then clone:PivotTo(mark.CFrame) clone.Parent=folder
            elseif clone then clone:Destroy() end
        elseif item and not item.AssetId then
            local p=Instance.new("Part") p.Name=id p.Size=Vector3.new(0.65,0.9,0.65)
            p.Anchored=true p.CanCollide=false p.CanTouch=false p.CanQuery=false
            p.Color=Color3.fromRGB(249,184,64) p.CFrame=mark.CFrame p.Parent=folder
        end
    end
end
-- The public machine may have been registered before the Studio asset repair.
-- Add a missing preset only once, using the original validated preset stock.
function Machines:assetRecovered(id)
    for _,site in ipairs(self.sites) do
        local m=site.Current
        local r=self:record(m)
        local offer=site.Public and site.Preset and site.Preset.Stock and site.Preset.Stock[id]
        if r and offer and not r.Listings[id] and not site.Original[id]
            and D.product(self.ctx.config,r,id) and self.ctx.assetReady(self.ctx.config.Items[id])
            and U.integer(offer.Price,1,self.cfg.MaxPrice) and D.room(self.ctx.config,r,id,offer.Stock) then
            r.Listings[id]={Price=offer.Price,Stock=offer.Stock}
            site.Original[id]=offer.Stock
        end
        if m then m.DisplaySignature=nil self:visual(site) end
    end
end
function Machines:cancel(p)
    local a=self.attempts[p]
    if not a then return end
    self.attempts[p]=nil
    if a.Machine.Attempt==a then a.Machine.Attempt=nil self:visual(a.Machine.Site) end
    self.clawAt[p]=now()+self.cfg.ClawCooldown
end
function Machines:open(p,site)
    if not self.ctx.profiles:get(p) or not U.canInteract(p,site.Part,self.ctx.config.InteractionDistance+2) then return end
    local a=self.attempts[p]
    if a and a.Machine.Site~=site then self:cancel(p) end
    self:show(p,site,true)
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
    local r,owner=self:record(m)
    local session={Site=site,Token=token(),Generation=site.Generation,Expires=now()+self.cfg.SessionSeconds,Character=p.Character}
    self.sessions[p]=session
    local data={Kind="Machine",Session=session.Token,Previous=old and old.Token,Name=site.Name,Vacant=m==nil,
        Owns=m and m.Owner==p or false,Available=r~=nil,PeerEnabled=self.ctx.trades:enabled(p),Listings={},Catalog={},Stored={},Types={}}
    if m==nil then
        local active=self.active[p] or {}
        for _,id in ipairs(sorted(d.Machines)) do
            local record=d.Machines[id]
            if not active[id] and compatible(site,record.Type) then
                table.insert(data.Stored,{Id=id,Type=record.Type,Name=self.cfg.Brands[record.Brand],Stock=D.stock(record)})
            end
        end
        for _,kind in ipairs(sorted(self.cfg.Types)) do
            if compatible(site,kind) then table.insert(data.Types,{Id=kind,Name=self.cfg.Types[kind].Name,Cost=self.cfg.Types[kind].Cost}) end
        end
        data.OwnedCount=D.count(d.Machines) data.MaxOwned=self.cfg.MaxOwned
    elseif r then
        data.Name=self:brand(m,r) data.Type=r.Type data.Owner=m.Owner and m.Owner.DisplayName or nil
        data.Brand=r.Brand data.Palette=r.Palette data.Logo=r.Logo data.CustomMain=r.CustomMain data.CustomAccent=r.CustomAccent data.Stock=D.stock(r) data.Capacity=self.cfg.Types[r.Type].Capacity
        if data.Owns then data.Revenue=r.Revenue data.Sold=r.Sold end
        data.Busy=m.Busy==true or m.Attempt~=nil
        data.PeerBusy=not data.Owns and self:peerBusy(p,m) or false
        for _,id in ipairs(sorted(r.Listings)) do
            local line=r.Listings[id]
            local item=self.ctx.config.Items[id]
            local canSell=D.product(self.ctx.config,r,id)~=nil and (not m.Owner or self.ctx.permits:canSell(owner,id))
            table.insert(data.Listings,{Id=id,Name=item and item.Name or id,Price=line.Price,Stock=line.Stock,Valid=canSell})
        end
        if data.Owns then
            for _,id in ipairs(sorted(self.cfg.Products)) do
                local product=D.product(self.ctx.config,r,id)
                if product then table.insert(data.Catalog,{Id=id,Name=self.ctx.config.Items[id].Name,
                    Wholesale=product.Wholesale,Suggested=product.Suggested,Demand=product.Demand,
                    Inventory=d.Inventory[id] or 0,Allowed=self.ctx.permits:canSell(d,id)}) end
            end
        end
        local a=self.attempts[p]
        if a and m.Attempt==a then
            data.Attempt={Id=a.Id,Item=self.ctx.config.Items[a.Product].Name,Price=a.Price,Axis=a.Axis,
                Start=a.Start,Target=a.Target,Period=self.cfg.ClawPeriod,Width=self.cfg.ClawWidth,Deadline=a.Start+self.cfg.ClawStageSeconds}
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
    if not id then
        id=token() r=D.make(c,kind)
        d.Money-=expected d.Machines[id]=r
    end
    local m={Site=site,Owner=p,Id=id,Token=token(),Art=art,BrandEpoch=0,NextNPC=now()+self.cfg.NPCMinSeconds}
    site.Current=m site.Generation+=1 active[id]=m
    art.Name="WCE_Machine_"..id art.Parent=ctx.runtime
    self:visual(site) self:restoreBrand(m)
    ctx:state(p)
    return true,"Installed! Restock and customize at this spot."
end
function Machines:pack(m)
    if not m or not m.Owner then return end
    local site=m.Site
    if site.Current~=m then return end
    if m.Attempt then self:cancel(m.Attempt.Player) end
    local active=self.active[m.Owner] if active then active[m.Id]=nil end
    site.Current=nil site.Generation+=1
    if m.SignGui then m.SignGui:Destroy() end
    if m.Art then m.Art:Destroy() end
    self:visual(site)
end
function Machines:available(m,id,price)
    local r,d=self:record(m)
    if not r or m.Site.Current~=m or m.Busy or not D.product(self.ctx.config,r,id) or self.ctx.assetReady and not self.ctx.assetReady(self.ctx.config.Items[id]) then return nil end
    local line=r.Listings[id]
    if not line or line.Stock<1 or line.Price~=price or not U.integer(price,1,self.cfg.MaxPrice) then return nil end
    if m.Owner and not self.ctx.permits:canSell(d,id) then return nil end
    return r,line,d
end
function Machines:pay(p,m,id,price)
    local ctx,c=self.ctx,self.ctx.config
    local r,line,seller=self:available(m,id,price)
    local buyer=ctx.profiles:get(p)
    if not r or p==m.Owner or not buyer or buyer.Money<price or (buyer.Inventory[id] or 0)>=c.MaxItemCount then
        return false,"Stock, cash, price or inventory changed."
    end
    if not m.Owner then
        buyer.Money-=price buyer.Inventory[id]=(buyer.Inventory[id] or 0)+1 line.Stock-=1
        A.add(buyer,r.Type=="Claw" and "ClawWin" or "VendingPurchase",1)
        ctx:state(p)
    else
        if not ctx.trades:enabled(p) or not ctx.trades:enabled(m.Owner) then return false,"Player machine checkout awaits persistent transfer validation." end
        -- A durable trade freezes both accounts. Don't interrupt realtime
        -- orders or panel minigames. NPC sales are single-profile and continue.
        if self:peerBusy(p,m) then
            return false,"One participant is busy with a shift or panel. Try again shortly."
        end
        if seller.Money+price>c.MaxMoney then return false,"Seller wallet full." end
        local a,b=ctx.profiles:clean(buyer),ctx.profiles:clean(seller)
        local saved=b.Machines[m.Id] and b.Machines[m.Id].Listings[id]
        if not saved or saved.Stock<1 or saved.Price~=price then return false,"Machine snapshot changed." end
        a.Money-=price a.Inventory[id]=(a.Inventory[id] or 0)+1
        A.add(a,r.Type=="Claw" and "ClawWin" or "VendingPurchase",1)
        saved.Stock-=1 b.Money+=price D.stats(c,b.Machines[m.Id],price)
        m.Busy=true
        local ok,msg=ctx.profiles:transaction(p,m.Owner,a,b)
        m.Busy=false
        ctx:state(p) ctx:state(m.Owner)
        if not ok then return false,msg or "Transfer unavailable." end
        Feel.receipt(ctx,m.Owner,"Machine sale: +$"..price)
    end
    if ctx.attendance then ctx.attendance:touch(p) end
    if m.Site.Current==m then self:saleVisual(m,id) end
    return true,"Received "..c.Items[id].Name.." for $"..price.."."
end
function Machines:saleVisual(m,id)
    local part=m.Site.Part
    if part.Parent then
        m.SaleSerial=(m.SaleSerial or 0)+1
        part:SetAttribute("WCE_LastSoldItem",id)
        part:SetAttribute("WCE_SaleSerial",m.SaleSerial)
    end
    self:visual(m.Site)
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
        if not product or not ctx.permits:canSell(d,id) or not D.room(c,r,id,n) then return false,"Capacity, permit or product unavailable." end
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
function Machines:startClaw(p,m,id,price)
    if self.ctx.conventionEvents and self.ctx.conventionEvents:busy(p) then return false,"Finish or leave the event first." end
    if (self.ctx.jobs and self.ctx.jobs.shifts[p]) or (self.ctx.panels and self.ctx.panels.hosts[p]) or self:peerBusy(p,m) then
        return false,"Finish your shift or panel first."
    end
    local r=self:available(m,id,price)
    local d=self.ctx.profiles:get(p)
    if not r or r.Type~="Claw" or m.Owner==p or m.Attempt or self.attempts[p] or not d or d.Money<price
        or (d.Inventory[id] or 0)>=self.ctx.config.MaxItemCount or now()<(self.clawAt[p] or 0)
        or (m.Owner and (not self.ctx.trades:enabled(p) or not self.ctx.trades:enabled(m.Owner))) then return false,"Claw unavailable, cooldown, or insufficient cash/space." end
    local a={Id=token(),Player=p,Machine=m,Product=id,Price=price,Character=p.Character,Axis=1,Start=now(),Target=self.rng:NextNumber(0.22,0.78)}
    self.attempts[p]=a m.Attempt=a self:visual(m.Site)
    return true,"Align the claw. You only pay if you win."
end
function Machines:lock(p,m,request)
    local a=self.attempts[p]
    if not a or a.Machine~=m or m.Attempt~=a or request.Attempt~=a.Id or request.Axis~=a.Axis
        or a.Character~=p.Character then return false,"Attempt changed." end
    local t=now()
    if t-a.Start<self.cfg.ClawMinSeconds then return false,"Wait for the claw to move." end
    if not D.hit(self.ctx.config,a,t) then self:cancel(p) return false,"Missed! No money charged." end
    if a.Axis==1 then a.Axis=2 a.Start=t a.Target=self.rng:NextNumber(0.22,0.78) self:visual(m.Site) return true,"Now align the depth." end
    -- Consume attempt before committing a prize; the machine is still busy
    -- during journal checkout, so restock and competing purchases cannot race it.
    self:cancel(p)
    return self:pay(p,m,a.Product,a.Price)
end
function Machines:act(p,req)
    if type(req)~="table" or not U.str(req.Action) then return end
    local s=self.sessions[p]
    if not s or s.Token~=req.Session then return end
    if req.Action=="Close" then self:cancel(p) self.sessions[p]=nil return end
    if s.Used then return end
    if s.Expires<now() or s.Character~=p.Character or not U.canInteract(p,s.Site.Part,self.ctx.config.InteractionDistance+2) then
        self:cancel(p) self.sessions[p]=nil self.ctx:notice(p,"Return to the machine first.") return
    end
    s.Used=true -- one mutation per issued session token, including failed requests.
    local site,m,action=s.Site,s.Site.Current,req.Action
    local function done(ok,msg)
        if msg then
            if ok and (action=="Purchase" or action=="BuyMachine" or action=="StockWholesale" or (action=="Lock" and req.Axis==2)) then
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
    if action=="Purchase" and r.Type=="Vending" and not m.Attempt then done(self:pay(p,m,req.Id,req.Price)) return end
    if action=="StartClaw" then done(self:startClaw(p,m,req.Id,req.Price)) return end
    if action=="Lock" then done(self:lock(p,m,req)) return end
    if action=="CancelClaw" then self:cancel(p) done(true,"Attempt cancelled. No fee.") return end
    if m.Owner~=p or m.Attempt then done(false,"Owner controls are unavailable during a customer attempt.") return end
    if action=="Pack" then self:pack(m) done(true,"Machine stored with all stock and earnings history.") return end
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
        if self.sessions[p]~=s or site.Current~=m or not fresh or m.Busy or m.Attempt or s.Expires<now() or s.Character~=p.Character
            or not U.canInteract(p,site.Part,self.ctx.config.InteractionDistance+2) then done(false,"Machine or account changed.") return end
        fresh.BrandText=raw m.FilteredBrand=filtered m.BrandEpoch+=1
    else done(false,"Unknown machine action.") return end
    self:visual(site) done(true,"Machine updated.")
end
function Machines:npcOptions(m,rNPC)
    local r,d=self:record(m)
    local options={}
    if not r or not m.Owner or m.Busy or m.Attempt or m.Site.Current~=m or not m.Site.Part:IsDescendantOf(workspace)
        or now()<m.NextNPC then return options end
    for id,line in pairs(r.Listings) do
        local product=D.product(self.ctx.config,r,id)
        if product and (not self.ctx.assetReady or self.ctx.assetReady(self.ctx.config.Items[id])) and line.Stock>0 and U.integer(line.Price,1,self.cfg.MaxPrice) and line.Price<=product.Demand and d.Money+line.Price<=self.ctx.config.MaxMoney
            and self.ctx.permits:canSell(d,id) and (not rNPC or self.ctx.npcs:machineAfford(rNPC,id,line.Price)) then
            table.insert(options,id)
        end
    end
    return options
end
function Machines:npcBuy(m,rNPC)
    local opts=self:npcOptions(m,rNPC)
    local r,d=self:record(m)
    if not r or #opts==0 then return false end
    local id=opts[self.rng:NextInteger(1,#opts)]
    local line=r.Listings[id]
    local price=line.Price
    if rNPC and not self.ctx.npcs:purchase(rNPC,id,price) then return false end
    line.Stock-=1 d.Money+=price D.stats(self.ctx.config,r,price)
    m.NextNPC=now()+self.rng:NextNumber(self.cfg.NPCMinSeconds,self.cfg.NPCMaxSeconds)
    self:saleVisual(m,id) self.ctx:state(m.Owner)
    Feel.receipt(self.ctx,m.Owner,"Machine sale: "..self.ctx.config.Items[id].Name.." +$"..price)
    return true
end
function Machines:findFor(rNPC)
    if self.cfg.NPCMode~="Walking" then return nil end
    local best,dist=nil,self.cfg.NPCShopRadius
    for _,site in ipairs(self.sites) do
        local m=site.Current
        if m and m.Owner and site.Part:IsDescendantOf(workspace) then
            local distance=(rNPC.Root.Position-site.Part.Position).Magnitude
            if distance<dist and #self:npcOptions(m,rNPC)>0 then best,dist=m,distance end
        end
    end
    return best
end
function Machines:tick()
    local t=now()
    for p,a in pairs(self.attempts) do
        if t>a.Start+self.cfg.ClawStageSeconds or p.Character~=a.Character or not self.ctx.profiles:get(p)
            or a.Machine.Site.Current~=a.Machine or not U.canInteract(p,a.Machine.Site.Part,self.ctx.config.InteractionDistance+2) then
            self:cancel(p)
            local session=self.sessions[p]
            if session and session.Site==a.Machine.Site and not session.Used then
                self.ctx:notice(p,"Claw attempt ended. No fee.") self:show(p,session.Site,false,session)
            end
        end
    end
    for p,s in pairs(self.sessions) do if t>s.Expires then self.sessions[p]=nil self:cancel(p) end end
    for _,site in ipairs(self.sites) do
        local m=site.Current
        if m and not site.Part:IsDescendantOf(workspace) then
            if m.Owner then self:pack(m) else if m.Attempt then self:cancel(m.Attempt.Player) end site.Current=nil site.Generation+=1 end
        elseif m then
            if site.Public and not m.Attempt and t>=m.RefillAt then
                m.RefillAt=t+self.cfg.PublicRefillSeconds
                for id,n in pairs(site.Original) do m.Record.Listings[id].Stock=n end
                self:visual(site)
            elseif m.Owner and self.cfg.NPCMode=="Simulated" and t>=m.NextNPC then
                if self.rng:NextNumber()<self.cfg.NPCProbability then self:npcBuy(m,nil) end
                -- No catch-up, even when out of stock, busy, or temporarily unavailable.
                if t>=m.NextNPC then m.NextNPC=t+self.rng:NextNumber(self.cfg.NPCMinSeconds,self.cfg.NPCMaxSeconds) end
            end
        end
    end
end
function Machines:remove(p)
    self:cancel(p) self.sessions[p]=nil self.clawAt[p]=nil self.brandAt[p]=nil
    local active=self.active[p]
    if active then
        for _,m in pairs(active) do self:pack(m) end
        self.active[p]=nil
    end
end
return Machines
-- Worst Convention Ever v0.10.0