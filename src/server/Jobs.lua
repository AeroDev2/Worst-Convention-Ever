-- Worst Convention Ever | NPC food-service jobs | Economy v1.0.5
local HttpService=game:GetService("HttpService")
local U=require(script.Parent.Util)
local Counter=require(script.Parent.CounterAccess)
local A=require(script.Parent.AchievementData)
local Jobs={}
local FIRST_ORDER_DELAY=1.5
local STREAK_STEP=2
local STREAK_CAP=8
Jobs.__index=Jobs
local function now() return workspace:GetServerTimeNow() end
local function id() return HttpService:GenerateGUID(false) end
local function finite(v,lo,hi)
    return type(v)=="number" and v==v and v>=lo and v<=hi
end
local function reserved(v) return v=="Leave shift" or v=="Next order" or v=="Serve" end
local function contains(list,value)
    for _,option in ipairs(list) do if option==value then return true end end
    return false
end
-- Fail closed for malformed developer-authored menus; no client catalogue trust.
function Jobs.validMenu(menu,cfg)
    if type(menu)~="table" or not U.str(menu.Name) or not finite(menu.Open,0,23.999)
        or not finite(menu.Close,0,23.999) or not U.integer(menu.Tip,0,100)
        or not finite(menu.MinOrderSeconds,3,180) or not finite(menu.OrderSeconds,menu.MinOrderSeconds+3,240)
        or type(menu.Recipes)~="table" or #menu.Recipes<1 or #menu.Recipes>100 then return false end
    for _,r in ipairs(menu.Recipes) do
        if type(r)~="table" or not U.str(r.Name) or not U.integer(r.Pay,1,1000)
            or type(r.Steps)~="table" or #r.Steps<1 or #r.Steps>16 then return false end
        local minimum=0
        for _,s in ipairs(r.Steps) do
            if type(s)~="table" or not U.str(s.Prompt) then return false end
            if s.Kind=="Timing" then
                if not U.str(s.Action) or reserved(s.Action) or not finite(s.Min,cfg.ActionInterval,20)
                    or not finite(s.Max,s.Min+0.7,25) then return false end
                minimum+=s.Min
            elseif s.Kind=="Pick" or s.Kind=="Count" then
                if type(s.Options)~="table" or #s.Options<2 or #s.Options>12 then return false end
                local seen={}
                for _,o in ipairs(s.Options) do
                    if not U.str(o) or seen[o] or reserved(o) then return false end
                    seen[o]=true
                end
                if s.Kind=="Pick" then
                    if not seen[s.Target] then return false end
                    minimum+=cfg.ActionInterval
                else
                    if type(s.Needs)~="table" then return false end
                    local total=0
                    for k,n in pairs(s.Needs) do
                        if not seen[k] or not U.integer(n,1,8) then return false end
                        total+=n
                    end
                    if total<1 or total>24 then return false end
                    minimum+=total*cfg.ActionInterval
                end
            else return false end
        end
        if minimum+cfg.ActionInterval>=menu.OrderSeconds-2 then return false end
    end
    return true
