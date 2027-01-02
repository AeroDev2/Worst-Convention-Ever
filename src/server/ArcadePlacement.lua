-- Measured cabinet placement. No edits, no furniture removal, no runtime map scan.
local P={}
local V=Vector3.new
local function normalized(s) return s:lower():gsub("[^%w]","") end
function P.doorName(name)
    local n=normalized(name)
    return n:find("door",1,true)~=nil and not n:find("outdoor",1,true)
        or n:find("entryway",1,true)~=nil or n:find("entrance",1,true)~=nil
        or n:find("exit",1,true)~=nil or n:find("elevator",1,true)~=nil
        or n:find("stair",1,true)~=nil or n:find("archway",1,true)~=nil
        or n:find("passage",1,true)~=nil or n:find("reception",1,true)~=nil
end
function P.doorPart(p)
    local o=p
    for _=1,6 do
        if not o or o==workspace then break end
        if P.doorName(o.Name) then return true end
        o=o.Parent
    end
    return false
end
-- Measure in the cabinet's desired upright frame. Ignore setup markers and
-- invisible helper parts so the invisible interaction point doesn't shift art.
function P.measure(model,frame)
    local lo,hi=V(math.huge,math.huge,math.huge),V(-math.huge,-math.huge,-math.huge)
    local count=0
    for _,p in ipairs(model:GetDescendants()) do
        if p:IsA("BasePart") and (p.Transparency<.99 or p.CanCollide) and not p:GetAttribute("WCE_ArcadeMarker") then
            count+=1
            for _,x in ipairs({-.5,.5}) do for _,y in ipairs({-.5,.5}) do for _,z in ipairs({-.5,.5}) do
                local a=frame:PointToObjectSpace(p.CFrame:PointToWorldSpace(V(x*p.Size.X,y*p.Size.Y,z*p.Size.Z)))
                lo=V(math.min(lo.X,a.X),math.min(lo.Y,a.Y),math.min(lo.Z,a.Z))
                hi=V(math.max(hi.X,a.X),math.max(hi.Y,a.Y),math.max(hi.Z,a.Z))
            end end end
        end
    end
    if count==0 then return nil end
    return frame*CFrame.new((lo+hi)/2),hi-lo,count
end
function P.floorFrame(box,size)
    return box*CFrame.new(0,-size.Y/2,0)
end
local function params(exclude)
    local r=RaycastParams.new()
    r.FilterType=Enum.RaycastFilterType.Exclude r.FilterDescendantsInstances=exclude or {}
    r.RespectCanCollide=true
    local b=OverlapParams.new()
    b.FilterType=Enum.RaycastFilterType.Exclude b.FilterDescendantsInstances=exclude or {}
    b.RespectCanCollide=true b.MaxParts=40
    return r,b
end
local function floorAt(pos,ref,r)
    local h=workspace:Raycast(V(pos.X,ref+2,pos.Z),V(0,-4.2,0),r)
    if h and h.Normal.Y>.85 and math.abs(h.Position.Y-ref)<.65 and h.Instance.Anchored
        and not P.doorPart(h.Instance) then return h.Position.Y end
end
local function inRoom(room,p,margin)
    local q=room.CFrame:PointToObjectSpace(p)
    local s=room.Size
    return math.abs(q.X)<=s.X/2-margin and math.abs(q.Z)<=s.Z/2-margin
end
-- conservative oriented-room local AABB projection for door swing and
-- separately reserved blank machine sites (even if non-queryable).
function P.projectBox(frame,cf,size)
    local x,y,z=cf.RightVector,cf.UpVector,cf.LookVector
    local a,b,c=frame.RightVector,frame.UpVector,frame.LookVector
    local function extent(v) return (math.abs(v:Dot(x))*size.X+math.abs(v:Dot(y))*size.Y+math.abs(v:Dot(z))*size.Z)/2 end
    local q=frame:PointToObjectSpace(cf.Position)
    return q,V(extent(a),extent(b),extent(c))
end
function P.boxesOverlap(frame,cf1,s1,cf2,s2)
    local a,b=P.projectBox(frame,cf1,s1)
    local c,d=P.projectBox(frame,cf2,s2)
    return math.abs(a.X-c.X)<b.X+d.X and math.abs(a.Y-c.Y)<b.Y+d.Y and math.abs(a.Z-c.Z)<b.Z+d.Z
