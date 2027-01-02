-- One explicit Edit-mode operation for the builder's actual lobby/cabinets.
-- No asset downloads or replacement meshes, no automatic startup edits.
local RunService=game:GetService("RunService")
local SS=game:GetService("ServerStorage")
local Tags=game:GetService("CollectionService")
local History=game:GetService("ChangeHistoryService")
local U=require(script.Parent.Util)
local M=require(script.Parent.MachineMechanics)
local S=require(script.Parent.MachineSetup)
local P=require(script.Parent.ArcadePlacement)
local V=Vector3.new
local A={}
local ROOT="HQ1's claw machines"
local function norm(s) return s:lower():gsub("[^%w]","") end
local function folder(parent,name)
    local f=parent:FindFirstChild(name)
    if not f then f=Instance.new("Folder") f.Name=name f.Parent=parent end
    assert(f:IsA("Folder"),name.." is not a Folder")
    return f
end
local function marker(root,name,cf,size)
    local p=root:FindFirstChild(name)
    if p then
        -- A real part/mesh may have the semantic name already. Do not
        -- overwrite or delete its artwork just to create a WCE sensor.
        if p:IsA("BasePart") and p.Transparency>=.99 and not p.CanCollide then return p end
        p.Name="Original"..name
    end
    p=Instance.new("Part") p.Name=name p.Size=size or V(.2,.2,.2) p.CFrame=cf
    p.Transparency=1 p.Anchored=true p.CanCollide=false p.CanQuery=false p.CanTouch=false p.CastShadow=false
    p:SetAttribute("WCE_ArcadeMarker",true) p.Parent=root return p
end
local function bounds(x)
    if x:IsA("BasePart") then return x.CFrame,x.Size end
    if x:IsA("Model") and x:FindFirstChildWhichIsA("BasePart",true) then return x:GetBoundingBox() end
end
local function upright(x)
    local at=x:GetPivot()
    local f=V(at.LookVector.X,0,at.LookVector.Z)
    if f.Magnitude<.1 then return nil end
    return CFrame.lookAt(at.Position,at.Position+f.Unit)
end
local function physical(x) return x:IsA("BasePart") or x:IsA("Model") end
local function named(root,aliases,accept)
    -- Prefer the first explicit alias that identifies one separate instance.
    -- Never choose among multiple equally named components.
    for _,alias in ipairs(aliases) do
        local found={}
        for _,o in ipairs(root:GetDescendants()) do
            if physical(o) and norm(o.Name)==alias and (not accept or accept(o)) then
                local nested=false
                for _,p in ipairs(found) do if o:IsDescendantOf(p) then nested=true break end end
                if not nested then table.insert(found,o) end
            end
        end
        if #found==1 then return found[1] end
        if #found>1 then return nil,"ambiguous "..alias end
    end
    return nil
end
local HEAD={"clawhead","grabberhead","clawassembly","grabberassembly","grabhead","clawmodel","claw","grabber","gripper","clawmechanism","catcher"}
local CHUTE={"prizechute","prizehole","prizedrop","drophole","winhole","prizedropoff","dropoff","dropzone","chute","prizeslot","prizebin","retrievaltray","retrieval","collectiontray","prizeexit","prizerelease","prizereceiver","prizecollection","holepart","hole"}
local BED={"clawbay","prizebed","prizefloor","playfield","prizeplatform","prizearea","itemfloor","itembed","prizeholder","prizebase","prizesurface","glassbottom","bed","platform","floor","bottom"}
local CONTROL={"interaction","controlpanel","joystick","controls","control","startbutton","playbutton","buttonpanel"}
local OUTPUT={"dispense","spillsource","delivery","dispenseslot","dispenser","itemdrop","dropoff","retrievaltray","output","collectiontray","tray"}
local function headIn(root)
    return named(root,HEAD,function(o)
        local _,s=bounds(o)
        return s and s.X<=8 and s.Y<=8 and s.Z<=8
    end)
