-- Free classic apparel: explicit catalog allowlist, no imported scripts | v0.10.0
local ReplicatedStorage=game:GetService("ReplicatedStorage")
local InsertService=game:GetService("InsertService")
local U=require(script.Parent.Util)
local C={}
C.__index=C
-- Official Roblox-published, free classic apparel. These are catalog IDs,
-- NOT ShirtTemplate/PantsTemplate texture IDs. Never load user input.
local defaults={
    {Name="NormalShirt",Class="Shirt",Id=382538059}, -- Green Jersey
    {Name="QuestionableShirt",Class="Shirt",Id=382537085}, -- Pizza shirt
    {Name="AbsurdPants",Class="Pants",Id=398633812}, -- Black jeans / white shoes
    {Name="DenimJacket",Class="Shirt",Id=398633584},
    {Name="SkaterPants",Class="Pants",Id=398635338},
}
local props={Shirt="ShirtTemplate",Pants="PantsTemplate"}
function C.isClassic(item)
    return type(item)=="table" and props[item.WearSlot]~=nil
end
function C.starter(item)
    return C.isClassic(item) and not item.Permit and not (item.EarlyReward or item.AttendanceReward or item.AvatarReplica)
end
local function folder(parent,name)
    local old=parent:FindFirstChild(name)
    if old then
        if old:IsA("Folder") then return old end
        U.warn(name.." must be a Folder; clothing defaults unavailable.")
        return nil
    end
    local f=Instance.new("Folder") f.Name=name f.Parent=parent return f
end
local function texture(obj,slot)
    if obj and props[slot] and obj:IsA(slot) then
        local t=obj[props[slot]]
        if type(t)=="string" and t~="" then return t end
    end
end
function C.new(ctx)
    local self=setmetatable({ctx=ctx,Folder=nil},C)
    local assets=folder(ReplicatedStorage.WCE,"Assets")
    self.Folder=assets and folder(assets,"Wearables")
    if self.Folder and ctx.config.ClassicClothing.AutoLoadDefaults then
        task.spawn(function()
            local definitions,seen={},{}
            -- Extra clothing is explicitly developer-configured, never a remote argument.
            for _,item in pairs(ctx.config.Items) do
                if C.isClassic(item) and type(item.Template)=="string"
                    and U.integer(item.CatalogAssetId,1,9007199254740991) then
                    if not seen[item.Template] then
                        seen[item.Template]=true
                        table.insert(definitions,{Name=item.Template,Class=item.WearSlot,Id=item.CatalogAssetId})
                    end
                end
            end
            for _,def in ipairs(defaults) do
                if not seen[def.Name] then table.insert(definitions,def) end
            end
            for _,def in ipairs(definitions) do
                local ok,reason=self:load(def)
                if not ok then
                    task.wait(2)
                    ok,reason=self:load(def)
                end
                if not ok then U.warn("Classic clothing "..def.Name.." unavailable: "..tostring(reason)) end
            end
        end)
    end
    return self
end
function C:template(item)
    if not C.isClassic(item) or not self.Folder or type(item.Template)~="string" then return nil end
    local obj=self.Folder:FindFirstChild(item.Template)
    return texture(obj,item.WearSlot) and obj or nil
end
function C:ready(item)
    return not C.isClassic(item) or self:template(item)~=nil
end
-- No model or descendants from InsertService enter the data model. Only
-- the texture string of exactly one valid classic clothing instance is copied.
function C:load(def)
    local f=self.Folder
    if not f or not f.Parent then return false,"Wearables folder unavailable" end
    local existing=f:FindFirstChild(def.Name)
    if existing then return texture(existing,def.Class)~=nil,"Existing template invalid; not overwritten" end
    local ok,asset=pcall(InsertService.LoadAsset,InsertService,def.Id)
    if not ok or not asset then return false,"Roblox asset load failed" end
    local tex
    local extracted,err=pcall(function()
        local instances={asset}
        for _,obj in ipairs(asset:GetDescendants()) do table.insert(instances,obj) end
        for _,obj in ipairs(instances) do
            local t=texture(obj,def.Class)
            if t then
                assert(not tex,"Ambiguous clothing asset")
                tex=t
            end
        end
        assert(tex,"No matching classic clothing")
    end)
    asset:Destroy()
    if not extracted then return false,err end
    -- Studio-authored art or another loader may have arrived while LoadAsset yielded.
    existing=f:FindFirstChild(def.Name)
    if existing then return texture(existing,def.Class)~=nil,"Existing template invalid; not overwritten" end
    local made,problem=pcall(function()
        local obj=Instance.new(def.Class)
        obj.Name=def.Name obj[props[def.Class]]=tex
        obj:SetAttribute("WCE_SourceAssetId",def.Id)
        obj.Parent=f
    end)
    if made and self.ctx and self.ctx.avatar then
        local notified,err=pcall(function() self.ctx.avatar:refreshClothingTemplate(def.Name) end)
        if not notified then U.warn("Saved wardrobe refresh failed: "..tostring(err)) end
    end
    return made,problem
end
-- Synchronous. Make the new clothing first, then remove only the old direct
-- instances in that same slot. It does NOT alter body colors or accessories.
-- Return the old appearance for the one-use tutorial buyer's reset.
function C:wear(model,item)
    local source=self:template(item)
    if not source or not model or not model.Parent or not model:FindFirstChildOfClass("Humanoid")
        or not (U.part(model,"Torso") or U.part(model,"UpperTorso")) then return false end
    local slot=item.WearSlot
    local old,snapshot={},{}
    for _,obj in ipairs(model:GetChildren()) do
        if obj:IsA(slot) then
            table.insert(old,obj)
            table.insert(snapshot,{Name=obj.Name,Texture=obj[props[slot]]})
        end
    end
    local new
    local ok,err=pcall(function()
        new=Instance.new(slot) new.Name="WCE_Worn_"..slot
        new[props[slot]]=source[props[slot]]
        new.Parent=model
    end)
    if not ok then if new then new:Destroy() end U.warn("Clothing fit failed: "..tostring(err)) return false end
    for _,obj in ipairs(old) do obj:Destroy() end
    return true,{Slot=slot,Previous=snapshot}
end
function C:restore(model,snapshot)
    if not model or not model.Parent or not snapshot or not props[snapshot.Slot] then return end
    local slot=snapshot.Slot
    for _,obj in ipairs(model:GetChildren()) do
        if obj:IsA(slot) and obj.Name=="WCE_Worn_"..slot then obj:Destroy() end
    end
    for _,entry in ipairs(snapshot.Previous) do
        local obj=Instance.new(slot)
        obj.Name=entry.Name obj[props[slot]]=entry.Texture obj.Parent=model
    end
end
return C
