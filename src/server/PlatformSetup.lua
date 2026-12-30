-- WCE v1.1.7.1 | The user's ElevatorFloor is the car. Geometry stays editable.
local U=require(script.Parent.Util)
local P={}
local V=Vector3.new
local function folder(parent,name)
    local f=parent:FindFirstChild(name)
    if f then assert(f:IsA("Folder"),name.." must be a Folder") return f end
    f=Instance.new("Folder") f.Name=name f.Parent=parent return f
end
local function part(parent,name,cf,size,visible)
    local p=parent:FindFirstChild(name)
    if not p then
        p=Instance.new("Part") p.Name=name
        p.Size=size p.CFrame=cf p.Anchored=true
        p.CanCollide=false p.CanTouch=false p.CanQuery=false
        p.Transparency=visible and 0 or 1
        p.Material=Enum.Material.Metal p.Color=Color3.fromRGB(66,72,81)
        p.Parent=parent
    end
    assert(p:IsA("BasePart") and p.Anchored and not p.CanCollide,name.." must be an anchored noncolliding BasePart")
    return p
end
local function sign(p,text)
    -- One small physical face, not a billboard.
    if p:FindFirstChild("WCE_ElevatorSign") then return end
    local gui=Instance.new("SurfaceGui") gui.Name="WCE_ElevatorSign"
    gui.Face=Enum.NormalId.Front gui.SizingMode=Enum.SurfaceGuiSizingMode.PixelsPerStud
    gui.PixelsPerStud=80 gui.LightInfluence=0 gui.MaxDistance=30 gui.Parent=p
    local l=Instance.new("TextLabel") l.Size=UDim2.fromScale(1,1)
    l.BackgroundTransparency=1 l.TextColor3=Color3.fromRGB(239,241,242)
    l.Font=Enum.Font.GothamBold l.TextScaled=true l.TextWrapped=true l.Text=text l.Parent=gui
end
function P.offsets(count,rise)
    local result={}
    for i=1,count do result[i]=(i-1)*rise end
    return result
end
function P.isPlatform(p,base)
    if not p:IsA("BasePart") or p.Name~="ElevatorFloor" or p:GetAttribute("WCE_DisableElevator")==true then return false end
    local authored=base:FindFirstChild("Elevators")
    return not (authored and p:IsDescendantOf(authored))
end
-- Only the named floor and its two generated moving parts belong to this
-- simple car. Never infer that a whole model or nearby wall is cabin artwork.
function P.movingPart(root,p)
    return p==root or (p~=nil and p.Parent==root and p:IsA("BasePart")
        and (p.Name=="WCE_ElevatorControl" or p.Name=="WCE_ElevatorBounds"))
end
local function endpoints(j)
    if j:IsA("JointInstance") or j:IsA("WeldConstraint") then return j.Part0,j.Part1 end
    if j:IsA("Constraint") and not j:IsA("NoCollisionConstraint") then
        local a,b=j.Attachment0,j.Attachment1
        return a and a:FindFirstAncestorWhichIsA("BasePart"),b and b:FindFirstAncestorWhichIsA("BasePart")
    end
end
local function stationary(p,root)
    if p.Anchored then return true end
    local assembly=p.AssemblyRootPart
    return assembly and assembly~=root and not P.movingPart(root,assembly) and assembly.Anchored
end
-- Gather explicit links, including joints parented outside the platform and
-- inactive/conflicting joints that might become active once it is unanchored.
-- A plain floor-to-static weld can be disabled for this playtest. A motor,
-- spring, connection to free-moving art, etc. needs explicit author review.
function P.connectionPlan(root,joints)
    local disable,seen,known={},{},{}
    local function check(j)
        if seen[j] then return end
        seen[j]=true
        local a,b=endpoints(j)
        if not a or not b then return end
        local ma,mb=P.movingPart(root,a),P.movingPart(root,b)
        if ma==mb then return end
        local inside,outside=ma and a or b,ma and b or a
        if not j.Enabled then return end
        local staticWeld=j:IsA("Weld") or j:IsA("Snap") or j:IsA("ManualWeld")
            or j:IsA("WeldConstraint") or j:IsA("RigidConstraint")
        assert(inside==root and staticWeld and stationary(outside,root),
            "Unsupported elevator connection: "..j:GetFullName().." ("..j.ClassName..") to "..outside:GetFullName()
                ..". Separate this joint from ElevatorFloor; no other geometry was detached.")
        known[outside]=true
        table.insert(disable,{Joint=j,Outside=outside})
    end
    for _,j in ipairs(joints or {}) do check(j) end
    for _,j in ipairs(root:GetJoints()) do check(j) end
    -- Some engine queries report the source part itself. Ignore it explicitly.
    -- If there is an unexplained connection, never move the whole assembly.
    for _,p in ipairs(root:GetConnectedParts(false)) do
        assert(P.movingPart(root,p) or known[p],
            "Unresolved ElevatorFloor connection to "..p:GetFullName().."; inspect the floor's joints in Studio.")
    end
    return disable
