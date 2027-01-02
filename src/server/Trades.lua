-- Consent-based gifts, barter, sales and booth checkout | v0.10.0
local Players=game:GetService("Players")
local HttpService=game:GetService("HttpService")
local U=require(script.Parent.Util)
local A=require(script.Parent.AchievementData)
local Feel=require(script.Parent.TransactionFeel)
local Trades={}
Trades.__index=Trades
function Trades.new(ctx)
    local self=setmetatable({ctx=ctx,offers={}},Trades)
    task.spawn(function()
        while true do
            task.wait(2)
            for target,o in pairs(self.offers) do
                if o.Expires<=os.clock() then self:cancel(target,o,"Offer expired.") end
            end
        end
    end)
    return self
end
function Trades:enabled(p)
    return self.ctx.profiles:peerAllowed() and (not p or not self.ctx.monetization or self.ctx.monetization:canPeer(p))
end
function Trades:near(a,b)
    local x,y=U.root(a),U.root(b)
    return x and y and (x.Position-y.Position).Magnitude<=self.ctx.config.PeerDistance
        and U.isClear(x.Position,y.Position,{a.Character,b.Character})
end
function Trades:parse(t)
    local c=self.ctx.config
    if type(t)~="table" or not U.integer(t.Cash,0,c.MaxTradeCash) or type(t.Items)~="table" then return nil end
    local result={Cash=t.Cash,Items={}}
    local n=0
    for id,count in pairs(t.Items) do
        n+=1
        if n>c.TradeMaxLines or not U.str(id) or not c.Items[id] or (c.Items[id].EarlyReward or c.Items[id].AttendanceReward) or not U.integer(count,1,c.MaxTradeQuantity) then return nil end
        result.Items[id]=count
    end
    return result
end
function Trades:plan(a,b,give,want)
    local ctx,c=self.ctx,self.ctx.config
    local x,y=ctx.profiles:get(a),ctx.profiles:get(b)
    if ctx.panels and (ctx.panels.hosts[a] or ctx.panels.hosts[b]) then return nil,nil,"Finish hosting the panel before trading." end
    if ctx.jobs and (ctx.jobs.shifts[a] or ctx.jobs.shifts[b]) then return nil,nil,"End the work shift before trading." end
    -- Re-validate trusted callers too (including booth checkout).
    give,want=self:parse(give),self:parse(want)
    if not give or not want then return nil,nil,"Invalid or account-bound trade contents." end
    if not self:enabled(a) or not self:enabled(b) then return nil,nil,"Player transfers are unavailable for one participant." end
    if not x or not y or a==b then return nil,nil,"Accounts unavailable." end
    if give.Cash>0 and want.Cash>0 then return nil,nil,"Use one direction of cash." end
    if give.Cash==0 and want.Cash==0 and not next(give.Items) and not next(want.Items) then return nil,nil,"Empty offer." end
    if x.Money<give.Cash or y.Money<want.Cash then return nil,nil,"Not enough cash." end
    for id,count in pairs(give.Items) do
        if (x.Inventory[id] or 0)<count then return nil,nil,"Offered inventory changed." end
        if want.Cash>0 and not ctx.permits:canSell(x,id) then return nil,nil,"Seller needs a permit." end
    end
    for id,count in pairs(want.Items) do
        if (y.Inventory[id] or 0)<count then return nil,nil,"Requested inventory unavailable." end
        if give.Cash>0 and not ctx.permits:canSell(y,id) then return nil,nil,"Seller needs a permit." end
    end
    local ax,by=ctx.profiles:clean(x),ctx.profiles:clean(y)
    ax.Money=x.Money-give.Cash+want.Cash
    by.Money=y.Money-want.Cash+give.Cash
    if ax.Money>c.MaxMoney or by.Money>c.MaxMoney then return nil,nil,"Wallet capacity exceeded." end
    for id,count in pairs(give.Items) do ax.Inventory[id]=(ax.Inventory[id] or 0)-count by.Inventory[id]=(by.Inventory[id] or 0)+count end
    for id,count in pairs(want.Items) do by.Inventory[id]=(by.Inventory[id] or 0)-count ax.Inventory[id]=(ax.Inventory[id] or 0)+count end
    for _,d in ipairs({ax,by}) do
        for id,n in pairs(d.Inventory) do
            if n>c.MaxItemCount or n<0 then return nil,nil,"Inventory capacity exceeded." end
            if n==0 then d.Inventory[id]=nil end
        end
    end
    return ax,by
end
function Trades:execute(a,b,give,want)
    if not self:enabled() then return false,"Persistent trading awaits published-place validation." end
    local x,y,reason=self:plan(a,b,give,want)
    if not x then return false,reason end
    A.add(x,"Trade",1) A.add(y,"Trade",1)
    local ok,msg=self.ctx.profiles:transaction(a,b,x,y)
    if ok and self.ctx.attendance then self.ctx.attendance:touch(a) self.ctx.attendance:touch(b) end
    self.ctx:state(a) self.ctx:state(b)
    return ok,msg
end
function Trades:offer(a,userId,giveRaw,wantRaw)
    local ctx=self.ctx
    if not self:enabled(a) then ctx:notice(a,"Player transfers are disabled or unavailable for your account.") return end
    if not U.integer(userId,-9007199254740991,9007199254740991) or userId==0 then return end
    local b=Players:GetPlayerByUserId(userId)
    local give,want=self:parse(giveRaw),self:parse(wantRaw)
    if not b or b==a or not give or not want or not self:near(a,b) then ctx:notice(a,"Choose a nearby player and valid terms.") return end
    local x,_,reason=self:plan(a,b,give,want)
    if not x then ctx:notice(a,reason) return end
    for target,o in pairs(self.offers) do
        if target==a or target==b or o.From==a or o.From==b then ctx:notice(a,"One participant is already negotiating.") return end
    end
    local o={Id=HttpService:GenerateGUID(false),From=a,Give=give,Want=want,Expires=os.clock()+ctx.config.PeerOfferSeconds}
    self.offers[b]=o
    ctx:send(b,"TradeOffer",{Id=o.Id,Sender=a.DisplayName,Give=give,Want=want})
    ctx:notice(a,"Offer sent to "..b.DisplayName)
end
function Trades:cancel(b,o,message)
    if self.offers[b]~=o then return end
    self.offers[b]=nil
    self.ctx:send(b,"TradeClosed",o.Id)
    self.ctx:notice(o.From,message)
end
function Trades:reply(b,id,accept)
    local o=self.offers[b]
    if not o or o.Id~=id or type(accept)~="boolean" then return end
    self.offers[b]=nil self.ctx:send(b,"TradeClosed",id)
    if not accept then self.ctx:notice(o.From,"Offer declined.") return end
    if o.Expires<=os.clock() or not self:near(o.From,b) then self.ctx:notice(b,"Offer expired or player moved away.") return end
    local ok,msg=self:execute(o.From,b,o.Give,o.Want)
    if ok then
        Feel.receipt(self.ctx,b,"Exchange completed.")
        Feel.receipt(self.ctx,o.From,"Exchange completed.")
    else
        self.ctx:notice(b,msg) self.ctx:notice(o.From,msg)
    end
end
function Trades:remove(p)
    for target,o in pairs(self.offers) do
        if target==p or o.From==p then self:cancel(target,o,"Player left.") end
    end
end
return Trades
