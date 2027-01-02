-- v1.1.11 | Authoritative moving bolts and distinct magical effects.
-- Shared sweep: no client-selected damage, hits only after actual travel.
local Players=game:GetService("Players")
local RunService=game:GetService("RunService")
local Debris=game:GetService("Debris")
local U=require(script.Parent.Util)
local Audio=require(script.Parent.EventAudio)
local P={}
P.__index=P
local V=Vector3.new
-- All effect types are fictional, using Roblox built-in lights, particles,
-- trails and pressure-free visual explosions, not executable Toolbox scripts.
P.Spells={
    Meteor={Speed=37,Range=45,Damage=16,Radius=10,Cooldown=3.8,Arc=48,Color={255,107,34},Size=1.55},
    Woodland={Speed=170,Range=425,Damage=4,Grove=5,Heal=5,Cooldown=2.5,Color={86,231,83},Size=.85},
    Ice={Speed=195,Range=425,Damage=10,Freeze=2,Cooldown=3,Color={115,209,255},Size=.8},
    Wind={Speed=215,Range=425,Damage=7,Push=90,Cooldown=2.2,Color={211,242,255},Size=1.25},
}
function P.spec(kind,cfg,damage)
    if kind=="Laser" then return {Speed=cfg.LaserSpeed,Range=cfg.LaserRange,Damage=damage,Cooldown=.72,Color={59,248,226},Size=.18} end
    local spell=P.Spells[kind]
    if not spell or kind=="Meteor" or not cfg.MagicRange then return spell end
    local copy={} for k,v in pairs(spell) do copy[k]=v end
    copy.Range=cfg.MagicRange
    return copy
end
function P.chargedSpec(spec,cfg,fraction)
    local result={} for k,v in pairs(spec) do result[k]=v end
    local f=math.clamp(fraction or 0,0,1)
    result.Damage=spec.Damage*(1+((cfg.ChargedDamage or 1.8)-1)*f)
    result.Size=spec.Size*(1+((cfg.ChargedSize or 1.7)-1)*f)
    if spec.Radius then result.Radius=spec.Radius*(1+.25*f) end
    if spec.Push then result.Push=spec.Push*(1+.3*f) end
    if spec.Heal then result.Heal=spec.Heal*(1+.35*f) end
    return result
end
function P.lifetime(kind,spec)
    return kind=="Meteor" and 6 or spec.Range/spec.Speed+1.5
end
function P.advance(pos,vel,gravity,dt)
    return pos+vel*dt+V(0,-gravity*dt*dt/2,0),vel+V(0,-gravity*dt,0)
end
local function part(parent,name,cf,size,color)
    local p=Instance.new("Part") p.Name=name p.CFrame=cf p.Size=size p.Color=color
    p.Material=Enum.Material.Neon p.Anchored=true p.CanCollide=false p.CanTouch=false p.CanQuery=false
    p.CastShadow=false p.Parent=parent return p
end
local function modelOf(o)
    while o and o~=workspace do
        if o:IsA("Model") and o:FindFirstChildOfClass("Humanoid") then return o end
        o=o.Parent
    end
end
local function living(model)
    local h=model and model:FindFirstChildOfClass("Humanoid")
    local root=model and U.part(model,"HumanoidRootPart")
    if h and root and h.Health>0 and model:IsDescendantOf(workspace) and not U.isDown(model) then return h,root end
end
function P.new(ctx,gear)
    local self=setmetatable({ctx=ctx,gear=gear,records={},groves={},count=0,cfg=ctx.config.Projectiles},P)
    self.Conn=RunService.Heartbeat:Connect(function(dt)
        if ctx.profiles.closing then self:close() return end
        local ok,err=pcall(self.tick,self,math.min(dt,.15),os.clock())
        if not ok and os.clock()>=(self.WarnAt or 0) then self.WarnAt=os.clock()+8 U.warn("Combat projectile: "..tostring(err)) end
    end)
    return self
end
function P:remove(rec)
    if self.records[rec] then self.records[rec]=nil self.count-=1 end
    if rec.Part.Parent then rec.Part:Destroy() end
end
function P:close()
    if self.Conn then self.Conn:Disconnect() self.Conn=nil end
    for r in pairs(self.records) do self:remove(r) end
    for _,g in ipairs(self.groves or {}) do if g.Part.Parent then g.Part:Destroy() end end
    self.groves={}
