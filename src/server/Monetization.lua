-- Paid passes, cash receipts, and licensed avatar merchandise | v0.10.0
local Players=game:GetService("Players")
local Marketplace=game:GetService("MarketplaceService")
local RunService=game:GetService("RunService")
local Policy=game:GetService("PolicyService")
local RS=game:GetService("ReplicatedStorage")
local U=require(script.Parent.Util)
local D=require(script.Parent.MonetizationData)
local M={}
M.__index=M
local function assetId(id) return U.integer(id,1,9007199254740991) end
function M.new(ctx,cat)
    local self=setmetatable({ctx=ctx,cat=cat,sessions={},products={},packs={},replicas={},valid=true,
        studio=RunService:IsStudio()},M)
    local function add(id,amount)
        if id==0 then return end
        if not assetId(id) or not U.integer(amount,1,ctx.config.MaxMoney) or self.products[id] then
            self.valid=false U.warn("Invalid or duplicate cash product ID: "..tostring(id)) return
        end
        self.products[id]=amount
    end
    for key,p in pairs(cat.CashPacks) do
        if U.str(key) and type(p)=="table" and U.str(p.Name) and U.integer(p.Amount,1,ctx.config.MaxMoney) then
            add(p.Id,p.Amount) self.packs[key]=p
        else self.valid=false U.warn("Invalid cash pack: "..tostring(key)) end
    end
    for id,amount in pairs(cat.RetiredCashProducts) do add(id,amount) end
    if (cat.StaffPass~=0 and not assetId(cat.StaffPass)) or (cat.AvatarVendorPass~=0 and not assetId(cat.AvatarVendorPass))
        or (cat.StaffPass~=0 and cat.StaffPass==cat.AvatarVendorPass) then self.valid=false U.warn("Invalid/duplicate pass IDs.") end
    local assets=RS.WCE:FindFirstChild("Assets")
    local wear=assets and assets:FindFirstChild("Wearables")
    local mapped={}
    for id,r in pairs(cat.AvatarReplicas) do
        local item=type(r)=="table" and ctx.config.Items[r.Item]
        local template=item and wear and wear:FindFirstChild(item.Template)
        if assetId(id) and item and item.AvatarReplica==true and not (item.Permit or item.ShopPrice or item.EarlyReward or item.AttendanceReward)
            and (item.WearSlot=="Hat" or item.WearSlot=="Shirt" or item.WearSlot=="Pants")
            and U.integer(r.Cost,1,ctx.config.MaxMoney) and U.integer(item.SellPrice,1,ctx.config.Booth.MaxPrice)
            and template and template.Archivable and template:IsA(item.WearSlot=="Hat" and "Accessory" or item.WearSlot)
            and (item.WearSlot~="Hat" or (U.part(template,"Handle") and U.part(template,"Handle"):FindFirstChildOfClass("Attachment")))
            and not mapped[r.Item] then
            mapped[r.Item]=true
            self.replicas[id]={Item=r.Item,Cost=r.Cost,Slot=item.WearSlot}
        else U.warn("Invalid/unavailable approved avatar replica mapping: "..tostring(id)) end
    end
    ctx.profiles.canPeer=function(p) return self:canPeer(p) end
    -- One and only one developer-product receipt callback in the experience.
    -- EnablePrompts does NOT disable processing already-paid products.
    Marketplace.ProcessReceipt=function(receipt)
        local ok,result=pcall(self.receipt,self,receipt)
        if not ok then U.warn("Receipt callback failed: "..tostring(result)) end
        return ok and result or Enum.ProductPurchaseDecision.NotProcessedYet
    end
    Marketplace.PromptGamePassPurchaseFinished:Connect(function(p,id,bought)
        local s=self.sessions[p]
        if not s then return end
        if s.PromptId==id and s.PromptKind=="Pass" then s.PromptUntil=os.clock()+2 end
        if bought and (id==cat.StaffPass or id==cat.AvatarVendorPass) then
            -- Never trust bought alone: query authoritative ownership.
            s.RefreshRequested=true
            task.spawn(function() self:refresh(p,s) end)
        end
    end)
    Marketplace.PromptProductPurchaseFinished:Connect(function(uid,id)
        local p=Players:GetPlayerByUserId(uid)
        local s=p and self.sessions[p]
        if s and s.PromptId==id and s.PromptKind=="Product" then s.PromptUntil=os.clock()+2 end
        -- Closing the product prompt never grants anything.
    end)
    return self