end
function P.disableStaticLinks(plan)
    local changed={}
    local ok,err=pcall(function()
        for _,entry in ipairs(plan) do
            local j=entry.Joint
            if j.Enabled then
                j.Enabled=false
                table.insert(changed,entry)
            end
        end
    end)
    if not ok then
        for _,entry in ipairs(changed) do pcall(function() entry.Joint.Enabled=true end) end
        error("Could not isolate elevator; prior joints restored: "..tostring(err))
    end
    for _,entry in ipairs(changed) do
        print("[WCE Elevator] Temporarily disabled only "..entry.Joint:GetFullName().." -> "..entry.Outside:GetFullName())
    end
    return #changed
end
function P.externalPart(root)
    for _,p in ipairs(root:GetConnectedParts(true)) do
        if not P.movingPart(root,p) then return p end
    end
    return nil
end
local function siteFor(base,root)
    local all=folder(base,"ElevatorPlatforms")
    for _,site in ipairs(all:GetChildren()) do
        local ref=site:FindFirstChild("Platform")
        if site:IsA("Folder") and ref and ref:IsA("ObjectValue") and ref.Value==root then return site end
    end
    local site=Instance.new("Folder") site.Name="Platform_"..tostring(#all:GetChildren()+1)
    local ref=Instance.new("ObjectValue") ref.Name="Platform" ref.Value=root ref.Parent=site
    site.Parent=all return site
end
local function landing(root,stop,dir,exclude)
    local localDir=V(dir.X,0,dir.Z)
    local outward=stop:VectorToWorldSpace(localDir)
    -- Behind the entrance, not on the moving platform or inside the shaft.
    local extent=math.abs(dir.X)*root.Size.X/2+math.abs(dir.Z)*root.Size.Z/2
    local expected=stop.Position.Y+root.Size.Y/2
    local edge=stop.Position+outward*(extent+4)
    local params=RaycastParams.new()
    params.FilterType=Enum.RaycastFilterType.Exclude params.FilterDescendantsInstances=exclude
    params.RespectCanCollide=true params.IgnoreWater=true
    local function surface(point)
        local probe=V(point.X,expected+3,point.Z)
        local hit=workspace:Raycast(probe,V(0,-6,0),params)
        if hit and hit.Normal.Y>=.7 and math.abs(hit.Position.Y-expected)<=2.5 then return hit.Position end
    end
    local center=surface(edge)
    if not center then return end
    -- Find real openings automatically (the uploaded shaft alternates sides).
    local inside=V(stop.Position.X,center.Y+2.6,stop.Position.Z)
    if workspace:Raycast(inside,V(center.X,center.Y+2.6,center.Z)-inside,params) then return end
    local side=V(-outward.Z,0,outward.X)
    local point=surface(center+side*2.5) or surface(center-side*2.5) or center
    if (point-center).Magnitude>3.2 then return end
    local call=point+V(0,2.3,0)
    return CFrame.lookAt(call,call+outward),CFrame.lookAt(center+V(0,3.2,0),center+V(0,3.2,0)+outward)
end
local dirs={V(1,0,0),V(-1,0,0),V(0,0,1),V(0,0,-1)}
function P.prepare(root,base,cfg,joints,runtime)
    assert(P.isPlatform(root,base),"Select an ElevatorFloor BasePart outside an authored elevator")
    assert(root.CFrame.UpVector:Dot(Vector3.yAxis)>.999,"ElevatorFloor must be upright")
    assert(root.CanCollide and root.Size.X>=4 and root.Size.Z>=4,"ElevatorFloor needs a solid walkable surface")
    local isolation=P.connectionPlan(root,joints)
    local count=cfg.PlatformFloors or 5
    local rise=cfg.PlatformRise or 15
    assert(U.integer(count,2,cfg.MaxFloors) and rise>0 and (count-1)*rise<=cfg.MaxTravel,"Invalid platform travel")
    local site=siteFor(base,root)
    root.Anchored=true -- authored floor is the original, not a cloned replacement
    local origin=root.CFrame
    local corner=origin*CFrame.new(root.Size.X/2-1.05,root.Size.Y/2+1.35,root.Size.Z/2-1.05)
    local control=part(root,"WCE_ElevatorControl",corner,V(.85,2.5,.55),true)
    -- Re-align the generated moving control if the floor was moved in Edit mode.
    if control:GetAttribute("WCE_CustomPosition")~=true then control.CFrame=corner end
    sign(control,"FLOOR\nSELECT")
    local bounds=part(root,"WCE_ElevatorBounds",origin*CFrame.new(0,root.Size.Y/2+4,0),V(root.Size.X,8,root.Size.Z),false)
    bounds.CFrame=origin*CFrame.new(0,root.Size.Y/2+4,0)
    bounds.Size=V(root.Size.X,8,root.Size.Z)
    local floors={}
    for i,target in ipairs(P.offsets(count,rise)) do
        local cf=origin+V(0,target,0)
        local f=folder(site,"Floor"..i)
        local stop=part(f,"Stop",cf,V(.2,.2,.2),false) stop.CFrame=cf
        local calls={}
        for _,c in ipairs(f:GetChildren()) do
            if c:IsA("BasePart") and c.Name:match("^Call%d+$") and c.Anchored and not c.CanCollide then
                local rescue=f:FindFirstChild(c.Name:gsub("Call","Rescue"))
                table.insert(calls,{Call=c,Rescue=rescue and rescue:IsA("BasePart") and rescue.Anchored and rescue or nil})
            end
        end
        -- Authored call buttons remain where the builder puts them. Detect real
        -- landing floors for missing call positions, never put a call in thin air.
        if #calls==0 then
            for j,dir in ipairs(dirs) do
                local callCF,rescueCF=landing(root,cf,dir,{root,site})
                if callCF then
                    local c=part(f,"Call"..j,callCF,V(.8,1.25,.25),true)
                    sign(c,"CALL\n"..i)
                    local rescue=part(f,"Rescue"..j,rescueCF,V(.4,.4,.4),false)
                    table.insert(calls,{Call=c,Rescue=rescue})
                end
            end
        end
        if #calls==0 then U.warn("ElevatorFloor level "..i.." has no verified landing; place a Call1 and Rescue1 in "..f:GetFullName()) end
        local safe=calls[1] and calls[1].Rescue
        table.insert(floors,{Id=tostring(i),Label="Floor "..i,Stop=stop,Target=target,Calls=calls,Rescue=safe,Doors={}})
    end
    -- The shaft is for players, not a new circulation destination while the
    -- open platform is absent. Existing no-walk system reads this before NPC init.
    local zones=folder(base,"NPCNoWalkZones")
    local zone=part(zones,"WCE_ElevatorNoWalk_"..site.Name,origin+V(0,(count-1)*rise/2+3,0),
        V(root.Size.X+.1,(count-1)*rise+10,root.Size.Z+.1),false)
    zone.Size=V(root.Size.X+.1,(count-1)*rise+10,root.Size.Z+.1)
    zone.CFrame=origin+V(0,(count-1)*rise/2+3,0)
    -- Only isolate during Play. Edit-mode setup leaves every authored joint
    -- intact, so stopping the playtest reverts any temporary disconnection.
    local released=0
    if runtime then released=P.disableStaticLinks(isolation)
    elseif #isolation>0 then
        print("[WCE Elevator] "..#isolation.." stationary floor link(s) will be temporarily isolated only during Play.")
    end
    root:SetAttribute("WCE_ElevatorIsolatedLinks",released)
    return {Model=root,Root=root,Control=control,Bounds=bounds,Site=site,Floors=floors,Origin=origin,Simple=true,VerifyIsolation=P.externalPart}
end
function P.prepareAll(base,cfg,runtime)
    local result={}
    if not cfg.Enabled then return result end
    local objects=workspace:GetDescendants()
    local joints={}
    for _,obj in ipairs(objects) do
        if obj:IsA("JointInstance") or obj:IsA("WeldConstraint") or obj:IsA("Constraint") then table.insert(joints,obj) end
    end
    for _,p in ipairs(objects) do
        if #result>=cfg.MaxCars then break end
        if P.isPlatform(p,base) then
            local ok,car=pcall(P.prepare,p,base,cfg,joints,runtime)
            if ok then table.insert(result,car) print("[WCE Elevator] "..p:GetFullName().." | "..#car.Floors.." levels, "..(cfg.PlatformRise or 15).." studs apart")
            else U.warn("ElevatorFloor setup skipped: "..tostring(car)) end
        end
    end
    if #result==0 then U.warn("No named ElevatorFloor registered; see the specific elevator setup message above.") end
    return result
end
return P
