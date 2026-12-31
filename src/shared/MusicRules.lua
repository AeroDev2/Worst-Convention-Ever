-- v1.1.19 | Pure room/occlusion mix. Decibel bands are independent:
-- bass leaks through walls much more than voices, cymbals or melody.
local R={}
local function clamp(x,a,b) return math.max(a,math.min(b,x)) end
local function smooth(x) x=clamp(x,0,1) return x*x*(3-2*x) end
function R.roomAt(rooms,pos)
    local best,bestPriority,bestSize,bestName
    for _,room in ipairs(rooms) do
        local p=room.Part
        if p.Parent and p:GetAttribute("WCE_MusicRoomDisabled")~=true then
            local q=p.CFrame:PointToObjectSpace(pos)
            local s=p.Size
            if math.abs(q.X)<=s.X*.5 and math.abs(q.Y)<=s.Y*.5 and math.abs(q.Z)<=s.Z*.5 then
                local priority=room.Priority or 0
                local size=s.X*s.Y*s.Z
                local name=room.Key
                if not best or priority>bestPriority or priority==bestPriority and (size<bestSize or size==bestSize and name<bestName) then
                    best,bestPriority,bestSize,bestName=room,priority,size,name
                end
            end
        end
    end
    return best and best.Key
end
function R.mix(c,distance,sameRoom,blocked)
    local maxDistance=c.MaxDistance
    if distance>=maxDistance then return 0,0,0,0 end
    local obstruction=clamp(blocked or 0,0,1)
    -- In unmarked rooms, three blocked rays simulate separation by walls.
    -- Partial obstruction is quieter rather than abruptly treating furniture
    -- as a different room. Explicit acoustic bounds win over that heuristic.
    local leak=not sameRoom and 1 or smooth(obstruction)
    local open=1-smooth((distance-maxDistance*.75)/(maxDistance*.25))
    local leakFalloff=1-smooth(distance/c.LeakDistance)
    local muted=c.AdjacentVolume*leakFalloff
    local gain=open*(1-leak)+muted*leak
    return gain,c.AdjacentLow*leak,c.AdjacentMid*leak,c.AdjacentHigh*leak
end
function R.approach(value,target,dt,seconds)
    return value+(target-value)*(1-math.exp(-math.max(0,dt)/math.max(.02,seconds)))
end
return R
