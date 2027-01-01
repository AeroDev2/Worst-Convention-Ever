-- WCE v1.1.8 | R6 native default; optional best-effort session rig selection.
-- Never write Humanoid.RigType on a live character or manufacture a custom avatar.
local U=require(script.Parent.Util)
local R={}
R.__index=R
local function parts(p)
    local char=p.Character
    local hum=char and char:FindFirstChildOfClass("Humanoid")
    local root=char and char:FindFirstChild("HumanoidRootPart")
    return char,hum,root
end
local function height(hum,char,root)
    local offset=hum.HipHeight+root.Size.Y/2
    if hum.RigType==Enum.HumanoidRigType.R6 then
        local leg=char:FindFirstChild("Left Leg")
        if leg and leg:IsA("BasePart") then offset+=leg.Size.Y end
    end
    return math.clamp(offset,1,10)
end
function R.new(ctx)
    return setmetatable({ctx=ctx,players={}},R)
end
function R:status(p,s,msg)
    local _,h=parts(p)
    local remaining=math.max(0,(self.ctx.config.RigSwitchCooldown or 10)-(os.clock()-s.Last))
    self.ctx:send(p,"RigStatus",{Rig=h and h.RigType.Name,Busy=s.Busy==true,Remaining=remaining})
    if msg then self.ctx:notice(p,msg) end
end
function R:allowed(p,automatic)
    local char,hum,root=parts(p)
    if not self.ctx.profiles:get(p) or not char or not hum or not root or hum.Health<=0 or U.isDown(char) then return false end
    if self.ctx.panels and self.ctx.panels:inDimension(p) then return false,"Return from the dimension first." end
    if not automatic then
        if hum.Sit or hum.SeatPart or hum.FloorMaterial==Enum.Material.Air then
            return false,"Wait until you are back on the floor and out of your seat."
        end
        if (self.ctx.jobs and self.ctx.jobs.shifts[p]) or (self.ctx.panels and self.ctx.panels.hosts[p]) or
            (self.ctx.machines and self.ctx.machines.attempts[p]) then return false,"Finish your current activity first." end
    end
    return true
end
function R:switch(p,s,wanted,automatic)
    if self.players[p]~=s or s.Busy then return end
    local allowed,reason=self:allowed(p,automatic)
    if not allowed then
        if automatic then s.Preferred=nil end
        self:status(p,s,reason or "Your character is not ready to switch rigs.")
        return
    end
    local char,h,root=parts(p)
    if h.RigType.Name==wanted then self:status(p,s) return end
    s.Busy=true s.Last=os.clock() self:status(p,s)
    local previous=root.CFrame local health=h.Health local oldHeight=height(h,char,root)
    local velocity=root.AssemblyLinearVelocity
    -- Capture the final position at removal so walking during the yielding
    -- avatar load does not rewind the player to the button-click position.
    local connection=p.CharacterRemoving:Connect(function(old)
        if old==char and root.Parent and h.Health>0 then
            previous=root.CFrame health=h.Health velocity=root.AssemblyLinearVelocity
            oldHeight=height(h,char,root)
        end
    end)
    local ok,err=pcall(function()
        assert(p:HasAppearanceLoaded(),"Character appearance is not loaded")
        local starter=game:GetService("StarterPlayer")
        assert(not starter:FindFirstChild("StarterCharacter") and starter.LoadCharacterAppearance,
            "A fixed StarterCharacter or disabled avatar appearance prevents rig switching")
        assert(p.Character==char and h.Health>0,"Character changed before switch")
        -- Dedicated engine API uses the player's native avatar, not a copied
        -- current description (which could accidentally bake in game clothes).
        p:LoadCharacterWithAvatarRulesAsync({AvatarRules={AvatarBodyRules={AvatarType=Enum.GameAvatarType[wanted]}}})
    end)
    connection:Disconnect()
    if self.players[p]~=s then return end
    local new,nh,nr=parts(p)
    local changed=new and new~=char and nh and nr
    if changed and nh.Health>0 then
        -- Preserve the old floor contact, facing and health even if the
        -- experience overrides the requested rig. Do not heal or teleport.
        local target=previous+CFrame.new(0,height(nh,new,nr)-oldHeight,0).Position
        local moved=pcall(function()
            new:PivotTo(target*nr.CFrame:ToObjectSpace(new:GetPivot()))
            nh.Health=math.min(health,nh.MaxHealth)
            local horizontal=Vector3.new(velocity.X,0,velocity.Z)
            local limit=math.max(16,nh.WalkSpeed*1.5)
            if horizontal.Magnitude>limit then horizontal=horizontal.Unit*limit end
            nr.AssemblyLinearVelocity=horizontal
            nr.AssemblyAngularVelocity=Vector3.zero
            if self.ctx.ragdolls then self.ctx.ragdolls:resetFall(new) end
            -- A rig change is not a fresh survival life or immunity reward.
            if not automatic then for _,obj in ipairs(new:GetChildren()) do if obj:IsA("ForceField") then obj:Destroy() end end end
        end)
        if not moved then warn("[WCE Rig] Could not restore character position") end
    end
    local success=ok and changed and nh.RigType.Name==wanted
    s.Busy=false
    if success then
        s.Preferred=wanted
        if not automatic then s.ManualPreference=true end
        self:status(p,s,not automatic and ("Avatar switched to "..wanted..".") or nil)
    else
        s.Preferred=nil
        warn("[WCE Rig] Request "..wanted.." not applied: "..tostring(err or "experience avatar settings override request"))
        self:status(p,s,"This experience could not switch to "..wanted..". Your actual rig is unchanged or shown on the button.")
    end
end
function R:watch(p)
    if self.players[p] then return end
    local default=self.ctx.config and self.ctx.config.DefaultRig or "R6"
    local s={Last=-math.huge,Busy=false,Preferred=default}
    self.players[p]=s
    local function appeared(char)
        if s.Busy or not s.Preferred then return end
        local h=char:FindFirstChildOfClass("Humanoid")
        if h and h.RigType.Name~=s.Preferred then
            -- The place's Avatar Settings control the first spawn. Do not
            -- reload automatically just because the default is misconfigured.
            if not s.ManualPreference then
                if not s.DefaultWarning then
                    s.DefaultWarning=true
                    warn("[WCE Rig] Set Avatar Settings > avatar type to "..default.." in Studio for native default spawns.")
                end
                self:status(p,s)
                return
            end
            task.defer(function()
                if self.players[p]==s and p.Character==char and not s.Busy and s.Preferred then self:switch(p,s,s.Preferred,true) end
            end)
        end
    end
    s.Connection=p.CharacterAppearanceLoaded:Connect(appeared)
    if p.Character and p:HasAppearanceLoaded() then appeared(p.Character) end
end
function R:request(p,wanted)
    if wanted~="R6" and wanted~="R15" then return end
    local s=self.players[p]
    if not s then return end
    if s.Busy then self:status(p,s) return end
    local left=math.ceil(math.max(0,(self.ctx.config.RigSwitchCooldown or 10)-(os.clock()-s.Last)))
    if left>0 then self:status(p,s,"Wait "..left.." second"..(left==1 and "" or "s").." before switching rigs again.") return end
    self:switch(p,s,wanted,false)
end
function R:remove(p)
    local s=self.players[p] self.players[p]=nil
    if s and s.Connection then s.Connection:Disconnect() end
end
return R