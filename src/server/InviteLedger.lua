-- v1.1.29 | Pure referral ledger operations. Keys are server-derived user IDs.
local L={}
local MAX_ID=9007199254740991
local MAX_ENTRIES=1000
local function integer(v,lo,hi)
    return type(v)=="number" and v==v and v%1==0 and v>=lo and v<=hi
end
function L.validId(v) return integer(v,1,MAX_ID) end
function L.validClaim(value,guest)
    return type(value)=="table" and L.validId(value.Inviter) and value.Inviter~=guest
        and integer(value.Cash,1,1000000) and type(value.Done)=="boolean"
end
function L.claim(old,guest,inviter,cash)
    if old~=nil then
        if L.validClaim(old,guest) then return old end
        return nil -- fail closed; never overwrite an uncertain claim
    end
    if not L.validId(guest) or not L.validId(inviter) or guest==inviter
        or not integer(cash,1,1000000) then return nil end
    return {Inviter=inviter,Cash=cash,Done=false}
end
function L.total(old)
    if old==nil then return 0,0 end
    if type(old)~="table" or type(old.Entries)~="table" then return nil end
    local sum,count=0,0
    for key,cash in pairs(old.Entries) do
        local id=type(key)=="string" and tonumber(key)
        if not L.validId(id) or tostring(id)~=key or not integer(cash,1,1000000) then return nil end
        count+=1 sum+=cash
        if count>MAX_ENTRIES then return nil end
    end
    return sum,count
end
function L.credit(old,guest,claim,cap)
    if not L.validId(guest) or not L.validClaim(claim,guest) or not integer(cap,1,MAX_ENTRIES) then return nil end
    local total,count=L.total(old)
    if total==nil then return nil end
    if not old then old={Entries={}} end
    local key=tostring(guest)
    -- UpdateAsync can rerun this transform. Existing entries are immutable;
    -- no duplicate money is added even if completion was interrupted.
    if old.Entries[key] or count>=cap then return old end
    old.Entries[key]=claim.Cash
    return old
end
function L.complete(old,guest,claim)
    if not L.validClaim(old,guest) or not L.validClaim(claim,guest)
        or old.Inviter~=claim.Inviter or old.Cash~=claim.Cash then return nil end
    old.Done=true
    return old
end
function L.apply(data,total,count,maxMoney)
    if not integer(total,0,1000000000) or not integer(count,0,MAX_ENTRIES) then return 0 end
    local r=data.InviteRewards
    if total>r.Credited then
        r.Pending+=total-r.Credited
        r.Credited=total
    end
    r.Count=math.max(r.Count,count)
    return L.pay(data,maxMoney)
end
function L.pay(data,maxMoney)
    local r=data.InviteRewards
    local cash=math.max(0,math.min(r.Pending,maxMoney-data.Money))
    if cash>0 then data.Money+=cash r.Pending-=cash end
    return cash
end
return L
