-- Accessory-safe reversible character physics | v0.10.0
local Players=game:GetService("Players")
local Debris=game:GetService("Debris")
local RunService=game:GetService("RunService")
local Rules=require(script.Parent.RagdollRules)
local U=require(script.Parent.Util)
local R={}
R.__index=R
local function childrenBody(model)
    local list,byName={},{}
    for _,x in ipairs(model:GetChildren()) do
        -- DIRECT standard body parts ONLY. A hat Handle (even called Head)
        -- or any part below an Accessory/Tool can never enter this set.
        if x:IsA("BasePart") and Rules.BodyNames[x.Name] and not byName[x.Name] then
            byName[x.Name]=x table.insert(list,x)
        end
    end
    return list,byName
end
local function attachmentPart(a)
    return a and a.Parent and a.Parent:IsA("BasePart") and a.Parent or nil
end
local function endpoints(j)
    if j:IsA("Motor6D") or j:IsA("NoCollisionConstraint") then return j.Part0,j.Part1 end
    if j:IsA("AnimationConstraint") or j:IsA("BallSocketConstraint") or j:IsA("RigidConstraint") then
        return attachmentPart(j.Attachment0),attachmentPart(j.Attachment1)
    end
end
local function withinBody(model,byName,j)
    if j:FindFirstAncestorWhichIsA("Accessory") or j:FindFirstAncestorWhichIsA("Tool") then return end
    local a,b=endpoints(j)
    if not a or not b or a.Parent~=model or b.Parent~=model or byName[a.Name]~=a or byName[b.Name]~=b then return end
    return a,b,Rules.key(a.Name,b.Name)
end
local function serverOwner(parts)
    local seen={}
    for _,p in ipairs(parts) do
        local root=p.AssemblyRootPart
        if root and not root.Anchored and not seen[root] then
            seen[root]=true pcall(function() root:SetNetworkOwner(nil) end)
        end
    end
end
local function gearParts(model)
    local parts={}
    for _,item in ipairs(model:GetChildren()) do
        if item:IsA("Accessory") or item:IsA("Tool") then
            for _,p in ipairs(item:GetDescendants()) do if p:IsA("BasePart") then table.insert(parts,p) end end
        end
    end
    return parts
end
local function inertGear(model,saved)
    for _,p in ipairs(gearParts(model)) do
        if not saved[p] then saved[p]={p.CanCollide,p.CanTouch,p.CanQuery,p.Massless} end
        p.CanCollide=false p.CanTouch=false p.CanQuery=false p.Massless=true
    end
end
function R.new(ctx)
    local self=setmetatable({ctx=ctx,cfg=ctx.config.Ragdoll,records={},pending={},corpses={}},R)
    if not self.cfg.Enabled then return self end
    local function watch(x)
        if x:IsA("Humanoid") and x.Parent and x.Parent:IsA("Model") then self:watch(x.Parent,x) end
    end
    workspace.DescendantAdded:Connect(watch)
    for _,x in ipairs(workspace:GetDescendants()) do watch(x) end
    local function playerWatch(p)
        p.CharacterAdded:Connect(function(m)
            local h=m:FindFirstChildOfClass("Humanoid")
            if h then self:watch(m,h) end
        end)
        if p.Character then
            local h=p.Character:FindFirstChildOfClass("Humanoid")
            if h then self:watch(p.Character,h) end
        end
    end
    Players.PlayerAdded:Connect(playerWatch)
    for _,p in ipairs(Players:GetPlayers()) do playerWatch(p) end
    -- Landed/FloorMaterial signals are the primary impact edges. Per-physics
    -- sampling preserves the impact velocity and also covers client-owned rigs
    -- whose server Humanoid state arrives late. Slow loop remains for recovery.
    self.ImpactConnection=RunService.Heartbeat:Connect(function()
        local now=os.clock()
        for _,r in pairs(self.records) do
            if not r.Active and not r.Dead and r.Root.Parent and r.Hum.Parent then self:checkImpact(r,now,false) end
        end
    end)
    task.spawn(function()
        while true do
            task.wait(self.cfg.SampleSeconds)
            local t=os.clock()
            for model,p in pairs(self.pending) do
                if not model:IsDescendantOf(workspace) or t>=p.Expires then self.pending[model]=nil
                else self:register(model,p.Hum) end
            end
            for model,r in pairs(self.records) do
                if not model:IsDescendantOf(workspace) or not r.Hum.Parent or not r.Root.Parent then self:forget(model,r)
                else
                    local ok,err=pcall(function() self:step(r,t) end)
                    if not ok then
                        U.warn("Ragdoll update failed for "..model.Name..": "..tostring(err))
                        if r.Active and r.Hum.Health>0 then pcall(function() self:restore(r) end) end
                        self:forget(model,r)
                    end
                end
            end
        end
    end)
    return self
