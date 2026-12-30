-- Durable paid receipt ledger and avatar-production limits | v0.10.0
local U=require(script.Parent.Util)
local D={}
D.MaxReceipts=20000 -- never prune acknowledged IDs; migrate before reaching this cap
D.MaxReserve=1000000000000
function D.clean(data,old)
    local v=type(old)=="table" and old.Monetization
    local m={Receipts={},Reserve=0,CopyDay=0,Copies=0}
    if type(v)=="table" then
        if type(v.StaffOn)=="boolean" then m.StaffOn=v.StaffOn end
        if U.integer(v.Reserve,0,D.MaxReserve) then m.Reserve=v.Reserve
        elseif v.Reserve~=nil then m.Invalid=true end
        if type(v.Receipts)=="table" then
            for id,product in pairs(v.Receipts) do
                if U.str(id) and U.integer(product,1,9007199254740991) then m.Receipts[id]=product
                else m.Invalid=true end
            end
        elseif v.Receipts~=nil then m.Invalid=true end
        if v.Invalid then m.Invalid=true end
        if U.integer(v.CopyDay,0,10000000) then m.CopyDay=v.CopyDay end
        if U.integer(v.Copies,0,1000000) then m.Copies=v.Copies end
    elseif v~=nil and v~=false then m.Invalid=true end
    data.Monetization=m
end
function D.count(m)
    local n=0 for _ in pairs(m.Receipts) do n+=1 end return n
end
function D.room(data,amount)
    local m=data.Monetization
    return not m.Invalid and D.count(m)<D.MaxReceipts and m.Reserve+amount<=D.MaxReserve
end
function D.release(data,c)
    if data.Monetization.Invalid then return 0 end
    local n=math.min(data.Monetization.Reserve,c.MaxMoney-data.Money)
    data.Money+=n data.Monetization.Reserve-=n
    return n
end
function D.credit(data,c,id,product,amount)
    local m=data.Monetization
    if m.Invalid or not U.str(id) or not U.integer(product,1,9007199254740991)
        or not U.integer(amount,1,c.MaxMoney) then return false end
    if m.Receipts[id] then return m.Receipts[id]==product,false end
    if not D.room(data,amount) then return false end
    m.Receipts[id]=product m.Reserve+=amount
    D.release(data,c)
    return true,true
end
function D.copy(data,c,itemId,cost,limit,day)
    local m=data.Monetization
    local item=c.Items[itemId]
    if m.Invalid or not item or item.AvatarReplica~=true or not U.integer(cost,1,c.MaxMoney)
        or not U.integer(limit,1,1000) or not U.integer(day,0,10000000) then return false,"Invalid merchandise." end
    if day<m.CopyDay then return false,"Production clock unavailable." end
    local used=day==m.CopyDay and m.Copies or 0
    if used>=limit then return false,"Today's production limit reached." end
    if data.Money<cost or (data.Inventory[itemId] or 0)>=c.MaxItemCount then return false,"Insufficient cash or inventory space." end
    data.Money-=cost data.Inventory[itemId]=(data.Inventory[itemId] or 0)+1
    m.CopyDay=day m.Copies=used+1
    return true
end
return D
