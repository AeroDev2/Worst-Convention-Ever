-- Personal room layouts, validated surface mounting and reserved items | v0.10.0
local ReplicatedStorage=game:GetService("ReplicatedStorage")
local HttpService=game:GetService("HttpService")
local U=require(script.Parent.Util)
local A=require(script.Parent.AchievementData)
local Furniture={}
Furniture.__index=Furniture

local function boxParts(obj)
    local parts={}
    if obj:IsA("BasePart") then table.insert(parts,obj) end
    for _,d in ipairs(obj:GetDescendants()) do if d:IsA("BasePart") then table.insert(parts,d) end end
    return parts
end
local function corners(cf,size,callback)
    for _,x in ipairs({-1,1}) do
        for _,y in ipairs({-1,1}) do
            for _,z in ipairs({-1,1}) do
                if not callback(cf:PointToWorldSpace(Vector3.new(x*size.X/2,y*size.Y/2,z*size.Z/2))) then return false end
            end
        end
    end
    return true
end
function Furniture.fits(x,z,rotation,grid,width,depth,areaX,areaZ)
    if rotation%2==1 then width,depth=depth,width end
    return math.abs(x*grid)+width/2<=areaX/2+0.001 and math.abs(z*grid)+depth/2<=areaZ/2+0.001
end
function Furniture.new(ctx)
    local self=setmetatable({ctx=ctx,sessions={},templates={}},Furniture)
    local asset=ReplicatedStorage.WCE:FindFirstChild("Assets")
    local library=asset and asset:FindFirstChild("Furniture")
    for id,item in pairs(ctx.config.Items) do
        if item.Decor and library then
            local template=library:FindFirstChild(item.Template)
            if template and (template:IsA("Model") or template:IsA("BasePart")) then
                local d=item.Decor
                local pivot=template:GetPivot()
                local parts=boxParts(template)
                local valid=#parts>0 and #parts<=ctx.config.Decor.MaxTemplateParts
                for _,part in ipairs(parts) do
                    if not corners(part.CFrame,part.Size,function(world)
                        local p=pivot:PointToObjectSpace(world)
                        return math.abs(p.X)<=d.X/2+0.025 and math.abs(p.Z)<=d.Z/2+0.025 and p.Y>=-0.025 and p.Y<=d.H+0.025
                    end) then valid=false break end
                end
                if valid then self.templates[id]=template else U.warn("Furniture template exceeds configured bounds or part limit: "..item.Template.." (using placeholder)") end
            end
        end
    end
    for _,room in pairs(ctx.hotel.rooms) do
        room.Surfaces={}
        for _,part in ipairs(U.children(room.Model:FindFirstChild("DecorSurfaces"))) do
            local kind=part:GetAttribute("SurfaceType")
            if part:IsA("BasePart") and U.str(part.Name) and not room.Surfaces[part.Name]
                and (kind=="Floor" or kind=="Wall" or kind=="Table") then
                room.Surfaces[part.Name]={Part=part,Kind=kind}
            else U.warn("Invalid or duplicate decor surface: "..part:GetFullName()) end
        end
        room.KeepClear=room.Model:FindFirstChild("KeepClear")
        room.DecorLive={}
    end
    return self
end
function Furniture:release(room)
    if room.DecorRuntime then room.DecorRuntime:Destroy() end
    room.DecorRuntime=nil room.Proxies=nil room.DecorLive={}
    for p,s in pairs(self.sessions) do if s.Room==room then self.sessions[p]=nil end end
end
function Furniture:createRuntime(room)
    local folder=Instance.new("Folder") folder.Name="Decor_"..room.Id folder.Parent=self.ctx.runtime
    local proxies=Instance.new("Folder") proxies.Name="Occupancy" proxies.Parent=folder
    room.DecorRuntime=folder room.Proxies=proxies
