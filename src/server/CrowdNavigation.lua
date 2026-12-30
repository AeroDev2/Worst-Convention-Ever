-- WCE Crowd Repair v1.0.4 | Persistent, bounded server-side NPC paths.
local P=game:GetService("PathfindingService")
local T=require(script.Parent.CrowdTuning)
local U=require(script.Parent.Util)
local Policy=require(script.Parent.CrowdFloorPolicy)
local Traffic=require(script.Parent.CrowdTraffic)
local N={}
N.__index=N
local function horizontal(a,b)
    local x,z=a.X-b.X,a.Z-b.Z
    return math.sqrt(x*x+z*z)
end
function N.near(a,b,radius)
    return horizontal(a,b)<=radius and math.abs(a.Y-b.Y)<=3.8
end
function N.get(ctx)
    if not ctx.crowdNav then
        ctx.crowdNav=setmetatable({InFlight=0,NextStart=0,Policy=Policy.new(ctx),Traffic=Traffic.new(ctx)},N)
    end
    return ctx.crowdNav
end
local function state(r,value)
    if r.NavState~=value then
        r.NavState=value
        if r.Model.Parent then r.Model:SetAttribute("WCE_NavState",value) end
    end
end
local function discard(n)
    if n.Connection then n.Connection:Disconnect() n.Connection=nil end
    if n.Path then n.Path:Destroy() n.Path=nil end
    n.Points=nil n.Index=1
end
local function halt(r,n)
    if not n.Stopped then
        n.Stopped=true n.Command=nil
        if r.Hum.Health>0 and not r.Model:GetAttribute("WCE_Ragdolled") then
            r.Hum:MoveTo(r.Root.Position)
        end
    end
end
function N:stop(r)
    local n=r.Nav
    if not n then
        r.Nav={Stopped=false}
        n=r.Nav
    end
    if n.Goal or n.Points or n.Pending then
        discard(n)
        -- A computing job holds the old state; replacing it invalidates its result.
        r.Nav={Stopped=n.Stopped}
        n=r.Nav
    end
    halt(r,n)
    state(r,"Idle")
end
function N:forget(r)
    if r.Nav then discard(r.Nav) end
    r.Nav=nil
end
local function failure(n,now)
    n.Failures=(n.Failures or 0)+1
    n.RetryAt=now+T.RetryDelay*n.Failures
    n.Replan=false
end
local function command(r,n,p,action,now)
    if not n.Command or (n.Command-p).Magnitude>0.6 or now-(n.CommandAt or 0)>=5 then
        if action==Enum.PathWaypointAction.Jump then r.Hum.Jump=true end
        r.Hum:MoveTo(p)
        n.Command=p n.CommandAt=now n.Stopped=false
    end
end
function N:allows(r,goal)
    return self.Policy:allows(r,goal)
end
function N:registerAmbient(r)
    if self.Traffic then self.Traffic:apply(r) end
end
local function detail(r,message)
    if r.Model.Parent and r.Model:GetAttribute("WCE_NavDetail")~=message then r.Model:SetAttribute("WCE_NavDetail",message) end
end
function N:markerAllowed(part)
    return self.Policy:markerAllowed(part)
end
function N:request(r,n,now)
    if n.Pending or r.PathJob or self.InFlight>=T.MaxPathJobs or now<self.NextStart or now<(n.RetryAt or 0) then return end
    n.Pending=true r.PathJob=true self.InFlight+=1 self.NextStart=now+T.PathStartInterval
    n.Replan=false n.LastReplan=now
    local goal=n.Goal
    local start=r.Root.Position
    if r.Model.Parent then r.Model:SetAttribute("WCE_NavGoal",goal) end

    task.spawn(function()
        local path
        local why="No path"
        local ok,points=pcall(function()
            -- Use actual clear level geometry for short doorway/hall movements,
            -- even when the Roblox navmesh has a gap. No collision bypass.
            if r.Ambient and self.Traffic and self.Traffic:flatClear(r,start,goal,self.Policy) then
                why="Clear local route"
                return {{Position=goal}}
            end
            path=P:CreatePath({AgentRadius=r.Ambient and T.AgentRadius or 2,AgentHeight=r.Ambient and T.AgentHeight or 5,
                AgentCanJump=not T.FloorLock,WaypointSpacing=r.Ambient and T.WaypointSpacing or 5,Costs=self.Policy:costs()})
            path:ComputeAsync(start,goal)
            why="Path status: "..tostring(path.Status)
            if path.Status==Enum.PathStatus.Success then
                local waypoints=path:GetWaypoints()
                if self.Policy:routeAllowed(r,start,waypoints,goal) then why="Navmesh route" return waypoints end
                why="Path rejected by floor/stair exclusion"
            end
            if r.Ambient and self.Traffic then
                local linked=self.Traffic:linkedRoute(r,start,goal,self.Policy,os.clock())
                if linked and self.Policy:routeAllowed(r,start,linked,goal) then
                    path:Destroy() path=nil why="Validated walk-point route"
                    return linked
                end
            end
        end)
        self.InFlight-=1 r.PathJob=nil n.Pending=false
        if r.Nav~=n or not r.Model:IsDescendantOf(workspace) or r.Hum.Health<=0 then
            if path then path:Destroy() end
            return
        end
        if ok and points and #points>0 then
            local hadRoute=n.Points~=nil
            discard(n)
            n.Path=path n.Points=points n.Index=1
            if not hadRoute then n.ProgressAt=os.clock() n.ProgressPos=r.Root.Position end
            n.Replan=(n.Goal-goal).Magnitude>T.GoalChange
            detail(r,why)
            if path then n.Connection=path.Blocked:Connect(function(index)
                if r.Nav==n and index>=n.Index then n.Replan=true detail(r,"Navmesh waypoint blocked") end
            end) end
        else
            if path then path:Destroy() end
            detail(r,ok and why or "Path computation error: "..tostring(points))
            failure(n,os.clock())
        end
    end)
