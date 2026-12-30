-- v1.1.18 | Live two-hand aiming constraints, not a generated animation clip.
-- Stock fire/reload tracks take precedence. Only gun-tagged equipped tools
-- are affected, and the local visual pose never drives damage or locomotion.
local Run=game:GetService("RunService")
local Players=game:GetService("Players")
local Tags=game:GetService("CollectionService")
local player=Players.LocalPlayer
local poses={}
local grips={}
local controllers={}
local pending=setmetatable({},{__mode="k"})
local function write(j,value)
    poses[j]=j.Transform
    j.Transform=value
end
Run.PreAnimation:Connect(function()
    for j,base in pairs(grips) do
        if j.Parent then j.C0=base end
        grips[j]=nil
    end
    for j,base in pairs(poses) do
        if j.Parent then j.Transform=base end
        poses[j]=nil
    end
end)
local function clear(tool)
    local c=controllers[tool]
    if c then
        for _,o in ipairs(c.Objects or {}) do if o.Parent then o:Destroy() end end
        controllers[tool]=nil
    end
end
Tags:GetInstanceRemovedSignal("WCE_GunAim"):Connect(clear)
local function rig(tool)
    local char=tool.Parent
    local h=char and char:FindFirstChildOfClass("Humanoid")
    local root=char and char:FindFirstChild("HumanoidRootPart")
    local handle=tool:FindFirstChild("Handle")
    if not h or not root or not handle or h.Health<=0 or h.Sit or char:GetAttribute("WCE_Ragdolled") then return end
    local hand=char:FindFirstChild("Right Arm") or char:FindFirstChild("RightHand")
    local grip=handle:FindFirstChild("WCE_NPCGrip") or handle:FindFirstChild("RightGrip") or hand and hand:FindFirstChild("RightGrip")
    if not grip or not grip:IsA("JointInstance") or grip.Part0~=hand or grip.Part1~=handle then return end
    return char,h,root,grip
end
local function aim(tool,char,root,camera,now)
    local owner=Players:GetPlayerFromCharacter(char)
    local relative=char:GetAttribute("WCE_LookPose")
    local yaw,pitch=0,0
    if owner==player and camera.CameraType~=Enum.CameraType.Scriptable then
        local direction=root.CFrame:VectorToObjectSpace(camera.CFrame.LookVector)
        yaw=math.atan2(-direction.X,-direction.Z)
        pitch=math.asin(math.clamp(direction.Y,-1,1))
    elseif typeof(relative)=="Vector3" then yaw,pitch=relative.X,relative.Y+relative.Z
    elseif not owner then
        local shot=tool:GetAttribute("WCE_GunShotAt")
        if typeof(shot)=="number" and now-shot<3.5 then pitch=tool:GetAttribute("WCE_GunAimPitch") or 0 end
    end
    -- Small live recoil deflection only where the published fire clip is
    -- unavailable. It has no gameplay effect and does not simulate loading.
    local shot=tool:GetAttribute("WCE_GunShotAt")
    if typeof(shot)=="number" then
        local elapsed=math.max(0,now-shot)
        if elapsed<.23 then pitch+=math.rad(7)*(1-elapsed/.23) end
    end
    return root.CFrame.Rotation*CFrame.Angles(0,math.clamp(yaw,-math.rad(55),math.rad(55)),0)
        *CFrame.Angles(math.clamp(pitch,-math.rad(70),math.rad(70)),0,0)
end
local function support(tool,handleCF,grip)
    local handle=tool:FindFirstChild("Handle")
    local a=handle and handle:FindFirstChild("WCE_GunSupport")
    if a and a:IsA("Attachment") then return handleCF:PointToWorldSpace(a.Position) end
    -- Editable optional attachment on the original stock model; otherwise
    -- the secondary hand supports the forward portion near the main grip.
    local gripWorld=handleCF*grip.C1
    return gripWorld.Position+gripWorld.LookVector*.55-gripWorld.UpVector*.12