end
function P:eligible(rec,target)
    if not target or target==rec.Character or target:GetAttribute("WCE_VisualActor")==true
        or target:GetAttribute("WCE_Corpse")==true or target:GetAttribute("WCE_NPCRole")=="Tutorial" then return end
    local hum,root=living(target)
    if not hum or self.ctx.hotel:anyRoomAt(root.Position) then return end
    if not self.gear:canHit(target,rec.Player,rec.Character,rec.Target,rec.Ambient) then return end
    return hum,root
end
function P:shoot(kind,from,aim,character,player,target,ambient,aimPosition,charge)
    if self.count>=self.cfg.MaxActive then return false end
    local cfg=P.spec(kind,self.cfg,self.ctx.config.Gear.LaserDamage)
    if not cfg or aim.Magnitude<.05 then return false end
    if kind~="Laser" and charge then cfg=P.chargedSpec(cfg,self.cfg,charge) end
    local color=Color3.fromRGB(table.unpack(cfg.Color))
    local velocity=aim.Unit*cfg.Speed
    local gravity=cfg.Arc or 0
    if gravity>0 then
        local offset=aimPosition and aimPosition-from or aim.Unit*cfg.Range
        if offset.Magnitude>cfg.Range then offset=offset.Unit*cfg.Range end
        local t=math.clamp(offset.Magnitude/cfg.Speed,.35,1.3)
        velocity=offset*(1/t)+V(0,gravity*t/2,0)
    end
    local size=kind=="Laser" and V(.18,.18,2.3) or V(cfg.Size,cfg.Size,cfg.Size)
    local bolt=part(self.ctx.runtime,"WCE_"..kind.."Bolt",CFrame.lookAt(from,from+velocity),size,color)
    if kind~="Laser" then bolt.Shape=Enum.PartType.Ball end
    local a=Instance.new("Attachment") a.Position=V(0,size.Y*.4,0) a.Parent=bolt
    local b=Instance.new("Attachment") b.Position=V(0,-size.Y*.4,0) b.Parent=bolt
    local trail=Instance.new("Trail") trail.Attachment0=a trail.Attachment1=b
    trail.Color=ColorSequence.new(color) trail.Lifetime=kind=="Laser" and .12 or .24 trail.LightEmission=1 trail.Parent=bolt
    local light=Instance.new("PointLight") light.Color=color light.Range=8 light.Brightness=kind=="Laser" and 1 or 2 light.Parent=bolt
    if kind=="Meteor" then
        local fire=Instance.new("Fire") fire.Color=color fire.SecondaryColor=Color3.fromRGB(255,219,115) fire.Size=cfg.Size*1.94 fire.Heat=4 fire.Parent=bolt
    elseif kind~="Laser" then
        local spark=Instance.new("Sparkles") spark.SparkleColor=color spark.Parent=bolt
    end
    self.count+=1
    local rec={Part=bolt,Kind=kind,Spec=cfg,Position=from,Velocity=velocity,Gravity=gravity,Distance=0,
        Expires=os.clock()+P.lifetime(kind,cfg),Character=character,Player=player,Target=target,Ambient=ambient}
    self.records[rec]=true
    return true
end
function P:burst(rec,pos)
    local cfg=rec.Spec
    local color=Color3.fromRGB(table.unpack(cfg.Color))
    local fx=part(self.ctx.runtime,"WCE_"..rec.Kind.."Impact",CFrame.new(pos),V(.2,.2,.2),color)
    fx.Transparency=1
    local light=Instance.new("PointLight") light.Color=color light.Range=cfg.Radius or 7 light.Brightness=3 light.Parent=fx
    local particles=Instance.new("ParticleEmitter")
    -- Roblox's built-in particle appearance; no unverified external ID.
    particles.Color=ColorSequence.new(color)
    particles.LightEmission=.8 particles.Rate=0 particles.Lifetime=NumberRange.new(.22,.75)
    particles.Speed=NumberRange.new(5,rec.Kind=="Wind" and 20 or 12)
    particles.SpreadAngle=Vector2.new(180,180)
    particles.Size=NumberSequence.new(rec.Kind=="Meteor" and .7 or .35)
    particles.Parent=fx particles:Emit(rec.Kind=="Meteor" and 40 or 16)
    if rec.Kind=="Meteor" then
        local explosion=Instance.new("Explosion") explosion.Position=pos explosion.BlastRadius=cfg.Radius
        explosion.BlastPressure=0 explosion.DestroyJointRadiusPercent=0 explosion.ExplosionType=Enum.ExplosionType.NoCraters explosion.Parent=fx
    end
    Debris:AddItem(fx,1)
