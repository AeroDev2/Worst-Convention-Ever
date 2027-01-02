-- Convention staff AI, curfew, closed areas and misconduct | Crowd Repair v1.0.1
local Players = game:GetService("Players")
local Nav=require(script.Parent.CrowdNavigation)
local T=require(script.Parent.CrowdTuning)
local U = require(script.Parent.Util)
local Staff = {}
Staff.__index = Staff

function Staff.new(ctx)
    local self = setmetatable({ctx = ctx, staff = {}, zones = {}, misconduct = {}, nav=Nav.get(ctx), NextCheck=0, Violators={}}, Staff)
    local c = ctx.config
    for _, part in ipairs(U.children(ctx.map.DealerZones)) do
        if part:IsA("BasePart") then
            local open, close = part:GetAttribute("OpenHour"), part:GetAttribute("CloseHour")
            if type(open) ~= "number" or open < 0 or open >= 24 then open = c.DealerOpen end
            if type(close) ~= "number" or close < 0 or close >= 24 then close = c.DealerClose end
            table.insert(self.zones,{Part = part, Open = open, Close = close})
        else U.warn("Closed-area zone must be a BasePart: "..part.Name) end
    end
    for _, part in ipairs(U.children(ctx.map.MisconductTriggers)) do
        if part:IsA("BasePart") then
            U.prompt(part, "Absolutely do not press", part.Name, function(p)
                if ctx.profiles:get(p) then self:report(p,"Pressing an obviously forbidden button") end
            end,c.InteractionDistance)
        end
    end
    for _, model in ipairs(U.children(ctx.map.Staff)) do
        if #self.staff >= c.Staff.MaxStaff then U.warn("Staff cap reached; remaining NPCs ignored.") break end
        self:register(model)

    end
    task.spawn(function()
        while not ctx.profiles.closing do
            task.wait(T.MoveTick)
            local ok,err=pcall(function() self:tick() end)
            if not ok and os.clock()>=(self.WarnAt or 0) then self.WarnAt=os.clock()+20 U.warn("Staff update: "..tostring(err)) end
        end
    end)
    return self
end

-- Exact requested visor. The text is printed on the visor face, not a floating tag.
function Staff:uniform(model,hum)
    if model:FindFirstChild("WCE_StaffVisor") then return end
    local source=require(script.Parent.ExactAssets).template("StaffVisor")
    if not source then return end
    local accessory=source:Clone() accessory.Name="WCE_StaffVisor"
    local handle=accessory:FindFirstChild("Handle")
    local head=U.part(model,"Head")
    if not handle or not head then accessory:Destroy() return end
    local ok=pcall(function() hum:AddAccessory(accessory) end)
    if not ok or not handle:FindFirstChild("AccessoryWeld") then
        local attachment=handle:FindFirstChild("HatAttachment") or handle:FindFirstChildWhichIsA("Attachment")
        if not attachment then accessory:Destroy() return end
        local headAttachment=head:FindFirstChild(attachment.Name)
        local at=headAttachment and headAttachment:IsA("Attachment") and headAttachment.CFrame or CFrame.new(0,head.Size.Y/2,0)
        accessory.Parent=model
        handle.CFrame=head.CFrame*at*attachment.CFrame:Inverse()
        local weld=Instance.new("Weld") weld.Name="AccessoryWeld"
        weld.Part0=head weld.Part1=handle weld.C0=at weld.C1=attachment.CFrame weld.Parent=handle
    end
    local gui=Instance.new("SurfaceGui") gui.Name="StaffPrint"
    gui.Adornee=handle
    local face=source:GetAttribute("WCE_PrintFace")
    local chosen=Enum.NormalId.Front
    if type(face)=="string" then
        for _,value in ipairs(Enum.NormalId:GetEnumItems()) do if value.Name==face then chosen=value break end end
    end
    gui.Face=chosen gui.CanvasSize=Vector2.new(240,70)
    gui.LightInfluence=0 gui.AlwaysOnTop=false gui.MaxDistance=45 gui.Parent=handle
    local text=Instance.new("TextLabel") text.Size=UDim2.fromScale(1,1)
    text.BackgroundTransparency=1 text.Text="STAFF" text.Font=Enum.Font.GothamBlack
    text.TextColor3=Color3.fromRGB(230,230,255) text.TextStrokeColor3=Color3.fromRGB(30,0,30) text.TextStrokeTransparency=.4 text.TextScaled=true text.Parent=gui
