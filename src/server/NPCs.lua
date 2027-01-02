-- Merchandise shoppers, wardrobes, crowd movement and angry attendees | v1.1.10
local ReplicatedStorage=game:GetService("ReplicatedStorage")
local Nav=require(script.Parent.CrowdNavigation)
local T=require(script.Parent.CrowdTuning)
local Anim=require(script.Parent.CrowdAnimation)
local U=require(script.Parent.Util)
local C=require(script.Parent.ClassicClothing)
local Dialogue=require(script.Parent.NPCDialogue)
local NPCs={}
NPCs.__index=NPCs
function NPCs.new(ctx)
    local self=setmetatable({ctx=ctx,records={},byModel={},events={},rng=Random.new(),nextShop=0,nav=Nav.get(ctx)},NPCs)
    for _,folder in ipairs({ctx.map.NPCShoppers,ctx.map.PanelAttendees,ctx.map.DealerBuyers}) do
        for _,model in ipairs(U.children(folder)) do
            if #self.records>=ctx.config.Booth.MaxNPCs then U.warn("Shopper cap reached.") break end
            local r=self:register(model,folder==ctx.map.DealerBuyers and model:GetAttribute("MobileShopper")~=true,folder==ctx.map.DealerBuyers and "Dealer" or "Attendee")
            if not r and folder~=ctx.map.DealerBuyers then U.warn("Shopper rig missing Humanoid or HumanoidRootPart: "..model.Name) end
        end
    end
    task.spawn(function()
        while not ctx.profiles.closing do task.wait(T.MoveTick) self:tick() end
    end)
    return self
end
function NPCs:population()
    local count=0
    for _,r in ipairs(self.records) do if not r.PanelExtra then count+=1 end end
    return count
end
function NPCs:register(model,fixed,role,panelExtra)
    local cap=self.ctx.config.Booth.MaxNPCs
    if not model:IsA("Model") or self.byModel[model] then return nil end
    if panelExtra then
        local reserve=self.ctx.config.Panel.SpawnReserve or 16
        if #self.records-self:population()>=reserve or #self.records>=cap+reserve then return nil end
    elseif self:population()>=cap then return nil end
    local hum=model:FindFirstChildOfClass("Humanoid")
    local root=U.part(model,"HumanoidRootPart")
    if not hum or not root then return nil end
    if root.Anchored then U.warn("Anchored shopper HumanoidRootPart: "..model.Name.." (unanchor the rig to enable walking).") end
    pcall(function() root:SetNetworkOwner(nil) end)
    if role~="Tutorial" then U.scaleNPCHealth(hum,self.ctx.config.AttendeeCombat.HealthMultiplier) end
    local booth=self.ctx.config.Booth
    self.Registered=(self.Registered or 0)+1
    local premium=booth.NPCPremiumEvery and self.Registered%booth.NPCPremiumEvery==0
    local cap=premium and booth.NPCPremiumBudget or booth.NPCBudget
    local r={Model=model,Hum=hum,Root=root,Home=root.Position,Fixed=fixed,PanelExtra=panelExtra==true,
        Budget=cap,BudgetCap=cap,RechargeAt=os.clock()+self.ctx.config.Booth.RechargeSeconds,
        BuyAt=0,Wardrobe={},Owned={},LastPurchase={},LastBudgetAt=os.clock()}
    self.byModel[model]=r table.insert(self.records,r)
    if not fixed and not root.Anchored and role~="Tutorial" then model:AddTag("WCE_RageBaitTarget") end
    if self.ctx.identity then self.ctx.identity:markNPC(model,role or "Attendee") end
    Anim.start(r)
    return r
end
-- Event actors use the same combat registry without being assigned a
-- second simultaneous path by the ordinary shopping loop.
function NPCs:registerEvent(r)
    if self.byModel[r.Model] then return false end
    U.scaleNPCHealth(r.Hum,self.ctx.config.AttendeeCombat.HealthMultiplier)
    r.Event=true r.Owned=r.Owned or {} r.LastPurchase=r.LastPurchase or {}
    self.events[r.Model]=r self.byModel[r.Model]=r
    if not r.Root.Anchored then r.Model:AddTag("WCE_RageBaitTarget") end
    return true
end
function NPCs:unregisterEvent(r)
    if self.events[r.Model]~=r then return end
    self.events[r.Model]=nil
    r.Model:RemoveTag("WCE_RageBaitTarget")
    if self.byModel[r.Model]==r then self.byModel[r.Model]=nil end
    if self.ctx.gear then self.ctx.gear:removeNPC(r) end
    self:calm(r)
end
function NPCs:unregister(r)
    if r.Panel or r.Rage or r.Booth or r.Machine or r.PanelDimension or r.ChaosPanel then return false end
    if self.ctx.gear then self.ctx.gear:removeNPC(r) end
    self:restoreSeatState(r)
    self.nav:forget(r) Anim.destroy(r)
    self.byModel[r.Model]=nil
    r.Model:RemoveTag("WCE_RageBaitTarget")
    for i,x in ipairs(self.records) do if x==r then table.remove(self.records,i) break end end
    return true
