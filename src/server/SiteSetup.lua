-- WCE v1.1.3 | Editable convention registration. No avatar artwork is generated.
local U=require(script.Parent.Util)
local V=Vector3.new
local S={}
local function folder(parent,name)
    local f=parent:FindFirstChild(name)
    if f then assert(f:IsA("Folder"),name.." must be Folder") return f end
    f=Instance.new("Folder") f.Name=name f.Parent=parent return f
end
local function marker(parent,name,pos,size,preview)
    local p=Instance.new("Part") p.Name=name p.Size=size or V(.3,.3,.3) p.CFrame=CFrame.new(pos)
    p.Anchored=true p.CanCollide=false p.CanTouch=false p.CanQuery=false p.CastShadow=false
    p.Transparency=preview and .5 or 1
    if preview then p.Color=Color3.fromRGB(75,225,180) p:SetAttribute("WCE_EditMarker",true) end
    p.Parent=parent return p
end
local function rooms()
    local out={}
    local f=workspace:FindFirstChild("PanelRooms")
    for _,r in ipairs(U.children(f)) do
        if r:IsA("BasePart") and r.Size.X>=12 and r.Size.Z>=16 then table.insert(out,r) end
    end
    table.sort(out,function(a,b) return a.Name<b.Name end)
    return out
end
local function floorCheck(base,extra)
    local exclude={}
    for _,name in ipairs({"SoloWalkPoints","SoloNPCSpawns","NPCGroundFloor","NPCNoWalkZones","DealerZones","PanelStages",
        "MoneySpawns","FireTargets","FloodZones","StaffPatrols","PermitDesks","MerchandiseShops","MiniEvents","StaffAreas"}) do
        local f=base:FindFirstChild(name) if f then table.insert(exclude,f) end
    end
    for _,e in ipairs(extra or {}) do if e then table.insert(exclude,e) end end
    local r=RaycastParams.new() r.FilterType=Enum.RaycastFilterType.Exclude r.FilterDescendantsInstances=exclude
    r.RespectCanCollide=true
    local o=OverlapParams.new() o.FilterType=Enum.RaycastFilterType.Exclude o.FilterDescendantsInstances=exclude
    o.RespectCanCollide=true o.MaxParts=1
    local function surface(pos,ref)
        local hit=workspace:Raycast(V(pos.X,ref+3,pos.Z),V(0,-6,0),r)
        if hit and hit.Normal.Y>=.7 and math.abs(hit.Position.Y-ref)<=.65 then return hit.Position end
    end
    local function clear(pos,ref,w,d,h)
        local floor=surface(pos,ref)
        if not floor then return nil end
        for _,x in ipairs({-w/2,w/2}) do for _,z in ipairs({-d/2,d/2}) do
            local f=surface(pos+V(x,0,z),ref)
            if not f or math.abs(f.Y-floor.Y)>.35 then return nil end
        end end
        if #workspace:GetPartBoundsInBox(CFrame.new(floor+V(0,h/2+.12,0)),V(w,h,d),o)>0 then return nil end
        return floor
    end
    return clear
end
local function insideAny(base,names,pos)
    for _,name in ipairs(names) do
        for _,node in ipairs(U.children(base:FindFirstChild(name))) do
            if node:IsA("BasePart") and U.inside(node,pos) then return true end
            if node:IsA("Model") then
                local v=node:FindFirstChild("Zone") or node:FindFirstChild("Bounds")
                if U.part(v) and U.inside(v,pos) then return true end
            end
        end
    end
    return false
