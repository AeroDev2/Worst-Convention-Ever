-- WCE v1.0.8 | Shared server rules for category space and session rentals.
local R={}
function R.category(item)
    if not item then return "Other" end
    if item.StandCategory then return item.StandCategory end
    if item.WearSlot=="Shirt" or item.WearSlot=="Pants" or item.Category=="Shirt" or item.Category=="Pants" then return "Clothing" end
    return item.Category or item.WearSlot or "Other"
end
function R.slots(s) return s.Large and 2 or 1 end
function R.fee(cfg,s) return s.Large and (cfg.Booth.LargeRentalPrice or 80) or 0 end
function R.categories(cfg,s)
    local groups={}
    for id in pairs(s.Listings) do
        local item=cfg.Items[id]
        if item then
            local cat=R.category(item)
            groups[cat]=(groups[cat] or 0)+1
        end
    end
    return groups
end
function R.order(cfg,s)
    local list={}
    for category in pairs(R.categories(cfg,s)) do table.insert(list,category) end
    table.sort(list,function(a,b)
        if a=="Clothing" then return b~="Clothing" end
        if b=="Clothing" then return false end
        return a<b
    end)
    return list
end
-- A rental can transfer at the same table size or downgrade without a fee.
-- An upgrade pays only the new large-table rental. The old fee is not refunded.
-- Explicit selection is required before delisting a second category.
function R.movePlan(cfg,old,destination,keep)
    local fee=destination.Large and not old.Large and R.fee(cfg,destination) or 0
    local categories=R.order(cfg,old)
    local choices=#categories>R.slots(destination) and categories or {}
    if #choices>0 and (type(keep)~="string" or not table.find(choices,keep)) then return {Fee=fee,Choices=choices} end
    local listings={}
    for id,price in pairs(old.Listings) do
        if #choices==0 or R.category(cfg.Items[id])==keep then listings[id]=price end
    end
    return {Fee=fee,Choices=choices,Listings=listings,Keep=#choices>0 and keep or nil}
end
function R.categorySlotFull(cfg,s,cat,groups)
    groups=groups or R.categories(cfg,s)
    if groups[cat] then return false end
    local n=0 for _ in pairs(groups) do n+=1 end
    return n>=R.slots(s)
end
function R.rentalKey(s)
    return tostring(s.Id)..":"..tostring(s.RentalSerial or 0)
end
function R.block(cfg,s,id)
    if s.Listings[id] then return nil end
    local cat=R.category(cfg.Items[id])
    local groups=R.categories(cfg,s)
    if (groups[cat] or 0)>=(cfg.Booth.MaxListings or 10) then return "This category is full" end
    if R.categorySlotFull(cfg,s,cat,groups) then return "No free category slot — switch categories" end
end
return R