end
function NPCs:alive(r)
    return r.Model:IsDescendantOf(workspace) and r.Root:IsDescendantOf(workspace) and r.Hum.Health>0
end
-- Premium shoppers save part of their existing budget for currently listed
-- lasers. No free money, additional NPCs or price change.
function NPCs:spendable(r,id)
    local item=self.ctx.config.Items[id]
    local regular=self.ctx.config.Booth.NPCBudget
    if self.LaserReserve and regular and (r.BudgetCap or 0)>regular and item and item.Category~="Laser" then
        return math.max(0,r.Budget-self.LaserReserve)
    end
    return r.Budget
end
function NPCs:affordReason(r,id,price,quantity)
    quantity=quantity or 1
    local c=self.ctx.config
    local item=c.Items[id]
    if not item or item.NPCShop==false then return "Not NPC merchandise" end
    if self.ctx.assetReady and not self.ctx.assetReady(item) then return "Asset unavailable" end
    if item.GearKind and (not self.ctx.gear or not self.ctx.gear:ready(r,id)) then return "Equipment not ready" end
    if C.isClassic(item) and (not self.ctx.clothing or not self.ctx.clothing:ready(item)) then return "Clothing unavailable" end
    if not self:alive(r) or U.isDown(r.Model) or r.Rage or r.ChaosPanel or r.PanelDimension then return "Customer unavailable" end
    if r.BuyAt>os.clock() then return "Checkout cooldown" end
    if not U.integer(quantity,1,T.MaxDealerBatch) then return "Invalid quantity" end
    if not U.integer(price,1,c.MaxMoney or 1000000000) then return "Invalid price" end
    if ((r.Owned and r.Owned[id]) or 0)+quantity>100 then return "Inventory full" end
    if price>item.SellPrice*c.Booth.NPCPriceMultiplier then return "Price over demand limit" end
    if self:spendable(r,id)<price*quantity then return "Saving shopping budget" end
    if os.clock()-((r.LastPurchase and r.LastPurchase[id]) or -math.huge)<T.RepeatPurchaseSeconds then return "Repeat purchase cooldown" end
    return nil
end
function NPCs:afford(r,id,price,quantity)
    return self:affordReason(r,id,price,quantity)==nil
end
function NPCs:machineAfford(r,id,price)
    local item=self.ctx.config.Items[id]
    return item and (not self.ctx.assetReady or self.ctx.assetReady(item)) and (not item.GearKind or self.ctx.gear and self.ctx.gear:ready(r,id)) and (not C.isClassic(item) or self.ctx.clothing and self.ctx.clothing:ready(item)) and self:alive(r) and not U.isDown(r.Model) and not r.Panel and not r.Rage and not r.ChaosPanel and not r.PanelDimension and r.BuyAt<=os.clock() and self:spendable(r,id)>=price
        and self.ctx.config.Items[id]~=nil
        and (r.Owned[id] or 0)<100
end
function NPCs:buyer(model,part,id,price)
    local direct=self.byModel[model]
    if direct then return not direct.Panel and not direct.Rage and not direct.Booth and self:afford(direct,id,price) and direct or nil end
    local best,dist=nil,20
    for _,r in ipairs(self.records) do
        local d=(r.Root.Position-part.Position).Magnitude
        if d<dist and not r.Panel and not r.Rage and not r.Booth and self:afford(r,id,price) then best,dist=r,d end
    end
    return best
end
local function sanitize(instance)
    for _,x in ipairs(instance:GetDescendants()) do
        if x:IsA("LuaSourceContainer") or x:IsA("ProximityPrompt") then x:Destroy()
        elseif x:IsA("BasePart") then x.Anchored=false x.CanCollide=false x.CanTouch=false x.CanQuery=false x.Massless=true end
    end
end
function NPCs:wear(r,id)
    local item=self.ctx.config.Items[id]
    local slot=item.WearSlot
    if not slot then return end
    if C.isClassic(item) then return self.ctx.clothing and self.ctx.clothing:wear(r.Model,item) end
    local assets=ReplicatedStorage.WCE:FindFirstChild("Assets")
    local wearables=assets and assets:FindFirstChild("Wearables")
    local template=wearables and wearables:FindFirstChild(item.Template)
    if slot=="Hat" then
        if self.ctx.assetReady and not self.ctx.assetReady(item) then return false end
        local previous=r.Model:FindFirstChild("WCE_WornHat")
        local attached=false
        if template and template.Archivable and template:IsA("Accessory") then
            local clone=template:Clone() clone.Name="WCE_WornHat" sanitize(clone)
            for _,name in ipairs({"AccessoryWeld","AccessoryRigidConstraint"}) do
                local stale=clone:FindFirstChild(name,true)
                if stale then stale:Destroy() end
            end
            local ok=pcall(function() r.Hum:AddAccessory(clone) end)
            local handle=clone:FindFirstChild("Handle")
            attached=ok and handle and (handle:FindFirstChild("AccessoryWeld")~=nil or clone:FindFirstChild("AccessoryRigidConstraint",true)~=nil)
            if not attached and handle and handle:IsA("BasePart") then
                -- Support historic R6 rigs missing standard head attachments.
                local head=U.part(r.Model,"Head")
                local attachment=handle:FindFirstChild("HatAttachment") or handle:FindFirstChild("HairAttachment")
                if head and attachment and attachment:IsA("Attachment") then
                    local target=head:FindFirstChild(attachment.Name)
                    local at=target and target:IsA("Attachment") and target.CFrame or CFrame.new(0,head.Size.Y/2,0)
                    clone.Parent=r.Model
                    handle.CFrame=head.CFrame*at*attachment.CFrame:Inverse()
                    local joint=Instance.new("Weld") joint.Name="AccessoryWeld"
                    joint.Part0=head joint.Part1=handle joint.C0=at joint.C1=attachment.CFrame joint.Parent=handle
                    attached=true
                end
            end
            if not attached then clone:Destroy() end
        end
        if attached and previous then previous:Destroy() end
        return attached
    end
