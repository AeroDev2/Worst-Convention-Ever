-- Optional "how to make money" guide; sample sale is a reserved one-use action | v0.10.0
local Players=game:GetService("Players")
local U=require(script.Parent.Util)
local D=require(script.Parent.ArrivalData)
local A=require(script.Parent.AchievementData)
local Actors=require(script.Parent.Actors)
local C=require(script.Parent.ClassicClothing)
local W={}
W.__index=W
local instructions={
    [0]="Learn how to make money in the convention. Skip anytime.",
    [1]="Visit the welcome desk. Your starting $400 is already yours.",
    [2]="Find and pick up floor money. It belongs to you alone.",
    [3]="Sell your complimentary sample shirt to the tutorial customer. Watch them wear it!",
    [4]="Watch something absurd happen, or continue whenever you like.",
    [5]="Choose what you want to do next. You can change your mind later.",
    [6]="Explore freely. The convention has no end goal yet.",
}
local goals={Hotel="Find hotel reception. Buy a room once for $250, then claim a room free on future servers.",
    Business="Collect shirts and pants and sell them without a permit. Open Business to order categories, then apply for permits and host practical certification panels. Choose personal gear in Inventory > Equipment. Wholesale stock stays available for sale.",
    Job="Visit the coffee shop or a food truck. Use the workstation prompt to begin earning.",
    Explore="Explore the convention, look for opportunities and enjoy the chaos."}
local function closest(p,parts)
    local root=U.root(p)
    if not root then return nil end
    local best,dist=nil,math.huge
    for _,part in ipairs(parts) do
        if part:IsDescendantOf(workspace) then
            local d=(part.Position-root.Position).Magnitude
            if d<dist then best,dist=part,d end
        end
    end
    return best
end
function W.new(ctx)
    local self=setmetatable({ctx=ctx,desks={},buyers={},buyerParts={},last={},cfg=ctx.config.Welcome},W)
    if not self.cfg.Enabled then return self end
    for _,part in ipairs(U.children(ctx.map.WelcomeDesks)) do
        if part:IsA("BasePart") then
            table.insert(self.desks,part)
            U.prompt(part,"Welcome / get started","Convention registration",function(p) self:checkin(p) end,ctx.config.InteractionDistance)
        end
    end
    self.usesHotelDesk=#self.desks==0
    if self.usesHotelDesk then
        for _,part in ipairs(U.children(ctx.map.ReceptionDesks)) do if part:IsA("BasePart") then table.insert(self.desks,part) end end
    end
    local markers={}
    for _,node in ipairs(U.children(ctx.map.WelcomeBuyers)) do
        if #markers>=12 then break end
        local stand=U.part(node,"Stand") or U.part(node)
        if stand then table.insert(markers,{Stand=stand,Exit=U.part(node,"Exit"),Busy=false}) end
    end
    if #self.desks==0 then U.warn("No welcome desk: guide registration uses a no-reward UI fallback.") end
    local function usable(model)
        return model and model:FindFirstChildOfClass("Humanoid") and U.part(model,"Head")
            and U.part(model,"HumanoidRootPart") and (U.part(model,"Torso") or U.part(model,"UpperTorso"))
    end
    if #markers==0 then U.warn("No WelcomeBuyers: players can skip sample sale (no cash granted).")
    else
        self.BuyersLoading=true
        -- A normal Roblox rig is required for real classic clothing. Generate
        -- one reusable R6 template only if no authored rig is supplied.
        task.spawn(function()
            local template=Actors.template("TutorialBuyer")
            local generated=false
            if not usable(template) then
                local desc=Instance.new("HumanoidDescription")
                local ok,model=pcall(function()
                    return Players:CreateHumanoidModelFromDescriptionAsync(desc,Enum.HumanoidRigType.R6)
                end)
                desc:Destroy()
                if ok and usable(model) then
                    template=model template.Archivable=true generated=true
                else
                    if ok and model then model:Destroy() end
                    template=nil
                    U.warn("Tutorial clothing rig unavailable; sample can be skipped.")
                end
            end
            if template then
                local lift=0
                if generated then
                    local box,size=template:GetBoundingBox()
                    lift=template:GetPivot().Position.Y-(box.Position.Y-size.Y/2)
                end
                for _,r in ipairs(markers) do
                    if r.Stand:IsDescendantOf(workspace) then
                        r.Lift=lift
                        local cf=r.Stand.CFrame*CFrame.new(0,lift,0)
                        local ok,model=pcall(function() return Actors.create("TutorialBuyer",ctx.runtime,cf,template) end)
                        if ok and usable(model) then
                            r.Model=model
                            table.insert(self.buyers,r) table.insert(self.buyerParts,r.Stand)
                            r.Prompt=U.prompt(r.Stand,"Sell sample clothing","Tutorial customer",function(p) self:sell(p,r) end,ctx.config.InteractionDistance)
                        else
                            if ok and model then model:Destroy() end
                            U.warn("Welcome buyer could not be created: "..r.Stand.Name)
                        end
                    end
                end
                if generated then template:Destroy() end
            end
            self.BuyersLoading=false
        end)
    end
    task.spawn(function()
        while not ctx.profiles.closing do
            task.wait(self.cfg.GuideRefresh)
            for _,p in ipairs(Players:GetPlayers()) do
                local d=ctx.profiles:get(p)
                if d and d.Guide.Step>0 and d.Guide.Step<6 and not d.Guide.Paused then
                    if d.Guide.Step==2 then ctx.commerce:ensureGuideCash(p) end
                    self:checkEvent(p,d)
                    self:send(p)
                end
            end
        end
    end)
    return self