end
function M:live(p,s) return self.sessions[p]==s and p.Parent==Players end
function M:isStaff(p)
    local s=self.sessions[p]
    return s~=nil and s.Staff=="Owned" and s.Active==true
end
function M:vendor(p)
    local s=self.sessions[p]
    return s~=nil and s.Vendor=="Owned"
end
function M:canPeer(p)
    if self.studio and not self.ctx.profiles.persistent then return true end
    local s=self.sessions[p]
    return s~=nil and s.Peer==true
end
function M:join(p)
    if self.sessions[p] then return end
    local s={Staff="Checking",Vendor="Checking",Peer=false,Active=false,Offers={},PromptUntil=0,CopyAt=0,RefreshAt=0,AvatarAt=0}
    self.sessions[p]=s
    task.spawn(function()
        if self.studio and not self.ctx.profiles.persistent then s.Peer=true
        else
            local ok,v=pcall(Policy.GetPolicyInfoForPlayerAsync,Policy,p)
            if not self:live(p,s) then return end
            s.Peer=ok and type(v)=="table" and v.IsPaidItemTradingAllowed==true
        end
        self.ctx:state(p)
    end)
    task.spawn(function() self:refresh(p,s) end)
end
function M:refresh(p,s)
    if not self:live(p,s) or s.Refreshing then return end
    s.Refreshing=true
    repeat
        s.RefreshRequested=false
        local function owns(id,preview)
            if self.studio then return not self.ctx.profiles.persistent and preview==true and "Owned" or "Unavailable" end
            if not self.valid or not assetId(id) then return "Unavailable" end
            local ok,v=pcall(Marketplace.UserOwnsGamePassAsync,Marketplace,p.UserId,id)
            return ok and (v==true and "Owned" or "Not owned") or "Check failed"
        end
        local staff=owns(self.cat.StaffPass,self.cat.StudioPreviewStaff)
        local vendor=owns(self.cat.AvatarVendorPass,self.cat.StudioPreviewAvatarVendor)
        if not self:live(p,s) then return end
        local data=self.ctx.profiles:get(p)
        -- If an account is momentarily frozen, keep verified ownership and use
        -- the loaded preference when next opened. Never grant from a client flag.
        if staff=="Check failed" and s.Staff=="Owned" then staff="Owned" end
        if vendor=="Check failed" and s.Vendor=="Owned" then vendor="Owned" end
        s.Staff=staff s.Vendor=vendor
        if staff=="Owned" and data then
            if data.Monetization.StaffOn==nil then data.Monetization.StaffOn=true end
            s.Active=data.Monetization.StaffOn==true
        elseif staff~="Owned" then s.Active=false end
        p:SetAttribute("WCE_StaffRole",self:isStaff(p))
        if self:isStaff(p) then self.ctx.staff:remove(p) end
        self.ctx:state(p) self:show(p)
    until not s.RefreshRequested
    s.Refreshing=false
end
function M:promptAllowed()
    return self.valid and self.cat.EnablePrompts==true and not self.studio and self.ctx.profiles.persistent