end
local function frontFrame(art,kind)
    local frame=upright(art)
    if not frame then return nil end
    local box,size=P.measure(art,frame)
    if not box or size.Y<3 or size.Y>20 or size.X<1.6 or size.X>15 or size.Z<1.6 or size.Z>15 then return nil end
    -- Use the authored control or retrieval opening to establish the front.
    -- A local offset selects one of the cabinet's own 4 horizontal axes.
    local cue=named(art,CONTROL) or named(art,kind=="Claw" and CHUTE or OUTPUT)
    if cue then
        local c=bounds(cue)
        if c then
            local p=box:PointToObjectSpace(c.Position)
            local x,z=p.X/math.max(size.X,.01),p.Z/math.max(size.Z,.01)
            if math.max(math.abs(x),math.abs(z))>.15 then
                local v=math.abs(x)>math.abs(z) and V(x>0 and 1 or -1,0,0) or V(0,0,z>0 and 1 or -1)
                local forward=box:VectorToWorldSpace(v)
                frame=CFrame.lookAt(box.Position,box.Position+forward)
                box,size=P.measure(art,frame)
            end
        end
    end
    return P.floorFrame(box,size),size
end
local function cabOK(art)
    if not art:IsA("Model") or not art.Archivable then return false end
    local frame=upright(art)
    if not frame then return false end
    local cf,s,n=P.measure(art,frame)
    return cf and n<=256 and s.Y>=3 and s.Y<=20 and s.X>=1.6 and s.X<=15 and s.Z>=1.6 and s.Z<=15
end
function A.claws(root)
    local found={}
    local function visit(o,depth)
        if depth>5 or #found>12 then return end
        if cabOK(o) and (o:GetAttribute("WCE_LobbyArcadeKind")=="Claw" or headIn(o)) then
            -- If there is a real cabinet nested beneath an unlabelled
            -- multipack, prefer that cabinet rather than wrapping the group.
            local nested=false
            for _,ch in ipairs(o:GetChildren()) do
                if cabOK(ch) and headIn(ch) then nested=true break end
            end
            if not nested then table.insert(found,o) return end
        end
        if o:IsA("Model") or o:IsA("Folder") then
            for _,ch in ipairs(o:GetChildren()) do if ch:IsA("Model") or ch:IsA("Folder") then visit(ch,depth+1) end end
        end
    end
    if root then visit(root,0) end
    return found
end
local function vendingName(name)
    local n=norm(name)
    return n:find("vending",1,true) or n:find("sodamachine",1,true) or n:find("drinkmachine",1,true)
end
function A.venders()
    local out={}
    -- Include authored WCE units as well as the example named vending model.
    for _,o in ipairs(workspace:GetDescendants()) do
        if o:IsA("Model") and (vendingName(o.Name) or o:GetAttribute("WCE_LobbyArcadeKind")=="Vending")
            and cabOK(o) and not o:FindFirstAncestor(ROOT) then
            local p=o.Parent
            local nested=false
            while p and p~=workspace do
                if p:IsA("Model") and vendingName(p.Name) and cabOK(p) then nested=true break end
                p=p.Parent
            end
            if not nested then table.insert(out,o) end
        end
    end
    table.sort(out,function(a,b)
        -- Prefer real imported artwork over the earlier WCE editable substitute.
        local aa=norm(a.Name):find("editable",1,true)~=nil
        local bb=norm(b.Name):find("editable",1,true)~=nil
        if aa~=bb then return not aa end
        return a:GetFullName()<b:GetFullName()
    end)
    -- A separate spill-event cabinet may already be placed by the builder.
    -- Do not relocate that unit when a genuine example is available.
    local real={}
    for _,o in ipairs(out) do
        if not norm(o.Name):find("editable",1,true) and not o:GetAttribute("WCE_Placeholder") then
            table.insert(real,o)
        end
    end
    return real
