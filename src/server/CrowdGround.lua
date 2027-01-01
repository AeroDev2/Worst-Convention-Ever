-- WCE Crowd Repair v1.0.2 | Resolve a single convention ground-floor surface.
local T=require(script.Parent.CrowdTuning)
local U=require(script.Parent.Util)
local Players=game:GetService("Players")
local G={}
G.__index=G
local function allowed(nav,hotel,p)
    return p:IsA("BasePart") and nav:markerAllowed(p) and not hotel:anyRoomAt(p.Position)
end
function G.exclusions(ctx,extra)
    local list={}
    local function add(obj) if obj then table.insert(list,obj) end end
    if extra then for _,obj in ipairs(extra) do add(obj) end end
    for _,name in ipairs({"SoloWalkPoints","SoloNPCSpawns","NPCShoppers","PanelAttendees","DealerBuyers","Staff","DealerZones","MoneySpawns"}) do
        add(ctx.map and ctx.map[name])
    end
    -- Do not mistake a player, attendee, event prop or marker for the floor.
    add(ctx.runtime)
    local base=workspace:FindFirstChild("WCEMap")
    if base then add(base:FindFirstChild("NPCNoWalkZones")) add(base:FindFirstChild("NPCGroundFloor")) end
    for _,p in ipairs(Players:GetPlayers()) do add(p.Character) end
    return list
end
function G.surface(ctx,p,exclude)
    local params=RaycastParams.new()
    params.FilterType=Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances=exclude or G.exclusions(ctx)
    params.RespectCanCollide=true
    local hit=workspace:Raycast(p+Vector3.new(0,1.25,0),Vector3.new(0,-10,0),params)
    if hit and hit.Normal.Y>=0.7 then return hit.Position end
end
-- Pure selection: explicit marker wins. Prefer lowest supported den floor,
-- otherwise the lowest populated elevation cluster. Never use a global world Y=0.
function G.choose(samples,explicit)
    if type(explicit)=="number" then return explicit,"authored NPCGroundFloor" end
    local den={}
    local levels={}
    for _,v in ipairs(samples) do
        table.insert(levels,v.Y)
        if v.Den then table.insert(den,v.Y) end
    end
    if #den>0 then
        table.sort(den)
        return den[1],"dealer-den floor"
    end
    if #levels==0 then return nil,"no supported markers" end
    table.sort(levels)
    -- A lone outlying marker under the intended building should not win over a
    -- well-populated floor; tolerate small variation in authored marker surfaces.
    for i,y in ipairs(levels) do
        if levels[i+1] and levels[i+1]-y<=T.GroundTolerance then return y,"lowest supported cluster" end
    end
    return levels[1],"lowest supported marker"
