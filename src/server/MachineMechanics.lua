-- WCE mechanical arcade: bounded server-driven carriage and gravity delivery.
local RS=game:GetService("ReplicatedStorage")
local Debris=game:GetService("Debris")
local Exact=require(script.Parent.ExactAssets)
local M={}
local function part(parent,name)
    local x=parent:FindFirstChild(name)
    return x and x:IsA("BasePart") and x or nil
end
local function parts(x)
    local out={}
    if x:IsA("BasePart") then table.insert(out,x) end
    for _,o in ipairs(x:GetDescendants()) do if o:IsA("BasePart") then table.insert(out,o) end end
    return out
end
local function bounds(x)
    if x:IsA("Model") then return x:GetBoundingBox() end
    return x.CFrame,x.Size
end
function M.source(item,id)
    if not item or not item.Template then return nil end
    local w=RS:FindFirstChild("WCE")
    local assets=w and w:FindFirstChild("Assets")
    for _,name in ipairs({"StandDisplays","MachineProducts"}) do
        local f=assets and assets:FindFirstChild(name)
        if f then
            for _,key in ipairs({id,item.Template}) do
                local x=f:FindFirstChild(key)
                if Exact.productReady(item,x) then
                    local ps=parts(x)
                    if #ps>0 and #ps<=32 then return x end
                end
            end
        end
    end
end
function M.inspect(art,kind)
    if kind=="Vending" then
        local from=part(art,"Dispense") or part(art,"SpillSource")
        return {From=from,To=part(art,"Delivery")}
    end
    local bay,home,chute=part(art,"ClawBay"),part(art,"ClawHome"),part(art,"PrizeChute")
    local head=art:FindFirstChild("ClawHead")
    if not bay or not home or not chute or not head or not head:IsA("Model") then return nil end
    -- Bay markers are horizontal, with local X/Z defining controls.
    if bay.CFrame.UpVector.Y<.995 or chute.CFrame.UpVector.Y<.995 or bay.Size.X<2 or bay.Size.Z<2
        or bay.Size.X>24 or bay.Size.Z>24 or #parts(head)==0 or #parts(head)>48 then return nil end
    for _,p in ipairs(parts(head)) do
        if not p.Anchored then return nil end
        for _,connected in ipairs(p:GetConnectedParts(true)) do
            if not connected:IsDescendantOf(head) then return nil end
        end
    end
    local rest=home.CFrame
    if rest.Position.Y<bay.Position.Y+1 or rest.Position.Y-chute.Position.Y<1 or (home.Position-chute.Position).Magnitude>24
        or (home.Position-bay.Position).Magnitude>40 or (home.Position-chute.Position-Vector3.new(0,home.Position.Y-chute.Position.Y,0)).Magnitude>.3 then return nil end
    local rig={Bay=bay,Home=home,Chute=chute,Head=head,Rest=rest,Rotation=rest.Rotation,Jaws={},
        Cable=part(art,"ClawCable")}
    if rig.Cable then rig.CableTop=rig.Cable.Position.Y+rig.Cable.Size.Y/2 end
    for _,j in ipairs(head:GetChildren()) do
        if j:IsA("Model") then
            local axis=j:GetAttribute("WCE_JawAxis")
            local sign=j.Name=="JawLeft" and -1 or j.Name=="JawRight" and 1
            if typeof(axis)=="Vector3" and axis.Magnitude>.9 or sign then
                table.insert(rig.Jaws,{Model=j,Offset=head:GetPivot():ToObjectSpace(j:GetPivot()),Sign=sign or 1,
                    Axis=typeof(axis)=="Vector3" and axis.Unit or nil})
            end
        end
    end
    return rig
end
function M.grid(bay)
    return math.clamp(math.floor(bay.Size.X/1.6),1,3),math.clamp(math.floor(bay.Size.Z/1.6),1,3)
end
function M.fit(art,kind,template,rig)
    if not template then return false end
    local _,size=bounds(template)
    if kind=="Claw" then
        if not rig then return false end
        local nx,nz=M.grid(rig.Bay)
        return size.X<=math.min(rig.Bay.Size.X/nx-.12,rig.Chute.Size.X-.08)
            and size.Z<=math.min(rig.Bay.Size.Z/nz-.12,rig.Chute.Size.Z-.08)
            and size.Y<=math.min(2.2,rig.Home.Position.Y-rig.Bay.Position.Y-.5)
    end
    local delivery=part(art,"Delivery")
    local max=art:GetAttribute("MaxProductSize")
    max=typeof(max)=="Vector3" and max or Vector3.new(1.5,2,1.5)
    return size.X<=max.X and size.Y<=max.Y and size.Z<=max.Z
        and (not delivery or (size.X<=delivery.Size.X and size.Z<=delivery.Size.Z))
