-- Saved machine records and pure stock / pricing logic | v0.10.0
local U=require(script.Parent.Util)
local D={}
-- Hard save compatibility limits; gameplay caps may be lowered without deleting older stock.
local SAVE_MACHINES,SAVE_LINES,SAVE_STOCK,SAVE_PRICE=64,64,10000,100000000
function D.count(t)
    local n=0 for _ in pairs(t or {}) do n+=1 end return n
end
function D.stock(record)
    local n=0 for _,v in pairs(record.Listings) do n+=v.Stock end return n
end
function D.text(v,max)
    return type(v)=="string" and #v<=max and utf8.len(v)~=nil and not v:find("[%c]")
end
function D.hex(v)
    if type(v)~="string" or #v>7 then return nil end
    v=v:gsub("^#","")
    if #v==6 and v:match("^%x+$") then return v:upper() end
    return nil
end
function D.make(c,kind)
    return {Type=kind,Brand=c.Machines.Types[kind].Brand,Palette="cherry",Logo="none",BrandText="",Listings={},Sold=0,Revenue=0}
end
function D.clean(c,value)
    local out={}
    if type(value)~="table" then return out end
    local cfg=c.Machines
    for id,r in pairs(value) do
        if D.count(out)>=SAVE_MACHINES then break end
        if U.str(id) and type(r)=="table" and (r.Type=="Vending" or r.Type=="Claw") and cfg.Types[r.Type] then
            local x=D.make(c,r.Type)
            if cfg.Brands[r.Brand] then x.Brand=r.Brand end
            if cfg.Palettes[r.Palette] then x.Palette=r.Palette end
            if cfg.Logos[r.Logo] then x.Logo=r.Logo end
            local main,accent=D.hex(r.CustomMain),D.hex(r.CustomAccent)
            if main and accent then x.CustomMain=main x.CustomAccent=accent end
            if D.text(r.BrandText,cfg.BrandMaxBytes) then x.BrandText=r.BrandText end
            if U.integer(r.Sold,0,c.MaxMoney) then x.Sold=r.Sold end
            if U.integer(r.Revenue,0,c.MaxMoney) then x.Revenue=r.Revenue end
            -- Retain previous/unknown product IDs. They are not sellable until
            -- re-added to the catalogue, but owners can withdraw their stock.
            if type(r.Listings)=="table" then
                for key,v in pairs(r.Listings) do
                    if D.count(x.Listings)>=SAVE_LINES then break end
                    if U.str(key) and type(v)=="table" and U.integer(v.Price,1,SAVE_PRICE)
                        and U.integer(v.Stock,0,SAVE_STOCK) then x.Listings[key]={Price=v.Price,Stock=v.Stock} end
                end
            end
            out[id]=x
        end
    end
    return out
end
function D.product(c,record,id)
    if not U.str(id) then return nil end
    local product=c.Machines.Products[id]
    local item=c.Items[id]
    if not item or item.EarlyReward or item.AttendanceReward or item.AvatarReplica then return nil end
    if type(product)=="table" and product[record.Type]==true
        and U.integer(product.Suggested,1,c.Machines.MaxPrice) and U.integer(product.Demand,1,c.Machines.MaxPrice)
        and (product.Wholesale==nil or U.integer(product.Wholesale,1,c.Machines.MaxPrice)) then return product end
    -- Catalog merchandise already owned by the player; actual art/fit and
    -- selling permits are checked by Machines, not trusted from the client.
    if item.Template and (record.Type=="Vending" or record.Type=="Claw") then
        local price=item.ShopPrice or item.SellPrice
        if U.integer(price,1,c.Machines.MaxPrice) then return {Suggested=price,Demand=math.min(c.Machines.MaxPrice,math.ceil(price*1.3))} end
    end
end
function D.room(c,record,id,n)
    local spec=c.Machines.Types[record.Type]
    return U.integer(n,1,math.min(c.Machines.MaxStock,SAVE_STOCK)) and D.stock(record)+n<=math.min(spec.Capacity,SAVE_STOCK)
        and (record.Listings[id]~=nil or D.count(record.Listings)<math.min(spec.Listings,SAVE_LINES))
end
-- Deterministic fill-to-capacity quote. Existing listings (including sold-out
-- ones) are the assortment; never substitute a different product or price.
-- Non-wholesale products may use inventory only, declared in the quote.
function D.restockPlan(c,record,data,defaults,eligible)
    local spec=c.Machines.Types[record.Type]
    local free=math.max(0,math.min(spec.Capacity,SAVE_STOCK)-D.stock(record))
    local ids={}
    local existing=D.count(record.Listings)>0
    if existing then
        for id in pairs(record.Listings) do table.insert(ids,id) end
        table.sort(ids)
    else
        for _,id in ipairs(defaults or {}) do
            if #ids>=math.min(spec.Listings,SAVE_LINES) then break end
            if D.product(c,record,id) and eligible(id) then table.insert(ids,id) end
        end
    end
    local rows={}
    for _,id in ipairs(ids) do
        local product=D.product(c,record,id)
        local line=record.Listings[id]
        if product and eligible(id) then
            local supply=product.Wholesale and free or (data.Inventory[id] or 0)
            if supply>0 then
                table.insert(rows,{Id=id,Quantity=0,Initial=line and line.Stock or 0,
                    Price=line and line.Price or product.Suggested,UnitCost=product.Wholesale or 0,Supply=supply})
            end
        end
    end
    local plan={Quantity=0,Cost=0,FromInventory=0,Lines={}}
    -- Fill the least-stocked eligible lane first, preserving variety and
    -- respecting the actual per-machine capacity, not a per-product cap.
    while free>0 do
        local best
        for _,row in ipairs(rows) do
            if row.Quantity<row.Supply and (not best or row.Initial+row.Quantity<best.Initial+best.Quantity) then best=row end
        end
        if not best then break end
        best.Quantity+=1 free-=1 plan.Quantity+=1 plan.Cost+=best.UnitCost
        if best.UnitCost==0 then plan.FromInventory+=1 end
    end
    local signature={}
    for _,row in ipairs(rows) do
        if row.Quantity>0 then
            table.insert(plan.Lines,row)
            table.insert(signature,table.concat({row.Id,row.Initial,row.Price,row.UnitCost,row.Quantity},":"))
        end
    end
    plan.Signature=table.concat(signature,"|")
    return plan
end
-- One paid-but-not-yet-collected physical delivery per account. This
-- reservation is included in the same saved snapshot as debit/owner credit.
function D.cleanPending(value)
    if type(value)=="table" and U.str(value.Token) and U.str(value.Item) then
        return {Token=value.Token,Item=value.Item}
    end
end
function D.reserve(data,id,token)
    if data.PendingVending then return false end
    data.PendingVending={Token=token,Item=id}
    return true
end
function D.claim(c,data,token)
    local q=data.PendingVending
    if not q or q.Token~=token or not c.Items[q.Item] then return nil end
    if (data.Inventory[q.Item] or 0)>=c.MaxItemCount then return nil end
    data.Inventory[q.Item]=(data.Inventory[q.Item] or 0)+1
    data.PendingVending=nil
    return q.Item
end
function D.stats(c,record,price)
    record.Sold=math.min(c.MaxMoney,record.Sold+1)
    record.Revenue=math.min(c.MaxMoney,record.Revenue+price)
end
return D
-- Worst Convention Ever v1.1.40