end
function S.panels(base)
    local stages=folder(base,"PanelStages")
    local made=0
    local roomFolder=workspace:FindFirstChild("PanelRooms")
    local clear=floorCheck(base,{roomFolder})
    for _,room in ipairs(rooms()) do
        local existing
        for _,stage in ipairs(stages:GetChildren()) do
            local ref=stage:FindFirstChild("Room")
            if ref and ref:IsA("ObjectValue") and ref.Value==room or stage.Name==room.Name then existing=stage break end
        end
        if existing then
            -- Older manually placed stages may be named after the room without
            -- a Room ObjectValue. Bind only if both real markers are inside it.
            local ref=existing:FindFirstChild("Room")
            if not ref or ref:IsA("ObjectValue") and not ref.Value then
                local host,audience=U.part(existing,"Host"),U.part(existing,"Audience")
                if existing:IsA("Model") and host and audience and U.inside(room,host.Position) and U.inside(room,audience.Position) then
                    if not ref then ref=Instance.new("ObjectValue") ref.Name="Room" ref.Parent=existing end
                    ref.Value=room
                    print("[WCE Sites] Linked existing "..existing.Name.." to its actual room bounds")
                else U.warn("Existing panel stage "..existing.Name.." needs valid Host/Audience inside its room.") end
            elseif not ref:IsA("ObjectValue") or ref.Value~=room then
                U.warn("Panel room "..room.Name.." has a conflicting existing Room link; preserved.")
            end
            continue
        end
        local refY=room.Position.Y-room.Size.Y/2
        local candidates={}
        local function candidate(pos)
            local p=room.CFrame:PointToObjectSpace(pos)
            if math.abs(p.X)>room.Size.X/2-2.6 or math.abs(p.Z)>room.Size.Z/2-2.6 then return end
            local floor=clear(pos,refY,3.0,3.0,6)
            if not floor or not U.inside(room,floor+V(0,2.8,0))
                or insideAny(base,{"NPCNoWalkZones","HotelRooms"},floor+V(0,2.8,0)) then return end
            for _,other in ipairs(candidates) do if (floor-other).Magnitude<2.5 then return end end
            table.insert(candidates,floor)
        end
        -- Existing walk points first. Supplement using validated clear floor
        -- inside the actual oriented room volume (never its neighbor).
        for _,m in ipairs(U.children(base:FindFirstChild("SoloWalkPoints"))) do
            if m:IsA("BasePart") and m:GetAttribute("NPCDisabled")~=true and m:GetAttribute("NPCOutdoor")~=true
                and U.inside(room,m.Position) then candidate(m.Position) end
        end
        for x=-math.min(18,room.Size.X/2-3),math.min(18,room.Size.X/2-3),4 do
            for z=-math.min(28,room.Size.Z/2-3),math.min(28,room.Size.Z/2-3),4 do
                candidate(room.CFrame:PointToWorldSpace(V(x,0,z)))
            end
        end
        local hostGoal=room.CFrame:PointToWorldSpace(V(0,0,-room.Size.Z*.31))
        local audienceGoal=room.CFrame:PointToWorldSpace(V(0,0,room.Size.Z*.07))
        local function near(goal,used,min)
            local best,dist=nil,math.huge
            for _,p in ipairs(candidates) do
                local ok=true for _,q in ipairs(used) do if (p-q).Magnitude<min then ok=false break end end
                local d=(V(p.X,goal.Y,p.Z)-goal).Magnitude
                if ok and d<dist then best,dist=p,d end
            end
            return best
        end
        local host=near(hostGoal,{},0)
        local audience=host and near(audienceGoal,{host},10)
        if not audience then U.warn("Panel room "..room.Name.." has no clear host/audience positions. Add authored Host/Audience/Seats markers.") continue end
        local m=Instance.new("Model") m.Name=room.Name
        local link=Instance.new("ObjectValue") link.Name="Room" link.Value=room link.Parent=m
        m:SetAttribute("WCE_PanelRoomRegistration",true)
        marker(m,"Host",host+V(0,2.8,0))
        marker(m,"Audience",audience+V(0,2.8,0))
        local seats=folder(m,"Seats")
        local used={host,audience}
        for i=1,8 do
            local goal=room.CFrame:PointToWorldSpace(V(((i-1)%4-1.5)*4,0,room.Size.Z*.07+5+math.floor((i-1)/4)*4))
            local p=near(goal,used,3.5)
            if p then table.insert(used,p) marker(seats,string.format("%02d",i),p+V(0,2.8,0)) end
        end
        if #seats:GetChildren()==0 then m:Destroy() U.warn("Panel room "..room.Name.." has no clear attendee locations.") continue end
        m.Parent=stages made+=1
        print("[WCE Sites] Registered "..room.Name.." ("..#seats:GetChildren().." attendee positions)")
    end
    return made
end
-- A compact local service sign only when no usable visual asset is present.
-- This is not a fabricated NPC or replacement cube.
local function serviceSign(part)
    if part:FindFirstChild("WCE_OfficialSign") then return end
    local b=Instance.new("BillboardGui") b.Name="WCE_OfficialSign" b.Adornee=part
    b.Size=UDim2.fromOffset(145,36) b.StudsOffset=V(0,2.8,0) b.AlwaysOnTop=false b.MaxDistance=40
    local label=Instance.new("TextLabel") label.Name="Label" label.Size=UDim2.fromScale(1,1)
    label.BackgroundColor3=Color3.fromRGB(29,27,39) label.BackgroundTransparency=.18
    label.TextColor3=Color3.fromRGB(255,255,220) label.Font=Enum.Font.GothamMedium label.TextSize=14
    label.Text=part:GetAttribute("WCE_Wholesale")==true and "Wholesale" or "Permit office"
    label.Parent=b b.Parent=part
    U.warn("No validated official art at "..part.Name.."; service sign and prompt retained. Run the edit-mode official import.")
end
function S.serviceRig(part,art)
    local run=game:GetService("RunService")
    assert(run:IsStudio() and not run:IsRunning(),"Static clerks must be placed in Edit mode.")
    local previous=part:FindFirstChild("Official")
    local template=art and (art.officialTemplate and art.officialTemplate() or art.template("SuitOfficials"))
    local function visible(m)
        if not m or not m:IsA("Model") then return false end
        for _,o in ipairs(m:GetDescendants()) do
            if o:IsA("BasePart") and o.Transparency<.95 then return true end
        end
        return false
    end
    if visible(previous) then
        -- Never replace a developer-authored clerk or a working imported copy
        -- with a missing one. Upgrade WCE's own older copies only when valid.
        if previous:GetAttribute("WCE_ServiceRig")~=true or not template or (previous:GetAttribute("WCE_DeveloperSelectedOfficial")==true and not template:GetAttribute("WCE_DeveloperSelectedOfficial"))
            or (not template:GetAttribute("WCE_DeveloperSelectedOfficial") and previous:GetAttribute("WCE_SourceAssetId")==template:GetAttribute("WCE_SourceAssetId")) then
            if previous:IsA("Model") then local sign=part:FindFirstChild("WCE_OfficialSign") if sign then sign:Destroy() end end
            return true
        end
    end
    if not template then serviceSign(part) return false end
    local m=template:Clone()
    if not m then serviceSign(part) return false end
    local ok,err=pcall(function()
        art.sanitize(m,"Rig")
        m.Name="Official" m:SetAttribute("WCE_NoFire",true) m:SetAttribute("WCE_VisualActor",true) m:SetAttribute("WCE_DisableRagdoll",true)
        m:SetAttribute("WCE_ServiceRig",true)
        local hum=m:FindFirstChildOfClass("Humanoid")
        if hum then hum.DisplayDistanceType=Enum.HumanoidDisplayDistanceType.None hum.RequiresNeck=false hum.BreakJointsOnDeath=false hum.Health=hum.MaxHealth pcall(function() hum.EvaluateStateMachine=false end) end
        local cf,size=m:GetBoundingBox()
        if size.Y>5.8 or size.X>3.3 or size.Z>3.3 then
            m:ScaleTo(m:GetScale()*math.min(5.8/size.Y,3.3/size.X,3.3/size.Z))
            cf,size=m:GetBoundingBox()
        end
        -- Markers are centered 1.4 studs above public floor. Preserve marker
        -- placement and facing; no movement or modification of the real desk.
        local target=part.CFrame*CFrame.new(0,size.Y/2-1.4,0)
        m:PivotTo(target*cf:ToObjectSpace(m:GetPivot()))
        for _,o in ipairs(m:GetDescendants()) do
            if o:IsA("BasePart") then o.Anchored=true o.CanCollide=false o.CanTouch=false o.CanQuery=false end
        end
        assert(visible(m),"clerk has no visible parts")
        m.Parent=part
    end)
    if not ok then m:Destroy() U.warn("Official placement failed: "..tostring(err)) if not previous then serviceSign(part) end return false end
    if previous then previous:Destroy() end
    local sign=part:FindFirstChild("WCE_OfficialSign") if sign then sign:Destroy() end
    print("[WCE Officials] Visible clerk at "..part.Name.." | source ID "..tostring(m:GetAttribute("WCE_SourceAssetId")))
    return true
end
function S.refreshServices(base,art)
    for _,name in ipairs({"PermitDesks","MerchandiseShops"}) do
        for _,p in ipairs(U.children(base:FindFirstChild(name))) do
            if p:IsA("BasePart") and (p:GetAttribute("WCE_Official")==true or
                name=="PermitDesks" and p.Name:lower():find("permit office",1,true) or
                name=="MerchandiseShops" and p:GetAttribute("WCE_Wholesale")==true) then
                local ok,why=pcall(S.serviceRig,p,art)
                if not ok then U.warn("Clerk refresh recovered: "..tostring(why)) end
            end
        end
    end
end
function S.reportServices(base)
    for _,name in ipairs({"PermitDesks","MerchandiseShops"}) do
        local count=0
        for _,p in ipairs(U.children(base:FindFirstChild(name))) do
            if p:IsA("BasePart") and (name=="PermitDesks" or p:GetAttribute("WCE_Wholesale")==true) then
                count+=1
                local m=p:FindFirstChild("Official")
                local shown=0
                if m and m:IsA("Model") then
                    for _,o in ipairs(m:GetDescendants()) do if o:IsA("BasePart") and o.Transparency<.95 then shown+=1 end end
                end
                if shown>0 then print("[WCE Officials] Saved scene: "..p:GetFullName().." | "..shown.." visible parts")
                else U.warn("No saved clerk at "..p:GetFullName().."; run edit setup or use selected official command.") end
            end
        end
        if count==0 then U.warn("No saved "..name.." service. Run v1.1.3 Studio Setup in Edit mode.") end
    end
end
-- Developer explicitly designates real source art inserted through Toolbox.
-- Clone, sanitize, and fit that art; do not invent a body or change the source.
function S.selectedOfficial(art)
    local run=game:GetService("RunService")
    assert(run:IsStudio() and not run:IsRunning(),"Stop Play first.")
    local selected=game:GetService("Selection"):Get()
    assert(#selected==1 and selected[1]:IsA("Model"),"Select one actual NPC model (not the entire convention).")
    local original=selected[1]
    local clone=assert(original:Clone(),"NPC not cloneable")
    art.sanitize(clone,"Rig")
    local n=0
    for _,o in ipairs(clone:GetDescendants()) do if o:IsA("BasePart") and o.Transparency<.95 then n+=1 end end
    assert(n>0 and n<=180,"Selected NPC requires visible original art (max 180 parts).")
    clone:SetAttribute("WCE_SourceAssetId",nil)
    clone:SetAttribute("WCE_DeveloperSelectedOfficial",true)
    local base=assert(workspace:FindFirstChild("WCEMap"),"Missing WCEMap")
    local adapter={officialTemplate=function() return clone end,sanitize=art.sanitize}
    S.edit(adapter,nil,nil,true)
    for _,name in ipairs({"PermitDesks","MerchandiseShops"}) do
        for _,p in ipairs(U.children(base:FindFirstChild(name))) do
            if p:IsA("BasePart") and (name=="PermitDesks" or p:GetAttribute("WCE_Wholesale")==true) then
                S.serviceRig(p,adapter)
            end
        end
    end
    clone:Destroy()
    S.reportServices(base)
    print("[WCE Officials] Saved developer-selected NPC copies. Remove raw Toolbox import before Play.")
end
function S.hidePreviews(base)
    for _,name in ipairs({"Machines","MiniEvents"}) do
        local f=base:FindFirstChild(name)
        if f then for _,p in ipairs(f:GetDescendants()) do
            if p:IsA("BasePart") and p:GetAttribute("WCE_EditMarker")==true then p.Transparency=1 end
        end end
    end
end
function S.edit(art,config,machines,servicesOnly)
    assert(game:GetService("RunService"):IsStudio() and not game:GetService("RunService"):IsRunning(),"Stop Play first")
    local base=workspace:FindFirstChild("WCEMap") assert(base,"Missing WCEMap")
    S.panels(base)
    local volumes=rooms()
    if #volumes==0 then U.warn("No PanelRooms volumes; add sites manually.") return end
    local ref=volumes[1].Position.Y-volumes[1].Size.Y/2
    local clear=floorCheck(base,{workspace:FindFirstChild("PanelRooms")})
    local reserved={}
    local function public(p)
        for _,room in ipairs(volumes) do if U.inside(room,p+V(0,2.8,0)) then return false end end
        return not insideAny(base,{"DealerZones","NPCNoWalkZones","HotelRooms","StaffAreas"},p+V(0,2.8,0))
    end
    local points={}
    for _,m in ipairs(U.children(base:FindFirstChild("SoloWalkPoints"))) do
        if m:IsA("BasePart") and m:GetAttribute("NPCDisabled")~=true and m:GetAttribute("NPCOutdoor")~=true
            and math.abs(m.Position.Y-ref)<=6 and public(m.Position) then
            local p=clear(m.Position,ref,2.8,2.8,5)
            if p then table.insert(points,p) end
        end
    end
    local function space(pos,min)
        for _,p in ipairs(reserved) do if (p-pos).Magnitude<min then return false end end
        return true
    end
    local function placement(w,d,h,distance)
        for _,p in ipairs(points) do
            for _,offset in ipairs({V(distance,0,0),V(-distance,0,0),V(0,0,distance),V(0,0,-distance)}) do
                local at=clear(p+offset,ref,w,d,h)
                if at and public(at) and space(at,13) and U.isClear(p+V(0,2.8,0),at+V(0,2.8,0)) then
                    local clearWalk=true
                    for _,q in ipairs(points) do if (at-q).Magnitude<3 then clearWalk=false break end end
                    if clearWalk then return at,p end
                end
            end
        end
    end
    local function service(name,desks,wholesale)
        local existing
        for _,o in ipairs(desks:GetChildren()) do
            if o:IsA("BasePart") and (not wholesale or not o:GetAttribute("ItemId") and not o:GetAttribute("Category"))
                and (o:GetAttribute("WCE_Official")==true or (wholesale and (o:GetAttribute("WCE_Wholesale")==true or o.Name:lower():find("wholesale",1,true))) or (not wholesale and o.Name:lower():find("permit office",1,true))) then existing=o break end
        end
        if not existing then
            -- Keep a custom authored permit desk rather than spawn a duplicate.
            if not wholesale then for _,o in ipairs(desks:GetChildren()) do if o:IsA("BasePart") then existing=o break end end end
            if not existing then
            local at,p=placement(4,4,7,6)
            if not at then U.warn("No safe location for "..name..". Place an anchored noncolliding Part in "..desks:GetFullName().." with WCE_Official=true.") return end
            existing=marker(desks,name,at+V(0,1.4,0),V(1,2.8,1))
            existing.CFrame=CFrame.lookAt(existing.Position,V(p.X,existing.Position.Y,p.Z))
            existing:SetAttribute("WCE_Official",true)
            end
        end
        if existing:GetAttribute("WCE_Official")==true then existing.Transparency=1 end
        if wholesale then existing:SetAttribute("WCE_Wholesale",true) end
        table.insert(reserved,existing.Position)
        S.serviceRig(existing,art)
    end
    service("Convention permit office",folder(base,"PermitDesks"),false)
    service("Wholesale merchandise",folder(base,"MerchandiseShops"),true)
    S.refreshServices(base,art)
    if servicesOnly then return end
    local publicMachines=folder(base,"Machines")
    local mini=folder(base,"MiniEvents")
    for _,m in ipairs(mini:GetChildren()) do if m:GetAttribute("EventType")=="Spill" then print("[WCE Sites] Authored spill scene preserved: "..m.Name) return end end
    for _,m in ipairs(publicMachines:GetChildren()) do
        if m:GetAttribute("WCE_SpillEnabled")==true and m:FindFirstChild("SpillSource",true) and m:FindFirstChild("Drops") then
            print("[WCE Sites] Editable vending already exists: "..m.Name) return
        end
    end
    local at,p=placement(6,6,8,8)
    if not at then U.warn("No safe editable vending placement. Add a Model with Preset=Snacks, Interaction, SpillSource, Drops and WCE_SpillEnabled=true.") return end
    local mount=Instance.new("Part") mount.Name="Mount"
    mount.CFrame=CFrame.lookAt(at,V(p.X,at.Y,p.Z))
    local model=machines.build(setmetatable({cfg=config.Machines},machines),{Mount=mount},"Vending")
    mount:Destroy()
    if not model then U.warn("Existing vending template could not be cloned.") return end
    local _,size=model:GetBoundingBox()
    if size.X>5.8 or size.Z>5.8 or size.Y>7.8 then
        model:Destroy() U.warn("Vending template exceeds the checked placement box. Position your model manually.") return
    end
    local front=(p-at).Unit
    local side=V(front.Z,0,-front.X)
    local source=at+front*2+V(0,1.25,0)
    local drops=folder(model,"Drops")
    for i=-1,1 do
        local dest=clear(p+side*i*1.6,ref,1.1,1.1,3)
        if dest and public(dest) and U.isClear(source,dest+V(0,1,0)) and not drops:FindFirstChild(tostring(i+2)) then
            marker(drops,tostring(i+2),dest,V(.35,.12,.35),true)
        end
    end
    if #drops:GetChildren()==0 then model:Destroy() U.warn("No safe vending spill landing zones.") return end
    if not U.part(model,"Interaction") then marker(model,"Interaction",at+front*3+V(0,2.5,0),V(.4,.4,.4)) end
    if not U.part(model:FindFirstChild("SpillSource",true)) then marker(model,"SpillSource",source,V(.4,.4,.4),true) end
    model.Name="Convention vending (editable)"
    model:SetAttribute("Preset","Snacks") model:SetAttribute("WCE_SpillEnabled",true)
    model.Parent=publicMachines
    print("[WCE Sites] EDITABLE public vending created: "..model:GetFullName()..". Move the entire model including SpillSource and Drops.")
end
return S