-- v1.1.33 | Entertainment panels use real attendees and merchandise.
-- Runtime props are transient. No external scripts, reserved server or new place.
local U=require(script.Parent.Util)
local Players=game:GetService("Players")
local V=Vector3.new
local A={}
local function live(r)
    return r and r.Model.Parent and r.Root.Parent and r.Hum.Health>0
end
local function here(panel,root)
    return root and (panel.Stage.Room and U.inside(panel.Stage.Room,root.Position)
        or not panel.Stage.Room and (root.Position-panel.Stage.Audience.Position).Magnitude<=panel.AudienceRadius)
end
local function playerLive(ctx,p,char)
    if p.Character~=char or not ctx.profiles:get(p) then return end
    return U.root(p)
end
local function itemOK(ctx,id)
    local i=ctx.config.Items[id]
    return i and i.GearKind and i.GearKind~="Pet" and not (i.EarlyReward or i.AttendanceReward or i.AvatarReplica or i.Tradeable==false)
        and (not ctx.assetReady or ctx.assetReady(i))
end
local function chooseNPC(ctx,r)
    local g=ctx.gear.npcs[r]
    local e=g and g.Tool
    if e and itemOK(ctx,e.Id) and (r.Owned[e.Id] or 0)>0 then return e.Id end
    local ids={}
    for id,count in pairs(r.Owned) do if count>0 and itemOK(ctx,id) then ids[#ids+1]=id end end
    table.sort(ids)
    return ids[1]
end
local function held(ctx,p)
    local g=ctx.gear.players[p]
    local e=g and ctx.gear:playerActive(g)
    local d=ctx.profiles:get(p)
    if d and e and itemOK(ctx,e.Id) and (d.Inventory[e.Id] or 0)>0 then return e.Id,d end
end
-- One-unit ring, including empty hands. Check all quantities before changing
-- any of them; existing cap, transferable stock only. No grants or economy mint.
function A.rotate(entries,cap)
    if #entries<2 then return false end
    for i,e in ipairs(entries) do
        local incoming=entries[(i-2)%#entries+1].Id
        if e.Id and (e.Stock[e.Id] or 0)<1 then return false end
        if incoming and incoming~=e.Id and (e.Stock[incoming] or 0)>=cap then return false end
        e.Incoming=incoming
    end
    for _,e in ipairs(entries) do
        if e.Id then local n=e.Stock[e.Id]-1 e.Stock[e.Id]=n>0 and n or nil end
        if e.Incoming then e.Stock[e.Incoming]=(e.Stock[e.Incoming] or 0)+1 end
    end
    return true
end
function A.offer(self,panel,p)
    local e=panel.Entertainment
    if not e or e.Kind~="Exchange" or not panel.Gathering or not here(panel,U.root(p))
        or U.isDown(p.Character) or p~=panel.Host and not panel.Attendees[p] then return end
    if e.Offers[p] then e.Offers[p]=nil self.ctx:notice(p,"Exchange cancelled. You keep your merchandise.") return end
    local id=held(self.ctx,p)
    if not id then self.ctx:notice(p,"Hold a usable item with actual sellable stock to opt in. Free equipment alone cannot be swapped.") return end
    e.Offers[p]={Id=id,Character=p.Character}
    self.ctx:notice(p,"Offered one "..self.ctx.config.Items[id].Name..". Keep it equipped until the exchange. Activate again to cancel.")
end
function A.prepare(self,panel)
    panel.Entertainment={Kind=panel.Topic.Challenge,Offers={},Roster={},People={},Next=0}
    if panel.Topic.Challenge=="Exchange" then
        local prompt=Instance.new("ProximityPrompt")
        prompt.Name="WCE_ExchangeOffer" prompt.ActionText="Offer / cancel held item"
        prompt.ObjectText="Thingamajig Exchange (one stock unit)" prompt.RequiresLineOfSight=false
        prompt.MaxActivationDistance=22 prompt.HoldDuration=.5 prompt.Parent=panel.Stage.Host
        panel.Entertainment.Prompt=prompt
        prompt.Triggered:Connect(function(p)
            local root=U.root(p)
            if panel.Stage.Active==panel and prompt.Parent and root and (root.Position-panel.Stage.Host.Position).Magnitude<=24 then A.offer(self,panel,p) end
        end)
    end
end
function A.membership(panel,p)
    local e=panel.Entertainment
    local member=e and e.People[p]
    return e and e.Phase=="Realm" and member and member.Return and p.Character==member.Char and U.root(p)~=nil
end
function A.combatMembership(panel,char)
    local e=panel.Entertainment
    if e and e.Kind=="Tomfoolery" and e.Phase=="Fight" then
        local p=Players:GetPlayerFromCharacter(char)
        local member=p and e.People[p]
        return member and member.Char==char and here(panel,U.root(p))
    end
    return false
end
local function liveRoster(self,panel)
    local e=panel.Entertainment
    for r in pairs(panel.NPCs) do
        if r.Panel==panel and (r.PanelArrived or e.Kind=="Door") and not table.find(e.Roster,r) and live(r) and not U.isDown(r.Model) and here(panel,r.Root) then
            e.Roster[#e.Roster+1]=r
            r.ChaosPanel=panel
        end
    end
    table.sort(e.Roster,function(a,b) return (a.PanelSeat or 0)<(b.PanelSeat or 0) end)
    local function add(p)
        local root=U.root(p)
        if not e.People[p] and root and here(panel,root) and not U.isDown(p.Character) and self.ctx.profiles:get(p)
            and (p~=panel.Host or p.Character==panel.Character) and (not self.hosts[p] or self.hosts[p]==panel) then
            e.People[p]={Char=p.Character}
        end
    end
    add(panel.Host)
    for p in pairs(panel.Attendees) do add(p) end
end
local function message(self,panel,phase,prompt,seconds)
    local e=panel.Entertainment
    e.Phase=phase e.Ends=workspace:GetServerTimeNow()+seconds e.Text=prompt
    panel.Deadline=e.Ends
    if (phase=="Fight" or phase=="Use" or phase=="Suction") and self.ctx.specialNPCs then self.ctx.specialNPCs:panelChaos(panel) end
    if panel.Host.Character==panel.Character and U.root(panel.Host) then
        self.ctx:send(panel.Host,"PanelRound",{Id=panel.Id,Topic=panel.Topic.Name,Round=1,Rounds=1,Failures=0,MaxFailures=0,
            Mode="Entertainment",Entertainment=true,Prompt=prompt,Deadline=e.Ends,NPCs=#e.Roster})
    end
    for p in pairs(e.People) do
        if p~=panel.Host then self.ctx:notice(p,prompt) end
    end
end
local function detach(self,panel,r)
    if r.Panel==panel then
        r.Panel=nil r.Seat=nil r.PanelSeat=nil r.PanelArrived=nil
        panel.NPCs[r]=nil self.ctx.npcs:stop(r)
    end
end
local function applyNPC(self,r,id)
    local g=self.ctx.gear.npcs[r]
    if g then
        if g.Tool then self.ctx.gear:clear(g,"Tool") end
        g.ReturnTool=nil
    end
    if id and live(r) and self.ctx.gear:ready(r,id) then
        if r.LastPurchase then r.LastPurchase[id]=os.clock() end
        self.ctx.gear:npcEquip(r,id)
    end
end
local function exchange(self,panel)
    local e,ctx=panel.Entertainment,self.ctx
    local entries,paired={},{}
    -- Explicitly consenting players swap one genuine unit with one NPC,
    -- never another player's account. Revalidate live stock and held item.
    for p,offer in pairs(e.Offers) do
        local member=e.People[p]
        local id,data=held(ctx,p)
        local done=false
        if member and member.Char==offer.Character and id==offer.Id then
            for _,r in ipairs(e.Roster) do
                local incoming=not paired[r] and live(r) and chooseNPC(ctx,r)
                if incoming and ctx.gear:ready(r,id) and A.rotate({{Stock=data.Inventory,Id=id},{Stock=r.Owned,Id=incoming}},ctx.config.MaxItemCount) then
                    paired[r]=true done=true
                    applyNPC(self,r,id)
                    ctx:state(p)
                    ctx.gear:take(p,incoming)
                    ctx:notice(p,"Exchanged "..ctx.config.Items[id].Name.." for "..ctx.config.Items[incoming].Name..".")
                    break
                end
            end
        end
        if not done then ctx:notice(p,"No valid exchange partner or your offered item changed. Nothing was taken.") end
    end
    for _,r in ipairs(e.Roster) do
        if live(r) and not paired[r] then entries[#entries+1]={NPC=r,Stock=r.Owned,Id=chooseNPC(ctx,r)} end
    end
    if A.rotate(entries,100) then
        for _,entry in ipairs(entries) do applyNPC(self,entry.NPC,entry.Incoming) end
    end
    -- Even a crowd with no weapons is willing to throw hands.
    for _,r in ipairs(e.Roster) do detach(self,panel,r) end
end
local function targets(self,panel,r,players)
    local e=panel.Entertainment local options={}
    for _,other in ipairs(e.Roster) do
        if other~=r and live(other) and (other.Root.Position-r.Root.Position).Magnitude<=85 then
            options[#options+1]={NPC=other}
        end
    end
    if players then
        for p,member in pairs(e.People) do
            local root=playerLive(self.ctx,p,member.Char)
            if root and here(panel,root) and (root.Position-r.Root.Position).Magnitude<=85 then
                options[#options+1]={Player=p,Char=member.Char}
            end
        end
    end
    return options
end
local function fight(self,panel,now,players)
    local e,n=panel.Entertainment,self.ctx.npcs
    for _,r in ipairs(e.Roster) do
        if live(r) and not U.isDown(r.Model) and not r.Rage then
            local list=targets(self,panel,r,players)
            if #list>0 then
                local t=list[self.rng:NextInteger(1,#list)]
                if t.NPC then n:beginNPCrage(r,t.NPC,now,70,"Tomfoolery")
                else n:beginRage(r,t.Player,t.Char,now,70,"Tomfoolery") end
            end
        end
    end
end
local function part(parent,name,size,cf,color,material,solid)
    local p=Instance.new("Part") p.Name=name p.Size=size p.CFrame=cf p.Color=color
    p.Material=material or Enum.Material.SmoothPlastic p.Anchored=true
    p.CanCollide=solid==true p.CanTouch=false p.CanQuery=solid==true p.Parent=parent
    return p
end
-- Temporary placeholder door: user can replace this prop by placing a Model
-- named Door in ServerStorage/WCEPanelAssets (pivot at door center).
local function door(self,panel)
    local e=panel.Entertainment local origin=panel.Stage.Host.CFrame
    local pos=origin.Position
    local toward=panel.Stage.Audience.Position-pos
    local flat=V(toward.X,0,toward.Z)
    if flat.Magnitude<.1 then flat=V(0,0,-1) end
    local cf=CFrame.lookAt(pos+V(0,.5,0),pos+V(0,.5,0)+flat)
    local folder=Instance.new("Model") folder.Name="WCE_DoorAppreciation_"..panel.Stage.Id folder.Parent=self.ctx.runtime e.Door=folder
    local root=game:GetService("ServerStorage"):FindFirstChild("WCEPanelAssets")
    local source=root and root:FindFirstChild("Door")
    if source and source:IsA("Model") and source.Archivable then
        local m=source:Clone()
        for _,o in ipairs(m:GetDescendants()) do
            if o:IsA("LuaSourceContainer") or o:IsA("ProximityPrompt") or o:IsA("ClickDetector") then o:Destroy()
            elseif o:IsA("BasePart") then o.Anchored=true o.CanCollide=false o.CanTouch=false o.CanQuery=false end
        end
        m:PivotTo(cf) m.Parent=folder e.Slab=m
    else
        local slab=Instance.new("Model") slab.Name="Temporary ordinary door" slab.Parent=folder
        slab.PrimaryPart=part(slab,"Door",V(3.2,6,.22),cf,Color3.fromRGB(107,75,58),Enum.Material.Wood,false)
        part(slab,"Handle",V(.2,.2,.3),cf*CFrame.new(1.15,-.15,-.24),Color3.fromRGB(174,163,128),Enum.Material.Metal,false)
        e.Slab=slab
    end
    e.DoorCF=cf
    -- Noncolliding luminous plane is hidden until the absurd reveal.
    e.Portal=part(folder,"Definitely not a door",V(3.1,5.9,.16),cf,Color3.fromRGB(132,70,255),Enum.Material.Neon,false)
    e.Portal.Transparency=1
end
local function realm(self,panel)
    local e=panel.Entertainment
    local center=V(panel.Stage.Host.Position.X,panel.Stage.Host.Position.Y-3, panel.Stage.Host.Position.Z+4000+panel.Stage.Id*180)
    local m=Instance.new("Model") m.Name="WCE_DoorDimension_"..panel.Stage.Id
    m.ModelStreamingMode=Enum.ModelStreamingMode.Persistent
    e.Realm=m e.Center=center e.Tiles={}
    -- Low-poly abstract placeholder arena, isolated from the convention. The
    -- floor stays solid; color telegraphs dangerous regions before a pulse.
    for x=-2,2 do for z=-2,2 do
        local color=(x+z)%2==0 and Color3.fromRGB(49,21,71) or Color3.fromRGB(70,35,100)
        local p=part(m,"Impossible floor",V(12,.8,12),CFrame.new(center+V(x*12,-.4,z*12)),color,nil,true)
        e.Tiles[#e.Tiles+1]={Part=p,Color=color}
    end end
    for _,o in ipairs({{V(62,8,1),V(0,4,30.5)},{V(62,8,1),V(0,4,-30.5)},{V(1,8,62),V(30.5,4,0)},{V(1,8,62),V(-30.5,4,0)}}) do
        local wall=part(m,"Boundary",o[1],CFrame.new(center+o[2]),Color3.fromRGB(100,48,145),Enum.Material.Neon,true) wall.Transparency=.8
    end
    for i=1,8 do
        local angle=i*math.pi/4
        part(m,"Floating impossible architecture",V(2,10,2),CFrame.new(center+V(math.cos(angle)*23,15+ i%3*4,math.sin(angle)*23))*CFrame.Angles(i*.45,i*.7,i*.3),
            Color3.fromHSV(i/8,.65,.9),Enum.Material.Neon,false)
    end
    m.Parent=self.ctx.runtime
end
local function pivot(model,root,cf)
    -- Move the real root to a known safe point, preserving model pivot offset.
    local hum=model:FindFirstChildOfClass("Humanoid")
    if hum and hum.SeatPart then
        local seat=hum.SeatPart
        local weld=seat:FindFirstChild("SeatWeld")
        if weld and weld:IsA("Weld") and weld.Part0==seat and weld.Part1 and weld.Part1:IsDescendantOf(model) then weld:Destroy() end
        hum.Sit=false
    end
    model:PivotTo(cf*root.CFrame:ToObjectSpace(model:GetPivot()))
    root.AssemblyLinearVelocity=V(0,0,0) root.AssemblyAngularVelocity=V(0,0,0)
end
local function enter(self,panel)
    local e=panel.Entertainment local i=0
    local function place(model,root,member)
        member.Return=member.Origin or root.CFrame
        i+=1
        local angle=i*2.39996 local radius=math.min(22,4+math.sqrt(i)*3)
        pivot(model,root,CFrame.new(e.Center+V(math.cos(angle)*radius,4,math.sin(angle)*radius)))
    end
    for p,member in pairs(e.People) do
        local root=playerLive(self.ctx,p,member.Char)
        if root and here(panel,root) then place(member.Char,root,member) else e.People[p]=nil end
    end
    for _,r in ipairs(e.Roster) do
        if live(r) and here(panel,r.Root) then
            r.PanelDimension=panel r.RealmReturn=r.RealmOrigin or r.Root.CFrame
            if r.Hum.SeatPart then self.ctx.npcs:leaveSeat(r,os.clock()) end
            self.ctx.npcs:stop(r) self.ctx.npcs.nav:forget(r)
            place(r.Model,r.Root,{})
        end
    end
    if e.Door then e.Door:Destroy() e.Door=nil end
    e.NextPulse=workspace:GetServerTimeNow()+2
end
local function pulse(self,panel,t)
    local e=panel.Entertainment
    if t>=e.NextPulse and not e.Danger then
        local danger={}
        for _,tile in ipairs(e.Tiles) do
            if self.rng:NextNumber()<.45 then
                danger[#danger+1]=tile tile.Part.Color=Color3.fromRGB(255,108,47)
                tile.Part.Material=Enum.Material.Neon
            end
        end
        if #danger==#e.Tiles then
            local spare=table.remove(danger) spare.Part.Color=spare.Color spare.Part.Material=Enum.Material.SmoothPlastic
        end
        e.Danger=danger e.Impact=t+1.6
        for _,r in ipairs(e.Roster) do
            if live(r) and r.PanelDimension==panel and not U.isDown(r.Model) then
                local best,dist
                for _,tile in ipairs(e.Tiles) do
                    if not table.find(danger,tile) then
                        local d=(r.Root.Position-tile.Part.Position).Magnitude
                        if not dist or d<dist then best,dist=tile,d end
                    end
                end
                if best then r.Hum:MoveTo(best.Part.Position+V(0,1,0)) end
            end
        end
    elseif e.Danger and t>=e.Impact then
        local function hit(root,hum)
            for _,tile in ipairs(e.Danger) do
                local pos=tile.Part.Position local d=root.Position-pos
                if math.abs(d.X)<=6 and math.abs(d.Z)<=6 and d.Y<8 then hum:TakeDamage(24) break end
            end
        end
        for p,member in pairs(e.People) do
            local root,hum=playerLive(self.ctx,p,member.Char)
            if root and member.Return and (root.Position-e.Center).Magnitude<90 then hit(root,hum) end
        end
        for _,r in ipairs(e.Roster) do if live(r) and r.PanelDimension==panel then hit(r.Root,r.Hum) end end
        for _,tile in ipairs(e.Danger) do tile.Part.Color=tile.Color tile.Part.Material=Enum.Material.SmoothPlastic end
        e.Danger=nil e.NextPulse=t+2.1
    end
end
function A.begin(self,panel)
    local e=panel.Entertainment
    if e.Prompt then e.Prompt:Destroy() e.Prompt=nil end
    liveRoster(self,panel)
    self.ctx.npcs:reactPanel(panel,e.Kind~="Door")
    if e.Kind=="Tomfoolery" then message(self,panel,"Cheer","Everyone cheers. For absolutely no reason.",2.5)
    elseif e.Kind=="Exchange" then message(self,panel,"Exchange","The exchange is underway. Stand well back.",2.5)
    elseif e.Kind=="RageBait" then message(self,panel,"Lesson","Lesson one: tell someone their badge is wrong.",5)
    elseif e.Kind=="Door" then
        door(self,panel)
        message(self,panel,"Boo","It is literally just a door. The audience is not impressed.",3.5)
    end
end
function A.tick(self,panel,t,now)
    local e=panel.Entertainment
    if not e.HostReleased and (panel.Host.Character~=panel.Character or not U.root(panel.Host)) then
        e.HostReleased=true self.ctx:send(panel.Host,"PanelEnded",panel.Id)
    end
    if e.Phase=="Fight" then
        if now>=e.Next then
            e.Next=now+1.3
            local alive=0
            for _,r in ipairs(e.Roster) do if live(r) then alive+=1 end end
            for p,m in pairs(e.People) do if here(panel,playerLive(self.ctx,p,m.Char)) then alive+=1 end end
            if alive<=1 then self:finish(panel,true,"Tomfoolery has run out of competitors.") return end
            fight(self,panel,now,true)
        end
    elseif e.Phase=="Use" then
        if now>=e.Next then
            e.Next=now+.65
            for _,r in ipairs(e.Roster) do
                if live(r) and not r.Rage and not U.isDown(r.Model) and now>=(r.ExchangeAt or 0) then
                    r.ExchangeAt=now+self.rng:NextNumber(2,4)
                    local g=self.ctx.gear.npcs[r]
                    if g and g.Tool then
                        -- Pick an arbitrary direction/nearby attendee, not a
                        -- scripted hit. Existing gear damage handles accidents.
                        local options=targets(self,panel,r,false)
                        local choice=#options>0 and options[self.rng:NextInteger(1,#options)]
                        local goal=choice and choice.NPC.Root.Position or r.Root.Position+V(1,0,0)
                        local flat=V(goal.X-r.Root.Position.X,0,goal.Z-r.Root.Position.Z)
                        if flat.Magnitude>.1 then r.Root.CFrame=CFrame.lookAt(r.Root.Position,r.Root.Position+flat) end
                        self.ctx.gear:use(g,nil,true,goal)
                    else
                        local list=targets(self,panel,r,false)
                        if #list>0 then self.ctx.npcs:beginNPCrage(r,list[self.rng:NextInteger(1,#list)].NPC,now,28,"Thingamajig confusion") end
                    end
                end
            end
        end
    elseif e.Phase=="Suction" then
        -- Short, collision-checked pull, not an explosive body force.
        local pos=e.DoorCF.Position
        local function pull(model,root)
            local d=pos-root.Position
            local flat=V(d.X,0,d.Z)
            if flat.Magnitude>3 then
                local goal=root.Position+flat.Unit*math.min(3.5,flat.Magnitude-2)
                if U.isClear(root.Position,goal,{model,e.Door}) then pivot(model,root,CFrame.new(goal)*root.CFrame.Rotation) end
            end
        end
        for p,m in pairs(e.People) do local root=playerLive(self.ctx,p,m.Char) if root and here(panel,root) then pull(m.Char,root) end end
        for _,r in ipairs(e.Roster) do if live(r) and here(panel,r.Root) then pull(r.Model,r.Root) end end
    elseif e.Phase=="Realm" then
        pulse(self,panel,t)
        -- If somehow displaced outside the sealed arena, return this character
        -- early rather than trapping or teleporting the next respawn.
        for p,m in pairs(e.People) do
            local root=playerLive(self.ctx,p,m.Char)
            if root and m.Return and (root.Position-e.Center).Magnitude>100 then
                pivot(m.Char,root,m.Return) m.Return=nil
            end
        end
    end
    if t<e.Ends then return end
    if e.Phase=="Cheer" then
        for _,r in ipairs(e.Roster) do detach(self,panel,r) end
        message(self,panel,"Fight","Tomfoolery has begun. Fight each other!",55)
        fight(self,panel,now,true)
    elseif e.Phase=="Exchange" then
        exchange(self,panel)
        message(self,panel,"Use","Everyone immediately starts using their merchandise. What could go wrong?",25)
    elseif e.Phase=="Lesson" then
        liveRoster(self,panel)
        for _,r in ipairs(e.Roster) do
            if live(r) then r.RageBaitAt=now+self.rng:NextNumber(4,12) end
        end
        for p,m in pairs(e.People) do
            if here(panel,playerLive(self.ctx,p,m.Char)) then
                p:SetAttribute("WCE_RageBaitTrained",true)
                self.ctx:notice(p,"Rage bait unlocked for this visit. Approach an attendee to provoke them.")
            end
        end
        self:finish(panel,true,"Certified nuisance training complete.")
    elseif e.Phase=="Boo" then
        liveRoster(self,panel)
        for p,m in pairs(e.People) do local root=playerLive(self.ctx,p,m.Char) if root then m.Origin=root.CFrame end end
        for _,r in ipairs(e.Roster) do if live(r) then r.RealmOrigin=r.Root.CFrame end end
        local cf=e.DoorCF
        local opened=cf*CFrame.new(-1.6,0,0)*CFrame.Angles(0,math.rad(100),0)*CFrame.new(1.6,0,0)
        if e.Slab:IsA("Model") then e.Slab:PivotTo(opened) else e.Slab.CFrame=opened end
        e.Portal.Transparency=.12
        local light=Instance.new("PointLight") light.Color=e.Portal.Color light.Range=18 light.Brightness=3 light.Parent=e.Portal
        local spark=Instance.new("Sparkles") spark.SparkleColor=e.Portal.Color spark.Parent=e.Portal
        realm(self,panel)
        message(self,panel,"Suction","The door is pulling everyone in!",2.5)
    elseif e.Phase=="Suction" then
        liveRoster(self,panel)
        enter(self,panel)
        message(self,panel,"Realm","Survive the impossible dimension. Move off the glowing tiles!",30)
    elseif e.Phase=="Realm" then
        local m=e.People[panel.Host]
        local survived=m and m.Return and playerLive(self.ctx,panel.Host,m.Char)~=nil
        self:finish(panel,survived==true,"The door has returned the survivors.")
    else
        self:finish(panel,true,"The panel concluded with an unreasonable amount of chaos.")
    end
end
function A.clean(self,panel)
    local e=panel.Entertainment if not e or e.Cleaned then return end
    e.Cleaned=true
    for p,m in pairs(e.People) do
        local root=playerLive(self.ctx,p,m.Char)
        if root and m.Return then
            local ok,err=pcall(pivot,m.Char,root,m.Return)
            if not ok then
                U.warn("Door return: "..tostring(err))
                pcall(pivot,m.Char,root,panel.Stage.Host.CFrame+V(0,3,0))
            end
            m.Return=nil
        end
    end
    for _,r in ipairs(e.Roster) do
        if r.ChaosPanel==panel then r.ChaosPanel=nil end
        r.RealmOrigin=nil
        if r.PanelDimension==panel then
            r.PanelDimension=nil
            if live(r) and r.RealmReturn then pcall(pivot,r.Model,r.Root,r.RealmReturn) end
            r.RealmReturn=nil self.ctx.npcs.nav:forget(r)
        end
    end
    if e.Prompt then e.Prompt:Destroy() e.Prompt=nil end
    if e.Door then e.Door:Destroy() e.Door=nil end
    if e.Realm then e.Realm:Destroy() e.Realm=nil end
end
return A
