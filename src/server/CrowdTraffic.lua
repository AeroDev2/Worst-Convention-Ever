-- WCE Crowd Repair v1.0.4 | Ambient-only collision and physical local routing.
local T=require(script.Parent.CrowdTuning)
local U=require(script.Parent.Util)
local PhysicsService=game:GetService("PhysicsService")
local Players=game:GetService("Players")
local R={}
R.__index=R
R.Group="WCE_AmbientCrowd"
function R.new(ctx)
    local self=setmetatable({ctx=ctx,ready=false},R)
    -- The map, player characters, authored staff and special NPCs keep their groups.
    local manager=PhysicsService
    local available,method=pcall(function() return workspace.IsCollisionGroupRegistered end)
    if available and type(method)=="function" then manager=workspace end
    local ok,err=pcall(function()
        if not manager:IsCollisionGroupRegistered(R.Group) then manager:RegisterCollisionGroup(R.Group) end
        manager:CollisionGroupSetCollidable(R.Group,R.Group,false)
        manager:CollisionGroupSetCollidable(R.Group,"Default",true)
        if manager:IsCollisionGroupRegistered("WCE_ThrownFish") then manager:CollisionGroupSetCollidable(R.Group,"WCE_ThrownFish",false) end
    end)
    self.ready=ok
    local map=workspace:FindFirstChild("WCEMap")
    if map then map:SetAttribute("WCE_CrowdCollisionReady",ok) end
    if not ok then U.warn("Ambient NPC collision group unavailable: "..tostring(err)) end
    return self
end
function R:apply(r)
    if not self.ready then return end
    -- Only body parts directly belonging to the generated rig. No accessories,
    -- tools, carried objects, player rigs, or map collision properties.
    for _,part in ipairs(r.Model:GetChildren()) do
        if part:IsA("BasePart") then part.CollisionGroup=R.Group end
    end
    r.Model:SetAttribute("WCE_CrowdCollisionGroup",R.Group)
end
function R:params(r,ignore)
    local params=RaycastParams.new()
    params.FilterType=Enum.RaycastFilterType.Exclude params.RespectCanCollide=true
    local list={r.Model}
    if ignore and ignore~=r.Model then table.insert(list,ignore) end
    local ctx=self.ctx
    if ctx.npcs then for _,other in ipairs(ctx.npcs.records or {}) do if other.Model~=r.Model then table.insert(list,other.Model) end end end
    if ctx.staff then for _,other in ipairs(ctx.staff.staff or {}) do if other.Model then table.insert(list,other.Model) end end end
    for _,p in ipairs(Players:GetPlayers()) do if p.Character then table.insert(list,p.Character) end end
    params.FilterDescendantsInstances=list
    if self.ready then params.CollisionGroup=R.Group end
    return params
end
-- Horizontal body clearance; transient characters cannot be mistaken for a wall.
function R:clear(r,a,b,ignore,width)
    local d=Vector3.new(b.X-a.X,0,b.Z-a.Z)
    if d.Magnitude<0.05 then return true end
    local offset=Vector3.new(-d.Z/d.Magnitude,0,d.X/d.Magnitude)*(width or 0)
    local params=self:params(r,ignore)
    for _,side in ipairs({0,-1,1}) do
        if side==0 or offset.Magnitude>0 then
            local start=a+offset*side
            if workspace:Raycast(start,d,params) then return false end
        end
    end
    return true
end
-- A short direct route is permitted only if its full body corridor AND
-- continuous level floor are actually clear. Never walk off ledges, through
-- walls, or past authored no-walk/stair volumes.
function R:flatClear(r,a,b,policy,ignore)
    local d=Vector3.new(b.X-a.X,0,b.Z-a.Z)
    if d.Magnitude<0.05 or d.Magnitude>T.DirectRange then return false end
    local target=a+d
    if not policy:segmentAllowed(a,target) or not policy:allows(r,target) then return false end
    if not self:clear(r,a,target,ignore,T.DirectHalfWidth)
        or not self:clear(r,a+Vector3.new(0,1.15,0),target+Vector3.new(0,1.15,0),ignore,T.DirectHalfWidth) then return false end
    local params=self:params(r,ignore)
    local n=math.max(1,math.ceil(d.Magnitude/2.4))
    local reference
    for i=0,n do
        local pos=a+d*(i/n)
        local hit=workspace:Raycast(pos+Vector3.new(0,0.2,0),Vector3.new(0,-5.6,0),params)
        if not hit or hit.Normal.Y<0.8 then return false end
        if reference and math.abs(hit.Position.Y-reference)>T.DirectFloorStep then return false end
        reference=reference or hit.Position.Y
        if math.abs(pos.Y-hit.Position.Y)>4.4 or pos.Y-hit.Position.Y<1.8 then return false end
    end
    return true
end
-- Bounded local waypoint graph when Roblox's navmesh cannot cross a door.
-- Edges are world-checked, not inferred from marker names or proximity alone.
function R:linkedRoute(r,start,goal,policy,now)
    local solo=self.ctx.soloCrowd
    if not solo or not solo.walk or now<(self.NextGraphAt or 0) then return nil end
    self.NextGraphAt=now+0.9
    local points={start,Vector3.new(goal.X,start.Y,goal.Z)}
    local candidates={}
    for _,marker in ipairs(solo.walk) do
        if solo.ground:markerAllowed(marker) and policy:allows(r,marker.Position) then
            local p=Vector3.new(marker.Position.X,start.Y,marker.Position.Z)
            if (p-start).Magnitude>2 and (p-points[2]).Magnitude>2 then table.insert(candidates,p) end
        end
    end
    table.sort(candidates,function(a,b)
        return (a-start).Magnitude+(a-points[2]).Magnitude<(b-start).Magnitude+(b-points[2]).Magnitude
    end)
    for i=1,math.min(42,#candidates) do table.insert(points,candidates[i]) end
    local cost={[1]=0}
    local previous={}
    local open={[1]=true}
    local probes=0
    while true do
        local node,best
        for i in pairs(open) do
            local v=cost[i]+(points[i]-points[2]).Magnitude
            if not best or v<best then node,best=i,v end
        end
        if not node then break end
        if node==2 then
            local route={{Position=goal}}
            while previous[node] and previous[node]~=1 do
                node=previous[node] table.insert(route,1,{Position=points[node]})
            end
            return route
        end
        if probes>=32 then break end
        open[node]=nil
        local edges={}
        for i,b in ipairs(points) do
            local distance=(points[node]-b).Magnitude
            if i~=node and distance>0.1 and distance<=T.DirectRange and (not cost[i] or cost[node]+distance<cost[i]) then
                table.insert(edges,{I=i,D=distance,S=distance+(b-points[2]).Magnitude})
            end
        end
        table.sort(edges,function(a,b) return a.S<b.S end)
        for i=1,math.min(6,#edges) do
            if probes>=32 then break end
            local edge=edges[i] probes+=1
            if self:flatClear(r,points[node],points[edge.I],policy) then
                cost[edge.I]=cost[node]+edge.D previous[edge.I]=node open[edge.I]=true
            end
        end
    end
    return nil
end
return R
