-- v1.1.27 | Studio-owned fixtures; only their illumination changes at runtime.
local L={}
local Lighting=game:GetService("Lighting")
local Run=game:GetService("RunService")
local Storage=game:GetService("ServerStorage")
local function folder()
    local direct=workspace:FindFirstChild("Lights")
    local map=workspace:FindFirstChild("WCEMap")
    local nested=map and map:FindFirstChild("Lights")
    assert(not (direct and nested and direct~=nested),"Both Workspace.Lights and WCEMap.Lights exist; pass the intended folder explicitly.")
    if direct or nested then return direct or nested end
    local found
    for _,o in ipairs(workspace:GetDescendants()) do
        if o:IsA("Folder") and o.Name=="Lights" then
            assert(not found,"Multiple nested Lights folders; use Workspace.Lights or WCEMap.Lights.")
            found=o
        end
    end
    return found
end
local function parts(o)
    if o:IsA("BasePart") then return o.CFrame,o.Size end
    if o:IsA("Model") and o:FindFirstChildWhichIsA("BasePart",true) then return o:GetBoundingBox() end
end
local function hasLight(o)
    for _,d in ipairs(o:GetDescendants()) do if d:IsA("Light") then return true end end
    return false
end
function L.night(hour,cfg)
    local on,off=cfg.OnHour,cfg.OffHour
    if on==off then return true end
    if on<off then return hour>=on and hour<off end
    return hour>=on or hour<off
end
local function height(cf,size)
    return math.abs(cf.RightVector.Y)*size.X+math.abs(cf.UpVector.Y)*size.Y+math.abs(cf.LookVector.Y)*size.Z
end
local function yaw(cf)
    local f=cf.LookVector
    if math.abs(f.X)+math.abs(f.Z)<.01 then return 0 end
    return math.atan2(-f.X,-f.Z)
