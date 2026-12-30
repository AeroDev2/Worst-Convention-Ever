-- Bizarre convention emergencies | v0.10.0
local Players = game:GetService("Players")
local Debris=game:GetService("Debris")
local ServerStorage = game:GetService("ServerStorage")
local U = require(script.Parent.Util)
local A=require(script.Parent.AchievementData)
local Art=require(script.Parent.MerchantArt)
local Audio=require(script.Parent.EventAudio)
local FireProps=require(script.Parent.FireProps)
local Chaos = {}
Chaos.__index = Chaos

function Chaos.new(ctx)
    local self = setmetatable({ctx = ctx, rng = Random.new(), fires = {}, floods = {}, tools = {}, quakeUntil = 0}, Chaos)
    local c = ctx.config
    self.targets, self.floodZones = {}, {}
    self.targets=FireProps.targets(ctx)
    for _, part in ipairs(U.children(ctx.map.FloodZones)) do
        if part:IsA("BasePart") then table.insert(self.floodZones, part) else U.warn("Flood zone must be a BasePart: "..part.Name) end
    end
    for _, station in ipairs(U.children(ctx.map.ExtinguisherStations)) do
        if station:IsA("BasePart") then
            U.prompt(station, "Take extinguisher", "Emergency supplies", function(p) self:give(p) end, c.InteractionDistance)
        else U.warn("Extinguisher station must be a BasePart: "..station.Name) end
    end
    task.spawn(function()
        task.wait(c.Events.FirstDelay)
        while not ctx.profiles.closing do
            if #Players:GetPlayers()>0 then
                local ok,err=pcall(function() self:randomEvent() end)
                if not ok then U.warn("Chaos event recovered: "..tostring(err)) end
            end
            task.wait(self.rng:NextInteger(c.Events.MinDelay, c.Events.MaxDelay))
        end
    end)
    task.spawn(function()
        while not ctx.profiles.closing do
            task.wait(1)
            local ok,err=pcall(function() self:tick() end)
            if not ok then U.warn("Chaos tick recovered: "..tostring(err)) task.wait(3) end
        end
    end)
    return self
end

function Chaos:give(player)
    if not self.ctx.profiles:get(player) then return end
    local backpack = player:FindFirstChildOfClass("Backpack")
    if not backpack then return end
    local old = self.tools[player]
    if old and (old.Parent == player.Character or old.Parent == backpack) then
        self.ctx:notice(player, "You already have an extinguisher.") return
    end
    if old then old:Destroy() end
    local tool=Art.tool("Extinguisher")
    if not tool then
        self.ctx:notice(player,"The selected fire extinguisher asset is not installed.")
        return
    end
    tool.Name = "Fire Extinguisher"
    tool.ToolTip = "Equip and approach a fire"
    tool.RequiresHandle = true
    tool.CanBeDropped = false
    for _, child in ipairs(tool:GetDescendants()) do
        if child:IsA("BasePart") then child.Anchored = false child.CanCollide = false child.Massless = true end
    end
    self.tools[player] = tool
    tool.Parent = backpack
    tool.Activated:Connect(function()
        if self.tools[player]~=tool or tool.Parent~=player.Character then return end
        local root=U.root(player) if not root then return end
        local best,dist=nil,self.ctx.config.InteractionDistance+2
        for part in pairs(self.fires) do
            local d=(root.Position-part.Position).Magnitude
            if d<=dist and U.canInteract(player,part,self.ctx.config.InteractionDistance+2) then best,dist=part,d end
        end
        if best then self:extinguish(player,best) end
    end)
    self.ctx:notice(player, "Equip your extinguisher and approach a fire.")
end

function Chaos:fire(part)
    local c = self.ctx.config
    if self.ctx.hasArt and not self.ctx.hasArt("Extinguisher") then return false end
    if self.fires[part] or not part:IsDescendantOf(workspace) or not part.Anchored then return false end
    local n = 0
    for _ in pairs(self.fires) do n += 1 end
    if n >= c.Events.MaxFires then return false end
    local effect = Instance.new("Fire")
    effect.Name = "WCE_ChaosFire"
    effect.Size = math.clamp(part.Size.Magnitude, 4, 15)
    effect.Heat = 8
    effect.Parent = part
    local record = {Effect = effect, Expires = os.clock()+c.Events.FireDuration}
    self.fires[part] = record
    local smoke=Instance.new("Smoke")
    smoke.Name="WCE_ChaosSmoke" smoke.Size=math.clamp(part.Size.Magnitude*.7,2,10)
    smoke.Opacity=.3 smoke.RiseVelocity=4 smoke.Parent=part record.Smoke=smoke
    record.Sound=Audio.play(self.ctx,"Fire",part,c.Events.FireDuration+2,true)
    record.Prompt=U.prompt(part,"Extinguish","Unexplained fire",function(player) self:extinguish(player,part) end,c.InteractionDistance)
    return true
end

function Chaos:extinguish(player,part)
    local c=self.ctx.config
    local record=self.fires[part]
    if not record or record.Expires<=os.clock() or not U.canInteract(player,part,c.InteractionDistance+2) then return false end
    local data,tool=self.ctx.profiles:get(player),self.tools[player]
    if not data or not tool or tool.Parent~=player.Character then
        self.ctx:notice(player,"Equip a fire extinguisher first.") return false
    end
    -- Remove the record before any reward. Two clients cannot claim the same fire.
    self:clearFire(part)
    local handle=U.part(tool,"Handle")
    Audio.play(self.ctx,"Extinguish",handle,3)
    if handle then
        local puff=Instance.new("Smoke")
        puff.Name="WCE_ExtinguisherPuff" puff.Color=Color3.fromRGB(233,236,237)
        puff.Size=3 puff.Opacity=.35 puff.RiseVelocity=5 puff.Parent=handle
        Debris:AddItem(puff,1.4)
    end
    local reward=math.min(c.Events.ExtinguishReward,c.MaxMoney-data.Money)
    data.Money+=reward
    A.add(data,"FireOut",1)
    if self.ctx.attendance then self.ctx.attendance:touch(player) end
    self.ctx:state(player) self.ctx:notice(player,"Crisis mildly reduced. +$"..reward)
    return true