end
function M.clone(template,parent,center)
    if not template then return nil end
    local x=template:Clone()
    if not x then return nil end
    for _,o in ipairs(x:GetDescendants()) do
        if o:IsA("LuaSourceContainer") or o:IsA("ProximityPrompt") or o:IsA("ClickDetector")
            or o:IsA("JointInstance") or o:IsA("Constraint") or o:IsA("BodyMover") or o:IsA("Sound") then o:Destroy() end
    end
    local ps=parts(x)
    if #ps==0 or #ps>32 then x:Destroy() return nil end
    for _,p in ipairs(ps) do p.Anchored=true p.CanCollide=false p.CanTouch=false p.CanQuery=false end
    local box,size=bounds(x)
    x:PivotTo(center*box:ToObjectSpace(x:GetPivot()))
    x.Parent=parent
    return x,size
end
function M.slots(art,kind,rig)
    local out={}
    if kind=="Claw" and rig then
        local b=rig.Bay
        local nx,nz=M.grid(b)
        for z=1,nz do for x=1,nx do
            local at=b.CFrame*CFrame.new((x-(nx+1)/2)*b.Size.X/nx,b.Size.Y/2,(z-(nz+1)/2)*b.Size.Z/nz)
            local q=rig.Chute.CFrame:PointToObjectSpace(at.Position)
            -- No prize can spawn right over the retrieval hole.
            if math.abs(q.X)>rig.Chute.Size.X/2+.15 or math.abs(q.Z)>rig.Chute.Size.Z/2+.15 then
                table.insert(out,at)
            end
        end end
    elseif kind=="Vending" then
        local f=art:FindFirstChild("DisplaySlots")
        local marks=f and f:GetChildren() or {}
        table.sort(marks,function(a,b) return a.Name<b.Name end)
        for _,v in ipairs(marks) do if v:IsA("BasePart") and #out<8 then table.insert(out,v.CFrame) end end
    end
    return out
end
function M.pose(rig,pos,closed)
    local cf=CFrame.new(pos)*rig.Rotation
    rig.Head:PivotTo(cf)
    if rig.Cable and rig.Cable.Parent then
        local top=rig.CableTop
        local height=math.max(.1,top-pos.Y)
        rig.Cable.Size=Vector3.new(rig.Cable.Size.X,height,rig.Cable.Size.Z)
        rig.Cable.CFrame=CFrame.new(pos.X,top-height/2,pos.Z)
    end
    for _,j in pairs(rig.Jaws) do
        if j.Model.Parent then
            local angle=closed and 0 or math.rad(24)
            local motion=j.Axis and CFrame.fromAxisAngle(j.Axis,angle) or CFrame.Angles(0,0,j.Sign*angle)
            j.Model:PivotTo(cf*j.Offset*motion)
        end
    end
end
function M.reset(rig)
    if rig and rig.Head and rig.Head.Parent then M.pose(rig,rig.Rest.Position,false) end
end
function M.aim(rig,x,z)
    local b=rig.Bay
    local at=b.CFrame:PointToWorldSpace(Vector3.new(x*b.Size.X/2,0,z*b.Size.Z/2))
    return Vector3.new(at.X,rig.Home.Position.Y,at.Z)
end
function M.nudge(x,z,dx,dz,size)
    return math.clamp(x+dx*.44/size.X,-.88,.88),math.clamp(z+dz*.44/size.Z,-.88,.88)
end
function M.crossesChute(prev,p,size)
    if prev.Y<0 or p.Y>0 or prev.Y==p.Y then return false end
    local cross=prev:Lerp(p,math.clamp(prev.Y/(prev.Y-p.Y),0,1))
    return math.abs(cross.X)<=size.X/2 and math.abs(cross.Z)<=size.Z/2
end
function M.nearest(units,pos)
    local best,score
    for _,u in ipairs(units or {}) do
        if u.Art.Parent then
            local d=Vector2.new(u.Center.X-pos.X,u.Center.Z-pos.Z).Magnitude
            -- The jaws must overlap the actual prize, not a hidden timing target.
            local r=math.clamp(math.min(u.Size.X,u.Size.Z)*.42,.18,.65)
            if d<=r and (not score or d<score) then best,score=u,d end
        end
    end
    return best
