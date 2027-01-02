-- v1.1.8: bind actual authored Default / Closed / Opened hotel door poses.
local Players=game:GetService("Players")
local TweenService=game:GetService("TweenService")
local U=require(script.Parent.Util)
local D={}
D.__index=D
local function pose(model,name)
    local group=model:FindFirstChild(name)
    local base,handle=U.part(group,"Base"),U.part(group,"Handle")
    if not base or not handle then return end
    return {Base=base,Handle=handle}
end
function D.find(rooms)
    local hotel=U.sceneFolder("Hotel")
    local container=hotel and (hotel:FindFirstChild("Doors") or hotel:FindFirstChild("Doors",true))
        or U.sceneFolder("HotelDoors")
    local candidates,seen={},{}
    local structure=workspace:FindFirstChild("Structure")
    local models=container and container:GetDescendants() or hotel and hotel:GetDescendants() or {}
    -- If the builder removed the Hotel/Doors container, search only the
    -- consolidated scene's containers, and only admit exact three-pose rigs.
    -- The scan is one-time and bounded; no physics or map parts are copied.
    if #models==0 and structure then
        local queue,index={structure},1
        while index<=#queue and index<=5000 do
            for _,o in ipairs(queue[index]:GetChildren()) do
                if o:IsA("Model") or o:IsA("Folder") then
                    if o:IsA("Model") and o:FindFirstChild("Default") and o:FindFirstChild("Closed") and o:FindFirstChild("Opened") then
                        models[#models+1]=o
                    elseif #queue<5000 then queue[#queue+1]=o end
                end
            end
            index+=1
        end
    end
    -- Explicit links survive a move even outside the old Hotel/Doors tree.
    for _,room in ipairs(rooms and rooms:GetChildren() or {}) do
        local ref=room:FindFirstChild("DoorArt")
        if ref and ref:IsA("ObjectValue") and ref.Value and ref.Value:IsDescendantOf(workspace) then models[#models+1]=ref.Value end
    end
    for _,m in ipairs(models) do
        if m:IsA("Model") and not seen[m] then
            seen[m]=true
            local live,closed,opened=pose(m,"Default"),pose(m,"Closed"),pose(m,"Opened")
            if live and closed and opened and live.Base.Anchored and live.Handle.Anchored
                and (closed.Base.Position-opened.Base.Position).Magnitude<=12 then
                candidates[#candidates+1]={Model=m,Live=live,Closed=closed,Opened=opened}
            end
        end
    end
    print("[WCE Hotel] Found "..#candidates.." physical door pose rigs")
    return setmetatable({Candidates=candidates,Used={},Doors={}},D)
end
function D.choose(candidates,used,position,explicit)
    local best,distance,second
    for _,candidate in ipairs(candidates) do
        if not used[candidate.Model] and (not explicit or candidate.Model==explicit) then
            local dist=(candidate.Closed.Base.Position-position).Magnitude
            if dist<=4 then
                if not distance or dist<distance then second=distance best,distance=candidate,dist
                elseif not second or dist<second then second=dist end
            end
        end
    end
    if not explicit and second and second-distance<.15 then return nil end
    return best
end
local function oldMechanics(c)
    -- Disable only legacy behavior on this particular door, not hotel lamps,
    -- glass doors or scripts attached to other room art.
    for _,o in ipairs(c.Model:GetDescendants()) do
        if o:IsA("ProximityPrompt") or o:IsA("ClickDetector") then
            if o:IsA("ProximityPrompt") then o.Enabled=false else o.MaxActivationDistance=0 end
        elseif o:IsA("BaseScript") then o.Disabled=true end
    end
    local folder=c.Model.Parent
    if folder and folder:IsA("Folder") and folder.Name=="Door" then
        local modelCount=0
        for _,o in ipairs(folder:GetChildren()) do if o:IsA("Model") then modelCount+=1 end end
        if modelCount==1 then
            for _,o in ipairs(folder:GetChildren()) do if o:IsA("BaseScript") then o.Disabled=true end end
        end
    end
end
function D:bind(hotel,room)
    local ref=room.Model:FindFirstChild("DoorArt")
    local explicit=ref and ref:IsA("ObjectValue") and ref.Value or nil
    local c=D.choose(self.Candidates,self.Used,room.Door.Position,explicit)
    if not c then U.warn("Room "..room.Id.." has no matching physical door. Link its existing Default/Closed/Opened model via DoorArt ObjectValue.") return false end
    self.Used[c.Model]=true
    oldMechanics(c)
    c.Room=room c.Open=false c.Busy=false c.Due=0
    c.Live.Base.CFrame=c.Closed.Base.CFrame c.Live.Handle.CFrame=c.Closed.Handle.CFrame
    c.Live.Base.CanCollide=true c.Live.Handle.CanCollide=false c.Live.Handle.CanTouch=false
    -- The user's pose references remain untouched and never block passage.
    for _,group in ipairs({c.Closed,c.Opened}) do
        group.Base.CanCollide=false group.Handle.CanCollide=false
        group.Base.CanQuery=false group.Handle.CanQuery=false
    end
    c.Prompt=U.prompt(c.Live.Base,"Open door","Room "..room.Id,function(p)
        if not hotel.ctx.profiles:get(p) then return end
        local root=U.root(p)
        if not root then return end
        -- Allow egress even if access was revoked while someone was inside.
        if not hotel:canAccess(p,room) and not U.inside(room.Bounds,root.Position) then
            hotel.ctx:notice(p,"This room is private. Ask its owner for access.") return
        end
        if c.Busy then return end
        if c.Open then
            if not self:blocked(c) then self:move(c,false) end
        else self:move(c,true) end
    end,8)
    if not c.Prompt then return false end
    room.PhysicalDoor=c
    self.Doors[#self.Doors+1]=c
    return true
end
function D:blocked(c)
    local frame=c.Closed.Base.CFrame
    local size=c.Closed.Base.Size
    for _,p in ipairs(Players:GetPlayers()) do
        local root=U.root(p)
        if root then
            local localPos=frame:PointToObjectSpace(root.Position)
            if math.abs(localPos.X)<size.X/2+1.45 and math.abs(localPos.Y)<size.Y/2+1.5
                and math.abs(localPos.Z)<2.6 then return true end
        end
    end
    return false
end
function D:move(c,open)
    if c.Busy or c.Open==open or not c.Live.Base:IsDescendantOf(workspace) then return end
    c.Busy=true c.Live.Base.CanCollide=false
    local goal=open and c.Opened or c.Closed
    local info=TweenInfo.new(.32,Enum.EasingStyle.Sine,Enum.EasingDirection.InOut)
    local baseTween=TweenService:Create(c.Live.Base,info,{CFrame=goal.Base.CFrame})
    local handleTween=TweenService:Create(c.Live.Handle,info,{CFrame=goal.Handle.CFrame})
    local hinge=c.Model:FindFirstChild("HingePoint")
    local audio=hinge and hinge:FindFirstChildOfClass("Sound")
    if audio then audio:Play() end
    c.Prompt.Enabled=false
    baseTween:Play() handleTween:Play()
    task.delay(.35,function()
        if not c.Live.Base.Parent then return end
        c.Live.Base.CFrame=goal.Base.CFrame c.Live.Handle.CFrame=goal.Handle.CFrame
        c.Open=open c.Busy=false c.Due=os.clock()+5
        -- If a player stepped into the door during closing, reopen rather than crushing.
        if not open and self:blocked(c) then self:move(c,true) return end
        c.Live.Base.CanCollide=true
        c.Prompt.ActionText=open and "Close door" or "Open door"
        c.Prompt.Enabled=true
    end)
end
function D:tick()
    for _,c in ipairs(self.Doors) do
        if c.Open and not c.Busy and os.clock()>=c.Due and not self:blocked(c) then self:move(c,false) end
    end
end
return D
