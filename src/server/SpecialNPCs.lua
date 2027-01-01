-- v1.1.34 | Independent special-character registry. No shopper/combat ownership.
local Players=game:GetService("Players")
local SS=game:GetService("ServerStorage")
local Actors=require(script.Parent.Actors)
local Exact=require(script.Parent.ExactAssets)
local Anim=require(script.Parent.CrowdAnimation)
local U=require(script.Parent.Util)
local S={}
S.__index=S
local V=Vector3.new
local WHITE=Color3.fromRGB(230,230,255)
local BLACK=Color3.fromRGB(30,0,30)
local function live(r)
    return r and r.Model.Parent and r.Hum.Health>0
end
local function connected(model)
    if not model or not model:FindFirstChildOfClass("Humanoid") or not U.part(model,"HumanoidRootPart") or not U.part(model,"Head") then return false end
    local root=U.part(model,"HumanoidRootPart")
    local reached={[root]=true}
    local motors={}
    for _,o in ipairs(model:GetDescendants()) do
        if o:IsA("Motor6D") and o.Part0 and o.Part1 and o.Part0.Parent==model and o.Part1.Parent==model then
            motors[#motors+1]=o
        end
    end
    for _=1,#motors do
        for _,m in ipairs(motors) do
            if reached[m.Part0] or reached[m.Part1] then reached[m.Part0]=true reached[m.Part1]=true end
        end
    end
    local count=0 for _ in pairs(reached) do count+=1 end
    return reached[model.Head] and count>=7
end
local function clothes(model)
    if not model then return end
    local shirt,pants=model:FindFirstChildOfClass("Shirt"),model:FindFirstChildOfClass("Pants")
    if shirt and pants and shirt.ShirtTemplate~="" and pants.PantsTemplate~="" then return shirt,pants end
end
local function label(head,distance)
    local gui=Instance.new("BillboardGui")
    gui.Name="WCE_SpecialName" gui.Adornee=head gui.Size=UDim2.fromOffset(180,24)
    gui.StudsOffsetWorldSpace=V(0,head.Size.Y/2+1.35,0)
    gui.MaxDistance=distance gui.AlwaysOnTop=false gui.LightInfluence=0 gui.Parent=head
    local l=Instance.new("TextLabel")
    l.Size=UDim2.fromScale(1,1) l.BackgroundTransparency=1 l.Text="Venue Owner" l.TextColor3=WHITE
    l.TextSize=15 l.Font=Enum.Font.GothamBold l.TextStrokeColor3=BLACK l.TextStrokeTransparency=.35
    l.TextTruncate=Enum.TextTruncate.AtEnd l.Parent=gui
    return gui,l
end
local function speech(head,line,distance)
    local gui=Instance.new("BillboardGui") gui.Name="WCE_OwnerSpeech" gui.Adornee=head
    gui.Size=UDim2.fromOffset(246,77) gui.StudsOffsetWorldSpace=V(0,head.Size.Y/2+1.35,0)
    -- Offset in billboard-size units keeps the speech above (not over) the
    -- unchanged player-sized name at all camera distances.
    gui.SizeOffset=Vector2.new(0,.76) gui.MaxDistance=distance gui.AlwaysOnTop=false gui.LightInfluence=0
    local bubble=Instance.new("Frame") bubble.Size=UDim2.new(1,0,0,63)
    bubble.BackgroundColor3=WHITE bubble.BorderSizePixel=0 bubble.Parent=gui
    local corner=Instance.new("UICorner") corner.CornerRadius=UDim.new(0,11) corner.Parent=bubble
    local tail=Instance.new("Frame") tail.AnchorPoint=Vector2.new(.5,.5) tail.Position=UDim2.new(.5,0,0,62)
    tail.Size=UDim2.fromOffset(14,14) tail.Rotation=45 tail.BorderSizePixel=0 tail.BackgroundColor3=WHITE tail.Parent=gui
    local text=Instance.new("TextLabel") text.Position=UDim2.fromOffset(9,4) text.Size=UDim2.new(1,-18,1,-8)
    text.BackgroundTransparency=1 text.TextColor3=BLACK text.Font=Enum.Font.GothamMedium
    text.TextSize=14 text.TextWrapped=true text.Text=line text.Parent=bubble
    gui.Parent=head
    return gui
end
function S.new(ctx)
    local self=setmetatable({ctx=ctx,records={},byModel={},rng=Random.new(),nextSpawn=0},S)
    self.cfg=ctx.config.SpecialNPCs.VenueOwner
    self.nav=ctx.soloCrowd.nav
    self.ground=ctx.soloCrowd.ground
    if not self.cfg.Enabled then return self end
    local vault=Instance.new("Folder") vault.Name="WCE_InspectionEscrow" vault.Parent=SS self.vault=vault
    task.spawn(function()
        while not ctx.profiles.closing do
            task.wait(.2)
            local ok,err=pcall(self.tick,self,os.clock())
            if not ok and os.clock()>=(self.WarnAt or 0) then self.WarnAt=os.clock()+10 U.warn("Special NPC recovery: "..tostring(err)) end
        end
        self:finishLoan()
    end)
    return self
end
-- Prefer a creator-authored connected rig, then the already-installed
-- Creator Store suit official. A static clerk's real clothes may be used
-- on the native attendee rig without reusing its anchored body.
function S:template()
    local authored=Actors.template("VenueOwner")
    if connected(authored) then return authored:Clone(),"VenueOwner" end
    for _,name in ipairs({"SuitOfficials","SuitOfficialsAlternate","ShopOfficialFallback"}) do
        local source=Exact.template(name)
        local shirt,pants=clothes(source)
        -- These two source assets are specifically suited characters; a
        -- connected mesh-based rig may already have its outfit baked in.
        if connected(source) and (shirt and pants or name~="ShopOfficialFallback") then return source:Clone(),name end
        if shirt and pants then
            local base=Actors.template("AmbientShopper") or self.ctx.soloCrowd.template
            if connected(base) then
                local rig=base:Clone()
                for _,x in ipairs(rig:GetChildren()) do
                    if x:IsA("Shirt") or x:IsA("Pants") or x:IsA("ShirtGraphic") or x:IsA("Accessory") then x:Destroy() end
                end
                shirt:Clone().Parent=rig pants:Clone().Parent=rig
                local body=source:FindFirstChildOfClass("BodyColors")
                if body then
                    local old=rig:FindFirstChildOfClass("BodyColors") if old then old:Destroy() end
                    body:Clone().Parent=rig
                end
                return rig,name.." clothing"
            end
        end
    end
end
function S:spawn(now)
    if self.owner or now<self.nextSpawn or #Players:GetPlayers()==0 then return end
    self.nextSpawn=now+5
    local model,source=self:template()
    if not model then
        task.spawn(function() self.ctx.soloCrowd:getTemplate() end)
        if not self.assetWarned then
            self.assetWarned=true U.warn("Venue Owner needs a connected VenueOwner rig or the imported SuitOfficials clothing. Retrying without blocking the game.")
        end
        return
    end
    local markers=self.ctx.soloCrowd.spawn
    local root=U.part(model,"HumanoidRootPart")
    local hum=model:FindFirstChildOfClass("Humanoid")
    local pos,marker
    if #markers>0 then
        local start=self.rng:NextInteger(1,#markers)
        for i=0,#markers-1 do
            local candidate=markers[(start+i-1)%#markers+1]
            pos=self.ground:rootPosition(candidate,model)
            if pos then marker=candidate break end
        end
    end
    if not pos then model:Destroy() return end
    Actors.sanitize(model,false)
    for _,o in ipairs(model:GetDescendants()) do
        if o:IsA("BillboardGui") or o:IsA("Sound") or o:IsA("ForceField") or o:IsA("RemoteEvent") or o:IsA("RemoteFunction") then o:Destroy()
        elseif o:IsA("BasePart") then
            o.Anchored=false
            if o.Parent==model then
                o.CanCollide=o.Name=="Head" or o.Name=="Torso" or o.Name=="UpperTorso" or o.Name=="LowerTorso"
                o.CanQuery=true o.CanTouch=true
                o.CollisionGroup="Default"
            else o.CanCollide=false o.CanTouch=false o.CanQuery=false o.Massless=true end
        end
    end
    for _,attr in ipairs({"WCE_VisualActor","WCE_OfficialStatic","WCE_DisableRagdoll","WCE_CustomAnimation","WCE_Corpse","WCE_Ragdolled","WCE_Aggro","WCE_RagdollDeathAt"}) do model:SetAttribute(attr,nil) end
    model:RemoveTag("WCE_RageBaitTarget")
    model.Name="Venue Owner" model:SetAttribute("WCE_SpecialNPC","VenueOwner") model:SetAttribute("WCE_NPCRole","VenueOwner")
    hum.Health=hum.MaxHealth hum.WalkSpeed=self.cfg.WalkSpeed hum.AutoRotate=true
    hum.DisplayDistanceType=Enum.HumanoidDisplayDistanceType.None hum.HealthDisplayType=Enum.HumanoidHealthDisplayType.AlwaysOff
    hum:SetStateEnabled(Enum.HumanoidStateType.Seated,false)
    model:PivotTo(CFrame.new(pos)*marker.CFrame.Rotation*root.CFrame:ToObjectSpace(model:GetPivot()))
    model.Parent=self.ctx.runtime
    pcall(function() root:SetNetworkOwner(nil) end)
    local name,nameText=label(model.Head,self.ctx.config.Identity.PlayerDistance)
    local r={Model=model,Hum=hum,Root=root,Home=pos,Ambient=true,Kind="VenueOwner",PauseUntil=now+2,SpeechAt={},NameTag=name,NameText=nameText}
    self.owner=r self.records[1]=r self.byModel[model]=r
    self.nav:registerAmbient(r)
    Anim.start(r)
    if self.ctx.punch then self.ctx.punch.anim:prepare(model) end
    print("[WCE Special NPC] Venue Owner ready | "..source)
end
function S:record(model)
    local r=self.byModel[model]
    return live(r) and r or nil
end
function S:visible(r,position,model)
    return live(r) and not U.isDown(r.Model) and (position-r.Root.Position).Magnitude<=self.cfg.ObserveRadius
        and not self.ctx.hotel:anyRoomAt(position) and U.isClear(r.Root.Position,position,{r.Model,model})
end
function S:say(r,key,line,urgent)
    if not live(r) then return false end
    local now=os.clock()
    if now<(r.SpeechAt[key] or 0) or not urgent and now<(r.NextSpeech or 0) then return false end
    r.SpeechAt[key]=now+(urgent and 3 or 23) r.NextSpeech=now+self.cfg.SpeakCooldown
    if r.Bubble then r.Bubble:Destroy() end
    r.Bubble=speech(r.Model.Head,line,self.ctx.config.Identity.PlayerDistance)
    r.BubbleUntil=now+math.clamp(#line/15,4,8)
    return true
end
function S:eventAnnouncement(key,line)
    local r=self.owner
    if live(r) then self:say(r,"Calendar:"..key,line,true) end
    self.ctx:announce("Venue Owner: "..line)
end
function S:visitEvent(site)
    local r=self.owner
    if not live(r) or self.loan then return end
    local best,dist
    for _,marker in ipairs(self.ctx.soloCrowd.walk) do
        if self.ground:markerAllowed(marker) and self.nav:allows(r,marker.Position) then
            local v=site.CF:PointToObjectSpace(marker.Position)
            local inside=math.abs(v.X)<site.Width/2+2 and math.abs(v.Z)<site.Depth/2+2
            local d=(marker.Position-site.Center).Magnitude
            if not inside and (not dist or d<dist) then best,dist=marker.Position,d end
        end
    end
    if best then self.nav:stop(r) r.Goal=best r.GoalDeadline=os.clock()+40 r.PauseUntil=0 end
end
function S:face(r,character)
    local target=U.part(character,"HumanoidRootPart")
    if not target then return end
    local pos=r.Root.Position local point=V(target.Position.X,pos.Y,target.Position.Z)
    if (point-pos).Magnitude>.1 then r.Root.CFrame=CFrame.lookAt(pos,point) end
end
function S:observeFight(target,character)
    local r=self.owner
    if not live(r) or target==r.Model or character==r.Model then return end
    local npcs=self.ctx.npcs
    if not (npcs.byModel[target] or npcs.byModel[character]) then return end
    local root=U.part(target,"HumanoidRootPart")
    if root and self:visible(r,root.Position,target) then self:say(r,"Fight","Very realistic role play!") end
end
function S:observeWeapon(player,character)
    local r=self.owner
    if not player or not live(r) or player.Character~=character or self.loan and self.loan.Player==player then return end
    local root=U.part(character,"HumanoidRootPart")
    if root and self:visible(r,root.Position,character) then self:say(r,"Weapon","Amazing prop artists nowadays!") end
end
function S:observeRanged(player,character,origin,aim,range)
    local r=self.owner
    if not live(r) then return end
    local delta=r.Root.Position-origin
    local along=delta:Dot(aim)
    -- A shot directed through the owner's body is ignored, not complimented.
    if along>=0 and along<=range and (delta-aim*along).Magnitude<=3 then return end
    self:observeWeapon(player,character)
end
function S:panelChaos(panel)
    local r=self.owner
    local part=panel.Stage.Audience
    if live(r) and part and self:visible(r,part.Position,part) then self:say(r,"Panel","Wow I wonder what that one was about") end
end
function S:punchContact(model,player,character)
    local r=self:record(model)
    if not r then return false end
    if not U.isDown(r.Model) and not self.loan and os.clock()>=(r.NextBump or 0) then
        local now=os.clock() r.NextBump=now+3 r.PauseUntil=now+1
        self.nav:stop(r) self:face(r,character)
        if self.ctx.punch then self.ctx.punch.anim:play(r.Model,"Punch",function() return live(r) and not U.isDown(r.Model) end) end
        self:say(r,"Bump","Thanks for the fist bump bro",true)
    end
    return true -- deliberate harmless contact, never call npcPunch or damage
end
function S:finishLoan()
    local loan=self.loan
    if not loan then return end
    self.loan=nil
    self.ctx.gear:clearInspectionArt(loan.Visual)
    if loan.Art then loan.Art:Destroy() end
    self.ctx.gear:returnInspection(loan.Player,loan.Entry,loan.Character,self.vault,loan.Enabled)
end
function S:meleeContact(model,player,character,entry)
    local r=self:record(model)
    if not r then return false end
    if player and not self.loan and not U.isDown(r.Model) and os.clock()>=(r.NextInspect or 0) then
        local art,enabled,visual=self.ctx.gear:beginInspection(player,entry,character,r.Model,self.vault)
        if art then
            local now=os.clock()
            self.loan={Player=player,Character=character,Entry=entry,Art=art,Visual=visual,Enabled=enabled,Ends=now+self.cfg.InspectionSeconds,Compliment=now+1.2}
            r.NextInspect=now+self.cfg.InspectionSeconds+2
            r.PauseUntil=now+self.cfg.InspectionSeconds
            self.nav:stop(r) self:face(r,character)
            self:say(r,"Inspect","Oh, is that for the prop exhibition?",true)
        end
    end
    return true
end
function S:dodge(model,character,direction)
    local r=self:record(model)
    if not r then return false end
    local now=os.clock()
    if not U.isDown(r.Model) and not self.loan and now>=(r.NextDodge or 0) then
        r.NextDodge=now+.8
        local flat=V(direction.X,0,direction.Z)
        if flat.Magnitude>.05 then
            local side=V(-flat.Z,0,flat.X).Unit
            local from=r.Root.Position
            for _,sign in ipairs({1,-1}) do
                local to=from+side*(sign*3.4)
                if self.nav.Traffic:flatClear(r,from,to,self.nav.Policy,character)
                    and self.ground:rootAt(to,r.Model,nil,2.8) then
                    self.nav:stop(r) self.nav:forget(r)
                    r.DodgeUntil=now+.35
                    r.Hum.WalkSpeed=22 r.Hum:MoveTo(to)
                    break
                end
            end
        end
    end
    return true -- ray/projectile continues, even if a wall prevents a sidestep
end
function S:tick(now)
    local r=self.owner
    if not live(r) then
        if r then
            self:finishLoan()
            if not r.DeadAt then
                r.DeadAt=now self.nav:forget(r) Anim.destroy(r)
                if r.NameTag then r.NameTag:Destroy() end
                if r.Bubble then r.Bubble:Destroy() r.Bubble=nil end
            end
            if now-r.DeadAt>=self.cfg.RespawnSeconds then
                if self.ctx.punch then self.ctx.punch.anim:forget(r.Hum) end
                self.byModel[r.Model]=nil self.records[1]=nil self.owner=nil
                if r.Model.Parent then r.Model:Destroy() end
                self.nextSpawn=now
            end
        end
        self:spawn(now) return
    end
    if r.Bubble and now>=r.BubbleUntil then
        r.Bubble:Destroy() r.Bubble=nil
    end
    if self.loan then
        local loan=self.loan
        if not self.ctx.gear:inspectionCurrent(loan.Player,loan.Entry,loan.Character,self.vault) or U.isDown(r.Model) or now>=loan.Ends then
            self:finishLoan()
        elseif not loan.Said and now>=loan.Compliment then
            loan.Said=true self:say(r,"Compliment","Fantastic craftsmanship! It almost looks real.",true)
        end
    end
    Anim.update(r,U.isDown(r.Model),now)
    if U.isDown(r.Model) then self.nav:forget(r) return end
    if r.DodgeUntil then
        if now<r.DodgeUntil then return end
        r.DodgeUntil=nil self.nav:stop(r)
    end
    r.Hum.WalkSpeed=self.cfg.WalkSpeed
    if self.loan or now<(r.PauseUntil or 0) then return end
    if not r.Goal or now>(r.GoalDeadline or 0) then
        self.nav:stop(r) r.Goal=nil
        local list=self.ctx.soloCrowd.walk
        if #list>0 then
            local start=self.rng:NextInteger(1,#list)
            for i=0,#list-1 do
                local m=list[(start+i-1)%#list+1]
                if self.ground:markerAllowed(m) and self.nav:allows(r,m.Position) and (r.Root.Position-m.Position).Magnitude>10 then
                    r.Goal=m.Position r.GoalDeadline=now+40 break
                end
            end
        end
        if not r.Goal then r.PauseUntil=now+3 return end
    end
    local result=self.nav:walk(r,r.Goal,false,3.5)
    if result=="Arrived" or result=="Failed" then self.nav:stop(r) r.Goal=nil r.PauseUntil=now+self.rng:NextInteger(2,5) end
end
return S
