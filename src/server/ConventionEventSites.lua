-- Runtime-only event props. Optional editable marker footprints take priority.
local U=require(script.Parent.Util)
local Ground=require(script.Parent.CrowdGround)
local S={}
local V=Vector3.new
local function zonePart(x)
    return x:IsA("BasePart") and x or U.part(x,"Bounds") or U.part(x,"Zone")
end
local function key(x) return string.lower(x):gsub("[^%w]","") end
local function mainZones()
    local out={}
    local map=workspace:FindFirstChild("WCEMap")
    for _,folder in ipairs({workspace:FindFirstChild("Zones") or workspace,map and map:FindFirstChild("Zones") or workspace}) do
        for _,node in ipairs(folder:GetChildren()) do
            local p=zonePart(node)
            local name=key(node.Name)
            if p and p.Anchored and not p.CanCollide and p.CFrame.UpVector.Y>.98
                and (name=="mainarea" or name=="main" or name=="mainhall" or name=="mainroom" or name=="mainconventionhall" or name=="mainconvention" or name=="mainlobby" or name=="mainconventionspace" or name=="mainconventionarea" or name=="conventionhall"
                    or name=="atrium" or name=="lobby" or name=="entrancehall" or node:GetAttribute("WCE_MainEventArea")==true) then
                if not table.find(out,p) then out[#out+1]=p end
            end
        end
    end
    return out
end
function S.find(ctx,id)
    local ground=ctx.soloCrowd.ground
    if not ground.Reference then return nil,"No ground-floor reference" end
    local markers=ctx.map.ConventionEventSites
    local explicit=markers and markers:FindFirstChild(id)
    local zones=explicit and {zonePart(explicit)} or mainZones()
    local exclude=Ground.exclusions(ctx)
    if markers then exclude[#exclude+1]=markers end
    local function clear(x,z)
        local at=V(x,ground.Reference+3,z)
        local f=Ground.surface(ctx,at,exclude)
        if not f or math.abs(f.Y-ground.Reference)>1.5 or not ground.nav.Policy:floorAllowed({},f+V(0,2.8,0))
            or ground.nav.Policy:zoneAt(f+V(0,2.8,0)) or ctx.hotel:anyRoomAt(f+V(0,2.8,0)) then return end
        local o=OverlapParams.new() o.FilterType=Enum.RaycastFilterType.Exclude o.FilterDescendantsInstances=exclude
        o.RespectCanCollide=true o.MaxParts=1
        if #workspace:GetPartBoundsInBox(CFrame.new(f+V(0,2.35,0)),V(3.25,4.4,3.25),o)>0 then return end
        return f
    end
    for _,zone in ipairs(zones) do
        if zone and zone.Anchored and not zone.CanCollide and zone.CFrame.UpVector.Y>.98 then
            local groundY=ground.Reference
            local origin=zone.Position
            -- Only the first-floor area; the explicit marker can be a thin floor footprint.
            if math.abs(origin.Y-zone.Size.Y/2-groundY)<=5 or explicit and math.abs(origin.Y-groundY)<=5 then
                for _,dims in ipairs(id=="DanceBattle" and {{3,2},{2,2},{2,1}} or {{3,2},{2,2},{1,2}}) do
                    local cols,rows=dims[1],dims[2]
                    local w,d=cols*11+2,rows*11+2
                    if zone.Size.X>=w and zone.Size.Z>=d then
                        -- Middle first. Keep the event within the chosen footprint.
                        for _,shift in ipairs({0,-.20,.20,-.32,.32}) do
                            local cx=math.clamp(shift*zone.Size.X,-(zone.Size.X-w)/2,(zone.Size.X-w)/2)
                            local center=zone.CFrame:PointToWorldSpace(V(cx,0,0))
                            local rotation=zone.CFrame.Rotation
                            local cf=CFrame.new(center.X,groundY,center.Z)*rotation
                            local valid=true
                            local spots={}
                            local function sample(x,z)
                                local world=cf:PointToWorldSpace(V(x,0,z))
                                local floor=clear(world.X,world.Z)
                                if not floor then valid=false end
                                return floor
                            end
                            for i=1,cols*rows do
                                local x=((i-1)%cols-(cols-1)/2)*11
                                local z=(math.floor((i-1)/cols)-(rows-1)/2)*11
                                -- Interleave the two battle lines, so alternating rows are opposing teams.
                                if id~="DanceBattle" then x=(math.floor((i-1)/2)-(cols-1)/2)*11 z=i%2==1 and -d/2+4 or d/2-4 end
                                local spot={Floor=sample(x,z),Pads={}}
                                if id=="DanceBattle" then
                                    for _,delta in ipairs({{0,-3.6},{3.6,0},{0,3.6},{-3.6,0}}) do
                                        sample(x+delta[1]/2,z+delta[2]/2)
                                        spot.Pads[#spot.Pads+1]=sample(x+delta[1],z+delta[2])
                                    end
                                end
                                spots[#spots+1]=spot
                            end
                            -- Verify central equipment area and the actual floor throughout
                            -- the battle field; no walls, counters, holes or stair routes.
                            if id~="DanceBattle" then
                                for x=-w/2+2,w/2-2,4 do for z=-d/2+2,d/2-2,4 do sample(x,z) end end
                            end
                            local centerFloor=sample(0,0)
                            if valid then
                                return {CF=cf,Center=centerFloor,Spots=spots,Width=w,Depth=d,Zone=zone,Name="Main area"}
                            end
                        end
                    end
                end
            end
        end
    end
    return nil,"No clear first-floor main area for "..id.."; add WCEMap/ConventionEventSites/"..id.." footprint"
end
function S.inside(site,position,margin)
    local p=site.CF:PointToObjectSpace(position)
    margin=margin or 0
    return math.abs(p.X)<=site.Width/2+margin and math.abs(p.Z)<=site.Depth/2+margin and p.Y>=-1 and p.Y<=9
end
-- A creator can add two invisible footprints without importing any dependency.
-- At runtime all event props are grouped and deleted together.
return S
