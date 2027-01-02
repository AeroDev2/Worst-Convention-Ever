-- Dealer-run retail shelves, one-account purchases | v1.1.4
local U=require(script.Parent.Util)
local Counter=require(script.Parent.CounterAccess)
local T=require(script.Parent.CrowdTuning)
local Rules=require(script.Parent.StandRules)
local Feel=require(script.Parent.TransactionFeel)
local Shops={}
Shops.__index=Shops
function Shops.new(ctx)
    local self=setmetatable({ctx=ctx,sessions={}},Shops)
    for _,part in ipairs(U.children(ctx.map.MerchandiseShops)) do
        if part:IsA("BasePart") then
            Counter.prompt(part,"Browse merchandise",part.Name,function(p)
                if not ctx.profiles:get(p) then return end
                self.sessions[p]={Part=part,Expires=os.clock()+ctx.config.DeskSessionSeconds}
                self:show(p)
            end,ctx.config.InteractionDistance)
        else U.warn("Merchandise shop needs a BasePart: "..part.Name) end
    end
    return self
end
function Shops:offered(part,id,item)
    if not item or (item.EarlyReward or item.AttendanceReward or item.AvatarReplica) or not item.ShopPrice then return false end
    if self.ctx.assetReady and not self.ctx.assetReady(item) then return false end
    if self.ctx.clothing and not self.ctx.clothing:ready(item) then return false end
    local single=part and part:GetAttribute("ItemId")
    -- Keep every valid hat available, even if a kit catalog is stale.
    local category=part and part:GetAttribute("Category")
    return (not single or single==id) and (not category or category==item.Category)
end
function Shops:quote(part,data,id,quantity)
    local item=self.ctx.config.Items[id]
    if not item or not U.integer(item.ShopPrice,1,self.ctx.config.MaxMoney) then return nil end
    local w=self.ctx.config.Wholesale
    if (not part or part:GetAttribute("WCE_Wholesale")==true) and w and quantity>=w.MinBatch then
        if not (item.Category=="Hat" and w.EarlyHatOrders) and not self.ctx.permits:canSell(data,id) then return nil,"Wholesale requires the corresponding selling permit." end
        return math.max(1,math.floor(item.ShopPrice*w.PriceMultiplier))
    end
    return item.ShopPrice
end
function Shops:show(p)
    local s=self.sessions[p]
    if s then
        local stock,quotes,missing,ready={},{},{},{}
        local data=self.ctx.profiles:get(p)
        if not data then return end
        local wholesale=not s.Part or s.Part:GetAttribute("WCE_Wholesale")==true
        local minimum=self.ctx.config.Wholesale and self.ctx.config.Wholesale.MinBatch or 5
        for id,item in pairs(self.ctx.config.Items) do
            local category=item.Category
            local wanted=not s.Part or ((not s.Part:GetAttribute("ItemId") or s.Part:GetAttribute("ItemId")==id)
                and (not s.Part:GetAttribute("Category") or s.Part:GetAttribute("Category")==category))
            if wanted and (item.WearSlot=="Hat" or item.GearKind~=nil) and item.ShopPrice then
                if self:offered(s.Part,id,item) then ready[category]=(ready[category] or 0)+1
                else missing[category]=(missing[category] or 0)+1 end
            end
            if self:offered(s.Part,id,item) and U.integer(item.ShopPrice,1,self.ctx.config.MaxMoney) then
                stock[id]=true
                local bulk,reason=self:quote(s.Part,data,id,minimum)
                quotes[id]={Retail=item.ShopPrice,Bulk=bulk,Blocked=reason,ResaleLocked=not self.ctx.permits:canSell(data,id)}
            end
        end
        self.ctx:send(p,"Panel",{Kind="Shop",Name=s.Part and s.Part.Name or "Wholesale merchandise",Stock=stock,Quotes=quotes,Wholesale=wholesale,
            BulkMin=minimum,Bulk=true,MaxBatch=T.MaxShopBatch,Ready=ready,Missing=missing,Categories=self:categories(p,data,s.Part)})
    end