end
local function classic(tool,char,grip,orientation)
    local torso=char:FindFirstChild("Torso")
    local right=torso and torso:FindFirstChild("Right Shoulder")
    local left=torso and torso:FindFirstChild("Left Shoulder")
    if not right or not left or not right:IsA("Motor6D") or not left:IsA("Motor6D") then return end
    -- Rotation about the shoulder only; all actual joint positions and
    -- original weapon dimensions are retained.
    local rightBasis=torso.CFrame*right.C0
    -- R6 has no elbow. Bring the rigid right arm inward, and maintain
    -- the aim independently at the wrist. Both offsets are local visual
    -- corrections, restored before the next Animator step.
    local forward=(orientation.LookVector*.86-orientation.RightVector*.50-orientation.UpVector*.07).Unit
    local armUp=-forward
    local side=(orientation.RightVector-armUp*orientation.RightVector:Dot(armUp)).Unit
    local handRotation=CFrame.fromMatrix(Vector3.zero,side,armUp,side:Cross(armUp))
    local rightRotation=rightBasis.Rotation:Inverse()*handRotation*right.C1.Rotation
    write(right,rightRotation)
    local handCF=rightBasis*rightRotation*right.C1:Inverse()
    local authored=grip.C0
    grips[grip]=authored
    grip.C0=CFrame.new(authored.Position)*handCF.Rotation:Inverse()*orientation
    local handleCF=handCF*grip.C0*grip.C1:Inverse()
    local leftBasis=torso.CFrame*left.C0
    local down=support(tool,handleCF,grip)-leftBasis.Position
    if down.Magnitude>.05 then
        local up=-down.Unit
        local side=orientation.RightVector-up*orientation.RightVector:Dot(up)
        if side.Magnitude>.05 then
            side=side.Unit
            local rot=CFrame.fromMatrix(Vector3.zero,side,up,side:Cross(up))
            write(left,leftBasis.Rotation:Inverse()*rot*left.C1.Rotation)
        end
    end
end
-- R15 uses Roblox's native two-bone IK rather than overriding locomotion.
local function modern(tool,char,h,root,grip,orientation)
    local c=controllers[tool]
    if c and c.Char~=char then clear(tool) c=nil end
    if not c then
        c={Char=char,Objects={}} controllers[tool]=c
        for _,side in ipairs({"Right","Left"}) do
            local upper=char:FindFirstChild(side.."UpperArm")
            local hand=char:FindFirstChild(side.."Hand")
            if not upper or not hand then clear(tool) return end
            local target=Instance.new("Attachment") target.Name="WCE_LocalGun"..side target.Parent=root
            table.insert(c.Objects,target)
            local ik=Instance.new("IKControl")
            ik.Name="WCE_LocalGun"..side ik.Type=side=="Right" and Enum.IKControlType.Transform or Enum.IKControlType.Position
            ik.ChainRoot=upper ik.EndEffector=hand ik.Target=target ik.SmoothTime=.045
            ik.Priority=5 ik.Weight=1 ik.Parent=h
            table.insert(c.Objects,ik)
            c[side]=target c[side.."IK"]=ik
        end
    end
    local upper=char:FindFirstChild("RightUpperArm")
    if not upper then return end
    local shoulder=upper:FindFirstChild("RightShoulderRigAttachment")
    local pos=(shoulder and shoulder.WorldPosition or upper.Position)+orientation.LookVector*.86-orientation.RightVector*.48-orientation.UpVector*.22
    local right=CFrame.new(pos)*orientation*grip.C0.Rotation:Inverse()
    local handleCF=right*grip.C0*grip.C1:Inverse()
    c.Right.CFrame=root.CFrame:ToObjectSpace(right)
    c.Left.Position=root.CFrame:PointToObjectSpace(support(tool,handleCF,grip))
    c.RightIK.Enabled=true c.LeftIK.Enabled=true
end
local function step(tool,camera,now)
    local char,h,root,grip=rig(tool)
    if not char or (root.Position-camera.CFrame.Position).Magnitude>130 or tool:GetAttribute("WCE_GunStockAction")==true then
        local c=controllers[tool]
        if c then c.RightIK.Enabled=false c.LeftIK.Enabled=false end
        if not char then clear(tool) end
        return
    end
    local direction=aim(tool,char,root,camera,now)
    if h.RigType==Enum.HumanoidRigType.R6 then classic(tool,char,grip,direction)
    else modern(tool,char,h,root,grip,direction) end
end
Run.PreSimulation:Connect(function()
    local camera=workspace.CurrentCamera
    if not camera then return end
    local now=workspace:GetServerTimeNow()
    for _,tool in ipairs(Tags:GetTagged("WCE_GunAim")) do
        if not pending[tool] or now>=pending[tool] then
            local ok,err=pcall(step,tool,camera,now)
            if not ok then
                clear(tool)
                pending[tool]=now+5
                warn("[WCE Gun Aim] "..tostring(err))
            else pending[tool]=nil end
        end
    end
end)