end
function P.clear(room,at,size,reserved,exclude)
    -- at is the cabinet's floor-centered pivot, -Z is customer side.
    local r,b=params(exclude)
    local w,h,d=size.X,size.Y,size.Z
    local pad=1.1
    local aisle=6
    local f=at.Position.Y
    local function checkBox(cf,v)
        for _,ob in ipairs(reserved or {}) do
            if P.boxesOverlap(room.CFrame,cf,v,ob.CFrame,ob.Size) then return false end
        end
        return #workspace:GetPartBoundsInBox(cf,v,b)==0
    end
    -- No volume occupied at any cabinet corner; front aisle must be walkable.
    for _,x in ipairs({-w/2-.3,w/2+.3}) do
        for _,z in ipairs({-d/2-.15,d/2-.15,-d/2-aisle}) do
            local p=at:PointToWorldSpace(V(x,0,z))
            if not inRoom(room,p,.08) then return false,"outside lobby" end
            local fy=floorAt(p,f,r)
            if not fy or math.abs(fy-f)>.25 then return false,"uneven/absent floor" end
        end
    end
    if not checkBox(at*CFrame.new(0,h/2+.13,0),V(w+pad,h,d+.24)) then return false,"cabinet space occupied" end
    if not checkBox(at*CFrame.new(0,2.65,-d/2-aisle/2-.08),V(w+pad,5,aisle-.12)) then return false,"customer aisle obstructed" end
    return true
end
-- Check actual continuous anchored wall, including both sides by an extra two
-- studs and three heights. A door, frame or opening is not a wall.
function P.wall(room,at,size,exclude)
    local r=params(exclude)
    local w,h,d=size.X,size.Y,size.Z
    local start=at*CFrame.new(0,0,d/2-.12)
    local f=at.LookVector
    local wallPart
    for _,x in ipairs({-w/2-2,-w/3,0,w/3,w/2+2}) do
        for _,y in ipairs({.65,2.8,math.min(h-.2,5.5)}) do
            local hit=workspace:Raycast(start:PointToWorldSpace(V(x,y,0)),-f*1.5,r)
            if not hit or not hit.Instance.Anchored or P.doorPart(hit.Instance) or hit.Normal:Dot(f)<.85 then
                return false,"wall discontinuity or doorway"
            end
            -- A broad, continuous single structural wall is conservative
            -- around even unnamed closed doors. Skip segmented walls.
            if wallPart and hit.Instance~=wallPart then return false,"wall segment edge" end
            wallPart=hit.Instance
        end
    end
    return true
end
function P.validate(room,at,size,reserved,exclude)
    local wall,why=P.wall(room,at,size,exclude)
    if not wall then return false,why end
    return P.clear(room,at,size,reserved,exclude)
end
function P.reserve(at,size)
    -- Reserve cabinet AND its access aisle; adjacent booths never overlap.
    return {CFrame=at*CFrame.new(0,math.max(size.Y,5)/2,-3),Size=V(size.X+1.2,math.max(size.Y,5)+.25,size.Z+6)}
end
-- Candidate positions follow the room's oriented perimeter, but actual wall
-- hits determine the depth, not the invisible zone's edge.
function P.find(room,size,reserved,exclude,near)
    local r=params(exclude)
    local sx,sz=room.Size.X/2,room.Size.Z/2
    local floor=room.FloorY
    local candidates={}
    for _,side in ipairs({{1,0},{-1,0},{0,1},{0,-1}}) do
        local x,z=side[1],side[2]
        local normal=room.CFrame:VectorToWorldSpace(V(-x,0,-z))
        local span=x~=0 and sz or sx
        local edge=x~=0 and sx or sz
        local start=-span+size.X/2+2.3
        local stop=span-size.X/2-2.3
        local spacing=math.max(1.5,math.min(3,size.X/2),(stop-start)/54)
        for offset=start,stop,spacing do
            if #candidates>=220 then break end
            local localPt=V(x*(edge-2.5)+(z~=0 and offset or 0),0,z*(edge-2.5)+(x~=0 and offset or 0))
            local a=room.CFrame:PointToWorldSpace(localPt)
            local origin=V(a.X,floor+2.8,a.Z)
            local hit=workspace:Raycast(origin,-normal*5.5,r)
            if hit and hit.Instance.Anchored and hit.Normal:Dot(normal)>.85 and not P.doorPart(hit.Instance) then
                local pos=V(hit.Position.X,floor,hit.Position.Z)+normal*(size.Z/2+.38)
                local fy=floorAt(pos,floor,r)
                if fy then
                    pos=V(pos.X,fy,pos.Z)
                    local at=CFrame.lookAt(pos,pos+normal)
                    table.insert(candidates,{At=at,Score=near and (near-pos).Magnitude or (pos-room.CFrame.Position).Magnitude})
                end
            end
        end
    end
    table.sort(candidates,function(a,b) return a.Score<b.Score end)
    for _,v in ipairs(candidates) do if P.validate(room,v.At,size,reserved,exclude) then return v.At end end
end
return P
