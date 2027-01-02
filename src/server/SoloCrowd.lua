-- Fill quiet convention servers with actual registered shoppers | Crowd Repair v1.0.5
local Players=game:GetService("Players")
local U=require(script.Parent.Util)
local Actors=require(script.Parent.Actors)
local T=require(script.Parent.CrowdTuning)
local Nav=require(script.Parent.CrowdNavigation)
local Ground=require(script.Parent.CrowdGround)
local S={}
S.__index=S
function S.new(ctx)
    local self=setmetatable({ctx=ctx,cfg=ctx.config.MiniEvents,spawn={},walk={},generated={},rng=Random.new(),template=nil,nav=Nav.get(ctx)},S)
    self.ground=Ground.new(ctx,self.nav)
    self.spawnAt={}
    self.zones={}
    for _,zone in ipairs(U.children(ctx.map.DealerZones)) do
        if zone:IsA("BasePart") then table.insert(self.zones,zone) end
    end
    self.den,self.outside,self.walk={},{},{}
    -- Existing ground walk AND spawn markers are accepted as destinations, not
    -- just dealer-den walk points. Deduplicate close markers via CrowdGround.
    for _,p in ipairs(self.ground:positions()) do
        table.insert(self.walk,p)
        local list=self:isDen(p.Position) and self.den or self.outside
        table.insert(list,p)
    end
    -- Spawn across the building rather than using the same ordered den slots.
    local function shuffle(list)
        for i=#list,2,-1 do local j=self.rng:NextInteger(1,i) list[i],list[j]=list[j],list[i] end
    end
    shuffle(self.den) shuffle(self.outside)
    self.spawn={}
    local h,d=1,1
    while h<=#self.outside or d<=#self.den do
        for _=1,2 do if self.outside[h] then table.insert(self.spawn,self.outside[h]) h+=1 end end
        if self.den[d] then table.insert(self.spawn,self.den[d]) d+=1 end
    end
    local base=workspace:FindFirstChild("WCEMap")
    if base then
        base:SetAttribute("WCE_HallWalkPoints",#self.outside)
        base:SetAttribute("WCE_DenWalkPoints",#self.den)
    end
    print("[WCE Crowd] Circulation: "..#self.outside.." outside-den and "..#self.den.." dealers-den destinations")
    if #self.outside==0 and #self.walk>0 then
        U.warn("No supported ground-floor walk/spawn markers outside the dealers den. Add hall markers or correct DealerZones / NPCGroundFloor.")
    end
    if #self.spawn==0 then U.warn("No SoloNPCSpawns: solo population uses your existing authored shoppers.") return self end
    if not self.cfg.Enabled then return self end
    task.spawn(function()
        while not ctx.profiles.closing do
            local ok,err=pcall(function() self:refresh() end)
            if not ok then U.warn("Solo population refresh failed: "..tostring(err)) end
            task.wait(self.cfg.SoloRefresh)
        end
    end)
    return self
end
function S:getTemplate()
    local authored=Actors.template("AmbientShopper")
    if authored and U.part(authored,"HumanoidRootPart") and authored:FindFirstChildOfClass("Humanoid") then return authored end
    if self.template then return self.template end
    if self.templateLoading or self.retryAt and os.clock()<self.retryAt then return nil end
    self.templateLoading=true
    local description=Instance.new("HumanoidDescription")
    description.TorsoColor=Color3.fromRGB(68,158,220)
    description.LeftLegColor=Color3.fromRGB(58,65,92)
    description.RightLegColor=description.LeftLegColor
    local ok,model=pcall(function() return Players:CreateHumanoidModelFromDescriptionAsync(description,Enum.HumanoidRigType.R6) end)
    description:Destroy()
    self.templateLoading=false
    if ok and model then model.Archivable=true self.template=model return model end
    self.retryAt=os.clock()+60
    U.warn("Solo shopper fallback failed; supply an AmbientShopper rig for guaranteed population.")
    return nil
end
function S:retire(marker,r)
    if r.Model.GetAttribute then
        local died=r.Model:GetAttribute("WCE_RagdollDeathAt")
        if type(died)=="number" and os.clock()-died<7 and r.Model:IsDescendantOf(workspace) then return false end
    end
    if not self.ctx.npcs:alive(r) then
        r.Panel=nil r.Rage=nil r.StandPreview=nil r.Booth=nil r.Machine=nil
    end
    if self.ctx.npcs:unregister(r) then
        if r.Model.Parent then r.Model:Destroy() end
        self.generated[marker]=nil return true
    end
    return false
end
function S:refresh()
    local n=#Players:GetPlayers()
    local desired=n==0 and 0 or (n<=self.cfg.FewPlayers and self.cfg.SoloMinShoppers or math.min(self.cfg.SoloMinShoppers,T.BusyServerShoppers))
    local mobile,generated=0,0
    for _,r in ipairs(self.ctx.npcs.records) do
        if not r.Fixed and not r.PanelExtra and self.ctx.npcs:alive(r) then mobile+=1 end
    end
    for marker,r in pairs(self.generated) do
        if not self.ctx.npcs:alive(r) or not (r.SpawnMarker or marker):IsDescendantOf(workspace) then
            local wasAlive=self.ctx.npcs:alive(r)
            if self:retire(marker,r) then
                if wasAlive then mobile-=1 end
            else generated+=1 end
        elseif mobile>desired and os.clock()>=(r.EventWinnerUntil or 0) and not U.isDown(r.Model) and self:retire(marker,r) then mobile-=1
        else generated+=1 end
    end
    if desired==0 or mobile>=desired or generated>=self.cfg.SoloMaxGenerated then return end
    local template=self:getTemplate()
    if not template then return end
    if #Players:GetPlayers()==0 then return end
    local created=0
    for _,marker in ipairs(self.spawn) do
        if created>=T.MaxSpawnsPerRefresh or mobile>=desired or generated>=self.cfg.SoloMaxGenerated or (self.ctx.npcs.population and self.ctx.npcs:population() or #self.ctx.npcs.records)>=self.ctx.config.Booth.MaxNPCs then break end
        if self.ground:markerAllowed(marker) and os.clock()>=(self.spawnAt[marker] or 0) then
            local model=template:Clone()
            if model then
                Actors.sanitize(model,false)
                local root=U.part(model,"HumanoidRootPart")
                local hum=model:FindFirstChildOfClass("Humanoid")
                local pos=root and hum and self.ground:rootPosition(marker,model)
                if pos then
                    model.Name="Convention Attendee"
                    local rotation=marker.CFrame.Rotation
                    model:PivotTo((CFrame.new(pos)*rotation)*root.CFrame:ToObjectSpace(model:GetPivot()))
                    for _,x in ipairs(model:GetDescendants()) do if x:IsA("BasePart") then x.Anchored=false end end
                    model.Parent=self.ctx.runtime
                    local r=self.ctx.npcs:register(model,false)
                    if r then
                        r.Ambient=true r.TryAt=os.clock()+1 r.SpawnMarker=marker
                        if self.nav.registerAmbient then self.nav:registerAmbient(r) end
                        if not self:isDen(pos) and #self.outside>0 then
                            r.RoamUntil=os.clock()+self.rng:NextInteger(T.InitialHallMinSeconds,T.InitialHallMaxSeconds)
                        end
                        -- Unique record keys allow safe reuse after the previous attendee walks away.
                        self.generated[r]=r
                        self.spawnAt[marker]=os.clock()+T.SpawnReuseSeconds
                        mobile+=1 generated+=1 created+=1
                    else model:Destroy() end
                else model:Destroy() end
            end
        end
    end
end
-- Dealer zone uses ground-level positions; when no zone exists, nearby
-- actual stand markers supply a conservative fallback classification.
function S:isDen(pos)
    for _,zone in ipairs(self.zones or {}) do
        if U.inside(zone,pos) then return true end
        -- Ground markers and R6 roots often differ in height by a few studs.
        if U.inside(zone,pos+Vector3.new(0,2.5,0)) or U.inside(zone,pos-Vector3.new(0,2.5,0)) then return true end
    end
    if #(self.zones or {})==0 and self.ctx.booths then
        for _,s in ipairs(self.ctx.booths.stands) do
            if s.Part:IsDescendantOf(workspace) and (pos-s.Part.Position).Magnitude<=28 then return true end
        end
    end
    return false
end
function S:canShop(r,t)
    if not r.Ambient or #(self.outside or {})==0 then return true end
    return not r.Explore and t>=(r.RoamUntil or 0)
end
function S:sendOut(r,t,reason)
    if not r.Ambient or #self.outside==0 or r.Explore then return false end
    r.Explore=true r.ExploreDeadline=t+T.ExploreDeadline
    r.DenReturn=nil
    r.ExploreReason=reason r.RoamUntil=nil r.Wander=nil r.BrowseUntil=nil
    r.WanderRetryAt=t+self.rng:NextInteger(0,T.ExitStaggerSeconds)
    self.ctx.npcs:stop(r)
    return true
end
function S:afterStand(r,t)
    -- A purchase is not an instruction to leave. Continue browsing this visit;
    -- dispatcher and buyer cooldowns govern the next transaction independently.
    if self:isDen(r.Root.Position) then
        r.DenSince=r.DenSince or t
        r.DenReturn=nil
    end
end
function S:updateCirculation(records,t)
    if not self.outside then return end
    local n,inDen,outside,shopping,exploring,projected=0,0,0,0,0,0
    local idleInside,availableOutside={},{}
    local activeStands=0
    local booths=self.ctx.booths
    if booths then
        for _,stand in ipairs(booths.stands or {}) do
            if stand.Owner and stand.Part:IsDescendantOf(workspace) then
                local stock=booths:stock(stand)
                if #stock>0 then activeStands+=1 end
            end
        end
    end
    for _,r in ipairs(records) do
        if r.Ambient and not r.Fixed and self.ctx.npcs:alive(r) and not U.isDown(r.Model) then
            n+=1
            local inside=self:isDen(r.Root.Position)
            if inside then
                inDen+=1
                r.DenSince=r.DenSince or t
                r.DenReturn=nil
            else
                outside+=1
                r.DenSince=nil
            end
            if r.Booth then shopping+=1 end
            if r.Explore or t<(r.RoamUntil or 0) then exploring+=1 end
            local going=r.Booth and self:isDen(r.Booth.Part.Position) or r.Wander and self:isDen(r.Wander.Position) or r.DenReturn
            r.CountedDen=not r.Explore and (inside or going==true) or false
            if r.CountedDen then projected+=1 end
            local idle=not r.Explore and not r.Booth and not r.Panel and not r.Rage and not r.Machine and not r.ChaosPanel and not r.PanelDimension
            if inside and idle then table.insert(idleInside,r)
            elseif not inside and idle and not going and t>=(r.RoamUntil or 0)
                and t>=(r.WanderRetryAt or 0) then table.insert(availableOutside,r) end
        end
    end
    local fraction=activeStands>0 and T.ActiveDenTargetFraction or T.DenTargetFraction
    local target=n>0 and math.max(1,math.floor(n*fraction+0.5)) or 0
    -- Preserve a hall population when halls exist, even when several stands open.
    if n>1 and #self.outside>0 then target=math.min(n-1,target) end
    self.denTarget=target
    local floor=math.max(0,target-1)
    if activeStands>0 and target>0 then floor=math.max(1,floor) end
    -- One departure per interval: no synchronized stampede and no draining
    -- a busy den below its reserve just because everyone's visit timer expired.
    table.sort(idleInside,function(a,b) return a.DenSince<b.DenSince end)
    if #self.outside>0 and t>=(self.NextRotationAt or 0) then
        for _,r in ipairs(idleInside) do
            local dwell=t-r.DenSince
            local shouldRotate=(projected>target and dwell>=T.DenMinDwell)
                or (projected>floor and inDen>floor and dwell>=T.MaxDenDwell)
            if shouldRotate and t>=(r.NextExitRetry or 0) and self:sendOut(r,t,"Exploring convention") then
                projected=math.max(0,projected-1)
                r.CountedDen=false
                self.NextRotationAt=t+T.DenRotationGap
                break
            end
        end
    end
    -- Replenish a quiet den even if hall wanderers still have lengthy routes.
    -- Only interrupt eligible idle members, never an active customer or panel.
    if projected<target and #self.den>0 and #availableOutside>0 and t>=(self.NextReturnAt or 0) then
        table.sort(availableOutside,function(a,b) return (a.LastDenInvite or 0)<(b.LastDenInvite or 0) end)
        local r=availableOutside[1]
        r.DenReturn=true r.LastDenInvite=t
        r.Wander=nil r.BrowseUntil=nil
        self.ctx.npcs:stop(r)
        r.CountedDen=true projected+=1
        self.NextReturnAt=t+T.ReturnRequestGap
    end
    self.projectedDen=projected
    local base=workspace:FindFirstChild("WCEMap")
    if base then
        local attrs={WCE_AmbientInDen=inDen,WCE_AmbientOutsideDen=outside,WCE_AmbientShopping=shopping,
            WCE_AmbientExploring=exploring,WCE_DenPopulationTarget=target,WCE_DenProjected=projected,
            WCE_DenMinimumReserve=floor,WCE_StockedStands=activeStands}
        for key,value in pairs(attrs) do if base:GetAttribute(key)~=value then base:SetAttribute(key,value) end end
    end
end
function S:wander(r,t)
    if U.isDown(r.Model) then return end
    -- Record an actual outside destination arrival, then give that NPC a
    -- protected period in the wider convention before another shopping trip.
    local outside=self.outside or {}
    local den=self.den or {}
    if r.Explore and t>=(r.ExploreDeadline or t+1) then
        r.Explore=nil r.ExploreDeadline=nil r.RoamUntil=nil r.Wander=nil r.BrowseUntil=nil
        r.NextExitRetry=t+T.HallRetrySeconds
        r.Model:SetAttribute("WCE_ExitTimeouts",(r.Model:GetAttribute("WCE_ExitTimeouts") or 0)+1)
        self.ctx.npcs:stop(r)
        r.Model:SetAttribute("WCE_ExploreState","Hall route timed out; retrying later")
    end
    local protected=r.Explore or t<(r.RoamUntil or 0)
    if r.Wander and (not self.ground:markerAllowed(r.Wander) or not self.nav:allows(r,r.Wander.Position)
        or protected and self:isDen(r.Wander.Position)) then
        r.Wander=nil r.BrowseUntil=nil
    end
    r.BadWalkPoints=r.BadWalkPoints or {}
    if not r.Wander and t>=(r.WanderRetryAt or 0) then
        local choices={}
        local function collect(list)
            for _,p in ipairs(list) do
                if self.ground:markerAllowed(p) and self.nav:allows(r,p.Position) and t>=(r.BadWalkPoints[p] or 0) then table.insert(choices,p) end
            end
        end
        local inside=self:isDen(r.Root.Position)
        local deficit=(self.projectedDen or 0)<(self.denTarget or 1)
        -- Den residents select more den browsing points until a deliberate
        -- staggered excursion. Hall residents fill an unmet target.
        local wantsDen=not protected and #den>0 and
            (inside or r.DenReturn or deficit and self.rng:NextNumber()<T.DenBrowseChance)
        if wantsDen then collect(den) end
        if #choices==0 then
            r.DenReturn=nil
            if r.CountedDen and not inside then
                self.projectedDen=math.max(0,(self.projectedDen or 0)-1) r.CountedDen=false
            end
            collect(outside)
        end
        if #choices==0 and #outside==0 then collect(self.walk) end
        if #choices>1 and r.PreviousWander then
            for i,p in ipairs(choices) do if p==r.PreviousWander then table.remove(choices,i) break end end
        end
        if #choices>1 then
            for i=#choices,1,-1 do if #choices>1 and (choices[i].Position-r.Root.Position).Magnitude<=4 then table.remove(choices,i) end end
        end
        if #choices>1 and (r.Explore or wantsDen) then
            -- Reservation penalty spreads browsing customers among den
            -- positions as well as distributing departures around hall markers.
            local used={}
            for _,other in ipairs(self.ctx.npcs.records or {}) do
                if other~=r and other.Wander and self.ctx.npcs:alive(other) then
                    used[other.Wander]=(used[other.Wander] or 0)+1
                end
            end
            local function score(p)
                return (p.Position-r.Root.Position).Magnitude+(used[p] or 0)*T.HallGoalPenalty
            end
            table.sort(choices,function(a,b) return score(a)<score(b) end)
            local best=score(choices[1])
            local count=1
            while count<#choices and count<3 and score(choices[count+1])<=best+5 do count+=1 end
            r.Wander=choices[self.rng:NextInteger(1,count)]
        else r.Wander=#choices>0 and choices[self.rng:NextInteger(1,#choices)] or nil end
        if r.Wander and self:isDen(r.Wander.Position) and not r.CountedDen and not inside then
            self.projectedDen=(self.projectedDen or 0)+1 r.CountedDen=true
        end
        if not r.Wander then r.WanderRetryAt=t+3 end
    end
    if not r.Wander then
        -- Do not constantly send idle attendees back to their den spawn point.
        self.ctx.npcs:stop(r)
        return
    end
    if r.Model:GetAttribute("WCE_WanderDestination")~=r.Wander.Name then r.Model:SetAttribute("WCE_WanderDestination",r.Wander.Name) end
    local result=self.ctx.npcs:walk(r,r.Wander.Position,nil,3)
    if result=="Arrived" then
        if r.Explore and not self:isDen(r.Root.Position) then
            r.Explore=nil r.ExploreDeadline=nil r.DenSince=nil
            r.RoamUntil=t+self.rng:NextInteger(T.ExploreMinSeconds,T.ExploreMaxSeconds)
        end
        if not r.BrowseUntil then r.BrowseUntil=t+self.rng:NextInteger(T.BrowseMinSeconds,T.BrowseMaxSeconds) end
        if t>=r.BrowseUntil then
            r.PreviousWander=r.Wander r.Wander=nil r.BrowseUntil=nil
        end
    elseif result=="Failed" then
        if r.Wander then r.BadWalkPoints[r.Wander]=t+30 end
        r.Wander=nil r.BrowseUntil=nil r.WanderRetryAt=t+1
        if r.DenReturn then r.DenReturn=nil r.LastDenInvite=t end
        self.ctx.npcs:stop(r)
    else r.BrowseUntil=nil end
    local state=r.Explore and "Leaving dealers den" or t<(r.RoamUntil or 0) and "Exploring halls"
        or r.DenReturn and "Returning to dealers den" or self:isDen(r.Root.Position) and "Browsing dealers den"
        or t<(r.NextExitRetry or 0) and "Hall route blocked; retrying" or "Roaming"
    if r.Model:GetAttribute("WCE_ExploreState")~=state then r.Model:SetAttribute("WCE_ExploreState",state) end
end
return S
