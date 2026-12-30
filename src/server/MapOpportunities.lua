-- Worst Convention Ever v1.0.6 | Runtime-only safe event / money marker fallback.
-- Never relocates, modifies, or inserts colliding geometry into the map.
local Players=game:GetService("Players")
local Ground=require(script.Parent.CrowdGround)
local Nav=require(script.Parent.CrowdNavigation)
local Anim=require(script.Parent.CrowdAnimation)
local U=require(script.Parent.Util)
local FireProps=require(script.Parent.FireProps)
local RS=game:GetService("ReplicatedStorage")
local O={}
local V=Vector3.new
local function part(parent,name,pos,size,visible,color)
    local p=Instance.new("Part")
    p.Name=name p.Size=size p.CFrame=CFrame.new(pos)
    p.Anchored=true p.CanCollide=false p.CanTouch=false p.CanQuery=false
    p.Transparency=visible and 0 or 1 p.CastShadow=visible==true
    p.Material=Enum.Material.SmoothPlastic
    if color then p.Color=color end
    p:SetAttribute("WCE_AutoOpportunity",true)
    p.Parent=parent return p
end
local function folder(parent,name,class)
    local f=Instance.new(class or "Folder") f.Name=name
    f:SetAttribute("WCE_AutoOpportunity",true) f.Parent=parent return f
end
local function hasPart(f)
    for _,p in ipairs(f:GetChildren()) do if p:IsA("BasePart") then return true end end
    return false
end
local function spread(list,pos,min)
    for _,p in ipairs(list) do if (p-pos).Magnitude<min then return false end end
    return true
end
local function hasScene(f,kind)
    for _,p in ipairs(f:GetChildren()) do
        if p:IsA("Model") and p:GetAttribute("EventType")==kind then return true end
    end
    return false
end
-- Ground samples come from the SAME first-floor policy used by the crowd,
-- never a global coordinate or a downward cast from the roof.
function O.survey(ctx)
    local nav=Nav.get(ctx)
    local ground=Ground.new(ctx,nav)
    local excluded=Ground.exclusions(ctx)
    for _,name in ipairs({"MiniEvents","FloodZones","FireTargets","ExtinguisherStations","StaffPatrols"}) do
        if ctx.map[name] then table.insert(excluded,ctx.map[name]) end
    end
    local overlap=OverlapParams.new()
    overlap.FilterType=Enum.RaycastFilterType.Exclude overlap.FilterDescendantsInstances=excluded
    overlap.RespectCanCollide=true overlap.MaxParts=1
    local function acceptable(p)
        local center=p+V(0,2.8,0)
        return nav.Policy:floorAllowed({},center) and not nav.Policy:zoneAt(center)
            and not ctx.hotel:anyRoomAt(center)
    end
    local function clear(p,w,d,height,witness)
        if not acceptable(p) then return false end
        -- Floor below ALL corners, no hallway ledges, stair steps or wall
        -- clipping. Require a nearly level continuous supporting surface.
        local radiusX,radiusZ=w/2,d/2
        for _,offset in ipairs({V(0,0,0),V(radiusX,0,radiusZ),V(-radiusX,0,radiusZ),
            V(radiusX,0,-radiusZ),V(-radiusX,0,-radiusZ)}) do
            local sample=p+offset
            local actual=Ground.surface(ctx,sample+V(0,1,0),excluded)
            if not actual or math.abs(actual.Y-p.Y)>0.4 or not acceptable(sample) then return false end
            if witness and nav.Policy:zoneAt(sample+V(0,height/2,0)) then return false end
        end
        return #workspace:GetPartBoundsInBox(CFrame.new(p+V(0,height/2+0.18,0)),V(w,height,d),overlap)==0
    end
    local points={}
    -- Scan bounded number of existing safe markers, deduplicated spatially.
    for _,marker in ipairs(ground:positions()) do
        if #points>=100 then break end
        if marker:GetAttribute("NPCOutdoor")~=true and marker:GetAttribute("WCE_NoAutoEvents")~=true then
            local pos=ground.Sample[marker]
            if pos and clear(pos,1.8,1.8,4.5) and spread(points,pos,5) then table.insert(points,pos) end
        end
    end
    local function floorNear(p,offset)
        local near=Ground.surface(ctx,p+offset+V(0,1,0),excluded)
        if near and math.abs(near.Y-p.Y)<=0.4 and acceptable(near) then return near end
    end
    local function route(a,b)
        local length=(b-a).Magnitude
        if length<12 or length>55 or math.abs(a.Y-b.Y)>0.4 then return false end
        if not nav.Policy:segmentAllowed(a+V(0,2.8,0),b+V(0,2.8,0)) then return false end
        local steps=math.ceil(length/2.5)
        for i=0,steps do
            if not clear(a:Lerp(b,i/steps),4.2,4.2,7,true) then return false end
        end
        return true
    end
    return points,clear,floorNear,route
