-- Hotel reservations, private rooms and guest access | v0.10.0
local Players=game:GetService("Players")
local U=require(script.Parent.Util)
local Counter=require(script.Parent.CounterAccess)
local Hotel={}
Hotel.__index=Hotel
local function count(t)
    local n=0 for _ in pairs(t) do n+=1 end return n
end
function Hotel.new(ctx)
    local self=setmetatable({ctx=ctx,rooms={},assignments={},sessions={},controls={},safeState={}},Hotel)
    local c=ctx.config
    local doorsOK,doors=pcall(function() return require(script.Parent.HotelDoors).find(ctx.map.HotelRooms) end)
    if doorsOK then self.doorSystem=doors else U.warn("Hotel door binding unavailable: "..tostring(doors)) end
    local physicalCount=0
    for _,model in ipairs(U.children(ctx.map.HotelRooms)) do
        local id=model:GetAttribute("RoomId")
        local door,exit=U.part(model,"Door"),U.part(model,"Exit")
        local inside,outside,bounds=U.part(model,"Inside"),U.part(model,"Outside"),U.part(model,"Bounds")
        if model:IsA("Model") and U.str(id) and not self.rooms[id] and door and exit and inside and outside and bounds
            and U.inside(bounds,inside.Position) and not U.inside(bounds,outside.Position) then
            local room={Id=id,Model=model,Door=door,Exit=exit,Inside=inside,Outside=outside,Bounds=bounds,Owner=nil,
                Trusted={},Invites={},Control=U.part(model,"Control"),Mirror=U.part(model,"Mirror")}
            self.rooms[id]=room
            if self.doorSystem then
                local ok,bound=pcall(self.doorSystem.bind,self.doorSystem,self,room)
                if ok and bound then physicalCount+=1
                elseif not ok then U.warn("Hotel door "..id.." recovered: "..tostring(bound)) end
            end
            if room.Control and U.inside(bounds,room.Control.Position) then
                U.prompt(room.Control,"Manage room","Your hotel haven",function(p) self:openControl(p,room) end,c.InteractionDistance)
            else U.warn("Room "..id.." has no valid Control marker; owner management unavailable.") end
            if room.Mirror and U.inside(bounds,room.Mirror.Position) then
                U.prompt(room.Mirror,"Customize character","Mirror",function(p)
                    if ctx.avatar then ctx.avatar:open(p,room) end
                end,c.InteractionDistance)
            else U.warn("Room "..id.." has no valid Mirror marker; customization unavailable.") end
        else U.warn("Invalid or duplicate hotel room: "..model:GetFullName()) end
    end
    print("[WCE Hotel] Physical walk-in doors ready: "..physicalCount.." / "..count(self.rooms))
    for _,desk in ipairs(U.children(ctx.map.ReceptionDesks)) do
        if desk:IsA("BasePart") then
            Counter.prompt(desk,"Check in","Hotel reception",function(p)
                if not ctx.profiles:get(p) then return end
                if ctx.welcome then ctx.welcome:hotelDesk(p) end
                self.sessions[p]={Part=desk,Expires=os.clock()+c.DeskSessionSeconds}
                self:show(p)
            end,c.InteractionDistance)
        else U.warn("Reception desk needs a BasePart: "..desk.Name) end
    end
    task.spawn(function()
        while true do task.wait(c.RoomCheckInterval) self:checkRooms() end
    end)
    return self
end
function Hotel:teleport(p,marker)
    local root=U.root(p)
    if not root or not marker:IsDescendantOf(workspace) then return false end
    root.AssemblyLinearVelocity=Vector3.zero root.AssemblyAngularVelocity=Vector3.zero
    p.Character:PivotTo(marker.CFrame*root.CFrame:ToObjectSpace(p.Character:GetPivot()))
    if self.ctx.ragdolls then self.ctx.ragdolls:resetFall(p.Character) end
    return true
end
function Hotel:canAccess(p,room)
    if not room or not room.Owner then return false end
    if room.Owner==p then return true end
    local key=tostring(p.UserId)
    if room.Trusted[key] then return true end
    local invite=room.Invites[key]
    if not invite then return false end
    if invite.Entered then return invite.Character==p.Character end
    return invite.Expires>os.clock()
