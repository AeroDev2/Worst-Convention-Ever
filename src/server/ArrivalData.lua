-- Persistent first-visit tutorial, attendance and spill rules | v0.10.0
local U=require(script.Parent.Util)
local D={}
D.EventKinds={"Outfit","Chase","Spill"}
D.Goals={Hotel=true,Business=true,Job=true,Explore=true}
local MAX_SECONDS=4000000000
local function number(v,lo,hi,fallback)
    return U.integer(v,lo,hi) and v or fallback
end
function D.day(t) return math.floor(t/86400) end
function D.week(t) return math.floor((D.day(t)+3)/7) end -- UTC Monday
function D.clean(data,old)
    old=type(old)=="table" and old or {}
    local g=type(old.Guide)=="table" and old.Guide or {}
    local seen={}
    for _,kind in ipairs(D.EventKinds) do
        if type(g.Seen)=="table" and g.Seen[kind]==true then seen[kind]=true end
    end
    data.Guide={Step=number(g.Step,0,6,0),Paused=g.Paused==true,
        Goal=D.Goals[g.Goal] and g.Goal or nil,Seen=seen,
        SampleSold=g.SampleSold==true}
    -- A previously claimed sample may never re-enter the payout stage.
    if data.Guide.SampleSold and data.Guide.Step<4 then data.Guide.Step=4 end
    local a=type(old.Attendance)=="table" and old.Attendance or {}
    local claims={}
    local n=0
    if type(a.Claims)=="table" then
        for id,yes in pairs(a.Claims) do
            if n<128 and U.str(id) and yes==true then claims[id]=true n+=1 end
        end
    end
    data.Attendance={Total=number(a.Total,0,MAX_SECONDS,0),Week=number(a.Week,0,100000,-1),
        WeekSeconds=number(a.WeekSeconds,0,7*86400,0),Day=number(a.Day,0,1000000,-1),
        DaySeconds=number(a.DaySeconds,0,86400,0),LastQualified=number(a.LastQualified,0,1000000,-1),
        Days=number(a.Days,0,100000,0),Claims=claims}
    data.LastSpillAt=number(old.LastSpillAt,0,MAX_SECONDS,0)
end
function D.start(d)
    local g=d.Guide
    if g.Step==6 then return false end
    if g.Step==0 then g.Step=1 end
    g.Paused=false
    return true
end
function D.advance(d,step)
    local g=d.Guide
    if g.Paused or g.Step~=step or step<1 or step>4 then return false end
    g.Step+=1
    return true
end
function D.observe(d,kind)
    local g=d.Guide
    local found=false
    for _,k in ipairs(D.EventKinds) do if k==kind then found=true end end
    if not found then return false end
    local fresh=not g.Seen[kind]
    g.Seen[kind]=true
    return fresh
end
function D.canSample(d,c)
    local g=d.Guide
    local pay=c.Welcome.SamplePay
    return not g.Paused and g.Step==3 and not g.SampleSold and U.integer(pay,1,1000) and d.Money+pay<=c.MaxMoney
end
function D.sample(d,c)
    if not D.canSample(d,c) then return false end
    local g=d.Guide
    g.SampleSold=true g.Step=4 d.Money+=c.Welcome.SamplePay
    return true
end
function D.choose(d,goal)
    local g=d.Guide
    if g.Paused or g.Step~=5 or not D.Goals[goal] then return false end
    g.Goal=goal g.Step=6
    return true
end
function D.active(d,now,seconds,qualify)
    local a=d.Attendance
    if not U.integer(seconds,1,15) then return false end
    local day,week=D.day(now),D.week(now)
    -- Never grant an earlier day after clock rollback; no calendar reset penalty.
    if a.Day>day or a.Week>week then return false end
    if a.Day~=day then a.Day=day a.DaySeconds=0 end
    if a.Week~=week then a.Week=week a.WeekSeconds=0 end
    a.Total=math.min(MAX_SECONDS,a.Total+seconds)
    a.DaySeconds=math.min(86400,a.DaySeconds+seconds)
    a.WeekSeconds=math.min(7*86400,a.WeekSeconds+seconds)
    if a.DaySeconds>=qualify and a.LastQualified<day then
        a.LastQualified=day a.Days=math.min(100000,a.Days+1)
        return true
    end
    return false
end
function D.grant(d,c)
    local granted={}
    local claims=0 for _ in pairs(d.Attendance.Claims) do claims+=1 end
    for _,reward in ipairs(c.Attendance.Rewards) do
        local a=d.Attendance
        if claims<128 and U.str(reward.Key) and U.integer(reward.Day,1,100000) and a.Days>=reward.Day and not a.Claims[reward.Key] then
            local cash=reward.Cash
            local item=reward.Item and c.Items[reward.Item]
            local count=reward.Count or 1
            -- Neither badges nor launch gifts are minted by attendance.
            if U.integer(cash,1,c.MaxMoney) and not reward.Item and d.Money+cash<=c.MaxMoney then
                d.Money+=cash a.Claims[reward.Key]=true claims+=1
                table.insert(granted,"+$"..cash)
            elseif not cash and item and not item.EarlyReward and not item.AvatarReplica and U.integer(count,1,c.MaxItemCount)
                and (d.Inventory[reward.Item] or 0)+count<=c.MaxItemCount then
                d.Inventory[reward.Item]=(d.Inventory[reward.Item] or 0)+count a.Claims[reward.Key]=true claims+=1
                table.insert(granted,item.Name)
            end
        end
    end
    return granted
end
function D.spill(d,c,id,now)
    local item=c.Items[id]
    if not item or item.EarlyReward or item.AttendanceReward or item.AvatarReplica or item.Permit or not U.integer(now,0,MAX_SECONDS)
        or now-(d.LastSpillAt or 0)<c.MiniEvents.SpillClaimCooldown
        or (d.Inventory[id] or 0)>=c.MaxItemCount then return false end
    local allowed=false
    for _,key in ipairs(c.MiniEvents.SpillItems) do if key==id then allowed=true break end end
    if not allowed then return false end
    d.LastSpillAt=now
    d.Inventory[id]=(d.Inventory[id] or 0)+1
    return true
end
function D.interval(c,players)
    if players<=c.FewPlayers then return c.SoloMinDelay,c.SoloMaxDelay end
    return c.BusyMinDelay,c.BusyMaxDelay
end
return D