end
local offsets={V(6,0,0),V(-6,0,0),V(0,0,6),V(0,0,-6)}
function O.setup(ctx)
    local cfg=ctx.config.AutoOpportunities
    if not cfg or not cfg.Enabled then return end
    local map=ctx.map
    local points,clear,floorNear,route=O.survey(ctx)
    local counts={Cash=0,Fire=0,Flood=0,Stations=0,Outfit=0,Chase=0,Spill=0}
    if #points==0 then U.warn("Auto opportunities: no verified public first-floor markers. Add SoloWalkPoints / MoneySpawns / explicit event sites.") return end
    -- True cash tokens are kept per player by Commerce. These markers contain
    -- NO money or GUI; local clients only render cash sent to that account.
    if cfg.Cash and not hasPart(map.MoneySpawns) then
        for _,p in ipairs(points) do
            if counts.Cash>=math.clamp(cfg.MaxCashSites or 36,1,60) then break end
            counts.Cash+=1
            part(map.MoneySpawns,"AutoCash_"..counts.Cash,p+V(0,0.04,0),V(0.15,0.08,0.15))
        end
    end
    -- Props are only generated beside existing walk points, not on them.
    local reserved={}
    -- On a smaller map reserve room for EVERY event type before duplicating
    -- stations/props. This avoids exhausting the survey with fire sites alone.
    local roomy=#points>=16
    local function placeSide(parent,name,max,w,d,h,color,invisible)
        local made=0
        for _,p in ipairs(points) do
            if made>=max then break end
            for _,offset in ipairs(offsets) do
                local at=floorNear(p,offset)
                if at and spread(points,at,3.0) and spread(reserved,at,14) and clear(at,w+1.0,d+1.0,h+0.2) then
                    table.insert(reserved,at) made+=1
                    part(parent,name..made,at+V(0,h/2,0),V(w,h,d),not invisible,color)
                    break
                end
            end
        end
        return made
    end
    if cfg.Disasters then
        local assets=RS.WCE:FindFirstChild("Assets")
        local props=assets and assets:FindFirstChild("EventProps")
        local art=props and props:FindFirstChild("Extinguisher")
        local ready=not ctx.hasArt or ctx.hasArt("Extinguisher")
        if ctx.EditSetup and ready and not hasPart(map.ExtinguisherStations) and (not ctx.hasArt or art) then
            counts.Stations=placeSide(map.ExtinguisherStations,"Emergency Extinguisher ",roomy and 2 or 1,0.65,0.65,1.6,nil,true)
        end
        if ready and hasPart(map.ExtinguisherStations) then counts.Fire=FireProps.populate(ctx,points) end
        if ctx.EditSetup and ready and art and art:IsA("Model") and art.Archivable then
            for _,station in ipairs(map.ExtinguisherStations:GetChildren()) do
                if station:IsA("BasePart") and station:GetAttribute("WCE_AutoOpportunity")==true and not station:FindFirstChild("WCE_ExtinguisherVisual") then
                    local clone=art:Clone() clone.Name="WCE_ExtinguisherVisual"
                    clone:PivotTo(station.CFrame) clone.Parent=station
                    station.Transparency=1
                end
            end
        end
        if ctx.config.Events.FloodEnabled and not hasPart(map.FloodZones) then
            for _,p in ipairs(points) do
                if counts.Flood>=(roomy and 2 or 1) then break end
                if spread(reserved,p,14) and clear(p,8,8,4,true) then
                    counts.Flood+=1 table.insert(reserved,p)
                    part(map.FloodZones,"AutoFlood_"..counts.Flood,p+V(0,1.85,0),V(8,3.7,8))
                end
            end
        end
    end
    if cfg.Scenes and ctx.config.MiniEvents.Enabled then
        local makeOutfit=not hasScene(map.MiniEvents,"Outfit")
        local makeChase=not hasScene(map.MiniEvents,"Chase")
        local makeSpill=not hasScene(map.MiniEvents,"Spill")
        for _,machine in ipairs(map.Machines:GetChildren()) do
            if machine:GetAttribute("WCE_SpillEnabled")==true and machine:FindFirstChild("SpillSource",true)
                and machine:FindFirstChild("Drops") then makeSpill=false break end
        end
        local starts={}
        for _,p in ipairs(points) do
            if (not makeOutfit or counts.Outfit>=3) and (not makeChase or counts.Chase>=3) then break end
            if spread(starts,p,18) then
                local kind
                if makeChase and counts.Chase<3 and (counts.Chase<=counts.Outfit or not makeOutfit) then kind="Chase"
                elseif makeOutfit and counts.Outfit<3 then kind="Outfit"
                elseif makeChase and counts.Chase<3 then kind="Chase" end
                if kind then
                    counts[kind]+=1 table.insert(starts,p)
                    local m=folder(map.MiniEvents,"Auto"..kind.."_"..counts[kind],"Model")
                    m:SetAttribute("EventType",kind)
                    local r=folder(m,"Route")
                    part(r,"01",p,V(.1,.1,.1))
                end
            end
        end
        -- Prefer authored editable machines/sites. Never invent runtime-only vending props.
        if makeSpill then
            for _,m in ipairs(map.Machines:GetChildren()) do
                -- A real machine's explicitly authored outlet wins over decorative fallback.
                local outlet=m:FindFirstChild("SpillSource",true)
                if outlet and outlet:IsA("BasePart") and counts.Spill<(roomy and 2 or 1) then
                    for _,floor in ipairs(points) do
                        local delta=floor-outlet.Position
                        if delta.Magnitude>=3 and delta.Magnitude<=12 and clear(floor,5,5,3,true)
                            and spread(reserved,floor,12) and U.isClear(outlet.Position,floor+V(0,1,0),Ground.exclusions(ctx,{outlet})) then
                            counts.Spill+=1 table.insert(reserved,floor)
                            local scene=folder(map.MiniEvents,"RealMachineSpill_"..counts.Spill,"Model")
                            scene:SetAttribute("EventType","Spill")
                            part(scene,"Source",outlet.Position,V(.1,.1,.1))
                            local drops=folder(scene,"Drops")
                            local side=V(-delta.Z,0,delta.X)
                            if side.Magnitude<.1 then side=V(1,0,0) else side=side.Unit end
                            for j=-1,1 do part(drops,tostring(j+2),floor+side*j*1.4,V(.1,.1,.1)) end
                            break
                        end
                    end
                end
            end
            if counts.Spill==0 then U.warn("No editable spill machine. Run the WCE Studio site setup command in Edit mode.") end
        end
    end
    -- Static counters are authored by the edit-mode setup. Do not silently
    -- recreate a missing/invisible desk during Play.
    if not hasPart(map.PermitDesks) then U.warn("Permit office missing: run v1.1.3 Edit setup.") end
    local general=false
    for _,p in ipairs(map.MerchandiseShops:GetChildren()) do
        if p:IsA("BasePart") and p:GetAttribute("WCE_Wholesale")==true and not p:GetAttribute("ItemId") and not p:GetAttribute("Category") then general=true break end
    end
    if not general then U.warn("Wholesale desk missing: run v1.1.3 Edit setup.") end
    if ctx.EditSetup and #map.PanelStages:GetChildren()==0 and not workspace:FindFirstChild("PanelRooms") then
        for _,p in ipairs(points) do
            if spread(reserved,p,14) and clear(p,7,7,4,true) then
                local m=folder(map.PanelStages,"Temporary demonstration area","Model")
                part(m,"Host",p+V(0,1.6,0),V(1.2,2,1.2),true,Color3.fromRGB(92,113,127))
                part(m,"Audience",p+V(0,1.4,3),V(.18,.2,.18))
                local seats=folder(m,"Seats")
                for i=-1,1 do part(seats,"Seat"..i,p+V(i*2,2.8,3),V(.1,.1,.1)) end
                table.insert(reserved,p) break
            end
        end
    end
    if cfg.Cash and not hasPart(map.MoneySpawns) then U.warn("Floor money needs public MoneySpawns.") end
    if cfg.Disasters then
        if #FireProps.targets(ctx)==0 then U.warn("No real fire prop: tag actual furniture WCE_FireProp or add ObjectValue references to FireTargets.") end
        if ctx.config.Events.FloodEnabled and not hasPart(map.FloodZones) then U.warn("No safe flood zone; add an explicit FloodZones volume.") end
    end
    print(string.format("[WCE Opportunities] New auto sites: cash=%d fire=%d flood=%d extinguisher=%d outfit=%d chase=%d spill=%d",
        counts.Cash,counts.Fire,counts.Flood,counts.Stations,counts.Outfit,counts.Chase,counts.Spill))
    -- Existing authored sites are intentionally not duplicated. Zero new sites
    -- need not indicate that money or chaotic events were disabled.
    local function countParts(folder)
        local n=0
        for _,p in ipairs(folder:GetChildren()) do if p:IsA("BasePart") then n+=1 end end
        return n
    end
    local scenes={Outfit=0,Chase=0,Spill=0}
    local sceneNodes=U.children(map.MiniEvents)
    for _,m in ipairs(U.children(map.Machines)) do
        if m:GetAttribute("WCE_SpillEnabled")==true then table.insert(sceneNodes,m) end
    end
    for _,m in ipairs(sceneNodes) do
        local kind=m:GetAttribute("WCE_SpillEnabled")==true and "Spill" or m:GetAttribute("EventType")
        if m:IsA("Model") and scenes[kind]~=nil then scenes[kind]+=1 end
    end
    print(string.format("[WCE Opportunities] Total existing markers: cash=%d fire=%d flood=%d extinguisher=%d outfit=%d chase=%d spill=%d",
        countParts(map.MoneySpawns),#FireProps.targets(ctx),countParts(map.FloodZones),countParts(map.ExtinguisherStations),
        scenes.Outfit,scenes.Chase,scenes.Spill))
    return points,clear