end
function Jobs.new(ctx,menus)
    local self=setmetatable({ctx=ctx,menus=menus,cfg=ctx.config.Jobs,stations={},shifts={}},Jobs)
    local zoneFolder=workspace:FindFirstChild("Zones")
    local cafeZone=zoneFolder and U.part(zoneFolder,"Cafe")
    -- Optional authored counter/customer rigs are purely visual. No rig scripts are run by this module.
    for _,site in ipairs(U.children(ctx.map.JobSites)) do
        local menu=menus[site:GetAttribute("JobType")]
        local work=site:FindFirstChild("Workstations")
        if not site:IsA("Model") or not Jobs.validMenu(menu,self.cfg) or not work or not work:IsA("Folder") then
            U.warn("Job site "..site.Name.." needs a valid JobType and Workstations Folder")
        else
            local name=site:GetAttribute("DisplayName")
            if not U.str(name) then name=menu.Name end
            local rigs=site:FindFirstChild("Customers")
            local signs=site:FindFirstChild("OrderSigns")
            local used=0
            local seen={}
            for _,part in ipairs(work:GetChildren()) do
                if part:IsA("BasePart") and #self.stations<self.cfg.MaxStations and used<self.cfg.MaxStationsPerSite
                    and not seen[part.Name] then
                    used+=1 seen[part.Name]=true
                    local station={Part=part,Menu=menu,Name=name,Site=site}
                    if site:GetAttribute("WCE_CafeSite")==true then
                        station.ManagedCafe=true station.CafeZone=cafeZone
                        if not cafeZone then U.warn("Managed café requires Workspace.Zones.Cafe; shifts unavailable until restored.") end
                        local ok,module=pcall(function() return require(script.Parent.CafeVisuals) end)
                        if ok then station.CafeVisuals=module else U.warn("Optional café presentation unavailable: "..tostring(module)) end
                    end
                    table.insert(self.stations,station)
                    local rig=rigs and rigs:FindFirstChild(part.Name)
                    if rig and rig:IsA("Model") then station.Rig=rig end
                    -- Only an explicitly authored physical sign receives text.
                    -- No floating order ticket over a customer or through a wall.
                    local sign=U.part(signs,part.Name)
                    if sign then
                        local gui=Instance.new("SurfaceGui")
                        gui.Name="WCEOrderTicket" gui.Adornee=sign
                        gui.Face=Enum.NormalId.Front gui.AlwaysOnTop=false gui.MaxDistance=18
                        gui.SizingMode=Enum.SurfaceGuiSizingMode.FixedSize gui.CanvasSize=Vector2.new(240,120)
                        local label=Instance.new("TextLabel")
                        label.Size=UDim2.fromScale(1,1) label.BackgroundColor3=Color3.fromRGB(230,230,255)
                        label.TextColor3=Color3.fromRGB(30,0,30) label.TextScaled=true
                        label.Font=Enum.Font.GothamMedium label.TextWrapped=true label.Parent=gui
                        gui.Parent=sign station.Label=label
                    end
                    station.Prompt=Counter.prompt(part,"Work / resume",name,function(p) self:join(p,station) end,self.cfg.PromptDistance)
                    -- Native proximity prompt provides click/tap and gamepad X.
                    station.Prompt.KeyboardKeyCode=Enum.KeyCode.F
                    station.Prompt.GamepadKeyCode=Enum.KeyCode.ButtonX
                    part:SetAttribute("WCEJobState","Vacant")
                    part:SetAttribute("WCEWorkerUserId",nil)
                    part:SetAttribute("WCEJobOrder",nil)
                    part:SetAttribute("WCEJobStep",nil)
                    self:sign(station,"Now hiring")
                end
            end
            if used==0 then U.warn("No usable job stations at "..site.Name) end
        end
    end
    task.spawn(function()
        while true do task.wait(self.cfg.TickSeconds) self:tick() end
    end)
    return self
end
function Jobs:sign(station,message)
    if station.Label and station.Label.Parent then station.Label.Text=message end
end
function Jobs:open(station)
    return U.hourIn(self.ctx.hour,station.Menu.Open,station.Menu.Close)
end
function Jobs:inCafe(p,station)
    if not station.ManagedCafe then return true end
    local root=U.root(p)
    return root~=nil and U.inside(station.CafeZone,root.Position)
end
function Jobs:present(station,payload)
    local visual=station.CafeVisuals
    if not visual then return end
    local ok,err=pcall(function()
        if payload then visual.update(station,payload) else visual.clear(station) end
    end)
    if not ok then
        U.warn("Cafe presentation: "..tostring(err))
        pcall(visual.clear,station)
        station.CafeVisuals=nil -- cosmetic failures must not interrupt orders
    end
