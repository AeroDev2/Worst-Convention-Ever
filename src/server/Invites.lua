-- v1.1.29 | Native Roblox referrals. No client remote can submit a reward.
-- Guest claim -> host ledger -> profile import. Each operation is retry-safe.
local Players=game:GetService("Players")
local DSS=game:GetService("DataStoreService")
local RunService=game:GetService("RunService")
local L=require(script.Parent.InviteLedger)
local I={}
I.__index=I
function I.new(ctx)
    return setmetatable({ctx=ctx,cfg=ctx.config.Invites,live={},studio=RunService:IsStudio()},I)
end
function I:storage()
    -- Studio simulations are not real referrals. Never touch live data from
    -- a playtest, and never invent a reward for a synthetic test player.
    if self.studio or not self.ctx.profiles.persistent or not self.cfg.Enabled then return nil end
    if not self.store then
        local name=self.cfg.StoreName
        if type(name)~="string" or name=="" or name==self.ctx.config.DataStoreName
            or name==self.ctx.config.TradeJournalName or name==self.ctx.config.StudioDataStoreName
            or name==self.ctx.config.StudioTradeJournalName then return nil end
        self.store=DSS:GetDataStore(name)
    end
    return self.store
end
function I:warnOnce(err)
    if self.warned then return end
    self.warned=true
    warn("[WCE Invites] Referral storage unavailable; will retry: "..tostring(err))
end
function I:join(p)
    if not self.cfg.Enabled or self.studio or not L.validId(p.UserId) then return end
    local d=self.ctx.profiles:get(p)
    if not d or not d.InviteRewards then return end
    local r=d.InviteRewards
    -- ReferredByPlayerId is the platform referral attribution, not a
    -- player-supplied LaunchData string, join URL parameter or RemoteEvent.
    if not r.GuestSettled and r.Referrer==0 then
        local ok,joinData=pcall(p.GetJoinData,p)
        local id=ok and type(joinData)=="table" and joinData.ReferredByPlayerId
        if L.validId(id) and id~=p.UserId then r.Referrer=id r.Seconds=0 end
    end
    self.live[p]={NextGuest=0,NextHost=0,GuestChecked=r.GuestSettled,GuestBusy=false,HostBusy=false}
end
function I:remove(p) self.live[p]=nil end
function I:notifyPay(p,amount)
    if amount<=0 then return end
    self.ctx:state(p)
    self.ctx:notice(p,"Friend referral reward: +$"..amount)
end
function I:apply(p,ledger)
    local total,count=L.total(ledger)
    if total==nil then return false end
    local d=self.ctx.profiles:get(p)
    if not d or not d.InviteRewards then return false end
    local cash=L.apply(d,total,count,self.ctx.config.MaxMoney)
    self:notifyPay(p,cash)
    return true
end
function I:syncHost(p,r)
    if r.HostBusy then return end
    r.HostBusy=true r.NextHost=os.clock()+self.cfg.SyncSeconds
    task.spawn(function()
        local ok,err=pcall(function()
            local store=self:storage()
            if not store then return end
            local result=store:GetAsync("host_"..p.UserId)
            if self.live[p]==r and p.Parent==Players then
                if not self:apply(p,result) then r.NextHost=os.clock()+self.cfg.RetrySeconds end
            end
        end)
        r.HostBusy=false
        if not ok then r.NextHost=os.clock()+self.cfg.RetrySeconds self:warnOnce(err) end
    end)
end
function I:syncGuest(p,r,eligible,referrer)
    if r.GuestBusy then return end
    r.GuestBusy=true r.NextGuest=os.clock()+self.cfg.RetrySeconds
    local guest=p.UserId
    task.spawn(function()
        local ok,err=pcall(function()
            local store=self:storage()
            if not store then return end
            local key="guest_"..guest
            local claim
            if eligible then
                claim=store:UpdateAsync(key,function(old)
                    return L.claim(old,guest,referrer,self.cfg.Cash)
                end)
            else
                -- Recover a claim reserved before a server stopped, even if
                -- the guest returned via an ordinary join instead of invite.
                claim=store:GetAsync(key)
                if claim==nil then r.GuestChecked=true return end
            end
            if not L.validClaim(claim,guest) then error("invalid referral claim") end
            if not claim.Done then
                local host=claim.Inviter
                local ledger=store:UpdateAsync("host_"..host,function(old)
                    return L.credit(old,guest,claim,self.cfg.MaxRewarded)
                end)
                local _,count=L.total(ledger)
                if not count or ledger==nil then error("referral ledger not confirmed") end
                -- A full ledger is an intentional reward limit, not a lost
                -- transfer. Otherwise the guest's unique entry must exist.
                if not ledger.Entries[tostring(guest)] and count<self.cfg.MaxRewarded then
                    error("referral credit not confirmed")
                end
                local inviter=Players:GetPlayerByUserId(host)
                if inviter and inviter.Parent==Players then self:apply(inviter,ledger) end
                -- If this write fails, the next attempt sees the same host
                -- entry and cannot add money again.
                local done=store:UpdateAsync(key,function(old)
                    return L.complete(old,guest,claim)
                end)
                if not L.validClaim(done,guest) or not done.Done then error("referral completion not confirmed") end
            end
            r.GuestChecked=true
            local data=self.ctx.profiles:get(p)
            if self.live[p]==r and data and data.InviteRewards then
                data.InviteRewards.GuestSettled=true
                data.InviteRewards.Referrer=claim.Inviter
            end
        end)
        r.GuestBusy=false
        if not ok then self:warnOnce(err) end
    end)
end
function I:sample(p,elapsed)
    local r=self.live[p]
    local data=self.ctx.profiles:get(p)
    if not r or not data or not data.InviteRewards then return end
    local d=data.InviteRewards
    if not d.GuestSettled and L.validId(d.Referrer) and d.Referrer~=p.UserId
        and type(elapsed)=="number" and elapsed%1==0 and elapsed>0 and elapsed<=15 then
        d.Seconds=math.min(self.cfg.ActiveSeconds,d.Seconds+elapsed)
    end
    local now=os.clock()
    local eligible=L.validId(d.Referrer) and d.Referrer~=p.UserId and d.Seconds>=self.cfg.ActiveSeconds
    if not d.GuestSettled and now>=r.NextGuest and (eligible or not r.GuestChecked) then
        self:syncGuest(p,r,eligible,d.Referrer)
    end
    if now>=r.NextHost then self:syncHost(p,r) end
    -- Earned credit remains in the profile when its wallet is at the cap.
    self:notifyPay(p,L.pay(data,self.ctx.config.MaxMoney))
end
return I
