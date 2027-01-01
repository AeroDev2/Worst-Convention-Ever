-- v1.1.35.1 | Server-owned convention calendar and two bounded world events.
local Players=game:GetService("Players")
local U=require(script.Parent.Util)
local Art=require(script.Parent.MerchantArt)
local Actors=require(script.Parent.Actors)
local Anim=require(script.Parent.CrowdAnimation)
local Rules=require(script.Parent.ConventionEventRules)
local Sites=require(script.Parent.ConventionEventSites)
local A={}
A.__index=A
local V=Vector3.new
local WHITE=Color3.fromRGB(230,230,255)
local DARK=Color3.fromRGB(30,0,30)
local OFF=Color3.fromRGB(60,55,78)
local ON=Color3.fromRGB(109,255,163)
local TEAM={Color3.fromRGB(235,116,105),Color3.fromRGB(105,165,255)}
local TITLES=Rules.Names
function A.new(ctx)
    -- Construction is deliberately inert. No tasks, geometry or models until
    -- an explicit test or opt-in scheduling after a confirmed account.
    return setmetatable({ctx=ctx,cfg=ctx.config.ConventionEvents,active=nil,byModel={},byPlayer={},used={},rng=Random.new()},A)
end
function A:hasReadyPlayer()
    for _,p in ipairs(Players:GetPlayers()) do
        local ticket=self.ctx.joinTickets[p]
        if ticket and ticket.Confirmed and self.ctx.readyPlayers[p] and self.ctx.profiles:get(p) then return true end
    end
    return false
end
function A:start(automatic)
    if automatic then self.Automatic=true end
    if self.Running then return end
    self.Running=true
    task.spawn(function()
        while not self.ctx.profiles.closing and (self.Automatic or self.active) do
            task.wait(self.active and .2 or 1)
            if self.ctx.profiles.closing then break end
            -- A test cancellation is consumed by the same worker that owns
            -- registration and teardown, never from a competing invocation.
            local ok,err=pcall(function()
                local cancel=self.CancelRequested
                self.CancelRequested=nil
                if cancel and cancel==self.active then self:finish(nil,nil,true)
                else self:tick(os.clock()) end
            end)
            if not ok then
                U.warn("Convention event recovered: "..tostring(err))
                pcall(self.finish,self,nil,nil,true)
                task.wait(2)
            end
        end
        if self.active then pcall(self.finish,self,nil,nil,true) end
        self.CancelRequested=nil
        self.Running=false
    end)
end
function A:announce(key,line)
    if self.ctx.specialNPCs then self.ctx.specialNPCs:eventAnnouncement(key,line)
    else self.ctx:announce("Venue Owner: "..line) end
end
function A:calendar(p)
    local hour=self.ctx.hourAbsolute or self.ctx.hour
    local e=self.active
    local snapshot=Rules.calendar(self.cfg,hour,self.Automatic)
    snapshot.SiteIssue=self.SiteIssue
    if e then
        local member=self.byPlayer[p]
        snapshot.Active={Id=e.Id,Name=TITLES[e.Kind],Phase=e.Phase,Hour=e.Slot.Hour,
            Remaining=math.max(0,math.ceil((e.Ends or os.clock())-os.clock())),
            Location=e.Site.Name,Queue=#e.Queue,Capacity=#e.Site.Spots,Queued=e.Queued[p]==true,
            Joined=member~=nil and not member.Out,Round=e.Round or 0}
    end
    self.ctx:send(p,"ConventionCalendar",snapshot)
end
function A:publish()
    for _,p in ipairs(Players:GetPlayers()) do if self.ctx.profiles:get(p) then self:calendar(p) end end
end
function A:status(row,title,detail)
    if row.Player and (row.StatusTitle~=title or row.StatusDetail~=detail) then
        row.StatusTitle=title row.StatusDetail=detail
        self.ctx:send(row.Player,"ConventionStatus",{Title=title,Detail=detail})
    end
end
function A:clearStatus(p) self.ctx:send(p,"ConventionStatus",false) end
function A:busy(p)
    local r=self.byPlayer[p]
    return r~=nil and not r.Out
end
function A:policy(source,target)
    local e=self.active
    if not e then return nil end
    local a,b=self.byModel[source],self.byModel[target]
    local result=Rules.contact(a,b,e.Phase)
    if result and (not self:present(a) or not self:present(b)) then return false end
    return result
end
function A:allowPunch(model)
    local row=self.byModel[model]
    return not row or not row.Out and self.active and self.active.Phase=="Battle"
end
function A:validLoan(player,entry,char)
    local row=self.byPlayer[player]
    return row and not row.Out and row.Model==char and row.Weapon==entry.Id and self.active and self.active.Phase=="Battle"
        and self:present(row)
end
function A:allowUse(model,entry)
    local r=self.byModel[model]
    if not r then return not entry.EventLoan end
    return not r.Out and self.active and self.active.Phase=="Battle" and r.Weapon==entry.Id
        and (r.Player==nil or entry.EventLoan==true) and self:present(r)
