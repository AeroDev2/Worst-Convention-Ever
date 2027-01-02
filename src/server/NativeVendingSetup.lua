-- Explicit Studio Edit operation. Never starts or imports a cabinet during play.
local SS=game:GetService("ServerStorage")
local RS=game:GetService("ReplicatedStorage")
local RunService=game:GetService("RunService")
local History=game:GetService("ChangeHistoryService")
local Tags=game:GetService("CollectionService")
local N=require(script.Parent.NativeVending)
local P=require(script.Parent.ArcadePlacement)
local A=require(script.Parent.LobbyArcadeSetup)
local Exact=require(script.Parent.ExactAssets)
local Config=require(RS.WCE.Config)
local U=require(script.Parent.Util)
local S={}
local function folder(p,name)
    local f=p:FindFirstChild(name)
    if not f then f=Instance.new("Folder") f.Name=name f.Parent=p end
    assert(f:IsA("Folder"),"Expected folder "..name)
    return f
end
local function mark(p,name,cf,size)
    local o=Instance.new("Part")
    o.Name=name o.Size=size or Vector3.new(.2,.2,.2) o.CFrame=cf
    o.Anchored=true o.CanCollide=false o.CanTouch=false o.CanQuery=false o.CastShadow=false o.Transparency=1
    o:SetAttribute("WCE_ArcadeMarker",true) o.Parent=p return o
end
local function strip(root,buttons)
    for _,o in ipairs(root:GetDescendants()) do
        if o:IsA("LuaSourceContainer") or o:IsA("RemoteEvent") or o:IsA("RemoteFunction") or o:IsA("BindableEvent")
            or o:IsA("BindableFunction") or o:IsA("ProximityPrompt")
            or (o:IsA("ClickDetector") and (not buttons or not o:IsDescendantOf(buttons)))
            or o:IsA("PackageLink") then o:Destroy() end
    end
end
local function put(root,obj,name)
    local old=root:FindFirstChild(name)
    if old then old:Destroy() end
    obj.Name=name obj.Parent=root
