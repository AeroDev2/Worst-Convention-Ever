-- v1.1.31 | Geometry-only first floor selection and map projection.
local R={}
local function panel(name)
    local key=name:lower():gsub("[^%w]","")
    return tonumber(key:match("^panelroom(%d+)$")),key=="panelrooms"
end
function R.panelNumber(name) return panel(name) end
function R.name(name)
    local clean=name:gsub("_"," "):gsub("(%l)(%u)","%1 %2"):gsub("(%a)(%d)","%1 %2")
    return clean
end
function R.build(entries,explicitFloor)
    local floor=type(explicitFloor)=="number" and explicitFloor or nil
    if not floor then
        for _,n in ipairs({1,2}) do
            for _,r in ipairs(entries) do
                local p=panel(r.Name)
                if p==n and (r.Floor==nil or r.Floor==1) then floor=math.min(floor or r.Y,r.Y) end
            end
            if floor then break end
        end
    end
    if not floor then
        for _,r in ipairs(entries) do
            local n=panel(r.Name)
            if r.Floor==1 or (r.Floor==nil and (not n or n<=2)) then floor=math.min(floor or r.Y,r.Y) end
        end
    end
    if not floor then return {Rooms={}} end
    local rooms,seen={},{}
    local specific=false
    for _,r in ipairs(entries) do
        local n=panel(r.Name)
        if n and n<=2 and (r.Floor==1 or (r.Floor==nil and math.abs(r.Y-floor)<=5)) then specific=true end
    end
    local minX,minZ,maxX,maxZ=math.huge,math.huge,-math.huge,-math.huge
    for _,r in ipairs(entries) do
        local n,all=panel(r.Name)
        -- Panel 3/4 are deliberately not drawn as separate floors.
        if not (n and n>2) and not (all and specific) and (r.Floor==1 or (r.Floor==nil and math.abs(r.Y-floor)<=5)) then
            local group=(n or all) and "Panel rooms (1–4)" or R.name(r.Name)
            local key=string.format("%.1f:%.1f:%.1f:%.1f:%.1f",r.X,r.Z,r.W,r.D,r.Angle)
            if not seen[key] and #rooms<180 then
                seen[key]=true
                local a=math.rad(r.Angle)
                local dx=(math.abs(math.cos(a))*r.W+math.abs(math.sin(a))*r.D)/2
                local dz=(math.abs(math.sin(a))*r.W+math.abs(math.cos(a))*r.D)/2
                minX=math.min(minX,r.X-dx) maxX=math.max(maxX,r.X+dx)
                minZ=math.min(minZ,r.Z-dz) maxZ=math.max(maxZ,r.Z+dz)
                rooms[#rooms+1]={X=r.X,Z=r.Z,W=r.W,D=r.D,A=r.Angle,Label=group,Panel=(n or all) and true or nil}
            end
        end
    end
    if #rooms==0 then return {Rooms={},FloorY=floor} end
    return {Rooms=rooms,FloorY=floor,MinX=minX-4,MinZ=minZ-4,MaxX=maxX+4,MaxZ=maxZ+4}
end
function R.project(map,x,z)
    return (x-map.MinX)/(map.MaxX-map.MinX),(z-map.MinZ)/(map.MaxZ-map.MinZ)
end
function R.onFloor(map,y)
    return map.FloorY and y>=map.FloorY-3 and y<map.FloorY+13
end
return R