end
function Jobs:available(s)
    local p=s.Player
    return p.Parent~=nil and p.Character==s.Character and self.ctx.profiles:get(p)~=nil
        and not self.ctx.panels.hosts[p] and U.root(p)~=nil and self:inCafe(p,s.Station)
        and Counter.canUse(p,s.Station.Part,self.cfg.StationRadius)
end
function Jobs:join(p,station)
    if self.ctx.conventionEvents and self.ctx.conventionEvents:busy(p) then self.ctx:notice(p,"Finish or leave the event first.") return end
    if not self.ctx.profiles:get(p) or not Counter.canUse(p,station.Part,self.cfg.PromptDistance+2) then return end
    if not self:inCafe(p,station) then self.ctx:notice(p,"Enter the café to start a shift.") return end
    if self.ctx.panels.hosts[p] then self.ctx:notice(p,"Finish hosting your panel first.") return end
    if self.ctx.machines and self.ctx.machines.attempts[p] then self.ctx:notice(p,"Finish or cancel your claw attempt first.") return end
    local old=self.shifts[p]
    if old then
        if old.Station==station and self:available(old) then self:publish(old,true) return end
        self.ctx:notice(p,"End your current shift first.") return
    end
    if station.Worker then self.ctx:notice(p,"Someone is already working here.") return end
    if not self:open(station) then self.ctx:notice(p,"This business is currently closed.") return end
    local t=now()
    local s={Id=id(),Player=p,Character=p.Character,Station=station,Revision=0,
        LastAction=t-self.cfg.ActionInterval,LastActivity=t,NextAt=t+FIRST_ORDER_DELAY,Earned=0,Served=0,Streak=0,Status="First order arriving…"}
    self.shifts[p]=s station.Worker=s
    local _,hum=U.root(p)
    if hum then hum:UnequipTools() end
    station.Part:SetAttribute("WCEWorkerUserId",p.UserId)
    self:sign(station,"Waiting for an order")
    self:publish(s,true)
end
function Jobs:publish(s,opening)
    local o=s.Order
    local payload={Kind="Job",Shift=s.Id,Name=s.Station.Name,Earned=s.Earned,Served=s.Served,
        Status=s.Status,Revision=s.Revision,NextAt=s.NextAt,Streak=s.Streak or 0,Automatic=true,
        Cafe=s.Station.Site:GetAttribute("JobType")=="coffee"}
    if o then
        local r=o.Recipe
        local ticket={}
        for _,step in ipairs(r.Steps) do
            if step.Kind=="Pick" then table.insert(ticket,step.Target)
            elseif step.Kind=="Count" then
                for _,option in ipairs(step.Options) do
                    local needed=step.Needs[option]
                    if needed then table.insert(ticket,tostring(needed).." × "..option) end
                end
            end
        end
        payload.Order=o.Id payload.Item=r.Name payload.Ticket=table.concat(ticket," • ")
        payload.Pay=r.Pay payload.Tip=math.max(0,s.Station.Menu.Tip-2*o.Mistakes)
        payload.StreakBonus=math.min(STREAK_CAP,(s.Streak or 0)*STREAK_STEP)
        payload.Mistakes=o.Mistakes payload.MaxMistakes=self.cfg.MaxMistakes
        payload.Deadline=o.Deadline payload.Step=o.Step payload.TotalSteps=#r.Steps+1
        local step=r.Steps[o.Step]
        if step then
            payload.Mode=step.Kind payload.Prompt=step.Prompt
            payload.Options=step.Options
            payload.Equipment=step.Equipment payload.EquipmentLabel=step.EquipmentLabel
            if step.Kind=="Count" then
                local added={}
                for _,k in ipairs(step.Options) do
                    if o.Added[k] then added[k]=o.Added[k] end
                end
                payload.Added=added payload.Needs=step.Needs
            elseif step.Kind=="Timing" then
                payload.Timing={Start=o.StepStart,Min=step.Min,Max=step.Max,Action=step.Action}
            end
        else
            payload.Mode="Serve" payload.ReadyAt=o.ReadyAt
            if payload.Cafe then payload.Equipment="CoffeeCup" payload.EquipmentLabel="Serving counter" end
        end
    end
    local part=s.Station.Part
    part:SetAttribute("WCEJobState",payload.Mode or "Waiting")
    part:SetAttribute("WCEJobOrder",payload.Item)
    part:SetAttribute("WCEJobStep",payload.Step)
    self.ctx:send(s.Player,opening and "JobOpen" or "JobUpdate",payload)
    self:present(s.Station,payload)
