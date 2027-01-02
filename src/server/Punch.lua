-- WCE v1.1.10 | native Fists hotbar tool, authoritative single-target melee.
local Players=game:GetService("Players")
local U=require(script.Parent.Util)
local Audio=require(script.Parent.EventAudio)
local Anim=require(script.Parent.PunchAnimations)
local P={}
P.__index=P
function P.new(ctx)
    return setmetatable({ctx=ctx,cfg=ctx.config.Punch,players={},anim=Anim.new(ctx.config.Punch)},P)
end
-- The candidate list comes only from the actual server player/crowd/staff
-- registries, never from a client target, Touched events, or an inserted prop.
function P.selectTarget(origin,facing,candidates,cfg,visible)
    local flat=Vector3.new(facing.X,0,facing.Z)
    if flat.Magnitude<.05 then return end
    local forward=flat.Unit
    local best,dist
    for _,target in ipairs(candidates) do
        local d=target.Root.Position-origin
        local planar=Vector3.new(d.X,0,d.Z)
        local length=d.Magnitude
        if math.abs(d.Y)<=cfg.VerticalRange and length<=cfg.Range and planar.Magnitude>.05
            and forward:Dot(planar.Unit)>=cfg.MinDot and (not dist or length<dist)
            and visible(target) then best,dist=target,length end
    end
    return best
end
function P:active(player,r,tool,char)
    local ctx=self.ctx
    if not self.cfg.Enabled or self.players[player]~=r or r.Tool~=tool
        or player.Character~=char or tool.Parent~=char or not ctx.profiles:get(player) then return end
    if ctx.conventionEvents and not ctx.conventionEvents:allowPunch(char) then return end
    local root,hum=U.root(player)
    if not root or not root:IsDescendantOf(workspace) or U.isDown(char) or hum.Sit
        or ctx.hotel:anyRoomAt(root.Position) or (ctx.rigs and ctx.rigs.players[player] and ctx.rigs.players[player].Busy) then return end
    -- Never accidentally damage somebody while operating an active minigame.
    if (ctx.jobs and ctx.jobs.shifts[player]) or (ctx.panels and ctx.panels:blocksEquipment(player))
        or (ctx.machines and ctx.machines.attempts[player]) then return end
    return root,hum
