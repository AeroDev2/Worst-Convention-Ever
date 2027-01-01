-- WCE v1.1.6 | Room context and automatic audience membership.
local U=require(script.Parent.Util)
local A=require(script.Parent.AchievementData)
local Challenge=require(script.Parent.PanelChallenges)
local Absurd=require(script.Parent.AbsurdPanels)
local HttpService=game:GetService("HttpService")
local Players=game:GetService("Players")
local Panels={}
Panels.__index=Panels
local function present(p,stage,part,radius,checkLOS)
    if U.isDown(p.Character) then return false end
    local root=U.root(p)
    if not root then return false end
    -- Explicit room boundaries are authoritative. A host can stand anywhere
    -- inside the real room; no invisible-marker hunt or counter-side check.
    if stage.Room then return U.inside(stage.Room,root.Position) end
    return U.near(p,part,radius) and (not checkLOS or U.canInteract(p,part,radius))
end
local function roomName(stage)
    return (stage.Model.Name:gsub("PanelRoom%s*(%d+)","Panel Room %1"))
end
local function attendance(panel)
    local npc,players=0,0
    local event=panel.Entertainment
    if event and event.Phase then
        for _,r in ipairs(event.Roster) do if r.Model.Parent and r.Hum.Health>0 then npc+=1 end end
        for p,m in pairs(event.People) do
            if p.Character==m.Char and U.root(p) then players+=1 end
        end
        return npc,players
    end
    for r in pairs(panel.NPCs) do
        if r.Panel==panel and r.PanelArrived and r.Root and r.Seat and ((r.Root.Position-r.Seat).Magnitude<=5 or r.PracticePanel==panel)
            and (not panel.Stage.Room or U.inside(panel.Stage.Room,r.Root.Position)) then npc+=1 end
    end
    for p in pairs(panel.Attendees) do
        if present(p,panel.Stage,panel.Stage.Audience,panel.AudienceRadius or 35,false) then players+=1 end
    end
    return npc,players
