-- WCE v1.1.32 | Native camera/control and stock animation; local arm viewmodel.
local Players=game:GetService("Players")
local RS=game:GetService("ReplicatedStorage")
local Run=game:GetService("RunService")
local UIS=game:GetService("UserInputService")
local VR=game:GetService("VRService")
local player=Players.LocalPlayer
local shared=RS:WaitForChild("WCE")
local remote=shared:WaitForChild("Gameplay")
local lookRemote=shared:WaitForChild("LookPose",10)
local config=require(shared:WaitForChild("Config"))
local Rules=require(shared:WaitForChild("LookRules"))
local cfg=config.FirstPerson
local scripts=player:WaitForChild("PlayerScripts")
local action=scripts:FindFirstChild("WCE_LocalAction")
if not action then action=Instance.new("BindableEvent") action.Name="WCE_LocalAction" action.Parent=scripts end
local zero=Vector3.zero
local localPose=zero
local controlled,poseCharacter,swap
local viewmodel,viewmodelFailed
local ok,library=pcall(function()
    return require(assert(script.Parent:WaitForChild("FirstPersonViewmodel",5),"FirstPersonViewmodel not synced"))
end)
if ok then
    local gui=player:WaitForChild("PlayerGui",10)
    if gui then viewmodel=library.new(gui) end
else warn("[WCE Viewmodel] "..tostring(library)) end
local lastSend=-math.huge
local lastSentCharacter
local rigs=setmetatable({},{__mode="k"})
local applied={}
local function pieces(char)
    if not char then return end
    return char:FindFirstChildOfClass("Humanoid"),char:FindFirstChild("HumanoidRootPart"),char:FindFirstChild("Head")
end
local function subject(camera,char,hum)
    local target=camera and camera.CameraSubject
    return target and (target==hum or target:IsDescendantOf(char))
end
local function firstPerson(camera,char,hum)
    return camera and camera.CameraType~=Enum.CameraType.Scriptable and subject(camera,char,hum)
        and (player.CameraMode==Enum.CameraMode.LockFirstPerson or (camera.CFrame.Position-camera.Focus.Position).Magnitude<1.15)
end
local function safe(char,h,root)
    return char and h and root and root:IsA("BasePart") and not root.Anchored and h.Health>0
        and not h.Sit and not h.SeatPart and not char:GetAttribute("WCE_Ragdolled")
end
local function flatLook(camera)
    local l=camera.CFrame.LookVector
    local v=Vector3.new(l.X,0,l.Z)
    if v.Magnitude<.02 then
        local r=camera.CFrame.RightVector
        v=Vector3.new(r.Z,0,-r.X)
    end
    return v.Magnitude>.001 and v.Unit or nil
end
local function clearSent()
    if lastSentCharacter and lookRemote then lookRemote:FireServer(lastSentCharacter,nil) end
    lastSentCharacter=nil lastSend=-math.huge
end
local function releaseBody()
    if controlled then
        local h=controlled.Hum
        -- A server ragdoll may intentionally have disabled AutoRotate.
        if h.Parent and h.Health>0 and not controlled.Char:GetAttribute("WCE_Ragdolled") then
            h.AutoRotate=controlled.Previous
        end
        controlled=nil
    end
    clearSent()
    localPose=zero poseCharacter=nil
end
local function capture(char)
    local camera=workspace.CurrentCamera
    local h,root,head=pieces(char)
    if not camera or not root or not h or camera.CameraType==Enum.CameraType.Scriptable or not subject(camera,char,h) then return end
    return {Old=char,OldRig=h.RigType.Name,Rotation=camera.CFrame.Rotation,
        Offset=camera.CFrame.Position-camera.Focus.Position,
        FocusOffset=camera.Focus.Position-(head and head.Position or root.Position),
        Expires=os.clock()+25}
end
local function beginSwap()
    swap=capture(player.Character) or swap
