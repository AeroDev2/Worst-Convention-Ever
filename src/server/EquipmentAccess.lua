-- v1.1.16 | Personal equipment is a permission, not a unit of merchandise.
local E={}
local consumables={Soda=true,Fish=true,Potion=true,Grenade=true}
function E.consumable(item) return item~=nil and consumables[item.GearKind]==true end
function E.durable(item) return item~=nil and (item.WearSlot~=nil or item.GearKind~=nil and not E.consumable(item)) end
function E.remember(data,c)
    data.EquipmentAccess=data.EquipmentAccess or {}
    for id,n in pairs(data.Inventory or {}) do
        if n>0 and E.durable(c.Items[id]) then data.EquipmentAccess[id]=true end
    end
    for _,id in pairs(data.Appearance and data.Appearance.Wearing or {}) do
        if E.durable(c.Items[id]) then data.EquipmentAccess[id]=true end
    end
end
function E.canUse(data,c,id)
    local item=c.Items[id]
    if not data or not item or not (E.durable(item) or E.consumable(item)) then return false end
    local owned=(data.Inventory[id] or 0)>0
    if E.consumable(item) then return owned end
    if owned or data.EquipmentAccess and data.EquipmentAccess[id] then return true end
    return not (item.EarlyReward or item.AttendanceReward or item.AvatarReplica) and
        (item.Permit and data.Permits[item.Permit]=="Granted" or not item.Permit and item.WearSlot~=nil)
end
function E.partition(data,c,ready)
    local equipment,wardrobe={},{}
    for id,item in pairs(c.Items) do
        if (item.WearSlot or item.GearKind) and E.canUse(data,c,id) and (not ready or ready(item)) then
            if item.WearSlot then wardrobe[id]="Free"
            elseif item.GearKind then equipment[id]=E.consumable(item) and "Consumable" or "Free" end
        end
    end
    return equipment,wardrobe
end
function E.available(data,c,ready)
    local result={}
    for id,item in pairs(c.Items) do
        if E.canUse(data,c,id) and (not ready or ready(item)) then
            result[id]=E.consumable(item) and "Consumable" or "Free"
        end
    end
    return result
end
return E