end
local function prepare(source)
    local art=source:Clone()
    assert(art and art:IsA("Model"),"Original vending asset not a clonable model")
    local body,rows,keypad=art.Body,art.Rows,art.Keypad
    local buttons=keypad.Buttons
    -- Record precise original stock transforms before removing the original
    -- sample stock. This is NOT an inferred generic grid.
    local products={}
    for i,code in ipairs(N.Codes) do
        local row=rows["Row "..code:sub(1,1)]
        local col=row[code:sub(2,2)]
        local spring,stock=col.Spring,col.Snacks
        local front=stock.Chips1
        local id=N.Items[i]
        local spec=Config.Items[id]
        assert(spec and col.SnackName.Value==spec.Name,"Unexpected product in "..code)
        local display=front:Clone()
        strip(display,nil)
        display.Anchored=true display.CanCollide=false display.CanTouch=false display.CanQuery=false
        -- Restore the original package and grip in a trusted WCE consumable
        -- tool. Do not enable the imported eating/trash remotes.
        local tool=col.Tool:Clone()
        strip(tool,nil)
        for _,o in ipairs(tool:GetDescendants()) do
            if o:IsA("BasePart") then o:Destroy() end
        end
        local handle=display:Clone() handle.Name="Handle" handle.Anchored=false handle.CanCollide=false
        handle.CanTouch=false handle.CanQuery=false handle.Massless=true handle.Parent=tool
        tool.CanBeDropped=false tool.RequiresHandle=true
        for _,o in ipairs(tool:GetChildren()) do
            if o.Name=="Trash" then o:Destroy() end
        end
        tool:SetAttribute("WCE_NativeSnack",true) display:SetAttribute("WCE_NativeSnack",true)
        products[id]={Tool=tool,Display=display}
        for j=1,3 do
            local marker=Instance.new("Attachment") marker.Name="WCE_Stock"..j
            marker.CFrame=spring.CFrame:ToObjectSpace(stock["Chips"..j].CFrame)
            marker.Parent=spring
        end
        stock:ClearAllChildren()
        col.Tool:Destroy()
    end
    -- Identify the exact reverse conveyor by its original script, before
    -- removing scripts from the deployed cabinet. Only the reviewed vector
    -- is replicated by NativeVending.bind.
    for _,o in ipairs(body:GetChildren()) do
        if o:IsA("BasePart") then
            local scriptObject=o:FindFirstChildWhichIsA("Script")
            if scriptObject and o~=body.Bottom then
                o:SetAttribute("WCE_OriginalReverseConveyor",true)
            end
            if o.Name=="Union" or (o.Name=="Part" and o.Size.Y>7) then
                o:SetAttribute("WCE_MachineColorRole","MainColor")
            elseif o.Name=="Wedge" then o:SetAttribute("WCE_MachineColorRole","AccentColor") end
        end
    end
    strip(art,buttons)
    local screen=keypad.Screen:FindFirstChildWhichIsA("SurfaceGui"):FindFirstChildWhichIsA("TextLabel")
    screen.TextScaled=true screen.TextWrapped=true
    for _,code in ipairs(N.Codes) do
        local label=rows["Row "..code:sub(1,1)].Shelf:FindFirstChildWhichIsA("SurfaceGui")[code]
        label.TextScaled=true label.TextWrapped=true
    end
    for _,o in ipairs(art:GetDescendants()) do
        if o:IsA("BasePart") then o.Anchored=true end
        if o:IsA("BasePart") and o:IsDescendantOf(buttons) then
            o.CanCollide=false o.CanTouch=false o.CanQuery=true
            o:SetAttribute("WCE_NativeVendingKey",true)
        end
    end
    local shelf=rows["Row 1"].Shelf
    local frame=CFrame.lookAt(shelf.Position,shelf.Position+shelf.CFrame.LookVector)
    local box,size=P.measure(art,frame)
    assert(box and size and size.Y<12 and size.X<9 and size.Z<9,"Unexpected vending cabinet size")
    local at=P.floorFrame(box,size)
    art.PrimaryPart=nil art.WorldPivot=at
    -- Original tray is a conveyor; the collection prompt sits by its
    -- physical opening, not above the keypad or inside the closed glass.
    local bottom=body.Bottom
    local front=at.LookVector
    local bottomTop=bottom.Position+Vector3.new(0,bottom.Size.Y/2,0)
    local tray=bottomTop+front*(bottom.Size.Z/2-.12)
    mark(art,"Delivery",CFrame.lookAt(tray,tray+front))
    mark(art,"SpillSource",CFrame.lookAt(tray,tray+front))
    -- Owner management on cabinet's left side, opposite original keypad.
    mark(art,"Interaction",at*CFrame.new(-size.X/2+.35,2.1,-size.Z/2-.42))
    art:SetAttribute("WCE_NativeVending",true)
    art:SetAttribute("WCE_LobbyArcadeKind","Vending")
    art:SetAttribute("WCE_ArcadeFloorPivot",true)
    art:SetAttribute("WCE_CabinetSize",size)
    art:SetAttribute("WCE_KeepPublicLook",true)
    assert(N.inspect(art),"Original keypad/spring/tray validation failed")
    return art,size,products
end
local function original(o)
    return o:IsA("Model") and o:FindFirstChild("Body") and o:FindFirstChild("Rows") and o:FindFirstChild("Keypad")
end
local function atOf(o)
    local frame=o:GetPivot()
    if original(o) then
        local row=o.Rows:FindFirstChild("Row 1")
        local shelf=row and row:FindFirstChild("Shelf")
        if shelf and shelf:IsA("BasePart") then frame=CFrame.lookAt(shelf.Position,shelf.Position+shelf.CFrame.LookVector) end
    else
        local f=Vector3.new(frame.LookVector.X,0,frame.LookVector.Z)
        if f.Magnitude<.1 then return nil end
        frame=CFrame.lookAt(frame.Position,frame.Position+f.Unit)
    end
    local box,size=P.measure(o,frame)
    return box and P.floorFrame(box,size)
end
local function independent(o)
    for _,p in ipairs(o:GetDescendants()) do
        if p:IsA("BasePart") then
            for _,linked in ipairs(p:GetConnectedParts(true)) do
                if not linked:IsDescendantOf(o) then return false end
            end
        end
    end
    return true
