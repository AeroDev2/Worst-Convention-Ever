-- Pure server-side achievement progress and reward entitlement logic | v0.10.0
local U=require(script.Parent.Util)
local A={}
local MAX=100000000
local function bounded(source,maxKeys,maxValue)
    local result={}
    local n=0
    if type(source)~="table" then return result end
    for k,v in pairs(source) do
        if n>=maxKeys then break end
        if U.str(k) and U.integer(v,1,maxValue) then result[k]=v n+=1 end
    end
    return result
end
function A.clean(data,old)
    old=type(old)=="table" and old or {}
    data.Achievements=bounded(old.Achievements,128,MAX)
    data.BadgeDelivered=bounded(old.BadgeDelivered,128,9007199254740991)
    data.EarlyRewards=bounded(old.EarlyRewards,128,MAX)
    data.LaunchRank=U.integer(old.LaunchRank,0,5000) and old.LaunchRank or nil
    if data.LaunchRank and data.LaunchRank>0 and (old.LaunchTier=="First100" or old.LaunchTier=="Next1000") then
        data.LaunchTier=old.LaunchTier
    end
    data.PeakWallet=math.max(data.Money or 0,U.integer(old.PeakWallet,0,MAX) and old.PeakWallet or 0)
end
function A.add(data,event,n)
    if not data or not U.str(event) or not U.integer(n,1,10000) then return false end
    data.Achievements=data.Achievements or {}
    local old=data.Achievements[event]
    if not old then
        local count=0 for _ in pairs(data.Achievements) do count+=1 end
        if count>=128 then return false end
    end
    data.Achievements[event]=math.min(MAX,(old or 0)+n)
    return true
end
function A.peak(data)
    if data then data.PeakWallet=math.max(data.PeakWallet or 0,data.Money or 0) end
end
function A.tier(data,early)
    local rank=data and data.LaunchRank
    if not U.integer(rank,1,5000) then return nil end
    -- Assigned at the global registration commit; changing config cannot re-tier an account.
    if data.LaunchTier=="First100" or data.LaunchTier=="Next1000" then return data.LaunchTier end
    return nil
end
function A.eligible(data,definition,early)
    if not data then return false end
    if definition.Kind=="Early" then local tier=A.tier(data,early) return tier~=nil and tier==definition.Tier end
    if definition.Kind=="Attendance" then return (data.Attendance and data.Attendance.Days or 0)>=(definition.Goal or 1) end
    if definition.Kind=="Hotel" then return data.OwnsHotel==true end
    if definition.Kind=="Permit" then
        for _,permit in pairs(data.Permits or {}) do if permit=="Granted" then return true end end return false
    end
    if definition.Kind=="Decoration" then
        return next(data.Furnishings or {})~=nil or ((data.Achievements or {}).Decoration or 0)>0
    end
    if definition.Kind=="Wardrobe" then
        local appearance=data.Appearance or {}
        return next(appearance.Wearing or {})~=nil or (appearance.BodyColor~=nil and appearance.BodyColor~="Native")
            or ((data.Achievements or {}).Wardrobe or 0)>0
    end
    if definition.Kind=="Machine" then return next(data.Machines or {})~=nil end
    if definition.Kind=="MachineSales" then
        local sales=0 for _,m in pairs(data.Machines or {}) do sales+=m.Sold or 0 end
        return sales>=(definition.Goal or 1)
    end
    if definition.Kind=="Wallet" then return math.max(data.Money or 0,data.PeakWallet or 0)>=(definition.Goal or 1) end
    return U.str(definition.Event) and ((data.Achievements or {})[definition.Event] or 0)>=(definition.Goal or 1)
end
-- A reward's item ID is its stable claim key; never use it for a different reward.
-- Claim + inventory mutation share the same profile snapshot and have no yield.
function A.grant(data,config,early)
    local tier=A.tier(data,early)
    if not tier then return {} end
    local granted={}
    data.EarlyRewards=data.EarlyRewards or {}
    local claims=0 for _ in pairs(data.EarlyRewards) do claims+=1 end
    local rewards=type(early.Rewards)=="table" and early.Rewards[tier]
    if type(rewards)~="table" then return granted end
    for _,reward in ipairs(rewards) do
        local id,n=type(reward)=="table" and reward.Item,type(reward)=="table" and reward.Count
        local item=U.str(id) and config.Items[id]
        if claims<128 and item and item.EarlyReward==true and U.integer(n,1,config.MaxItemCount)
            and not data.EarlyRewards[id] and (data.Inventory[id] or 0)+n<=config.MaxItemCount then
            data.Inventory[id]=(data.Inventory[id] or 0)+n
            data.EarlyRewards[id]=n claims+=1
            table.insert(granted,{Item=id,Count=n})
        end
    end
    return granted
end
return A