end
-- Real unanchored, server-owned rigid assembly. VFX only: no free collectible,
-- collision damage, avatar interference, or client-owned prize physics.
function M.falling(template,parent,cf)
    local model=Instance.new("Model") model.Name="WCE_MachineDelivery" model.Parent=parent
    local x,size=M.clone(template,model,cf)
    if not x then model:Destroy() return nil end
    local root=Instance.new("Part") root.Name="DeliveryBody" root.Size=size
    root.Transparency=1 root.CanCollide=false root.CanTouch=false root.CanQuery=false
    root.CFrame=cf root.Anchored=true root.Parent=model
    for _,p in ipairs(parts(x)) do
        local w=Instance.new("WeldConstraint") w.Part0=root w.Part1=p w.Parent=root
        p.Anchored=false p.Massless=true
    end
    root.Anchored=false
    pcall(root.SetNetworkOwner,root,nil)
    Debris:AddItem(model,4)
    return model,root
end
function M.dispense(m,template)
    if not m.Rig or not m.Rig.From or not template or m.Delivery then return end
    local cf=m.Rig.From.CFrame
    local model,root=M.falling(template,m.Art,cf)
    if not model then return end
    m.Delivery=model
    task.spawn(function()
        local target=m.Rig.To
        local stopY=target and target.Position.Y or cf.Position.Y-1.2
        local _,size=bounds(template)
        local untilTime=os.clock()+1.2
        while root.Parent and os.clock()<untilTime do
            if root.Position.Y<=stopY+size.Y/2 then
                root.Anchored=true
                root.CFrame=CFrame.new(root.Position.X,stopY+size.Y/2,root.Position.Z)*cf.Rotation
                break
            end
            task.wait(.03)
        end
        task.wait(.65)
        model:Destroy()
        if m.Delivery==model then m.Delivery=nil end
    end)
end
local function glide(a,to,seconds,closed,alive,held,offset)
    local rig=a.Machine.Rig
    local from=rig.Head:GetPivot().Position
    local start=os.clock()
    repeat
        if not alive() then return false end
        local t=math.clamp((os.clock()-start)/seconds,0,1)
        local pos=from:Lerp(to,t*t*(3-2*t))
        M.pose(rig,pos,closed)
        if held then held:PivotTo(CFrame.new(pos)*rig.Rotation*offset) end
        if t>=1 then return true end
        task.wait(.035)
    until false
end
function M.run(a,alive,choose,finish)
    local m,rig=a.Machine,a.Machine.Rig
    while alive() and a.Phase=="Aim" do
        local target=M.aim(rig,a.X,a.Z)
        local pos=rig.Head:GetPivot().Position:Lerp(target,.42)
        M.pose(rig,pos,false)
        task.wait(.035)
    end
    if not alive() or a.Phase~="Grab" then return end
    -- Finish the last nudge visibly, then lock the actual carriage position.
    if not glide(a,M.aim(rig,a.X,a.Z),.18,false,alive) then return end
    local pos=rig.Head:GetPivot().Position
    local u=choose(M.nearest(m.DisplayUnits,pos))
    local bottom=Vector3.new(pos.X,u and (u.Center.Y+u.Size.Y*.35) or rig.Bay.Position.Y+.45,pos.Z)
    if not glide(a,bottom,.6,false,alive) then return end
    M.pose(rig,bottom,true)
    task.wait(.2)
    if not alive() then return end
    local held,offset
    if u and u.Art.Parent then
        held=u.Art
        offset=rig.Head:GetPivot():ToObjectSpace(held:GetPivot())
    end
    if not glide(a,Vector3.new(pos.X,rig.Home.Position.Y,pos.Z),.65,true,alive,held,offset)
        or not glide(a,rig.Rest.Position,.8,true,alive,held,offset) then return end
    M.pose(rig,rig.Rest.Position,false)
    if not held or not alive() then if alive() then finish(nil) end return end
    local box=bounds(held)
    local model,root=M.falling(held,m.Art,box)
    if not model then finish(nil) return end
    a.Delivery=model held:Destroy()
    local chute=rig.Chute
    local prev=chute.CFrame:PointToObjectSpace(root.Position)
    local finishAt=os.clock()+2
    while alive() and root.Parent and os.clock()<finishAt do
        local p=chute.CFrame:PointToObjectSpace(root.Position)
        if M.crossesChute(prev,p,chute.Size) then
            root.Anchored=true
            -- The prize has crossed the chute sensor; leave it visible briefly
            -- in the retrieval area before handing it into inventory.
            root.CFrame=CFrame.new(chute.Position.X,chute.Position.Y-.1,chute.Position.Z)*root.CFrame.Rotation
            task.wait(.35)
            if alive() then finish(u) end
            return
        end
        prev=p task.wait(.025)
    end
    if alive() then finish(nil) end
end
return M