end
-- Capture the actual view immediately before the rig load, and again at
-- CharacterRemoving so looking around during a slow avatar load is preserved.
action.Event:Connect(function(kind)
    if kind=="RigBegin" then beginSwap()
    elseif kind=="Punch" and controlled then
        local camera=workspace.CurrentCamera
        local char=player.Character
        local h,root=pieces(char)
        if safe(char,h,root) and camera and firstPerson(camera,char,h) then
            local flat=flatLook(camera)
            if flat then
                -- The swing faces the view, so the authoritative root-facing
                -- punch check stays aligned without a client-chosen target.
                local velocity=root.AssemblyLinearVelocity
                root.CFrame=CFrame.lookAt(root.Position,root.Position+flat)
                root.AssemblyLinearVelocity=velocity
            end
        end
    end
end)
remote.OnClientEvent:Connect(function(kind,data)
    if kind~="RigStatus" or type(data)~="table" then return end
    if data.Busy then
        if not swap then beginSwap() end
    elseif swap and player.Character==swap.Old and not swap.Removed then
        -- Denial/no change: wait briefly in case character replication is
        -- still in flight; no effect on the existing camera meanwhile.
        swap.Expires=os.clock()+2
    end
end)
player.CharacterRemoving:Connect(function(char)
    if swap and swap.Old==char then
        local latest=capture(char)
        if latest then swap=latest end
        swap.Removed=true
    end
    releaseBody()
    if viewmodel then viewmodel:clear(false) end
    viewmodelFailed=nil
end)
-- Restore the view BEFORE the core movement controller reads its camera-
-- relative input on the new rig. Don't override mouse input continuously.
local function beforeInput()
    if not swap then return end
    if os.clock()>swap.Expires then swap=nil return end
    local char=player.Character
    if not char or char==swap.Old or swap.Applied then return end
    local h,root,head=pieces(char)
    local camera=workspace.CurrentCamera
    if not h or not root or not camera or camera.CameraType==Enum.CameraType.Scriptable then return end
    local focus=(head and head.Position or root.Position)+swap.FocusOffset
    camera.Focus=CFrame.new(focus)
    camera.CFrame=CFrame.new(focus+swap.Offset)*swap.Rotation
    -- Even if the camera subject replication arrives one frame late, give
    -- the movement controller the old view before it interprets held keys.
    if subject(camera,char,h) then swap.Applied=true swap.New=char end
end
Run:BindToRenderStep("WCE_RigViewBeforeInput",Enum.RenderPriority.Input.Value-1,beforeInput)

local function cameraStep(dt)
    local char=player.Character
    local h,root=pieces(char)
    local camera=workspace.CurrentCamera
    if swap and swap.Applied then
        if char==swap.New and camera and camera.CameraType~=Enum.CameraType.Scriptable then
            -- One correction after the native camera's subject-change tick.
            -- Future frames are entirely controlled by native input again.
            if camera.CFrame.LookVector:Dot(swap.Rotation.LookVector)<.995
                or math.abs((camera.CFrame.Position-camera.Focus.Position).Magnitude-swap.Offset.Magnitude)>.3 then
                local focus=camera.Focus.Position
                camera.CFrame=CFrame.new(focus+swap.Offset)*swap.Rotation
            end
        end
        swap=nil
    end
    local fp=char and h and firstPerson(camera,char,h)
    local eligible=cfg.Enabled and fp and safe(char,h,root) and not VR.VREnabled
        and not (swap and (swap.Removed or char~=swap.Old))
    local tool=char and char:FindFirstChildOfClass("Tool")
    local holding=tool and tool:GetAttribute("WCE_WeaponKind")~=nil
    if not eligible then releaseBody() return end
    if not controlled or controlled.Char~=char then
        releaseBody()
        controlled={Char=char,Hum=h,Previous=h.AutoRotate}
    end
    h.AutoRotate=false
    local flat=flatLook(camera)
    if not flat then return end
    local facing=root.CFrame:VectorToObjectSpace(flat)
    local yaw=math.atan2(-facing.X,-facing.Z)
    local move=root.CFrame:VectorToObjectSpace(h.MoveDirection)
    local moveYaw=math.atan2(-move.X,-move.Z)
    local correction=Rules.travelTurn(cfg,yaw,moveYaw,h.MoveDirection.Magnitude,dt,holding)
    if math.abs(correction)>.0001 then
        local velocity=root.AssemblyLinearVelocity
        root.CFrame=CFrame.new(root.Position)*CFrame.Angles(0,correction,0)*root.CFrame.Rotation
        -- Orientation only: retain the actual moving assembly's velocity.
        root.AssemblyLinearVelocity=velocity
        facing=root.CFrame:VectorToObjectSpace(flat)
        yaw=math.atan2(-facing.X,-facing.Z)
    end
    local pitch=math.asin(math.clamp(camera.CFrame.LookVector.Y,-1,1))
    local y,p,t=Rules.pose(cfg,yaw,pitch)
    local target=Vector3.new(y,p,t)
    localPose=localPose:Lerp(target,1-math.exp(-18*math.clamp(dt,0,.1)))
    -- Clamp immediately if a large direction change outruns the smoothing.
    local maxYaw=Rules.limits(cfg)
    localPose=Vector3.new(math.clamp(localPose.X,-maxYaw,maxYaw),localPose.Y,localPose.Z)
    poseCharacter=char
    local now=os.clock()
    if lookRemote and now-lastSend>=(cfg.SendInterval or .1) then
        lastSend=now lastSentCharacter=char
        lookRemote:FireServer(char,localPose)
    end
