-- Roblox's stock R6 rig. No custom modeled geometry or unknown asset IDs.
local Players=game:GetService("Players")
local Art=require(script.Parent.MerchantArt)
local D={}
local bodies={"Head","Torso","Left Arm","Right Arm","Left Leg","Right Leg","HumanoidRootPart"}
local function valid(m)
    local h=m and m:IsA("Model") and m:FindFirstChildOfClass("Humanoid")
    if not h or h.RigType~=Enum.HumanoidRigType.R6 then return false end
    for _,name in ipairs(bodies) do
        local p=m:FindFirstChild(name)
        if not p or not p:IsA("BasePart") then return false end
    end
    return true
end
local function normalize(m)
    m.Name="PanelDummy"
    m:SetAttribute("WCE_VisualActor",true)
    m:SetAttribute("WCE_NoFire",true)
    m:SetAttribute("WCE_DisableRagdoll",true)
    for _,o in ipairs(m:GetDescendants()) do
        if o:IsA("LuaSourceContainer") or o:IsA("Accessory") or o:IsA("Clothing") or o:IsA("ShirtGraphic") or o:IsA("Decal") or o:IsA("Texture") then o:Destroy()
        elseif o:IsA("BasePart") then
            o.Anchored=true o.CanCollide=false o.CanTouch=false o.CanQuery=o.Name~="HumanoidRootPart"
            o.Color=Color3.new(1,1,1) o.Material=Enum.Material.SmoothPlastic
            o.Transparency=o.Name=="HumanoidRootPart" and 1 or 0
        elseif o:IsA("Humanoid") then
            o.DisplayDistanceType=Enum.HumanoidDisplayDistanceType.None
            o.HealthDisplayType=Enum.HumanoidHealthDisplayType.AlwaysOff
        end
    end
    m.Archivable=true
end
local pending=false
function D.prepare()
    local folder=Art.folders().EventActors
    local old=folder:FindFirstChild("PanelDummy")
    if valid(old) then normalize(old) return old end
    if pending then return nil end
    pending=true
    local d=Instance.new("HumanoidDescription")
    local white=Color3.new(1,1,1)
    d.HeadColor=white d.TorsoColor=white d.LeftArmColor=white d.RightArmColor=white d.LeftLegColor=white d.RightLegColor=white
    local ok,rig=pcall(Players.CreateHumanoidModelFromDescriptionAsync,Players,d,Enum.HumanoidRigType.R6)
    d:Destroy() pending=false
    if not ok or not valid(rig) then
        if ok and rig then rig:Destroy() end
        warn("[WCE Panel Dummy] Native R6 creation failed: "..tostring(rig))
        return nil
    end
    normalize(rig)
    if old then old:Destroy() end
    rig.Parent=folder
    print("[WCE Panel Dummy] Stock white R6 ready.")
    return rig
end
function D.spawn(point,face)
    local folder=Art.folders().EventActors
    local template=folder:FindFirstChild("PanelDummy")
    if not valid(template) then return nil end
    local m=template:Clone()
    local root=m:FindFirstChild("HumanoidRootPart")
    m.PrimaryPart=root
    local box,size=m:GetBoundingBox()
    local y=root.Position.Y-(box.Position.Y-size.Y/2)
    local at=point+Vector3.new(0,y,0)
    local flat=Vector3.new(face.X,at.Y,face.Z)
    m:PivotTo((flat-at).Magnitude>.01 and CFrame.lookAt(at,flat) or CFrame.new(at))
    m.Name="WCE_PracticeDummy"
    m.Parent=workspace
    return m,m:FindFirstChild("Torso")
end
return D