end

function Chaos:clearFire(part)
    local record = self.fires[part]
    if not record then return end
    self.fires[part] = nil
    record.Effect:Destroy()
    if record.Smoke then record.Smoke:Destroy() end
    Audio.stop(record.Sound)
    if record.Prompt then record.Prompt:Destroy() end
end

function Chaos:flood(zone)
    if self.floods[zone] or not zone:IsDescendantOf(workspace) then return false end
    local water = Instance.new("Part")
    water.Name = "WCE_FloodWater"
    water.Anchored, water.CanCollide, water.CanTouch, water.CanQuery = true, false, false, false
    water.Color = Color3.fromRGB(65,145,187)
    water.Material = Enum.Material.Glass
    water.Transparency = 0.55
    water.Size = Vector3.new(zone.Size.X, 0.1, zone.Size.Z)
    water.CFrame = zone.CFrame * CFrame.new(0, -zone.Size.Y/2+0.05, 0)
    water.Parent = self.ctx.runtime
    Audio.play(self.ctx,"Flood",water,self.ctx.config.Events.FloodDuration+1,true)
    self.floods[zone] = {Part = water, Start = os.clock(), Expires = os.clock()+self.ctx.config.Events.FloodDuration}
    return true
end

function Chaos:randomEvent()
    local options = {"Earthquake"}
    local fireCandidates, floodCandidates = {}, {}
    for _, p in ipairs(self.targets) do
        if p:IsDescendantOf(workspace) and not self.fires[p] then table.insert(fireCandidates,p) end
    end
    for _, p in ipairs(self.floodZones) do
        if p:IsDescendantOf(workspace) and not self.floods[p] then table.insert(floodCandidates,p) end
    end
    local active = 0
    for _ in pairs(self.fires) do active += 1 end
    if #fireCandidates > 0 and active < self.ctx.config.Events.MaxFires and (not self.ctx.hasArt or self.ctx.hasArt("Extinguisher")) then table.insert(options,"Fire") end
    if #floodCandidates > 0 then table.insert(options,"Flood") end
    if self.quakeUntil > os.clock() then
        for i,v in ipairs(options) do if v == "Earthquake" then table.remove(options,i) break end end
    end
    if #options == 0 then return end
    if #options>1 and self.LastEvent then
        for i,v in ipairs(options) do if v==self.LastEvent then table.remove(options,i) break end end
    end
    local kind = options[self.rng:NextInteger(1,#options)]
    self.LastEvent=kind
    if kind == "Fire" then
        if self:fire(fireCandidates[self.rng:NextInteger(1,#fireCandidates)]) then
            self.ctx:broadcast("Event", "Something is on fire. Management has no comment.")
        end
    elseif kind == "Flood" then
        if self:flood(floodCandidates[self.rng:NextInteger(1,#floodCandidates)]) then
            self.ctx:broadcast("Event", "Indoor water feature installed without permission.")
        end
    else
        self.quakeUntil = os.clock() + self.ctx.config.Events.EarthquakeDuration
        Audio.play(self.ctx,"Quake",nil,self.ctx.config.Events.EarthquakeDuration,true)
        self.ctx:broadcast("Event", "The building is experiencing emotional turbulence.")
    end
end

function Chaos:tick()
    local c, now = self.ctx.config.Events, os.clock()
    for part, record in pairs(self.fires) do
        if record.Expires <= now or not part:IsDescendantOf(workspace) then self:clearFire(part) end
    end
    for zone, record in pairs(self.floods) do
        if record.Expires <= now or not zone:IsDescendantOf(workspace) then
            record.Part:Destroy() self.floods[zone] = nil
        else
            local fraction = math.clamp((now-record.Start)/9, 0.02, 1)
            local height = math.max(0.1, fraction*zone.Size.Y)
            record.Part.Size = Vector3.new(zone.Size.X,height,zone.Size.Z)
            record.Part.CFrame = zone.CFrame*CFrame.new(0,-zone.Size.Y/2+height/2,0)
        end
    end
    for _, p in ipairs(Players:GetPlayers()) do
        local root, hum = U.root(p)
        if root and self.ctx.profiles:get(p) and not self.ctx.hotel:safe(p,root.Position) then
            for part in pairs(self.fires) do
                if (root.Position-part.Position).Magnitude <= c.FireRadius
                    and U.isClear(part.Position,root.Position,{part,p.Character}) then
                    hum:TakeDamage(c.FireDamage) break
                end
            end
            for _, record in pairs(self.floods) do
                if U.inside(record.Part,root.Position) then hum:TakeDamage(c.FloodDamage) break end
            end
            if self.quakeUntil > now and hum.FloorMaterial ~= Enum.Material.Air then
                -- Gentle, non-destructive physical jolt. No permanent changes to your map.
                local push = Vector3.new(self.rng:NextNumber(-1,1),0.12,self.rng:NextNumber(-1,1))
                root:ApplyImpulse(push*root.AssemblyMass*c.EarthquakeImpulse)
            end
        end
    end
end

function Chaos:remove(player)
    local tool = self.tools[player]
    if tool then tool:Destroy() end
    self.tools[player] = nil
end
return Chaos