end
function R:watch(model,hum)
    if self.records[model] or self.pending[model] or model:GetAttribute("WCE_VisualActor") or model:GetAttribute("WCE_Corpse")
        or model:GetAttribute("WCE_DisableRagdoll")==true then return end
    -- Prevent death from deleting the neck/limb drivers before the callback.
    -- Visual/anchored props intentionally do not participate.
    local root=model:FindFirstChild("HumanoidRootPart")
    if root and root:IsA("BasePart") and root.Anchored then return end
    if root and root:IsA("BasePart") then hum.BreakJointsOnDeath=false end
    self.pending[model]={Hum=hum,Expires=os.clock()+10}
    self:register(model,hum)
end
function R:register(model,hum)
    if self.records[model] or not hum.Parent then self.pending[model]=nil return end
    local body,names=childrenBody(model)
    local root=names.HumanoidRootPart
    if not root then return end
    if root.Anchored or model:GetAttribute("WCE_VisualActor") or model:GetAttribute("WCE_Corpse") then self.pending[model]=nil return end
    if not names.Head or not (names.Torso or names.UpperTorso and names.LowerTorso) then return end
    hum.BreakJointsOnDeath=false
    local r={Model=model,Hum=hum,Root=root,Body=body,Names=names,Fall={},Active=false,Dead=false,IgnoreUntil=os.clock()+0.5}
    self.records[model]=r self.pending[model]=nil
    r.Death=hum.Died:Connect(function() self:die(r) end)
    r.Landing=hum.StateChanged:Connect(function(_,state)
        if state==Enum.HumanoidStateType.Landed then
            self:checkImpact(r,os.clock(),true)
        elseif state==Enum.HumanoidStateType.Swimming or state==Enum.HumanoidStateType.Climbing or state==Enum.HumanoidStateType.Seated then
            Rules.reset(r.Fall)
        end
    end)
    r.Material=hum:GetPropertyChangedSignal("FloorMaterial"):Connect(function()
        if hum.FloorMaterial~=Enum.Material.Air then self:checkImpact(r,os.clock(),false) end
    end)
    if hum.Health<=0 then self:die(r) end
end
function R:forget(model,r)
    for _,key in ipairs({"Death","Landing","Material"}) do if r[key] then r[key]:Disconnect() end end
    self.records[model]=nil self.pending[model]=nil
end
function R:resetFall(model)
    local r=self.records[model]
    if r then Rules.reset(r.Fall) r.IgnoreUntil=os.clock()+0.5 end