end
-- Optional one real staff rig on a validated public first-floor point.
-- Only if no authored staff registered. No global crowd cap or route changes.
function O.staffFallback(ctx,points)
    local cfg=ctx.config.AutoOpportunities
    if not cfg or not cfg.Enabled or not cfg.Staff or type(points)~="table" or #points==0 or #ctx.staff.staff>0 then return end
    task.spawn(function()
        while not ctx.profiles.closing and #Players:GetPlayers()==0 do task.wait(2) end
        if ctx.profiles.closing or #ctx.staff.staff>0 then return end
        local desc=Instance.new("HumanoidDescription")
        desc.TorsoColor=Color3.fromRGB(180,50,55)
        desc.LeftLegColor=Color3.fromRGB(40,42,51) desc.RightLegColor=desc.LeftLegColor
        local ok,model=pcall(function()
            return Players:CreateHumanoidModelFromDescriptionAsync(desc,Enum.HumanoidRigType.R6)
        end)
        desc:Destroy()
        if not ok or not model then U.warn("Staff fallback unavailable; add an R6 Staff rig.") return end
        if ctx.profiles.closing or #ctx.staff.staff>0 then model:Destroy() return end
        local root=U.part(model,"HumanoidRootPart")
        local hum=model:FindFirstChildOfClass("Humanoid")
        if not root or not hum then model:Destroy() return end
        -- Recheck geometry and transient actors after asynchronous rig creation.
        local open=OverlapParams.new()
        open.FilterType=Enum.RaycastFilterType.Exclude
        open.FilterDescendantsInstances={model} open.RespectCanCollide=true open.MaxParts=1
        local pos
        for _,p in ipairs(points) do
            local center=p+V(0,2.8,0)
            if #workspace:GetPartBoundsInBox(CFrame.new(center),V(3.2,4.6,3.2),open)==0
                and not ctx.hotel:anyRoomAt(center) then
                pos=p break
            end
        end
        if not pos then model:Destroy() U.warn("No free first-floor staff spawn.") return end
        local rootHeight=root.Size.Y/2+hum.HipHeight
        if hum.RigType==Enum.HumanoidRigType.R6 then
            local leg=U.part(model,"Left Leg") rootHeight+=leg and leg.Size.Y or 2
        end
        model.Name="WCE_AutoStaff" model:SetAttribute("WCE_AutoOpportunity",true)
        model:PivotTo(CFrame.new(pos+V(0,math.max(2.5,rootHeight),0))*root.CFrame:ToObjectSpace(model:GetPivot()))
        for _,obj in ipairs(model:GetDescendants()) do
            if obj:IsA("LuaSourceContainer") then obj:Destroy()
            elseif obj:IsA("BasePart") then obj.Anchored=false end
        end
        -- At most three nearby, geometry-checked patrol points. Staff also
        -- responds to curfew/misconduct via the existing Staff service.
        local patrol=folder(ctx.map.StaffPatrols,model.Name)
        part(patrol,"01",pos+V(0,3,0),V(0.1,0.1,0.1))
        local made=1
        for _,p in ipairs(points) do
            if made>=3 then break end
            local dist=(p-pos).Magnitude
            if dist>=12 and dist<=35 and math.abs(p.Y-pos.Y)<=0.4
                and ctx.crowdNav.Policy:segmentAllowed(pos+V(0,3,0),p+V(0,3,0))
                and U.isClear(pos+V(0,3,0),p+V(0,3,0),Ground.exclusions(ctx)) then
                made+=1 part(patrol,string.format("%02d",made),p+V(0,3,0),V(0.1,0.1,0.1))
            end
        end
        model.Parent=ctx.map.Staff
        local npc=ctx.staff:register(model)
        if not npc then model:Destroy() patrol:Destroy() return end
        local animated,err=pcall(Anim.start,npc)
        if not animated then U.warn("Staff walk animation unavailable: "..tostring(err)) end
        print("[WCE Opportunities] One runtime staff NPC registered.")
        if animated then
            while model.Parent and hum.Health>0 and not ctx.profiles.closing do
                Anim.update(npc,U.isDown(model),os.clock())
                task.wait(0.2)
            end
            Anim.destroy(npc)
        end
    end)
end
return O