end
function Hotel:roomAt(p,position)
    local own=self.assignments[p]
    if own and self:canAccess(p,own) and U.inside(own.Bounds,position) then return own end
    for _,room in pairs(self.rooms) do
        if room~=own and room.Owner and self:canAccess(p,room) and U.inside(room.Bounds,position) then return room end
    end
    return nil
end
function Hotel:safe(p,position)
    return self:roomAt(p,position)~=nil
end
function Hotel:anyRoomAt(position)
    for _,room in pairs(self.rooms) do
        if U.inside(room.Bounds,position) then return room end
    end
    return nil
end
function Hotel:privateRoomAt(position)
    for _,room in pairs(self.rooms) do
        if room.Owner and U.inside(room.Bounds,position) then return room end
    end
    return nil
end
function Hotel:status(p,force)
    self.safeState=self.safeState or {}
    local root=U.root(p)
    local room=root and self:roomAt(p,root.Position)
    local value=room and room.Id or false
    if force or self.safeState[p]~=value then
        self.safeState[p]=value
        self.ctx:send(p,"HotelSafety",value)
    end
end
function Hotel:checkRooms()
    if self.doorSystem then
        local ok,err=pcall(self.doorSystem.tick,self.doorSystem)
        if not ok and not self.DoorTickWarned then self.DoorTickWarned=true U.warn("Hotel door update failed: "..tostring(err)) end
    end
    for _,room in pairs(self.rooms) do
        for key,invite in pairs(room.Invites) do
            local p=invite.Player
            local root=p and U.root(p)
            if not p or p.Parent~=Players or (invite.Entered and (not root or p.Character~=invite.Character or not U.inside(room.Bounds,root.Position)))
                or (not invite.Entered and invite.Expires<=os.clock()) then room.Invites[key]=nil end
        end
    end
    for _,p in ipairs(Players:GetPlayers()) do
        local root=U.root(p)
        if root then
            for _,room in pairs(self.rooms) do
                if U.inside(room.Bounds,root.Position) then
                    if not self:canAccess(p,room) then
                        self:teleport(p,room.Outside)
                        self.ctx:notice(p,"Private hotel room. Permission required.")
                    else
                        local invite=room.Invites[tostring(p.UserId)]
                        if invite and not invite.Entered then invite.Entered=true invite.Character=p.Character end
                    end
                    break
                end
            end
        end
        self:status(p,false)
    end
end
function Hotel:openControl(p,room)
    local root=U.root(p)
    if not root or room.Owner~=p or not self.ctx.profiles:get(p) or not room.Control or not U.inside(room.Bounds,root.Position) then
        self.ctx:notice(p,"Only the room owner can manage it.") return
    end
    self.controls[p]={Room=room,Expires=os.clock()+self.ctx.config.HotelAccess.ControlSeconds}
    self:showControl(p,room)
end
function Hotel:control(p)
    local s=self.controls[p]
    local root=U.root(p)
    if s and s.Expires>=os.clock() and s.Room.Owner==p and root and U.inside(s.Room.Bounds,root.Position) and self.ctx.profiles:get(p) then
        return s.Room
    end
    return nil
end
function Hotel:showControl(p,room)
    local trusted,invited,online={},{},{}
    for key,name in pairs(room.Trusted) do table.insert(trusted,{Id=key,Name=name}) end
    for key,invite in pairs(room.Invites) do
        if invite.Player then table.insert(invited,{Id=key,Name=invite.Player.Name,Entered=invite.Entered}) end
    end
    for _,other in ipairs(Players:GetPlayers()) do
        if other~=p then table.insert(online,{Id=tostring(other.UserId),Name=other.Name,Display=other.DisplayName}) end
    end
    self.ctx:send(p,"Panel",{Kind="RoomControl",Room=room.Id,Trusted=trusted,Invited=invited,Online=online})