end
function Furniture:geometry(room,record,ignoreId)
    local c=self.ctx.config
    local item=c.Items[record.Item]
    local d=item and item.Decor
    local surface=room.Surfaces and room.Surfaces[record.Surface]
    if not d or not surface or surface.Kind~=d.Surface or not surface.Part:IsDescendantOf(workspace) then
        return nil,nil,"This surface or furniture type is unavailable."
    end
    if not U.integer(record.X,-c.Decor.MaxIndex,c.Decor.MaxIndex) or not U.integer(record.Z,-c.Decor.MaxIndex,c.Decor.MaxIndex)
        or not U.integer(record.Rotation,0,3) then return nil,nil,"Invalid grid position." end
    local part=surface.Part
    if not Furniture.fits(record.X,record.Z,record.Rotation,c.Decor.Grid,d.X,d.Z,part.Size.X,part.Size.Z) then
        return nil,nil,"The decoration does not fit on that surface."
    end
    local pivot=part.CFrame*CFrame.new(record.X*c.Decor.Grid,part.Size.Y/2+0.015,record.Z*c.Decor.Grid)
        *CFrame.Angles(0,record.Rotation*math.pi/2,0)
    local cf=pivot*CFrame.new(0,d.H/2,0)
    local size=Vector3.new(d.X,d.H,d.Z)
    if not corners(cf,size,function(pos) return U.inside(room.Bounds,pos) end) then return nil,nil,"Decoration would extend outside your room." end
    local querySize=Vector3.new(math.max(0.02,d.X-0.06),math.max(0.02,d.H-0.06),math.max(0.02,d.Z-0.06))
    local params=OverlapParams.new()
    params.FilterType=Enum.RaycastFilterType.Include
    params.FilterDescendantsInstances={room.Model}
    params.RespectCanCollide=true
    if #workspace:GetPartBoundsInBox(cf,querySize,params)>0 then return nil,nil,"Decoration intersects permanent room geometry." end
    local targets={}
    if room.KeepClear then table.insert(targets,room.KeepClear) end
    if room.Proxies then table.insert(targets,room.Proxies) end
    if #targets>0 then
        params.FilterDescendantsInstances=targets params.RespectCanCollide=false
        local old=ignoreId and room.DecorLive[ignoreId]
        for _,hit in ipairs(workspace:GetPartBoundsInBox(cf,querySize,params)) do
            if not old or hit~=old.Proxy then return nil,nil,"Decoration overlaps another object or a protected walkway." end
        end
    end
    return pivot,cf,nil
end
function Furniture:build(room,id,record,pivot,cf)
    local d=self.ctx.config.Items[record.Item].Decor
    local visual,proxy
    local ok,err=pcall(function()
        local template=self.templates[record.Item]
        if template then
            visual=template:Clone()
            for _,desc in ipairs(visual:GetDescendants()) do
                if desc:IsA("LuaSourceContainer") or desc:IsA("ProximityPrompt") or desc:IsA("ClickDetector") then desc:Destroy() end
            end
            for _,part in ipairs(boxParts(visual)) do
                part.Anchored=true part.CanCollide=false part.CanTouch=false part.CanQuery=false
            end
            visual:PivotTo(pivot)
        else
            visual=Instance.new("Part")
            visual.Size=Vector3.new(d.X,d.H,d.Z)
            visual.CFrame=cf visual.Color=Color3.fromRGB(table.unpack(d.Color))
            visual.Anchored=true visual.CanCollide=false visual.CanTouch=false visual.CanQuery=false
        end
        visual.Name="Decor_"..id
        visual:SetAttribute("ItemId",record.Item)
        proxy=Instance.new("Part") proxy.Name=id proxy.Size=Vector3.new(d.X,d.H,d.Z)
        proxy.CFrame=cf proxy.Anchored=true proxy.Transparency=1 proxy.CanCollide=false proxy.CanTouch=false proxy.CanQuery=true
        visual.Parent=room.DecorRuntime proxy.Parent=room.Proxies
    end)
    if not ok then
        if visual then visual:Destroy() end if proxy then proxy:Destroy() end
        U.warn("Could not render furniture: "..tostring(err))
        return nil
    end
    return {Visual=visual,Proxy=proxy}
end
function Furniture:erase(room,id)
    local old=room.DecorLive[id]
    if old then old.Visual:Destroy() old.Proxy:Destroy() room.DecorLive[id]=nil end
end
function Furniture:load(room,p)
    self:release(room)
    self:createRuntime(room)
    local data=self.ctx.profiles:get(p)
    if not data then return end
    local ids={}
    for id in pairs(data.Furnishings) do table.insert(ids,id) end table.sort(ids)
    local missing=0
    for _,id in ipairs(ids) do
        local record=data.Furnishings[id]
        local pivot,cf=self:geometry(room,record)
        if pivot then room.DecorLive[id]=self:build(room,id,record,pivot,cf) end
        if not room.DecorLive[id] then missing+=1 end
    end
    if missing>0 then self.ctx:notice(p,tostring(missing).." decorations are safely stored because they do not fit this room.") end
