-- WCE v1.0.7 | real furniture and approved prop references; never create fire targets as scenery.
local CollectionService=game:GetService("CollectionService")
local F={}
local names={"trash","bin","chair","table","sofa","couch","bench","plant","lamp","vending","counter","cart","desk","crate","kiosk","potted","display","furniture"}
local deny={"floor","wall","ceiling","stair","roof","column","pillar","glass","window","door","spawn","marker","zone","trigger","boundary","extinguisher"}
local function containsAny(s,patterns)
    s=string.lower(s)
    for _,pattern in ipairs(patterns) do if string.find(s,pattern,1,true) then return true end end
    return false
end
local function physical(ctx,p,explicit)
    if not p or not p:IsA("BasePart") or not p:IsDescendantOf(workspace) or not p.Anchored or p.Transparency>=.9
        or p:GetAttribute("WCE_NoFire")==true or p:IsDescendantOf(ctx.runtime) then return false end
    if ctx.hotel:anyRoomAt(p.Position) then return false end
    local size=p.Size
    if size.X>18 or size.Y>14 or size.Z>18 or size.Magnitude<.45 then return false end
    local current=p
    local recognized=false
    while current and current~=workspace do
        if current:GetAttribute("WCE_NoFire")==true or current:GetAttribute("WCE_AutoOpportunity")==true
            or current:IsA("Model") and current:FindFirstChildOfClass("Humanoid") then return false end
        if current:GetAttribute("WCE_FireProp")==true or CollectionService:HasTag(current,"WCE_FireProp") then explicit=true end
        if current==p and containsAny(current.Name,deny) then return false end
        if containsAny(current.Name,names) then recognized=true end
        current=current.Parent
    end
    return explicit or recognized
end
local function choose(ctx,node,explicit)
    if not node then return nil end
    if node:IsA("BasePart") then return physical(ctx,node,explicit) and node or nil end
    if not node:IsA("Model") and not node:IsA("Folder") then return nil end
    if node:IsA("Model") and node:FindFirstChildOfClass("Humanoid") then return nil end
    local best,volume
    for _,p in ipairs(node:GetDescendants()) do
        if p:IsA("BasePart") and physical(ctx,p,explicit) then
            local v=p.Size.X*p.Size.Y*p.Size.Z
            if not volume or v>volume then best=p volume=v end
        end
    end
    return best
end
function F.resolve(ctx,node)
    if node:IsA("ObjectValue") then return choose(ctx,node.Value,true) end
    local target=node:FindFirstChild("Target")
    if target and target:IsA("ObjectValue") then return choose(ctx,target.Value,true) end
    if node:GetAttribute("WCE_AutoOpportunity")==true then return nil end
    return choose(ctx,node,true)
end
function F.targets(ctx)
    local targets,seen={},{}
    for _,node in ipairs(ctx.map.FireTargets:GetChildren()) do
        local p=F.resolve(ctx,node)
        if p and not seen[p] then seen[p]=true table.insert(targets,p) end
    end
    return targets
end
function F.populate(ctx,points)
    if #F.targets(ctx)>0 then return 0 end
    local added,seen={},{}
    local function add(p)
        if not p or seen[p] or #added>=8 then return end
        local near=false
        for _,point in ipairs(points) do
            if math.abs(point.Y-p.Position.Y)<8 and (point-p.Position).Magnitude<=18 then near=true break end
        end
        if not near then return end
        for _,other in ipairs(added) do if (other.Position-p.Position).Magnitude<10 then return end end
        seen[p]=true table.insert(added,p)
        local ref=Instance.new("ObjectValue")
        ref.Name="AutoFire_"..#added ref.Value=p ref:SetAttribute("WCE_AutoOpportunity",true) ref.Parent=ctx.map.FireTargets
    end
    for _,obj in ipairs(CollectionService:GetTagged("WCE_FireProp")) do add(choose(ctx,obj,true)) end
    local overlap=OverlapParams.new()
    overlap.FilterType=Enum.RaycastFilterType.Exclude overlap.FilterDescendantsInstances={ctx.runtime,ctx.map.FireTargets}
    overlap.MaxParts=120
    for i,point in ipairs(points) do
        if i>48 or #added>=8 then break end
        for _,p in ipairs(workspace:GetPartBoundsInRadius(point+Vector3.new(0,2.5,0),12,overlap)) do
            if physical(ctx,p,false) then add(p) end
            if #added>=8 then break end
        end
    end
    return #added
end
return F