end
function M:show(p)
    local s=self.sessions[p]
    local data=self.ctx.profiles:get(p)
    if not s or not data then return end
    local packs={}
    for k,line in pairs(self.packs) do
        table.insert(packs,{Key=k,Name=line.Name,Amount=line.Amount,Available=self:promptAllowed() and assetId(line.Id) and D.room(data,line.Amount)})
    end
    table.sort(packs,function(a,b) return a.Amount<b.Amount end)
    self.ctx:send(p,"Monetization",{Staff=s.Staff,Vendor=s.Vendor,Active=self:isStaff(p),
        StaffBuy=self:promptAllowed() and s.Staff=="Not owned" and assetId(self.cat.StaffPass),
        VendorBuy=self:promptAllowed() and s.Vendor=="Not owned" and assetId(self.cat.AvatarVendorPass) and #s.Offers>0,
        Packs=packs,Offers=s.Offers,Reserve=data.Monetization.Reserve,DailyLimit=self.cat.MaxDailyCopies,
        Copies=data.Monetization.CopyDay==math.floor(os.time()/86400) and data.Monetization.Copies or 0,
        Approved=next(self.replicas)~=nil,Peer=self:canPeer(p),Studio=self.studio})
end
function M:receipt(r)
    local retry=Enum.ProductPurchaseDecision.NotProcessedYet
    if self.studio or not self.valid or type(r)~="table" or not assetId(r.PlayerId) or not U.str(r.PurchaseId) then return retry end
    local amount=self.products[r.ProductId]
    if not amount then U.warn("Unmapped developer product receipt: "..tostring(r.ProductId)) return retry end
    local p=Players:GetPlayerByUserId(r.PlayerId)
    if not p then return retry end
    local deadline=os.clock()+15
    repeat
        local record=self.ctx.profiles.records[p]
        if self.ctx.profiles:get(p) and record and not record.Busy then break end
        if p.Parent~=Players or (record and record.Closing) or os.clock()>=deadline then return retry end
        task.wait(0.25)
    until false
    local delivered,new=self.ctx.profiles:creditReceipt(p,r.PurchaseId,r.ProductId,amount)
    if not delivered then
        pcall(function() self.ctx:notice(p,"Purchase pending. Rejoin to retry delivery; do not purchase again.") end)
        return retry
    end
    if new then
        -- Even a GUI notification failure must not change a durable receipt result.
        pcall(function()
            self.ctx:state(p) self:show(p)
            self.ctx:notice(p,"Purchase confirmed: $"..amount.." convention funds. Any wallet overflow is in your shop reserve.")
        end)
    end
    return Enum.ProductPurchaseDecision.PurchaseGranted
end
function M:prompt(p,s,key)
    local data=self.ctx.profiles:get(p)
    if not data or not self:promptAllowed() or os.clock()<s.PromptUntil then return end
    if (self.ctx.jobs and self.ctx.jobs.shifts[p]) or (self.ctx.panels and self.ctx.panels.hosts[p]) then
        self.ctx:notice(p,"Finish your shift or panel before shopping.") return
    end
    local id,kind
    if key=="Staff" and s.Staff=="Not owned" then id=self.cat.StaffPass kind="Pass"
    elseif key=="AvatarVendor" and s.Vendor=="Not owned" and #s.Offers>0 then id=self.cat.AvatarVendorPass kind="Pass"
    elseif self.packs[key] and D.room(data,self.packs[key].Amount) then id=self.packs[key].Id kind="Product" end
    if not assetId(id) then return end
    s.PromptUntil=os.clock()+60 s.PromptId=id s.PromptKind=kind
    local ok=pcall(function()
        if kind=="Pass" then Marketplace:PromptGamePassPurchase(p,id) else Marketplace:PromptProductPurchase(p,id) end
    end)
    if not ok then s.PromptUntil=os.clock()+3 self.ctx:notice(p,"Roblox purchase prompt unavailable.") end