end
function G.new(ctx,nav)
    local base=workspace:FindFirstChild("WCEMap")
    local self=setmetatable({ctx=ctx,nav=nav,Sample={},Spawn={},Walk={},Reference=nil},G)
    local explicit=base and base:FindFirstChild("NPCGroundFloor")
    local exclude=G.exclusions(ctx)
    local samples={}
    local function collect(folder,list)
        for _,p in ipairs(U.children(folder)) do
            if allowed(nav,ctx.hotel,p) then
                local floor=G.surface(ctx,p.Position,exclude)
                -- Markers on floors the crowd policy forbids (e.g. the second
                -- floor) are never valid spawn or wander targets.
                if floor and nav.Policy:floorAllowed({},floor+Vector3.new(0,2.8,0))
                    and not nav.Policy:zoneAt(floor+Vector3.new(0,2.8,0)) then
                    local den=false
                    for _,zone in ipairs(U.children(ctx.map.DealerZones)) do
                        if U.inside(zone,p.Position) then den=true break end
                    end
                    self.Sample[p]=floor
                    table.insert(list,p)
                    table.insert(samples,{Y=floor.Y,Den=den})
                end
            end
        end
    end
    collect(ctx.map.SoloNPCSpawns,self.Spawn)
    collect(ctx.map.SoloWalkPoints,self.Walk)
    if T.GroundOnly then
        local authored
        if explicit and explicit:IsA("BasePart") then
            local floor=G.surface(ctx,explicit.Position,exclude)
            authored=floor and floor.Y or explicit.Position.Y
        end
        self.Reference,self.Source=G.choose(samples,authored)
        if base then base:SetAttribute("WCE_NPCGroundY",self.Reference) end
    end
    local function filter(list)
        local out={}
        for _,p in ipairs(list) do if self:markerAllowed(p) then table.insert(out,p) end end
        table.sort(out,function(a,b) if a.Position.Y==b.Position.Y then return a.Name<b.Name end return a.Position.Y<b.Position.Y end)
        return out
    end
    self.Spawn=filter(self.Spawn)
    self.Walk=filter(self.Walk)
    if T.GroundOnly then
        print("[WCE Crowd] Ground height: "..tostring(self.Reference).." ("..tostring(self.Source).."); "..#self.Spawn.." spawn markers, "..#self.Walk.." walk markers")
        if self.Reference==nil then U.warn("No supported ground-floor markers. Add NPCGroundFloor and accessible SoloNPCSpawns/SoloWalkPoints.") end
    end
    return self
end
function G:markerAllowed(p)
    local floor=self.Sample[p]
    return floor~=nil and self.nav:markerAllowed(p)
        and self.nav.Policy:floorAllowed({},floor)
        and (not T.GroundOnly or self.Reference~=nil and math.abs(floor.Y-self.Reference)<=T.GroundTolerance)
end
function G:positions()
    local list={}
    -- Use authored spawn markers first, then existing walk points as safe additional slots.
    for _,source in ipairs({self.Spawn,self.Walk}) do
        for _,p in ipairs(source) do
            local pos=self.Sample[p]
            local distinct=true
            for _,other in ipairs(list) do
                if (pos-self.Sample[other]).Magnitude<T.SpawnSpacing then distinct=false break end
            end
            if distinct then table.insert(list,p) end
        end
    end
    return list
end
function G:rootPosition(marker,model)
    if not self:markerAllowed(marker) then return nil end
    return self:rootAt(marker.Position,model,marker,T.SpawnSpacing)
end
-- Panel seats and special actors use the same actual floor/clearance checks.
function G:rootAt(position,model,marker,spacing)
    local floor=G.surface(self.ctx,position,G.exclusions(self.ctx,{model,marker}))
    if not floor or (T.GroundOnly and (self.Reference==nil or math.abs(floor.Y-self.Reference)>T.GroundTolerance)) then return nil end
    spacing=spacing or T.SpawnSpacing
    local hum=U.part(model,"HumanoidRootPart")
    local humanoid=model:FindFirstChildOfClass("Humanoid")
    if not hum or not humanoid then return nil end
    local height=hum.Size.Y/2+humanoid.HipHeight
    if humanoid.RigType==Enum.HumanoidRigType.R6 then
        local leg=model:FindFirstChild("Left Leg")
        height+=leg and leg:IsA("BasePart") and leg.Size.Y or 2
    end
    height=math.max(2.5,height)
    local pos=floor+Vector3.new(0,height,0)
    -- Never spawn onto a floor the crowd policy forbids (second floor).
    if not self.nav.Policy:floorAllowed({},pos) then return nil end
    if self.nav.Policy:zoneAt(pos) or self.ctx.hotel:anyRoomAt(pos) then return nil end
    -- Never spawn another attendee on top of a character already there.
    for _,r in ipairs(self.ctx.npcs.records) do
        if self.ctx.npcs:alive(r) and (r.Root.Position-pos).Magnitude<spacing then return nil end
    end
    for _,group in ipairs({self.ctx.npcs.events or {},self.ctx.staff and self.ctx.staff.staff or {},self.ctx.specialNPCs and self.ctx.specialNPCs.records or {}}) do
        for _,r in pairs(group) do
            if r.Model~=model and r.Root and r.Hum and r.Hum.Health>0 and r.Model.Parent and (r.Root.Position-pos).Magnitude<spacing then return nil end
        end
    end
    for _,p in ipairs(Players:GetPlayers()) do
        local root=U.root(p)
        if root and (root.Position-pos).Magnitude<spacing then return nil end
    end
    local overlap=OverlapParams.new()
    overlap.FilterType=Enum.RaycastFilterType.Exclude
    overlap.FilterDescendantsInstances=G.exclusions(self.ctx,{model,marker})
    overlap.RespectCanCollide=true
    overlap.MaxParts=1
    -- A low box floating just above the floor rejects spawning inside walls/counters.
    if #workspace:GetPartBoundsInBox(CFrame.new(floor+Vector3.new(0,2.65,0)),Vector3.new(3.2,4.6,3.2),overlap)>0 then return nil end
    return pos
end
return G