end

-- Same registration for authored staff and the optional single runtime fallback.
function Staff:register(model)
    local ctx,c=self.ctx,self.ctx.config
    if #self.staff>=c.Staff.MaxStaff then return nil end
    for _,npc in ipairs(self.staff) do if npc.Model==model then return npc end end
    local hum = model:FindFirstChildOfClass("Humanoid")
        local root = U.part(model,"HumanoidRootPart")
        if model:IsA("Model") and hum and root then
            pcall(function() root:SetNetworkOwner(nil) end)
            U.scaleNPCHealth(hum,c.AttendeeCombat.HealthMultiplier)
            local npc = {Model = model, Hum = hum, Root = root, Home = root.Position, AttackAt = 0,
                PathAt = 0, Index = 1, Generation = 0, PatrolIndex = 1, Patrol = {}}
            local route = ctx.map.StaffPatrols:FindFirstChild(tostring(model:GetAttribute("PatrolId") or model.Name))
            if route then
                for _, marker in ipairs(route:GetChildren()) do
                    if marker:IsA("BasePart") and self.nav:markerAllowed(marker) and self.nav:allows(npc,marker.Position) then table.insert(npc.Patrol,marker) end
                end
                table.sort(npc.Patrol,function(a,b) return a.Name < b.Name end)
            end
            table.insert(self.staff,npc)
            if ctx.identity then ctx.identity:markNPC(model,"Staff") end
            local visorOK,visorErr=pcall(self.uniform,self,model,hum)
            if not visorOK then U.warn("Staff visor: "..tostring(visorErr)) end
            hum.WalkSpeed = c.Staff.WalkSpeed
            return npc
        else U.warn("Staff NPC needs Humanoid and HumanoidRootPart: "..model.Name) end
    return nil
end

function Staff:report(player, reason, duration)
    if not self.ctx.profiles:get(player) or (self.ctx.monetization and self.ctx.monetization:isStaff(player)) then return end
    self.misconduct[player] = {Reason = tostring(reason), Until = os.clock()+(duration or self.ctx.config.Staff.MisconductDuration)}
    self.ctx:notice(player, "Staff are unhappy: " .. tostring(reason))
end

function Staff:violation(player, root)
    if self.ctx.panels and self.ctx.panels:inDimension(player) then return nil end
    if self.ctx.monetization and self.ctx.monetization:isStaff(player) then return nil end
    if self.ctx.hotel:safe(player,root.Position) then return nil end
    local c,hour = self.ctx.config,self.ctx.hour
    local record = self.misconduct[player]
    if record then
        if record.Until > os.clock() then return record.Reason end
        self.misconduct[player] = nil
    end
    if U.hourIn(hour,c.CurfewStart,c.CurfewEnd) then return "Out after curfew" end
    for _, zone in ipairs(self.zones) do
        if U.inside(zone.Part,root.Position) and not U.hourIn(hour,zone.Open,zone.Close) then
            return "Trespassing after closing"
        end
    end
    return nil
end

function Staff:walk(npc,goal,targetChar)
    return self.nav:walk(npc,goal,targetChar~=nil,3,targetChar)
end

