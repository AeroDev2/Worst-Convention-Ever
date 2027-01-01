-- v1.1.34 | Fill actual empty seats at the deadline, not merely unassigned ones.
local Players=game:GetService("Players")
local Actors=require(script.Parent.Actors)
local U=require(script.Parent.Util)
local A={}
A.__index=A
function A.new(ctx)
    local self=setmetatable({ctx=ctx,extras={}},A)
    -- Warm the same native/authored attendee template off the bootstrap path.
    task.spawn(function() ctx.soloCrowd:getTemplate() end)
    task.spawn(function()
        while not ctx.profiles.closing do
            task.wait(2)
            local ok,err=pcall(self.retire,self,os.clock())
            if not ok then U.warn("Panel audience cleanup: "..tostring(err)) end
        end
    end)
    return self
end
function A:arrived(panel,r)
    return r.Panel==panel and self.ctx.npcs:alive(r) and not U.isDown(r.Model)
        and r.Seat and (r.Root.Position-r.Seat).Magnitude<=3.8
        and (not panel.Stage.Room or U.inside(panel.Stage.Room,r.Root.Position))
end
function A:ensure(panel)
    if panel.Stage.Active~=panel then return 0 end
    local ctx=self.ctx
    local cfg=ctx.config.Panel
    local minimum=math.min(cfg.AudienceCap,cfg.MinimumAudience or 4)
    local arrived,occupied,assigned=0,{},{}
    for r in pairs(panel.NPCs) do
        if r.Panel==panel then
            if self:arrived(panel,r) then
                r.PanelArrived=true arrived+=1
                if r.PanelSeat then occupied[r.PanelSeat]=true end
            elseif r.PanelSeat then assigned[r.PanelSeat]=r end
        end
    end
    if arrived>=minimum then return arrived end
    local solo=ctx.soloCrowd
    local template=Actors.template("AmbientShopper") or solo.template
    if not template then
        if not self.WarmAt or os.clock()>=self.WarmAt then
            self.WarmAt=os.clock()+15 task.spawn(function() solo:getTemplate() end)
        end
        if not self.Warned then self.Warned=true U.warn("Panel audience: attendee template still loading; no unsafe substitute spawned.") end
        return arrived
    end
    for index=1,cfg.AudienceCap do
        if arrived>=minimum then break end
        local seat=panel.Stage.Seats[index]
        local pos=seat and seat.Position
        if not pos and not panel.Stage.Room then
            pos=panel.Stage.Audience.Position+Vector3.new(((index-1)%4-1.5)*3,0,math.floor((index-1)/4)*3)
        end
        if not occupied[index] and pos and (not panel.Stage.Room or U.inside(panel.Stage.Room,pos)) then
            local model=template:Clone()
            Actors.sanitize(model,false)
            local root=U.part(model,"HumanoidRootPart")
            local spawn=root and solo.ground:rootAt(pos,model,seat,2.8)
            if spawn and (not panel.Stage.Room or U.inside(panel.Stage.Room,spawn)) then
                model.Name="Convention Attendee"
                model:PivotTo((CFrame.new(spawn)*(seat and seat.CFrame.Rotation or CFrame.new()))*root.CFrame:ToObjectSpace(model:GetPivot()))
                for _,part in ipairs(model:GetDescendants()) do if part:IsA("BasePart") then part.Anchored=false end end
                model.Parent=ctx.runtime
                local r=ctx.npcs:register(model,false,"Attendee",true)
                if r then
                    -- Only release the late invitation after a replacement
                    -- really exists. No duplicate assigned to the same seat.
                    local late=assigned[index]
                    if late and late.Panel==panel then
                        late.Panel=nil late.Seat=nil late.PanelSeat=nil late.PanelArrived=nil
                        panel.NPCs[late]=nil panel.Rejected=panel.Rejected or {} panel.Rejected[late]=true
                        ctx.npcs:stop(late)
                    end
                    r.Ambient=true ctx.npcs.nav:registerAmbient(r)
                    r.Panel=panel r.Seat=spawn r.PanelSeat=index r.PanelArrived=true r.PanelAssigned=os.clock()
                    panel.NPCs[r]=true occupied[index]=true arrived+=1
                    model:SetAttribute("WCE_PanelExtra",true)
                    self.extras[r]=os.clock()+(cfg.SpawnLifetime or 180)
                else model:Destroy() break end
            else model:Destroy() end
        end
    end
    print("[WCE Panel Audience] "..panel.Stage.Model.Name..": "..arrived.." present, target "..minimum)
    return arrived
end
function A:retire(now)
    local npcs=self.ctx.npcs
    for r,expires in pairs(self.extras) do
        local alive=npcs:alive(r)
        if not alive then r.ExtraDeadAt=r.ExtraDeadAt or now end
        local busy=r.Panel or r.Rage or r.Booth or r.Machine or r.PanelDimension or r.ChaosPanel
        if not busy and ((not alive and now-r.ExtraDeadAt>=8) or (alive and now>=expires)) then
            local nearby=false
            if alive and now<expires+60 then
                for _,p in ipairs(Players:GetPlayers()) do
                    local root=U.root(p)
                    if root and (root.Position-r.Root.Position).Magnitude<30 then nearby=true break end
                end
            end
            if not nearby and npcs:unregister(r) then
                if r.Model.Parent then r.Model:Destroy() end
                self.extras[r]=nil
            end
        end
    end
end
return A
