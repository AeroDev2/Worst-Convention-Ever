-- Player-operated dealer stands and walk-up NPC/customer purchases | WCE v1.1.5
local Players=game:GetService("Players")
local U=require(script.Parent.Util)
local C=require(script.Parent.ClassicClothing)
local T=require(script.Parent.CrowdTuning)
local Nav=require(script.Parent.CrowdNavigation)
local Presentation=require(script.Parent.BoothPresentation)
local Setup=require(script.Parent.StandSetup)
local Rules=require(script.Parent.StandRules)
local Feel=require(script.Parent.TransactionFeel)
local Booths={}
Booths.__index=Booths
function Booths.new(ctx)
    local self=setmetatable({ctx=ctx,stands={},owned={},sessions={}},Booths)
    local seen={}
    local nodes=U.children(ctx.map.DealerStands)
    local tags=game:GetService("CollectionService")
    for _,part in ipairs(tags:GetTagged("WCE_DealerTable")) do
        if part:IsDescendantOf(workspace) then table.insert(nodes,part) end
    end
    -- Prefer explicit registrations if the same tabletop also has a legacy entry.
    table.sort(nodes,function(a,b) return a:IsA("ObjectValue") and not b:IsA("ObjectValue") end)
    for _,node in ipairs(nodes) do
        local part=Setup.top(node)
        if part and not seen[part] then
            seen[part]=true
            local stand={Part=part,Node=node,Attached=node:IsA("ObjectValue") or node:IsA("Model") or tags:HasTag(part,"WCE_DealerTable"),
                Large=Setup.isLarge(node,part),Owner=nil,Listings={},Name=node.Name,Id=#self.stands+1,Announced=false,LastDispatch=0}
            table.insert(self.stands,stand)
            local function activate(p)
                if not ctx.profiles:get(p) then return end
                self.sessions[p]={Stand=stand,Expires=os.clock()+T.StandSessionSeconds}
                if not stand.Owner and not self.owned[p] and not stand.Large then
                    self:claim(p)
                else
                    self:show(p,stand)
                end
            end
            local ok,err=pcall(Presentation.setup,ctx,stand,activate)
            if not ok then
                U.warn("Stand presentation failed for "..part.Name.."; using simple prompt: "..tostring(err))
                Presentation.fallback(ctx,stand,activate)
            end
            self:refresh(stand)
        elseif not part and node:GetAttribute("WCE_StandDisabled")~=true then
            U.warn("Dealer stand has no valid tabletop: "..node.Name..". Use StandSetup.bindSelected.")
        end
    end
    return self
end
function Booths:suggest(item)
    local cfg=self.ctx.config.Booth
    local base=math.max(1,item.SellPrice or 1)
    local proposed=math.max(base,math.ceil((item.ShopPrice or base)*1.15))
    if item.NPCShop~=false then proposed=math.min(proposed,math.floor(base*cfg.NPCPriceMultiplier),
        cfg.NPCPremiumBudget or cfg.NPCBudget or cfg.MaxPrice) end
    return math.clamp(proposed,1,cfg.MaxPrice)
end
function Booths:listReason(data,id)
    local ctx=self.ctx
    local item=ctx.config.Items[id]
    if not item then return "Unknown item" end
    if (data.Inventory[id] or 0)<1 then return "Out of stock" end
    if not ctx.permits:canSell(data,id) then return "Permit required or account-bound" end
    if ctx.assetReady and not ctx.assetReady(item) then return "Asset unavailable" end
    if ctx.clothing and not ctx.clothing:ready(item) then return "Asset unavailable" end
    return nil
end
function Booths:payload(p,s)
    local ctx=self.ctx
    local data=ctx.profiles:get(p)
    if not data then return nil end
    local listings={}
    local inventory=s.Owner and ctx.profiles:get(s.Owner)
    for id,price in pairs(s.Listings) do
        listings[id]={Price=price,Stock=Presentation.available(ctx,s.Owner,inventory,id),
            Category=Rules.category(ctx.config.Items[id])}
    end
    local offers={}
    if s.Owner==p then
        for id,count in pairs(data.Inventory) do
            local item=ctx.config.Items[id]
            if item and count>0 and not (item.EarlyReward or item.AttendanceReward) then
                local stockReason=self:listReason(data,id)
                local reason=stockReason or Rules.block(ctx.config,s,id)
                offers[id]={CanList=not reason,Eligible=not stockReason,Blocked=reason,Suggested=self:suggest(item),Category=Rules.category(item),
                    NPCMax=item.NPCShop~=false and math.min(math.floor((item.SellPrice or 0)*ctx.config.Booth.NPCPriceMultiplier),
                        ctx.config.Booth.NPCPremiumBudget or ctx.config.Booth.NPCBudget or ctx.config.Booth.MaxPrice) or nil}
            end
        end
    end
    local snapshot=Presentation.snapshot(ctx,s)
    local restock={}
    if ctx.restock and s.Owner==p then
        local ok,result=pcall(ctx.restock.offers,ctx.restock,p,s)
        if ok and type(result)=="table" then restock=result
        elseif os.clock()>=(s.NextRestockWarning or 0) then
            s.NextRestockWarning=os.clock()+30
            U.warn("Stand restock catalogue unavailable: "..tostring(result))
        end
    end
    local totals={}
    local function group(id)
        local item=ctx.config.Items[id]
        if not item then return nil end
        local category=Rules.category(item)
        if not totals[category] then totals[category]={Listed=0,Units=0,Listable=0,EligibleOwned=0,Owned=0,Restock=0,FreePotential=0} end
        return totals[category]
    end
    if s.Owner==p then
        for id,offer in pairs(offers) do
            local g=group(id)
            if g then
                g.Owned+=1
                if offer.Eligible then g.EligibleOwned+=1 end
                if not listings[id] and offer.CanList then g.Listable+=1 end
            end
        end
        for id,entry in pairs(listings) do
            local g=group(id)
            if g then g.Listed+=1 g.Units+=entry.Stock end
        end
        for id,entry in pairs(restock) do
            local g=group(id)
            if g then
                g.Restock+=1
                -- A full table is a space constraint, not a missing supply.
                if (entry.Quantity or 0)>0 and (not entry.Blocked or entry.Blocked=="Restocking soon"
                    or Rules.categorySlotFull(ctx.config,s,entry.Category) and entry.Blocked==Rules.block(ctx.config,s,id)) then
                    g.FreePotential+=1
                end
            end
        end
    end
    for _,g in pairs(totals) do
        g.Listable=math.min(g.Listable,math.max(0,(ctx.config.Booth.MaxListings or 10)-g.Listed))
    end
    local stats=s.Owner==p and s.SaleStats
    -- A fresh table is serialized, rather than exposing a mutable server record.
    local sales=stats and {Gross=stats.Gross,Units=stats.Units,NPCOrders=stats.NPCOrders,PeerOrders=stats.PeerOrders,Rent=stats.Rent} or nil
    local other=self.owned and self.owned[p]
    local move=not s.Owner and other and other~=s and other.Owner==p and Rules.movePlan(ctx.config,other,s) or nil
    return {Kind="Booth",Name=s.Name,StandId=s.Id,RentalKey=Rules.rentalKey(s),Owner=s.Owner and s.Owner.DisplayName,IsOwner=s.Owner==p,
        MoveFee=move and move.Fee,MoveChoices=move and move.Choices,FromStand=move and other.Name,
        Listings=listings,Offers=offers,StockUnits=snapshot.Count,
        Large=s.Large==true,Rent=Rules.fee(ctx.config,s),CategorySlots=Rules.slots(s),Categories=Rules.order(ctx.config,s),
        Wholesale=s.Owner==p and ctx.shops and ctx.shops:categories(p,data,nil,s) or nil,
        Restock=restock,HasSuitcase=s.RestockVisual~=nil,Groups=totals,Sales=sales,
        DisplayOverflow=s.Part:GetAttribute("WCE_DisplayOverflow") or 0,
        CustomerState=s.Part:GetAttribute("WCE_CustomerState"),LaserDemand=s.Part:GetAttribute("WCE_LaserDemand"),
        HasOtherStand=self.owned and self.owned[p]~=nil and self.owned[p]~=s}
end
function Booths:show(p,s,openRestock)
    local payload=self:payload(p,s)
    if payload then payload.OpenRestock=openRestock self.ctx:send(p,"Panel",payload) end
end
-- Claim automatically lists permit-free classic clothing in stock.
-- This never creates inventory. Manual delisting cancels pending auto-listing.
function Booths:autoList(s)
    if not s.Owner or not s.AutoPending then return 0 end
    if os.clock()>(s.AutoExpires or 0) then s.AutoPending=nil return 0 end
    local d=self.ctx.profiles:get(s.Owner)
    if not d then return 0 end
    local added=0
    for _,id in ipairs(s.AutoOrder or {}) do
        if s.AutoPending[id] then
            local reason=self:listReason(d,id)
            if s.Listings[id] or (reason and reason~="Asset unavailable") then s.AutoPending[id]=nil
            elseif not reason and not Rules.block(self.ctx.config,s,id) then
                s.Listings[id]=self:suggest(self.ctx.config.Items[id])
                s.AutoPending[id]=nil added+=1
            end
        end
    end
    if added>0 then
        s.NextApproachProbe=nil s.LastFailure=nil s.LastFailureReason=nil
        if not s.Announced then
            s.Announced=true
            self.ctx:announce(s.Owner.DisplayName.." opened "..s.Name.." — merchandise for sale.")
        end
    end
    if os.clock()>(s.AutoExpires or 0) or not next(s.AutoPending) then s.AutoPending=nil end
    return added
end
function Booths:refresh(s)
    self:autoList(s)
    if os.clock()<(s.VisualRetryAt or 0) then return end
    local ok,changed=pcall(Presentation.refresh,self.ctx,s)
    if not ok then
        s.VisualRetryAt=os.clock()+10
        U.warn("Stand display update recovered ("..tostring(s.Name).."): "..tostring(changed))
        return
    end
    if changed then
        -- Never open a UI on another player; update only matching existing panels.
        for p,a in pairs(self.sessions or {}) do
            if a.Stand==s then
                if (not a.Remote and a.Expires<os.clock()) or not self:canUseSession(p,a) then self.sessions[p]=nil
                else
                    local payload=self:payload(p,s)
                    if payload then self.ctx:send(p,"BoothUpdate",payload) end
                end
            end
        end
    end
end
function Booths:canUseSession(p,a)
    if a.Remote then return self.owned[p]==a.Stand and a.Stand.Owner==p and a.Stand.SaleStats==a.Rental end
    return Presentation.canUse(self.ctx,p,a.Stand)
end
function Booths:openOwned(p)
    local s=self.owned[p]
    if not s or s.Owner~=p then self.ctx:notice(p,"Claim a dealer stand in the dealers den first.") return end
    self.sessions[p]={Stand=s,Remote=true,Rental=s.SaleStats,Expires=os.clock()+T.StandSessionSeconds}
    self:show(p,s)
end
function Booths:session(p)
    local a=self.sessions[p]
    if a and (a.Remote or a.Expires>=os.clock()) and self:canUseSession(p,a) then
        a.Expires=os.clock()+T.StandSessionSeconds
        return a.Stand
    end
    self.sessions[p]=nil
    self.ctx:notice(p,"Move near your stand and use its prompt again.")
    return nil
end
function Booths:claim(p,confirmedId)
    local s=self:session(p)
    local data=self.ctx.profiles:get(p)
    if not s or not data then return end
    if confirmedId~=nil and confirmedId~=s.Id then return end
    if s.Owner then self.ctx:notice(p,"This stand is already claimed.") self:show(p,s) return end
    if self.owned[p] then self:show(p,s) return end
    local fee=Rules.fee(self.ctx.config,s)
    -- Paid rentals require the confirmation panel for this exact session/stand.
    if s.Large and confirmedId~=s.Id then self:show(p,s) return end
    if data.Money<fee then self.ctx:notice(p,"You need $"..fee.." to rent this stand.") self:show(p,s) return end
    data.Money-=fee
    s.RentalSerial=(s.RentalSerial or 0)+1
    s.Owner=p s.Listings={} s.Announced=false s.LastDispatch=0 s.LastFailure=nil s.LastFailureReason=nil s.NextApproachProbe=nil s.NextSaleAt=0 s.LastSale=nil self.owned[p]=s
    s.SaleStats={Gross=0,Units=0,NPCOrders=0,PeerOrders=0,Rent=fee}
    s.AutoPending={} s.AutoOrder={} s.AutoExpires=os.clock()+120 s.ManualRemoved={}
    -- Interleave shirts and pants, so a full catalogue doesn't crowd out a category.
    local shirts,pants={},{}
    for id,item in pairs(self.ctx.config.Items) do
        if C.starter(item) and (data.Inventory[id] or 0)>0 then
            local group=item.WearSlot=="Shirt" and shirts or pants
            table.insert(group,id)
        end
    end
    table.sort(shirts) table.sort(pants)
    local extra={}
    for id,item in pairs(self.ctx.config.Items) do
        if not C.isClassic(item) and not (item.EarlyReward or item.AttendanceReward)
            and (data.Inventory[id] or 0)>0 and self.ctx.permits:canSell(data,id) then table.insert(extra,id) end
    end
    table.sort(extra,function(a,b)
        local ai,bi=self.ctx.config.Items[a],self.ctx.config.Items[b]
        local av,bv=ai.GearKind~=nil or ai.WearSlot=="Hat",bi.GearKind~=nil or bi.WearSlot=="Hat"
        if av~=bv then return av end
        return a<b
    end)
    for i=1,math.max(#shirts,#pants) do
        for _,id in ipairs({shirts[i] or false,pants[i] or false}) do
            if id then table.insert(s.AutoOrder,id) s.AutoPending[id]=true end
        end
    end
    for _,id in ipairs(extra) do table.insert(s.AutoOrder,id) s.AutoPending[id]=true end
    -- Reserve the auto-selected categories in priority order even if a clothing
    -- texture is still loading; do not let an unrelated category steal the slot.
    local cats,slots={},0
    local selected={}
    for _,id in ipairs(s.AutoOrder) do
        local cat=Rules.category(self.ctx.config.Items[id])
        if cats[cat] or slots<Rules.slots(s) then
            if not cats[cat] then cats[cat]=true slots+=1 end
            table.insert(selected,id)
        else s.AutoPending[id]=nil end
    end
    s.AutoOrder=selected
    s.Part:SetAttribute("WCE_Owner",p.DisplayName)
    s.Part:SetAttribute("WCE_NPCSales",0)
    s.Part:SetAttribute("WCE_NPCUnitsSold",0)
    s.Part:SetAttribute("WCE_LastNPCSale",nil)
    if fee>0 then self.ctx:state(p) self.ctx:notice(p,"Large stand rented for $"..fee..".") end
    if self.ctx.restock then
        local ok,err=pcall(self.ctx.restock.spawn,self.ctx.restock,s,function(player)
            self.sessions[player]={Stand=s,Expires=os.clock()+T.StandSessionSeconds}
            self:show(player,s)
        end)
        if not ok then
            self.ctx.restock:clear(s) s.RestockAnchor=s.Access or s.Part
            U.warn("Restock placement recovered: "..tostring(err))
        end
    end
    if not self.ctx.commerce:dealerOpen() then self.ctx.staff:report(p,"Opening a stand after hours") end
    self:refresh(s)
    self:show(p,s)
end
-- Transfer one rental rather than closing and re-claiming. Inventory
-- already belongs to the account; neither stock nor custom prices are bought
-- or copied here. Validate every condition before the ownership/debit commit.
function Booths:move(p,confirmedId,keep,quotedFee)
    local s=self:session(p)
    local old=self.owned[p]
    local ctx=self.ctx
    local data=ctx.profiles:get(p)
    if not data or not s or not old or old==s or old.Owner~=p or s.Owner
        or confirmedId~=s.Id or not s.Part:IsDescendantOf(workspace) then
        if s and data then self:show(p,s) end
        return
    end
    local plan=Rules.movePlan(ctx.config,old,s,keep)
    if not plan.Listings or quotedFee~=plan.Fee then
        ctx:notice(p,"Choose how to move your stand.") self:show(p,s) return
    end
    if data.Money<plan.Fee then ctx:notice(p,"You need $"..plan.Fee.." to upgrade the stand.") self:show(p,s) return end

    local pending,order={},{}
    for _,id in ipairs(old.AutoOrder or {}) do
        if not plan.Keep or Rules.category(ctx.config.Items[id])==plan.Keep then
            order[#order+1]=id
            if old.AutoPending and old.AutoPending[id] then pending[id]=true end
        end
    end
    local stats=old.SaleStats or {Gross=0,Units=0,NPCOrders=0,PeerOrders=0,Rent=0}
    local previousNPCUnits=old.Part:GetAttribute("WCE_NPCUnitsSold") or 0
    -- Atomic ownership switch: no yields or visual work before these changes.
    data.Money-=plan.Fee
    stats.Rent=(stats.Rent or 0)+plan.Fee
    s.RentalSerial=(s.RentalSerial or 0)+1
    s.Owner=p s.Listings=plan.Listings s.SaleStats=stats
    s.Announced=old.Announced s.AutoPending=next(pending) and pending or nil
    s.AutoOrder=order s.AutoExpires=old.AutoExpires s.ManualRemoved=old.ManualRemoved or {}
    s.LastDispatch=0 s.LastFailure=nil s.LastFailureReason=nil s.NextApproachProbe=nil
    s.NextSaleAt=old.NextSaleAt or 0 s.LastSale=old.LastSale
    self.owned[p]=s
    old.Owner=nil old.Listings={} old.SaleStats=nil old.Announced=false
    old.AutoPending=nil old.AutoOrder=nil old.AutoExpires=nil old.ManualRemoved=nil
    old.LastSale=nil old.NextSaleAt=0 old.NextApproachProbe=nil
    self.sessions[p]={Stand=s,Expires=os.clock()+T.StandSessionSeconds}
    -- Releasing previous reservations makes shoppers available to the new
    -- stand through normal dispatch. Neither NPC traffic nor stock is reset.
    if ctx.npcs then
        for _,r in ipairs(ctx.npcs.records or {}) do
            if r.Booth==old then
                local ok,err=pcall(ctx.npcs.releaseShop,ctx.npcs,r,false,"Stand moved")
                if not ok then U.warn("Stand move shopper release: "..tostring(err)) end
            end
        end
    end
    old.Part:SetAttribute("WCE_Owner",nil)
    old.Part:SetAttribute("WCE_NPCSales",0)
    old.Part:SetAttribute("WCE_NPCUnitsSold",0)
    old.Part:SetAttribute("WCE_LastNPCSale",nil)
    s.Part:SetAttribute("WCE_Owner",p.DisplayName)
    s.Part:SetAttribute("WCE_NPCSales",stats.NPCOrders or 0)
    s.Part:SetAttribute("WCE_NPCUnitsSold",previousNPCUnits)
    s.Part:SetAttribute("WCE_LastNPCSale",s.LastSale)
    if ctx.restock then
        local clearOK,clearErr=pcall(ctx.restock.clear,ctx.restock,old)
        if not clearOK then U.warn("Stand move old suitcase: "..tostring(clearErr)) end
        local ok,err=pcall(ctx.restock.spawn,ctx.restock,s,function(player)
            self.sessions[player]={Stand=s,Expires=os.clock()+T.StandSessionSeconds}
            self:show(player,s)
        end)
        if not ok then
            pcall(ctx.restock.clear,ctx.restock,s) s.RestockAnchor=s.Access or s.Part
            U.warn("Stand move suitcase: "..tostring(err))
        end
    end
    old.VisualRetryAt=nil s.VisualRetryAt=nil
    self:refresh(old)
    self:refresh(s)
    if not ctx.commerce:dealerOpen() then ctx.staff:report(p,"Opening a stand after hours") end
    ctx:state(p)
    ctx:notice(p,"Stand moved."..(plan.Keep and " Other merchandise remains in your inventory." or ""))
    self:show(p,s)
end
function Booths:list(p,id,price)
    local s=self:session(p)
    local ctx,c=self.ctx,self.ctx.config
    local d=ctx.profiles:get(p)
    if not s or s.Owner~=p or not d or not U.str(id) or not c.Items[id] or not U.integer(price,0,c.Booth.MaxPrice) then return end
    if s.AutoPending then s.AutoPending[id]=nil end
    if price==0 then
        s.Listings[id]=nil s.ManualRemoved=s.ManualRemoved or {} s.ManualRemoved[id]=true
        self:refresh(s) self:show(p,s) return
    end
    local reason=self:listReason(d,id) or Rules.block(c,s,id)
    if reason then ctx:notice(p,reason..".") self:show(p,s) return end
    if s.ManualRemoved then s.ManualRemoved[id]=nil end
    s.Listings[id]=price
    s.NextApproachProbe=nil s.LastFailure=nil s.LastFailureReason=nil
    if not s.Announced then
        s.Announced=true
        ctx:announce(p.DisplayName.." opened "..s.Name.." — "..c.Items[id].Name.." for sale.")
    end
    if not ctx.commerce:dealerOpen() then ctx.staff:report(p,"Selling merchandise after hours") end
    self:refresh(s)
    self:show(p,s)
end
-- Shared, deterministic listing path used for both ordinary listing and an
-- explicit category replacement. No inventory or money is transferred.
function Booths:listCategoryItems(s,data,cat)
    local ctx=self.ctx
    local ids={}
    for id,count in pairs(data.Inventory) do
        local item=ctx.config.Items[id]
        if item and count>0 and Rules.category(item)==cat and not s.Listings[id] then table.insert(ids,id) end
    end
    table.sort(ids)
    local added=0
    for _,id in ipairs(ids) do
        if not self:listReason(data,id) and not Rules.block(ctx.config,s,id) then
            s.Listings[id]=self:suggest(ctx.config.Items[id])
            if s.AutoPending then s.AutoPending[id]=nil end
            if s.ManualRemoved then s.ManualRemoved[id]=nil end
            added+=1
        end
    end
    return added
end
function Booths:listCategory(p,cat)
    local s=self:session(p)
    local ctx=self.ctx
    local data=ctx.profiles:get(p)
    if not s or s.Owner~=p or not data or not U.str(cat) then return end
    if Rules.categorySlotFull(ctx.config,s,cat) then
        ctx:notice(p,"All category slots are occupied. Use Replace category first.")
        self:show(p,s) return
    end
    local added=self:listCategoryItems(s,data,cat)
    if added>0 then
        s.NextApproachProbe=nil s.LastFailure=nil s.LastFailureReason=nil
        if not s.Announced then
            s.Announced=true
            ctx:announce(p.DisplayName.." opened "..s.Name.." — "..cat.." for sale.")
        end
        if not ctx.commerce:dealerOpen() then ctx.staff:report(p,"Selling merchandise after hours") end
        ctx:notice(p,"Listed "..added.." "..cat.." product(s) at suggested prices.")
    else
        ctx:notice(p,"No additional eligible "..cat.." products to list. Check stock and permits.")
    end
    self:refresh(s) self:show(p,s)
end
function Booths:switchCategory(p,cat,old,rentalKey)
    local s=self:session(p)
    local ctx=self.ctx
    local data=ctx.profiles:get(p)
    if not s or s.Owner~=p or not data or not U.str(cat) or not U.str(old) then return end
    -- Reject a stale click, forged category, or unnecessary delisting on a table
    -- with a spare slot. Revalidate the seller and actual target stock first.
    local groups=Rules.categories(ctx.config,s)
    if rentalKey~=Rules.rentalKey(s) or cat==old or not groups[old] or groups[cat]
        or not Rules.categorySlotFull(ctx.config,s,cat) then
        ctx:notice(p,"Stand categories changed. Select the category again.")
        self:show(p,s) return
    end
    local ready=false
    for id,item in pairs(ctx.config.Items) do
        if Rules.category(item)==cat and not (item.EarlyReward or item.AttendanceReward)
            and ctx.permits:canSell(data,id)
            and (not ctx.assetReady or ctx.assetReady(item))
            and (not ctx.clothing or ctx.clothing:ready(item))
            and ((data.Inventory[id] or 0)>0 or ctx.shops and ctx.shops:eligible(nil,data,id,item,s)
                or ctx.restock and ctx.restock.stock and ctx.restock.stock[id]) then
            ready=true break
        end
    end
    if not ready then
        ctx:notice(p,"This category has no permitted usable merchandise. Existing listings kept.")
        self:show(p,s) return
    end
    s.ManualRemoved=s.ManualRemoved or {}
    for id in pairs(s.Listings) do
        if Rules.category(ctx.config.Items[id])==old then s.Listings[id]=nil s.ManualRemoved[id]=true end
    end
    -- An explicit choice supersedes delayed claim-time auto-listing. Allow
    -- free supplies again for this selected category if it was cleared before.
    s.AutoPending=nil
    for id in pairs(s.ManualRemoved) do
        if Rules.category(ctx.config.Items[id])==cat then s.ManualRemoved[id]=nil end
    end
    local added=self:listCategoryItems(s,data,cat)
    s.NextApproachProbe=nil s.LastFailure=nil s.LastFailureReason=nil
    if added>0 then
        self:finishRestock(p,s)
        if not ctx.commerce:dealerOpen() then ctx.staff:report(p,"Selling merchandise after hours") end
    end
    ctx:notice(p,added>0 and ("Switched to "..cat..". Listed "..added.." owned varieties; previous stock kept.")
        or ("Space ready for "..cat..". Buy & list or collect supplies; previous stock kept."))
    self:refresh(s) self:show(p,s)
    return true
end
function Booths:pickupDisplay(p,unit)
    local s=self.owned[p]
    local ctx=self.ctx
    if not s or s.Owner~=p or not ctx.gear or typeof(unit)~="Instance" or not unit:IsA("Model")
        or unit.Parent~=s.Visual or not Presentation.canUse(ctx,p,s) then return end
    local id=unit:GetAttribute("WCE_DisplayItem")
    local pile=id and s.Piles and s.Piles[id]
    if not pile or not table.find(pile.Units,unit) or unit:GetAttribute("WCE_DisplayRental")~=(s.RentalSerial or 0) or not s.Listings[id] then return end
    local item=ctx.config.Items[id]
    local data=ctx.profiles:get(p)
    local root=U.root(p)
    local position=unit:GetPivot().Position
    if not item or not item.GearKind or not data or Presentation.available(ctx,p,data,id)<1 or not root
        or (root.Position-position).Magnitude>14 or not U.isClear(root.Position,position,{p.Character,unit,s.Part}) then return end
    if ctx.gear:take(p,id) then self:refresh(s) end
end
function Booths:stockCategory(p,cat,key,size)
    local s=self:session(p)
    local ctx=self.ctx
    local data=ctx.profiles:get(p)
    if not s or s.Owner~=p or not data or not ctx.shops or not U.str(cat) then return end
    size=size or 3
    if size~=1 and size~=3 then return end
    if Rules.categorySlotFull(ctx.config,s,cat) then
        ctx:notice(p,"All category slots are occupied. Use Replace category first.")
        self:show(p,s) return
    end
    local plan=ctx.shops:plan(p,data,nil,cat,size,s)
    local ok,why=ctx.shops:commit(p,data,plan,key)
    if not ok then ctx:notice(p,why) self:show(p,s) return end
    -- List only the newly bought products, never overwrite existing prices.
    for id in pairs(plan.Quantity) do
        if not s.Listings[id] and not self:listReason(data,id) and not Rules.block(ctx.config,s,id) then
            s.Listings[id]=self:suggest(ctx.config.Items[id])
            if s.AutoPending then s.AutoPending[id]=nil end
            if s.ManualRemoved then s.ManualRemoved[id]=nil end
        end
    end
    self:finishRestock(p,s)
    if not ctx.commerce:dealerOpen() then ctx.staff:report(p,"Selling merchandise after hours") end
    Feel.receipt(ctx,p,"Stocked "..plan.Units.." items for $"..plan.Cost..".")
    self:refresh(s) self:show(p,s)
end
function Booths:clearCategory(p,cat)
    local s=self:session(p)
    if not s or s.Owner~=p or not U.str(cat) then return end
    s.ManualRemoved=s.ManualRemoved or {}
    for id in pairs(s.Listings) do
        if Rules.category(self.ctx.config.Items[id])==cat then
            s.Listings[id]=nil s.ManualRemoved[id]=true
        end
    end
    for id in pairs(s.AutoPending or {}) do
        if Rules.category(self.ctx.config.Items[id])==cat then s.AutoPending[id]=nil s.ManualRemoved[id]=true end
    end
    self:refresh(s) self:show(p,s)
end
-- Apply one of the existing SKU-level restocks. Never grant directly from
-- a client-supplied count. List immediately so the next item sees current slots.
function Booths:restockOne(p,s,id)
    local good,qty=self.ctx.restock:collect(p,s,id)
    if not good then return false,qty end
    if not s.Listings[id] and not (s.ManualRemoved and s.ManualRemoved[id])
        and not Rules.block(self.ctx.config,s,id) then
        s.Listings[id]=self:suggest(self.ctx.config.Items[id])
        if s.AutoPending then s.AutoPending[id]=nil end
    end
    return true,qty
end
function Booths:finishRestock(p,s)
    s.NextApproachProbe=nil s.LastFailure=nil s.LastFailureReason=nil
    if next(s.Listings) and not s.Announced then
        s.Announced=true self.ctx:announce(p.DisplayName.." opened "..s.Name.." — merchandise for sale.")
    end
    self.ctx:state(p)
end
function Booths:restock(p,id)
    local s=self:session(p)
    if not s or s.Owner~=p or not self.ctx.restock then return end
    local good,result=self:restockOne(p,s,id)
    if good then
        self:finishRestock(p,s)
        Feel.receipt(self.ctx,p,"Restocked "..result.." × "..self.ctx.config.Items[id].Name)
    else self.ctx:notice(p,tostring(result)..".") end
    self:refresh(s) self:show(p,s)
end
function Booths:restockCategory(p,cat)
    local s=self:session(p)
    local ctx=self.ctx
    local restock=ctx.restock
    if not s or s.Owner~=p or not restock or not U.str(cat) then return end
    if not restock:near(p,s) then ctx:notice(p,"Move closer to your suitcase or stand.") return end
    local ids={}
    for id in pairs(restock.stock) do
        local item=ctx.config.Items[id]
        if item and Rules.category(item)==cat and not (s.ManualRemoved and s.ManualRemoved[id]) then
            table.insert(ids,id)
        end
    end
    table.sort(ids,function(a,b)
        local x,y=s.Listings[a]~=nil,s.Listings[b]~=nil
        if x~=y then return x end
        return a<b
    end)
    local kinds,units=0,0
    -- Grant by existing per-SKU checks. No cooldown resets, no wallet credit,
    -- no free gear outside the original configured catalogue.
    for _,id in ipairs(ids) do
        local ok,qty=self:restockOne(p,s,id)
        if ok then kinds+=1 units+=qty end
    end
    if units>0 then
        self:finishRestock(p,s)
        Feel.receipt(ctx,p,"Restocked "..units.." units across "..kinds.." "..cat.." product(s).")
    else
        ctx:notice(p,"Nothing in "..cat.." is ready to restock. Check cooldowns, category space and permits.")
    end
    self:refresh(s) self:show(p,s)
end
-- Record only purchases that successfully passed the real economy transaction.
-- The captured table is a rental identity: delayed peer trades cannot credit
-- an unrelated owner or a freshly reclaimed copy of the stand.
function Booths:recordSale(s,owner,stats,price,quantity,kind)
    if not stats or s.Owner~=owner or s.SaleStats~=stats then return end
    stats.Gross+=price*quantity
    stats.Units+=quantity
    if kind=="NPC" then stats.NPCOrders+=1 else stats.PeerOrders+=1 end
end
function Booths:close(p)
    local s=self.owned[p]
    if not s then return end
    if self.ctx.restock then self.ctx.restock:clear(s) end
    self.owned[p]=nil s.Owner=nil s.Listings={} s.Announced=false s.AutoPending=nil s.AutoOrder=nil s.ManualRemoved=nil s.SaleStats=nil
    if s.Part:IsDescendantOf(workspace) then
        s.Part:SetAttribute("WCE_Owner",nil)
        s.Part:SetAttribute("WCE_NPCSales",0)
    s.Part:SetAttribute("WCE_NPCUnitsSold",0)
        s.Part:SetAttribute("WCE_LastNPCSale",nil)
        self:refresh(s)
    end
end
function Booths:buy(p,id,expectedPrice)
    local s=self:session(p)
    if not s or not s.Owner or s.Owner==p or not U.str(id) then return end
    local owner,price=s.Owner,s.Listings[id]
    local stats=s.SaleStats
    if not price or expectedPrice~=price then self.ctx:notice(p,"Price changed. Review the refreshed listing.") self:show(p,s) return end
    local d=self.ctx.profiles:get(owner)
    if not d or self:listReason(d,id) then self.ctx:notice(p,"Item is no longer available.") self:refresh(s) self:show(p,s) return end
    local scene=Feel.snapshot(self.ctx,s,id,U.root(p))
    local ok,msg=self.ctx.trades:execute(owner,p,{Items={[id]=1},Cash=0},{Items={},Cash=price})
    if ok then
        self:recordSale(s,owner,stats,price,1,"Peer")
        Feel.receipt(self.ctx,p,"Purchased "..self.ctx.config.Items[id].Name)
        Feel.receipt(self.ctx,owner,"Stand sale: +$"..price)
        if s.Owner==owner and s.SaleStats==stats then Feel.scene(self.ctx,"Commit",scene) end
        if not self.ctx.commerce:dealerOpen() then self.ctx.staff:report(owner,"Selling merchandise after hours") end
    else self.ctx:notice(p,msg or "Purchase unavailable.") end
    self:refresh(s)
    if s.Part:IsDescendantOf(workspace) and self.ctx.profiles:get(p) then self:show(p,s) end
end
-- Shared eligibility: the final transaction still runs through Commerce:npcSale.
function Booths:stock(s)
    local ctx=self.ctx
    local d=s.Owner and ctx.profiles:get(s.Owner)
    local options={}
    local units=0
    if not d then return options,"Closed",0 end
    local reason="List merchandise first"
    for id,price in pairs(s.Listings) do
        local item=ctx.config.Items[id]
        if not item or not U.integer(price,1,ctx.config.Booth.MaxPrice) then reason="Invalid listing"
        elseif Presentation.available(ctx,s.Owner,d,id)<1 then reason="Out of stock"
        elseif not ctx.permits:canSell(d,id) then reason="Permit required"
        elseif ctx.assetReady and not ctx.assetReady(item) then reason="Asset unavailable"
        elseif item.NPCShop==false then reason="NPCs do not buy this item"
        elseif price>item.SellPrice*ctx.config.Booth.NPCPriceMultiplier
            or price>(ctx.config.Booth.NPCPremiumBudget or ctx.config.Booth.NPCBudget or ctx.config.Booth.MaxPrice) then reason="Price too high for NPCs"
        elseif d.Money+price>ctx.config.MaxMoney then reason="Seller wallet full"
        elseif C.isClassic(item) and (not ctx.clothing or not ctx.clothing:ready(item)) then reason="Clothing template unavailable"
        else table.insert(options,id) units+=Presentation.available(ctx,s.Owner,d,id) end
    end
    return options,#options>0 and "Waiting for shopper" or reason,units
end
function Booths:options(r,s,stock)
    local options,lasers={},{}
    local npc=self.ctx.npcs
    local cfg=self.ctx.config
    for _,id in ipairs(stock or self:stock(s)) do
        if npc:afford(r,id,s.Listings[id]) then
            table.insert(options,id)
            if npc.LaserReserve and (r.BudgetCap or 0)>(cfg.Booth.NPCBudget or math.huge)
                and cfg.Items[id].Category=="Laser" then table.insert(lasers,id) end
        end
    end
    return #lasers>0 and lasers or options
end
-- Reuse the normal verified stock scan. A portion of premium shoppers' own
-- budget is reserved for the most expensive valid laser actually listed.
function Booths:laserReserve(entries)
    local highest
    for s,entry in pairs(entries) do
        for _,id in ipairs(entry.Stock) do
            if self.ctx.config.Items[id].Category=="Laser" then
                highest=math.max(highest or 0,s.Listings[id])
            end
        end
    end
    return highest
end
function Booths:laserDiagnostic(s,records,now,stock,candidates)
    if now<(s.NextLaserCheck or 0) then return end
    s.NextLaserCheck=now+20
    local ctx=self.ctx
    local lines={}
    local cheapestId,cheapest
    for id,price in pairs(s.Listings) do
        local item=ctx.config.Items[id]
        if item and item.Category=="Laser" and type(price)=="number" then
            lines[#lines+1]=id.." $"..price
            if table.find(stock,id) and (not cheapest or price<cheapest) then cheapest,cheapestId=price,id end
        end
    end
    if #lines==0 then
        if s.Part:GetAttribute("WCE_LaserDemand")~=nil then s.Part:SetAttribute("WCE_LaserDemand",nil) end
        return
    end
    table.sort(lines)
    local summary,laserCandidates
    laserCandidates=0
    if not cheapestId then
        summary="Check laser stock, permit, asset and price"
    else
        local counts={Ready=0}
        for _,r in ipairs(records) do
            if not r.Fixed and ctx.npcs:alive(r) and ctx.npcs.affordReason then
                local why=ctx.npcs:affordReason(r,cheapestId,cheapest,1) or "Ready"
                counts[why]=(counts[why] or 0)+1
            end
        end
        for _,candidate in ipairs(candidates) do
            if ctx.npcs:afford(candidate.Record,cheapestId,cheapest) then laserCandidates+=1 end
        end
        if laserCandidates>0 then summary="Laser buyers available"
        elseif (counts.Ready or 0)>0 then summary="Laser buyers busy or en route"
        elseif (counts["Saving shopping budget"] or 0)>0 then summary="Laser buyers saving money"
        elseif (counts["Equipment not ready"] or 0)>0 then summary="Laser equipment not ready"
        else summary="Waiting for eligible laser buyers" end
        local details={}
        for reason,n in pairs(counts) do details[#details+1]=reason.."="..n end
        table.sort(details)
        lines[#lines+1]=table.concat(details,", ")
    end
    s.Part:SetAttribute("WCE_LaserDemand",summary)
    if laserCandidates==0 then
        print("[WCE Laser Demand] "..s.Name..": "..summary.." | "..table.concat(lines,"; "))
    end
end
local function status(s,label,visitors,stock,units,eligible,localEligible)
    if not s.Part:IsDescendantOf(workspace) then return end
    for key,value in pairs({WCE_CustomerState=label,WCE_NPCVisitors=visitors,
        WCE_EligibleListings=stock,WCE_StockUnits=units or 0,
        WCE_EligibleBuyers=eligible or 0,WCE_LocalEligibleBuyers=localEligible or 0}) do
        if s.Part:GetAttribute(key)~=value then s.Part:SetAttribute(key,value) end
    end
end
-- Ignore transient characters in geometric probes, never walls or actual furniture.
function Booths:exclusions(r,s)
    local list={r.Model,s.Part}
    for _,record in ipairs(self.ctx.npcs.records or {}) do
        if record.Model and record.Model~=r.Model then table.insert(list,record.Model) end
    end
    if self.ctx.staff then
        for _,record in ipairs(self.ctx.staff.staff or {}) do
            if record.Model then table.insert(list,record.Model) end
        end
    end
    for _,player in ipairs(Players:GetPlayers()) do
        if player.Character then table.insert(list,player.Character) end
    end
    return list
end
function Booths:walkUp(r,s,exclude)
    local root,part=r.Root.Position,s.Part.Position
    if not Nav.near(root,part,T.WalkUpRadius) or (root-part).Magnitude>T.WalkUpRadius+1 then return false end
    local nav=Nav.get(self.ctx)
    if not nav:allows(r,root) or not nav.Policy:segmentAllowed(root,part) then return false end
    -- At eye level a low counter does not obstruct conversation, but a wall does.
    return U.isClear(root+Vector3.new(0,1.25,0),part+Vector3.new(0,2.5,0),exclude or self:exclusions(r,s))
end
-- An authored NPCApproach Attachment or ObjectValue is strongly preferred.
-- Otherwise try the open space around the marker, not its potentially solid center.
function Booths:approaches(r,s)
    local part=s.Part
    local nav=Nav.get(self.ctx)
    local points={}
    local exclude=self:exclusions(r,s)
    -- A shopper already standing beside the stall can buy right there.
    if self:walkUp(r,s,exclude) then table.insert(points,r.Root.Position) end
    local attachment=part:FindFirstChild("NPCApproach")
    local explicit=attachment and (attachment:IsA("Attachment") and attachment.WorldPosition
        or attachment:IsA("ObjectValue") and attachment.Value and attachment.Value:IsA("BasePart")
        and attachment.Value:IsDescendantOf(workspace) and attachment.Value.Position)
    local params=RaycastParams.new()
    params.FilterType=Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances=exclude
    params.RespectCanCollide=true
    local overlap=OverlapParams.new()
    overlap.FilterType=Enum.RaycastFilterType.Exclude
    overlap.FilterDescendantsInstances=exclude
    overlap.RespectCanCollide=true
    overlap.MaxParts=1
    local height=math.max(2.5,r.Hum.HipHeight+r.Root.Size.Y/2)
    local function add(pos,authored)
        -- Probe down from near the expected floor, reject a different story.
        local floor=workspace:Raycast(pos+Vector3.new(0,1.5,0),Vector3.new(0,-8,0),params)
        if not floor or floor.Normal.Y<0.65 then return end
        local point=floor.Position+Vector3.new(0,height,0)
        -- A table top is not a floor approach: no climbing onto the counter.
        if not nav:allows(r,point) then return end
        if math.abs(point.Y-part.Position.Y)>5 or (point-part.Position).Magnitude>T.ApproachMaxDistance then return end
        if not authored and #workspace:GetPartBoundsInBox(CFrame.new(point+Vector3.new(0,0.35,0)),Vector3.new(2.7,3.4,2.7),overlap)>0 then return end
        -- Explicit approach markers identify the actual customer side of a counter.
        -- Automatic fallback rejects a wall separating the customer and the stand.
        if not authored and not U.isClear(point+Vector3.new(0,1.5,0),part.Position+Vector3.new(0,2.5,0),exclude) then return end
        for _,p in ipairs(points) do if (p-point).Magnitude<1 then return end end
        table.insert(points,point)
    end
    if explicit then
        add(explicit,true)
        -- Incorrectly placed explicit markers should be repaired, not silently
        -- bypassed by selling on the opposite side of a wall.
        return points
    end
    -- Prefer nearby open floor on either side of ordinary booth furniture.
    for _,distance in ipairs({4.5,7.5}) do
        for i=0,7 do
            local angle=i*math.pi/4
            local dx,dz=distance,distance
            if s.Attached or s.Large then
                dx=math.min(T.ApproachMaxDistance-1,part.Size.X/2+distance-2)
                dz=math.min(T.ApproachMaxDistance-1,part.Size.Z/2+distance-2)
            end
            local offset=part.CFrame:VectorToWorldSpace(Vector3.new(math.cos(angle)*dx,0,math.sin(angle)*dz))
            add(part.Position+offset,false)
        end
    end
    table.sort(points,function(a,b) return (a-r.Root.Position).Magnitude<(b-r.Root.Position).Magnitude end)
    while #points>3 do table.remove(points) end
    return points
end
function Booths:findFor(r)
    -- Retained for compatibility with scripts that query a nearby stand.
    local best,dist=nil,math.max(self.ctx.config.Booth.ShopperRadius,T.ShopperRange)
    for _,s in ipairs(self.stands) do
        if s.Owner and s.Part:IsDescendantOf(workspace) then
            local distance=(r.Root.Position-s.Part.Position).Magnitude
            if distance<dist and Nav.get(self.ctx).Policy:floorAllowed(r,s.Part.Position) and #self:options(r,s)>0 then best,dist=s,distance end
        end
    end
    return best
end
function Booths:dispatch(records,now)
    local nav=Nav.get(self.ctx)
    local mobile,reserved,assigned=0,{},0
    local available={}
    for _,r in ipairs(records) do
        if not r.Fixed and self.ctx.npcs:alive(r) and not U.isDown(r.Model) then
            mobile+=1
            if r.Booth then
                reserved[r.Booth]=r
                assigned+=1
            elseif not r.Panel and not r.Rage and not r.Machine and not r.ChaosPanel and not r.PanelDimension and not r.RestingSeat and not r.Hum.SeatPart and now>=(r.PurchaseShowUntil or 0) and now>=r.BuyAt and now>=(r.TryAt or 0)
                and (not self.ctx.soloCrowd or not self.ctx.soloCrowd.canShop or self.ctx.soloCrowd:canShop(r,now)) then
                table.insert(available,r)
            end
        end
    end
    local cap=mobile>0 and math.max(1,math.floor(mobile*T.ShopperFraction)) or 0
    local ordered={}
    for _,s in ipairs(self.stands) do
        if s.Owner and s.Part:IsDescendantOf(workspace) then self:refresh(s) table.insert(ordered,s)
        else
            if s.Owner then self:close(s.Owner) end
            status(s,"Closed",0,0,0,0,0)
        end
    end
    table.sort(ordered,function(a,b)
        if (a.LastDispatch or 0)==(b.LastDispatch or 0) then return a.Name<b.Name end
        return (a.LastDispatch or 0)<(b.LastDispatch or 0)
    end)
    local entries={}
    for _,s in ipairs(ordered) do
        local stock,reason,units=self:stock(s)
        entries[s]={Stock=stock,Reason=reason,Units=units}
    end
    self.ctx.npcs.LaserReserve=self:laserReserve(entries)
    for _,s in ipairs(ordered) do
        local entry=entries[s]
        local stock,reason,units=entry.Stock,entry.Reason,entry.Units
        local visitor=reserved[s]
        local candidates,localCount={},0
        if #stock>0 then
            for _,r in ipairs(available) do
                local distance=(r.Root.Position-s.Part.Position).Magnitude
                if not r.Booth and distance<=math.max(self.ctx.config.Booth.ShopperRadius,T.ShopperRange)
                    and nav.Policy:floorAllowed(r,s.Part.Position)
                    and now>=((r.FailedStands and r.FailedStands[s]) or 0) and #self:options(r,s,stock)>0 then
                    table.insert(candidates,{Record=r,Distance=distance})
                    if distance<=T.LocalCustomerRadius then localCount+=1 end
                end
            end
            table.sort(candidates,function(a,b)
                if a.Distance==b.Distance then return (a.Record.LastStandSale or 0)<(b.Record.LastStandSale or 0) end
                return a.Distance<b.Distance
            end)
            -- Don't let a faraway/repeatedly obstructed reservation monopolize a
            -- stall while a fresh, willing customer is already browsing nearby.
            local chosen=candidates[1]
            local switch=visitor and chosen and now-(visitor.ShopStarted or now)>=T.VisitSwitchAfter
                and chosen.Distance<=T.LocalCustomerRadius
                and chosen.Distance+12<(visitor.Root.Position-s.Part.Position).Magnitude
            if chosen and (switch or (not visitor and assigned<cap)) and now>=(s.NextApproachProbe or 0) then
                local shopper=chosen.Record
                local points={}
                -- If closest geometry is bad, test a second nearby buyer on this same
                -- scheduler cycle rather than locking the whole stand behind one failure.
                local attempts=0
                for _,candidate in ipairs(candidates) do
                    if attempts>=3 then break end
                    if not switch or candidate.Distance<=T.LocalCustomerRadius
                        and candidate.Distance+12<(visitor.Root.Position-s.Part.Position).Magnitude then
                        attempts+=1 shopper=candidate.Record chosen=candidate
                        for _,point in ipairs(self:approaches(shopper,s)) do
                            if nav:allows(shopper,point) then table.insert(points,point) end
                        end
                        if #points>0 then break end
                        shopper.FailedStands=shopper.FailedStands or {}
                        shopper.FailedStands[s]=now+T.FailedStandSeconds
                    end
                end
                if #points>0 then
                    if switch then
                        self.ctx.npcs:releaseShop(visitor,true,"Switched to a nearby customer")
                    else assigned+=1 end
                    self.ctx.npcs:stop(shopper)
                    shopper.Wander=nil shopper.BrowseUntil=nil
                    shopper.Booth=s shopper.ShopAlternatives=points shopper.ShopIndex=1 shopper.ShopGoal=points[1]
                    shopper.ShopStarted=now
                    shopper.ShopUntil=now+math.clamp(chosen.Distance/math.max(8,shopper.Hum.WalkSpeed)*2+20,T.TripMinSeconds,T.TripMaxSeconds)
                    s.LastDispatch=now s.LastFailure=nil s.LastFailureReason=nil s.NextApproachProbe=nil
                    visitor=shopper reserved[s]=shopper
                else
                    s.LastFailure=now s.LastFailureReason="Approach blocked (check NPCApproach)" s.NextApproachProbe=now+2
                end
            end
            if visitor then
                reason=visitor.NavState=="Idle" and "Customer at counter" or "Customer en route"
            elseif s.LastFailure and now-s.LastFailure<T.FailedStandSeconds then reason=s.LastFailureReason or "Approach or route blocked"
            elseif assigned>=cap then reason="Waiting for available shopper"
            elseif #candidates==0 then reason="No eligible shopper (stock, floor, budget or cooldown)"
            else reason="Waiting for customer" end
        end
        status(s,reason,visitor and 1 or 0,#stock,units,#candidates,localCount)
        self:laserDiagnostic(s,records,now,stock,candidates)
    end
end
function Booths:npcBuy(r,s)
    local owner=s.Owner
    if not owner or not s.Part:IsDescendantOf(workspace) or r.Booth~=s or not r.ShopGoal then return false,"Stand closed or unassigned" end
    if os.clock()<(s.NextSaleAt or 0) then return false,"Wait" end
    local exclude=self:exclusions(r,s)
    local near=Nav.near(r.Root.Position,r.ShopGoal,T.ApproachArrival)
        and (r.Root.Position-s.Part.Position).Magnitude<=T.ApproachMaxDistance+T.ApproachArrival
    -- A previously selected immediate walk-up target may move relative to the stall.
    local clear=near and ((r.Root.Position-r.ShopGoal).Magnitude<0.1
        or U.isClear(r.Root.Position,Vector3.new(r.ShopGoal.X,r.Root.Position.Y,r.ShopGoal.Z),exclude))
    if not clear and not self:walkUp(r,s,exclude) then return false,"Customer approach obstructed" end
    local opts=self:options(r,s)
    if #opts==0 then return false,"No eligible stock or buyer demand" end
    local id,price,scene
    local now=os.clock()
    local pending=r.StandPreview
    if pending and now<=pending.At+1 and pending.Stand==s and pending.Owner==owner and pending.Rental==s.SaleStats
        and s.Listings[pending.Id]==pending.Price and table.find(opts,pending.Id) then
        if now<pending.At then return false,"Wait" end
        id,price,scene=pending.Id,pending.Price,pending.Scene
    else
        id=opts[self.ctx.npcs.rng:NextInteger(1,#opts)]
        price=s.Listings[id]
        local seconds=Feel.browseSeconds(self.ctx)
        scene=Feel.snapshot(self.ctx,s,id,r.Root)
        if seconds>0 then
            r.StandPreview={Stand=s,Owner=owner,Rental=s.SaleStats,Id=id,Price=price,At=now+seconds,Scene=scene}
            Feel.scene(self.ctx,"Preview",scene)
            return false,"Wait"
        end
    end
    r.StandPreview=nil
    local quantity=1
    if self.ctx.commerce.batchQuantity then
        quantity=self.ctx.commerce:batchQuantity(owner,r,id,price,T.StandBatch)
        if quantity<1 then return false,"No affordable stock" end
    end
    local stats=s.SaleStats
    local sold=self.ctx.commerce:npcSale(owner,r,id,price,true,quantity)
    if sold==true then
        self:recordSale(s,owner,stats,price,quantity,"NPC")
        s.LastSale=os.time() s.NextSaleAt=os.clock()+T.StandServiceInterval
        r.LastStandSale=os.clock()
        s.Part:SetAttribute("WCE_LastNPCSale",s.LastSale)
        s.Part:SetAttribute("WCE_NPCSales",(s.Part:GetAttribute("WCE_NPCSales") or 0)+1)
        s.Part:SetAttribute("WCE_NPCUnitsSold",(s.Part:GetAttribute("WCE_NPCUnitsSold") or 0)+quantity)
        self:refresh(s)
        Feel.scene(self.ctx,"Commit",scene)
        return true
    end
    local item=self.ctx.config.Items and self.ctx.config.Items[id]
    if item and item.Category=="Laser" and os.clock()>=(s.NextLaserFailure or 0) then
        s.NextLaserFailure=os.clock()+20
        print("[WCE Laser Demand] "..s.Name..": checkout rejected for "..id.." at $"..price..
            " (budget $"..math.floor(r.Budget or 0)..")")
    end
    return false,"Commerce rejected purchase (check stock, permit, wallet, clothing fit)"
end
function Booths:remove(p)
    self:close(p) self.sessions[p]=nil
    if self.ctx.restock then self.ctx.restock:remove(p) end
end
return Booths