end
function R:activate(r,t,duration)
    if r.Active then r.Until=math.max(r.Until,t+duration) return true end
    local model,hum,root=r.Model,r.Hum,r.Root
    if root.Anchored or not model.Parent then return false end
    -- Re-read joints because Roblox appearance loading may rebuild a rig.
    local body,names=childrenBody(model)
    local drivers,sockets,collision,rigid={},{},{},{}
    for _,j in ipairs(model:GetDescendants()) do
        local a,b,key=withinBody(model,names,j)
        if a and b then
            if j:IsA("NoCollisionConstraint") and j.Enabled then collision[key]=true
            elseif j:IsA("RigidConstraint") and j.Enabled then rigid[key]=true
            elseif j:IsA("BallSocketConstraint") and Rules.pair(a.Name,b.Name) then
                sockets[key]=sockets[key] or {} table.insert(sockets[key],j)
            elseif (j:IsA("Motor6D") or j:IsA("AnimationConstraint")) and Rules.pair(a.Name,b.Name) then
                if not drivers[key] then drivers[key]={Joint=j,A=a,B=b,Spec=Rules.pair(a.Name,b.Name),All={}} end
                table.insert(drivers[key].All,j)
            end
        end
    end
    local limbCount=0
    for _,d in pairs(drivers) do if not d.Spec.Root then limbCount+=1 end end
    if limbCount==0 then return false end
    for _,p in ipairs(body) do if p.Anchored then return false end end
    r.Body=body r.Names=names
    r.Active=true r.Until=t+duration r.StillAt=nil
    r.Saved={Rotate=hum.AutoRotate,Platform=hum.PlatformStand,Machine=hum.EvaluateStateMachine,Neck=hum.RequiresNeck,
        Parts={},Gear={},Joints={},Sockets={},Created={}}
    local saved=r.Saved
    local function created(x)
        table.insert(saved.Created,x) return x
    end
    serverOwner(body)
    hum.RequiresNeck=false hum.AutoRotate=false hum.PlatformStand=true
    hum.EvaluateStateMachine=false hum:ChangeState(Enum.HumanoidStateType.Physics)
    for _,p in ipairs(body) do
        saved.Parts[p]=p.CanCollide
        p.CanCollide=p~=root
    end
    root.CanCollide=false
    inertGear(model,saved.Gear)
    -- Suppress self-collisions without changing global collision groups or other rigs.
    for i,a in ipairs(body) do
        for j=i+1,#body do
            local b=body[j]
            if not collision[Rules.key(a.Name,b.Name)] then
                local nc=created(Instance.new("NoCollisionConstraint"))
                nc.Name="WCE_RagdollNoCollision" nc.Part0=a nc.Part1=b nc.Parent=root
            end
        end
    end
    for key,d in pairs(drivers) do
        local j,a,b,spec=d.Joint,d.A,d.B,d.Spec
        if spec.Root then
            for _,socket in ipairs(sockets[key] or {}) do saved.Sockets[socket]=socket.Enabled socket.Enabled=false end
            -- Keep the invisible camera/root part attached rigidly to the torso.
            if not rigid[key] then
                local weld=created(Instance.new("WeldConstraint"))
                weld.Name="WCE_RagdollRoot" weld.Part0=a weld.Part1=b weld.Parent=root
            end
        else
            local candidates=sockets[key]
            local socket=candidates and candidates[1]
            for _,candidate in ipairs(candidates or {}) do if candidate.Enabled then socket=candidate break end end
            if socket then
                for _,candidate in ipairs(candidates) do saved.Sockets[candidate]=candidate.Enabled candidate.Enabled=candidate==socket end
            else
                -- Legacy rig: align attachments to the CURRENT pose, preventing a
                -- snap to the old animated rest position at the impact frame.
                local cf=j:IsA("Motor6D") and b.CFrame*j.C1 or j.Attachment1.WorldCFrame
                local a0=created(Instance.new("Attachment"))
                local a1=created(Instance.new("Attachment"))
                a0.Name="WCE_RagdollAttachment" a1.Name="WCE_RagdollAttachment"
                a0.CFrame=a.CFrame:ToObjectSpace(cf) a1.CFrame=b.CFrame:ToObjectSpace(cf)
                a0.Parent=a a1.Parent=b
                local constraint=created(Instance.new("BallSocketConstraint"))
                constraint.Name="WCE_RagdollSocket" constraint.Attachment0=a0 constraint.Attachment1=a1
                constraint.LimitsEnabled=true constraint.UpperAngle=spec.Angle
                constraint.TwistLimitsEnabled=true constraint.TwistLowerAngle=-spec.Twist constraint.TwistUpperAngle=spec.Twist
                constraint.Restitution=0 constraint.MaxFrictionTorque=8 constraint.Parent=root
            end
        end
        for _,driver in ipairs(d.All) do saved.Joints[driver]=driver.Enabled driver.Enabled=false end
    end
    model:SetAttribute("WCE_Ragdolled",true)
    serverOwner(body)
    Rules.reset(r.Fall)
    return true
