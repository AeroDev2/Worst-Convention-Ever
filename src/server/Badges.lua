-- Server-only Roblox achievement awards + deferred launch gifts | v0.10.0
local Players=game:GetService("Players")
local RunService=game:GetService("RunService")
local DataStoreService=game:GetService("DataStoreService")
local BadgeService=game:GetService("BadgeService")
local U=require(script.Parent.Util)
local A=require(script.Parent.AchievementData)
local R=require(script.Parent.EarlyRoster)
local Badges={}
Badges.__index=Badges
local function sorted(t)
    local out={} for k in pairs(t) do table.insert(out,k) end table.sort(out) return out
end
function Badges.new(ctx,catalog)
    local self=setmetatable({ctx=ctx,catalog=catalog,definitions={},queue={},pending={},retry={},info={},cursor=0,studio=RunService:IsStudio()},Badges)
    local ids={}
    for _,key in ipairs(sorted(catalog.Definitions)) do
        local def=catalog.Definitions[key]
        if U.str(key) and type(def)=="table" and U.integer(def.Id,1,9007199254740991) then
            if ids[def.Id] then U.warn("Duplicate badge ID for "..key.."; ignoring duplicate")
            else ids[def.Id]=true table.insert(self.definitions,{Key=key,Def=def}) end
        elseif type(def)~="table" or def.Id~=0 then U.warn("Invalid badge ID for "..tostring(key)) end
    end
    if catalog.Early.Enabled and not self.studio and ctx.profiles.persistent then
        if R.validConfig(catalog.Early) then
            self.roster=R.new(catalog.Early,DataStoreService:GetDataStore(catalog.Early.StoreName))
        else U.warn("Launch registry disabled because its configuration is invalid") end
    end
    task.spawn(function()
        while not ctx.profiles.closing do task.wait(0.5) self:rosterStep() end
    end)
    task.spawn(function()
        while not ctx.profiles.closing do task.wait(math.max(1,catalog.AwardInterval)) self:awardStep() end
    end)
    return self
end
function Badges:join(p)
    local data=self.ctx.profiles:get(p)
    if not data then return end
    if ((data.Achievements or {}).Join or 0)==0 then A.add(data,"Join",1) end
    A.peak(data)
    -- Disabling registration does not revoke existing legitimate entitlements.
    if self.roster and (data.LaunchRank==nil or (data.LaunchRank>0 and not data.LaunchTier)) and not self.pending[p.UserId] and p.UserId>0 then
        local job={UserId=p.UserId,NextAt=0,Tries=0}
        self.pending[p.UserId]=job table.insert(self.queue,job)
    end
end
function Badges:rosterStep()
    if not self.roster or self.ctx.profiles.closing then return end
    local t=os.clock()
    for i,j in ipairs(self.queue) do
        if t>=j.NextAt then
            if j.Rank==nil then
                local rank,reason=self.roster:register(j.UserId)
                if rank==nil then
                    j.Tries+=1 j.NextAt=os.clock()+math.min(60,2^math.min(j.Tries,6))
                    if j.Tries==1 or j.Tries%5==0 then U.warn("Launch registration pending: "..tostring(reason)) end
                else j.Rank=rank end
            end
            local p=Players:GetPlayerByUserId(j.UserId)
            local data=p and self.ctx.profiles:get(p)
            if j.Rank~=nil and data then
                if data.LaunchRank==nil or (data.LaunchRank>0 and not data.LaunchTier) then
                    data.LaunchRank=j.Rank
                    if j.Rank>0 then
                        data.LaunchTier=j.Rank<=self.catalog.Early.FirstLimit and "First100" or "Next1000"
                        self.ctx:notice(p,"Thank you for being registered launch player #"..j.Rank.."!")
                    end
                end
            end
            if (j.Rank~=nil and (data or not p)) or (not p and j.Tries>=6) then
                table.remove(self.queue,i) self.pending[j.UserId]=nil
            elseif j.Rank~=nil then j.NextAt=os.clock()+2 end
            return -- one global request at a time per server
        end
    end
end
function Badges:award(p,key,def)
    if p.Parent~=Players or not self.ctx.profiles:get(p) then return false end
    local id=def.Id
    local ok,owned=pcall(function() return BadgeService:UserHasBadgeAsync(p.UserId,id) end)
    if not ok then return false end
    local newly=false
    if not owned then
        local info=self.info[id]
        if not info or info.Until<os.clock() then
            local good,result=pcall(function() return BadgeService:GetBadgeInfoAsync(id) end)
            if not good or type(result)~="table" then return false end
            info={Enabled=result.IsEnabled==true,Until=os.clock()+60} self.info[id]=info
        end
        if not info.Enabled or p.Parent~=Players or not self.ctx.profiles:get(p) then return false end
        local good,result=pcall(function() return BadgeService:AwardBadgeAsync(p.UserId,id) end)
        if not good then return false end
        newly=result==true
        if not newly then
            local checked,has=pcall(function() return BadgeService:UserHasBadgeAsync(p.UserId,id) end)
            if not checked or not has then return false end
        end
    end
    -- Profile may have been swapped by a trade or gone offline while APIs yielded.
    -- Re-read it; if unavailable, next attempt reconciles platform ownership.
    local fresh=self.ctx.profiles:get(p)
    if not fresh then return false end
    fresh.BadgeDelivered=fresh.BadgeDelivered or {}
    fresh.BadgeDelivered[key]=id
    if newly then self.ctx:notice(p,"Badge earned: "..def.Name) end
    return true
end
function Badges:awardStep()
    if self.ctx.profiles.closing then return end
    local players=Players:GetPlayers()
    local count=#players
    if count==0 then return end
    for _,p in ipairs(players) do
        local data=self.ctx.profiles:get(p)
        if data then
            A.peak(data)
            -- Never make real launch gifts/awards from Studio, even if SaveInStudio is enabled.
            if not self.studio then
                local gifts=A.grant(data,self.ctx.config,self.catalog.Early)
                if #gifts>0 then
                    self.ctx:state(p)
                    self.ctx:notice(p,"Thank you for being here early! Exclusive gift added to inventory.")
                end
            end
        end
    end
    if not self.catalog.EnableRobloxAwards or self.studio then return end
    local t=os.clock()
    for offset=1,count do
        local index=(self.cursor+offset-1)%count+1
        local p=players[index]
        local data=self.ctx.profiles:get(p)
        if data then
            local retry=self.retry[p] or {} self.retry[p]=retry
            for _,entry in ipairs(self.definitions) do
                local key,def=entry.Key,entry.Def
                if (data.BadgeDelivered or {})[key]~=def.Id and (retry[key] or 0)<=t and A.eligible(data,def,self.catalog.Early) then
                    self.cursor=index
                    if self:award(p,key,def) then retry[key]=nil
                    else
                        if p.Parent==Players then retry[key]=os.clock()+math.max(15,self.catalog.RetrySeconds) end
                        U.warn("Badge "..key.." could not be confirmed; retry scheduled")
                    end
                    return
                end
            end
        end
    end
end
function Badges:remove(p)
    self.retry[p]=nil
    -- The bounded roster entry can complete after a disconnect. Rejoining recovers rank.
end
return Badges