function Staff:tick()
    local c = self.ctx.config.Staff
    local now=os.clock()
    if now>=self.NextCheck then
        self.NextCheck=now+c.CheckInterval
        local violators = {}
        for _, player in ipairs(Players:GetPlayers()) do
        local root, hum = U.root(player)
        if root and self.ctx.profiles:get(player) and self:violation(player,root) then
            violators[player] = {Root=root,Hum=hum}
        end
        end
        self.Violators=violators
    end
    local violators=self.Violators
    for _, npc in ipairs(self.staff) do
        if not npc.Model:IsDescendantOf(workspace) or npc.Hum.Health <= 0 or U.isDown(npc.Model) then self.nav:stop(npc) continue end
        -- Physical backup to the target filter: even a staff rig that slips
        -- through a wall is returned to the hall of an occupied private room.
        local private=self.ctx.hotel:privateRoomAt(npc.Root.Position)
        if private and private.Outside:IsDescendantOf(workspace) then
            npc.Root.AssemblyLinearVelocity=Vector3.zero
            npc.Root.AssemblyAngularVelocity=Vector3.zero
            npc.Model:PivotTo(private.Outside.CFrame*npc.Root.CFrame:ToObjectSpace(npc.Model:GetPivot()))
            npc.Target=nil self.nav:stop(npc)
            continue
        end
        local target = npc.Target
        local info = target and violators[target]
        if not info or not info.Root:IsDescendantOf(workspace) or not self.nav:allows(npc,info.Root.Position) or not self:violation(target,info.Root) or (npc.Root.Position-info.Root.Position).Magnitude > c.LoseDistance then
            target, info = nil,nil
            local best = c.SightDistance
            for player, candidate in pairs(violators) do
                local d = (npc.Root.Position-candidate.Root.Position).Magnitude
                if d < best and candidate.Root:IsDescendantOf(workspace) and self.nav:allows(npc,candidate.Root.Position) and self:violation(player,candidate.Root) then best,target,info = d,player,candidate end
            end
        end
        if target ~= npc.Target then
            self.nav:stop(npc)
            npc.Target = target
            if target then self.ctx:notice(target,"Convention staff have noticed you. Run.") end
        end
        if target and info then
            npc.Hum.WalkSpeed = c.ChaseSpeed
            local distance = (npc.Root.Position-info.Root.Position).Magnitude
            if distance <= c.AttackDistance and U.isClear(npc.Root.Position,info.Root.Position,{npc.Model,target.Character}) then
                self.nav:stop(npc)
                if os.clock() >= npc.AttackAt then
                    npc.AttackAt = os.clock()+c.AttackCooldown
                    if self.ctx.punch then
                        self.ctx.punch:npcPunch(npc,target,c.AttackDamage,c.AttackDistance,function()
                            return npc.Target==target and self:violation(target,info.Root)~=nil
                        end)
                    else info.Hum:TakeDamage(c.AttackDamage) end
                end
            elseif self:walk(npc,info.Root.Position,target.Character)=="Failed" then self.nav:stop(npc) end
        else
            npc.Hum.WalkSpeed = c.WalkSpeed
            local goal = npc.Home
            if #npc.Patrol > 0 then
                local marker = npc.Patrol[npc.PatrolIndex]
                if not self.nav:markerAllowed(marker) or not self.nav:allows(npc,marker.Position) or Nav.near(npc.Root.Position,marker.Position,3) then
                    npc.PatrolIndex = npc.PatrolIndex % #npc.Patrol + 1
                    self.nav:stop(npc)
                    marker = npc.Patrol[npc.PatrolIndex]
                end
                if self.nav:markerAllowed(marker) and self.nav:allows(npc,marker.Position) then goal = marker.Position end
            end
            if self:walk(npc,goal,nil)=="Failed" then
                self.nav:stop(npc)
                if #npc.Patrol>0 then npc.PatrolIndex=npc.PatrolIndex%#npc.Patrol+1 end
            end
        end
    end
end
function Staff:remove(player)
    self.misconduct[player] = nil
end
return Staff