end
function Hotel:guest(p,key,mode)
    local room=self:control(p)
    local data=self.ctx.profiles:get(p)
    if not room or not data or not U.str(key) or not U.str(mode) or key==tostring(p.UserId) then return end
    local id=tonumber(key)
    if not U.integer(id,-9007199254740991,9007199254740991) or id==0 or tostring(id)~=key then return end
    local target=Players:GetPlayerByUserId(id)
    if mode=="Revoke" then
        data.HotelGuests[key]=nil room.Trusted[key]=nil room.Invites[key]=nil
        if target then
            local root=U.root(target)
            if root and U.inside(room.Bounds,root.Position) then self:teleport(target,room.Outside) end
            self.ctx:notice(target,"Access to room "..room.Id.." was revoked.")
        end
    elseif mode=="Trust" and target then
        if not room.Trusted[key] and count(room.Trusted)>=self.ctx.config.HotelAccess.MaxTrusted then
            self.ctx:notice(p,"Trusted guest limit reached.") return
        end
        room.Trusted[key]=target.Name data.HotelGuests[key]=target.Name room.Invites[key]=nil
        self.ctx:notice(target,p.DisplayName.." granted you ongoing access to room "..room.Id..".")
    elseif mode=="Invite" and target then
        if room.Trusted[key] then self.ctx:notice(p,"That player already has ongoing access.") return end
        if not room.Invites[key] and count(room.Invites)>=self.ctx.config.HotelAccess.MaxInvites then self.ctx:notice(p,"Invitation limit reached.") return end
        local root=U.root(target)
        local entered=root~=nil and U.inside(room.Bounds,root.Position)
        room.Invites[key]={Player=target,Entered=entered,Character=entered and target.Character or nil,
            Expires=os.clock()+self.ctx.config.HotelAccess.InviteSeconds}
        self.ctx:notice(target,p.DisplayName.." invited you to room "..room.Id.." for one visit.")
    else return end
    self:showControl(p,room)
end
function Hotel:list()
    local result={}
    for id,room in pairs(self.rooms) do
        if room.Door:IsDescendantOf(workspace) then table.insert(result,{Id=id,Available=room.Owner==nil}) end
    end
    table.sort(result,function(a,b) return a.Id<b.Id end)
    return result
end
function Hotel:show(p)
    local data=self.ctx.profiles:get(p)
    if not data then return end
    local assigned=self.assignments[p]
    self.ctx:send(p,"Panel",{Kind="Hotel",Rooms=self:list(),OwnsHotel=data.OwnsHotel,Assigned=assigned and assigned.Id or nil,Price=self.ctx.config.HotelPrice})
end
function Hotel:claim(p,id)
    local ctx,c=self.ctx,self.ctx.config
    local data=ctx.profiles:get(p)
    local session=self.sessions[p]
    if not data or not U.str(id) or not session or session.Expires<os.clock() or not Counter.canUse(p,session.Part,c.InteractionDistance+2) then
        ctx:notice(p,"Return to hotel reception first.") return
    end
    if self.assignments[p] then ctx:notice(p,"You already have a room in this server.") return end
    local room=self.rooms[id]
    if not room or room.Owner or not room.Door:IsDescendantOf(workspace) then ctx:notice(p,"Room unavailable. Try another.") self:show(p) return end
    if not data.OwnsHotel and data.Money<c.HotelPrice then ctx:notice(p,"You cannot afford a hotel room yet.") return end
    if not data.OwnsHotel then data.Money-=c.HotelPrice data.OwnsHotel=true end
    room.Owner=p room.Trusted={} room.Invites={}
    for key,name in pairs(data.HotelGuests or {}) do room.Trusted[key]=name end
    self.assignments[p]=room
    if ctx.furniture then ctx.furniture:load(room,p) end
    if ctx.attendance then ctx.attendance:touch(p) end
    ctx:state(p) ctx:notice(p,"Room "..id.." is yours. Enjoy your questionable stay.") self:show(p)
end
function Hotel:remove(p)
    local room=self.assignments[p]
    if room then
        if self.ctx.furniture then self.ctx.furniture:release(room) end
        room.Owner=nil room.Trusted={} room.Invites={}
        for _,guest in ipairs(Players:GetPlayers()) do
            if guest~=p then
                local root=U.root(guest)
                if root and U.inside(room.Bounds,root.Position) then
                    self:teleport(guest,room.Outside) self.ctx:notice(guest,"The hotel room has checked out.")
                end
            end
        end
    end
    for _,r in pairs(self.rooms) do r.Invites[tostring(p.UserId)]=nil end
    self.assignments[p]=nil self.sessions[p]=nil self.controls[p]=nil
    if self.safeState then self.safeState[p]=nil end
end
return Hotel