end
function P:findTarget(player,root,char)
    local ctx=self.ctx
    local candidates,seen={},{}
    local function add(model,hum,part,targetPlayer)
        if not model or model==char or seen[model] or not hum or hum.Health<=0 or not part
            or not model:IsDescendantOf(workspace) or not part:IsDescendantOf(model) or part.Anchored
            or (part.Position-root.Position).Magnitude>self.cfg.Range or U.isDown(model) or model:GetAttribute("WCE_Corpse")==true
            or model:GetAttribute("WCE_VisualActor")==true or model:GetAttribute("WCE_NPCRole")=="Tutorial"
            or ctx.hotel:anyRoomAt(part.Position) then return end
        if ctx.conventionEvents and ctx.conventionEvents:policy(char,model)==false then return end
        seen[model]=true candidates[#candidates+1]={Model=model,Hum=hum,Root=part,Player=targetPlayer}
    end
    for _,other in ipairs(Players:GetPlayers()) do
        if other~=player and ctx.profiles:get(other) then
            local part,h=U.root(other) add(other.Character,h,part,other)
        end
    end
    for _,record in ipairs(ctx.npcs and ctx.npcs.records or {}) do
        if not record.Fixed then add(record.Model,record.Hum,record.Root) end
    end
    for _,record in pairs(ctx.npcs and ctx.npcs.events or {}) do
        add(record.Model,record.Hum,record.Root)
    end
    for _,record in ipairs(ctx.staff and ctx.staff.staff or {}) do
        add(record.Model,record.Hum,record.Root)
    end
    for _,record in ipairs(ctx.specialNPCs and ctx.specialNPCs.records or {}) do
        add(record.Model,record.Hum,record.Root)
    end
    return P.selectTarget(root.Position,root.CFrame.LookVector,candidates,self.cfg,function(target)
        return U.isClear(root.Position,target.Root.Position,{char,target.Model})
    end)
end
function P:attack(player,r,tool)
    local char=player.Character
    if not char or not self:active(player,r,tool,char) then return false end
    local now=os.clock()
    if now-(r.Last or -math.huge)<self.cfg.Cooldown then return false end
    r.Last=now
    if self.ctx.send then self.ctx:send(player,"CombatShot",{}) end
    self.anim:play(char,"Punch",function() return self:active(player,r,tool,char)~=nil end)
    -- Recheck live position/facing after the windup; walking is allowed and
    -- a target can walk out of reach. Exactly one strike, not an overlap loop.
    task.delay(self.cfg.Windup,function()
        local ok,err=pcall(function()
            local root=self:active(player,r,tool,char)
            if not root then return end
            local target=self:findTarget(player,root,char)
            if not target then return end
            if self.ctx.specialNPCs and self.ctx.specialNPCs:punchContact(target.Model,player,char) then return end
            local damage=target.Player and self.cfg.PlayerDamage or self.cfg.NPCDamage
            if target.Player and self.ctx.panels and self.ctx.panels:canPvP(char,target.Model) then damage=self.cfg.NPCDamage end
            local event=self.ctx.conventionEvents
            local verdict=event and event:policy(char,target.Model)
            if verdict~=nil then
                if verdict then self.ctx.gear:damage(target.Model,target.Hum,self.cfg.NPCDamage,player,char) Audio.play(self.ctx,"Punch",target.Root,2) end
                return
            end
            if damage>0 and self.ctx.gear and self.ctx.gear.damage then
                if self.ctx.gear:damage(target.Model,target.Hum,damage,player,char) then
                    Audio.play(self.ctx,"Punch",target.Root,2)
                end
                return
            end
            local before=target.Hum.Health
            if damage>0 then target.Hum:TakeDamage(damage) end
            if target.Hum.Health<before and self.ctx.specialNPCs then self.ctx.specialNPCs:observeFight(target.Model,char) end
            -- No forced stagger/velocity/knockdown. A nonlethal hit still
            -- gets a visible partial-weight reaction and positional thud.
            if target.Hum.Health>0 then self.anim:play(target.Model,"Hit") end
            Audio.play(self.ctx,"Punch",target.Root,2)
            -- Staff do not police fights. Only the actual victim retaliates.
            if target.Hum.Health<before and target.Hum.Health>0 and not target.Player and self.ctx.npcs then
                self.ctx.npcs:provoked(target.Model,player,char)
            end
        end)
        if not ok then U.warn("Punch contact recovered: "..tostring(err)) end
    end)
    return true
end
-- One swing request, no cursor target or client-provided hit/damage. The
-- client sends another request while held; a missing release cannot loop
-- indefinitely on the server. The tool identity also rejects stale requests.
function P:request(player,tool)
    local r=self.players[player]
    if not r or not r.Tool or tool~=r.Tool then return false end
    return self:attack(player,r,tool)
end
function P:react(model)
    if model then self.anim:play(model,"Hit") end
end
-- Normal attendee/panel anger and rule-enforcing staff share the same
-- unarmed animation and contact check. Face once per swing, not each frame.
function P:npcPunch(npc,target,damage,range,guard)
    local char=target.Character
    local function valid(skipLOS)
        if guard and not guard() then return end
        if self.ctx.conventionEvents and self.ctx.conventionEvents:policy(npc.Model,char)==false then return end
        if not npc.Model:IsDescendantOf(workspace) or npc.Hum.Health<=0 or npc.Hum.Sit
            or npc.Root.Anchored or U.isDown(npc.Model) or target.Character~=char
            or self.ctx.hotel:anyRoomAt(npc.Root.Position) then return end
        local root,hum=U.root(target)
        if not root or U.isDown(char) or self.ctx.hotel:anyRoomAt(root.Position)
            or (root.Position-npc.Root.Position).Magnitude>range
            or not skipLOS and not U.isClear(npc.Root.Position,root.Position,{npc.Model,char}) then return end
        return root,hum
    end
    local root=valid()
    if not root then return false end
    local pos=npc.Root.Position
    local face=Vector3.new(root.Position.X,pos.Y,root.Position.Z)
    if (face-pos).Magnitude>.1 then npc.Root.CFrame=CFrame.lookAt(pos,face) end
    self.anim:play(npc.Model,"Punch",function() return valid()~=nil end)
    task.delay(self.cfg.Windup,function()
        local ok,err=pcall(function()
            local registry=self.ctx.npcs
            local hit,hum=valid(registry and registry.actor~=nil)
            if not hit then return end
            local victim=char
            if registry and registry.actor then
                -- A bystander stepping into a swing can take the hit instead.
                local options={{Model=char,Root=hit,Hum=hum}}
                for model,other in pairs(registry.byModel) do
                    if model~=npc.Model and model~=char and not other.Fixed
                        and not (self.ctx.conventionEvents and self.ctx.conventionEvents:policy(npc.Model,model)==false) and registry:alive(other)
                        and not U.isDown(model) and not self.ctx.hotel:anyRoomAt(other.Root.Position) then
                        options[#options+1]={Model=model,Root=other.Root,Hum=other.Hum}
                    end
                end
                local selected=P.selectTarget(npc.Root.Position,npc.Root.CFrame.LookVector,options,
                    {Range=range,VerticalRange=self.cfg.VerticalRange,MinDot=self.cfg.MinDot},function(t)
                        return U.isClear(npc.Root.Position,t.Root.Position,{npc.Model,t.Model})
                    end)
                if not selected then return end
                victim,hit,hum=selected.Model,selected.Root,selected.Hum
            end
            if self.ctx.gear and self.ctx.gear.damage then
                self.ctx.gear:damage(victim,hum,damage,nil,npc.Model)
            else
                if damage>0 then hum:TakeDamage(damage) end
                if hum.Health>0 then self:react(victim) end
            end
            Audio.play(self.ctx,"Punch",hit,2)
        end)
        if not ok then U.warn("NPC punch recovered: "..tostring(err)) end
    end)
    return true
end
function P:clearTool(r)
    if r.Unequipped then r.Unequipped:Disconnect() r.Unequipped=nil end
    if r.Character then self.anim:stop(r.Character,"Punch") end
    if r.Tool then r.Tool:Destroy() r.Tool=nil end
    r.Character=nil
end
function P:give(player,r,char)
    if self.players[player]~=r or player.Character~=char or not self.cfg.Enabled then return end
    local backpack=player:FindFirstChildOfClass("Backpack") or player:WaitForChild("Backpack",8)
    if self.players[player]~=r or player.Character~=char or not backpack or not backpack:IsA("Backpack") then return end
    if r.Tool and r.Character==char and (r.Tool.Parent==char or r.Tool.Parent==backpack) then return end
    self:clearTool(r)
    local tool=Instance.new("Tool")
    tool.Name="Fists" tool.ToolTip="Hold attack to punch • face your target"
    tool.RequiresHandle=false tool.CanBeDropped=false
    tool:SetAttribute("WCE_Fists",true)
    r.Tool=tool r.Character=char
    r.Unequipped=tool.Unequipped:Connect(function() self.anim:stop(char,"Punch") end)
    tool.Parent=backpack
    -- Warm the player's clips asynchronously without delaying the profile/UI.
    self.anim:prepare(char)
end
function P:join(player)
    if not self.cfg.Enabled or self.players[player] then return end
    local r={} self.players[player]=r
    local function schedule(char)
        if not char then return end
        task.defer(function()
            local ok,err=pcall(self.give,self,player,r,char)
            if not ok then U.warn("Fists setup recovered: "..tostring(err)) end
        end)
    end
    r.Connections={
        player.CharacterAdded:Connect(schedule),
        player.CharacterRemoving:Connect(function(char) if r.Character==char then self:clearTool(r) end end),
        player.CharacterAppearanceLoaded:Connect(function(char)
            if self.players[player]==r and player.Character==char then self.anim:prepare(char) end
        end),
        -- Backpack replacement on respawn or a native rig switch is normal.
        player.ChildAdded:Connect(function(child) if child:IsA("Backpack") then schedule(player.Character) end end),
    }
    schedule(player.Character)
end
function P:remove(player)
    local r=self.players[player] if not r then return end
    self.players[player]=nil
    for _,c in ipairs(r.Connections) do c:Disconnect() end
    self:clearTool(r)
end
return P
