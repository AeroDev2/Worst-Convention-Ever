-- WCE v1.1.7 | The user's ElevatorFloor is the car. Geometry stays editable.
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
function P.prepare(root,base,cfg)
    assert(P.isPlatform(root,base),"Select an ElevatorFloor BasePart outside an authored elevator")
    assert(root.CFrame.UpVector:Dot(Vector3.yAxis)>.999,"ElevatorFloor must be upright")
    assert(root.CanCollide and root.Size.X>=4 and root.Size.Z>=4,"ElevatorFloor needs a solid walkable surface")
    for _,other in ipairs(root:GetConnectedParts(false)) do
        assert(other:IsDescendantOf(root),"ElevatorFloor is joined to stationary geometry")
    end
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
    return {Model=root,Root=root,Control=control,Bounds=bounds,Site=site,Floors=floors,Origin=origin,Simple=true}
end
function P.prepareAll(base,cfg)
    local result={}
    if not cfg.Enabled then return result end
    for _,p in ipairs(workspace:GetDescendants()) do
        if #result>=cfg.MaxCars then break end
        if P.isPlatform(p,base) then
            local ok,car=pcall(P.prepare,p,base,cfg)
            if ok then table.insert(result,car) print("[WCE Elevator] "..p:GetFullName().." | "..#car.Floors.." levels, "..(cfg.PlatformRise or 15).." studs apart")
            else U.warn("ElevatorFloor setup skipped: "..tostring(car)) end
        end
    end
    return result
end
return P
