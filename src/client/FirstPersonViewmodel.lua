-- v1.1.32 | Render-only viewmodel: mirror native animated parts inside
-- a PlayerGui WorldModel, outside Workspace physics and collision handling.
-- Only the camera-local presentation is offset to keep the shoulder ends out
-- of the view frustum. No custom clips, new mesh art, or server hitboxes.
local Tags=game:GetService("CollectionService")
local M={}
M.__index=M
local side={
    ["Right Arm"]="Right",RightUpperArm="Right",RightLowerArm="Right",RightHand="Right",
    ["Left Arm"]="Left",LeftUpperArm="Left",LeftLowerArm="Left",LeftHand="Left"}
local upper={["Right Arm"]=true,["Left Arm"]=true,RightUpperArm=true,LeftUpperArm=true}
local body={Head=true,Torso=true,UpperTorso=true,LowerTorso=true,HumanoidRootPart=true,
    ["Right Leg"]=true,["Left Leg"]=true,RightUpperLeg=true,RightLowerLeg=true,RightFoot=true,
    LeftUpperLeg=true,LeftLowerLeg=true,LeftFoot=true}
local function visual(o)
    return o:IsA("DataModelMesh") or o:IsA("Decal") or o:IsA("Texture") or o:IsA("SurfaceAppearance")
end
local function barePart(src)
    local p=src:Clone()
    if not p then return end
    for _,child in ipairs(p:GetChildren()) do
        if visual(child) then
            child:ClearAllChildren()
            if child:IsA("Decal") then child.LocalTransparencyModifier=0 end
        else child:Destroy() end
    end
    for _,tag in ipairs(Tags:GetTags(p)) do Tags:RemoveTag(p,tag) end
    for attr in pairs(p:GetAttributes()) do p:SetAttribute(attr,nil) end
    p.Anchored=true p.CanCollide=false p.CanTouch=false p.CanQuery=false p.CastShadow=false
    p.LocalTransparencyModifier=0
    return p
end
-- For a perspective camera, a point with camera-space height y and depth d
-- is below the viewport when y + d*tan(verticalFov/2) < 0. Enforce that
-- inequality for the entire proximal 20% of the upper arm, not just center.
-- A cap wholly behind the camera is already invisible.
function M.capDrop(points,tangent,margin)
    local furthest=-math.huge
    local drop=0
    for _,p in ipairs(points) do
        furthest=math.max(furthest,p.Depth)
        drop=math.max(drop,p.Y+p.Depth*tangent+margin)
    end
    return furthest<=0 and 0 or drop
