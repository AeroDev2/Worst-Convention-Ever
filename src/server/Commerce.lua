-- Private floor cash, hat inventory, NPC purchases and peer sales | v1.1.5
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local U = require(script.Parent.Util)
local Counter=require(script.Parent.CounterAccess)
local T=require(script.Parent.CrowdTuning)
local A=require(script.Parent.AchievementData)
local Feel=require(script.Parent.TransactionFeel)
local Commerce = {}
Commerce.__index = Commerce

function Commerce.new(ctx)
    local self = setmetatable({ctx = ctx, cash = {}, seeded={}, cooldowns = {}, dealers = {}, rng = Random.new()}, Commerce)
    local c = ctx.config
    self.spawns = {}
    if not ctx.hasArt or ctx.hasArt("MoneyBill") then
        for _,node in ipairs(U.children(ctx.map.MoneySpawns)) do
            if node:IsA("BasePart") then table.insert(self.spawns,node) else U.warn("Money spawn must be a BasePart: "..node.Name) end
        end
    else U.warn("Floor money temporarily disabled: exact Money asset 37885243 missing. Tutorial cash step can be skipped.") end
    local pickups=U.children(ctx.map.HatSpawns)
    for _,node in ipairs(U.children(ctx.map.MerchandiseSpawns)) do table.insert(pickups,node) end
    for _, node in ipairs(pickups) do
        local id = node:GetAttribute("ItemId")
        if node:IsA("BasePart") and c.Items[id] and not (c.Items[id].EarlyReward or c.Items[id].AttendanceReward or c.Items[id].AvatarReplica) then
            U.prompt(node, "Collect merchandise", c.Items[id].Name, function(player)
                local data = ctx.profiles:get(player)
                if not data then return end
                if ctx.assetReady and not ctx.assetReady(c.Items[id]) then ctx:notice(player,"Selected merchandise model unavailable.") return end
                if ctx.clothing and not ctx.clothing:ready(c.Items[id]) then ctx:notice(player,"Clothing template not ready yet.") return end
                local cooldowns = self.cooldowns[player] or {}
                self.cooldowns[player] = cooldowns
                if (cooldowns[node] or 0) > os.clock() then ctx:notice(player, "Merchandise has not restocked yet.") return end
                local count = data.Inventory[id] or 0
                if count >= c.MaxItemCount then ctx:notice(player, "Your item inventory is full.") return end
                local item=c.Items[id]
                local quantity=node:GetAttribute("PickupQuantity")
                if not U.integer(quantity,1,T.MaxShopBatch) then
                    quantity=(item.WearSlot=="Shirt" or item.WearSlot=="Pants") and 3 or 1
                end
                quantity=math.min(quantity,c.MaxItemCount-count)
                data.Inventory[id]=count+quantity
                cooldowns[node]=os.clock()+c.HatPickupCooldown
                ctx:state(player)
                if ctx.gear and item.GearKind then ctx.gear:take(player,id) end
                ctx:notice(player,"Acquired: "..quantity.." × "..item.Name)
            end, c.InteractionDistance)
        else U.warn("Merchandise pickup missing BasePart or valid ItemId: "..node.Name) end
    end
    for _, npc in ipairs(U.children(ctx.map.DealerBuyers)) do
        local part = U.part(npc, "Interaction") or U.part(npc, "HumanoidRootPart") or U.part(npc)
        if part then
            Counter.prompt(part, "Sell merchandise", tostring(npc:GetAttribute("DisplayName") or npc.Name), function(player)
                if not ctx.profiles:get(player) then return end
                self.dealers[player] = {Part = part, NPC=npc, Expires = os.clock() + c.DeskSessionSeconds}
                ctx:send(player, "Panel", {Kind = "Dealer", Name = npc.Name, Bulk=true,MaxBatch=T.MaxDealerBatch})
            end, c.InteractionDistance)
        else U.warn("Dealer needs an Interaction part or HumanoidRootPart: "..npc.Name) end
    end
    task.spawn(function()
        while not ctx.profiles.closing do
            task.wait(c.Money.RefreshSeconds)
            local players=Players:GetPlayers()
            if #players>0 then
                -- Rotate the first served player so the aggregate cap is fair.
                self.CashCursor=((self.CashCursor or 0)%#players)+1
                for i=0,#players-1 do
                    local player=players[(self.CashCursor+i-1)%#players+1]
                    if ctx.profiles:get(player) then self:spawnCash(player) end
                end
            end
        end
    end)
    -- Observe authoritative character positions. Cash remains private because
    -- the server iterates only each player's own GUID records.
    task.spawn(function()
        while not ctx.profiles.closing do
            task.wait(c.Money.PickupTick or .12)
            local ok,err=pcall(self.collectNearby,self)
            if not ok then U.warn("Floor money pickup recovered: "..tostring(err)) task.wait(.5) end
        end
    end)
    return self
end

function Commerce:dealerOpen()
    local c = self.ctx.config
    return U.hourIn(self.ctx.hour, c.DealerOpen, c.DealerClose)
end

local function cashPosition(node)
    return node.Position+Vector3.new(0,node:GetAttribute("WCE_AutoOpportunity")==true and 0.09 or 0.3,0)
end
function Commerce:canSpawnCash()
    local now,count=os.clock(),0
    for p,drops in pairs(self.cash) do
        for id,drop in pairs(drops) do
            if drop.Expires<=now or not drop.Node:IsDescendantOf(workspace) then
                drops[id]=nil self.ctx:send(p,"MoneyRemove",id)
            else count+=1 end
        end
    end
    return count<(self.ctx.config.Money.GlobalCap or 64)
end
function Commerce:spawnCash(player)
    local c = self.ctx.config.Money
    local root = U.root(player)
    local drops = self.cash[player] or {}
    self.cash[player] = drops
    local now, count = os.clock(), 0
    local used = {}
    for id, drop in pairs(drops) do
        if drop.Expires <= now or not drop.Node:IsDescendantOf(workspace) then
            drops[id] = nil
            self.ctx:send(player, "MoneyRemove", id)
        else
            used[drop.Node] = true
            count += 1
        end
    end
    if not root or count >= c.CapPerPlayer or self.ctx.hotel:anyRoomAt(root.Position) then return end
    local candidates,nearby = {},{}
    for _, node in ipairs(self.spawns) do
        if not used[node] and node:IsDescendantOf(workspace) then
            local dist = (root.Position - node.Position).Magnitude
            if dist >= c.MinSpawnDistance and dist <= c.MaxSpawnDistance then
                table.insert(candidates,node)
                if dist<=70 and math.abs(root.Position.Y-node.Position.Y)<=8 then table.insert(nearby,node) end
            end
        end
    end
    if #nearby>0 then candidates=nearby end
    if #candidates == 0 or not self:canSpawnCash() then return end
    local node = candidates[self.rng:NextInteger(1, #candidates)]
    local id = HttpService:GenerateGUID(false)
    local drop = {Id = id, Position = cashPosition(node),
        Value = self.rng:NextInteger(c.Min, c.Max), Node = node, Expires = now + c.Lifetime}
    drops[id] = drop
    self.ctx:send(player, "MoneyAdd", {Id = id, Position = drop.Position, Value = drop.Value})
end

-- One nearby private guide drop when possible. Ordinary floor-cash pickups also
-- satisfy the lesson; an unused guide drop is removed when the lesson ends.
function Commerce:guideTarget(player)
    local root=U.root(player)
    if not root then return nil end
    local best,dist=nil,math.huge
    for _,drop in pairs(self.cash[player] or {}) do
        if drop.Expires>os.clock() and drop.Node:IsDescendantOf(workspace) then
            local distance=(root.Position-drop.Position).Magnitude
            if distance<dist then best,dist=drop.Node,distance end
        end
    end
    return best
end
function Commerce:clearGuideCash(player)
    for id,drop in pairs(self.cash[player] or {}) do
        if drop.Guide then self.cash[player][id]=nil self.ctx:send(player,"MoneyRemove",id) end
    end
end
function Commerce:ensureGuideCash(player)
    local ctx,c=self.ctx,self.ctx.config
    local data=ctx.profiles:get(player)
    local root=U.root(player)
    if not data or not root or data.Guide.Step~=2 or data.Guide.Paused or not c.Welcome.Enabled then return end
    local drops=self.cash[player] or {} self.cash[player]=drops
    local used,count={},0
    for id,drop in pairs(drops) do
        if drop.Expires<=os.clock() or not drop.Node:IsDescendantOf(workspace) then
            drops[id]=nil ctx:send(player,"MoneyRemove",id)
        else
            used[drop.Node]=true count+=1
            if drop.Guide then return end
        end
    end
    if count>=c.Money.CapPerPlayer or not U.integer(c.Welcome.IntroCash,1,100) then return end
    local selected,dist=nil,c.Welcome.TargetRadius
    for _,node in ipairs(self.spawns) do
        if not used[node] and node:IsDescendantOf(workspace) then
            local d=(node.Position-root.Position).Magnitude
            if d<dist and U.isClear(root.Position,node.Position,{player.Character,node}) then selected,dist=node,d end
        end
    end
    if not selected or not self:canSpawnCash() then return end
    local id=HttpService:GenerateGUID(false)
    local drop={Id=id,Guide=true,Node=selected,Position=cashPosition(selected),
        Value=c.Welcome.IntroCash,Expires=os.clock()+c.Money.Lifetime}
    drops[id]=drop
    ctx:send(player,"MoneyAdd",{Id=id,Position=drop.Position,Value=drop.Value})
end

function Commerce:syncCash(player)
    -- Ready can be repeated: initial seed only once per session. Never
    -- grant cash here; pickup still requires the owning player's GUID + range.
    local existing=self.cash[player]
    local live=false
    for _,drop in pairs(existing or {}) do
        if drop.Expires>os.clock() and drop.Node:IsDescendantOf(workspace) then live=true break end
    end
    if not self.seeded[player] and self.ctx.profiles:get(player) and U.root(player) then
        self.seeded[player]=true
        if not live then
            self:spawnCash(player)
        end
    end
    for id, drop in pairs(self.cash[player] or {}) do
        if drop.Expires > os.clock() and drop.Node:IsDescendantOf(workspace) then
            self.ctx:send(player, "MoneyAdd", {Id = id, Position = drop.Position, Value = drop.Value})
        end
    end
end

function Commerce:closeToCash(root,drop)
    local delta=root.Position-drop.Position
    local cfg=self.ctx.config.Money
    return delta.Y>=-1.5 and delta.Y<=(cfg.PickupVertical or 5.3)
        and delta.X*delta.X+delta.Z*delta.Z<=(cfg.PickupDistance or 2.75)^2
end
function Commerce:collectNearby()
    local now=os.clock()
    for p,drops in pairs(self.cash) do
        local root=U.root(p)
        if root and not U.isDown(p.Character) then
            for id,drop in pairs(drops) do
                if drop.Expires<=now or not drop.Node:IsDescendantOf(workspace) then
                    drops[id]=nil self.ctx:send(p,"MoneyRemove",id)
                elseif self:closeToCash(root,drop) then
                    self:collect(p,id)
                end
            end
        end
    end
end
function Commerce:collect(player, id)
    if not U.str(id) then return end
    local data = self.ctx.profiles:get(player)
    local drops = self.cash[player]
    local drop = drops and drops[id]
    local root = U.root(player)
    if not data or not root or U.isDown(player.Character) or not drop or drop.Expires <= os.clock()
        or not drop.Node:IsDescendantOf(workspace)
        or not self:closeToCash(root,drop)
        or not U.isClear(root.Position, drop.Position, {player.Character, drop.Node}) then return end
    if data.Money + drop.Value > self.ctx.config.MaxMoney then return end
    drops[id] = nil
    data.Money += drop.Value
    A.add(data,"FloorCash",1)
    self.ctx:send(player,"MoneyCollected",{Id=id,Position=drop.Position,Value=drop.Value})
    self.ctx:state(player)
    self.ctx:send(player,"FloorCash",drop.Value)
    if self.ctx.attendance then self.ctx.attendance:touch(player) end
    if self.ctx.welcome then self.ctx.welcome:cash(player) end
end

function Commerce:batchQuantity(player,npc,id,price,wanted)
    local ctx,c=self.ctx,self.ctx.config
    local data=ctx.profiles:get(player)
    if not data or not npc or not c.Items[id] or not U.integer(price,1,c.Booth.MaxPrice)
        or not U.integer(wanted,1,T.MaxDealerBatch) then return 0 end
    local stock=data.Inventory[id] or 0
    local spendable=ctx.npcs and ctx.npcs.spendable and ctx.npcs:spendable(npc,id) or npc.Budget
    return math.max(0,math.min(wanted,stock,math.floor(spendable/price),
        math.floor((c.MaxMoney-data.Money)/price),100-((npc.Owned and npc.Owned[id]) or 0)))
end
function Commerce:npcSale(player,npc,id,price,booth,quantity)
    local ctx,c=self.ctx,self.ctx.config
    quantity=quantity or 1
    local data=ctx.profiles:get(player)
    local item=c.Items[id]
    if not item or not data or ctx.assetReady and not ctx.assetReady(item) or not ctx.permits:canSell(data,id) or not U.integer(quantity,1,T.MaxDealerBatch)
        or self:batchQuantity(player,npc,id,price,quantity)~=quantity
        or not ctx.npcs:afford(npc,id,price,quantity) then return false end
    -- Fit a visual garment once; transfer the full validated lot atomically.
    if not ctx.npcs:purchase(npc,id,price,quantity) then return false end
    local total=price*quantity
    data.Inventory[id]-=quantity
    if data.Inventory[id]==0 then data.Inventory[id]=nil end
    data.Money+=total
    A.add(data,"NPCSale",quantity)
    if ctx.attendance then ctx.attendance:touch(player) end
    ctx:state(player)
    Feel.receipt(ctx,player,(booth and "Stand sale: " or "Sold ")..quantity.." × "..item.Name.." +$"..total)
    if not self:dealerOpen() then ctx.staff:report(player,"Selling merchandise after hours") end
    return true
end
function Commerce:sell(player,id)
    local ctx,c=self.ctx,self.ctx.config
    local wanted=1
    if type(id)=="table" then wanted=id.Quantity id=id.Id end
    if not U.integer(wanted,1,T.MaxDealerBatch) then return end
    local session=self.dealers[player]
    local d=ctx.profiles:get(player)
    if not d or not U.str(id) then return end
    if not session or session.Expires<os.clock() or not Counter.canUse(player,session.Part,c.InteractionDistance+2) then
        ctx:notice(player,"Visit a dealer first.") return
    end
    local item=c.Items[id]
    if not item or (d.Inventory[id] or 0)<1 then ctx:notice(player,"You don't own that item.") return end
    if not ctx.permits:canSell(d,id) then ctx:notice(player,"Apply for the merchandise permit first.") return end
    if ctx.clothing and not ctx.clothing:ready(item) then ctx:notice(player,"Clothing template unavailable. You keep your items.") return end
    local npc=ctx.npcs:buyer(session.NPC,session.Part,id,item.SellPrice)
    if not npc then ctx:notice(player,"No shopper wants or can afford that item right now.") return end
    local quantity=self:batchQuantity(player,npc,id,item.SellPrice,wanted)
    if quantity<1 or not self:npcSale(player,npc,id,item.SellPrice,false,quantity) then ctx:notice(player,"Sale unavailable.")
    else session.Expires=os.clock()+c.DeskSessionSeconds end
end
function Commerce:remove(p)
    self.seeded[p]=nil
    self.cash[p]=nil self.cooldowns[p]=nil self.dealers[p]=nil
end
return Commerce