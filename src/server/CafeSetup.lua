local U=require(script.Parent.Util)
-- v1.1.30 | One-time Edit-mode café installation. No map or asset download in Play.
local Run=game:GetService("RunService")
local Storage=game:GetService("ServerStorage")
local C={}
C.Assets={
    {Key="EspressoMachine",Id=10769615315,Name="Espresso machine",Fallback=Vector3.new(3,3,2.5)},
    {Key="CoffeePackaging",Id=140718443490728,Name="Coffee packaging",Fallback=Vector3.new(2,2,2)},
    {Key="CoffeeMachine",Id=382833140,Name="Coffee machine",Fallback=Vector3.new(3,3,2.5)},
    {Key="CoffeeCup",Id=1471275477,Name="Coffee cup",Fallback=Vector3.new(1,1,1)},
    {Key="FlavorSyrup",Id=10769547572,Name="Flavor syrup",Fallback=Vector3.new(2,2,2)},
    {Key="IceCooler",Id=12557567139,Name="Ice cooler",Fallback=Vector3.new(3,3,3),Floor=true},
}
local function edit()
    assert(Run:IsStudio() and not Run:IsRunning(),"Run café setup in Studio Edit mode, not Play")
end
local function folder(parent,name)
    local f=parent:FindFirstChild(name)
    if f then assert(f:IsA("Folder"),name.." must be a Folder") return f end
    f=Instance.new("Folder") f.Name=name f.Parent=parent return f
end
function C.zone()
    local zones=U.sceneFolder("Zones")
    local z=zones and zones:FindFirstChild("Cafe")
    return z and z:IsA("BasePart") and z or nil
end
local function inside(zone,pos)
    local q=zone.CFrame:PointToObjectSpace(pos) local h=zone.Size*.5
    return math.abs(q.X)<=h.X and q.Y>=-h.Y-.15 and q.Y<=h.Y and math.abs(q.Z)<=h.Z
end
local function fits(zone,cf,size)
    local h=size*.5
    for _,x in ipairs({-h.X,h.X}) do for _,y in ipairs({-h.Y,h.Y}) do for _,z in ipairs({-h.Z,h.Z}) do
        if not inside(zone,cf:PointToWorldSpace(Vector3.new(x,y,z))) then return false end
    end end end
    return true
end
-- Whitelist only original visible geometry. Flatten wrapper Tools/Folders and
-- never run Toolbox code, prompts, remotes, particles, joints or constraints.
-- Source mesh/texture IDs, orientation, colors and dimensions are retained.
local function visualChild(o)
    return o:IsA("DataModelMesh") or o:IsA("Decal") or o:IsA("Texture") or o:IsA("SurfaceAppearance")
end
function C.copyVisual(root)
    local parts={root}
    for _,o in ipairs(root:GetDescendants()) do table.insert(parts,o) end
    local model=Instance.new("Model")
    local count=0
    for _,o in ipairs(parts) do
        if o:IsA("Part") or o:IsA("MeshPart") or o:IsA("PartOperation") or o:IsA("WedgePart") or o:IsA("CornerWedgePart") then
            local visible=o.Transparency<1
            for _,child in ipairs(o:GetChildren()) do
                if (child:IsA("Decal") or child:IsA("Texture")) and child.Transparency<1 then visible=true end
            end
            if visible then
                count+=1
                if count>180 then model:Destroy() return nil,"more than 180 visible parts" end
                local p=o:Clone()
                if not p then model:Destroy() return nil,"non-cloneable geometry" end
                -- Keep only direct appearance children; nothing executable can
                -- survive, including a script nested under a mesh or decal.
                for _,child in ipairs(p:GetChildren()) do
                    if visualChild(child) then child:ClearAllChildren() else child:Destroy() end
                end
                -- Source attributes/tags might belong to unrelated game systems.
                for name in pairs(p:GetAttributes()) do p:SetAttribute(name,nil) end
                for _,tag in ipairs(game:GetService("CollectionService"):GetTags(p)) do game:GetService("CollectionService"):RemoveTag(p,tag) end
                p.Anchored=true p.CanCollide=false p.CanTouch=false p.CanQuery=true p.Massless=true
                p.Parent=model
            end
        end
    end
    if count==0 then model:Destroy() return nil,"no visible BaseParts" end
    local cf,size=model:GetBoundingBox()
    if math.max(size.X,size.Y,size.Z)>20 or math.min(size.X,size.Y,size.Z)<=0 then
        model:Destroy() return nil,"asset bounds unsuitable for café; inspect/resize manually"
    end
    model.WorldPivot=CFrame.new(cf.Position)
    return model
end
local function spec(key)
    for _,s in ipairs(C.Assets) do if s.Key==key then return s end end