end
Run:BindToRenderStep("WCE_FirstPerson",Enum.RenderPriority.Camera.Value+3,cameraStep)
-- Mirror after native camera and our root-facing correction have both run.
Run:BindToRenderStep("WCE_Viewmodel",Enum.RenderPriority.Camera.Value+4,function()
    local char=player.Character
    local h,root=pieces(char)
    local camera=workspace.CurrentCamera
    local fp=char and h and firstPerson(camera,char,h)
    local eligible=cfg.Enabled and fp and safe(char,h,root) and not VR.VREnabled
        and not (swap and (swap.Removed or char~=swap.Old))
    local tool=char and char:FindFirstChildOfClass("Tool")
    if viewmodel and (not viewmodelFailed or viewmodelFailed~=char) then
        local worked,err=pcall(viewmodel.step,viewmodel,char,h,tool,camera,eligible,fp==true)
        if not worked then
            viewmodel:clear(fp==true) viewmodelFailed=char
            warn("[WCE Viewmodel] Presentation disabled for this character: "..tostring(err))
        end
    end
end)

-- Support both classic Motor6D joints and Roblox's newer R15
-- AnimationConstraint joints. Identify joints by body parts, not accessories.
local function endpoints(j)
    if j:IsA("Motor6D") then return j.Part0,j.Part1,j.C0.Rotation end
    if j:IsA("AnimationConstraint") and j.Attachment0 and j.Attachment1 then
        return j.Attachment0.Parent,j.Attachment1.Parent,j.Attachment0.CFrame.Rotation
    end
end
local function getRig(char,now)
    local r=rigs[char]
    if r and ((r.Neck and r.Neck.Joint.Parent and r.Hip and r.Hip.Joint.Parent) or now<r.NextScan) then return r end
    local pose=r and r.Pose or zero
    r={Pose=pose,NextScan=now+.5}
    for _,j in ipairs(char:GetDescendants()) do
        local a,b,basis=endpoints(j)
        if a and b and a.Parent==char and b.Parent==char then
            if b.Name=="Head" and (a.Name=="Torso" or a.Name=="UpperTorso") then
                r.Neck={Joint=j,Basis=basis}
            elseif (a.Name=="HumanoidRootPart" and b.Name=="Torso") or (a.Name=="LowerTorso" and b.Name=="UpperTorso") then
                r.Hip={Joint=j,Basis=basis}
            end
        end
    end
    rigs[char]=r
    return r
end
local function layer(info,rotation)
    if not info or not info.Joint.Parent then return end
    local j,basis=info.Joint,info.Basis
    local base=j.Transform
    local value=basis:Inverse()*rotation*basis*base
    j.Transform=value
    applied[j]={Base=base,Value=value}
end
-- Undo only the previous look offset before the Animator evaluates. This
-- prevents accumulation if a stock track does not key a particular joint.
Run.PreAnimation:Connect(function()
    for j,a in pairs(applied) do
        if j.Parent then j.Transform=a.Base end
        applied[j]=nil
    end
end)
Run.PreSimulation:Connect(function(dt)
    local camera=workspace.CurrentCamera
    if not camera then return end
    local now=os.clock()
    for _,p in ipairs(Players:GetPlayers()) do
        local char=p.Character
        if not char then continue end
        local h,root=pieces(char)
        if not safe(char,h,root) then continue end
        local target
        if p==player then
            if poseCharacter==char then target=localPose end
        elseif (root.Position-camera.CFrame.Position).Magnitude<=(cfg.RemoteRange or 120) then
            local v=char:GetAttribute("WCE_LookPose")
            if typeof(v)=="Vector3" then target=v end
        end
        local cached=rigs[char]
        if not target and (not cached or cached.Pose.Magnitude<.001) then continue end
        local r=getRig(char,now)
        if p==player then r.Pose=target or r.Pose:Lerp(zero,1-math.exp(-18*math.clamp(dt,0,.1)))
        else r.Pose=r.Pose:Lerp(target or zero,1-math.exp(-12*math.clamp(dt,0,.1))) end
        local v=r.Pose
        if v.Magnitude<.001 then continue end
        layer(r.Hip,CFrame.Angles(v.Z,0,0))
        layer(r.Neck,CFrame.Angles(0,v.X,0)*CFrame.Angles(v.Y,0,0))
    end
end)