end
function Furniture:show(p,room)
    local data=self.ctx.profiles:get(p)
    if not data then return end
    local surfaces,placed={},{}
    for id,s in pairs(room.Surfaces) do
        if s.Part:IsDescendantOf(workspace) then
            table.insert(surfaces,{Id=id,Kind=s.Kind,CFrame=s.Part.CFrame,Size=s.Part.Size})
        end
    end
    table.sort(surfaces,function(a,b) return a.Id<b.Id end)
    for id,r in pairs(data.Furnishings) do
        table.insert(placed,{Id=id,Item=r.Item,Surface=r.Surface,X=r.X,Z=r.Z,Rotation=r.Rotation,Rendered=room.DecorLive[id]~=nil})
    end
    table.sort(placed,function(a,b) return a.Id<b.Id end)
    self.ctx:send(p,"Panel",{Kind="Decor",Room=room.Id,Surfaces=surfaces,Placed=placed})
end
function Furniture:open(p)
    local room=self.ctx.hotel:control(p)
    if not room or not room.DecorRuntime then self.ctx:notice(p,"Use your room control first.") return end
    self.sessions[p]={Room=room,Expires=os.clock()+self.ctx.config.Decor.EditSeconds}
    self:show(p,room)
end
function Furniture:session(p)
    local s=self.sessions[p]
    local root=U.root(p)
    if s and s.Expires>=os.clock() and s.Room.Owner==p and s.Room.DecorRuntime and root
        and U.inside(s.Room.Bounds,root.Position) and self.ctx.profiles:get(p) then return s.Room end
    self.ctx:notice(p,"Return to your room control to edit decorations.")
    return nil
end
function Furniture:place(p,request)
    local ctx,c=self.ctx,self.ctx.config
    local room=self:session(p)
    local data=ctx.profiles:get(p)
    if not room or not data or type(request)~="table" or not U.str(request.Item) or not U.str(request.Surface) then
        ctx:send(p,"DecorResult",false) return
    end
    local item=c.Items[request.Item]
    if not item or not item.Decor then ctx:send(p,"DecorResult",false) return end
    local id=request.Move
    if id~=nil then
        if not U.str(id) or not data.Furnishings[id] or data.Furnishings[id].Item~=request.Item then ctx:send(p,"DecorResult",false) return end
    else
        local n=0 for _ in pairs(data.Furnishings) do n+=1 end
        if n>=c.Decor.MaxPlaced or (data.Inventory[request.Item] or 0)<1 then
            ctx:notice(p,"No inventory stock or decoration capacity.") ctx:send(p,"DecorResult",false) return
        end
        id=HttpService:GenerateGUID(false)
    end
    local record={Item=request.Item,Surface=request.Surface,X=request.X,Z=request.Z,Rotation=request.Rotation}
    local pivot,cf,reason=self:geometry(room,record,request.Move)
    if not pivot then ctx:notice(p,reason) ctx:send(p,"DecorResult",false) return end
    local live=self:build(room,id,record,pivot,cf)
    if not live then ctx:notice(p,"Could not create that decoration.") ctx:send(p,"DecorResult",false) return end
    if request.Move then self:erase(room,id) else
        data.Inventory[record.Item]-=1
        if data.Inventory[record.Item]==0 then data.Inventory[record.Item]=nil end
        A.add(data,"Decoration",1)
    end
    data.Furnishings[id]=record room.DecorLive[id]=live
    if ctx.attendance then ctx.attendance:touch(p) end
    ctx:state(p) ctx:send(p,"DecorResult",true) self:show(p,room)
end
function Furniture:store(p,id)
    local room=self:session(p)
    local data=self.ctx.profiles:get(p)
    if not room or not data or not U.str(id) then return end
    local record=data.Furnishings[id]
    if not record then return end
    local count=data.Inventory[record.Item] or 0
    if count>=self.ctx.config.MaxItemCount then self.ctx:notice(p,"Inventory capacity reached. Free one slot first.") return end
    data.Furnishings[id]=nil data.Inventory[record.Item]=count+1
    self:erase(room,id)
    self.ctx:state(p) self:show(p,room)
end
function Furniture:remove(p) self.sessions[p]=nil end
return Furniture