end
function Shops:buy(p,id,expected)
    local ctx,c=self.ctx,self.ctx.config
    local quantity=1
    if type(id)=="table" then quantity=id.Quantity id=id.Id end
    if not U.integer(quantity,1,T.MaxShopBatch) then return end
    local s=self.sessions[p]
    local data=ctx.profiles:get(p)
    if not data or not self:validSession(p,s) or not U.str(id) then
        ctx:notice(p,"Return to the merchandise counter.") return
    end
    local item=c.Items[id]
    if not self:offered(s.Part,id,item) then ctx:notice(p,"Item unavailable.") return end
    local price,why=self:quote(s.Part,data,id,quantity)
    if not price or price~=expected then ctx:notice(p,why or "Price changed; review the stock order.") self:show(p) return end
    local total=price*quantity
    if data.Money<total then ctx:notice(p,"Not enough money for that quantity.") return end
    if (data.Inventory[id] or 0)+quantity>c.MaxItemCount then ctx:notice(p,"Not enough inventory space.") return end
    data.Money-=total data.Inventory[id]=(data.Inventory[id] or 0)+quantity
    s.Expires=os.clock()+c.DeskSessionSeconds
    if ctx.attendance then ctx.attendance:touch(p) end
    ctx:state(p) self:show(p) Feel.receipt(ctx,p,"Purchased "..quantity.." × "..item.Name.." for $"..total)
    if s.Part and not ctx.commerce:dealerOpen() then ctx.staff:report(p,"Shopping after hours") end
end
function Shops:openOnline(p)
    if not self.ctx.profiles:get(p) then return end
    self.sessions[p]={Online=true,Expires=os.clock()+self.ctx.config.DeskSessionSeconds}
    self:show(p)
end
function Shops:validSession(p,s)
    return s and (s.Online==true or (s.Expires>=os.clock() and s.Part and Counter.canUse(p,s.Part,self.ctx.config.InteractionDistance+2)))
end
-- All category quotes are made from the same ready merchandise catalogue
-- as individual orders. Clients supply a quoted key, never item IDs/prices.
function Shops:eligible(part,data,id,item,stand)
    if not self:offered(part,id,item) or not U.integer(item.ShopPrice,1,self.ctx.config.MaxMoney) then return false end
    if stand then return self.ctx.permits:canSell(data,id) end
    return self.ctx.permits:canSell(data,id) or (item.Category=="Hat" and self.ctx.config.Wholesale and self.ctx.config.Wholesale.EarlyHatOrders)
end
function Shops:plan(p,data,part,cat,size,stand)
    local c=self.ctx.config
    local ids={}
    local listed=stand and Rules.categories(c,stand)[cat] or 0
    local limit=c.MaxItemCount
    for id,item in pairs(c.Items) do
        if Rules.category(item)==cat and self:eligible(part,data,id,item,stand) and (data.Inventory[id] or 0)<limit then
            if not stand or (listed>0 and stand.Listings[id]) or (listed==0 and not Rules.block(c,stand,id)) then
                table.insert(ids,id)
            end
        end
    end
    local qty={}
    local units=0
    if stand and listed>0 then
        -- Refill the actual listings, even sold-out ones. Preserve custom prices.
        -- A separate single-unit quote allows cheaper replenishment without
        -- forcing the player to purchase every depleted product at once.
        if size==1 then
            local chosen
            for _,id in ipairs(ids) do
                local n=data.Inventory[id] or 0
                if n<math.min(limit,2) then
                    if not chosen or c.Items[id].ShopPrice<c.Items[chosen].ShopPrice
                        or (c.Items[id].ShopPrice==c.Items[chosen].ShopPrice and id<chosen) then chosen=id end
                end
            end
            if chosen then qty[chosen]=1 units=1 end
        else
            for _,id in ipairs(ids) do
                local n=math.max(0,math.min(limit,2)-(data.Inventory[id] or 0))
                if n>0 then qty[id]=n units+=n end
            end
        end
    elseif size=="all" and not stand then
        for _,id in ipairs(ids) do qty[id]=1 units+=1 end
    elseif stand and size==1 then
        -- The fallback must actually be the cheapest eligible SKU, not a
        -- more expensive variant just because the seller owns fewer of it.
        local chosen
        for _,id in ipairs(ids) do
            if not chosen or c.Items[id].ShopPrice<c.Items[chosen].ShopPrice
                or (c.Items[id].ShopPrice==c.Items[chosen].ShopPrice and id<chosen) then chosen=id end
        end
        if chosen then qty[chosen]=1 units=1 end
    else
        -- A small mixed pack, not a shopping cart per SKU. Lowest stock first;
        -- ties favor affordable variants. Each successive pass spreads the order.
        for _=1,math.min(size,stand and (c.Booth.MaxListings or 10) or size) do
            local chosen
            for _,id in ipairs(ids) do
                local n=(data.Inventory[id] or 0)+(qty[id] or 0)
                if n<limit then
                    local other=chosen and ((data.Inventory[chosen] or 0)+(qty[chosen] or 0))
                    if not chosen or n<other or (n==other and
                        (c.Items[id].ShopPrice<c.Items[chosen].ShopPrice or
                        (c.Items[id].ShopPrice==c.Items[chosen].ShopPrice and id<chosen))) then chosen=id end
                end
            end
            if not chosen then break end
            qty[chosen]=(qty[chosen] or 0)+1 units+=1
        end
    end
    if units==0 then return nil end
    local total,kinds,parts=0,0,{}
    local w=c.Wholesale
    local bulk=(not part or part:GetAttribute("WCE_Wholesale")==true) and w and units>=w.MinBatch
    for id,n in pairs(qty) do
        local unit=c.Items[id].ShopPrice
        if bulk then unit=math.max(1,math.floor(unit*w.PriceMultiplier)) end
        total+=n*unit kinds+=1
        table.insert(parts,id..":"..n..":"..unit)
    end
    table.sort(parts)
    local serial=(self.orderSerial and self.orderSerial[p]) or 0
    local key=tostring(serial).."|"..(stand and ("stand:"..tostring(stand.Id)..":"..tostring(stand.RentalSerial or 0)) or "shop").."|"..cat.."|"..tostring(size).."|"..table.concat(parts,",")
    return {Key=key,Cost=total,Units=units,Variants=kinds,Quantity=qty}