end
-- A woodland impact creates a short, visible healing grove, usable even
-- without an enemy hit. It follows the same authoritative room/safety rules.
function P:grove(rec,pos)
    self.groves=self.groves or {}
    if #self.groves>=8 then return end
    local h,root=living(rec.Character)
    if not h or self.ctx.hotel:anyRoomAt(pos) then return end
    local floorParams=RaycastParams.new()
    floorParams.FilterType=Enum.RaycastFilterType.Exclude
    floorParams.FilterDescendantsInstances={self.ctx.runtime,rec.Character}
    floorParams.RespectCanCollide=true
    local floor=workspace:Raycast(pos+V(0,.25,0),V(0,-12,0),floorParams)
    if floor then pos=floor.Position+V(0,.10,0) end
    local fx=part(self.ctx.runtime,"WCE_HealingGrove",CFrame.new(pos)*CFrame.Angles(0,0,math.pi/2),V(.18,12,12),Color3.fromRGB(65,255,114))
    fx.Shape=Enum.PartType.Cylinder fx.Transparency=.7
    local spark=Instance.new("Sparkles") spark.SparkleColor=fx.Color spark.Parent=fx
    table.insert(self.groves,{Part=fx,Position=pos,Character=rec.Character,Player=rec.Player,Next=os.clock(),Until=os.clock()+rec.Spec.Grove,Heal=rec.Spec.Heal})
end
function P:tickGroves(now)
    for i=#(self.groves or {}),1,-1 do
        local g=self.groves[i]
        local h,root=living(g.Character)
        if now>=g.Until or not g.Part.Parent or not h or g.Player and g.Player.Character~=g.Character then
            if g.Part.Parent then g.Part:Destroy() end table.remove(self.groves,i)
        elseif now>=g.Next then
            g.Next=now+1
            if (root.Position-g.Position).Magnitude<=7 and not self.ctx.hotel:anyRoomAt(root.Position) then
                h.Health=math.min(h.MaxHealth,h.Health+g.Heal)
            end
        end
    end
end
function P:hit(rec,target,pos)
    self:burst(rec,pos)
    if rec.Ambient and rec.Player then return end -- harmless certification shot
    local cfg=rec.Spec
    if cfg.Grove then self:grove(rec,pos) end
    local candidates={}
    if target then candidates[target]=true end
    if cfg.Radius then
        for m,r in pairs(self.ctx.npcs.byModel) do
            if (r.Root.Position-pos).Magnitude<=cfg.Radius then candidates[m]=true end
        end
        for _,r in ipairs(self.ctx.staff and self.ctx.staff.staff or {}) do
            if (r.Root.Position-pos).Magnitude<=cfg.Radius then candidates[r.Model]=true end
        end
        if rec.Target then candidates[rec.Target]=true end
        if rec.Player and self.ctx.panels then
            for _,p in ipairs(Players:GetPlayers()) do
                if p.Character and self.ctx.panels:canPvP(rec.Character,p.Character) then candidates[p.Character]=true end
            end
        end
    end
    for m in pairs(candidates) do
        local h,root=self:eligible(rec,m)
        if h and (m==target or (root.Position-pos).Magnitude<=cfg.Radius and U.isClear(pos,root.Position,{m,rec.Character})) then
            if self.gear:damage(m,h,cfg.Damage,rec.Player,rec.Character) then
                if h.Health>0 and cfg.Freeze and self.ctx.ragdolls then
                    self.ctx.ragdolls:knockdown(m,cfg.Freeze)
                elseif h.Health>0 and cfg.Push and not root.Anchored then
                    local d=rec.Velocity
                    local flat=V(d.X,0,d.Z)
                    if flat.Magnitude>.05 then
                        -- Give the gust a brief physics window rather than
                        -- letting locomotion cancel the impulse immediately.
                        if self.ctx.ragdolls then self.ctx.ragdolls:knockdown(m,1) end
                        root:ApplyImpulse((flat.Unit*cfg.Push+V(0,11,0))*root.AssemblyMass)
                    end
                end
            end
        end
    end