end
function NPCs:purchase(r,id,price,quantity)
    quantity=quantity or 1
    if r.Rage or not U.integer(quantity,1,T.MaxDealerBatch) or not U.integer(price,1,self.ctx.config.MaxMoney)
        or r.Budget<price*quantity or ((r.Owned and r.Owned[id]) or 0)+quantity>100 then return false end
    -- A classic clothing purchase must fit successfully before any money changes hands.
    local item=self.ctx.config.Items[id]
    if not item or self.ctx.assetReady and not self.ctx.assetReady(item) or self:spendable(r,id)<price*quantity then return false end
    local presentation
    if item.GearKind then
        if not self.ctx.gear or not self.ctx.gear:ready(r,id) then return false end
        local ok,equipped,detail=pcall(function()
            if self.ctx.gear.npcPurchase then return self.ctx.gear:npcPurchase(r,id) end
            return self.ctx.gear:npcEquip(r,id)
        end)
        if not ok or not equipped then
            if os.clock()>=(r.NextEquipWarnAt or 0) then
                r.NextEquipWarnAt=os.clock()+20
                U.warn("NPC equipment checkout "..id..": "..tostring(ok and detail or equipped))
            end
            return false
        end
        presentation=detail
    end
    if C.isClassic(item) or item.WearSlot=="Hat" then
        local ok,worn=pcall(function() return self:wear(r,id) end)
        if not ok or not worn then
            if not ok then U.warn("Wardrobe visual failed: "..tostring(worn)) end
            return false
        end
    end
    r.Budget-=price*quantity
    r.BuyAt=os.clock()+(r.Fixed and 4 or T.PurchaseCooldown)
    r.LastPurchase=r.LastPurchase or {}
    r.LastPurchase[id]=os.clock()
    r.Wardrobe[item.WearSlot or id]=id
    r.Owned[id]=math.min(100,(r.Owned[id] or 0)+quantity) -- session inventory for future equipment/consumables.
    r.Model:SetAttribute("WCE_LastPurchase",id)
    r.Model:SetAttribute("WCE_LastPurchaseQuantity",quantity)
    if item.WearSlot then r.Model:SetAttribute("WCE_Wearing_"..item.WearSlot,id) end
    if not C.isClassic(item) and item.WearSlot~="Hat" and not item.GearKind then
        local ok,err=pcall(function()
            self:wear(r,id)
        end)
        if not ok then U.warn("Wardrobe visual failed: "..tostring(err)) end
    end
    pcall(function()
        local cfg=self.ctx.config.TransactionFeel
        local gear=self.ctx.gear and self.ctx.gear.npcs and self.ctx.gear.npcs[r]
        if cfg and cfg.Enabled and Anim.grab and (presentation=="Reach" or not item.GearKind and not (gear and gear.Tool)) then
            if Anim.grab(r,os.clock()) then r.PurchaseShowUntil=os.clock()+.58 end
        end
        if cfg and cfg.Enabled and self.rng:NextNumber()<(cfg.CustomerCommentChance or .08)
            and os.clock()>=(self.NextCustomerComment or 0) then
            local lines={"Cool stuff!","Awesome!","Neat!","Nice find.","Absolutely necessary.","Money well spent."}
            self.NextCustomerComment=os.clock()+5
            Dialogue.show(U.part(r.Model,"Head"),lines[self.rng:NextInteger(1,#lines)],false,2.6)
        end
    end)
    return true
end
function NPCs:walk(r,goal,exclude,arrival)
    return self.nav:walk(r,goal,exclude~=nil and exclude:IsA("Model"),arrival,exclude)
end
function NPCs:stop(r)
    self.nav:stop(r)
end
function NPCs:releaseShop(r,failed,reason)
    local stand=r.Booth
    if stand and failed then
        r.FailedStands=r.FailedStands or {}
        r.FailedStands[stand]=os.clock()+T.FailedStandSeconds
        stand.LastFailure=os.clock() stand.LastFailureReason=reason or "Approach or route blocked"
    end
    if r.Machine and self.ctx.machines then self.ctx.machines:releaseNPC(r.Machine,r) end
    r.StandPreview=nil r.Booth=nil r.Machine=nil r.ShopGoal=nil r.ShopAlternatives=nil r.ShopIndex=nil r.ShopStarted=nil
    r.BrowseUntil=nil r.Wander=nil r.TryAt=os.clock()+2
    self.nav:stop(r)
    if stand and r.Ambient and self.ctx.soloCrowd and self.ctx.soloCrowd.afterStand then
        self.ctx.soloCrowd:afterStand(r,os.clock())
    end
end
function NPCs:invite(panel)
    local c=self.ctx.config.Panel
    local candidates,used={},{}
    local count,idle=0,0
    panel.Rejected=panel.Rejected or {}
    for r in pairs(panel.NPCs) do
        if r.Panel==panel and self:alive(r) and not U.isDown(r.Model) then
            count+=1 if r.PanelSeat then used[r.PanelSeat]=true end
        else
            panel.NPCs[r]=nil
            if r.Panel==panel then r.Panel=nil r.Seat=nil r.PanelSeat=nil r.PanelArrived=nil self:stop(r) end
            panel.Rejected[r]=true
        end
    end
    for _,r in ipairs(self.records) do
        if not r.Fixed and not r.Panel and not r.Rage and not r.Booth and not r.Machine and not r.PanelDimension and not r.ChaosPanel and self:alive(r) and not U.isDown(r.Model) then
            idle+=1
            if not panel.Rejected[r] and (r.Root.Position-panel.Stage.Audience.Position).Magnitude<=(c.InviteRadius or 100)
                and self.nav:allows(r,panel.Stage.Audience.Position) then table.insert(candidates,r) end
        end
    end
    table.sort(candidates,function(a,b) return (a.Root.Position-panel.Stage.Audience.Position).Magnitude<(b.Root.Position-panel.Stage.Audience.Position).Magnitude end)
    local budget=math.min(c.AudienceCap-count,math.max(count==0 and idle>0 and 1 or 0,idle-(c.IdleReserve or 5)))
    for _,r in ipairs(candidates) do
        if budget<=0 then break end
        for index=1,c.AudienceCap do
            local seat=panel.Stage.Seats[index]
            local position=seat and seat.Position
            -- Explicit bounded rooms never use invented positions across a wall.
            if not position and not panel.Stage.Room then
                position=panel.Stage.Audience.Position+Vector3.new(((index-1)%4-1.5)*3,0,math.floor((index-1)/4)*3)
            end
            if position and not used[index] and self.nav:allows(r,position) then
                if not panel.Stage.Room or U.inside(panel.Stage.Room,position) then
                    used[index]=true budget-=1
                    self:releaseShop(r,false)
                    r.Panel=panel r.Seat=position r.PanelSeat=index r.PanelArrived=false r.PanelAssigned=os.clock()
                    panel.NPCs[r]=true
                    r.Model:SetAttribute("WCE_CrowdGoal","Panel: "..panel.Stage.Model.Name)
                    break
                end
            end
        end
    end
end
-- Retaliation is private to the injured attendee, not a staff misconduct
-- report or a crowd-wide alarm. Cancel conflicting commercial/navigation jobs.
-- General combat actors: registered attendees/event characters and staff.
-- Staff are targets but still do not enforce (or retaliate over) violence.
function NPCs:actor(model)
    local r=self.byModel[model]
    if r then return r end
    for _,staff in ipairs(self.ctx.staff and self.ctx.staff.staff or {}) do
        if staff.Model==model then return staff end
    end
end
function NPCs:setRage(r,player,character,other,now,seconds,reason)
    local prior=r.Rage
    if not prior or prior.Player~=player or prior.Character~=character then
        if r.Panel then
            r.Panel.NPCs[r]=nil
            r.Panel.Rejected=r.Panel.Rejected or {} r.Panel.Rejected[r]=true
            r.Panel=nil r.Seat=nil r.PanelSeat=nil r.PanelArrived=nil
        end
        self:releaseShop(r,false)
        r.Explore=nil r.DenReturn=nil r.Wander=nil
        if r.Event then r.Pursuit=nil r.Goal=nil r.NextGoal=0 end
        if r.Hum.SeatPart then self:leaveSeat(r,now) end
        r.Rage={Player=player,Character=character,Other=other,Until=now+seconds,
            AttackAt=math.max(now,prior and prior.AttackAt or now),Reason=reason}
        r.Model:SetAttribute("WCE_Aggro",true)
        r.Model:SetAttribute("WCE_CrowdGoal","Angry attendee")
        if self.ctx.punch then self.ctx.punch.anim:prepare(r.Model) end
        return true
    end
    prior.Until=math.max(prior.Until,now+seconds)
    return true
end
function NPCs:canRage(r,root)
    return root and self:alive(r) and not r.ConventionParticipant and not r.Fixed and not r.Root.Anchored
        and r.Model:GetAttribute("WCE_NPCRole")~="Tutorial"
        and not self.ctx.hotel:anyRoomAt(root.Position) and not self.ctx.hotel:anyRoomAt(r.Root.Position)
end
function NPCs:beginRage(r,player,character,now,seconds,reason)
    local root=player and U.root(player)
    if not root or player.Character~=character or not self.ctx.profiles:get(player) or not self:canRage(r,root) then return false end
    return self:setRage(r,player,character,nil,now,seconds,reason)
end
function NPCs:beginNPCrage(r,other,now,seconds,reason)
    if not other or other==r or not self:alive(other) or not self:canRage(r,other.Root)
        or other.Model:GetAttribute("WCE_NPCRole")=="Tutorial" then return false end
    return self:setRage(r,nil,other.Model,other,now,seconds,reason)
end
function NPCs:provoked(model,player,character)
    local r=self.byModel[model]
    if not r then return false end
    return self:beginRage(r,player,character,os.clock(),self.ctx.config.AttendeeCombat.RetaliationSeconds,"Attacked")
end
function NPCs:provokedNPC(model,character)
    local r=self.byModel[model]
    if not r or model==character then return false end
    return self:beginNPCrage(r,self:actor(character),os.clock(),self.ctx.config.AttendeeCombat.RetaliationSeconds,"Attacked")
end
function NPCs:calm(r)
    if not r.Rage then return end
    r.Rage=nil
    if r.Model.Parent then r.Model:SetAttribute("WCE_Aggro",nil) r.Model:SetAttribute("WCE_CrowdGoal",nil) end
    self:stop(r)
end
function NPCs:rageStep(r,now)
    local ctx,c=self.ctx,self.ctx.config
    local rage=r.Rage
    if not rage then return false end
    local target=rage.Player or (rage.Other and {Character=rage.Other.Model})
    local root,hum
    if target then root,hum=U.root(target) end
    local valid=rage.Player and ctx.profiles:get(rage.Player) or rage.Other and self:actor(rage.Other.Model)==rage.Other and self:alive(rage.Other)
    if not root or not valid or target.Character~=rage.Character or now>=rage.Until
        or not self.nav:allows(r,root.Position) or ctx.hotel:anyRoomAt(root.Position)
        or ctx.hotel:anyRoomAt(r.Root.Position) then
        self:calm(r) return false
    end
    r.Hum.WalkSpeed=ctx.gear and ctx.gear.npcSpeed and ctx.gear:npcSpeed(r,c.Panel.NPCChaseSpeed) or c.Panel.NPCChaseSpeed
    if ctx.gear then ctx.gear:prepareCombat(r,now) end
    local distance=(r.Root.Position-root.Position).Magnitude
    local punchRange=c.AttendeeCombat.PunchRange
    local attackRange=ctx.gear and ctx.gear:attackRange(r) or punchRange
    if distance>math.max(c.AttendeeCombat.LoseDistance,attackRange+3) then self:calm(r) return false end
    if U.isDown(target.Character) then self:stop(r) return true end
    if distance<=attackRange and U.isClear(r.Root.Position,root.Position,{r.Model,target.Character}) then
        self:stop(r)
        if now>=rage.AttackAt then
            rage.AttackAt=now+c.Panel.RageAttackCooldown
            if not (ctx.npcUse and ctx.npcUse(r,target,hum)) and distance<=punchRange then
                if ctx.punch then
                    ctx.punch:npcPunch(r,target,c.Panel.RageDamage,punchRange,function()
                        return r.Rage==rage and os.clock()<rage.Until
                    end)
                elseif ctx.gear then ctx.gear:damage(target.Character,hum,c.Panel.RageDamage,nil,r.Model)
                else hum:TakeDamage(c.Panel.RageDamage) end
            end
        end
    elseif self:walk(r,root.Position,target.Character)=="Failed" then self:stop(r) end
    return true
end
local function faceHost(r,host)
    local root=U.root(host)
    if not root or r.Root.Anchored then return end
    local d=root.Position-r.Root.Position
    local flat=Vector3.new(d.X,0,d.Z)
    if flat.Magnitude>.1 and r.Root.CFrame.LookVector:Dot(flat.Unit)<.995 then
        r.Root.CFrame=CFrame.lookAt(r.Root.Position,r.Root.Position+flat)
    end
end
function NPCs:reactPanel(panel,positive)
    local now=os.clock()
    for r in pairs(panel.NPCs) do
        if r.Panel==panel and r.PanelArrived and r.Seat and self:alive(r)
            and not U.isDown(r.Model) and not r.PracticePanel
            and (r.Root.Position-r.Seat).Magnitude<=5 then
            self:stop(r)
            faceHost(r,panel.Host)
            Anim.react(r,positive,now)
            r.PanelReactionUntil=now+1.2
        end
    end
end
function NPCs:endPanel(panel,angry)
    for r in pairs(panel.NPCs) do
        if r.Panel==panel then
            local arrived=r.PanelArrived and r.Seat and (r.Root.Position-r.Seat).Magnitude<=5 and (not panel.Stage.Room or U.inside(panel.Stage.Room,r.Root.Position))
            r.Panel=nil r.Seat=nil r.PanelSeat=nil r.PanelArrived=nil self:stop(r)
            if angry and arrived and self:alive(r) and (r.Root.Position-panel.Stage.Audience.Position).Magnitude<=self.ctx.config.Panel.AudienceRadius then
                self:beginRage(r,panel.Host,panel.Character,os.clock(),self.ctx.config.Panel.RageSeconds,"Bad panel")
            end
        end
    end
end
-- A short rest is fine, but never let a Seat trap a shopper. Suppress the
-- seated state only on this Humanoid; do not disable real couches for players.
local SEAT_MIN,SEAT_MAX,SEAT_COOLDOWN=5,10,12
function NPCs:seatCooldown(r,now)
    if not r.SeatUntil or now>=r.SeatUntil then
        r.SeatUntil=now+SEAT_COOLDOWN
        local ok,enabled=pcall(function() return r.Hum:GetStateEnabled(Enum.HumanoidStateType.Seated) end)
        r.SeatStateBefore=ok and enabled==true
        pcall(function() r.Hum:SetStateEnabled(Enum.HumanoidStateType.Seated,false) end)
    end
end
function NPCs:restoreSeatState(r)
    if r.SeatUntil then
        if r.SeatStateBefore then pcall(function() r.Hum:SetStateEnabled(Enum.HumanoidStateType.Seated,true) end) end
        r.SeatUntil=nil r.SeatStateBefore=nil
    end
end
function NPCs:leaveSeat(r,now)
    local hum,seat=r.Hum,r.Hum.SeatPart
    r.RestingSeat=nil r.RestUntil=nil
    self:seatCooldown(r,now)
    -- Remove only a standard SeatWeld whose character end belongs to THIS NPC.
    -- SeatPart is read-only and seats themselves remain usable by players.
    if seat and seat.Occupant==hum then
        local weld=seat:FindFirstChild("SeatWeld")
        if weld and weld:IsA("Weld") and weld.Part0==seat and weld.Part1 and weld.Part1:IsDescendantOf(r.Model) then
            weld:Destroy()
        end
    end
    hum.Sit=false
    if not U.isDown(r.Model) then pcall(function() hum:ChangeState(Enum.HumanoidStateType.GettingUp) end) end
    self.nav:forget(r)
end
function NPCs:seatStep(r,now)
    local hum,seat=r.Hum,r.Hum.SeatPart
    if r.SeatUntil and now>=r.SeatUntil then self:restoreSeatState(r) end
    if not seat or not hum.Sit then
        if r.RestingSeat then
            r.RestingSeat=nil r.RestUntil=nil
            self:seatCooldown(r,now) self.nav:forget(r)
        end
        return false
    end
    if r.SeatUntil or r.Fixed or r.Panel or r.Rage or r.Booth or r.Machine or not seat:IsA("Seat") then
        self:leaveSeat(r,now)
        return false
    end
    if r.RestingSeat~=seat then
        r.RestingSeat=seat r.RestUntil=now+math.random(SEAT_MIN,SEAT_MAX)
        self.nav:forget(r)
    end
    if now>=r.RestUntil then self:leaveSeat(r,now) return false end
    return true
end
local function baitBubble(model,root,rng,isNPC)
    local lines={"Your badge is on backwards.","Actually, this isn't a convention.","Your panel had no chairs.","That hat is technically a bowl."}
    local line=lines[rng:NextInteger(1,#lines)]
    if isNPC and Dialogue and Dialogue.show then
        Dialogue.show(U.part(model,"Head") or root,line,false,3)
        return
    end
    local bubble=Instance.new("BillboardGui")
    bubble.Name="WCE_RageBait" bubble.Adornee=U.part(model,"Head") or root
    bubble.Size=UDim2.fromOffset(185,48) bubble.StudsOffset=Vector3.new(0,2,0)
    bubble.MaxDistance=35 bubble.AlwaysOnTop=false bubble.Parent=model
    local text=Instance.new("TextLabel") text.Size=UDim2.fromScale(1,1) text.BackgroundTransparency=.2
    text.BackgroundColor3=Color3.fromRGB(30,0,30) text.TextColor3=Color3.fromRGB(230,230,255)
    text.TextWrapped=true text.TextSize=14 text.Font=Enum.Font.GothamMedium
    text.Text=line text.Parent=bubble
    game:GetService("Debris"):AddItem(bubble,3)
end
-- A player who completed the lesson gets the same nuisance ability for
-- this server visit. The server validates the actual nearby NPC and cooldown.
function NPCs:playerBait(player,model)
    if not player:GetAttribute("WCE_RageBaitTrained") or not self.ctx.profiles:get(player)
        or (player:GetAttribute("WCE_RageBaitReadyAt") or 0)>os.clock()
        or self.ctx.panels and (self.ctx.panels:inDimension(player) or self.ctx.panels:blocksEquipment(player)) then return false end
    local r=self.byModel[model]
    local root=U.root(player)
    if not root or U.isDown(player.Character) or not r or r.Rage or r.Panel or r.ChaosPanel
        or not self:canRage(r,root) or (root.Position-r.Root.Position).Magnitude>12
        or not U.isClear(root.Position,r.Root.Position,{player.Character,r.Model}) then return false end
    if self:beginRage(r,player,player.Character,os.clock(),self.ctx.config.AttendeeCombat.RetaliationSeconds,"Rage baited") then
        player:SetAttribute("WCE_RageBaitReadyAt",os.clock()+10)
        baitBubble(player.Character,root,self.rng)
        return true
    end
    return false
end
function NPCs:bait(r,now)
    if not r.RageBaitAt or now<r.RageBaitAt or r.Rage or r.Panel or r.ChaosPanel or r.PanelDimension or r.Fixed or r.Booth or r.Machine then return end
    r.RageBaitAt=now+self.rng:NextNumber(12,30)
    local candidates={}
    for _,other in ipairs(self.records) do
        if other~=r and not other.Fixed and not other.Rage and not other.Panel and not other.ChaosPanel and not other.PanelDimension
            and self:alive(other) and not U.isDown(other.Model)
            and (other.Root.Position-r.Root.Position).Magnitude<=12
            and U.isClear(r.Root.Position,other.Root.Position,{r.Model,other.Model}) then candidates[#candidates+1]=other end
    end
    if #candidates==0 then return end
    local victim=candidates[self.rng:NextInteger(1,#candidates)]
    if self:beginNPCrage(victim,r,now,self.ctx.config.AttendeeCombat.RetaliationSeconds,"Rage baited") then
        baitBubble(r.Model,r.Root,self.rng,true)
    end
end
function NPCs:step(r,now,think)
    local ctx,c=self.ctx,self.ctx.config
    if not self:alive(r) then
        if self.ctx.gear then self.ctx.gear:removeNPC(r) end
        self:restoreSeatState(r)
        self.nav:forget(r) Anim.destroy(r)
        if r.Machine and ctx.machines then ctx.machines:releaseNPC(r.Machine,r) end
        r.StandPreview=nil r.Booth=nil r.Machine=nil
        self:calm(r)
        if r.Panel then r.Panel.NPCs[r]=nil r.Panel=nil r.Seat=nil r.PanelSeat=nil r.PanelArrived=nil end
        return
    end
    if U.isDown(r.Model) then
        if not r.Down then
            if r.Hum.SeatPart then self:leaveSeat(r,now) end
            self:releaseShop(r,false)
            self.nav:forget(r) r.Down=true
        end
        Anim.update(r,true,now)
        return
    end
    r.Down=nil
    if not r.Anim then Anim.start(r) end
    local resting=self:seatStep(r,now)
    Anim.update(r,false,now)
    local elapsed=math.max(0,now-(r.LastBudgetAt or now))
    r.LastBudgetAt=now
    r.Budget=math.min(r.BudgetCap or c.Booth.NPCBudget,r.Budget+elapsed*math.max(c.Booth.BudgetRecharge,T.MinimumRecharge)/math.max(1,c.Booth.RechargeSeconds))
    if r.Fixed or resting then return end
    if r.PanelReactionUntil then
        if now<r.PanelReactionUntil and (not r.Rage or r.Rage.Reason=="Bad panel") then
            self:stop(r)
            if r.Panel then faceHost(r,r.Panel.Host) end
            return
        end
        r.PanelReactionUntil=nil
    end
    if r.PanelDimension then return end -- realm owns locomotion, not convention nav
    if r.Rage and self:rageStep(r,now) then return end
    if r.ChaosPanel then return end -- entertainment session owns this short activity
    if r.PurchaseShowUntil then
        if now<r.PurchaseShowUntil and not r.Panel and not r.Rage and not r.Booth and not r.Machine then
            self:stop(r) return
        end
        r.PurchaseShowUntil=nil
    end
    if think then self:bait(r,now) end
    local speed=ctx.gear and ctx.gear.npcSpeed and ctx.gear:npcSpeed(r,c.Panel.NPCWalkSpeed) or c.Panel.NPCWalkSpeed
    if r.Hum.WalkSpeed~=speed then r.Hum.WalkSpeed=speed end
    if r.Panel then
        local panel=r.Panel
        if r.PracticePanel==panel and r.PracticeGoal then
            self.nav:walk(r,r.PracticeGoal,false,2.6)
            return
        end
        if r.PanelArrived and r.Seat and (r.Root.Position-r.Seat).Magnitude<=3.5 then
            faceHost(r,panel.Host)
            return
        end
        local result=self.nav:allows(r,r.Seat) and self.nav:walk(r,r.Seat,false,2.6) or "Failed"
        if result=="Arrived" then
            r.PanelArrived=true self:stop(r) faceHost(r,panel.Host)
        elseif result=="Failed" or not r.PanelArrived and now-(r.PanelAssigned or now)>25 then
            panel.NPCs[r]=nil panel.Rejected=panel.Rejected or {} panel.Rejected[r]=true
            r.Panel=nil r.Seat=nil r.PanelSeat=nil r.PanelArrived=nil self:stop(r)
        end
        return
    end
    if not ctx.booths then return end
    if r.Booth then
        local s=r.Booth
        if not s.Owner or not s.Part:IsDescendantOf(workspace) or now>r.ShopUntil
            or (think and #ctx.booths:options(r,s)==0) then
            self:releaseShop(r,now>r.ShopUntil)
        else
            if r.Model:GetAttribute("WCE_CrowdGoal")~="Stand: "..s.Name then r.Model:SetAttribute("WCE_CrowdGoal","Stand: "..s.Name) end
            -- A genuine nearby customer needn't make an unnecessary trip to a
            -- precise point while already standing in front of the counter.
            local result
            if ctx.booths:walkUp(r,s) then self:stop(r) result="Arrived"
            else result=self.nav:walk(r,r.ShopGoal,false,T.ApproachArrival) end
            if result=="Arrived" then
                -- The booth marker may be within a counter. The customer must
                -- reach the walkable approach, not walk into the furniture.
                local sold,reason=ctx.booths:npcBuy(r,s)
                if reason~="Wait" then
                    self:releaseShop(r,not sold,reason or "Purchase failed (check clothing fit, route, stock or Commerce)")
                end
            elseif result=="Failed" then
                r.ShopIndex+=1
                local alternative=r.ShopAlternatives[r.ShopIndex]
                self:stop(r)
                if alternative then r.ShopGoal=alternative
                else self:releaseShop(r,true) end
            end
            return
        end
    end
    if r.Machine then
        local m=r.Machine
        if not ctx.machines or m.Site.Current~=m or not m.Site.Part:IsDescendantOf(workspace)
            or (m.Native and m.NPCVisitor~=r) then
            self:releaseShop(r,false)
        elseif m.Vend and m.Vend.NPC==r then
            -- Stay at the original cabinet until the package actually falls.
            self:stop(r) return
        elseif now>r.ShopUntil or not self.nav:allows(r,ctx.machines:npcGoal(m))
            or (think and #ctx.machines:npcOptions(m,r)==0) then
            self:releaseShop(r,false)
        else
            local part=m.Site.Part
            local goal=ctx.machines:npcGoal(m)
            if ctx.machines:npcArrived(m,r) then
                self:stop(r)
                if m.Native then
                    local delta=m.Native.Screen.Position-r.Root.Position
                    local flat=Vector3.new(delta.X,0,delta.Z)
                    if flat.Magnitude>.1 and not r.Root.Anchored then r.Root.CFrame=CFrame.lookAt(r.Root.Position,r.Root.Position+flat) end
                end
                local sold,status=ctx.machines:npcBuy(m,r)
                if status~="Dispensing" then self:releaseShop(r,false) end
            elseif self:walk(r,goal,part,m.Native and 1.8 or 2.6)=="Failed" then self:releaseShop(r,false) end
            return
        end
    end
    if think and now>=r.BuyAt and now>=(r.TryAt or 0) and not r.ConventionParticipant then
        -- Hall wanderers may visit a nearby vending cabinet without consuming
        -- the den's shopping quota or pulling anyone off an active stand.
        local canShop=not r.Ambient or not ctx.soloCrowd or not ctx.soloCrowd.canShop or ctx.soloCrowd:canShop(r,now)
        if canShop then r.TryAt=now+c.Booth.Tick end
        if ctx.machines then r.Machine=ctx.machines:findFor(r,not canShop) end
        if r.Machine then
            r.ShopUntil=now+(r.Machine.Native and 35 or T.TripMinSeconds)
            r.Model:SetAttribute("WCE_CrowdGoal","Machine")
            return
        end
    end
    if r.Ambient and ctx.soloCrowd then
        if r.Model:GetAttribute("WCE_CrowdGoal")~="Roaming" then r.Model:SetAttribute("WCE_CrowdGoal","Roaming") end
        ctx.soloCrowd:wander(r,now)
    elseif self.nav:walk(r,r.Home,false,3)=="Failed" then
        self:stop(r)
    end
end
function NPCs:tick()
    local now=os.clock()
    local think=now>=self.nextShop
    if think then
        self.nextShop=now+T.ThinkTick
        if self.ctx.soloCrowd and self.ctx.soloCrowd.updateCirculation then
            local ok,err=pcall(function() self.ctx.soloCrowd:updateCirculation(self.records,now) end)
            if not ok and now>=(self.CirculationWarnAt or 0) then self.CirculationWarnAt=now+20 U.warn("Crowd circulation: "..tostring(err)) end
        end
        if self.ctx.booths then
            local ok,err=pcall(function() self.ctx.booths:dispatch(self.records,now) end)
            if not ok and now>=(self.DispatchWarnAt or 0) then
                self.DispatchWarnAt=now+20 U.warn("Crowd dispatch: "..tostring(err))
            end
        end
    end
    for _,r in ipairs(self.records) do
        local ok,err=pcall(function() self:step(r,now,think) end)
        if not ok and now>=(r.WarnAt or 0) then
            r.WarnAt=now+20 U.warn("NPC "..r.Model.Name..": "..tostring(err))
        end
    end
end
return NPCs