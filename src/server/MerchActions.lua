-- v1.1.15 | Trusted, bounded effects for imported merchandise. No imported behavior scripts.
local U=require(script.Parent.Util)
local Art=require(script.Parent.MerchantArt)
local Audio=require(script.Parent.EventAudio)
local Debris=game:GetService("Debris")
local Players=game:GetService("Players")
local A={}
A.__index=A
function A.new(gear) return setmetatable({gear=gear,ctx=gear.ctx,throws={},scales={},coils={}},A) end
local function alive(c) local h=c and c:FindFirstChildOfClass("Humanoid") return h and h.Health>0 and h end
local function effect(position,color,smoke,lifetime)
    local p=Instance.new("Part") p.Name="WCE_TransientMerchEffect" p.Size=Vector3.new(1,1,1)
    p.Transparency=1 p.Anchored=true p.CanCollide=false p.CanTouch=false p.CanQuery=false p.Position=position p.Parent=workspace
    if smoke then
        local s=Instance.new("Smoke") s.Color=color s.Size=8 s.Opacity=.45 s.RiseVelocity=4 s.Parent=p
    else
        local s=Instance.new("ParticleEmitter") s.Color=ColorSequence.new(color) s.Rate=0 s.Lifetime=NumberRange.new(.35,.8)
        s.Speed=NumberRange.new(5,11) s.SpreadAngle=Vector2.new(180,180) s.Parent=p s:Emit(25)
    end
    Debris:AddItem(p,lifetime) return p
