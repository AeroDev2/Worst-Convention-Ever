-- Size-independent physical single-car elevators | v0.10.0
local Players=game:GetService("Players")
local HttpService=game:GetService("HttpService")
local U=require(script.Parent.Util)
local Q=require(script.Parent.ElevatorQueue)
local Rules=require(script.Parent.RagdollRules)
local E={}
E.__index=E
local function part(p,name)
    return U.part(p,name)
end
local function bounded(n,lo,hi,fallback)
    return type(n)=="number" and n==n and n>=lo and n<=hi and n or fallback
end
local function groupParts(obj)
    local result={}
    if obj:IsA("BasePart") then table.insert(result,obj) end
    for _,p in ipairs(obj:GetDescendants()) do if p:IsA("BasePart") then table.insert(result,p) end end
    return result
end
local function marker(p)
    p.Anchored=true p.Transparency=1 p.CanCollide=false p.CanTouch=false p.CanQuery=false
end
local function doorList(folder,car)
    assert(folder and folder:IsA("Folder"),"Missing Doors folder")
    local leaves={}
    for _,leaf in ipairs(folder:GetChildren()) do
        assert(leaf:IsA("Model") or leaf:IsA("BasePart"),"Door leaves must be Models or BaseParts")
        local parts=groupParts(leaf)
        assert(#parts>0,"Empty door leaf "..leaf.Name)
        local root=leaf:IsA("BasePart") and leaf or part(leaf,"Root")
        assert(root,"Compound door leaf needs its own Root")
        local offset=leaf:GetAttribute("OpenOffset")
        assert(typeof(offset)=="Vector3" and offset.Magnitude>=0.1 and offset.Magnitude<=100 and math.abs(root.CFrame:VectorToWorldSpace(offset).Y)<=0.01,
            "Door leaf needs horizontal OpenOffset (Vector3): "..leaf.Name)
        local canBlock=false
        for _,p in ipairs(parts) do
            assert(p.Anchored,"Author all elevator parts anchored: "..p.Name)
            if p.CanCollide then canBlock=true end
        end
        assert(canBlock,"Door leaf must have at least one collidable part: "..leaf.Name)
        table.insert(leaves,{Object=leaf,Root=root,Parts=parts,Offset=offset,WorldOffset=root.CFrame:VectorToWorldSpace(offset),Closed=leaf:GetPivot(),Car=car})
    end
    assert(#leaves>=1 and #leaves<=8,"Provide 1-8 door leaves")
    return leaves
end
local function noExistingMechanics(obj)
    for _,x in ipairs(obj:GetDescendants()) do
        if x:IsA("JointInstance") or x:IsA("Constraint") or x:IsA("WeldConstraint") or x:IsA("LuaSourceContainer") then
            error("Remove old mechanics/scripts from elevator artwork: "..x:GetFullName())
        end
    end
end
local function weld(p0,p1)
    local w=Instance.new("WeldConstraint")
    w.Name="WCE_ElevatorWeld" w.Part0=p0 w.Part1=p1 w.Parent=p0
    return w
end
function E.new(ctx)
    local self=setmetatable({ctx=ctx,cfg=ctx.config.Elevator,cars={},sessions={}},E)
    if not self.cfg.Enabled then return self end
    for _,model in ipairs(U.children(ctx.map.Elevators)) do
        if #self.cars>=self.cfg.MaxCars then U.warn("Elevator cap reached; remaining shafts ignored.") break end
        local ok,err=pcall(function()
            local car=self:validate(model)
            self:build(car)
            table.insert(self.cars,car)
        end)
        if not ok then U.warn("Elevator "..model.Name.." not enabled: "..tostring(err)) end
    end
    for _,car in ipairs(ctx.simplePlatforms or {}) do
        if #self.cars>=self.cfg.MaxCars then break end
        local ok,err=pcall(function() self:buildPlatform(car) end)
        if ok then table.insert(self.cars,car)
        else
            if car.Root.Parent then car.Root.Anchored=true end
            U.warn("Named ElevatorFloor not enabled: "..tostring(err))
        end
    end
    task.spawn(function()
        local previous=os.clock()
        while true do
            task.wait(self.cfg.TickSeconds)
            local t=os.clock()
            local dt=math.min(0.25,t-previous) previous=t
            for _,car in ipairs(self.cars) do
                if car.State~="Fault" then
                    local ok,err=pcall(function() self:step(car,t,dt) end)
                    if not ok then self:fault(car,"Update failure: "..tostring(err)) end
                end
            end
            for p,s in pairs(self.sessions) do
                if p.Parent~=Players or t>s.Expires or p.Character~=s.Character then self.sessions[p]=nil end
            end
        end
    end)
    return self
end
function E:validate(model)
    assert(model:IsA("Model"),"Shaft must be a Model")
    local cabin=model:FindFirstChild("Cabin")
    local floors=model:FindFirstChild("Floors")
    assert(cabin and cabin:IsA("Model") and floors and floors:IsA("Folder"),"Need Cabin model and Floors folder")
    local root,control,bounds=part(cabin,"Root"),part(cabin,"Control"),part(cabin,"Bounds")
    assert(root and control and bounds,"Cabin needs Root, Control, Bounds")
    assert(root.CFrame.UpVector:Dot(Vector3.yAxis)>0.999,"Cabin Root must be upright")
    assert(root.Anchored and control.Anchored and bounds.Anchored,"Author Cabin anchored")
    assert(U.inside(bounds,control.Position),"Control must be inside cabin Bounds")
    noExistingMechanics(cabin)
    local car={Model=model,Cabin=cabin,Root=root,Control=control,Bounds=bounds,ById={},Floors={},Queue=Q.new(),
        State="Closed",Alpha=0,Speed=bounded(model:GetAttribute("Speed"),2,28,self.cfg.Speed),Origin=root.CFrame}
    car.Doors=doorList(cabin:FindFirstChild("Doors"),car)
    local all=groupParts(cabin)
    assert(#all<=self.cfg.MaxCabinParts,"Cabin part cap exceeded")
    local leafSet={}
    for _,leaf in ipairs(car.Doors) do for _,p in ipairs(leaf.Parts) do leafSet[p]=true end end
    for _,p in ipairs(all) do
        assert(p.Anchored,"Author every Cabin part anchored: "..p.Name)
        local connected=p:GetConnectedParts(false)
        for _,other in ipairs(connected) do
            assert(other:IsDescendantOf(cabin),"Cabin artwork already welded to shaft or external object")
        end
    end
    car.Parts=all car.LeafSet=leafSet
    local collidable=false
    for _,p in ipairs(all) do if p~=root and p~=control and p~=bounds and not leafSet[p] and p.CanCollide then collidable=true end end
    assert(collidable,"Cabin needs actual collidable floor/walls")
    for _,f in ipairs(floors:GetChildren()) do
        assert(f:IsA("Model") or f:IsA("Folder"),"Floor entry must be a Model or Folder")
        assert(U.str(f.Name) and not car.ById[f.Name],"Floor names must be unique and <=80 bytes")
        local stop,call,doorway,rescue=part(f,"Stop"),part(f,"Call"),part(f,"Doorway"),part(f,"Rescue")
        assert(stop and call and doorway and rescue,"Floor "..f.Name.." needs Stop, Call, Doorway, Rescue")
        assert(stop.Anchored and call.Anchored and doorway.Anchored and rescue.Anchored,"Floor markers must be anchored")
        assert(math.abs(stop.Position.X-root.Position.X)<=0.1 and math.abs(stop.Position.Z-root.Position.Z)<=0.1,
            "Floor Stop must be vertically aligned with Cabin.Root: "..f.Name)
        assert(stop.CFrame.UpVector:Dot(root.CFrame.UpVector)>0.999 and stop.CFrame.LookVector:Dot(root.CFrame.LookVector)>0.999,
            "Floor Stop rotation must match Cabin.Root")
        assert((rescue.Position-call.Position).Magnitude<=25,"Rescue must be near the public call station")
        assert(not U.inside(doorway,rescue.Position),"Rescue must be clear of doorway")
        local delta=stop.Position.Y-root.Position.Y
        assert(math.abs(delta)<=self.cfg.MaxTravel,"Elevator travel exceeds max")
        local doors=f:FindFirstChild("Doors") noExistingMechanics(doors or f)
        local floor={Id=f.Name,Label=tostring(f:GetAttribute("DisplayName") or f.Name):sub(1,80),
            Stop=stop,Call=call,Doorway=doorway,Rescue=rescue,Target=delta,Doors=doorList(doors,nil)}
        car.ById[f.Name]=floor table.insert(car.Floors,floor)
    end
    assert(#car.Floors>=2 and #car.Floors<=self.cfg.MaxFloors,"Need 2-"..self.cfg.MaxFloors.." landings")
    table.sort(car.Floors,function(a,b) return a.Target<b.Target end)
    for i,f in ipairs(car.Floors) do
        if i>1 then assert(f.Target-car.Floors[i-1].Target>=4,"Landing stops must be separated by at least 4 studs") end
        if math.abs(f.Target)<=0.1 then car.Current=f end
    end
    assert(car.Current,"Place Cabin.Root precisely at an authored Stop before play")
    return car
end
function E:build(car)
    local root=car.Root
    -- All geometry was validated before any anchoring/welding changes.
    marker(root) marker(car.Control) marker(car.Bounds)
    root.RootPriority=127 root.Massless=false
    for _,p in ipairs(car.Parts) do
        if p~=root and not car.LeafSet[p] then weld(root,p) end
    end
    for _,leaf in ipairs(car.Doors) do
        for _,p in ipairs(leaf.Parts) do if p~=leaf.Root then weld(leaf.Root,p) end end
        local w=Instance.new("Weld")
        w.Name="WCE_ElevatorDoorSlide" w.Part0=root w.Part1=leaf.Root
        w.C0=root.CFrame:ToObjectSpace(leaf.Root.CFrame) w.C1=CFrame.identity
        w.Parent=root leaf.Weld=w leaf.Closed=w.C0
    end
    self:guide(car)
    for _,p in ipairs(car.Parts) do if p~=root then p.Anchored=false end end
    -- Root remains anchored while parked; when travelling, the servo and
    -- physical cabin floor carry all occupants without welding them.
    for _,f in ipairs(car.Floors) do
        marker(f.Stop) marker(f.Call) marker(f.Doorway) marker(f.Rescue)
        U.prompt(f.Call,"Call elevator",car.Model.Name.." • "..f.Label,function(p)
            if not self.ctx.profiles:get(p) then return end
            self:request(car,f,p)
        end,self.ctx.config.InteractionDistance)
    end
    car.ControlPrompt=U.prompt(car.Control,"Choose floor",car.Model.Name,function(p)
        if self.ctx.profiles:get(p) and self:inside(car,p) then
            local s={Car=car,Character=p.Character,Expires=os.clock()+self.cfg.SessionSeconds,Token=HttpService:GenerateGUID(false)}
            self.sessions[p]=s self:show(p,s,true)
        end
    end,self.ctx.config.InteractionDistance)
    local emergency=U.prompt(car.Control,"Emergency exit",car.Model.Name,function(p) self:rescue(car,p) end,self.ctx.config.InteractionDistance)
    emergency.Enabled=false car.Emergency=emergency
    -- Optional real physical destination buttons.
    local buttons=car.Cabin:FindFirstChild("Buttons")
    if buttons then
        for _,b in ipairs(buttons:GetChildren()) do
            local f=car.ById[b:GetAttribute("FloorId")]
            if b:IsA("BasePart") and f then
                U.prompt(b,"Go to "..f.Label,car.Model.Name,function(p)
                    if self.ctx.profiles:get(p) and self:inside(car,p) then self:request(car,f,p) end
                end,self.ctx.config.InteractionDistance)
            else U.warn("Invalid elevator button "..b.Name) end
        end
    end
    self:status(car)
end
function E:guide(car)
    local root=car.Root
    -- Guide origin and local X axis point vertically. The prismatic joint
    -- constrains a real moving assembly, not a teleporting character platform.
    local guide=Instance.new("Part")
    guide.Name="WCE_ElevatorGuide" guide.Size=Vector3.new(0.2,0.2,0.2)
    guide.CFrame=CFrame.fromMatrix(root.Position,Vector3.yAxis,Vector3.xAxis)
    marker(guide) guide.Parent=car.Site or car.Model
    local a0=Instance.new("Attachment") a0.Name="WCE_GuideAttachment" a0.Parent=guide
    local a1=Instance.new("Attachment")
    a1.Name="WCE_CabinAttachment" a1.CFrame=root.CFrame:ToObjectSpace(guide.CFrame) a1.Parent=root
    local joint=Instance.new("PrismaticConstraint")
    joint.Name="WCE_ElevatorServo" joint.Attachment0=a0 joint.Attachment1=a1
    joint.ActuatorType=Enum.ActuatorType.Servo joint.Speed=car.Speed joint.LinearResponsiveness=18
    joint.LowerLimit=car.Floors[1].Target-0.2 joint.UpperLimit=car.Floors[#car.Floors].Target+0.2
    joint.LimitsEnabled=true joint.Restitution=0 joint.TargetPosition=0
    joint.ServoMaxForce=1e8 joint.Parent=guide
    car.Guide=guide car.Joint=joint
end
function E:buildPlatform(car)
    local root=car.Root
    assert(root:IsDescendantOf(workspace) and root.Anchored and root.CanCollide,"Platform removed or not stationary")
    car.Speed=bounded(root:GetAttribute("Speed"),2,28,self.cfg.Speed)
    car.Queue=Q.new() car.ById={} car.Doors={} car.State="Closed" car.Alpha=0
    car.Current=car.Floors[1] car.Cabin=root
    car.Label="Convention elevator"
    root.RootPriority=127 root.Massless=false
    for _,p in ipairs({car.Control,car.Bounds}) do
        assert(p.Anchored and not p.CanCollide,"Platform controls must be anchored and noncolliding")
        p.Massless=true
        weld(root,p)
    end
    self:guide(car)
    car.Control.Anchored=false car.Bounds.Anchored=false
    for _,f in ipairs(car.Floors) do
        car.ById[f.Id]=f
        for _,point in ipairs(f.Calls) do
            if point.Rescue and point.Rescue:IsA("BasePart") then marker(point.Rescue) end
            U.prompt(point.Call,"Call elevator",f.Label,function(p)
                if self.ctx.profiles:get(p) then self:request(car,f,p) end
            end,self.ctx.config.InteractionDistance)
        end
    end
    car.ControlPrompt=U.prompt(car.Control,"Choose floor",car.Label,function(p)
        if self.ctx.profiles:get(p) and self:inside(car,p) then
            local s={Car=car,Character=p.Character,Expires=os.clock()+self.cfg.SessionSeconds,Token=HttpService:GenerateGUID(false)}
            self.sessions[p]=s self:show(p,s,true)
        end
    end,self.ctx.config.InteractionDistance)
    car.Emergency=U.prompt(car.Control,"Emergency exit",car.Label,function(p) self:rescue(car,p) end,self.ctx.config.InteractionDistance)
    car.Emergency.Enabled=false
    self:status(car)
    print("[WCE Elevator] READY "..root:GetFullName().." | "..#car.Floors.." floors | "..#car.Floors[1].Calls.." ground-floor call buttons")
end
function E:inside(car,p)
    local root=U.root(p)
    return root and U.inside(car.Bounds,root.Position)
end
function E:status(car)
    car.Model:SetAttribute("WCE_ElevatorState",car.State)
    car.Model:SetAttribute("WCE_ElevatorFloor",car.Current and car.Current.Id or "")
    car.Model:SetAttribute("WCE_ElevatorTarget",car.Target and car.Target.Id or "")
    car.Model:SetAttribute("WCE_ElevatorRequests",#car.Queue.Order)
    for p,s in pairs(self.sessions) do
        if s.Car==car then
            if p.Parent==Players and p.Character==s.Character and os.clock()<=s.Expires and self:inside(car,p) then self:show(p,s,false)
            else self.sessions[p]=nil end
        end
    end
end
function E:show(p,s,opening)
    local car=s.Car
    local floors={}
    for _,f in ipairs(car.Floors) do table.insert(floors,{Id=f.Id,Label=f.Label,Queued=car.Queue.Set[f.Id]==true or car.Target==f}) end
    self.ctx:send(p,opening and "Panel" or "ElevatorUpdate",{Kind="Elevator",Name=car.Label or car.Model.Name,Token=s.Token,
        Floors=floors,State=car.State,Current=car.Current and car.Current.Label or nil,Target=car.Target and car.Target.Label or nil})
end
function E:act(p,token,id)
    local s=self.sessions[p]
    if not U.str(token) or not U.str(id) or not s or s.Token~=token or p.Character~=s.Character or os.clock()>s.Expires
        or not self:inside(s.Car,p) or U.isDown(p.Character)
        or (not s.Car.Simple and not U.canInteract(p,s.Car.Control,self.ctx.config.InteractionDistance+2)) then
        self.ctx:notice(p,"Use the elevator control panel inside the cabin.") return
    end
    local f=s.Car.ById[id]
    if f then self:request(s.Car,f,p) end
end
function E:request(car,f,p)
    if car.State=="Fault" then self.ctx:notice(p,"Elevator out of order. Emergency exit is available inside.") return end
    if car.Current==f and car.State~="Moving" then
        if car.Simple then self:status(car) return end
        car.HoldUntil=os.clock()+self.cfg.DwellSeconds
        if car.State=="Closed" or car.State=="Closing" then car.State="Opening" end
        self:status(car) return
    end
    if Q.add(car.Queue,f.Id,car.Target and car.Target.Id,self.cfg.MaxFloors) then
        self.ctx:notice(p,"Elevator requested: "..f.Label) self:status(car)
    end
end
function E:blocking(car)
    if car.Simple or not car.Current then return false end
    local d=car.Current.Doorway
    local params=OverlapParams.new()
    params.FilterType=Enum.RaycastFilterType.Exclude params.FilterDescendantsInstances={car.Cabin,car.Current.Call,car.Current.Stop,d}
    -- Do not cap results: a dense costume/accessory must not hide a real body.
    for _,p in ipairs(workspace:GetPartBoundsInBox(d.CFrame,d.Size,params)) do
        local m=p.Parent
        if Rules.BodyNames[p.Name] and m and m:IsA("Model") and not m:GetAttribute("WCE_VisualActor") and (m:FindFirstChildOfClass("Humanoid") or m:GetAttribute("WCE_Corpse")) then return true end
    end
    return false
end
function E:doors(car,alpha)
    car.Alpha=alpha
    -- Smooth easing from closed to open. Cabin leaf weld is relative to root.
    local eased=alpha*alpha*(3-2*alpha)
    for _,leaf in ipairs(car.Doors) do leaf.Weld.C0=leaf.Closed*CFrame.new(leaf.Offset*eased) end
    if car.Current then
        for _,leaf in ipairs(car.Current.Doors) do leaf.Object:PivotTo(CFrame.new(leaf.WorldOffset*eased)*leaf.Closed) end
    end
end
function E:depart(car,t)
    local id=Q.pop(car.Queue)
    if not id then return end
    if car.Simple then
        -- Check after the engine had time to rebuild the assembly. Never
        -- unanchor/drive a floor that is still rigidly linked to the building.
        local outside=car.VerifyIsolation(car.Root)
        if outside then self:fault(car,"Platform still connected to "..outside:GetFullName()) return end
    end
    local f=car.ById[id]
    if car.Current==f then car.State=car.Simple and "Closed" or "Opening" self:status(car) return end
    assert(car.Alpha==0 and car.Current,"Interlock: cannot depart with open doors")
    car.Target=f car.Current=nil car.State="Moving" car.StableAt=nil
    local root=car.Root
    car.Joint.TargetPosition=f.Target
    root.Anchored=false
    root.AssemblyLinearVelocity=Vector3.zero root.AssemblyAngularVelocity=Vector3.zero
    local mass=root.AssemblyMass
    car.Joint.ServoMaxForce=math.clamp((mass+self.cfg.LoadMassAllowance)*workspace.Gravity*5,1e5,1e9)
    pcall(function() root:SetNetworkOwner(nil) end)
    car.Deadline=t+Q.timeout(f.Stop.Position.Y-root.Position.Y,car.Speed,self.cfg)
    self:status(car)
end
function E:fault(car,reason)
    if car.State=="Fault" then return end
    car.State="Fault" Q.clear(car.Queue)
    if car.Root.Parent then
        car.Root.AssemblyLinearVelocity=Vector3.zero car.Root.AssemblyAngularVelocity=Vector3.zero car.Root.Anchored=true
    end
    if car.ControlPrompt and car.ControlPrompt.Parent then car.ControlPrompt.Enabled=false end
    if car.Emergency and car.Emergency.Parent then car.Emergency.Enabled=true end
    U.warn("Elevator "..car.Model.Name.." out of order: "..reason)
    pcall(function() self:status(car) end)
end
function E:step(car,t,dt)
    if not car.Root:IsDescendantOf(workspace) or not car.Joint.Parent then self:fault(car,"Cabin or guide removed") return end
    local state=car.State
    if state~="Moving" then
        local f=car.Current
        local root=car.Root
        if not f or not f.Stop:IsDescendantOf(workspace) or not root.Anchored
            or (f.Stop.Position-root.Position).Magnitude>0.25 or root.CFrame.UpVector:Dot(f.Stop.CFrame.UpVector)<0.995
            or root.CFrame.LookVector:Dot(f.Stop.CFrame.LookVector)<0.995 then
            self:fault(car,"Parked cabin no longer level; inspect authored stops") return
        end
    end
    if state=="Moving" then
        local f=car.Target local root=car.Root
        if not f or not f.Stop:IsDescendantOf(workspace) or t>car.Deadline then self:fault(car,"Travel timeout or missing landing") return end
        local delta=f.Stop.Position-root.Position
        if math.abs(delta.X)>0.5 or math.abs(delta.Z)>0.5 or root.CFrame.UpVector:Dot(Vector3.yAxis)<0.995
            or root.CFrame.LookVector:Dot(car.Origin.LookVector)<0.995 then self:fault(car,"Cabin misalignment; inspect guide/shaft") return end
        if Q.aligned(delta.Y,root.AssemblyLinearVelocity.Y,self.cfg) then
            car.StableAt=car.StableAt or t
            if t-car.StableAt>=self.cfg.LevelSettleSeconds then
                root.Anchored=true root.AssemblyLinearVelocity=Vector3.zero root.AssemblyAngularVelocity=Vector3.zero
                -- Only a small level correction after physics has settled.
                root.CFrame=f.Stop.CFrame
                car.Current=f car.Target=nil car.State=car.Simple and "Open" or "Opening" car.StableAt=nil
                if car.Simple then car.HoldUntil=t+2 end
                self:status(car)
            end
        else car.StableAt=nil end
    elseif state=="Opening" then
        assert(car.Current and car.Root.Anchored,"Interlock: no level landing")
        self:doors(car,Q.doorAlpha(car.Alpha,true,dt,self.cfg.DoorSeconds))
        if car.Alpha>=1 then car.State="Open" car.HoldUntil=t+self.cfg.DwellSeconds self:status(car) end
    elseif state=="Open" then
        if self:blocking(car) then car.HoldUntil=t+self.cfg.DwellSeconds
        elseif t>=car.HoldUntil then car.State=car.Simple and "Closed" or "Closing" self:status(car) end
    elseif state=="Closing" then
        if self:blocking(car) then car.State="Opening" self:status(car) return end
        self:doors(car,Q.doorAlpha(car.Alpha,false,dt,self.cfg.DoorSeconds))
        if car.Alpha<=0 then car.State="Closed" self:status(car) end
    elseif state=="Closed" then
        self:depart(car,t)
    end
end
function E:rescue(car,p)
    if car.State~="Fault" or not self:inside(car,p) or not self.ctx.profiles:get(p) then return end
    local root=U.root(p)
    if not root then return end
    local best,distance
    for _,f in ipairs(car.Floors) do
        local land=f.Rescue
        local safe=land and land:IsDescendantOf(workspace) and not (self.ctx.hotel:anyRoomAt(land.Position))
        if safe and self.ctx.staffAccess then
            for _,area in ipairs(self.ctx.staffAccess.areas) do if U.inside(area.Bounds,land.Position) then safe=false break end end
        end
        if safe then
            local dist=(land.Position-root.Position).Magnitude
            if not distance or dist<distance then best=land distance=dist end
        end
    end
    if not best then self.ctx:notice(p,"Emergency exit marker unavailable.") return end
    root.AssemblyLinearVelocity=Vector3.zero root.AssemblyAngularVelocity=Vector3.zero
    p.Character:PivotTo(best.CFrame*root.CFrame:ToObjectSpace(p.Character:GetPivot()))
    if self.ctx.ragdolls then self.ctx.ragdolls:resetFall(p.Character) end
    self.ctx:notice(p,"Emergency exit used. Elevator needs maintenance.")
end
function E:remove(p) self.sessions[p]=nil end
return E