end
-- Only use an actual first-floor lobby volume, or an actual broad lobby floor
-- in the exact structure named in the current map. Never infer an entire building.
function A.room()
    local zones=U.sceneFolder("Zones")
    local map=workspace:FindFirstChild("WCEMap")
    local other=map and map:FindFirstChild("Zones")
    local containers={}
    if zones then table.insert(containers,zones) end
    if other and other~=zones then table.insert(containers,other) end
    if #containers>0 then
        for _,name in ipairs({"hotellobby","hotellobbyzone","hotelreception","lobbyzone","lobby"}) do
            local matches={}
            for _,container in ipairs(containers) do
                for _,p in ipairs(container:GetDescendants()) do
                    if p:IsA("BasePart") and norm(p.Name)==name and p.Size.X>=12 and p.Size.Z>=12 and p.CFrame.UpVector.Y>.995 then table.insert(matches,p) end
                end
            end
            if #matches==1 then
                local p=matches[1]
                return {CFrame=p.CFrame,Size=p.Size,FloorY=p.Position.Y-p.Size.Y/2,Source=p}
            elseif #matches>1 then return nil,"ambiguous lobby volumes" end
        end
    end
    local structure=workspace:FindFirstChild("Structure")
    local lobby=structure and structure:FindFirstChild("HotelLobbyStructure") or workspace:FindFirstChild("HotelLobbyStructure")
    if not lobby then return nil,"no HotelLobby zone or HotelLobbyStructure" end
    local floors={}
    for _,p in ipairs(lobby:GetDescendants()) do
        if p:IsA("BasePart") and p.Anchored and p.CanCollide and p.CFrame.UpVector.Y>.995
            and p.Size.X>=12 and p.Size.Z>=12 and p.Size.Y<=4
            and norm(p.Name):find("floor",1,true) and not P.doorPart(p) then
            table.insert(floors,p)
        end
    end
    local low=math.huge
    for _,p in ipairs(floors) do low=math.min(low,p.Position.Y+p.Size.Y/2) end
    local p
    for _,f in ipairs(floors) do
        if f.Position.Y+f.Size.Y/2<=low+.35 and (not p or f.Size.X*f.Size.Z>p.Size.X*p.Size.Z) then p=f end
    end
    if not p then return nil,"lobby has no individually identifiable broad ground floor; name its zone HotelLobby" end
    return {CFrame=p.CFrame,Size=p.Size,FloorY=p.Position.Y+p.Size.Y/2,Source=p}
end
local function connectedPart(o,property)
    local ok,a=pcall(function() return o[property] end)
    if ok and a then
        if a:IsA("Attachment") then return a:FindFirstAncestorWhichIsA("BasePart") end
        if a:IsA("BasePart") then return a end
    end
end
local function separateHead(art,head)
    -- Imported motors and external welds are legacy motion; detach only joints
    -- crossing the carried head boundary. Preserve cabinet-internal welds.
    for _,o in ipairs(art:GetDescendants()) do
        if o:IsA("JointInstance") or o:IsA("Constraint") or o:IsA("WeldConstraint") then
            local a=connectedPart(o,"Part0") or connectedPart(o,"Attachment0")
            local b=connectedPart(o,"Part1") or connectedPart(o,"Attachment1")
            if a and b and (a:IsDescendantOf(head)~=b:IsDescendantOf(head)) then o:Destroy() end
        end
    end
end
local function independent(art)
    for _,p in ipairs(art:GetDescendants()) do
        if p:IsA("BasePart") then
            for _,other in ipairs(p:GetConnectedParts(true)) do
                if not other:IsDescendantOf(art) then return false end
            end
        end
    end
    return true
end
local function wrap(root,o,name,pivot)
    if o:IsA("Model") then o.Parent=root o.Name=name o.PrimaryPart=nil o.WorldPivot=pivot return o end
    local m=Instance.new("Model") m.Name=name m.Parent=root o.Parent=m m.WorldPivot=pivot return m
end
local function fitSurface(box,size,floor,dimensions)
    local q=floor:PointToObjectSpace(box.Position)
    return size.X>=dimensions.X*.38 and size.Z>=dimensions.Z*.32 and size.Y<math.max(1.2,dimensions.Y*.16)
        and q.Y>=dimensions.Y*.12 and q.Y<=dimensions.Y*.64 and box.UpVector.Y>.98
end
local function bedOf(art,floor,dim,head,chute)
    local function valid(o)
        if o==head or o:IsDescendantOf(head) or o==chute or o:IsDescendantOf(chute) then return false end
        local cf,s=bounds(o)
        return cf and fitSurface(cf,s,floor,dim)
    end
    local b=named(art,BED,valid)
    if b then return b end
    -- Only infer an unnamed horizontal plate when one unique large surface
    -- can be distinguished from the cabinet base or ceiling.
    local plates={}
    for _,p in ipairs(art:GetDescendants()) do
        if p:IsA("BasePart") and p.Transparency<.95 and valid(p) then table.insert(plates,p) end
    end
    if #plates==1 then return plates[1] end
end
local function jawParts(head)
    local list={}
    local function jawName(s)
        local n=norm(s)
        return n:match("^jaw[%w]*$") or n:match("^prong[%w]*$") or n:match("^finger[%w]*$") or n:match("^claw%d+$")
    end
    for _,o in ipairs(head:GetDescendants()) do
        if physical(o) and jawName(o.Name) and o.Name~="JawLeft" and o.Name~="JawRight" then
            local nested=false
            for _,p in ipairs(list) do if o:IsDescendantOf(p) then nested=true break end end
            if not nested then table.insert(list,o) end
        end
    end
    return list