end
function R:restore(r,ground)
    if not r.Active or r.Dead or r.Hum.Health<=0 then return false end
    local h,root,s=r.Hum,r.Root,r.Saved
    if not s then return false end
    if ground then
        local look=root.CFrame.LookVector
        local flat=Vector3.new(look.X,0,look.Z)
        if flat.Magnitude<0.05 then flat=Vector3.new(0,0,-1) end
        -- The root tracks the torso. Return it to a standing pose before re-enabling animation.
        local target=Vector3.new(root.Position.X,ground.Position.Y+self:standingHeight(r)+0.15,root.Position.Z)
        r.Model:PivotTo(CFrame.lookAt(target,target+flat)*root.CFrame:ToObjectSpace(r.Model:GetPivot()))
    end
    for j,enabled in pairs(s.Joints) do if j.Parent then j.Enabled=enabled end end
    for j,enabled in pairs(s.Sockets) do if j.Parent then j.Enabled=enabled end end
    for i=#s.Created,1,-1 do local x=s.Created[i] if x.Parent then x:Destroy() end end
    for p,collide in pairs(s.Parts) do
        if p.Parent then p.CanCollide=collide p.AssemblyLinearVelocity=Vector3.zero p.AssemblyAngularVelocity=Vector3.zero end
    end
    for p,v in pairs(s.Gear) do
        if p:IsDescendantOf(r.Model) then p.CanCollide=v[1] p.CanTouch=v[2] p.CanQuery=v[3] p.Massless=v[4] end
    end
    h.RequiresNeck=s.Neck h.AutoRotate=s.Rotate h.PlatformStand=s.Platform h.EvaluateStateMachine=s.Machine
    if not s.Platform and s.Machine then h:ChangeState(Enum.HumanoidStateType.GettingUp) end
    r.Active=false r.Saved=nil r.StillAt=nil r.Model:SetAttribute("WCE_Ragdolled",false)
    if Players:GetPlayerFromCharacter(r.Model) then pcall(function() root:SetNetworkOwnershipAuto() end)
    else serverOwner(r.Body) end
    Rules.reset(r.Fall) r.IgnoreUntil=os.clock()+0.9
    return true
end
function R:standingHeight(r)
    local h=r.Hum.HipHeight+r.Root.Size.Y/2
    if r.Names.Torso then
        local leg=r.Names["Left Leg"] or r.Names["Right Leg"]
        if leg then h+=leg.Size.Y end
    end
    return math.clamp(h,1,12)
end
function R:ground(r,depth)
    local params=RaycastParams.new()
    params.FilterDescendantsInstances={r.Model} params.FilterType=Enum.RaycastFilterType.Exclude
    params.RespectCanCollide=true
    local hit=workspace:Raycast(r.Root.Position,Vector3.new(0,-depth,0),params)
    if hit and hit.Normal.Y>=0.35 then return hit,params end
    return nil,params
end
function R:copyCorpse(r)
    if self.cfg.MaxPlayerCorpses<1 or self.cfg.PlayerCorpseSeconds<=0 then return end
    local model=r.Model
    local old=model.Archivable model.Archivable=true
    local ok,copy=pcall(function() return model:Clone() end)
    model.Archivable=old
    if not ok or not copy then return end
    copy.Name="WCE_PlayerRagdoll" copy:SetAttribute("WCE_Corpse",true)
    copy:SetAttribute("WCE_EntityKind","Corpse") copy:SetAttribute("WCE_PlayerUserId",nil)
    for _,x in ipairs(copy:GetDescendants()) do
        if x:IsA("LuaSourceContainer") or x:IsA("Tool") or x:IsA("ProximityPrompt") or x:IsA("ClickDetector") or x:IsA("ForceField") or (x:IsA("BillboardGui") and x.Name=="WCE_Identity") then x:Destroy() end
    end
    local body,names=childrenBody(copy)
    local h=copy:FindFirstChildOfClass("Humanoid")
    if #body~=#r.Body or not names.HumanoidRootPart or not h then copy:Destroy() return end
    h.BreakJointsOnDeath=false h.RequiresNeck=false h.PlatformStand=true h.EvaluateStateMachine=false
    h.DisplayDistanceType=Enum.HumanoidDisplayDistanceType.None
    inertGear(copy,{})
    while #self.corpses>=self.cfg.MaxPlayerCorpses do
        local first=table.remove(self.corpses,1)
        if first.Parent then first:Destroy() end
    end
    copy.Parent=self.ctx.runtime
    table.insert(self.corpses,copy)
    serverOwner(body)
    local v=r.Root.AssemblyLinearVelocity
    for _,p in ipairs(body) do p.AssemblyLinearVelocity=v end
    Debris:AddItem(copy,self.cfg.PlayerCorpseSeconds)
    task.delay(self.cfg.PlayerCorpseSeconds+0.2,function()
        for i,x in ipairs(self.corpses) do if x==copy then table.remove(self.corpses,i) break end end
    end)