end
function A:eligible(p)
    local ctx=self.ctx
    local root,hum=U.root(p)
    local ticket=ctx.joinTickets[p]
    if not ticket or not ticket.Confirmed or not root or not hum or U.isDown(p.Character)
        or not ctx.profiles:get(p) or not ctx.readyPlayers[p] or ctx.hotel:anyRoomAt(root.Position) then return false end
    if ctx.jobs and ctx.jobs.shifts[p] or ctx.machines and ctx.machines.attempts[p]
        or ctx.panels and (ctx.panels.hosts[p] or ctx.panels:inDimension(p))
        or ctx.rigs and ctx.rigs.players[p] and ctx.rigs.players[p].Busy then return false end
    return true
end
function A:join(p,id)
    local e=self.active
    if not e or e.Id~=id or e.Phase~="Signup" or not self:eligible(p) then return false end
    local root=U.root(p)
    if (root.Position-e.Site.Center).Magnitude>self.cfg.JoinRadius or math.abs(root.Position.Y-e.Site.Center.Y)>8 then
        self.ctx:notice(p,"Meet the Venue Owner in the main area to enter.") return false
    end
    if e.Queued[p] then return true end
    if #e.Queue>=#e.Site.Spots then self.ctx:notice(p,"All player places are reserved.") return false end
    e.Queue[#e.Queue+1]=p e.Queued[p]=true self.ctx:notice(p,"You're registered. Stay in the main area until the event begins.")
    self:publish()
    return true
end
function A:leave(p,id,quiet)
    local e=self.active if not e or id and id~=e.Id then return end
    if e.Queued[p] then
        e.Queued[p]=nil
        for i=#e.Queue,1,-1 do if e.Queue[i]==p then table.remove(e.Queue,i) end end
    end
    local row=self.byPlayer[p]
    if row then self:eliminate(row) end
    if not quiet then self.ctx:notice(p,"You left the convention event.") self:publish() end
end
function A:present(row)
    local e=self.active
    return e and row and not row.Out and row.Model.Parent and row.Hum.Health>0 and row.Root.Parent
        and (not row.Player or row.Player.Character==row.Model and self.ctx.profiles:get(row.Player)~=nil)
        and Sites.inside(e.Site,row.Root.Position,2)
end
local function part(parent,name,cf,size,color)
    local p=Instance.new("Part") p.Name=name p.Size=size p.CFrame=cf p.Color=color
    p.Anchored=true p.CanCollide=false p.CanTouch=false p.CanQuery=false p.Material=Enum.Material.SmoothPlastic p.Parent=parent
    return p
end
local function text(part,face,value,color)
    local gui=Instance.new("SurfaceGui") gui.Face=face gui.CanvasSize=Vector2.new(160,160)
    gui.LightInfluence=0 gui.Parent=part
    local l=Instance.new("TextLabel") l.Size=UDim2.fromScale(1,1) l.BackgroundTransparency=1
    l.Text=value l.TextColor3=color or WHITE l.TextScaled=true l.TextWrapped=true l.Font=Enum.Font.GothamBold l.Parent=gui
    return l
end
function A:open(slot,now,forced)
    if self.active or not self:hasReadyPlayer() then return false,"No confirmed players or event already active" end
    local site,why=Sites.find(self.ctx,slot.Id)
    if not site then self.SiteIssue="No clear main-area event site." U.warn("[WCE Calendar] "..tostring(why)) self:publish() return false,why end
    if not self:hasReadyPlayer() or self.ctx.profiles.closing then return false,"No confirmed players" end
    now=os.clock()
    self.SiteIssue=nil
    local e={Kind=slot.Id,Id=slot.Key,Slot=slot,Site=site,Phase="Signup",Queue={},Queued={},Rows={},Props={},
        Ends=now+(forced and self.cfg.SignupSeconds or math.max(2,(slot.At-(self.ctx.hourAbsolute or self.ctx.hour))*self.ctx.config.DayMinutes*60/24)),Forced=forced==true}
    local folder=Instance.new("Folder") folder.Name="Convention_"..slot.Id e.Folder=folder
    self.active=e
    folder.Parent=self.ctx.runtime
    -- Marker outside actual play stations; no obstructive signage or collision.
    local sign=part(folder,"Registration",site.CF*CFrame.new(0,.7,site.Depth/2-.7),V(4,.4,1),DARK)
    local prompt=Instance.new("ProximityPrompt") prompt.ActionText="Join "..TITLES[slot.Id] prompt.ObjectText="Convention event"
    prompt.HoldDuration=0 prompt.RequiresLineOfSight=false prompt.MaxActivationDistance=16 prompt.Parent=sign e.Prompt=prompt
    prompt.Triggered:Connect(function(p) self:join(p,e.Id) end)
    if self.ctx.specialNPCs and self.ctx.specialNPCs.visitEvent then self.ctx.specialNPCs:visitEvent(site) end
    self:announce(e.Id..":signup","Next up: "..TITLES[slot.Id].." in the main area! Registration is open.")
    self:publish()
    return true
end
function A:makeDance(e)
    for i,spot in ipairs(e.Site.Spots) do
        spot.Tile=part(e.Folder,"DanceStation"..i,CFrame.new(spot.Floor+V(0,.07,0))*e.Site.CF.Rotation,V(3.1,.12,3.1),DARK)
        text(spot.Tile,Enum.NormalId.Top,tostring(i),WHITE)
        for j,pos in ipairs(spot.Pads) do
            local pad=part(e.Folder,"Station"..i.."_Square"..j,CFrame.new(pos+V(0,.07,0))*e.Site.CF.Rotation,V(3,.12,3),OFF)
            spot.Pads[j]={Floor=pos,Part=pad,Text=text(pad,Enum.NormalId.Top,tostring(j),WHITE)}
        end
    end
end
local function height(model,hum,root)
    local h=hum.HipHeight+root.Size.Y/2
    if hum.RigType==Enum.HumanoidRigType.R6 then local leg=U.part(model,"Left Leg") h+=leg and leg.Size.Y or 2 end
    return math.clamp(h,2.5,7)
end
function A:place(model,hum,root,spot,e)
    -- Geometry was validated when the event opened; recheck physical space and
    -- other players at assignment, rather than teleporting into a new prop.
    local floor=spot.Floor
    local target=floor+V(0,height(model,hum,root)+.06,0)
    for _,p in ipairs(Players:GetPlayers()) do
        local other=U.root(p)
        if other and other~=root and (other.Position-target).Magnitude<2.8 then return false end
    end
    local params=OverlapParams.new() params.FilterType=Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances={model,e.Folder} params.RespectCanCollide=true params.MaxParts=1
    if #workspace:GetPartBoundsInBox(CFrame.new(floor+V(0,2.5,0)),V(2.7,4.7,2.7),params)>0 then return false end
    root.AssemblyLinearVelocity=V(0,0,0) root.AssemblyAngularVelocity=V(0,0,0)
    model:PivotTo(CFrame.new(target)*e.Site.CF.Rotation*root.CFrame:ToObjectSpace(model:GetPivot()))
    return true
end
function A:registerPlayer(e,p,spot,index)
    if not self:eligible(p) then return end
    local root,hum=U.root(p)
    if (root.Position-e.Site.Center).Magnitude>self.cfg.JoinRadius or math.abs(root.Position.Y-e.Site.Center.Y)>8 or not self:place(p.Character,hum,root,spot,e) then return end
    local r={Player=p,Model=p.Character,Hum=hum,Root=root,Index=index,Spot=spot,Team=Rules.team(index),Score=0}
    self.byModel[r.Model]=r self.byPlayer[p]=r
    r.Model:SetAttribute("WCE_ConventionParticipant",true)
    return r
end
function A:registerNPC(e,spot,index)
    local ctx=self.ctx
    local template=Actors.template("AmbientShopper")
    if not template or not U.part(template,"HumanoidRootPart") or not template:FindFirstChildOfClass("Humanoid") then template=ctx.soloCrowd.template end
    if not template then return end
    local model=template:Clone() Actors.sanitize(model,false)
    local root=U.part(model,"HumanoidRootPart") local hum=model:FindFirstChildOfClass("Humanoid")
    if not root or not hum then model:Destroy() return end
    for _,x in ipairs(model:GetDescendants()) do if x:IsA("BasePart") then x.Anchored=false end end
    if not self:place(model,hum,root,spot,e) then model:Destroy() return end
    model.Name="Convention Participant" model:SetAttribute("WCE_ConventionParticipant",true)
    model.Parent=self.ctx.runtime
    pcall(function() root:SetNetworkOwner(nil) end)
    local npc={Model=model,Hum=hum,Root=root,Home=root.Position,Owned={},Ambient=true,ConventionParticipant=true}
    if not ctx.npcs:registerEvent(npc) then model:Destroy() return end
    model:RemoveTag("WCE_RageBaitTarget")
    local ok,err=pcall(function()
        ctx.npcs.nav:registerAmbient(npc) Anim.start(npc)
        hum:SetStateEnabled(Enum.HumanoidStateType.Seated,false)
    end)
    if not ok then
        pcall(ctx.npcs.unregisterEvent,ctx.npcs,npc)
        pcall(ctx.npcs.nav.forget,ctx.npcs.nav,npc)
        pcall(Anim.destroy,npc)
        model:Destroy()
        U.warn("Event NPC setup: "..tostring(err))
        return
    end
    local r={NPC=npc,Model=model,Hum=hum,Root=root,Index=index,Spot=spot,Team=Rules.team(index),Score=0}
    self.byModel[model]=r
    return r
end
function A:register(e)
    if e.Prompt then e.Prompt:Destroy() e.Prompt=nil end
    if e.Kind=="DanceBattle" then self:makeDance(e) end
    local assigned={}
    -- Every registered and still eligible player gets first choice of a clear
    -- position; only after that pass do NPCs occupy the spare stations.
    for _,p in ipairs(e.Queue) do
        for index=1,#e.Site.Spots do
            if assigned[index] then continue end
            local r=self:registerPlayer(e,p,e.Site.Spots[index],index)
            if r then e.Rows[#e.Rows+1]=r assigned[index]=true break end
            if not self:eligible(p) then break end
            local root=U.root(p)
            if not root or (root.Position-e.Site.Center).Magnitude>self.cfg.JoinRadius then break end
        end
    end
    for index,spot in ipairs(e.Site.Spots) do
        if not assigned[index] then
            local r=self:registerNPC(e,spot,index)
            if r then e.Rows[#e.Rows+1]=r end
        end
    end
    -- Balance surviving roster even if geometric validation rejected a slot.
    if e.Kind=="MedievalBattle" then
        table.sort(e.Rows,function(a,b)return a.Index<b.Index end)
        for i,r in ipairs(e.Rows) do
            r.Team=Rules.team(i)
            local h=Instance.new("Highlight") h.Name="WCE_ConventionTeam"
            h.Adornee=r.Model h.FillColor=TEAM[r.Team] h.FillTransparency=.86 h.OutlineColor=TEAM[r.Team]
            h.OutlineTransparency=.1 h.DepthMode=Enum.HighlightDepthMode.Occluded h.Parent=r.Model r.TeamArt=h
        end
    end
    e.Queue={} e.Queued={}
    return #e.Rows
end
function A:award(r,cash,prize,keep)
    if r.Out or not self:present(r) then return end
    if r.NPC then
        r.NPC.EventPrize=prize r.NPC.EventCash=(r.NPC.EventCash or 0)+cash
        Anim.react(r.NPC,true,os.clock())
        return
    end
    local p=r.Player local data=self.ctx.profiles:get(p) if not data then return end
    local cfg=self.ctx.config
    data.Money=math.min(cfg.MaxMoney,data.Money+cash)
    local function grant(id)
        if not id or not cfg.Items[id] then return end
        data.Inventory[id]=math.min(cfg.MaxItemCount,(data.Inventory[id] or 0)+1)
    end
    grant(prize)
    if keep then
        grant(r.Weapon) grant(r.Armor)
        data.EquipmentAccess=data.EquipmentAccess or {}
        if r.Weapon then data.EquipmentAccess[r.Weapon]=true end
        if r.Armor then data.EquipmentAccess[r.Armor]=true end
    end
    self.ctx:state(p)
    self.ctx:notice(p,"Winner! +$"..cash.." · "..(cfg.Items[prize] and cfg.Items[prize].Name or "Convention prize"))
    if self.ctx.attendance then self.ctx.attendance:touch(p) end
end
local function cleanup(fn,...)
    local ok,err=pcall(fn,...)
    if not ok then U.warn("Convention cleanup: "..tostring(err)) end
end
function A:eliminate(r)
    if r.Out then return end
    r.Out=true
    if r.Player then
        self.byPlayer[r.Player]=nil self.byModel[r.Model]=nil
        cleanup(self.ctx.gear.clearEventWeapon,self.ctx.gear,r.Player)
        cleanup(self.clearStatus,self,r.Player)
    elseif r.NPC then
        cleanup(self.ctx.npcs.nav.stop,self.ctx.npcs.nav,r.NPC)
        cleanup(self.ctx.gear.removeNPC,self.ctx.gear,r.NPC)
    end
    if r.ArmorArt then r.ArmorArt:Destroy() r.ArmorArt=nil end
    if r.TeamArt then r.TeamArt:Destroy() r.TeamArt=nil end
    if r.Model.Parent then r.Model:SetAttribute("WCE_ConventionParticipant",nil) end
    -- Keep the out record in the combat registry's event policy until cleanup;
    -- it cannot re-enter a tournament or be farmed for hits.
end
-- A winner can return to the ordinary crowd with its earned items. Never
-- keep spawning more combatants than the bounded additional crowd allowance.
function A:retainNPC(r,keep,cancelled)
    if cancelled or not r.NPC or not self:present(r) or not (keep or (r.NPC.EventCash or 0)>0) then return false end
    local ctx=self.ctx
    local cap=math.min(ctx.config.Booth.MaxNPCs,ctx.config.MiniEvents.SoloMinShoppers+2)
    if ctx.npcs:population()>=cap then return false end
    local cash=r.NPC.EventCash or 0 local prize=r.NPC.EventPrize
    ctx.npcs.nav:stop(r.NPC) ctx.npcs:unregisterEvent(r.NPC) Anim.destroy(r.NPC) ctx.npcs.nav:forget(r.NPC)
    local record=ctx.npcs:register(r.Model,false,"Attendee")
    if not record then return false end
    record.Ambient=true record.Budget=math.min(record.BudgetCap+cash,record.Budget+cash)
    record.TryAt=os.clock()+2
    record.EventWinnerUntil=os.clock()+300
    record.SpawnMarker=record.Model
    ctx.soloCrowd.generated[record]=record
    if prize then record.Owned[prize]=1 end
    if keep and r.Weapon then record.Owned[r.Weapon]=1 ctx.gear:npcEquip(record,r.Weapon) end
    if keep and r.Armor and r.ArmorArt then record.Owned[r.Armor]=1 r.ArmorArt.Name="WCE_WornHat" r.ArmorArt=nil end
    ctx.npcs.nav:registerAmbient(record)
    r.Hum:SetStateEnabled(Enum.HumanoidStateType.Seated,true)
    if r.TeamArt then r.TeamArt:Destroy() r.TeamArt=nil end
    r.Model.Name="Convention Attendee" r.Model:SetAttribute("WCE_ConventionParticipant",nil)
    r.Out=true self.byModel[r.Model]=nil
    return true
end
function A:finish(winner,message,cancelled)
    local e=self.active if not e then return end
    if message and not cancelled then cleanup(self.announce,self,e.Id..":end",message) end
    for _,r in ipairs(e.Rows) do
        local keep=winner and winner==r.Team and self:present(r) and not cancelled
        if e.Kind=="MedievalBattle" and keep and not r.Rewarded then
            r.Rewarded=true
            local ok,err=pcall(self.award,self,r,self.cfg.BattleCash,self.cfg.BattlePrize,true)
            if not ok then U.warn("Event reward: "..tostring(err)) end
        end
        local retained=false
        if r.NPC then
            local ok,result=pcall(self.retainNPC,self,r,keep,cancelled)
            retained=ok and result==true
            if not ok then U.warn("Convention winner retention: "..tostring(result)) end
        end
        if not retained then self:eliminate(r) end
        if r.Player and keep and r.Weapon then task.defer(function()
            if self.ctx.profiles:get(r.Player) then self.ctx.gear:take(r.Player,r.Weapon) end
        end) end
        if r.NPC and not retained then
            cleanup(self.ctx.npcs.unregisterEvent,self.ctx.npcs,r.NPC) cleanup(Anim.destroy,r.NPC)
            cleanup(self.ctx.npcs.nav.forget,self.ctx.npcs.nav,r.NPC)
            if r.Model.Parent then
                if r.Hum.Health<=0 then game:GetService("Debris"):AddItem(r.Model,7)
                else r.Model:Destroy() end
            end
        end
        self.byModel[r.Model]=nil
    end
    if e.Folder then e.Folder:Destroy() end
    self.active=nil self.byPlayer={} self.byModel={}
    self:publish()
end
-- Dance: return to the dark numbered centre between cues; one physical entry
-- per cue, no remote scores and no client-reported pad identity.
function A:startRound(e,now)
    e.Round=(e.Round or 0)+1 e.Cue=0
    for _,r in ipairs(e.Rows) do r.Score=0 r.Correct=0 r.Speed=0 end
    self:announce(e.Id..":round"..e.Round,"Dance battle, round "..e.Round.." of 5! Follow the glowing squares.")
    self:resetCue(e,now)
end
function A:resetCue(e,now)
    e.Phase="DanceReset" e.Ends=now+self.cfg.DanceReset
    for _,r in ipairs(e.Rows) do
        r.Answered=false r.Armed=false r.NPCMoved=false
        for j,pad in ipairs(r.Spot.Pads) do pad.Part.Color=OFF pad.Part.Material=Enum.Material.SmoothPlastic pad.Text.Text=tostring(j) end
        if self:present(r) then
            if r.NPC then r.Hum:MoveTo(r.Spot.Floor) end
            self:status(r,"Dance • round "..e.Round.."/5","Return to your centre · "..r.Score.." points")
        end
    end
end
local over
function A:lightCue(e,now)
    e.Cue+=1 e.Phase="DanceCue" e.Started=now e.Ends=now+self.cfg.DanceCueSeconds
    e.Correct=self.rng:NextInteger(1,4)
    for _,r in ipairs(e.Rows) do
        if self:present(r) then
            r.Armed=over(e.Site,r.Root.Position,r.Spot.Floor,1.55)
            local pad=r.Spot.Pads[e.Correct] pad.Part.Color=ON pad.Part.Material=Enum.Material.Neon pad.Text.Text="✓ "..e.Correct
            r.NPCAt=now+self.rng:NextNumber(.65,1.2)
            r.NPCChoice=self.rng:NextNumber(0,1)<.60 and e.Correct or (e.Correct+self.rng:NextInteger(0,2))%4+1
            self:status(r,"Dance • round "..e.Round.."/5","Step on "..e.Correct.." · "..r.Score.." points")
        end
    end
end
over=function(site,pos,floor,radius)
    local d=site.CF:VectorToObjectSpace(pos-floor)
    return math.abs(d.X)<=radius and math.abs(d.Z)<=radius and d.Y>=1 and d.Y<=5.5
end
function A:dance(e,now)
    if e.Phase=="DanceReset" then
        for _,r in ipairs(e.Rows) do if self:present(r) and over(e.Site,r.Root.Position,r.Spot.Floor,1.55) then r.Armed=true end end
        if now>=e.Ends then self:lightCue(e,now) end
    elseif e.Phase=="DanceCue" then
        if now<e.Ends then
            for _,r in ipairs(e.Rows) do
                if self:present(r) and not r.Answered then
                    if r.NPC and now>=r.NPCAt and not r.NPCMoved then
                        r.NPCMoved=true r.Hum:MoveTo(r.Spot.Pads[r.NPCChoice].Floor)
                    end
                    -- Reaching centre after the cue starts is valid too, but
                    -- remaining on the old square can never earn a point.
                    if not r.Armed and over(e.Site,r.Root.Position,r.Spot.Floor,1.55) then r.Armed=true end
                    for i,pad in ipairs(r.Spot.Pads) do
                        if over(e.Site,r.Root.Position,pad.Floor,1.55) and Rules.score(r,i,e.Correct,now-e.Started) then
                            self:status(r,"Dance • round "..e.Round.."/5",(i==e.Correct and "+2 Correct" or "−1 Wrong square").." · "..r.Score.." points")
                            break
                        end
                    end
                end
            end
        elseif e.Cue>=self.cfg.DanceCues then
            local winner=Rules.winner(e.Rows,function(r)return self:present(r) end)
            if winner then self:award(winner,self.cfg.DanceCash,self.cfg.DancePrize,false) end
            self:announce(e.Id..":winner"..e.Round,winner and ((winner.Player and winner.Player.DisplayName or "An inexplicably coordinated attendee").." won round "..e.Round.."!") or "No one danced correctly. Outstanding.")
            e.Phase="DanceResult" e.Ends=now+3
        else self:resetCue(e,now) end
    elseif e.Phase=="DanceResult" and now>=e.Ends then
        if e.Round>=5 then self:finish(nil,"That was technically dancing. Thank you!") else self:startRound(e,now) end
    end
end
-- Only genuine configured, available medieval melee items are used. Loans
-- never consume wholesale stock, unlock permits or enter personal inventory.
function A:choose(e,r,id)
    if self.active~=e or e.Phase~="Prep" or not self:present(r) or not e.Choices[id] then return false end
    local item=self.ctx.config.Items[id]
    if item.Category=="Armor" then
        if r.Armor==id then return true end
        local source=Art.template(item.Template)
        if not source or not source:IsA("Accessory") then return false end
        local copy=source:Clone()
        for _,child in ipairs(copy:GetDescendants()) do
            if child:IsA("LuaSourceContainer") or child.Name=="AccessoryWeld" or child.Name=="AccessoryRigidConstraint" then child:Destroy()
            elseif child:IsA("BasePart") then child.Anchored=false child.CanCollide=false child.CanTouch=false child.Massless=true end
        end
        copy.Name="WCE_ConventionLoanArmor"
        local ok=pcall(function() r.Hum:AddAccessory(copy) end)
        local handle=U.part(copy,"Handle")
        local attached=ok and handle and (handle:FindFirstChild("AccessoryWeld") or copy:FindFirstChild("AccessoryRigidConstraint",true))
        if not attached and handle then
            local head=U.part(r.Model,"Head")
            local attach=handle:FindFirstChild("HatAttachment") or handle:FindFirstChild("HairAttachment")
            if head and attach and attach:IsA("Attachment") then
                local dest=head:FindFirstChild(attach.Name)
                local at=dest and dest:IsA("Attachment") and dest.CFrame or CFrame.new(0,head.Size.Y/2,0)
                copy.Parent=r.Model handle.CFrame=head.CFrame*at*attach.CFrame:Inverse()
                local weld=Instance.new("Weld") weld.Name="AccessoryWeld" weld.Part0=head weld.Part1=handle
                weld.C0=at weld.C1=attach.CFrame weld.Parent=handle attached=true
            end
        end
        if not attached or copy.Parent~=r.Model then copy:Destroy() return false end
        if r.ArmorArt then r.ArmorArt:Destroy() end
        r.Armor=id r.ArmorArt=copy
        return true
    end
    if r.Weapon==id then return true end
    if r.Player then
        if not self.ctx.gear:giveEventWeapon(r.Player,id,r.Model) then return false end
    else
        r.NPC.Owned[id]=1
        if not self.ctx.gear:npcEquip(r.NPC,id) then r.NPC.Owned[id]=nil return false end
        if r.Weapon then r.NPC.Owned[r.Weapon]=nil end
    end
    r.Weapon=id
    return true
end
function A:displayChoice(e,id,index,total)
    local item=self.ctx.config.Items[id]
    local source=item.Category=="Armor" and Art.template(item.Template) or Art.tool(item.Template)
    if not source then return end
    local object=item.Category=="Armor" and source:Clone() or source
    local m=Instance.new("Model") m.Name=item.Name
    for _,child in ipairs(object:GetChildren()) do child.Parent=m end
    object:Destroy()
    for _,x in ipairs(m:GetDescendants()) do
        if x:IsA("LuaSourceContainer") then x:Destroy()
        elseif x:IsA("BasePart") then x.Anchored=true x.CanCollide=false x.CanTouch=false x.CanQuery=false end
    end
    if not m:FindFirstChildWhichIsA("BasePart",true) then m:Destroy() return end
    m.Parent=e.Folder
    local localX=(index-(total+1)/2)*math.min(4,(e.Site.Width-4)/total)
    local floor=e.Site.CF:PointToWorldSpace(V(localX,0,0))
    -- Keep originals at real size. Long weapons are arranged diagonally
    -- across the central strip; props are noncolliding and never pickup loot.
    local cf=CFrame.new(floor)*e.Site.CF.Rotation
    local bb,size=m:GetBoundingBox()
    local rotate=CFrame.new()
    local vertical=size.Y
    if item.Category~="Armor" then
        if size.Y>math.max(size.X,size.Z) then rotate=CFrame.Angles(math.pi/2,0,0) vertical=size.Z
        elseif size.X>math.max(size.Y,size.Z) then rotate=CFrame.Angles(0,math.pi/2,0) end
    end
    m:PivotTo(CFrame.new(floor+V(0,vertical/2+.15,0))*e.Site.CF.Rotation*rotate*bb:ToObjectSpace(m:GetPivot()))
    local anchor=part(e.Folder,"Borrow_"..id,cf* CFrame.new(0,1.8,0),V(.2,.2,.2),DARK)
    anchor.Transparency=1
    local prompt=Instance.new("ProximityPrompt") prompt.ObjectText=item.Name prompt.ActionText="Borrow"
    prompt.RequiresLineOfSight=false prompt.MaxActivationDistance=10 prompt.HoldDuration=0 prompt.Parent=anchor
    prompt.Triggered:Connect(function(p)
        local r=self.byPlayer[p]
        if r and U.canInteract(p,anchor,12) and self:choose(e,r,id) then
            self.ctx:notice(p,"Tournament equipment: "..item.Name)
        end
    end)
    e.Props[#e.Props+1]=anchor e.Props[#e.Props+1]=m
end
function A:prepareBattle(e,now)
    e.Phase="Prep" e.Ends=now+self.cfg.BattlePrep e.Choices={} e.Weapons={}
    for id,item in pairs(self.ctx.config.Items) do
        if item.Category=="Weapon" and (item.GearKind=="Sword" or item.GearKind=="Polearm")
            and (not self.ctx.assetReady or self.ctx.assetReady(item)) then
            local t=Art.template(item.Template)
            if t and t:IsA("Tool") and U.part(t,"Handle") then e.Weapons[#e.Weapons+1]=id end
        end
    end
    table.sort(e.Weapons,function(a,b) if a=="classic_sword" then return b~="classic_sword" elseif b=="classic_sword" then return false else return a<b end end)
    while #e.Weapons>3 do table.remove(e.Weapons) end
    if #e.Weapons==0 then self:finish(nil,"We seem to have misplaced all the medieval weapons.") return end
    local choices=table.clone(e.Weapons)
    local helmet=self.ctx.config.Items.knight_helmet
    local armor=helmet and Art.template(helmet.Template)
    if armor and armor:IsA("Accessory") then choices[#choices+1]="knight_helmet" end
    for i,id in ipairs(choices) do e.Choices[id]=true self:displayChoice(e,id,i,#choices) end
    for _,r in ipairs(e.Rows) do
        if r.NPC then
            self:choose(e,r,e.Weapons[self.rng:NextInteger(1,#e.Weapons)])
            if e.Choices.knight_helmet then self:choose(e,r,"knight_helmet") end
        end
        self:status(r,"Medieval battle • "..(r.Team==1 and "Red" or "Blue"),"Choose equipment in the middle · preparation")
    end
    self:announce(e.Id..":prep","Red team, blue team! Pick out your wonderfully authentic medieval equipment.")
end
function A:startBattle(e,now)
    for _,r in ipairs(e.Rows) do
        if self:present(r) and not r.Weapon then self:choose(e,r,e.Weapons[1]) end
    end
    for _,prop in ipairs(e.Props) do if prop.Parent then prop:Destroy() end end
    e.Props={} e.Phase="Battle" e.Ends=now+self.cfg.BattleSeconds
    for _,r in ipairs(e.Rows) do
        self:status(r,"Medieval battle • "..(r.Team==1 and "Red" or "Blue"),"Fight the other team! Survive to keep your equipment.")
    end
    self:announce(e.Id..":fight","Begin the historically questionable reenactment!")
end
function A:battle(e,now)
    local winner,a,b=Rules.battleResult(e.Rows,function(r)return self:present(r) end)
    if winner~=nil then
        self:finish(winner,winner==0 and "Nobody won! Very historically accurate." or ((winner==1 and "Red" or "Blue").." team wins! Everyone remaining gets a prize."))
        return
    end
    if now>=e.Ends then self:finish(nil,"The reenactment is taking too long. We'll call that a draw.") return end
    for _,r in ipairs(e.Rows) do
        if self:present(r) then
            self:status(r,"Medieval battle • "..(r.Team==1 and "Red" or "Blue"),"Red "..a.."  /  Blue "..b.." · "..math.ceil(e.Ends-now).."s")
            if r.NPC and not U.isDown(r.Model) then
                local target,dist
                for _,other in ipairs(e.Rows) do
                    if other.Team~=r.Team and self:present(other) then
                        local d=(other.Root.Position-r.Root.Position).Magnitude
                        if not dist or d<dist then target,dist=other,d end
                    end
                end
                if target then
                    local nav=self.ctx.npcs.nav
                    local range=self.ctx.gear:attackRange(r.NPC)
                    if dist<=range and U.isClear(r.Root.Position,target.Root.Position,{r.Model,target.Model}) then
                        nav:stop(r.NPC)
                        local p=r.Root.Position local f=V(target.Root.Position.X,p.Y,target.Root.Position.Z)
                        if (f-p).Magnitude>.1 then r.Root.CFrame=CFrame.lookAt(p,f) end
                        if r.Weapon then self.ctx.gear:eventAttack(r.NPC,target)
                        elseif self.ctx.punch and now>=(r.NextPunch or 0) then
                            r.NextPunch=now+1
                            self.ctx.punch:npcPunch(r.NPC,{Character=target.Model},self.ctx.config.Punch.NPCDamage,range,function() return self.active==e and self:present(r) and self:present(target) end)
                        end
                    elseif now>=(r.NextApproach or 0) then
                        r.NextApproach=now+.85
                        nav:walk(r.NPC,target.Root.Position,true,math.max(2,range-1),target.Model)
                    end
                end
            end
        end
    end
end
function A:tryOpen(slot,now,forced)
    if self.Opening or self.active then return false,"Another event is already preparing" end
    self.Opening=true
    local ok,result,why=pcall(self.open,self,slot,now,forced)
    self.Opening=false
    if not ok then
        U.warn("Event preparation failed: "..tostring(result))
        pcall(self.finish,self,nil,nil,true)
        return false,tostring(result)
    end
    return result,why
end
function A:force(id)
    if not self.cfg.Enabled or not TITLES[id] or self.active or self.Opening then
        return false,"Event unavailable or already running"
    end
    if not self:hasReadyPlayer() then return false,"Wait for account confirmation before starting an event" end
    self.Test=(self.Test or 0)+1
    local hour=self.ctx.hourAbsolute or self.ctx.hour
    local ok,why=self:tryOpen({Id=id,Hour=math.floor(hour%24),At=hour,Key="test:"..self.Test},os.clock(),true)
    if ok then self:start(false) end
    return ok,why
end
function A:cancel()
    if self.Opening then return false,"Site preparation is still finishing" end
    if not self.active then return false,"No event is running" end
    self.CancelRequested=self.active
    return true
end
function A:tick(now)
    local e=self.active
    if not e then
        if not self.Automatic or self.Opening or not self:hasReadyPlayer() then return end
        local hour=self.ctx.hourAbsolute or self.ctx.hour
        local scale=self.ctx.config.DayMinutes*60/24
        for k,at in pairs(self.used) do if at<hour-25 then self.used[k]=nil end end
        for _,slot in ipairs(Rules.upcoming(self.cfg.Schedule,hour-3/scale,4)) do
            local seconds=(slot.At-hour)*scale
            if seconds>self.cfg.SignupSeconds then break end
            if not self.used[slot.Key] then
                self.used[slot.Key]=slot.At
                self:tryOpen(slot,now,false)
                break
            end
        end
        return
    end
    if #Players:GetPlayers()==0 then self:finish(nil,nil,true) return end
    if e.Phase=="Signup" and now>=e.Ends then
        if self:register(e)<2 then self:finish(nil,"Not enough space for contestants. We'll try again later.") return end
        if e.Kind=="DanceBattle" then self:startRound(e,now) else self:prepareBattle(e,now) end
    elseif e.Phase~="Signup" then
        for _,r in ipairs(e.Rows) do
            if not r.Out then
                if not r.Model.Parent or r.Hum.Health<=0 or not r.Root.Parent or r.Player and (r.Player.Character~=r.Model or not self.ctx.profiles:get(r.Player)) then
                    self:eliminate(r)
                elseif not Sites.inside(e.Site,r.Root.Position,2) then
                    r.OutsideSince=r.OutsideSince or now
                    if now-r.OutsideSince>=3 then self:eliminate(r) end
                else r.OutsideSince=nil end
                if r.NPC and not r.Out then Anim.update(r.NPC,U.isDown(r.Model),now) end
            end
        end
        if e.Phase:sub(1,5)=="Dance" then
            local any=false for _,r in ipairs(e.Rows) do if not r.Out then any=true break end end
            if any then self:dance(e,now) else self:finish(nil,"Everyone left the dance floor. Remarkable.") end
        elseif e.Phase=="Prep" then
            if not e.Warned and now>=e.Ends-5 then
                e.Warned=true
                self:announce(e.Id..":warning","Staff may have accidentally handed everyone real medieval weapons. I'm sure everything will be fine.")
            end
            if now>=e.Ends then self:startBattle(e,now) end
        elseif e.Phase=="Battle" then self:battle(e,now) end
    end
    if self.active and now>=(self.NextPublish or 0) then self.NextPublish=now+2 self:publish() end
end
return A