end
function A:throw(e,item,root,aim,target,player,ambient)
    local count=0 for _ in pairs(self.throws) do count+=1 end
    if count>=16 then return false end
    local tool=Art.tool(item.Template) if not tool then return false end
    local m=Instance.new("Model") m.Name="WCE_ThrownMerchandise"
    for _,x in ipairs(tool:GetChildren()) do x.Parent=m end tool:Destroy()
    local h=m:FindFirstChild("Handle") if not h or not h:IsA("BasePart") then m:Destroy() return false end
    m.PrimaryPart=h
    local forward=root.CFrame.LookVector
    local direction=typeof(aim)=="Vector3" and aim-root.Position or forward
    if direction.Magnitude<.1 then direction=forward end
    direction=direction.Unit
    m:PivotTo(CFrame.new(root.Position+direction*3+Vector3.new(0,1,0)))
    for _,part in ipairs(m:GetDescendants()) do
        if part:IsA("BasePart") then part.Anchored=false part.CanCollide=part==h part.CanTouch=false part.CanQuery=false part.Massless=part~=h end
    end
    m.Parent=workspace
    pcall(function() h:SetNetworkOwner(nil) end)
    pcall(function() h.CollisionGroup="WCE_ThrownFish" end)
    h.AssemblyLinearVelocity=direction*32+Vector3.new(0,14,0)
    self.throws[m]=true
    local delaySeconds=item.GearKind=="Toy" and 4 or 2
    task.delay(delaySeconds,function()
        if not self.throws[m] then return end
        self.throws[m]=nil
        if not m.Parent or not h.Parent then return end
        local pos=h.Position m:Destroy()
        if item.GearKind=="Toy" then return end
        local smoke=item.Effect=="Smoke"
        local emitter=effect(pos,smoke and Color3.fromRGB(180,180,180) or item.Effect=="Incendiary" and Color3.fromRGB(255,120,45) or Color3.fromRGB(245,228,170),smoke,smoke and 7 or 1.5)
        Audio.play(self.ctx,smoke and "Spray" or "Spill",emitter,2)
        if item.Effect=="Incendiary" then
            local fire=Instance.new("Fire") fire.Size=6 fire.Heat=7 fire.Parent=emitter
            -- A short-lived VFX only: do not ignite map assets or damage geometry.
            task.delay(1,function() if fire.Parent then fire.Enabled=false end end)
        end
        if (ambient and player) or smoke or self.ctx.hotel:anyRoomAt(pos) then return end
        local candidates,seen={},{}
        local function add(model)
            if model and not seen[model] then seen[model]=true candidates[#candidates+1]=model end
        end
        add(target)
        if self.ctx.npcs then
            for model in pairs(self.ctx.npcs.byModel) do add(model) end
        end
        for _,r in ipairs(self.ctx.staff and self.ctx.staff.staff or {}) do add(r.Model) end
        if player and self.ctx.panels then
            for _,p in ipairs(Players:GetPlayers()) do
                if p.Character and self.ctx.panels:canPvP(e.Character,p.Character) then add(p.Character) end
            end
        end
        for _,m2 in ipairs(candidates) do
            local hr=U.part(m2,"HumanoidRootPart") local hum=alive(m2)
            if hum and hr and (hr.Position-pos).Magnitude<=7 and not self.ctx.hotel:anyRoomAt(hr.Position)
                and self.gear:canHit(m2,player,e.Character,target,ambient)
                and not U.firstBlocker(pos,hr.Position,{m2,e.Character,emitter}) then
                self.gear:damage(m2,hum,item.Effect=="Incendiary" and 12 or 16,player,e.Character)
            end
        end
    end)
    Debris:AddItem(m,delaySeconds+2)
    return true
end
function A:coil(r,item)
    local char=r.Player and r.Player.Character or r.NPC and r.NPC.Model
    local h=alive(char)
    local mode=item and item.GearKind=="Coil" and h and not U.isDown(char) and item.Effect
    local old=self.coils[r]
    if old and (not mode or old.Char~=char or old.Mode~=mode) then
        if old.Hum.Parent and old.Hum.WalkSpeed==old.Applied then old.Hum.WalkSpeed=old.Base end
        if old.Force then old.Force:Destroy() end if old.Attachment then old.Attachment:Destroy() end
        self.coils[r]=nil old=nil
    end
    if not mode then return end
    if not old then
        old={Char=char,Hum=h,Mode=mode,Base=h.WalkSpeed} self.coils[r]=old
        if mode=="Gravity" or mode=="Fusion" then
            local root=U.part(char,"HumanoidRootPart")
            if root then
                local a=Instance.new("Attachment") a.Name="WCE_CoilGravity" a.Parent=root
                local f=Instance.new("VectorForce") f.Attachment0=a f.RelativeTo=Enum.ActuatorRelativeTo.World f.ApplyAtCenterOfMass=true f.Parent=root
                old.Force=f old.Attachment=a
            end
        end
    end
    if mode~="Gravity" and not r.NPC then
        if old.Applied and h.WalkSpeed~=old.Applied then old.Base=h.WalkSpeed end
        old.Applied=math.min(32,old.Base+(mode=="Fusion" and 9 or 12)) h.WalkSpeed=old.Applied
    end
    if old.Force and old.Force.Parent then
        old.Force.Force=Vector3.new(0,old.Force.Parent.AssemblyMass*workspace.Gravity*(mode=="Fusion" and .35 or .5),0)
    end
end
function A:tick(t)
    for r,old in pairs(self.coils) do
        if not alive(old.Char) or not old.Char.Parent or r.Player and r.Player.Character~=old.Char or r.NPC and not self.gear.npcs[r.NPC] then self:coil(r,nil) end
    end
    for char,rec in pairs(self.scales) do
        if t>=rec.Ends or not alive(char) or not char.Parent then
            self.scales[char]=nil
            if char.Parent then pcall(char.ScaleTo,char,rec.Base) end
        end
    end
end
function A:use(r,e,item,hum,root,target,ambient,aim)
    local kind=item.GearKind
    if kind=="Coil" then self:coil(r,item) e.Next=os.clock()+.4 return true,false end
    if kind=="Potion" then
        if target then return false end
        if item.Effect=="Heal" then
            if hum.Health>=hum.MaxHealth then
                if r.Player then self.ctx:notice(r.Player,"Already at full health.") end
                e.Next=os.clock()+1 return false
            end
            hum.Health=math.min(hum.MaxHealth,hum.Health+35)
        else
            local char=e.Character
            local base=self.scales[char] and self.scales[char].Base or char:GetScale()
            local ok=pcall(char.ScaleTo,char,base*(item.Effect=="Grow" and 1.3 or .72))
            if not ok then return false end
            self.scales[char]={Base=base,Ends=os.clock()+18}
        end
        e.Next=os.clock()+1.5 Audio.play(self.ctx,"Drink",root,2) return true,true
    end
    if self.ctx.hotel:anyRoomAt(root.Position) then return false end
    if kind=="Toy" then
        if target then return false end
        -- Actual imported toy is held and briefly tossed/bounced; no extra inventory or damage.
        if item.Effect=="Plush" then
            effect(root.Position+root.CFrame.LookVector*2,Color3.fromRGB(255,165,220),false,.8)
        elseif not self:throw(e,item,root,nil,nil,r.Player,true) then return false end
        e.Next=os.clock()+2 Audio.play(self.ctx,"Fish",root,1) return true,false
    elseif kind=="Grenade" then
        local tr=target and U.part(target,"HumanoidRootPart")
        if target and (not tr or (tr.Position-root.Position).Magnitude>24) then return false end
        if not self:throw(e,item,root,tr and tr.Position or aim,target,r.Player,ambient) then return false end
        e.Next=os.clock()+2.5 return true,true
    end
    return false
end
return A
