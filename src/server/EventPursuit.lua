-- WCE v1.0.8 | Event-only continuous pursuit with validated direct lookahead.
local T=require(script.Parent.CrowdTuning)
local P={}
local V=Vector3.new
function P.reset(nav,r)
    r.Pursuit=nil
    nav:stop(r)
end
function P.step(nav,r,lead,t)
    local start,target=r.Root.Position,lead.Root.Position
    local delta=V(target.X-start.X,0,target.Z-start.Z)
    local distance=delta.Magnitude
    local a=r.Pursuit or {} r.Pursuit=a
    if a.Mode=="Direct" and a.ProgressAt and t-a.ProgressAt>=1.2 then
        if (a.ProgressPos-start).Magnitude<.65 and distance>3.3 then
            -- Even a clear centerline may be too tight for an unusual imported
            -- rig. Let the normal pathfinder recover rather than spam MoveTo.
            a.DirectRetry=t+2.2
        end
        a.ProgressAt=t a.ProgressPos=start
    end
    local canDirect=nav.Traffic and nav.Traffic.flatClear and math.abs(target.Y-start.Y)<3.8 and t>=(a.DirectRetry or 0)
    -- Never brake just because the knight is within sword range. Maintain a
    -- small physical separation, with hysteresis to avoid rapid start/stop.
    if canDirect and distance<=(a.Mode=="Hold" and 3.3 or 2.0)
        and nav.Policy:segmentAllowed(start,target)
        and nav.Traffic:clear(r,start,target,lead.Model,0) then
        if a.Mode~="Hold" then nav:stop(r) a.Mode="Hold" a.Command=nil end
        return
    end
    if canDirect and distance>0.15 then
        local reach=math.min(T.DirectRange-1,math.max(0.2,distance-1.4))
        local goal=start+delta*(reach/distance)
        if nav.Traffic:flatClear(r,start,goal,nav.Policy,lead.Model) then
            local changing=a.Mode~="Direct"
            if changing then nav:forget(r) a.Mode="Direct" a.Command=nil a.RouteGoal=nil a.ProgressAt=t a.ProgressPos=start end
            if not a.Command or (a.Command-goal).Magnitude>=2.3 and t>=(a.CommandAt or 0)+0.30
                or (a.Command-start).Magnitude<=2.4 or t>=(a.CommandAt or 0)+2 then
                r.Hum:MoveTo(goal)
                a.Command=goal a.CommandAt=t
            end
            if r.NavState~="Event pursuit" then
                r.NavState="Event pursuit" r.Model:SetAttribute("WCE_NavState",r.NavState)
            end
            return
        end
    end
    -- Around walls: keep the current physical path while the wizard moves.
    -- Only update the target periodically and significantly, not every tick.
    if a.Mode~="Path" then
        nav:stop(r) a.Mode="Path" a.RouteGoal=nil a.RetryAt=nil
    end
    if t<(a.RetryAt or 0) then return end
    if not a.RouteGoal or t>=(a.RouteAt or 0)+1.15 and (target-a.RouteGoal).Magnitude>=6 then
        a.RouteGoal=target a.RouteAt=t
    end
    local result=nav:walk(r,a.RouteGoal,true,2.5,lead.Model)
    if result=="Failed" then
        a.RouteGoal=nil a.RetryAt=t+0.75 nav:stop(r)
    elseif result=="Arrived" then
        a.RouteGoal=nil a.RetryAt=t+0.12
    end
end
return P
