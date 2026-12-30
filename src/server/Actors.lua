-- Harmless scene actors, replaceable with authored pose rigs | v0.10.0
local SS=game:GetService("ServerStorage")
local ReplicatedStorage=game:GetService("ReplicatedStorage")
local U=require(script.Parent.Util)
local Actors={}
function Actors.template(name)
    local assets=SS:FindFirstChild("WCEAssets")
    local folder=assets and assets:FindFirstChild("EventActors")
    local template=folder and folder:FindFirstChild(name)
    return template and template:IsA("Model") and template.Archivable and template or nil
end
function Actors.sanitize(model,visual)
    for _,x in ipairs(model:GetDescendants()) do
        if x:IsA("LuaSourceContainer") or x:IsA("ProximityPrompt") or x:IsA("ClickDetector") or x:IsA("Tool") then
            x:Destroy()
        elseif x:IsA("BasePart") and visual then
            x.Anchored=true x.CanCollide=false x.CanTouch=false x.CanQuery=false x.Massless=true
        end
    end
end
local function part(model,name,size,cf,color,shape)
    local p=Instance.new("Part")
    p.Name=name p.Size=size p.CFrame=cf p.Color=color
    p.Anchored=true p.CanCollide=false p.CanTouch=false p.CanQuery=false
    p.Material=Enum.Material.SmoothPlastic
    if shape then p.Shape=shape end
    p.Parent=model
    return p
end
local function fallback(kind)
    local model=Instance.new("Model") model.Name=kind
    local base=part(model,"Pivot",Vector3.new(0.2,0.2,0.2),CFrame.new(),Color3.new(0,0,0))
    base.Transparency=1 model.PrimaryPart=base
    model:SetAttribute("WCE_FallbackActor",true)
    local body=kind=="Knight" and Color3.fromRGB(120,135,150) or kind=="Wizard" and Color3.fromRGB(120,65,180)
        or Color3.fromRGB(240,106,58)
    local skin=Color3.fromRGB(241,204,154)
    local pants=kind=="RidiculousAttendee" and Color3.fromRGB(40,210,155) or Color3.fromRGB(65,65,92)
    part(model,"Torso",Vector3.new(2,2,1),CFrame.new(0,3,0),body)
    part(model,"Head",Vector3.new(1.5,1.25,1.3),CFrame.new(0,4.65,0),skin)
    part(model,"LeftLeg",Vector3.new(0.85,2,0.85),CFrame.new(-0.52,1,0),pants)
    part(model,"RightLeg",Vector3.new(0.85,2,0.85),CFrame.new(0.52,1,0),pants)
    part(model,"LeftArm",Vector3.new(0.8,1.8,0.8),CFrame.new(-1.4,3,0),kind=="RidiculousAttendee" and pants or body)
    part(model,"RightArm",Vector3.new(0.8,1.8,0.8),CFrame.new(1.4,3,0),body)
    if kind=="Knight" then
        part(model,"Helmet",Vector3.new(1.72,0.65,1.5),CFrame.new(0,5.1,0),Color3.fromRGB(160,170,180))
        part(model,"ToySword",Vector3.new(0.28,2.65,0.22),CFrame.new(1.48,4.1,-0.5)*CFrame.Angles(0,0,-0.28),Color3.fromRGB(200,220,230))
        part(model,"SwordGuard",Vector3.new(0.9,0.2,0.3),CFrame.new(1.48,3.3,-0.5),Color3.fromRGB(244,185,61))
    elseif kind=="Wizard" then
        part(model,"HatBrim",Vector3.new(2.7,0.22,2.7),CFrame.new(0,5.26,0),body)
        part(model,"HatTall",Vector3.new(1.2,1.6,1.2),CFrame.new(0.15,6,0)*CFrame.Angles(0,0,0.18),body)
        part(model,"Staff",Vector3.new(0.22,4.7,0.22),CFrame.new(1.5,2.6,-0.45),Color3.fromRGB(125,80,48))
        part(model,"StaffOrb",Vector3.new(0.7,0.7,0.7),CFrame.new(1.5,5,-0.45),Color3.fromRGB(56,230,224),Enum.PartType.Ball)
    elseif kind=="RidiculousAttendee" then
        part(model,"EnormousBrim",Vector3.new(4,0.3,3.6),CFrame.new(0,5.35,0),Color3.fromRGB(255,206,58))
        part(model,"HatStack",Vector3.new(1.15,1.8,1.1),CFrame.new(0.3,6.2,0)*CFrame.Angles(0,0,-0.21),Color3.fromRGB(226,74,164))
        part(model,"OversizedBowtie",Vector3.new(2.7,0.57,0.35),CFrame.new(0,3.4,-0.6),Color3.fromRGB(110,80,235))
        part(model,"Backpack",Vector3.new(1.8,2,1.4),CFrame.new(0,3,1),Color3.fromRGB(140,237,65))
    end
    return model
