-- Small, non-damaging scene director; separate from disasters | v0.10.0
local Players=game:GetService("Players")
local RS=game:GetService("ReplicatedStorage")
local U=require(script.Parent.Util)
local D=require(script.Parent.ArrivalData)
local Actors=require(script.Parent.Actors)
local Mobiles=require(script.Parent.EventMobiles)
local Audio=require(script.Parent.EventAudio)
local M={}
M.__index=M
local messages={Outfit="An attendee has committed several fashion crimes.",Chase="A wizard has made a tactical withdrawal.",Spill="A vending machine has abandoned its business model."}
local function points(folder,limit)
    local list={}
    local used={}
    for _,p in ipairs(U.children(folder)) do
        if p:IsA("BasePart") and not used[p.Name] then used[p.Name]=true table.insert(list,p) end
    end
    table.sort(list,function(a,b) return a.Name<b.Name end)
    while #list>limit do table.remove(list) end
    return list
end
function M.new(ctx)
    local self=setmetatable({ctx=ctx,cfg=ctx.config.MiniEvents,rng=Random.new(),sites={},active={},joined={},nextRandom=0,wasFew=nil},M)
    if not self.cfg.Enabled then return self end
    self.mobiles=Mobiles.new(ctx)
    local nodes=U.children(ctx.map.MiniEvents)
    for _,machine in ipairs(U.children(ctx.map.Machines)) do
        if machine:GetAttribute("WCE_SpillEnabled")==true then table.insert(nodes,machine) end
    end
    for _,node in ipairs(nodes) do
        if #self.sites>=self.cfg.MaxSites then break end
        if node:IsA("Model") then
            local kind=node:GetAttribute("WCE_SpillEnabled")==true and "Spill" or node:GetAttribute("EventType")
            local site={Model=node,Kind=kind,Last=-math.huge}
            if kind=="Chase" or kind=="Outfit" then
                site.Markers=points(node:FindFirstChild("Route"),16)
                site.Start=site.Markers[1]
            elseif kind=="Spill" then
                site.Start=U.part(node,"Source") or U.part(node:FindFirstChild("SpillSource",true))
                site.Markers=points(node:FindFirstChild("Drops"),6)
                if site.Start and site.Start:GetAttribute("WCE_EditMarker")==true then site.Start.Transparency=1 end
                for _,mark in ipairs(site.Markers) do if mark:GetAttribute("WCE_EditMarker")==true then mark.Transparency=1 end end
                if #site.Markers==0 then site.Start=nil end
            end
            local valid=site.Start~=nil and not ctx.hotel:anyRoomAt(site.Start.Position)
            if valid then
                for _,p in ipairs(site.Markers) do
                    if ctx.hotel:anyRoomAt(p.Position) or (kind=="Spill" and (p.Position-site.Start.Position).Magnitude>20) then valid=false break end
                end
            end
            if valid then table.insert(self.sites,site)
            else U.warn("Invalid mini-event site (type, route/drops, distance, or private room): "..node.Name) end
        end
    end
    for _,kind in ipairs(D.EventKinds) do
        local found=false for _,s in ipairs(self.sites) do if s.Kind==kind then found=true break end end
        if not found then U.warn("No valid "..kind.." mini-event site; add one to WCEMap/MiniEvents.") end
    end
    task.spawn(function()
        while not ctx.profiles.closing do
            task.wait(self.cfg.ActorTick)
            -- A broken optional art scene does not kill the scheduler.
            local ok,err=pcall(function() self:step(os.clock()) end)
            if not ok then U.warn("Mini-event director recovered: "..tostring(err)) task.wait(2) end
        end
        for _,scene in pairs(self.active) do self:finish(scene,os.clock()) end
    end)
    return self
end
function M:join(p) self.joined[p]=os.clock() end
function M:remove(p) self.joined[p]=nil end
function M:visible(p,pos,exclude)
    local root=U.root(p)
    if not root or self.ctx.hotel:anyRoomAt(root.Position) or (root.Position-pos).Magnitude>self.cfg.ViewRadius then return false end
    return U.isClear(root.Position,pos,{p.Character,exclude})