end
local function archive(o,backups)
    Tags:RemoveTag(o,"WCE_PublicMachine")
    for _,d in ipairs(o:GetDescendants()) do if d:IsA("BaseScript") then d.Enabled=false end end
    o.Name=o.Name.." (before native "..tostring(#backups:GetChildren()+1)..")"
    o.Parent=backups
end
local function addDrops(art,at,size)
    local f=folder(art,"Drops")
    for i=1,3 do mark(f,"Drop"..i,at*CFrame.new((i-2)*1.1,.15,-size.Z/2-1.3-i*.4)) end
    art:SetAttribute("WCE_SpillEnabled",true)
end
function S.install()
    assert(RunService:IsStudio() and not RunService:IsRunning(),"Run in Studio Edit mode, not Play")
    local source=SS:FindFirstChild("WCE_NativeVendingSource")
    assert(source and source:IsA("Model"),"Sync Rojo: ServerStorage.WCE_NativeVendingSource missing")
    local art,size,products=prepare(source)
    local base=folder(workspace,"WCEMap")
    local machines=folder(base,"Machines")
    local name="Convention vending (editable)"
    local prior=machines:FindFirstChild(name)
    if not prior then
        local relocated=U.sceneFolder("Machines")
        prior=relocated and relocated:FindFirstChild(name)
    end
    if prior then assert(prior:IsA("Model") and independent(prior),"Existing vending cabinet is joined to other geometry; detach it before setup.") end
    local room,why=A.room()
    assert(room,"Cannot locate lobby: "..tostring(why).."; original machines not changed")
    local reserve=A.doorReservations(room)
    local spots=folder(base,"MachineSpots")
    local existingSpots={}
    local knownSpots=spots:GetChildren()
    local movedSpots=U.sceneFolder("MachineSpots")
    if movedSpots and movedSpots~=spots then
        for _,o in ipairs(movedSpots:GetChildren()) do table.insert(knownSpots,o) end
    end
    for _,o in ipairs(knownSpots) do
        local mount=o:FindFirstChild("Mount")
        if mount and mount:IsA("BasePart") then
            local dims=o:GetAttribute("WCE_CabinetSize")
            if o:GetAttribute("MachineType")=="Vending" and o:GetAttribute("WCE_LobbyMachineSpot")==true then
                table.insert(existingSpots,o)
            else table.insert(reserve,P.reserve(mount.CFrame,typeof(dims)=="Vector3" and dims or Vector3.new(6,8,5))) end
        end
    end
    local target=prior and atOf(prior)
    if target and not P.validate(room,target,size,reserve,{prior}) then target=nil end
    if not target then target=P.find(room,size,reserve,prior and {prior} or {},prior and prior:GetPivot().Position or room.CFrame.Position) end
    assert(target,"No unobstructed lobby wall bay. Original machines unchanged; clear a wall bay and rerun.")
    -- All validation before changing the existing map.
    pcall(History.SetWaypoint,History,"Before original vending setup")
    local f=Exact.folders()
    local assets=folder(SS,"WCEAssets")
    local backups=folder(assets,"ArcadeOriginals")
    local templates=folder(assets,"Machines")
    for id,p in pairs(products) do
        local key=Config.Items[id].Template
        put(f.Tools,p.Tool,key)
        put(f.StandDisplays,p.Display:Clone(),key)
        put(f.MachineProducts,p.Display,key)
    end
    local template=art:Clone()
    template:SetAttribute("WCE_KeepPublicLook",nil)
    template:SetAttribute("WCE_SpillEnabled",nil)
    template:SetAttribute("Preset",nil)
    local oldTemplate=templates:FindFirstChild("Vending")
    if oldTemplate and oldTemplate:GetAttribute("WCE_NativeVending")~=true then archive(oldTemplate,backups)
    elseif oldTemplate then oldTemplate:Destroy() end
    template.Name="Vending" template.Parent=templates
    -- Retain an already-editable native replacement instead of resetting its
    -- appearance or placement on repeated setup.
    if prior and prior:GetAttribute("WCE_NativeVending")==true and N.inspect(prior) then art:Destroy() art=prior art.Parent=machines
    else
        if prior then archive(prior,backups) end
        art.Name=name art:PivotTo(target) addDrops(art,target,size)
        art:SetAttribute("Preset","OriginalSnacks")
        art.Parent=machines
    end
    Tags:AddTag(art,"WCE_PublicMachine")
    table.insert(reserve,P.reserve(atOf(art),size))
    -- Existing exact-source public examples may have been previously
    -- adopted by the old generic system. Convert only recognizable copies.
    local copies,seen={},{}
    local function include(v)
        local preset=Config.Machines.Presets[v:GetAttribute("Preset")]
        if v:IsA("Model") and v~=art and v:IsDescendantOf(workspace) and not seen[v]
            and v:GetAttribute("WCE_NativeVending")~=true and (original(v) or (preset and preset.Type=="Vending")) then
            seen[v]=true table.insert(copies,v)
        end
    end
    for _,v in ipairs(A.venders()) do include(v) end
    for _,v in ipairs(machines:GetChildren()) do include(v) end
    for _,v in ipairs(Tags:GetTagged("WCE_PublicMachine")) do include(v) end
    local moved=U.sceneFolder("Machines")
    if moved and moved~=machines then for _,v in ipairs(moved:GetChildren()) do include(v) end end
    for _,old in ipairs(copies) do
        if not independent(old) then
            warn("[WCE Native Vending] Connected cabinet left unchanged: "..old:GetFullName())
        else
        local at=atOf(old)
        if at and not P.validate(room,at,size,reserve,{old}) then at=nil end
        if not at then at=P.find(room,size,reserve,{old},old:GetPivot().Position) end
        if at then
            local copy=template:Clone() copy.Name=old.Name
            copy:SetAttribute("Preset","OriginalSnacks") copy:SetAttribute("WCE_KeepPublicLook",true)
            copy:PivotTo(at)
            archive(old,backups) copy.Parent=machines Tags:AddTag(copy,"WCE_PublicMachine")
            table.insert(reserve,P.reserve(at,size))
        else
            -- No uncharged, legacy duplicate can remain active. Preserve
            -- the actual old copy in the reversible archive, not Destroy().
            warn("[WCE Native Vending] No safe bay for "..old:GetFullName().."; archived to WCEAssets.ArcadeOriginals.")
            archive(old,backups)
        end
        end
    end
    -- Refresh existing automatically generated vending spaces to the actual
    -- dimensions; create two when there were none. Never edit claw or manual spots.
    for i=1,math.max(#existingSpots,2) do
        local spot=existingSpots[i]
        local mount=spot and spot:FindFirstChild("Mount")
        local at=mount and mount.CFrame
        if at and not P.validate(room,at,size,reserve,{spot}) then at=nil end
        if not at then at=P.find(room,size,reserve,spot and {spot} or {},target.Position) end
        if at then
            if spot then
                mount.CFrame=at
                spot.Interaction.CFrame=at*CFrame.new(-size.X/2+.35,2.1,-size.Z/2-.42)
                local pad=spot:FindFirstChild("EditorFootprint")
                if pad then pad.Size=Vector3.new(size.X,.07,size.Z) pad.CFrame=at*CFrame.new(0,.035,0) end
                spot:SetAttribute("WCE_CabinetSize",size)
                spot:SetAttribute("WCE_LobbyRoomCF",room.CFrame)
                spot:SetAttribute("WCE_LobbyRoomSize",room.Size)
                spot:SetAttribute("WCE_LobbyFloorY",room.FloorY)
            else
                local new=A.addSpot(spots,"Vending",at,size,i,room)
                new.Interaction.CFrame=at*CFrame.new(-size.X/2+.35,2.1,-size.Z/2-.42)
            end
            table.insert(reserve,P.reserve(at,size))
        else warn("[WCE Native Vending] No clear wall bay for vending space "..i.."; no unsafe new spot created.") end
    end
    A.organize()
    -- Make the nine actual public packages visible in the editor too. Owned
    -- template remains completely empty. Runtime reconstructs from real stock.
    for _,cabinet in ipairs(machines:GetChildren()) do
        if cabinet:IsA("Model") and cabinet:GetAttribute("WCE_NativeVending")==true then
            local n=N.inspect(cabinet)
            if n then
                local preset=Config.Machines.Presets.OriginalSnacks
                local fake={Art=cabinet,Native=n,Site={Preset=preset}}
                N.refresh(fake,{Listings=preset.Stock},Config,"Select 1A–3C")
            end
        end
    end
    pcall(History.SetWaypoint,History,"Install original vending machine")
    print("[WCE Native Vending] READY: "..art:GetFullName().." | original 9 slot keypad, springs, collection tray, 9 consumable products, empty owner template. Save the place.")
    return art
end
return S