end
function Actors.create(kind,parent,cf,override)
    local template=override or Actors.template(kind)
    local clone=template and template:Clone() or nil
    if clone and not clone:FindFirstChildWhichIsA("BasePart",true) then clone:Destroy() clone=nil end
    local model=clone or fallback(kind)
    model.Name="WCE_"..kind
    model:SetAttribute("WCE_VisualActor",true)
    model:SetAttribute("WCE_NPCRole",kind=="TutorialBuyer" and "Tutorial" or "Event")
    Actors.sanitize(model,true)
    model:PivotTo(cf)
    model.Parent=parent
    -- Optional authored animation: only a connected rig is allowed to unanchor its limbs.
    local anchor=U.part(model,"HumanoidRootPart") or model.PrimaryPart
    local animation=model:FindFirstChild("Walk",true)
    local hum=model:FindFirstChildOfClass("Humanoid")
    local controller=model:FindFirstChildOfClass("AnimationController")
    local track
    if hum then hum.AutoRotate=false hum.DisplayDistanceType=Enum.HumanoidDisplayDistanceType.None end
    if anchor and animation and animation:IsA("Animation") and (hum or controller) then
        local container=hum or controller
        local animator=container:FindFirstChildOfClass("Animator") or Instance.new("Animator",container)
        local ok,result=pcall(function()
            local t=animator:LoadAnimation(animation)
            t.Looped=true t:Play(0.15)
            return t
        end)
        if ok then
            track=result
            for _,p in ipairs(anchor:GetConnectedParts(true)) do if p:IsDescendantOf(model) and p~=anchor then p.Anchored=false end end
        else U.warn("Actor animation unavailable: "..kind) end
    end
    return model,track
end
function Actors.pose(model,cf,phase)
    if not model or not model.Parent then return end
    model:PivotTo(cf)
    if model:GetAttribute("WCE_FallbackActor") then
        local stride=math.sin(phase)*0.45
        for _,spec in ipairs({{"LeftLeg",-.52,2,stride,1},{"RightLeg",.52,2,-stride,1},
            {"LeftArm",-1.4,3.8,-stride,0.8},{"RightArm",1.4,3.8,stride,0.8}}) do
            local limb=model:FindFirstChild(spec[1])
            if limb then limb.CFrame=cf*CFrame.new(spec[2],spec[3],0)*CFrame.Angles(spec[4],0,0)*CFrame.new(0,-spec[5],0) end
        end
    end
end
function Actors.hat(ctx,model,id)
    local ok,err=pcall(function() ctx.npcs:wear({Model=model,Hum=model:FindFirstChildOfClass("Humanoid")},id) end)
    if not ok then U.warn("Tutorial hat visual unavailable: "..tostring(err)) end
    -- All spawned scene art must remain harmless, even a wearable tool substitute.
    for _,x in ipairs(model:GetDescendants()) do
        if x:IsA("BasePart") then x.CanCollide=false x.CanTouch=false x.CanQuery=false end
    end
end
return Actors
