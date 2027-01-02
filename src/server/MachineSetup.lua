-- Explicit Edit-mode tools. No imported scripts or permanent art generated at startup.
local SS=game:GetService("ServerStorage")
local Selection=game:GetService("Selection")
local RunService=game:GetService("RunService")
local Tags=game:GetService("CollectionService")
local M=require(script.Parent.MachineMechanics)
local S={}
local function edit()
    assert(RunService:IsStudio() and not RunService:IsRunning(),"Stop Play before editing machines")
end
local function folder(parent,name)
    local x=parent:FindFirstChild(name)
    if not x then x=Instance.new("Folder") x.Name=name x.Parent=parent end
    assert(x:IsA("Folder"),name.." must be a Folder")
    return x
end
local function selected(class)
    local s=Selection:Get()
    assert(#s==1 and s[1]:IsA(class),"Select one "..class)
    return s[1]
end
local function part(parent,name,cf,size,color,transparency,collide)
    local p=Instance.new("Part")
    p.Name=name p.CFrame=cf p.Size=size p.Anchored=true
    p.Color=color or Color3.fromRGB(230,230,255) p.Transparency=transparency or 0
    p.CanCollide=collide==true p.CanTouch=false p.CanQuery=collide==true
    p.Parent=parent
    return p
end
local function marker(parent,name,cf,size)
    local p=parent:FindFirstChild(name)
    if p then assert(p:IsA("BasePart"),name.." must be a BasePart") return p end
    local p=part(parent,name,cf,size or Vector3.new(.25,.25,.25),nil,1,false)
    p:SetAttribute("WCE_ArcadeMarker",true) p.CastShadow=false
    return p
end
local function model(parent,name)
    local x=Instance.new("Model") x.Name=name x.Parent=parent return x
end
local function validateKind(kind)
    assert(kind=="Vending" or kind=="Claw","Use Vending or Claw")
end
-- Keep the original model and its editable artwork; only the chosen model's
-- legacy purchase callbacks are disabled. Never execute third-party scripts.
function S.adoptModel(art,kind,public,options)
    edit() validateKind(kind)
    assert(kind~="Vending","Use WorldSetup.nativeVending() for the original physical keypad vending machine")
    options=options or {}
    assert(art and art:IsA("Model"),"Machine must be a Model")
    assert(art:IsDescendantOf(workspace) and art.Archivable,"Select an Archivable machine Model in Workspace")
    assert(not art:FindFirstChild("WCE_ProductDisplay"),"Select the saved Edit-mode machine, not runtime art")
    local box,size=art:GetBoundingBox()
    assert(size.X>0 and size.Y>0 and size.Z>0 and size.Magnitude<=50,"Select just the machine, not a room")
    local count=0
    for _,o in ipairs(art:GetDescendants()) do if o:IsA("BasePart") then count+=1 end end
    assert(count>0 and count<=256,"Machine model must have 1–256 parts")
    if kind=="Claw" then assert(M.inspect(art,kind),"Claw needs ClawBay, ClawHome, PrizeChute and ClawHead (see guide)") end
    -- Preserve the model's authored forward direction, but set a floor pivot
    -- so installations at new Mount markers are upright and do not sink.
    local pivot=art:GetPivot()
    local front=Vector3.new(pivot.LookVector.X,0,pivot.LookVector.Z)
    assert(front.Magnitude>.5,"Machine pivot must face horizontally")
    local floor=Vector3.new(box.Position.X,box.Position.Y-size.Y/2,box.Position.Z)
    local cf=options.FloorFrame or CFrame.lookAt(floor,floor+front.Unit)
    size=options.Size or size
    if not art:FindFirstChild("Interaction") then marker(art,"Interaction",cf*CFrame.new(0,math.min(size.Y*.45,3),-size.Z/2-.75)) end
    if kind=="Vending" then
        local from=art:FindFirstChild("SpillSource")
        marker(art,"Dispense",from and from:IsA("BasePart") and from.CFrame or cf*CFrame.new(0,1.55,-size.Z/2-.45))
        marker(art,"Delivery",cf*CFrame.new(0,.18,-size.Z/2-.45),Vector3.new(2,.2,2))
        -- These editable starting positions are only added if not authored;
        -- move the markers onto the actual shelves in Studio.
        if not art:FindFirstChild("DisplaySlots") then
            local slots=folder(art,"DisplaySlots")
            for i=1,5 do
                marker(slots,string.format("%02d",i),cf*CFrame.new(((i-1)%3-1)*size.X*.25,
                    size.Y*(i<=3 and .55 or .78),-size.Z/2-.1))
            end
        end
    end
    for _,o in ipairs(art:GetDescendants()) do
        if o:IsA("BaseScript") then o.Enabled=false
        elseif o:IsA("ProximityPrompt") then o.Enabled=false
        elseif o:IsA("ClickDetector") then o.MaxActivationDistance=0
        elseif o:IsA("BasePart") then o.Anchored=true end
    end
    art.PrimaryPart=nil art.WorldPivot=cf
    if options.SaveTemplate~=false then S.saveTemplate(art,kind) end
    if public~=false then
        local preset=art:GetAttribute("Preset")
        local valid=kind=="Claw" and preset=="Prizes" or kind=="Vending" and (preset=="Snacks" or preset=="Souvenirs")
        if not valid or not options.PreservePreset then
            art:SetAttribute("Preset",kind=="Claw" and "Prizes" or "Snacks")
        end
        if options.KeepParent then Tags:AddTag(art,"WCE_PublicMachine")
        else
            local machines=folder(folder(workspace,"WCEMap"),"Machines")
            art.Parent=machines
        end
    end
    if not options.Quiet then
        Selection:Set({art})
        print("[WCE Machines] Registered "..kind..": "..art:GetFullName()..". Check markers and save the place.")
    end
    return art
end
function S.saveTemplate(art,kind)
    edit() validateKind(kind)
    assert(kind~="Vending","Use WorldSetup.nativeVending() to save the empty native template")
    local templates=folder(folder(SS,"WCEAssets"),"Machines")
    local clone=art:Clone() assert(clone,"Machine must be Archivable")
    clone.Name=kind clone:SetAttribute("Preset",nil) clone:SetAttribute("WCE_SpillEnabled",nil)
    Tags:RemoveTag(clone,"WCE_PublicMachine")
    for _,o in ipairs(clone:GetDescendants()) do
        if o:IsA("LuaSourceContainer") or o:IsA("ProximityPrompt") or o:IsA("ClickDetector") then o:Destroy() end
    end
    local previous=templates:FindFirstChild(kind)
    if previous then
        local archived=folder(templates,"Archived")
        -- Keep the prior template available for undo, but never create
        -- unbounded archives on repeated automatic setup.
        local old=archived:FindFirstChild(kind)
        if old and previous:GetAttribute("WCE_AutoArcadeTemplate")==true then previous:Destroy()
        else
            if old then previous.Name=kind.." "..tostring(os.time()) end
            for _,o in ipairs(previous:GetDescendants()) do
                if o:IsA("BaseScript") then o.Enabled=false end
            end
            previous.Parent=archived
        end
    end
    clone.Parent=templates
    return clone
end
function S.adopt(kind,public)
    return S.adoptModel(selected("Model"),kind,public)
end

function S.spot(kind)
    edit() validateKind(kind)
    local p=selected("BasePart")
    assert(p:IsDescendantOf(workspace),"Select a small floor marker in Workspace")
    assert(p.Size.X<=12 and p.Size.Z<=12 and p.Size.Y<=2 and p.CFrame.UpVector.Y>.995,"Select a small horizontal placement marker, not the floor")
    local spots=folder(folder(workspace,"WCEMap"),"MachineSpots")
    local x=model(spots,kind.." installation spot")
    local at=p.CFrame*CFrame.new(0,p.Size.Y/2,0)
    marker(x,"Mount",at)
    marker(x,"Interaction",at*CFrame.new(0,2,-2.6))
    x:SetAttribute("MachineType",kind)
    Selection:Set({x})
    print("[WCE Machines] Installation spot created. Move Mount (floor pivot) and Interaction (customer-facing point) together as needed. Original marker preserved.")
    return x
end
-- Deliberately plain mechanical test fixture. Not a replacement for authored art.
function S.demo()
    edit()
    local p=selected("BasePart")
    assert(p:IsDescendantOf(workspace) and p.Size.X<=12 and p.Size.Z<=12 and p.Size.Y<=2 and p.CFrame.UpVector.Y>.995,"Select a small horizontal floor marker")
    local root=model(folder(folder(workspace,"WCEMap"),"Machines"),"Claw mechanical prototype")
    local cf=p.CFrame*CFrame.new(0,p.Size.Y/2,0)
    local main=Color3.fromRGB(67,44,78)
    local accent=Color3.fromRGB(200,177,88)
    local colorFolder=folder(root,"MainColor")
    local trim=folder(root,"AccentColor")
    local function build(parent,name,x,y,z,sx,sy,sz,col,alpha,collide)
        return part(parent,name,cf*CFrame.new(x,y,z),Vector3.new(sx,sy,sz),col,alpha,collide)
    end
    build(colorFolder,"Base left",-2,.65,0,2,1.3,5,main,0,true)
    build(colorFolder,"Base right",2,.65,0,2,1.3,5,main,0,true)
    build(colorFolder,"Base rear",0,.65,.8,2,1.3,3.4,main,0,true)
    build(trim,"Retrieval tray",0,.2,-1.65,2,.3,1.6,accent,0,true)
    build(colorFolder,"Chute back",0,.9,-.76,2,1.4,.12,main,0,true)
    build(colorFolder,"Prize bed",0,1.7,.3,5.7,.3,3.8,main,0,true)
    build(colorFolder,"Back",0,4.5,2.4,6,6,.2,main,0,true)
    for _,x in ipairs({-2.9,2.9}) do
        build(trim,"Post",x,4.5,-2.4,.2,6,.2,accent,0,true)
        build(root,"Glass side",x,4.5,0,.1,5.9,4.7,accent,.7,true)
    end
    build(root,"Front glass",0,4.6,-2.4,5.6,5.7,.1,accent,.82,true)
    build(trim,"Top",0,7.5,0,6,.35,5,accent,0,true)
    build(root,"PrizeChute",0,.85,-1.65,1.95,.12,1.65,accent,1,false)
    build(root,"ClawBay",0,1.87,.45,5.4,.1,3.6,accent,1,false)
    build(root,"ClawHome",0,5.9,-1.65,.2,.2,.2,accent,1,false)
    build(root,"Interaction",0,2,-3,.2,.2,.2,accent,1,false)
    build(trim,"Chute lip",0,1.65,-2.35,2,.2,.2,accent,0,true)
    build(colorFolder,"Front sign",0,7,-2.55,5.6,.65,.1,main,0,false).Name="BrandSign"
    build(root,"ClawCable",0,6.65,-1.65,.08,1.5,.08,accent,0,false)
    local head=model(root,"ClawHead")
    build(head,"Carriage",0,6.2,-1.65,.6,.5,.55,accent,0,false)
    for _,entry in ipairs({{"JawLeft",-.34},{"JawRight",.34}}) do
        local j=model(head,entry[1])
        build(j,"Finger",entry[2],5.75,-1.65,.12,.75,.16,accent,0,false)
        build(j,"Tip",entry[2]*.75,5.4,-1.65,.3,.12,.16,accent,0,false)
        j.WorldPivot=cf*CFrame.new(entry[2],6,-1.65)
    end
    head.WorldPivot=cf*CFrame.new(0,5.9,-1.65)
    root.WorldPivot=cf
    Selection:Set({root})
    return S.adopt("Claw",true)
end
return S
