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
        Days=number(a.Days,0,100000,0),Claims=claims,
        ReturnStreak=number(a.ReturnStreak,0,100000,0),
        ReturnBest=number(a.ReturnBest,0,100000,0),
        ReturnLastDay=number(a.ReturnLastDay,0,1000000,-1),
        ReturnPending=number(a.ReturnPending,0,MAX_SECONDS,0)}
    local i=type(old.InviteRewards)=="table" and old.InviteRewards or {}
    -- Saved together with cash. Credited is the cumulative host-ledger total
    -- already imported; Pending survives a full wallet or server restart.
    data.InviteRewards={Referrer=number(i.Referrer,0,9007199254740991,0),
        Seconds=number(i.Seconds,0,86400,0),GuestSettled=i.GuestSettled==true,
        Credited=number(i.Credited,0,1000000000,0),Pending=number(i.Pending,0,MAX_SECONDS,0),
        Count=number(i.Count,0,1000,0)}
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
-- Repeatable return rewards share the authoritative profile and active-day
-- qualification. Lifetime attendance and one-time milestones remain independent.
function D.returnReward(d,c,now)
    local a=d.Attendance
    local rewards=c.Attendance.ReturnCash
    if type(rewards)~="table" or #rewards==0 then return false,0 end
    local today=D.day(now)
    local last=a.ReturnLastDay or -1
    local fresh=false
    if a.LastQualified==today and last<today then
        local grace=c.Attendance.ReturnGraceDays or 1
        local previous=a.ReturnStreak or 0
        local streak=last>=0 and today-last<=grace+1 and previous+1 or 1
        a.ReturnStreak=math.min(100000,streak)
        a.ReturnBest=math.max(a.ReturnBest or 0,a.ReturnStreak)
        a.ReturnLastDay=today
        local reward=rewards[(a.ReturnStreak-1)%#rewards+1]
        if U.integer(reward,1,c.MaxMoney) then
            a.ReturnPending=math.min(MAX_SECONDS,(a.ReturnPending or 0)+reward)
        end
        fresh=true
    end
    -- The earned visit and pending money are recorded together. A capped
    -- wallet cannot lose the reward; the balance is paid when space opens.
    local amount=math.max(0,math.min(a.ReturnPending or 0,c.MaxMoney-d.Money))
    if amount>0 then
        d.Money+=amount
        a.ReturnPending-=amount
    end
    return fresh,amount
end
function D.returnStatus(d,c,now)
    local a=d.Attendance
    local today=D.day(now)
    local last=a.ReturnLastDay or -1
    local gap=today-last
    local grace=c.Attendance.ReturnGraceDays or 1
    local streak=last>=0 and gap<=grace+1 and (a.ReturnStreak or 0) or 0
    local recorded=last==today and streak>0
    local rewards=c.Attendance.ReturnCash or {}
    local index=#rewards>0 and ((math.max(1,streak+(recorded and 0 or 1))-1)%#rewards+1) or 1
    return {Streak=streak,Best=a.ReturnBest or 0,Recorded=recorded,Index=index,
        GraceEnding=last>=0 and gap==grace+1 and streak>0 and not recorded,
        Pending=a.ReturnPending or 0,Day=today,Rewards=rewards,GraceDays=grace}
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