end
function W:send(p)
    if not self.cfg.Enabled then return end
    local d=self.ctx.profiles:get(p)
    if not d then return end
    local g=d.Guide
    local target
    if g.Step==1 then target=closest(p,self.desks)
    elseif g.Step==2 then target=self.ctx.commerce:guideTarget(p)
    elseif g.Step==3 then target=closest(p,self.buyerParts) end
    local message=instructions[g.Step]
    if g.Step==1 and #self.desks==0 then message="Registration desk artwork is not installed yet. Continue here; your $400 is already yours."
    elseif g.Step==2 and #self.ctx.commerce.spawns==0 then message="Floor cash markers are not installed. You may skip this step without a payout."
    elseif g.Step==3 and #self.buyers==0 then message=self.BuyersLoading and "Tutorial customer is getting ready. You may skip this step without a payout." or "Tutorial customer is unavailable. You may skip this step without a payout."
    elseif g.Step==6 and g.Goal then message=goals[g.Goal] end
    self.ctx:send(p,"Guide",{Step=g.Step,Paused=g.Paused,Goal=g.Goal,Text=message,
        Target=target,NoDesk=#self.desks==0,SamplePay=self.cfg.SamplePay})
end
function W:join(p) self:send(p) end
function W:checkin(p)
    if not self.cfg.Enabled then return false end
    local d=self.ctx.profiles:get(p)
    if not d or not D.advance(d,1) then return false end
    self.ctx:notice(p,"Your starting $400 was credited on arrival. Please avoid becoming a financial liability.")
    self.ctx.commerce:ensureGuideCash(p)
    self:send(p) return true
end
function W:hotelDesk(p)
    if self.usesHotelDesk then return self:checkin(p) end
    return false
end
function W:cash(p)
    local d=self.ctx.profiles:get(p)
    if self.cfg.Enabled and d and D.advance(d,2) then
        self.ctx.commerce:clearGuideCash(p)
        self.ctx:notice(p,"Your one-use sample clothing sale is ready. Ordinary shirts and pants need no permit.")
        self:send(p)
    end
end
function W:checkEvent(p,d)
    if self.cfg.Enabled and d.Guide.Step==4 and next(d.Guide.Seen) and D.advance(d,4) then self:send(p) end
end
function W:observe(p,kind)
    if not self.cfg.Enabled then return end
    local d=self.ctx.profiles:get(p)
    if not d then return end
    if D.observe(d,kind) then self:checkEvent(p,d) end
end
function W:sell(p,r)
    if not self.cfg.Enabled or r.Busy or not r.Model.Parent
        or not U.canInteract(p,r.Stand,self.ctx.config.InteractionDistance+2) then return end
    local d=self.ctx.profiles:get(p)
    local item=self.ctx.config.Items[self.cfg.SampleItem]
    if not C.starter(item) or not d or not D.canSample(d,self.ctx.config) then
        self.ctx:notice(p,"The one-use clothing sale is available during the money-making guide.") return
    end
    local clothing=self.ctx.clothing
    if not clothing or not clothing:ready(item) then
        self.ctx:notice(p,"The sample clothing is not ready. Try again or skip this tutorial step.") return
    end
    local worn,snapshot=clothing:wear(r.Model,item)
    if not worn then self.ctx:notice(p,"Customer wardrobe unavailable; no sale recorded.") return end
    if not D.sample(d,self.ctx.config) then clothing:restore(r.Model,snapshot) return end
    -- No public stock, permit or tradable voucher is created.
    A.add(d,"NPCSale",1)
    r.Busy=true r.Prompt.Enabled=false
    self.ctx:state(p)
    self.ctx:notice(p,"Sold the complimentary clothing! +$"..self.cfg.SamplePay.." • Shirts and pants never need a permit.")
    if self.ctx.attendance then self.ctx.attendance:touch(p) end
    self:checkEvent(p,d) self:send(p)
    task.spawn(function()
        task.wait(2)
        if r.Model.Parent and r.Exit and r.Exit:IsDescendantOf(workspace) then
            local start=r.Model:GetPivot()
            local finish=r.Exit.CFrame*CFrame.new(0,r.Lift or 0,0)
            local duration=math.clamp((finish.Position-start.Position).Magnitude/9,0.5,5)
            local t=os.clock()
            while r.Model.Parent and os.clock()-t<duration do
                Actors.pose(r.Model,start:Lerp(finish,math.clamp((os.clock()-t)/duration,0,1)),(os.clock()-t)*8)
                task.wait(0.12)
            end
        else task.wait(2) end
        if r.Model.Parent then
            clothing:restore(r.Model,snapshot)
            Actors.pose(r.Model,r.Stand.CFrame*CFrame.new(0,r.Lift or 0,0),0)
            r.Prompt.Enabled=true
        end
        r.Busy=false
    end)
end
function W:act(p,action,choice)
    if not self.cfg.Enabled or not U.str(action) then return end
    local d=self.ctx.profiles:get(p)
    if not d then return end
    local g=d.Guide
    if action=="Start" then
        D.start(d)
        if g.Step==2 then self.ctx.commerce:ensureGuideCash(p) end
        self:checkEvent(p,d)
    elseif action=="Pause" then
        g.Paused=true self.ctx.commerce:clearGuideCash(p)
    elseif action=="CheckIn" and #self.desks==0 then self:checkin(p)
    elseif action=="SkipStep" and not g.Paused and g.Step>=1 and g.Step<=4 then
        if g.Step==2 then self.ctx.commerce:clearGuideCash(p) end
        D.advance(d,g.Step)
        self:checkEvent(p,d)
    elseif action=="Choose" and U.str(choice) and D.choose(d,choice) then
        self.ctx:notice(p,"Your next goal: "..choice..". No obligation; explore however you want.")
    end
    self:send(p)
end
function W:remove(p) self.last[p]=nil end
return W