end
function Panels.new(ctx)
    task.spawn(function() local ok,err=pcall(require(script.Parent.PanelDummy).prepare) if not ok then U.warn("Panel dummy preparation: "..tostring(err)) end end)
    local self=setmetatable({ctx=ctx,stages={},sessions={},hosts={},cooldowns={},roomContext={},rng=Random.new()},Panels)
    local models=U.children(ctx.map.PanelStages)
    table.sort(models,function(a,b) return a.Name<b.Name end)
    for _,model in ipairs(models) do
        local host,audience=U.part(model,"Host"),U.part(model,"Audience")
        if model:IsA("Model") and host and audience then
            local ref=model:FindFirstChild("Room")
            local room=ref and ref:IsA("ObjectValue") and U.part(ref.Value)
            local stage={Id=#self.stages+1,Model=model,Host=host,Audience=audience,Room=room,Seats={}}
            local seats=model:FindFirstChild("Seats")
            for _,part in ipairs(U.children(seats)) do if part:IsA("BasePart") then table.insert(stage.Seats,part) end end
            table.sort(stage.Seats,function(a,b) return a.Name<b.Name end)
            table.insert(self.stages,stage)
            -- Real room volume drives both attendance and the screen action.
            -- Remove only legacy WCE panel prompts on our own stage markers.
            for _,marker in ipairs({host,audience}) do
                for _,child in ipairs(marker:GetChildren()) do
                    if child:IsA("ProximityPrompt") and child.Name=="WCEPrompt"
                        and (child.ActionText=="Host a panel" or child.ActionText=="Attend panel") then child:Destroy() end
                end
            end
        else U.warn("Panel stage needs Host and Audience parts: "..model.Name) end
    end
    task.spawn(function()
        while not ctx.profiles.closing do
            task.wait(.25)
            local ok,err=pcall(function() self:tick() end)
            if not ok and os.clock()>=(self.WarnAt or 0) then self.WarnAt=os.clock()+10 U.warn("Panel tick recovered: "..tostring(err)) end
        end
    end)
    return self
end
function Panels:blocksEquipment(p)
    local panel=self.hosts[p]
    return panel~=nil and panel.Topic.Entertainment~=true
end
function Panels:inDimension(p)
    for _,stage in ipairs(self.stages) do if stage.Active and Absurd.membership(stage.Active,p) then return true end end
    return false
end
function Panels:canPvP(a,b)
    if a==b then return false end
    for _,stage in ipairs(self.stages) do
        local panel=stage.Active
        if panel and Absurd.combatMembership(panel,a) and Absurd.combatMembership(panel,b) then return true end
    end
    return false
end
function Panels:offer(p,id)
    for _,stage in ipairs(self.stages) do
        local panel=stage.Active
        if panel and panel.Id==id then Absurd.offer(self,panel,p) return end
    end
end
function Panels:block(p)
    if self.ctx.conventionEvents and self.ctx.conventionEvents:busy(p) then return "Finish or leave the event first." end
    if not self.ctx.profiles:get(p) then return "Your account is still loading." end
    if not U.root(p) or U.isDown(p.Character) then return "Stand up before hosting a panel." end
    if self.hosts[p] then return "You already have a panel in progress." end
    if self:inDimension(p) then return "Survive the dimension first." end
    if self.ctx.jobs and self.ctx.jobs.shifts[p] then return "End your work shift before hosting." end
    if self.ctx.machines and self.ctx.machines.attempts[p] then return "Finish or cancel the claw attempt first." end
    local wait=math.ceil((self.cooldowns[p] or 0)-os.clock())
    if wait>0 then return "Host again in "..wait.."s.",wait end
end
function Panels:directory(p,preferred,refresh)
    if not self.ctx.profiles:get(p) then return end
    local root=U.root(p)
    local rooms={}
    local best,bestScore=nil,math.huge
    local blocked,wait=self:block(p)
    for i,stage in ipairs(self.stages) do
        local active=stage.Active
        local here=present(p,stage,stage.Host,self.ctx.config.InteractionDistance+2,true)
        local dist=root and math.floor((root.Position-stage.Host.Position).Magnitude+.5) or nil
        local npc,players=0,0
        if active then npc,players=attendance(active) end
        local record={Id=i,Name=roomName(stage),Here=here,Busy=active~=nil,Distance=dist,
            Position=stage.Host.Position,RoomCFrame=stage.Room and stage.Room.CFrame,RoomSize=stage.Room and stage.Room.Size,
            Host=active and active.Host.DisplayName,Topic=active and active.Topic.Name,
            Gathering=active and active.Gathering==true,Entertainment=active and active.Topic.Entertainment==true,NPCs=npc,Players=players,
            CanHost=here and not active and not blocked,CanAttend=active~=nil and active.Host~=p
                and present(p,stage,stage.Audience,self.ctx.config.Panel.AudienceRadius,false)}
        table.insert(rooms,record)
        local score=(here and -200000 or 0)+(active and 100000 or 0)+(dist or 99999)
        if score<bestScore then best,bestScore=i,score end
    end
    if not U.integer(preferred,1,#rooms) then preferred=best or (#rooms>0 and 1 or nil) end
    self.ctx:send(p,refresh and "PanelDirectoryUpdate" or "Panel",{Kind="PanelHost",Rooms=rooms,Preferred=preferred,Blocked=blocked,Cooldown=wait or 0})
end
function Panels:showAudience(panel,p)
    local npc,players=attendance(panel)
    self.ctx:send(p,"PanelAttending",{Kind="PanelAudience",Id=panel.Id,Topic=panel.Topic.Name,Host=panel.Host.DisplayName,
        Room=roomName(panel.Stage),Round=panel.Round,Failures=panel.Failures,Cheer=panel.Cheer,Boo=panel.Boo,
        Gathering=panel.Gathering==true,NPCs=npc,Players=players,Reacted=panel.Reacted[tostring(p.UserId)]~=nil,
        Entertainment=panel.Topic.Entertainment==true,Exchange=panel.Topic.Challenge=="Exchange" and panel.Gathering==true,
        Description=panel.Topic.Description,Offered=panel.Entertainment and panel.Entertainment.Offers[p]~=nil})
end
function Panels:attend(p,stageId)
    if not self.ctx.profiles:get(p) or not U.integer(stageId,1,#self.stages) then return end
    local stage=self.stages[stageId]
    local active=stage.Active
    if not active then self.ctx:notice(p,"No panel is taking place in "..roomName(stage)..".") return end
    if active.Host==p or self.hosts[p] then return end
    if not present(p,stage,stage.Audience,self.ctx.config.Panel.AudienceRadius,false) then
        self.ctx:notice(p,"Enter "..roomName(stage).." to attend.") return
    end
    -- One spectator membership at a time. Votes remain one per UserId.
    for _,s in ipairs(self.stages) do if s.Active and s~=stage and s.Active.Attendees[p] then
        s.Active.Attendees[p]=nil self.ctx:send(p,"PanelEnded",s.Active.Id)
    end end
    if not active.Attendees[p] then active.Attendees[p]=true self:showAudience(active,p) end
end
-- Only server-observed occupancy grants membership. An active panel starts
-- counting players already in its room as well as later arrivals.
function Panels:updateRooms(only,force)
    self.roomContext=self.roomContext or {}
    for _,p in ipairs(only and {only} or Players:GetPlayers()) do
        local chosen,dist=nil,math.huge
        local root=U.root(p)
        if root and self.ctx.profiles:get(p) and not U.isDown(p.Character) then
            for _,stage in ipairs(self.stages) do
                -- Legacy stages without a room volume use their nearby visible
                -- approach, not the whole audience radius through a wall.
                if present(p,stage,stage.Host,self.ctx.config.InteractionDistance+2,true) then
                    local d=(root.Position-stage.Host.Position).Magnitude
                    if d<dist then chosen,dist=stage,d end
                end
            end
        end
        local active=chosen and chosen.Active
        for _,stage in ipairs(self.stages) do
            if stage.Active and Absurd.membership(stage.Active,p) then active=stage.Active end
        end
        for _,stage in ipairs(self.stages) do
            local panel=stage.Active
            if panel and panel.Attendees[p] and (panel~=active or self.hosts[p] or panel.Host==p) then
                panel.Attendees[p]=nil self.ctx:send(p,"PanelEnded",panel.Id)
            end
        end
        if active and active.Host~=p and not self.hosts[p] and (force or not active.Attendees[p]) then
            active.Attendees[p]=true self:showAudience(active,p)
        end
        local available=chosen~=nil and active==nil and not self.hosts[p]
        local key=chosen and (tostring(chosen.Id)..":"..tostring(available)) or ""
        if self.roomContext[p]~=key then
            self.roomContext[p]=key
            self.ctx:send(p,"PanelRoomContext",chosen and {Id=chosen.Id,Name=roomName(chosen),Available=available} or {Available=false})
        end
    end
end
function Panels:syncPlayer(p)
    self.roomContext=self.roomContext or {}
    self.roomContext[p]=nil
    self:updateRooms(p,true)
end
function Panels:refresh(panel)
    local npc,players=attendance(panel)
    for p in pairs(panel.Attendees) do
        if present(p,panel.Stage,panel.Stage.Audience,self.ctx.config.Panel.AudienceRadius,false) or Absurd.membership(panel,p) then
            self.ctx:send(p,"AudienceUpdate",{Id=panel.Id,Round=panel.Round,Failures=panel.Failures,
                Cheer=panel.Cheer,Boo=panel.Boo,Gathering=panel.Gathering==true,NPCs=npc,Players=players,
                Reacted=panel.Reacted[tostring(p.UserId)]~=nil,
                Exchange=panel.Topic.Challenge=="Exchange" and panel.Gathering==true,
                Offered=panel.Entertainment and panel.Entertainment.Offers[p]~=nil,
                EventText=panel.Entertainment and panel.Entertainment.Text,
                EndsAt=panel.Entertainment and panel.Entertainment.Ends})
        else panel.Attendees[p]=nil self.ctx:send(p,"PanelEnded",panel.Id) end
    end
    self.ctx:send(panel.Host,"PanelAttendance",{Id=panel.Id,NPCs=npc,Players=players})
end
function Panels:invite(panel)
    local ok,err=pcall(function() self.ctx.npcs:invite(panel) end)
    if not ok then U.warn("Panel audience invitation recovered: "..tostring(err)) end
end
function Panels:start(p,index,permitId,stageId)
    local ctx,c=self.ctx,self.ctx.config
    local data=ctx.profiles:get(p)
    if not data then return end
    local stage
    if stageId~=nil then
        if not U.integer(stageId,1,#self.stages) then ctx:notice(p,"Choose a valid panel room.") return end
        stage=self.stages[stageId]
    else
        -- Legacy physical prompt callers remain supported. GUI uses explicit
        -- server-issued room index, never an arbitrary client Instance.
        local session=self.sessions[p]
        if session and session.Expires>=os.clock() then stage=session.Stage end
    end
    if not stage then ctx:notice(p,"Open Panels and choose a room.") return end
    if not U.integer(index,1,#c.Panel.Topics) then ctx:notice(p,"Choose a panel topic.") return end
    if not present(p,stage,stage.Host,c.InteractionDistance+2,true) then
        ctx:notice(p,"Enter "..roomName(stage).." before starting your panel.") return
    end
    if stage.Active then ctx:notice(p,roomName(stage).." is already occupied. Choose another room.") return end
    local blocked=self:block(p)
    if blocked then ctx:notice(p,blocked) return end
    local topic=c.Panel.Topics[index]
    if permitId~=nil then
        local permit=U.str(permitId) and c.Permits[permitId]
        if not permit or data.Permits[permitId]~="Pending" or permit.MissionKind~="PanelSuccess" or not permit.Topic then
            ctx:notice(p,"Apply for that permit at the permit office before hosting its certification panel.") return
        end
        topic=permit.Topic
    end
    if type(topic.Challenge)~="string" then ctx:notice(p,"This topic is not configured.") return end
    local gather=math.max(0,c.Panel.GatherSeconds or 0)
    local panel={Id=HttpService:GenerateGUID(false),Stage=stage,Host=p,Character=p.Character,Topic=topic,PermitId=permitId,
        Rejected={},NextInvite=os.clock()+(c.Panel.InviteRetry or 5),NextRefresh=0,AudienceRadius=c.Panel.AudienceRadius,
        Round=0,Failures=0,NPCs={},Attendees={},Reacted={},Cheer=0,Boo=0,Gathering=gather>0,
        StartAt=workspace:GetServerTimeNow()+gather}
    -- No yield before claiming the room. Multiple clients cannot start the
    -- same room or duplicate a permit/reward.
    stage.Active=panel self.hosts[p]=panel self.sessions[p]=nil
    if topic.Entertainment then
        local ok,err=pcall(Absurd.prepare,self,panel)
        if not ok then self:finish(panel,false,"Entertainment setup failed: "..tostring(err),false,true) return end
    end
    ctx:announce(p.DisplayName.." is hosting "..panel.Topic.Name.." at "..roomName(stage)..".")
    self:invite(panel)
    self:updateRooms()
    if panel.Gathering then
        local npc,players=attendance(panel)
        ctx:send(p,"PanelGather",{Id=panel.Id,Topic=topic.Name,Room=roomName(stage),EndsAt=panel.StartAt,
            Rounds=c.Panel.Rounds,Steps=c.Panel.Steps,MaxFailures=c.Panel.MaxFailures,Reward=c.Panel.Reward,
            Permit=permitId and c.Permits[permitId].Name,NPCs=npc,Players=players,
            Entertainment=topic.Entertainment==true,Prompt=topic.Description})
    else self:round(panel) end
end
function Panels:round(panel)
    if panel.Stage.Active~=panel then return end
    local c=self.ctx.config.Panel
    if self.ctx.panelAudience then
        local ok,err=pcall(self.ctx.panelAudience.ensure,self.ctx.panelAudience,panel)
        if not ok then U.warn("Panel audience fallback: "..tostring(err)) end
    end
    panel.Gathering=false panel.Round+=1
    if panel.Entertainment then
        local ok,err=pcall(Absurd.begin,self,panel)
        if not ok then self:finish(panel,false,"Entertainment setup failed: "..tostring(err),false,true) end
        return
    end
    local ok,info,why=pcall(Challenge.begin,self,panel)
    if not ok or not info then
        self:finish(panel,false,ok and why or "Demonstration setup failed: "..tostring(info),false,true)
        return
    end
    panel.Deadline=workspace:GetServerTimeNow()+c.AnswerSeconds
    panel.Waiting=true
    local npc,players=attendance(panel)
    info.Id=panel.Id info.Topic=panel.Topic.Name info.Room=roomName(panel.Stage) info.Round=panel.Round
    info.Rounds=c.Rounds info.Failures=panel.Failures info.MaxFailures=c.MaxFailures
    info.Deadline=panel.Deadline info.NPCs=npc info.Players=players
    self.ctx:send(panel.Host,"PanelRound",info)
    self:refresh(panel)
end
function Panels:result(panel,correct)
    if not panel.Waiting or panel.Stage.Active~=panel then return end
    panel.Waiting=false
    Challenge.clean(self,panel)
    if not correct then panel.Failures+=1 end
    local c=self.ctx.config.Panel
    -- The last round celebrates the overall verdict, not merely the last answer.
    local finalFail=panel.Failures>c.MaxFailures
    local finalSuccess=not finalFail and panel.Round>=c.Rounds
    if self.ctx.npcs.reactPanel then
        local ok,err=pcall(self.ctx.npcs.reactPanel,self.ctx.npcs,panel,finalSuccess or correct and not finalFail)
        if not ok then U.warn("Panel reaction: "..tostring(err)) end
    end
    self:refresh(panel)
    if panel.Failures>c.MaxFailures then self:finish(panel,false,"The audience lost patience.")
    elseif panel.Round>=c.Rounds then self:finish(panel,true)
    else
        local delay=c.FeedbackSeconds or 1.25
        self.ctx:send(panel.Host,"PanelFeedback",{Id=panel.Id,Round=panel.Round,Correct=correct,Failures=panel.Failures,
            EndsAt=workspace:GetServerTimeNow()+delay})
        task.delay(delay,function() self:round(panel) end)
    end
end
function Panels:validRound(p,id,round)
    local panel=self.hosts[p]
    if not panel or panel.Id~=id or panel.Round~=round or not panel.Waiting
        or workspace:GetServerTimeNow()>panel.Deadline+(self.ctx.config.Panel.AnswerGrace or 0)
        or not present(p,panel.Stage,panel.Stage.Host,self.ctx.config.Panel.StageRadius,false) or p.Character~=panel.Character then return end
    return panel
end
function Panels:answer(p,id,round,answer)
    local panel=self:validRound(p,id,round) if not panel then return end
    local correct=Challenge.answer(self,panel,answer,workspace:GetServerTimeNow())
    if correct==nil then return end
    if self.ctx.attendance then self.ctx.attendance:touch(p) end
    self:result(panel,correct)
end
function Panels:use(p,id,round,point)
    local panel=self:validRound(p,id,round)
    if panel then Challenge.use(self,panel,point) end
end
function Panels:react(p,id,positive)
    if type(positive)~="boolean" then return end
    for _,stage in ipairs(self.stages) do
        local panel=stage.Active
        if panel and panel.Id==id and panel.Attendees[p] and not panel.Reacted[tostring(p.UserId)]
            and present(p,stage,stage.Audience,self.ctx.config.Panel.AudienceRadius,false) then
            panel.Reacted[tostring(p.UserId)]=true
            if positive then panel.Cheer+=1 else panel.Boo+=1 end
            self:refresh(panel) return
        end
    end
end
function Panels:finish(panel,success,reason,quiet,setupError)
    if panel.Stage.Active~=panel then return end
    local cancelled=not success and (panel.Gathering==true or setupError==true)
    if panel.Entertainment then
        local cleaned,err=pcall(Absurd.clean,self,panel)
        if not cleaned then U.warn("Entertainment cleanup: "..tostring(err)) end
    end
    Challenge.clean(self,panel)
    local ctx,c=self.ctx,self.ctx.config
    if not success and not cancelled and ctx.specialNPCs then ctx.specialNPCs:panelChaos(panel) end
    panel.Stage.Active=nil self.hosts[panel.Host]=nil
    self.cooldowns[panel.Host]=os.clock()+(setupError and 3 or c.Panel.HostCooldown)
    panel.Waiting=false panel.Gathering=false
    local ok,err=pcall(function() ctx.npcs:endPanel(panel,not panel.Entertainment and not success and not cancelled) end)
    if not ok then U.warn("Panel cleanup recovered: "..tostring(err)) end
    ctx:send(panel.Host,"PanelEnded",panel.Id)
    for p in pairs(panel.Attendees) do
        ctx:send(p,"PanelEnded",panel.Id)
        ctx:notice(p,panel.Entertainment and (reason or "The entertainment panel has ended.") or
            (success and "The panel ended without incident. Disturbing." or cancelled and "The panel was cancelled." or "The audience has filed a physical complaint."))
    end
    local data=ctx.profiles:get(panel.Host)
    local reward,approved=0,nil
    if success and data then
        reward=math.min(c.Panel.Reward,c.MaxMoney-data.Money)
        data.Money+=reward A.add(data,"PanelSuccess",1)
        -- Only the explicitly chosen certification qualifies its permit.
        if panel.PermitId and ctx.permits:panelSuccess(panel.Host,panel.PermitId) then approved=c.Permits[panel.PermitId].Name end
        ctx:state(panel.Host)
    elseif not success and not cancelled and data then A.add(data,"PanelFailure",1) end
    if not quiet then
        local headline=success and ("Successful panel! +$"..reward..(approved and " • Permit approved!" or ""))
            or (panel.Entertainment and reason and (reason.." No host reward.")) or cancelled and (reason or "Panel cancelled before the demonstration. No reward.") or "Panel failed. The audience demands a refund in violence."
        ctx:send(panel.Host,"PanelResult",{Id=panel.Id,Success=success,Cancelled=cancelled,Topic=panel.Topic.Name,Reward=reward,
            Approved=approved,Reason=reason,Headline=headline,Failures=panel.Failures,Round=panel.Round})
    end
end
function Panels:cancel(p,id)
    local panel=self.hosts[p]
    if panel and panel.Id==id then self:finish(panel,false,"You abandoned the panel.") end
end
function Panels:tick()
    local t,now=workspace:GetServerTimeNow(),os.clock()
    self:updateRooms()
    for _,stage in ipairs(self.stages) do
        local p=stage.Active
        if p then
            if p.Entertainment and not p.Gathering and p.Entertainment.Phase then
                -- Once the absurd event starts, a host death never strands the
                -- remaining audience. Only the original character can return.
                local ok,err=pcall(Absurd.tick,self,p,t,now)
                if not ok then
                    U.warn("Entertainment tick: "..tostring(err))
                    self:finish(p,false,"The convention misplaced the panel. Returning everyone.",false,true)
                end
            elseif not present(p.Host,stage,stage.Host,self.ctx.config.Panel.StageRadius,false) or p.Host.Character~=p.Character then
                self:finish(p,false,"You left the panel room or were incapacitated.")
            elseif p.Gathering and t>=p.StartAt then self:round(p)
            elseif p.Waiting and t>p.Deadline+(self.ctx.config.Panel.AnswerGrace or 0) then self:result(p,false)
            elseif p.Waiting then Challenge.tick(self,p) end
            if stage.Active==p then
                if now>=p.NextInvite and p.Round<=2 and (not p.Entertainment or p.Gathering) then
                    p.NextInvite=now+(self.ctx.config.Panel.InviteRetry or 5) self:invite(p)
                end
                if now>=p.NextRefresh then p.NextRefresh=now+1.5 self:refresh(p) end
            end
        end
    end
end
function Panels:remove(p)
    if self.hosts[p] then self:finish(self.hosts[p],false,"The host left the server.",true) end
    self.sessions[p]=nil self.cooldowns[p]=nil
    if self.roomContext then self.roomContext[p]=nil end
    for _,s in ipairs(self.stages) do
        if s.Active then
            s.Active.Attendees[p]=nil
            if s.Active.Entertainment then s.Active.Entertainment.People[p]=nil s.Active.Entertainment.Offers[p]=nil end
        end
    end
end
return Panels