end
local function cache() return folder(Storage,"WCE_CafeAssets") end
local function prepare(s,source,method)
    local model,reason=C.copyVisual(source)
    if not model then return nil,reason end
    model.Name=s.Key model:SetAttribute("WCE_SourceAssetId",s.Id)
    model:SetAttribute("WCE_CafeImportMethod",method)
    return model
end
local function import(s)
    local assets=cache()
    local old=assets:FindFirstChild(s.Key)
    if old and old:IsA("Model") and old:GetAttribute("WCE_SourceAssetId")==s.Id
        and old:FindFirstChildWhichIsA("BasePart",true) then return old end
    if old then warn("[WCE Cafe] Existing "..s.Key.." cache has invalid provenance; inspect it before replacing.") return nil end
    local assetId=string.format("%.0f",s.Id) -- preserve long Creator Store IDs as decimal strings
    local methods={
        {"GetObjects",function()
            local objects=game:GetObjects("rbxassetid://"..assetId)
            local root=Instance.new("Model")
            for _,o in ipairs(objects) do o.Parent=root end
            return root
        end},
        {"AssetService.LoadAssetAsync",function() return game:GetService("AssetService"):LoadAssetAsync(s.Id) end},
        {"InsertService.LoadAsset",function() return game:GetService("InsertService"):LoadAsset(s.Id) end},
    }
    local errors={}
    for _,m in ipairs(methods) do
        local ok,root=pcall(m[2])
        if ok and typeof(root)=="Instance" then
            local good,model,why=pcall(prepare,s,root,m[1])
            root:Destroy()
            if good and model then
                model.Parent=assets
                print("[WCE Cafe] READY "..s.Key.." | "..assetId.." | "..m[1])
                return model
            end
            table.insert(errors,m[1]..": "..tostring(good and why or model))
        else table.insert(errors,m[1]..": "..tostring(root)) end
    end
    warn("[WCE Cafe] MISSING "..s.Key.." ID="..assetId.." | "..table.concat(errors,"; "))