end
function Jobs:leave(s,reason)
    if self.shifts[s.Player]~=s then return end
    self.shifts[s.Player]=nil
    s.Station.Worker=nil s.Order=nil
    self:present(s.Station,nil)
    local part=s.Station.Part
    if part.Parent then
        part:SetAttribute("WCEWorkerUserId",nil)
        part:SetAttribute("WCEJobState","Vacant")
        part:SetAttribute("WCEJobOrder",nil)
        part:SetAttribute("WCEJobStep",nil)
    end
    self:sign(s.Station,"Now hiring")
    self.ctx:send(s.Player,"JobEnded",{Shift=s.Id,Reason=reason,Earned=s.Earned,Served=s.Served})
end
function Jobs:remove(p)
    local s=self.shifts[p]
    if s then self:leave(s,"Shift ended.") end
end
function Jobs:start(s,t,automatic)
    if s.Order or t<s.NextAt or not self:open(s.Station) then return end
    local menu=s.Station.Menu
    local n=math.random(1,#menu.Recipes)
    if #menu.Recipes>1 and n==s.LastRecipe then n=n%#menu.Recipes+1 end
    s.LastRecipe=n
    s.Order={Id=id(),Recipe=menu.Recipes[n],Step=1,StepStart=t,Added={},Mistakes=0,
        ReadyAt=t+menu.MinOrderSeconds,Deadline=t+menu.OrderSeconds}
    s.Revision+=1
    if not automatic then s.LastActivity=t end
    s.Status="New customer order"
    self:sign(s.Station,"Waiting for:\n"..s.Order.Recipe.Name)
    self:publish(s)
end
function Jobs:finish(s,t,success,reason)
    local o=s.Order
    if not o or self.shifts[s.Player]~=s then return end
    -- Consume the order BEFORE committing its reward. No yields across the money mutation.
    s.Order=nil s.Revision+=1
    local data=self.ctx.profiles:get(s.Player)
    if success and data and self:available(s) and t<=o.Deadline and t>=o.ReadyAt
        and o.Step==#o.Recipe.Steps+1 and o.Mistakes<self.cfg.MaxMistakes then
        local tip=math.max(0,s.Station.Menu.Tip-2*o.Mistakes)
        local streakBonus=math.min(STREAK_CAP,(s.Streak or 0)*STREAK_STEP)
        local pay=math.max(0,math.min(o.Recipe.Pay+tip+streakBonus,self.ctx.config.MaxMoney-data.Money))
        s.Streak=(s.Streak or 0)+1 s.LastActivity=t
        data.Money+=pay s.Earned+=pay s.Served+=1
        A.add(data,"JobOrder",1)
        if self.ctx.attendance then self.ctx.attendance:touch(s.Player) end
        s.Status="Order served! +$"..pay..(streakBonus>0 and " (incl. streak bonus)" or tip>0 and " (accuracy bonus included)" or "")
        s.NextAt=t+self.cfg.OrderCooldown
        self:sign(s.Station,"Order complete!")
        self.ctx:state(s.Player)
    else
        s.Streak=0
        s.Status=reason or "Order discarded. No pay for this one."
        s.NextAt=t+self.cfg.FailedCooldown
        self:sign(s.Station,"Order cancelled")
    end
    self:publish(s)
end
function Jobs:mistake(s,t,message)
    local o=s.Order
    o.Mistakes+=1 s.Revision+=1 s.Status=message
    if o.Mistakes>=self.cfg.MaxMistakes then
        self:finish(s,t,false,"Customer gave up. No payout; try another order.")
    else
        -- A timing miss restarts that specific timed stage; wrong ingredients are discarded.
        o.StepStart=t self:publish(s)
    end
end
function Jobs:advance(s,t)
    if self.ctx.attendance then self.ctx.attendance:touch(s.Player) end
    local o=s.Order
    o.Step+=1 o.StepStart=t o.Added={}
    s.Revision+=1 s.Status="Nice! Next step."
    self:publish(s)
end
-- Remote payloads carry only a shift/order token, revision and selected action.
-- The server, never the client, determines the recipe, progress, elapsed time, wage and payment.
function Jobs:act(p,request)
    local s=self.shifts[p]
    if not s or type(request)~="table" or request.Shift~=s.Id or not U.str(request.Action) then return end
    if request.Action=="Leave shift" then self:leave(s,"Shift ended.") return end
    if not self:available(s) then self:leave(s,"You left your workstation.") return end
    if request.Revision~=s.Revision then return end
    local t=now()
    local o=s.Order
    if (o and request.Order~=o.Id) or (not o and request.Order~=nil) then return end
    if t-s.LastAction<self.cfg.ActionInterval then return end
    s.LastAction=t
    if not o then
        if request.Action=="Next order" then
            if not self:open(s.Station) then self:leave(s,"Business closed.") else self:start(s,t) end
        end
        return
    end
    if t>o.Deadline then self:finish(s,t,false,"Customer ran out of patience. No payout.") return end
    local step=o.Recipe.Steps[o.Step]
    if not step then
        if request.Action=="Serve" and t>=o.ReadyAt then self:finish(s,t,true) end
        return
    end
    if step.Kind=="Timing" then
        if request.Action~=step.Action then return end
        s.LastActivity=t
        local elapsed=t-o.StepStart
        if elapsed<step.Min-self.cfg.TimingGrace then self:mistake(s,t,"Too early! Try this step again.")
        elseif elapsed>step.Max+self.cfg.TimingGrace then self:mistake(s,t,"Too late! Try this step again.")
        else self:advance(s,t) end
    elseif step.Kind=="Pick" then
        if not contains(step.Options,request.Action) then return end
        s.LastActivity=t
        if request.Action==step.Target then self:advance(s,t)
        else self:mistake(s,t,"Wrong ingredient! Check the ticket.") end
    elseif step.Kind=="Count" then
        if not contains(step.Options,request.Action) then return end
        s.LastActivity=t
        local n=o.Added[request.Action] or 0
        local required=step.Needs[request.Action] or 0
        if n>=required then self:mistake(s,t,"Extra or incorrect topping discarded!") return end
        o.Added[request.Action]=n+1
        for k,v in pairs(step.Needs) do
            if (o.Added[k] or 0)<v then
                s.Revision+=1 s.Status="Ingredient added." self:publish(s) return
            end
        end
        self:advance(s,t)
    end
end
function Jobs:tick()
    local t=now()
    for _,s in pairs(self.shifts) do
        if not self:available(s) then self:leave(s,"Shift ended: you left the workstation or respawned.")
        elseif not s.Order and not self:open(s.Station) then self:leave(s,"Business closed.")
        elseif t-s.LastActivity>self.cfg.IdleSeconds then self:leave(s,"Shift ended due to inactivity.")
        elseif not s.Order and t>=s.NextAt then
            self:start(s,t,true)
        elseif s.Order then
            local o=s.Order
            if t>o.Deadline then self:finish(s,t,false,"Customer ran out of patience. No payout.")
            else
                local step=o.Recipe.Steps[o.Step]
                if step and step.Kind=="Timing" and t>o.StepStart+step.Max+self.cfg.TimingGrace then
                    self:mistake(s,t,"Overcooked! Try this step again.")
                end
            end
        end
    end
end
return Jobs
-- Worst Convention Ever Economy v1.0.5