end
-- Native Roblox avatar description, not the WCE mirror or a client-provided ID.
function M:equipped(p)
    local ok,result=pcall(function()
        local desc=Players:GetHumanoidDescriptionFromUserIdAsync(p.UserId)
        local success,ids=pcall(function()
            local out={}
            if assetId(desc.Shirt) then out[desc.Shirt]="Shirt" end
            if assetId(desc.Pants) then out[desc.Pants]="Pants" end
            for _,a in ipairs(desc:GetAccessories(false)) do
                if a.AccessoryType==Enum.AccessoryType.Hat and assetId(a.AssetId) then out[a.AssetId]="Hat" end
            end
            return out
        end)
        desc:Destroy()
        if success then return ids end
        return nil
    end)
    return ok and result or nil
end
function M:ownsAsset(p,id)
    local ok,yes=pcall(Marketplace.PlayerOwnsAssetAsync,Marketplace,p,id)
    return ok and yes==true
end
function M:avatar(p,s,id)
    if (id and not self:vendor(p)) or s.AvatarBusy or os.clock()<s.AvatarAt or not next(self.replicas) then return end
    s.AvatarAt=os.clock()+(id and math.max(3,self.cat.CopyCooldown) or 5) s.AvatarBusy=true
    local ok,err=pcall(function()
        local equipped=self:equipped(p)
        if not self:live(p,s) or (id and not self:vendor(p)) then return end
        if not equipped then s.Offers={} self.ctx:notice(p,"Roblox avatar lookup unavailable. Try again.") return end
        if id then
            local r=self.replicas[id]
            if not r or equipped[id]~=r.Slot or not self:ownsAsset(p,id) then
                self.ctx:notice(p,"This approved item must be owned and equipped on your Roblox avatar.") return
            end
            if not self:live(p,s) or not self:vendor(p) then return end
            local d=self.ctx.profiles:get(p)
            if not d then return end
            local made,reason=D.copy(d,self.ctx.config,r.Item,r.Cost,self.cat.MaxDailyCopies,math.floor(os.time()/86400))
            if made then self.ctx:state(p) end
            self.ctx:notice(p,made and ("Made one "..self.ctx.config.Items[r.Item].Name..". Sell it like ordinary merchandise.") or reason)
        else
            local offers={}
            for asset,slot in pairs(equipped) do
                local r=self.replicas[asset]
                if r and r.Slot==slot and #offers<20 and self:ownsAsset(p,asset) then
                    table.insert(offers,{Asset=asset,Item=r.Item,Name=self.ctx.config.Items[r.Item].Name,Cost=r.Cost})
                end
                if not self:live(p,s) then return end
            end
            table.sort(offers,function(a,b) return a.Asset<b.Asset end)
            s.Offers=offers
        end
    end)
    s.AvatarBusy=false
    if not ok then U.warn("Avatar merchandise lookup failed: "..tostring(err)) end
    if self:live(p,s) then self:show(p) end
end
function M:act(p,action,value)
    local s=self.sessions[p]
    local d=self.ctx.profiles:get(p)
    if not s or not d or not U.str(action) then return end
    if action=="Open" then
        self:show(p)
        if os.clock()>=s.RefreshAt then s.RefreshAt=os.clock()+15 task.spawn(function() self:refresh(p,s) end) end
    elseif action=="Prompt" and U.str(value) then self:prompt(p,s,value)
    elseif action=="Staff" and type(value)=="boolean" and s.Staff=="Owned" then
        d.Monetization.StaffOn=value s.Active=value p:SetAttribute("WCE_StaffRole",value)
        if value then self.ctx.staff:remove(p) end
        self.ctx:state(p) self:show(p)
        if self.ctx.staffAccess then self.ctx.staffAccess:check(p) end
    elseif action=="Release" then
        local n=D.release(d,self.ctx.config)
        if n>0 then self.ctx:state(p) end self:show(p)
    elseif action=="AvatarOffers" then self:avatar(p,s,nil)
    elseif action=="Copy" and assetId(value) then self:avatar(p,s,value)
    end
end
function M:remove(p) self.sessions[p]=nil end
return M