end
function A.prepareClaw(art,floor,dim)
    -- Preserve authored markers/moving assemblies with an existing mechanism.
    local existing=art:FindFirstChild("ClawHead")
    local function isMarker(name)
        local p=art:FindFirstChild(name)
        return p and p:IsA("BasePart") and not p.CanCollide and p.Transparency>=.99
    end
    if existing and existing:IsA("Model") and isMarker("ClawBay") and isMarker("ClawHome") and isMarker("PrizeChute") then
        separateHead(art,existing)
        for _,p in ipairs(art:GetDescendants()) do if p:IsA("BasePart") then p.Anchored=true end end
        for _,p in ipairs(existing:GetDescendants()) do if p:IsA("BasePart") then p.CanCollide=false p.CanTouch=false end end
        local rig=M.inspect(art,"Claw")
        if rig and #M.slots(art,"Claw",rig)>0 then return true end
    end
    local head,why=headIn(art)
    assert(head,why or "could not identify one original claw head/grabber")
    local chute=named(art,CHUTE,function(o)
        if o==head or o:IsDescendantOf(head) then return false end
        local c,s=bounds(o)
        if not c then return false end
        local p=floor:PointToObjectSpace(c.Position)
        return s.X>=.55 and s.Z>=.55 and s.X<=dim.X*.8 and s.Z<=dim.Z*.8
            and math.abs(p.X)+s.X/2<=dim.X/2+.18 and math.abs(p.Z)+s.Z/2<=dim.Z/2+.18
            and p.Y>=-.2 and p.Y<dim.Y*.72 and c.UpVector.Y>.98
    end)
    assert(chute,"could not identify an actual named prize hole/chute")
    local bed=bedOf(art,floor,dim,head,chute)
    assert(bed,"could not identify the prize bed uniquely")
    local hc,hs=bounds(head)
    assert(hs.Y<=dim.Y*.60 and hs.X<=dim.X*.85 and hs.Z<=dim.Z*.85,"ambiguous oversized claw assembly")
    -- Only use the original component geometry; markers are derived from its
    -- real plate, opening, and head. No visible substitutes are inserted.
    local bc,bs=bounds(bed)
    local cc,cs=bounds(chute)
    local bTop=bc.Position.Y+bs.Y*.5
    local cTop=cc.Position.Y+cs.Y*.5
    assert(bs.X>=2.15 and bs.Z>=2.15,"prize bed too narrow for the controllable claw")
    local headAt=hc.Position-V(0,hs.Y*.32,0)
    assert(headAt.Y>bTop+1,"claw is not in its raised/neutral pose")
    local neutral=CFrame.new(headAt)*floor.Rotation
    local headModel=wrap(art,head,"ClawHead",neutral)
    separateHead(art,headModel)
    -- Reuse a genuinely separate, narrow vertical suspension cable if
    -- present. Cable/rope meshes of other shapes stay untouched.
    if not art:FindFirstChild("ClawCable") then
        local cable=named(art,{"clawcable","grabbercable","cable","wire","rope"},function(o)
            if not o:IsA("BasePart") or o:IsDescendantOf(headModel) then return false end
            return o.Size.X<=.35 and o.Size.Z<=.35 and o.Size.Y>=.35 and o.CFrame.UpVector.Y>.995
                and math.abs(o.Position.X-headAt.X)<.6 and math.abs(o.Position.Z-headAt.Z)<.6
                and o.Position.Y>=headAt.Y
        end)
        if cable then cable.Name="ClawCable" cable.Parent=art cable.CanCollide=false cable.CanTouch=false end
    end
    for i,o in ipairs(jawParts(headModel)) do
        if i>6 then break end
        local c,s=bounds(o)
        if c then
            local hinge=V(c.Position.X,c.Position.Y+s.Y*.42,c.Position.Z)
            local radial=V(hinge.X-headAt.X,0,hinge.Z-headAt.Z)
            if radial.Magnitude>.08 then
                local j=wrap(headModel,o,"WCE_Jaw"..i,CFrame.new(hinge)*neutral.Rotation)
                j:SetAttribute("WCE_JawAxis",j:GetPivot():VectorToObjectSpace(radial.Unit:Cross(V(0,1,0))))
            end
        end
    end
    for _,p in ipairs(art:GetDescendants()) do if p:IsA("BasePart") then p.Anchored=true end end
    for _,p in ipairs(headModel:GetDescendants()) do if p:IsA("BasePart") then p.CanCollide=false p.CanTouch=false end end
    local bedCF=CFrame.new(bc.Position.X,bTop-.04,bc.Position.Z)*bc.Rotation
    marker(art,"ClawBay",bedCF,V(bs.X-.12,.08,bs.Z-.12))
    -- Keep an already-authored marker. Otherwise use the real hole's footprint
    -- and highest opening at/under the prize floor.
    marker(art,"PrizeChute",CFrame.new(cc.Position.X,math.min(cTop,bTop),cc.Position.Z)*cc.Rotation,V(cs.X,.1,cs.Z))
    local cp=art.PrizeChute.Position
    marker(art,"ClawHome",CFrame.new(cp.X,headAt.Y,cp.Z)*neutral.Rotation)
    local rig=M.inspect(art,"Claw")
    assert(rig and #M.slots(art,"Claw",rig)>0,"measured claw travel/chute does not validate")
    return true
end
local function disableLocal(o)
    if o:IsA("BaseScript") then o.Enabled=false
    elseif o:IsA("ProximityPrompt") then o.Enabled=false
    elseif o:IsA("ClickDetector") then o.MaxActivationDistance=0 end
end
local function prepare(art,kind,at,size)
    if kind=="Claw" then A.prepareClaw(art,at,size) end
    if kind=="Vending" then
        -- Only use actual, horizontal merchandise shelves. An opaque
        -- vending machine doesn't need floating display copies on its face.
        if not art:FindFirstChild("DisplaySlots") then
            local display=folder(art,"DisplaySlots")
            local shelves={}
            for _,p in ipairs(art:GetDescendants()) do
                if p:IsA("BasePart") and norm(p.Name):match("^shelf[%w]*$") and p.CFrame.UpVector.Y>.98 then
                    local q=at:PointToObjectSpace(p.Position)
                    if q.Y>size.Y*.24 and q.Y<size.Y*.85 and p.Size.X>=1 and p.Size.Z>=.5 and p.Size.Y<.8 then
                        table.insert(shelves,p)
                    end
                end
            end
            table.sort(shelves,function(a,b)return a.Position.Y<b.Position.Y end)
            local i=0
            for _,p in ipairs(shelves) do
                for _,x in ipairs(p.Size.X>=2.2 and {-.25,.25} or {0}) do
                    if i>=5 then break end
                    i+=1
                    marker(display,string.format("%02d",i),p.CFrame*CFrame.new(p.Size.X*x,p.Size.Y/2+.58,0))
                end
                if i>=5 then break end
            end
        end
        local output=named(art,OUTPUT)
        if output and not art:FindFirstChild("Dispense") then
            local c,s=bounds(output)
            if c then
                -- The old vending's visible outlet/tray, rather than a
                -- temporary placeholder dispenser on another cabinet.
                local q=at:PointToObjectSpace(c.Position)
                local pos=at:PointToWorldSpace(V(q.X,q.Y,math.min(q.Z,-size.Z/2)-.14))
                marker(art,"Dispense",CFrame.new(pos+V(0,.55,0))*at.Rotation)
                marker(art,"Delivery",CFrame.new(pos-V(0,math.min(.55,s.Y*.5),0))*at.Rotation,V(math.max(.9,math.min(2,s.X)),.15,1.4))
            end
        end
    end
    -- Put the WCE interaction on the measured customer side, not inside
    -- an old button or behind the glass. Preserve visible original parts.
    local interaction=art:FindFirstChild("Interaction")
    local target=at*CFrame.new(0,math.min(size.Y*.45,3),-size.Z/2-.75)
    if interaction then
        if interaction:IsA("BasePart") and interaction.Transparency>=.99 and not interaction.CanCollide then
            interaction.CFrame=target
            interaction:SetAttribute("WCE_ArcadeMarker",true)
        else
            interaction.Name="OriginalInteraction"
            marker(art,"Interaction",target)
        end
    else marker(art,"Interaction",target) end
    -- Existing shelf marks are respected; add only missing helpers.
    for _,p in ipairs(art:GetDescendants()) do
        disableLocal(p)
        if p:IsA("BasePart") and p.Transparency<.1 and p.Material~=Enum.Material.Glass and p.Material~=Enum.Material.Neon then
            local n=norm(p.Name)
            if n=="cabinet" or n=="cabinetbody" or n=="cabinetbase" or n=="cabinetpanel" or n=="sidepanel" or n=="backpanel" or n=="maincolor" then
                p:SetAttribute("WCE_MachineColorRole","MainColor")
            elseif n=="trim" or n=="cabinettrim" or n=="accentcolor" or n=="cabinetframe" then
                p:SetAttribute("WCE_MachineColorRole","AccentColor")
            end
        end
    end
end
function A.doorReservations(room)
    local out={}
    for _,v in ipairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") and P.doorPart(v) then
            local q=room.CFrame:PointToObjectSpace(v.Position)
            if math.abs(q.X)<room.Size.X/2+10 and math.abs(q.Z)<room.Size.Z/2+10
                and math.abs(v.Position.Y-room.FloorY)<12 and v.Size.Magnitude<70 then
                -- Includes open/sliding door panels, frames and invisible door
                -- volumes; extra margin keeps the cabinet away from the swing.
                table.insert(out,{CFrame=v.CFrame,Size=v.Size+V(5,1,5)})
            end
        end
    end
    return out
end
local function reportTree(art)
    local lines={}
    for _,o in ipairs(art:GetDescendants()) do
        if physical(o) then
            local c,s=bounds(o)
            if c then table.insert(lines,string.format("%s [%s] %.2f x %.2f x %.2f",o:GetFullName(),o.ClassName,s.X,s.Y,s.Z)) end
        end
        if #lines>=65 then table.insert(lines,"… (more parts omitted)") break end
    end
    print("[WCE Arcade Inspect] "..art:GetFullName().."\n"..table.concat(lines,"\n"))
end
function A.report()
    assert(RunService:IsStudio() and not RunService:IsRunning(),"Use Studio Edit mode")
    local root=workspace:FindFirstChild(ROOT)
    if root then reportTree(root) else warn("[WCE Arcade] Missing Workspace[\""..ROOT.."\"]") end
    for _,v in ipairs(A.venders()) do reportTree(v) end
    local r,why=A.room()
    print("[WCE Arcade] Lobby: "..(r and r.Source:GetFullName() or tostring(why)))
end
local function savedSpots()
    local base=folder(workspace,"WCEMap")
    return folder(base,"MachineSpots")
end
function A.addSpot(spots,kind,at,size,index,room)
    local m=Instance.new("Model") m.Name="Lobby "..kind.." space "..index
    m:SetAttribute("MachineType",kind) m:SetAttribute("WCE_LobbyMachineSpot",true)
    m:SetAttribute("WCE_CabinetSize",size)
    m:SetAttribute("WCE_LobbyRoomCF",room.CFrame)
    m:SetAttribute("WCE_LobbyRoomSize",room.Size)
    m:SetAttribute("WCE_LobbyFloorY",room.FloorY)
    marker(m,"Mount",at)
    marker(m,"Interaction",at*CFrame.new(0,2,-size.Z/2-.7))
    local pad=marker(m,"EditorFootprint",at*CFrame.new(0,.035,0),V(size.X,.07,size.Z))
    pad.Color=Color3.fromRGB(102,193,174) pad.Transparency=.55 pad:SetAttribute("WCE_EditMarker",true)
    m.Parent=spots
    return m
end
-- Public cabinet organization is independent of the mechanism. Move
-- already registered art only; never activate, rename, rebuild or relocate
-- the original unconverted imported machine while its scripts await review.
function A.organize()
    assert(RunService:IsStudio() and not RunService:IsRunning(),"Use Studio Edit mode")
    local canonical=folder(folder(workspace,"WCEMap"),"Machines")
    local candidates,seen={},{}
    local function add(o)
        if o:IsA("Model") and o:IsDescendantOf(workspace) and o.Parent~=canonical and not seen[o]
            and o:FindFirstChild("Interaction") and (o:GetAttribute("Preset")=="Prizes"
                or o:GetAttribute("Preset")=="Snacks" or o:GetAttribute("Preset")=="Souvenirs" or o:GetAttribute("Preset")=="OriginalSnacks") then
            seen[o]=true table.insert(candidates,o)
        end
    end
    for _,o in ipairs(Tags:GetTagged("WCE_PublicMachine")) do add(o) end
    local relocated=U.sceneFolder("Machines")
    if relocated and relocated~=canonical then
        for _,o in ipairs(relocated:GetChildren()) do add(o) end
    end
    pcall(History.SetWaypoint,History,"Before WCE machine organization")
    local n=0
    for _,o in ipairs(candidates) do
        -- Imported originals may depend on sibling/group paths. Only move
        -- registered cabinets with no active legacy scripts and no outside weld.
        local active=false
        for _,d in ipairs(o:GetDescendants()) do
            if d:IsA("BaseScript") and d.Enabled then active=true break end
        end
        if active or not independent(o) then
            warn("[WCE Arcade] Kept original hierarchy pending script/connection review: "..o:GetFullName())
        elseif o.Name=="Convention vending (editable)" and canonical:FindFirstChild(o.Name) then
            warn("[WCE Arcade] Reserved replacement vending name is occupied: "..o:GetFullName())
        else
            o.Parent=canonical
            Tags:AddTag(o,"WCE_PublicMachine")
            n+=1
            print("[WCE Arcade] Organized "..o:GetFullName())
        end
    end
    pcall(History.SetWaypoint,History,"Organize WCE machines")
    print(string.format("[WCE Arcade] Organized %d existing registered cabinets; no art or mechanisms changed.",n))
    return n
end
function A.install()
    assert(RunService:IsStudio() and not RunService:IsRunning(),"Use Studio Edit mode")
    local room,why=A.room()
    if not room then warn("[WCE Arcade] No placement: "..tostring(why)..". No art changed.") return 0,0 end
    local root=workspace:FindFirstChild(ROOT)
    local plans={}
    if root then
        local detected=A.claws(root)
        if #detected>12 then
            warn("[WCE Arcade] More than 12 claw cabinets found; leaving the whole claw group unchanged.")
        else
            for _,art in ipairs(detected) do table.insert(plans,{Art=art,Kind="Claw"}) end
        end
        if #plans==0 then warn("[WCE Arcade] No separate named claw cabinets detected in "..root:GetFullName()) reportTree(root) end
    else warn("[WCE Arcade] Missing Workspace[\""..ROOT.."\"]") end
    -- Do not automatically adopt/disable a working vending asset. The
    -- actual original code needs a dedicated, reviewed native-button adapter.
    -- Already installed vending cabinets remain exactly as saved.
    if #A.venders()>0 then
        warn("[WCE Arcade] Original vending machine kept unchanged pending native-script integration.")
    end
    if #plans==0 then warn("[WCE Arcade] No existing recognizable machines. Nothing changed.") return 0,0 end
    pcall(History.SetWaypoint,History,"Before WCE lobby arcade setup")
    local reserved=A.doorReservations(room)
    local spots=savedSpots()
    -- Existing editor spots, including old manually authored sites, reserve
    -- their footprint. Do not delete or relocate them.
    local counts={Vending=0,Claw=0}
    local knownSpots=spots:GetChildren()
    local relocated=U.sceneFolder("MachineSpots")
    if relocated and relocated~=spots then
        for _,m in ipairs(relocated:GetChildren()) do table.insert(knownSpots,m) end
    end
    for _,m in ipairs(knownSpots) do
        local mount=U.part(m,"Mount")
        if mount then
            local size=m:GetAttribute("WCE_CabinetSize")
            table.insert(reserved,P.reserve(mount.CFrame,typeof(size)=="Vector3" and size or V(6,8,5)))
            if m:GetAttribute("WCE_LobbyMachineSpot")==true then
                local k=m:GetAttribute("MachineType")
                if counts[k]~=nil then counts[k]+=1 end
            end
        end
    end
    local templates={}
    local done=0
    local clawPlans,clawReady=0,0
    for _,plan in ipairs(plans) do
        local art,kind=plan.Art,plan.Kind
        if kind=="Claw" then clawPlans+=1 end
        local at,size=frontFrame(art,kind)
        if at and size and independent(art) then
            -- Dry-run the exact imported artwork in a detached clone. No
            -- user model or legacy scripts are edited on an ambiguous rig.
            local probe=art:Clone()
            local ok,err=false,"not Archivable"
            if probe then
                ok,err=pcall(function() prepare(probe,kind,at,size) end)
                probe:Destroy()
            end
            if ok then
                local target=P.validate(room,at,size,reserved,{art}) and at or P.find(room,size,reserved,{art},at.Position)
                if target then
                    plan.At,plan.Size,plan.Target=at,size,target
                    if kind=="Claw" then clawReady+=1 end
                    table.insert(reserved,P.reserve(target,size))
                else warn("[WCE Arcade] No safe wall bay for "..art:GetFullName().."; left unchanged.") end
            else
                warn("[WCE Arcade] Cannot configure "..art:GetFullName()..": "..tostring(err))
                if kind=="Claw" then reportTree(art) end
            end
        else warn("[WCE Arcade] Unverified cabinet dimensions or connection to other geometry: "..art:GetFullName()) end
    end
    -- Group-level legacy code can still operate on all cabinets. Only disable
    -- these scripts after EVERY detected claw cabinet can be converted.
    local sharedLegacy={}
    if root then
        for _,o in ipairs(root:GetDescendants()) do
            if o:IsA("BaseScript") or o:IsA("ProximityPrompt") or o:IsA("ClickDetector") then
                local inside=false
                for _,p in ipairs(plans) do if p.Kind=="Claw" and o:IsDescendantOf(p.Art) then inside=true break end end
                if not inside then table.insert(sharedLegacy,o) end
            end
        end
    end
    -- Bound the work; never partially convert a very large shared pack.
    local groupSafe=clawPlans<=12 and (#sharedLegacy==0 or clawPlans>0 and clawPlans==clawReady)
    if not groupSafe then warn("[WCE Arcade] Shared legacy claw controls retained because at least one cabinet could not be verified. No claw cabinet edited.") end
    local backups=folder(folder(SS,"WCEAssets"),"ArcadeOriginals")
    -- If all the preflight checks passed, stop group controls before enabling
    -- the first WCE cabinet. Even an unexpected edit failure cannot leave
    -- two competing payment/movement handlers on a converted cabinet.
    if root and groupSafe and clawPlans>0 then
        for _,o in ipairs(sharedLegacy) do disableLocal(o) end
    end
    local convertedClaws=0
    for _,plan in ipairs(plans) do
        local art,kind=plan.Art,plan.Kind
        if plan.Target and (kind~="Claw" or groupSafe) then
            local already=art:GetAttribute("WCE_LobbyArcadeKind")==kind
            local ok,err=pcall(function()
                if not already then
                    local copy=art:Clone()
                    assert(copy,"Unable to back up cabinet")
                    copy.Name=art.Name.." (original "..tostring(#backups:GetChildren()+1)..")"
                    for _,o in ipairs(copy:GetDescendants()) do
                        if o:IsA("BaseScript") then
                            o:SetAttribute("WCE_OriginalEnabled",o.Enabled)
                            o.Enabled=false
                        end
                    end
                    copy.Parent=backups
                end
                prepare(art,kind,plan.At,plan.Size)
                S.adoptModel(art,kind,true,{FloorFrame=plan.At,Size=plan.Size,KeepParent=true,SaveTemplate=false,Quiet=true,PreservePreset=true})
                art:PivotTo(plan.Target)
                art:SetAttribute("WCE_LobbyArcadeKind",kind)
                art:SetAttribute("WCE_KeepPublicLook",true)
                art:SetAttribute("WCE_CabinetSize",plan.Size)
                art:SetAttribute("WCE_ArcadeFloorPivot",true)
                if not templates[kind] then
                    local template=S.saveTemplate(art,kind)
                    template:SetAttribute("WCE_AutoArcadeTemplate",true)
                    templates[kind]={Art=art,Size=plan.Size}
                end
                done+=1
                if kind=="Claw" then convertedClaws+=1 end
                local rig=M.inspect(art,kind)
                local extra=kind=="Claw" and (" | articulated jaws: "..tostring(rig and #rig.Jaws or 0)) or ""
                print("[WCE Arcade] READY "..art:GetFullName().." | "..kind.." | "..tostring(plan.Target.Position)..extra)
                if kind=="Claw" and rig and #rig.Jaws==0 then
                    warn("[WCE Arcade] Original claw has no identified independent jaws; head can move/carry prizes but jaw articulation requires the actual separate components.")
                end
            end)
            if not ok then warn("[WCE Arcade] Adoption stopped: "..tostring(err)..". Original backup retained (Studio Undo available).") end
        end
    end
    if groupSafe and #sharedLegacy>0 and convertedClaws~=clawPlans then
        warn("[WCE Arcade] Shared controls were disabled, but some cabinets need review. Undo the setup if necessary.")
    end
    local made=0
    for _,kind in ipairs({"Vending","Claw"}) do
        local t=templates[kind]
        if t then
            while counts[kind]<2 do
                local target=P.find(room,t.Size,reserved,nil,t.Art:GetPivot().Position)
                if not target then warn("[WCE Arcade] No more safe wall bays for "..kind.." purchase spots.") break end
                counts[kind]+=1
                A.addSpot(spots,kind,target,t.Size,counts[kind],room)
                table.insert(reserved,P.reserve(target,t.Size))
                made+=1
            end
        end
    end
    pcall(History.SetWaypoint,History,"WCE lobby arcade setup")
    print(string.format("[WCE Arcade] Finished: %d original cabinets registered; %d new reserved installation spots. Save the place.",done,made))
    return done,made
end
return A