end
function Shops:summary(plan)
    if not plan then return nil end
    return {Key=plan.Key,Cost=plan.Cost,Units=plan.Units,Variants=plan.Variants}
end
function Shops:categories(p,data,part,stand)
    local groups={}
    for id,item in pairs(self.ctx.config.Items) do
        if item.ShopPrice and not (item.EarlyReward or item.AttendanceReward or item.AvatarReplica) then
            local wanted=not part or ((not part:GetAttribute("ItemId") or part:GetAttribute("ItemId")==id) and (not part:GetAttribute("Category") or part:GetAttribute("Category")==item.Category))
            if wanted then
                local cat=Rules.category(item)
                local g=groups[cat] or {Ready=0,Missing=0,Locked=0,Permit=nil,Orders={}}
                groups[cat]=g
                if self:offered(part,id,item) then
                    if self:eligible(part,data,id,item,stand) then g.Ready+=1 else g.Locked+=1 end
                else g.Missing+=1 end
                if item.Permit and not self.ctx.permits:canSell(data,id) then g.Permit=item.Permit end
            end
        end
    end
    for cat,g in pairs(groups) do
        if stand then g.SlotBlocked=Rules.categorySlotFull(self.ctx.config,stand,cat) end
        if g.Ready>0 and not g.SlotBlocked then
            if stand then
                for _,size in ipairs({1,3}) do g.Orders[tostring(size)]=self:summary(self:plan(p,data,part,cat,size,stand)) end
            else for _,size in ipairs({1,3,5,10,"all"}) do g.Orders[tostring(size)]=self:summary(self:plan(p,data,part,cat,size)) end end
        end
    end
    return groups
end
function Shops:commit(p,data,plan,expected)
    if not plan or type(expected)~="string" or plan.Key~=expected then return false,"Stock order changed. Review the new quote." end
    if data.Money<plan.Cost then return false,"Not enough money for that stock order." end
    for id,n in pairs(plan.Quantity) do
        if (data.Inventory[id] or 0)+n>self.ctx.config.MaxItemCount then return false,"Inventory is full." end
    end
    -- No yielding or client values between validation and debit.
    data.Money-=plan.Cost
    for id,n in pairs(plan.Quantity) do data.Inventory[id]=(data.Inventory[id] or 0)+n end
    self.orderSerial=self.orderSerial or {}
    self.orderSerial[p]=(self.orderSerial[p] or 0)+1
    return true
end
function Shops:buyCategory(p,cat,size,expected)
    local ctx=self.ctx
    local data=ctx.profiles:get(p)
    local s=self.sessions[p]
    if not data or not self:validSession(p,s) or not U.str(cat) or (size~=1 and size~=3 and size~=5 and size~=10 and size~="all") then
        ctx:notice(p,"Reopen wholesale to order stock.") return
    end
    local plan=self:plan(p,data,s.Part,cat,size)
    local ok,why=self:commit(p,data,plan,expected)
    if not ok then ctx:notice(p,why) self:show(p) return end
    s.Expires=os.clock()+ctx.config.DeskSessionSeconds
    if ctx.attendance then ctx.attendance:touch(p) end
    ctx:state(p) self:show(p)
    Feel.receipt(ctx,p,"Purchased "..plan.Units.." "..cat.." items for $"..plan.Cost..".")
    if s.Part and not ctx.commerce:dealerOpen() then ctx.staff:report(p,"Shopping after hours") end
end
function Shops:remove(p)
    self.sessions[p]=nil
    if self.orderSerial then self.orderSerial[p]=nil end
end
return Shops