end
function M:siteFor(p,kind,t)
    local root=U.root(p)
    if not root or self.ctx.hotel:anyRoomAt(root.Position) then return nil end
    local candidates={}
    local running={} for _,scene in pairs(self.active) do running[scene.Kind]=true end
    for _,site in ipairs(self.sites) do
        if (not kind or site.Kind==kind) and not running[site.Kind] and not self.active[site] and site.Start:IsDescendantOf(workspace)
            and site.Model:IsDescendantOf(workspace) and t-site.Last>=self.cfg.SiteCooldown then
            local d=(root.Position-site.Start.Position).Magnitude
            if d<=self.cfg.ViewRadius then table.insert(candidates,{Site=site,Distance=d}) end
        end
    end
    table.sort(candidates,function(a,b) return a.Distance<b.Distance end)
    -- Bound LOS work even when the map has many possible sites.
    for i=1,math.min(#candidates,4) do
        local site=candidates[i].Site
        if site.Kind~="Spill" or self:visible(p,site.Start.Position+Vector3.new(0,1,0),site.Model) then return site end
    end
    return nil
end
function M:pickup(scene,drop,p)
    local d=self.ctx.profiles:get(p)
    if scene.Ended or os.clock()>=scene.Expires or drop.Claimed or not drop.Ready or not d
        or not U.canInteract(p,drop.Part,self.ctx.config.InteractionDistance+2) then return end
    if not D.spill(d,self.ctx.config,drop.Item,os.time()) then
        self.ctx:notice(p,"One spill souvenir per minute, if you have room in your inventory.") return
    end
    drop.Claimed=true
    drop.Part:Destroy()
    if drop.Visual then drop.Visual:Destroy() end
    self.ctx:state(p)
    if self.ctx.gear and self.ctx.config.Items[drop.Item].GearKind then self.ctx.gear:take(p,drop.Item) end
    self.ctx:notice(p,"Recovered: "..self.ctx.config.Items[drop.Item].Name)
    if self.ctx.attendance then self.ctx.attendance:touch(p) end
end
function M:makeSpill(scene)
    local items={}
    for _,id in ipairs(self.cfg.SpillItems) do
        local item=self.ctx.config.Items[id]
        if item and (not self.ctx.assetReady or self.ctx.assetReady(item)) and not item.Permit and not (item.EarlyReward or item.AttendanceReward or item.AvatarReplica) then table.insert(items,id) end
    end
    if #items==0 then return false end
    for i,marker in ipairs(scene.Site.Markers) do
        if i>math.min(self.cfg.SpillCount,6) then break end
        local id=items[self.rng:NextInteger(1,#items)]
        local item=self.ctx.config.Items[id]
        local assets=RS.WCE:FindFirstChild("Assets")
        local products=assets and assets:FindFirstChild("MachineProducts")
        local template=products and products:FindFirstChild(item.Template)
        -- Exact soda required, never substitute a colored block.
        if not template or not template.Archivable or not (template:IsA("Model") or template:IsA("BasePart"))
            or item.AssetId and template:GetAttribute("WCE_SourceAssetId")~=item.AssetId then continue end
        local p=Instance.new("Part")
        p.Name="Spilled_"..id p.Size=Vector3.new(0.55,0.85,0.55) p.Anchored=true
        p.CanCollide=false p.CanTouch=false p.CanQuery=false
        p.Transparency=1
        p.CFrame=scene.Site.Start.CFrame p.Parent=scene.Folder
        local drop={Part=p,Item=id,Start=scene.Site.Start.Position,Landing=marker.Position+Vector3.new(0,0.45,0),
            Delay=(i-1)*0.2,Ready=false,Claimed=false}
        if template and template.Archivable and (template:IsA("Model") or template:IsA("BasePart")) then
            local visual=template:Clone()
            if visual then
                Actors.sanitize(visual,true)
                if visual:IsA("BasePart") then visual.Anchored=true visual.CanCollide=false visual.CanTouch=false visual.CanQuery=false end
                visual:PivotTo(p.CFrame) visual.Parent=scene.Folder p.Transparency=1 drop.Visual=visual
            end
        end
        if not drop.Visual then p:Destroy() continue end
        drop.Prompt=U.prompt(p,"Recover merchandise",item.Name,function(player) self:pickup(scene,drop,player) end,self.ctx.config.InteractionDistance)
        drop.Prompt.Enabled=false
        table.insert(scene.Drops,drop)
    end
    if #scene.Drops==0 then return false end
    scene.Expires=scene.Start+self.cfg.SpillLifetime
    Audio.play(self.ctx,"Spill",scene.Site.Start,5)
    return true
end
function M:start(site,t)
    if self.active[site] then return false end
    local count=0
    for _,scene in pairs(self.active) do
        if scene.Kind==site.Kind then return false end
        count+=1
    end
    if count>=self.cfg.MaxActive then return false end
    local folder=Instance.new("Folder") folder.Name="WCE_Mini_"..site.Kind folder.Parent=self.ctx.runtime
    local scene={Site=site,Kind=site.Kind,Folder=folder,Start=t,Drops={},Actors={},Expires=t+30}
    self.active[site]=scene
    local ok,started=pcall(function()
        if site.Kind=="Spill" then return self:makeSpill(scene) end
        return self.mobiles:start(scene)
    end)
    if not ok or not started then
        self:finish(scene,t)
        if not ok then U.warn("Mini-event could not start: "..tostring(started)) end
        -- No hidden, clear spawn: defer rather than pop into view.
        scene.Site.Last=t-self.cfg.SiteCooldown+8
        return false
    end
    return true
end
function M:finish(scene,t)
    self.active[scene.Site]=nil scene.Site.Last=t scene.Ended=true
    if scene.Kind~="Spill" then self.mobiles:finish(scene) end
    if scene.Folder.Parent then scene.Folder:Destroy() end
end
function M:animate(scene,t)
    local elapsed=math.max(0,t-scene.Start)
    if scene.Kind=="Spill" then
        for _,drop in ipairs(scene.Drops) do
            if not drop.Claimed and not drop.Ready and drop.Part.Parent then
                local f=math.clamp((elapsed-drop.Delay)/0.8,0,1)
                local pos=drop.Start:Lerp(drop.Landing,f)+Vector3.new(0,math.sin(f*math.pi)*1.8,0)
                local cf=CFrame.new(pos)*CFrame.Angles(f*math.pi,0.8*f,0)
                drop.Part.CFrame=cf
                if drop.Visual and drop.Visual.Parent then drop.Visual:PivotTo(cf) end
                if f>=1 then drop.Ready=true drop.Prompt.Enabled=true Audio.play(self.ctx,"Spill",drop.Part,2) end
            end
        end
    else return self.mobiles:tick(scene,t)
    end
end
function M:seen(p,scene)
    if scene.Kind=="Spill" then return self:visible(p,scene.Site.Start.Position,scene.Site.Model) end
    for _,actor in ipairs(scene.Actors) do
        if actor.Model.Parent and self:visible(p,actor.Root.Position,actor.Model) then return true end
    end
    return false
end
function M:schedule(t)
    local count=0 for _ in pairs(self.active) do count+=1 end
    if count>=self.cfg.MaxActive then return end
    local players={}
    for _,p in ipairs(Players:GetPlayers()) do
        if self.joined[p] and self.ctx.profiles:get(p) and U.root(p) then table.insert(players,p) end
    end
    if #players==0 then self.nextRandom=0 self.wasFew=nil return end
    -- Oldest awaiting account first; each available introductory scene has its own timer.
    table.sort(players,function(a,b) return self.joined[a]<self.joined[b] end)
    local scan=math.min(#players,8)
    for offset=1,scan do
        local index=((self.scanCursor or 0)+offset-1)%#players+1
        local p=players[index]
        local d=self.ctx.profiles:get(p)
        if d then
            for _,kind in ipairs(D.EventKinds) do
                if not d.Guide.Seen[kind] and t-self.joined[p]>=(self.cfg.IntroDelay[kind] or 2) then
                    local running=false for _,scene in pairs(self.active) do if scene.Kind==kind then running=true break end end
                    if not running then
                        local site=self:siteFor(p,kind,t)
                        if site and self:start(site,t) then self.scanCursor=index return end
                    end
                end
            end
        end
    end
    self.scanCursor=((self.scanCursor or 0)+scan)%#players
    local lo,hi=D.interval(self.cfg,#players)
    local few=#players<=self.cfg.FewPlayers
    if self.wasFew~=few or self.nextRandom==0 then
        self.nextRandom=t+self.rng:NextInteger(lo,hi) self.wasFew=few return
    end
    if t>=self.nextRandom then
        self.nextRandom=t+self.rng:NextInteger(lo,hi)
        local p=players[self.rng:NextInteger(1,#players)]
        local kind=D.EventKinds[self.rng:NextInteger(1,#D.EventKinds)]
        local site=self:siteFor(p,kind,t) or self:siteFor(p,nil,t)
        if site then self:start(site,t) end
    end
end
function M:step(t)
    for _,scene in pairs(self.active) do
        if (scene.Kind=="Spill" and t>=scene.Expires) or not scene.Site.Start:IsDescendantOf(workspace) then self:finish(scene,t)
        else
            local ok,finished=pcall(function() return self:animate(scene,t) end)
            if not ok or finished then self:finish(scene,t) if not ok then U.warn("Mini-event movement failed: "..tostring(finished)) end end
        end
    end
    if t<(self.nextCheck or 0) then return end
    self.nextCheck=t+0.5
    for _,scene in pairs(self.active) do
        scene.Witnesses=scene.Witnesses or {}
        for p in pairs(self.joined) do
            if not scene.Witnesses[p.UserId] and self.ctx.profiles:get(p) and self:seen(p,scene) then
                scene.Witnesses[p.UserId]=true
                local d=self.ctx.profiles:get(p)
                -- Record independently of optional tutorial being enabled/accepted.
                if d and D.observe(d,scene.Kind) and self.ctx.welcome then self.ctx.welcome:checkEvent(p,d) end
                self.ctx:send(p,"Announcement",messages[scene.Kind])
            end
        end
    end
    self:schedule(t)
end
return M