end
local function reached(self,r,goal,arrival,ignore)
    if not N.near(r.Root.Position,goal,arrival) or not self.Policy:segmentAllowed(r.Root.Position,goal) then return false end
    if horizontal(r.Root.Position,goal)<0.05 then return true end
    -- Check the short horizontal approach, not a downward ray into the floor.
    if r.Ambient and self.Traffic then return self.Traffic:clear(r,r.Root.Position,goal,ignore,0) end
    return U.isClear(r.Root.Position,Vector3.new(goal.X,r.Root.Position.Y,goal.Z),{r.Model,ignore or r.Model})
end
function N:walk(r,goal,moving,arrival,ignore)
    local now=os.clock()
    arrival=arrival or 2.4
    if not self:allows(r,goal) then
        self:stop(r) state(r,"Restricted destination") detail(r,"Destination rejected by floor/stair exclusion")
        return "Failed"
    end
    if reached(self,r,goal,arrival,ignore) then
        self:stop(r)
        return "Arrived"
    end
    local n=r.Nav
    if not n or not n.Goal or ((n.Goal-goal).Magnitude>T.GoalChange and not moving) then
        if n then discard(n) end
        n={Goal=goal,Index=1,Failures=0,ProgressAt=now,ProgressPos=r.Root.Position,Stopped=n and n.Stopped or false}
        r.Nav=n
    elseif (n.Goal-goal).Magnitude>T.GoalChange then
        -- Chase a moving target without freezing or discarding the current route each tick.
        n.Goal=goal n.Replan=true
    end
    if n.Failures>=T.MaxPathFailures then
        discard(n) halt(r,n) state(r,"Failed")
        return "Failed"
    end
    if n.Points and now-n.ProgressAt>=T.StuckSeconds then
        if (r.Root.Position-n.ProgressPos).Magnitude<1 then
            detail(r,"No physical progress toward waypoint")
            discard(n) failure(n,now)
        else
            n.ProgressAt=now n.ProgressPos=r.Root.Position n.Failures=0
        end
    end
    if not n.Points or n.Replan then
        if n.Replan and n.Points and not n.Pending then
            -- Keep walking while a replacement is computed. Back off between requests.
            n.RetryAt=math.max(n.RetryAt or 0,(n.LastReplan or 0)+1.5)
        end
        if now>=(n.RetryAt or 0) then
            self:request(r,n,now)
        end
    end
    local points=n.Points
    if points then
        local tolerance=math.clamp(r.Hum.WalkSpeed*T.MoveTick+0.5,1.6,3.2)
        while points[n.Index] and N.near(r.Root.Position,points[n.Index].Position,n.Index==#points and math.min(tolerance,arrival*0.7) or tolerance) do
            -- Do not cut a tight corner across an NPC-only forbidden region.
            local nextPoint=points[n.Index+1]
            if nextPoint and not self.Policy:segmentAllowed(r.Root.Position,nextPoint.Position) then break end
            -- A near corner is NOT the same as a traversable shortcut. Allow
            -- the humanoid to reach the corner before turning through a door.
            if r.Ambient and nextPoint and self.Traffic
                and not self.Traffic:clear(r,r.Root.Position,nextPoint.Position,ignore,T.DirectHalfWidth*0.8) then
                if horizontal(r.Root.Position,points[n.Index].Position)>0.85 then break end
                if not self.Traffic:clear(r,r.Root.Position,nextPoint.Position,ignore,0) then
                    detail(r,"Corner obstructed by solid geometry")
                    discard(n) failure(n,now) halt(r,n)
                    state(r,"Replanning corner") return "Moving"
                end
            end
            -- Jump nodes may be immediately next to the starting position.
            if points[n.Index].Action==Enum.PathWaypointAction.Jump then r.Hum.Jump=true end
            n.Index+=1
        end
        local p=points[n.Index]
        if p then
            if not self.Policy:segmentAllowed(r.Root.Position,p.Position) then
                discard(n) failure(n,now) halt(r,n)
                state(r,"Restricted route") return "Moving"
            end
            if r.Model.Parent and r.Model:GetAttribute("WCE_NavWaypoint")~=p.Position then r.Model:SetAttribute("WCE_NavWaypoint",p.Position) end
            command(r,n,p.Position,p.Action,now)
            state(r,"Walking")
            return "Moving"
        end
        -- A path ending outside arrival tolerance is not a successful arrival.
        if reached(self,r,goal,arrival,ignore) then self:stop(r) return "Arrived" end
        discard(n) failure(n,now)
    end
    halt(r,n)
    state(r,n.Pending and "Planning" or "Waiting for path")
    return "Moving"
end
return N
