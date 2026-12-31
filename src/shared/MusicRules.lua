-- v1.1.20 | Pure room/occlusion mix. Decibel bands are independent:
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
-- Normalize Roblox audio IDs without guessing at any external asset.
function R.assetId(id)
    if type(id)=="number" and id>=1 and id<1e16 and id%1==0 then return "rbxassetid://"..string.format("%.0f",id) end
    if type(id)=="string" then
        if id:match("^[1-9]%d*$") then return "rbxassetid://"..id end
        if id:match("^rbxassetid://[1-9]%d*$") then return id end
    end
end
function R.validDuration(seconds)
    return type(seconds)=="number" and seconds>=1 and seconds<=3600
end
-- Each cycle visits every eligible audio ID once. New tracks become eligible
-- immediately; removed/disabled tracks cannot block advancing the cycle.
function R.nextTrack(tracks,played,lastId,pick)
    local available,seen={},{}
    for _,track in ipairs(tracks) do
        if not seen[track.Id] and R.assetId(track.Id) and R.validDuration(track.Duration) then
            seen[track.Id]=true
            available[#available+1]=track
        end
    end
    for id in pairs(played) do if not seen[id] then played[id]=nil end end
    if #available==0 then return end
    local choices={}
    for _,track in ipairs(available) do
        if not played[track.Id] then choices[#choices+1]=track end
    end
    if #choices==0 then
        for id in pairs(played) do played[id]=nil end
        choices=available
    end
    if #choices>1 and lastId then
        local filtered={}
        for _,track in ipairs(choices) do
            if track.Id~=lastId then filtered[#filtered+1]=track end
        end
        choices=filtered
    end
    local chosen=choices[pick(#choices)]
    played[chosen.Id]=true
    return chosen
end
-- Rotate through physical emitters; no dependence on which room is occupied.
function R.nextSpeaker(speakers,lastId)
    local smallest,nextId
    for _,id in ipairs(speakers) do
        if not smallest or id<smallest then smallest=id end
        if id>(lastId or 0) and (not nextId or id<nextId) then nextId=id end
    end
    return nextId or smallest
end
function R.activeAt(state,now)
    return state and now>=state.StartAt and now<state.EndAt
end
return R
