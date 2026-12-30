-- WCE Economy v1.0.5 | Temporary per-NPC floor confinement and authored no-walk volumes.
local T=require(script.Parent.CrowdTuning)
local U=require(script.Parent.Util)
local L={}
L.__index=L
L.Label="WCE_NPC_NoEntry"
local function active(part)
    return part:IsDescendantOf(workspace) and part:GetAttribute("NPCDisabled")~=true
end
-- OBB slab test. A closed volume blocks crossing even if no waypoint lands inside it.
local function contains(part,world)
    local p=part.CFrame:PointToObjectSpace(world)
    local half=part.Size*0.5
    return math.abs(p.X)<=half.X and math.abs(p.Y)<=half.Y and math.abs(p.Z)<=half.Z
end
local function intersects(part,a,b)
    local p=part.CFrame:PointToObjectSpace(a)
    local q=part.CFrame:PointToObjectSpace(b)
    local half=part.Size*0.5
    local lo,hi=0,1
    for _,axis in ipairs({"X","Y","Z"}) do
        local origin=p[axis]
        local delta=q[axis]-origin
        local bound=half[axis]
        if math.abs(delta)<0.00001 then
            if math.abs(origin)>bound then return false end
        else
            local t1,t2=(-bound-origin)/delta,(bound-origin)/delta
            if t1>t2 then t1,t2=t2,t1 end
            lo=math.max(lo,t1) hi=math.min(hi,t2)
            if lo>hi then return false end
        end
    end
    return true
end
function L.new(ctx)
    local self=setmetatable({Zones={}},L)
    if not T.UseNoWalkZones then return self end
    local base=workspace:FindFirstChild("WCEMap")
    local folder=base and base:FindFirstChild("NPCNoWalkZones")
    if folder then
        for _,part in ipairs(folder:GetChildren()) do
            if part:IsA("BasePart") and active(part) then
                if part.CanCollide or not part.Anchored then
                    U.warn("NPCNoWalkZone "..part.Name.." should be anchored and non-colliding; WCE will not change its physics.")
                end
                local modifier=part:FindFirstChild("WCE_NoNPCPath")
                if not modifier then
                    modifier=Instance.new("PathfindingModifier")
                    modifier.Name="WCE_NoNPCPath"
                    modifier.Label=L.Label modifier.PassThrough=false
                    modifier.Parent=part
                elseif modifier:IsA("PathfindingModifier") then
                    modifier.Label=L.Label modifier.PassThrough=false
                else U.warn("NPCNoWalkZone modifier name conflict: "..part.Name) end
                table.insert(self.Zones,part)
            end
        end
    end
    return self
end
function L:zoneAt(pos)
    for _,zone in ipairs(self.Zones) do
        if active(zone) and contains(zone,pos) then return zone end
    end
end
function L:markerAllowed(part)
    return part:IsDescendantOf(workspace) and part:GetAttribute("NPCDisabled")~=true
        and (T.AllowOutdoorMarkers or part:GetAttribute("NPCOutdoor")~=true)
        and (not T.FloorLock or not T.FloorMaxY or part.Position.Y<=T.FloorMaxY)
        and not self:zoneAt(part.Position)
end
-- Home is captured at registration, not from the current root (otherwise climbing
-- step by step would move the allowed band up the staircase with the NPC).
function L:floorAllowed(r,pos)
    if not T.FloorLock then return true end
    -- Absolute root-height ceiling: only the first floor (ground level, Y~1,
    -- den + lobby) is allowed. The upstairs hall (second floor, root Y~20) is
    -- blocked until a future update re-enables the stairs.
    if T.FloorMaxY then return pos.Y<=T.FloorMaxY end
    local home=r.Home or (r.Root and r.Root.Position)
    if not home then return true end -- unspawned marker; no relative home yet
    local delta=pos.Y-home.Y
    return delta<=T.FloorMaxRise and delta>=-T.FloorMaxDrop
end
function L:allows(r,pos)
    return self:floorAllowed(r,pos) and not self:zoneAt(pos)
end
function L:costs()
    if T.UseNoWalkZones then return {[L.Label]=math.huge} end
    return {}
end
function L:segmentAllowed(a,b)
    -- Permit a rig shoved into a volume to walk OUT, but never to enter it.
    for _,zone in ipairs(self.Zones) do
        if active(zone) and not contains(zone,a) and intersects(zone,a,b) then return false end
    end
    return true
end
function L:routeAllowed(r,start,points,goal)
    if not self:allows(r,goal) then return false end
    local previous=start
    for _,waypoint in ipairs(points) do
        local p=waypoint.Position
        if not self:floorAllowed(r,p) then return false end
        if T.FloorLock and waypoint.Action==Enum.PathWaypointAction.Jump then return false end
        if not self:segmentAllowed(previous,p) then return false end
        previous=p
    end
    return self:segmentAllowed(previous,goal)
end
return L