end
local function shoulderDrop(camera,part)
    local h=part.Size*.5
    local points={}
    for _,y in ipairs({h.Y,h.Y*.60}) do
        for _,x in ipairs({-h.X,h.X}) do
            for _,z in ipairs({-h.Z,h.Z}) do
                local p=camera.CFrame:PointToObjectSpace(part.CFrame:PointToWorldSpace(Vector3.new(x,y,z)))
                points[#points+1]={Y=p.Y,Depth=-p.Z}
            end
        end
    end
    return M.capDrop(points,math.tan(math.rad(camera.FieldOfView*.5)),.12)
end
function M.new(playerGui)
    return setmetatable({playerGui=playerGui,arms={},tools={},hidden={},shell={},connections={}},M)
end
function M:clear(fp)
    for src,kind in pairs(self.hidden) do
        if src.Parent and src.LocalTransparencyModifier==1 then
            -- Native camera owns normal character fading outside FP; tools
            -- must be visible again immediately after leaving the local view.
            src.LocalTransparencyModifier=kind=="arm" and fp and 1 or 0
        end
    end
    for _,c in ipairs(self.connections) do c:Disconnect() end
    self.connections={} self.hidden={} self.arms={} self.tools={} self.shell={}
    -- Also cover a detached model if construction failed before parenting.
    if self.model and not self.model.Parent then self.model:Destroy() end
    if self.gui then self.gui:Destroy() end
    self.gui=nil self.frame=nil self.renderCamera=nil self.world=nil
    self.model=nil self.char=nil self.tool=nil self.camera=nil self.dirty=nil
end
function M:build(char,h,tool,camera)
    self:clear(true)
    self.char=char self.tool=tool self.camera=camera
    -- A camera descendant is still inside Workspace. Use a dedicated
    -- WorldModel in a transparent full-screen viewport instead: its parts
    -- are rendered but never simulated by Workspace physics.
    local gui=Instance.new("ScreenGui") self.gui=gui
    gui.Name="WCE_FirstPersonOverlay" gui.ResetOnSpawn=false
    gui.DisplayOrder=-10 gui.IgnoreGuiInset=true
    gui.ScreenInsets=Enum.ScreenInsets.None gui.ClipToDeviceSafeArea=false
    local frame=Instance.new("ViewportFrame") self.frame=frame
    frame.Name="Arms" frame.Size=UDim2.fromScale(1,1)
    frame.BackgroundTransparency=1 frame.BorderSizePixel=0
    frame.Active=false frame.Selectable=false frame.Interactable=false
    frame.Ambient=Color3.fromRGB(180,180,180) frame.LightColor=Color3.fromRGB(220,220,220)
    frame.LightDirection=Vector3.new(-1,-1,-1)
    frame.Parent=gui
    local renderCamera=Instance.new("Camera") self.renderCamera=renderCamera
    renderCamera.FieldOfViewMode=Enum.FieldOfViewMode.Vertical
    renderCamera.CFrame=CFrame.identity renderCamera.Focus=CFrame.new(0,0,-5)
    renderCamera.Parent=frame frame.CurrentCamera=renderCamera
    local world=Instance.new("WorldModel") self.world=world world.Parent=frame
    local model=Instance.new("Model") model.Name="WCE_LocalViewmodel" self.model=model
    model.Parent=world
    -- Preserve classic shirt rendering on authentic rig pieces. Only the
    -- arms are rendered; the anchored body shell supports native clothing.
    local humanoid=Instance.new("Humanoid")
    humanoid.Name="Humanoid" humanoid.RequiresNeck=false
    humanoid.BreakJointsOnDeath=false humanoid.EvaluateStateMachine=false
    humanoid.DisplayDistanceType=Enum.HumanoidDisplayDistanceType.None
    humanoid.RigType=h.RigType humanoid.Parent=model
    for _,src in ipairs(char:GetChildren()) do
        if src:IsA("BasePart") and (side[src.Name] or body[src.Name]) then
            local copy=barePart(src)
            if copy then
                copy.Parent=model
                if side[src.Name] then self.arms[src]=copy
                else
                    copy.Transparency=1 copy.LocalTransparencyModifier=1
                    for _,o in ipairs(copy:GetChildren()) do if o:IsA("Decal") then o:Destroy() end end
                    self.shell[src]=copy
                end
            end
        elseif src:IsA("Shirt") or src:IsA("Pants") or src:IsA("BodyColors") or src:IsA("CharacterMesh") then
            local copy=src:Clone()
            if copy then copy:ClearAllChildren() copy.Parent=model end
        end
    end
    if model:FindFirstChild("HumanoidRootPart") then model.PrimaryPart=model.HumanoidRootPart end
    -- Keep equipped gear aligned with the same offset as both animated arms.
    -- Do not clone Tools, emitters, joints, remote events or executable code.
    if tool then
        local gear=Instance.new("Folder") gear.Name="Equipment" gear.Parent=model
        local count=0
        for _,src in ipairs(tool:GetDescendants()) do
            if src:IsA("BasePart") then
                count+=1
                if count>64 then
                    -- Never display a half-cloned unusually large Tool.
                    gear:ClearAllChildren() self.tools={} break
                end
                local copy=barePart(src)
                if copy then copy.Parent=gear self.tools[src]=copy end
            end
        end
    end
    local function invalidate(o)
        if o:IsA("Shirt") or o:IsA("Pants") or o:IsA("BodyColors") or o:IsA("CharacterMesh")
            or (visual(o) and o.Parent and (side[o.Parent.Name] or tool and o:IsDescendantOf(tool)))
            or (o:IsA("BasePart") and (side[o.Name] or body[o.Name] or tool and o:IsDescendantOf(tool))) then self.dirty=true end
    end
    self.connections={char.DescendantAdded:Connect(invalidate),char.DescendantRemoving:Connect(invalidate)}
    for _,o in ipairs(char:GetChildren()) do
        if o:IsA("Shirt") or o:IsA("Pants") or o:IsA("BodyColors") or o:IsA("CharacterMesh") then
            self.connections[#self.connections+1]=o.Changed:Connect(function() self.dirty=true end)
        end
    end
    -- Parent only after construction; the first rendered frame is positioned
    -- in step() before it becomes visible.
end
function M:hide(src,kind)
    self.hidden[src]=kind src.LocalTransparencyModifier=1
    -- Native transparency controller also handles Decal/Texture separately.
    for _,o in ipairs(src:GetChildren()) do
        if o:IsA("Decal") then self.hidden[o]=kind o.LocalTransparencyModifier=1 end
    end
end
function M:step(char,h,tool,camera,eligible,fp)
    if not eligible then
        if self.model then self:clear(fp) end
        return
    end
    if self.char~=char or self.tool~=tool or self.camera~=camera or self.dirty or not self.model then
        self:build(char,h,tool,camera)
    end
    local drops={Right=0,Left=0}
    for src in pairs(self.arms) do
        if upper[src.Name] and src.Parent==char then
            local k=side[src.Name] drops[k]=math.max(drops[k],shoulderDrop(camera,src))
        end
    end
    -- For a two-handed tool one common translation preserves the grip.
    if next(self.tools) then
        local d=math.max(drops.Right,drops.Left) drops.Right=d drops.Left=d
    end
    local view=camera.CFrame
    self.renderCamera.FieldOfView=camera.FieldOfView
    for src,copy in pairs(self.shell) do
        if src.Parent then
            copy.CFrame=view:ToObjectSpace(src.CFrame)
            copy.Size=src.Size copy.LocalTransparencyModifier=1
        end
    end
    for src,copy in pairs(self.arms) do
        if src.Parent==char then
            copy.Size=src.Size copy.CFrame=view:ToObjectSpace(src.CFrame)-Vector3.new(0,drops[side[src.Name]],0)
            copy.Transparency=src.Transparency
            self:hide(src,"arm")
        else self.dirty=true end
    end
    for src,copy in pairs(self.tools) do
        if tool and src:IsDescendantOf(tool) then
            copy.CFrame=view:ToObjectSpace(src.CFrame)-Vector3.new(0,drops.Right,0)
            copy.Size=src.Size copy.Transparency=src.Transparency
            self:hide(src,"tool")
        else self.dirty=true end
    end
    if self.gui.Parent~=self.playerGui then self.gui.Parent=self.playerGui end
end
return M