end
function R:die(r)
    if r.Dead then return end
    if not Players:GetPlayerFromCharacter(r.Model) then
        r.Hum.HealthDisplayType=Enum.HumanoidHealthDisplayType.AlwaysOff
        r.Hum.HealthDisplayDistance=0
        r.Hum.DisplayDistanceType=Enum.HumanoidDisplayDistanceType.None
    end
    local now=os.clock()
    local ok,result=pcall(function() return self:activate(r,now,self.cfg.RecoverSeconds) end)
    r.Dead=true
    r.Model:SetAttribute("WCE_RagdollDeathAt",now)
    if not ok then U.warn("Death ragdoll failed: "..tostring(result)) end
    if not ok or not result then
        r.Hum.EvaluateStateMachine=true r.Hum:ChangeState(Enum.HumanoidStateType.Dead)
        return
    end
    if Players:GetPlayerFromCharacter(r.Model) then
        -- Preserve zero respawn delay. The temporary cosmetic duplicate remains
        -- behind when Roblox removes the old character.
        local copied,err=pcall(function() self:copyCorpse(r) end)
        if not copied then U.warn("Death body copy failed: "..tostring(err)) end
    elseif self.cfg.NPCCorpseFreezeSeconds>0 then
        task.delay(self.cfg.NPCCorpseFreezeSeconds,function()
            if self.records[r.Model]==r and r.Dead and r.Hum.Health<=0 then
                for _,p in ipairs(r.Body) do if p.Parent then p.Anchored=true end end
            end
        end)
    end
    -- Re-enable automatic death processing (especially if health reaches 0
    -- while EvaluateStateMachine was disabled). Drivers stay released.
    r.Hum.EvaluateStateMachine=true
    r.Hum:ChangeState(Enum.HumanoidStateType.Dead)
end
function R:step(r,t)
    if r.Dead then return end
    if r.Hum.Health<=0 then self:die(r) return end
    if r.Active then
        -- Gear fitted mid-ragdoll never becomes a limb or colliding weight.
        inertGear(r.Model,r.Saved.Gear)
        if t<r.Until then return end
        local ground,params=self:ground(r,self:standingHeight(r)+1.5)
        if not ground or r.Root.AssemblyLinearVelocity.Magnitude>self.cfg.SettleSpeed then r.StillAt=nil return end
        r.StillAt=r.StillAt or t
        if t-r.StillAt<self.cfg.SettleSeconds then return end
        -- Do not lift the character into a low ceiling.
        local clearance=workspace:Raycast(ground.Position+Vector3.new(0,0.15,0),Vector3.new(0,self:standingHeight(r)+2,0),params)
        if clearance then return end
        self:restore(r,ground)
        return
    end
    -- Non-ragdolled falls are checked on Heartbeat / landing events.
end
function R:trackFall(r,t,landed)
    if r.Dead or r.Active or r.Hum.Health<=0 or not r.Model:IsDescendantOf(workspace) then return end
    if t<r.IgnoreUntil then Rules.reset(r.Fall) return end
    local h,root=r.Hum,r.Root
    local state=h:GetState()
    local excluded=root.Anchored or h.SeatPart~=nil or state==Enum.HumanoidStateType.Swimming
        or state==Enum.HumanoidStateType.Climbing or state==Enum.HumanoidStateType.Seated
    local vy=root.AssemblyLinearVelocity.Y
    local grounded=landed or h.FloorMaterial~=Enum.Material.Air
    -- Ground contact ray is only needed once an actual severe fall is armed.
    -- A short contact-depth ray catches the same physics frame, not midair.
    if not excluded and not grounded and Rules.qualified(r.Fall,self.cfg,t,root.Position.Y,vy) then
        grounded=self:ground(r,self:standingHeight(r)+.15)~=nil
    end
    if Rules.sample(r.Fall,self.cfg,t,root.Position.Y,vy,grounded,excluded) then
        self:activate(r,t,self.cfg.RecoverSeconds)
    end
end
function R:checkImpact(r,t,landed)
    if r.CheckingImpact or r.Active or r.Dead then return end
    r.CheckingImpact=true
    local ok,err=pcall(self.trackFall,self,r,t,landed)
    r.CheckingImpact=false
    if not ok and not r.ImpactWarned then
        r.ImpactWarned=true U.warn("Landing ragdoll failed for "..r.Model.Name..": "..tostring(err))
        if r.Active and r.Hum.Health>0 then pcall(function() self:restore(r) end) end
    end
end
function R:knockdown(model,seconds)
    local r=self.records[model]
    if not r or r.Dead or r.Hum.Health<=0 or not U.integer(seconds,1,30) then return false end
    return self:activate(r,os.clock(),seconds)
end
return R