end
-- Ignore invisible authored marker volumes and dropped props; collide with
-- actual map geometry/character body parts. Sweep every frame to avoid tunneling.
function P:trace(rec,delta)
    -- Runtime also contains NPCs, so do not exclude the runtime root.
    local excluded={rec.Character,rec.Part}
    for _=1,16 do
        local params=RaycastParams.new() params.FilterType=Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances=excluded params.IgnoreWater=true
        local hit=workspace:Raycast(rec.Position,delta,params)
        if not hit then return end
        local target=modelOf(hit.Instance)
        if target and self.ctx.specialNPCs and self.ctx.specialNPCs:dodge(target,rec.Character,rec.Velocity) then
            excluded[#excluded+1]=target
        elseif target and target:GetAttribute("WCE_VisualActor")~=true and target:GetAttribute("WCE_Corpse")~=true then
            -- Worn hats, long staffs and invisible accessory handles must
            -- not make meteors detonate above the actual body/floor.
            if (rec.Kind~="Meteor" and rec.Kind~="Icicle") or hit.Instance.Parent==target and hit.Instance.Name~="HumanoidRootPart" then return hit,target end
            excluded[#excluded+1]=hit.Instance
        else
            if hit.Instance==workspace.Terrain or hit.Instance:IsA("BasePart") and hit.Instance.CanCollide then return hit,nil end
            excluded[#excluded+1]=target or hit.Instance
        end
    end
end
function P.isCeiling(rec,hit,target)
    return rec.Kind=="Ice" and not target and rec.Velocity.Y>0 and hit.Normal.Y<-.65
        and hit.Instance:IsA("BasePart") and hit.Instance.Anchored and hit.Instance.CanCollide
end
function P:hangIcicle(rec,hit,now)
    local size=rec.Spec.Size
    -- Built-in transient ice wedge; no imported models or additional physics bodies.
    local height=math.clamp(size*3.4,1.9,4.6)
    rec.Part.Shape=Enum.PartType.Block
    rec.Part.Size=V(size*.8,height,size*.8)
    rec.Part.Material=Enum.Material.Ice
    local mesh=Instance.new("SpecialMesh") mesh.MeshType=Enum.MeshType.Wedge mesh.Parent=rec.Part
    local origin=hit.Position-V(0,.08+height/2,0)
    rec.Part.CFrame=CFrame.new(origin)*CFrame.Angles(math.pi,0,0)
    for _,obj in ipairs(rec.Part:GetChildren()) do if obj:IsA("Trail") or obj:IsA("Sparkles") then obj.Enabled=false end end
    rec.Kind="Icicle" rec.Position=origin-V(0,height/2,0) rec.Velocity=V(0,-8,0) rec.Gravity=workspace.Gravity
    rec.Distance=0 rec.Expires=now+5 rec.WaitUntil=now+(self.cfg.IcicleDelay or .55)
    rec.Spec=table.clone(rec.Spec) rec.Spec.Range=175
    -- Track the visual's point near the bottom so floor contact is visible.
    rec.IcicleTip=height/2
end
function P:tick(dt,now)
    if dt<=0 then return end
    self:tickGroves(now)
    for rec in pairs(self.records) do
        if not rec.Part.Parent or now>=rec.Expires then self:remove(rec)
        elseif not rec.WaitUntil or now>=rec.WaitUntil then
            local nextPos,nextVelocity=P.advance(rec.Position,rec.Velocity,rec.Gravity,dt)
            local delta=nextPos-rec.Position
            local remaining=rec.Spec.Range-rec.Distance
            local meteor=rec.Kind=="Meteor"
            if meteor then
                local horizontal=V(delta.X,0,delta.Z)
                if horizontal.Magnitude>=math.max(0,remaining) then
                    local flat=horizontal.Magnitude>.0001 and horizontal.Unit*math.max(0,remaining) or V(0,0,0)
                    delta=flat+V(0,delta.Y,0)
                    nextVelocity=V(0,nextVelocity.Y,0)
                end
            elseif delta.Magnitude>remaining and delta.Magnitude>0 then delta=delta.Unit*math.max(0,remaining) end
            local hit,target
            if delta.Magnitude>.001 then hit,target=self:trace(rec,delta) end
            if hit then
                if P.isCeiling(rec,hit,target) then
                    self:hangIcicle(rec,hit,now)
                else
                    self:remove(rec) self:hit(rec,target,hit.Position+hit.Normal*.04)
                end
            else
                rec.Distance+=(meteor and V(delta.X,0,delta.Z).Magnitude or delta.Magnitude)
                rec.Position+=delta rec.Velocity=nextVelocity
                if not meteor and rec.Distance>=rec.Spec.Range-.01 then
                    self:remove(rec)
                elseif delta.Magnitude>.001 then
                    local direction=rec.Velocity.Magnitude>.001 and rec.Velocity or delta
                    rec.Part.CFrame=rec.Kind=="Icicle" and CFrame.new(rec.Position+V(0,rec.IcicleTip or 0,0))*CFrame.Angles(math.pi,0,0) or CFrame.lookAt(rec.Position,rec.Position+direction)
                end
            end
        end
    end
end
return P
