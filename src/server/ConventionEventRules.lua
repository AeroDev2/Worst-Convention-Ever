-- Pure server timing, scoring and team rules. Convention hours are unwrapped.
local R={}
function R.upcoming(schedule,hour,n)
    local rows={}
    local day=math.floor(hour/24)
    for d=day,day+2 do
        for _,event in ipairs(schedule) do
            local at=d*24+event.Hour
            if at>=hour then rows[#rows+1]={Id=event.Id,Hour=event.Hour,At=at,Key=tostring(d)..":"..event.Id..":"..event.Hour} end
        end
    end
    table.sort(rows,function(a,b) return a.At<b.At end)
    while #rows>n do table.remove(rows) end
    return rows
end
local names={DanceBattle="Dance battle",MedievalBattle="Medieval Battle Reenactment"}
R.Names=names
function R.calendar(cfg,hour,automatic)
    local rows=R.upcoming(cfg.Schedule,hour,4)
    for _,row in ipairs(rows) do
        row.Name=names[row.Id] or row.Id
        row.Location="Main area"
        row.DayOffset=math.floor(row.At/24)-math.floor(hour/24)
    end
    return {Hour=hour%24,Rows=rows,Enabled=cfg.Enabled,Automatic=automatic==true}
end
function R.siteLimits(cfg)
    return math.clamp(math.floor(tonumber(cfg.MaxParticipants) or 4),2,6),
        math.clamp(math.floor(tonumber(cfg.MaxSiteSamples) or 144),36,192)
end
function R.score(row,actual,correct,elapsed)
    if row.Answered or not row.Armed then return false end
    row.Answered=true
    local hit=actual==correct
    row.Score=(row.Score or 0)+(hit and 2 or -1)
    if hit then row.Correct=(row.Correct or 0)+1 row.Speed=(row.Speed or 0)+elapsed end
    return true
end
function R.winner(rows,valid)
    local best
    for _,r in ipairs(rows) do
        if valid(r) and (r.Correct or 0)>0 and (not best or r.Score>best.Score
            or r.Score==best.Score and (r.Correct>best.Correct
            or r.Correct==best.Correct and (r.Speed<best.Speed or r.Speed==best.Speed and r.Index<best.Index))) then best=r end
    end
    return best
end
function R.team(index) return index%2==1 and 1 or 2 end
function R.battleResult(rows,valid)
    local a,b=0,0
    for _,r in ipairs(rows) do
        if valid(r) then if r.Team==1 then a+=1 else b+=1 end end
    end
    if a>0 and b==0 then return 1,a,b end
    if b>0 and a==0 then return 2,a,b end
    if a==0 and b==0 then return 0,a,b end
    return nil,a,b
end
-- nil means ordinary convention combat; false means blocked by event scope.
function R.contact(a,b,phase)
    if not a and not b then return nil end
    return a~=nil and b~=nil and not a.Out and not b.Out and a~=b
        and phase=="Battle" and a.Team~=b.Team
end
return R