end
local function sourceFor(root)
    local selected={}
    for _,o in ipairs(game:GetService("Selection"):Get()) do
        if o:IsA("Model") and o.Name=="CeilingLight" and not o:GetAttribute("WCE_CeilingFixture") then selected[#selected+1]=o end
    end
    if #selected==1 then return selected[1] end
    local candidates={}
    for _,container in ipairs({workspace,Storage,game:GetService("ReplicatedStorage")}) do
        for _,o in ipairs(container:GetDescendants()) do
            if o.Name=="CeilingLight" and o:IsA("Model") and not o:GetAttribute("WCE_CeilingFixture")
                and not o:IsDescendantOf(root) and not o:FindFirstAncestor("WCE_LightBackups") then
                candidates[#candidates+1]=o
            end
        end
    end
    assert(#candidates==1,"Select the original CeilingLight Model in Explorer before running ceilingLights().")
    return candidates[1]
end
function L.replace(cfg,root,source)
    assert(Run:IsStudio() and not Run:IsRunning(),"Ceiling replacement is Edit-mode only.")
    root=root or folder()
    assert(root and root:IsA("Folder") and root:IsDescendantOf(workspace),"Workspace Lights folder missing.")
    source=source or sourceFor(root)
    assert(source:IsA("Model") and source.Archivable,"CeilingLight must be an archivable Model.")
    local sourceBox,size=parts(source)
    assert(sourceBox and size.Y>.01 and size.X>.01 and size.Z>.01,"CeilingLight has no usable geometry.")
    local offset=source:GetPivot():ToObjectSpace(sourceBox)
    local needsEmitter=not hasLight(source)
    if needsEmitter then print("[WCE Lights] Source has no Light; each replacement gets an editable warm point light below the fixture.") end
    local fixtures={}
    local function visit(parent)
        for _,o in ipairs(parent:GetChildren()) do
            if o==source or o:GetAttribute("WCE_CeilingFixture") then continue end
            if o:IsA("Folder") then visit(o)
            elseif o:IsA("Model") or o:IsA("BasePart") then fixtures[#fixtures+1]=o end
        end
    end
    visit(root)
    local params=RaycastParams.new()
    params.FilterType=Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances={root,source}
    params.RespectCanCollide=true params.IgnoreWater=true
    local staged,skipped,inferred={},0,0
    for _,old in ipairs(fixtures) do
        local cf,dim=parts(old)
        if not cf or not dim or old:IsAncestorOf(source) then
            skipped+=1 warn("[WCE Lights] Skipped invalid/nested template: "..old:GetFullName()) continue
        end
        -- Do not accidentally replace a large ceiling slab that has a Light attached.
        if math.min(dim.X,dim.Z)>math.max(18,math.max(size.X,size.Z)*4) then
            skipped+=1 warn("[WCE Lights] Skipped unusually large fixture: "..old:GetFullName()) continue
        end
        local h=height(cf,dim)
        local origin=cf.Position-Vector3.new(0,h/2+.35,0)
        local hit=workspace:Raycast(origin,Vector3.new(0,h+cfg.SearchAbove+.35,0),params)
        local top=cf.Position.Y+h/2
        local found=hit and hit.Normal.Y<-.85
        local target
        if found then
            -- Align even modestly sloped ceilings. The top-center of the
            -- model bounding box lies on the hit plane, independent of pivot.
            local up=-hit.Normal
            local heading=CFrame.Angles(0,yaw(cf),0).LookVector
            local forward=(heading-up*heading:Dot(up)).Unit
            local right=forward:Cross(up).Unit
            target=CFrame.fromMatrix(hit.Position-up*size.Y/2,right,up,-forward)
        else
            inferred+=1 warn("[WCE Lights] No solid ceiling above "..old:GetFullName().."; using existing fixture top.")
            target=CFrame.new(cf.Position.X,top-size.Y/2,cf.Position.Z)*CFrame.Angles(0,yaw(cf),0)
        end
        local clone=source:Clone()
        if not clone then skipped+=1 continue end
        clone.Name="CeilingLight"
        for _,d in ipairs(clone:GetDescendants()) do
            if d:IsA("LuaSourceContainer") then d:Destroy()
            elseif d:IsA("BasePart") then d.Anchored=true
            elseif d:IsA("Light") then d.Enabled=false end
        end
        clone:PivotTo(target*offset:Inverse())
        if needsEmitter then
            local emitter
            local lowest=math.huge
            for _,d in ipairs(clone:GetDescendants()) do
                if d:IsA("BasePart") then
                    local y=d.Position.Y-height(d.CFrame,d.Size)/2
                    if y<lowest then lowest=y emitter=d end
                end
            end
            if emitter then
                local at=Instance.new("Attachment")
                at.Name="WCE_LightEmitter"
                at.Position=emitter.CFrame:PointToObjectSpace(Vector3.new(emitter.Position.X,lowest-.08,emitter.Position.Z))
                at.Parent=emitter
                local light=Instance.new("PointLight") light.Name="CeilingIllumination"
                light.Enabled=false light.Color=Color3.fromRGB(255,255,200)
                light.Brightness=1.5 light.Range=24 light.Shadows=true light.Parent=at
            end
        end
        clone:SetAttribute("WCE_CeilingFixture",true)
        clone:SetAttribute("WCE_PreviousFixture",old.Name)
        clone:SetAttribute("WCE_CeilingInferred",not found)
        staged[#staged+1]={Old=old,Parent=old.Parent,Clone=clone}
    end
    if #staged==0 then print("[WCE Lights] No additional fixtures to replace; skipped="..skipped) return 0 end
    local history=game:GetService("ChangeHistoryService")
    pcall(history.SetWaypoint,history,"Before WCE ceiling replacement")
    local backups=Storage:FindFirstChild("WCE_LightBackups")
    if not backups then backups=Instance.new("Folder") backups.Name="WCE_LightBackups" backups.Parent=Storage end
    local batch=Instance.new("Folder") batch.Name="Fixtures_"..os.date("!%Y%m%d_%H%M%S") batch.Parent=backups
    for _,entry in ipairs(staged) do
        entry.Old:SetAttribute("WCE_OriginalLightParent",entry.Parent:GetFullName())
        entry.Clone.Parent=entry.Parent
        entry.Old.Parent=batch
    end
    pcall(history.SetWaypoint,history,"Replace WCE ceiling fixtures")
    print(("[WCE Lights] Replaced %d | ceiling inferred %d | skipped %d | originals: %s"):format(#staged,inferred,skipped,batch:GetFullName()))
    return #staged
end
function L.start(cfg)
    local root=folder()
    if not root then warn("[WCE Lights] No Lights folder found.") return end
    local night=L.night(Lighting.ClockTime,cfg)
    local glow=setmetatable({},{__mode="k"})
    local function apply(o)
        if o:IsA("Light") then o.Enabled=night
        elseif o:IsA("BasePart") then
            if o.Material==Enum.Material.Neon then glow[o]=true end
            if glow[o] then o.Material=night and Enum.Material.Neon or Enum.Material.SmoothPlastic end
        end
    end
    local function refresh() for _,o in ipairs(root:GetDescendants()) do apply(o) end end
    refresh()
    root.DescendantAdded:Connect(apply)
    Lighting:GetPropertyChangedSignal("ClockTime"):Connect(function()
        local nextNight=L.night(Lighting.ClockTime,cfg)
        if nextNight~=night then night=nextNight refresh() end
    end)
    print("[WCE Lights] Night cycle active | "..root:GetFullName())
end
return L
