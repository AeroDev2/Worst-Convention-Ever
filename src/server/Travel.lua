-- v1.1.8: explicit, server-owned destination picker; no arbitrary client CFrames.
local U=require(script.Parent.Util)
local T={}
T.__index=T
local V=Vector3.new
local DEST={DealersDen="Dealers den",PanelRoom1="Panel room 1",PanelRoom2="Panel room 2",Hotel="My hotel room"}
function T.new(ctx) return setmetatable({ctx=ctx,last={}},T) end
local function zonePart(n) return n:IsA("BasePart") and n or U.part(n,"Bounds") or U.part(n,"Zone") end
local function insideFolder(f,pos)
    for _,n in ipairs(U.children(f)) do local b=zonePart(n) if b and U.inside(b,pos) then return true end end
    return false
end
local function height(h,root,character)
    local gap=h.HipHeight+root.Size.Y/2
    if h.RigType==Enum.HumanoidRigType.R6 then local leg=U.part(character,"Left Leg") if leg then gap+=leg.Size.Y end end
    return math.clamp(gap,2,8)
end
function T:clearPosition(p,marker,room)
    local root,hum=U.root(p)
    if not root or not marker or not marker:IsDescendantOf(workspace) then return end
    local params=RaycastParams.new() params.FilterType=Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances={p.Character,marker}
    params.RespectCanCollide=true params.IgnoreWater=true
    local overlap=OverlapParams.new() overlap.FilterType=Enum.RaycastFilterType.Exclude
    overlap.FilterDescendantsInstances={p.Character,marker} overlap.RespectCanCollide=true
    local h=height(hum,root,p.Character)
    local pos=marker.Position
    -- Do not blindly teleport into props, floors, or another player's room.
    for _,offset in ipairs({V(0,0,0),V(2.5,0,0),V(-2.5,0,0),V(0,0,2.5),V(0,0,-2.5)}) do
        local at=pos+offset
        local hit=workspace:Raycast(at+V(0,2,0),V(0,-10,0),params)
        if hit and hit.Normal.Y>=.75 and math.abs(hit.Position.Y+h-pos.Y)<=4 then
            local target=hit.Position+V(0,h+.06,0)
            local permitted=room and U.inside(room.Bounds,target) and self.ctx.hotel:canAccess(p,room)
                or not room and not self.ctx.hotel:anyRoomAt(target) and not insideFolder(self.ctx.map.StaffAreas,target)
            if permitted and #workspace:GetPartBoundsInBox(CFrame.new(hit.Position+V(0,2.8,0)),V(2.6,5.35,2.6),overlap)==0 then
                return CFrame.new(target)*marker.CFrame.Rotation
            end
        end
    end
end
local function distanceToZone(zone,pos)
    local localPos=zone.CFrame:PointToObjectSpace(pos)
    local x=math.max(math.abs(localPos.X)-zone.Size.X/2,0)
    local z=math.max(math.abs(localPos.Z)-zone.Size.Z/2,0)
    return math.sqrt(x*x+z*z)
end
function T:candidates(id)
    local base=workspace:FindFirstChild("WCEMap")
    local explicit=base and base:FindFirstChild("TravelPoints")
    local override=explicit and explicit:FindFirstChild(id)
    local result={}
    if override and override:IsA("BasePart") and override.Anchored then result[#result+1]=override end
    local panelFolder=workspace:FindFirstChild("PanelRooms")
    local room=panelFolder and U.part(panelFolder,id)
    local ranked={}
    for _,m in ipairs(U.children(self.ctx.map.SoloWalkPoints)) do
        if m:IsA("BasePart") and not m:GetAttribute("NPCOutdoor") and not self.ctx.hotel:anyRoomAt(m.Position)
            and not insideFolder(self.ctx.map.StaffAreas,m.Position) then
            local d
            if id=="DealersDen" then
                for _,node in ipairs(U.children(self.ctx.map.DealerZones)) do
                    local zone=zonePart(node)
                    if zone and U.inside(zone,m.Position) and math.abs(m.Position.Y-(zone.Position.Y-zone.Size.Y/2+3))<5 then
                        local dist=(m.Position-zone.Position).Magnitude
                        d=not d and dist or math.min(d,dist)
                    end
                end
            elseif room and math.abs(m.Position.Y-(room.Position.Y-room.Size.Y/2+3))<5
                and not insideFolder(panelFolder,m.Position) then
                local dist=distanceToZone(room,m.Position)
                if dist<55 then d=dist end
            end
            if d then ranked[#ranked+1]={Part=m,D=d} end
        end
    end
    table.sort(ranked,function(a,b) return a.D<b.D end)
    for i=1,math.min(#ranked,18) do result[#result+1]=ranked[i].Part end
    return result
end
function T:go(p,id)
    local ctx=self.ctx
    if type(id)~="string" or not DEST[id] or not ctx.profiles:get(p) then return false end
    local root,hum=U.root(p)
    if not root or U.isDown(p.Character) or hum.Sit then return false end
    if os.clock()-(self.last[p] or -math.huge)<(ctx.config.TravelCooldown or 8) then ctx:notice(p,"Fast travel is cooling down.") return false end
    if (ctx.panels and (ctx.panels.hosts[p] or ctx.panels:inDimension(p))) or (ctx.jobs and ctx.jobs.shifts[p]) or (ctx.machines and ctx.machines.attempts[p]) or (ctx.rigs and ctx.rigs.players[p] and ctx.rigs.players[p].Busy) then
        ctx:notice(p,"Finish your current activity first.") return false
    end
    local target
    if id=="Hotel" then
        local room=ctx.hotel.assignments[p]
        if not room or room.Owner~=p then ctx:notice(p,"Claim your hotel room at reception first.") return false end
        target=self:clearPosition(p,room.Inside,room)
    else
        for _,marker in ipairs(self:candidates(id)) do
            target=self:clearPosition(p,marker)
            if target then break end
        end
    end
    if not target then ctx:notice(p,"No clear arrival point for "..DEST[id]..".") return false end
    root.AssemblyLinearVelocity=Vector3.zero root.AssemblyAngularVelocity=Vector3.zero
    p.Character:PivotTo(target*root.CFrame:ToObjectSpace(p.Character:GetPivot()))
    self.last[p]=os.clock()
    if ctx.ragdolls then ctx.ragdolls:resetFall(p.Character) end
    ctx.hotel:status(p,true)
    ctx:send(p,"TravelResult",id) ctx:notice(p,"Arrived: "..DEST[id])
    return true
end
function T:remove(p) self.last[p]=nil end
return T