end
function C.adopt(key)
    edit()
    local s=assert(spec(key),"Unknown café asset key")
    local selected=game:GetService("Selection"):Get()
    assert(#selected==1,"Select the original Creator Store Model or Part first")
    local model,why=prepare(s,selected[1],"Selected Toolbox asset (builder confirmed)")
    assert(model,why)
    local assets=cache()
    local old=assets:FindFirstChild(key)
    if old then old:Destroy() end
    model.Parent=assets
    print("[WCE Cafe] Cached "..key.."; run WorldSetup.cafe() to place any missing props. Original selection unchanged.")
    return model
end
local function marker(parent,name,cf,size,solid)
    local p=Instance.new("Part")
    p.Name=name p.CFrame=cf p.Size=size p.Anchored=true
    p.CanCollide=solid==true p.CanTouch=false p.CanQuery=solid==true
    p.Transparency=solid and 0 or 1 p.CastShadow=solid==true
    p.Parent=parent return p
end
local function sizeOf(model,s)
    if model then local _,size=model:GetBoundingBox() return size end
    return s.Fallback
end
local function floorAt(zone,rotation,point,exclude)
    local pos=Vector3.new(point.X,zone.Position.Y+zone.Size.Y*.5-.1,point.Z)
    local p=RaycastParams.new() p.FilterType=Enum.RaycastFilterType.Exclude
    p.FilterDescendantsInstances=exclude or {zone} p.RespectCanCollide=true
    local hit=workspace:Raycast(pos,Vector3.new(0,-zone.Size.Y-2,0),p)
    if hit and hit.Normal.Y>.95 and math.abs(hit.Position.Y-(zone.Position.Y-zone.Size.Y*.5))<=2 then
        return hit.Position.Y
    end
end
local function clearBox(cf,size,ignored)
    local params=OverlapParams.new()
    params.FilterType=Enum.RaycastFilterType.Exclude params.FilterDescendantsInstances=ignored
    params.RespectCanCollide=true params.MaxParts=1
    return #workspace:GetPartBoundsInBox(cf,Vector3.new(math.max(.05,size.X-.08),math.max(.05,size.Y-.08),math.max(.05,size.Z-.08)),params)==0
end
local function place(site,assets)
    local props=site:FindFirstChild("CafeProps")
    local slots=site:FindFirstChild("CafeSlots")
    if not props or not slots then warn("[WCE Cafe] Existing site has no managed slots. No artwork moved.") return 0 end
    local ready=0
    for _,s in ipairs(C.Assets) do
        local old=props:FindFirstChild(s.Key)
        local src=assets[s.Key] local slot=slots:FindFirstChild(s.Key)
        if old and old:IsA("Model") and old:FindFirstChildWhichIsA("BasePart",true) then ready+=1
        elseif not old and src and slot and slot:IsA("BasePart") then
            local model,why=C.copyVisual(src)
            if not model then
                warn("[WCE Cafe] Saved "..s.Key.." cannot be copied safely: "..tostring(why))
                continue
            end
            model.Name=s.Key model:SetAttribute("WCE_SourceAssetId",s.Id)
            model:SetAttribute("WCE_CafeImportMethod",src:GetAttribute("WCE_CafeImportMethod"))
            local box,size=model:GetBoundingBox()
            if size.X>slot.Size.X+.05 or size.Y>slot.Size.Y+.05 or size.Z>slot.Size.Z+.05 then
                model:Destroy()
                warn("[WCE Cafe] "..s.Key.." exceeds reserved slot. Enlarge/move its CafeSlots marker and rerun; original art not scaled.")
            else
                local target=slot.CFrame*CFrame.new(0,(size.Y-slot.Size.Y)*.5,0)
                model:PivotTo(target*box:ToObjectSpace(model:GetPivot()))
                model.Parent=props ready+=1
                print("[WCE Cafe] Placed "..s.Key.." "..model:GetFullName())
            end
        end
    end
    return ready
end
function C.install(counter)
    edit()
    local zone=assert(C.zone(),"Create a BasePart Workspace.Zones.Cafe covering the room")
    assert(zone.CFrame.UpVector.Y>.99,"Cafe zone must be upright")
    local assets={}
    for _,s in ipairs(C.Assets) do assets[s.Key]=import(s) end
    local sites=folder(folder(workspace,"WCEMap"),"JobSites")
    local existing=sites:FindFirstChild("WCE Cafe")
    if not existing then
        for _,o in ipairs(sites:GetChildren()) do
            if o:GetAttribute("WCE_CafeSite")==true then existing=o break end
        end
    end
    if existing then
        assert(existing:IsA("Model") and existing:GetAttribute("WCE_CafeSite")==true,"Unexpected WCE Cafe object; refusing overwrite")
        local n=place(existing,assets)
        print("[WCE Cafe] Existing editable layout retained. Art "..n.."/6. Save the place.")
        return existing,n
    end
    local authored,authoredStation
    for _,o in ipairs(sites:GetChildren()) do
        if o:GetAttribute("JobType")=="coffee" then
            local work=o:FindFirstChild("Workstations")
            local parts={}
            if work and work:IsA("Folder") then
                for _,child in ipairs(work:GetChildren()) do
                    if child:IsA("BasePart") then table.insert(parts,child) end
                end
            end
            if authored or not o:IsA("Model") or #parts~=1 or not inside(zone,parts[1].Position)
                or o:FindFirstChild("CafeProps") or o:FindFirstChild("CafeSlots") or o:FindFirstChild("DrinkAnchor") then
                warn("[WCE Cafe] Existing coffee job needs manual integration ("..o:GetFullName().."). Templates cached; refusing to create a duplicate station or overwrite authored props.")
                return nil,0
            end
            authored=o authoredStation=parts[1]
        end
    end
    local sizes={}
    for _,s in ipairs(C.Assets) do sizes[s.Key]=sizeOf(assets[s.Key],s) end
    local cup=sizes.CoffeeCup
    local ice=sizes.IceCooler
    -- Two efficient rows: machines behind supplies and the working cup.
    local back={"EspressoMachine","CoffeeMachine"}
    local front={"CoffeePackaging","CoffeeCup","FlavorSyrup","WorkingCup"}
    sizes.WorkingCup=cup
    local function measure(row)
        local width,depth=.4,0
        for _,key in ipairs(row) do
            local d=sizes[key]
            width+=d.X+.35 depth=math.max(depth,d.Z)
        end
        return width,depth
    end
    local backWidth,backDepth=measure(back)
    local frontWidth,frontDepth=measure(front)
    local rowWidth=math.max(backWidth,frontWidth)
    local depth=backDepth+frontDepth+.9
    local rotation=zone.CFrame.Rotation
    local ignored={zone}
    local function plan(top,width,topDepth,floorY)
        if width<rowWidth or topDepth<depth then return nil end
        local slots={}
        local drink
        for i,row in ipairs({back,front}) do
            local x=-(i==1 and backWidth or frontWidth)/2+.2
            local z=i==1 and -topDepth/2+backDepth/2+.2 or topDepth/2-frontDepth/2-.2
            for _,key in ipairs(row) do
                local d=sizes[key]
                local cf=top*CFrame.new(x+d.X/2,d.Y/2,z)
                if not fits(zone,cf,d) or not clearBox(cf,d,ignored) then return nil end
                if key=="WorkingCup" then
                    drink=top*CFrame.new(x+d.X/2,.05,z)
                else slots[key]={CF=cf,Size=d} end
                x+=d.X+.35
            end
        end
        -- Cooler belongs on the floor, either end of the counter.
        for _,side in ipairs({1,-1}) do
            local cf=top*CFrame.new(side*(width/2+.5+ice.X/2),floorY-top.Position.Y+ice.Y/2,0)
            local fy=floorAt(zone,rotation,cf.Position,ignored)
            if fy and math.abs(fy-floorY)<.25 and fits(zone,cf,ice) and clearBox(cf,ice,ignored) then
                slots.IceCooler={CF=cf,Size=ice}
                break
            end
        end
        if not slots.IceCooler then return nil end
        local work=top*CFrame.new(0,floorY-top.Position.Y+2.2,topDepth/2+2.5)
        local workerFloor=floorAt(zone,rotation,work.Position,ignored)
        if not workerFloor or math.abs(workerFloor-floorY)>.25
            or not inside(zone,work.Position) or not clearBox(work,Vector3.new(2.4,4,2.4),ignored) then return nil end
        return {Slots=slots,Drink=drink,Work=work,Top=top,Width=width,Depth=topDepth,Floor=floorY}
    end
    local layout
    if counter then
        assert(counter:IsA("BasePart") and counter:IsDescendantOf(workspace) and counter.CFrame.UpVector.Y>.99
            and inside(zone,counter.Position),"Select the upright countertop BasePart within Cafe")
        ignored={zone,counter}
        local top=counter.CFrame*CFrame.new(0,counter.Size.Y/2,0)
        local work=top:PointToWorldSpace(Vector3.new(0,0,counter.Size.Z/2+2.5))
        local floorY=floorAt(zone,rotation,work,ignored)
        if floorY then layout=plan(top,counter.Size.X,counter.Size.Z,floorY) end
    else
        -- Try a few bounded positions along the room, not arbitrary map parts.
        -- The temporary plain counter is only added if the floor and clearance
        -- are suitable; existing geometry is never moved or deleted.
        for _,z in ipairs({-.25,0,.25}) do
            local center=zone.CFrame:PointToWorldSpace(Vector3.new(-ice.X/2,0,zone.Size.Z*z))
            local floorY=floorAt(zone,rotation,center,ignored)
            if floorY then
                local top=CFrame.new(center.X,floorY+3,center.Z)*rotation
                local counterCF=top*CFrame.new(0,-1.45,0)
                local counterSize=Vector3.new(rowWidth,2.9,depth)
                if fits(zone,counterCF,counterSize) and clearBox(counterCF,counterSize,ignored) then
                    layout=plan(top,rowWidth,depth,floorY)
                    if layout then break end
                end
            end
        end
    end
    if not layout then
        warn("[WCE Cafe] No safe layout inside Cafe. Imported templates are saved in ServerStorage/WCE_CafeAssets. Select a clear countertop and run WorldSetup.cafeOnSelected(), or make more room. Nothing was placed or deleted.")
        return nil,0
    end
    if authoredStation and (authoredStation.Position-layout.Work.Position).Magnitude>7 then
        warn("[WCE Cafe] Existing work marker is not near the proposed counter. Select a suitable countertop near the work marker; no changes made.")
        return nil,0
    end
    local site=authored or Instance.new("Model")
    if not authored then site.Name="WCE Cafe" site:SetAttribute("DisplayName","Convention Coffee") end
    site:SetAttribute("WCE_CafeSite",true) site:SetAttribute("JobType","coffee")
    local work=folder(site,"Workstations") local slots=folder(site,"CafeSlots")
    folder(site,"CafeProps")
    local station=authoredStation or marker(work,"Barista1",layout.Work,Vector3.new(.5,.5,.5),false)
    marker(site,"DrinkAnchor",layout.Drink,Vector3.new(.2,.1,.2),false)
    for key,slot in pairs(layout.Slots) do marker(slots,key,slot.CF,slot.Size,false) end
    if not counter then
        local top=marker(site,"TemporaryCounter",layout.Top*CFrame.new(0,-1.5,0),Vector3.new(layout.Width,3,layout.Depth),true)
        top.Color=Color3.fromRGB(73,64,65) top.Material=Enum.Material.SmoothPlastic
    end
    if not authored then site.PrimaryPart=station site.Parent=sites end
    local n=place(site,assets)
    game:GetService("Selection"):Set({site})
    print("[WCE Cafe] Editable station installed in "..zone:GetFullName().." | art "..n.."/6. Save the place. Move site or individual models/slots as needed.")
    return site,n
end
return C
