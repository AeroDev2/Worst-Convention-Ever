-- Active playtime, non-resetting attendance milestones and physical boards | v0.10.0
local Players=game:GetService("Players")
local RunService=game:GetService("RunService")
local DSS=game:GetService("DataStoreService")
local U=require(script.Parent.Util)
local D=require(script.Parent.ArrivalData)
local artOK,BoardArt=pcall(function() return require(script.Parent.TimeBoardArt) end)
if not artOK then BoardArt=nil end
local B={}
B.__index=B
local function formatTime(seconds)
    return string.format("%dh %02dm %02ds",math.floor(seconds/3600),math.floor(seconds/60)%60,seconds%60)
end
local function rankRows(list,limit)
    table.sort(list,function(a,b)
        if a.Seconds==b.Seconds then return a.Id<b.Id end
        return a.Seconds>b.Seconds
    end)
    local rows={}
    for i,entry in ipairs(list) do if i>limit then break end rows[i]=entry end
    return rows
end
local function textRows(list)
    local rows={}
    for i,entry in ipairs(list) do rows[i]=string.format("%02d. %s   %s",i,entry.Name,formatTime(entry.Seconds)) end
    return #rows>0 and table.concat(rows,"\n") or "No attendees yet."
end
local function mergeRows(a,b,limit)
    local byId={}
    for _,list in ipairs({a,b}) do
        for _,entry in ipairs(list) do
            local old=byId[entry.Id]
            if not old or entry.Seconds>=old.Seconds then byId[entry.Id]=entry end
        end
    end
    local rows={}
    for _,entry in pairs(byId) do table.insert(rows,entry) end
    return rankRows(rows,limit)
end
function B.new(ctx)
    local self=setmetatable({ctx=ctx,cfg=ctx.config.Attendance,live={},boards={},queue={},nameCache={},published={},
        cache={},cloud=ctx.profiles.persistent and not RunService:IsStudio()},B)
    if self.cloud then
        self.lifetime=DSS:GetOrderedDataStore(self.cfg.LifetimeStore)
    end
    ctx.profiles.onSaved=function(p,data) self:enqueue(p.UserId,data) end
    for _,part in ipairs(U.children(ctx.map.TimeBoards)) do
        if part:IsA("Model") and BoardArt then
            local ok,board=pcall(BoardArt.bind,part)
            if ok and board then
                table.insert(self.boards,board)
                print("[WCE Time Board] READY "..part:GetFullName().." | "..board.Kind.." | "..(self.cloud and "persistent + live" or "live session"))
            elseif not ok then U.warn("Time board art recovered: "..tostring(board))
            elseif part:GetAttribute("WCE_TimeBoardAssetId")==BoardArt.AssetId then
                U.warn("Registered leaderboard has no usable display surface: "..part:GetFullName())
            else U.warn("Unregistered leaderboard model in TimeBoards: "..part:GetFullName().."; select it in Edit mode and run WorldSetup.useSelectedLeaderboard() if it is asset 5352156968.") end
        elseif part:IsA("BasePart") then
            local kind=part:GetAttribute("BoardType") or "Local"
            if kind=="Local" or kind=="Global" or kind=="Weekly" then
                local prior=part:FindFirstChild("WCE_AttendanceBoard")
                if prior then prior:Destroy() end
                local gui=Instance.new("SurfaceGui")
                gui.Name="WCE_AttendanceBoard" gui.Face=Enum.NormalId.Front gui.SizingMode=Enum.SurfaceGuiSizingMode.PixelsPerStud
                gui.PixelsPerStud=48 gui.LightInfluence=0 gui.MaxDistance=110 gui.Parent=part
                local frame=Instance.new("Frame") frame.Size=UDim2.fromScale(1,1)
                frame.BackgroundColor3=Color3.fromRGB(28,25,36) frame.BorderSizePixel=0 frame.Parent=gui
                local title=Instance.new("TextLabel") title.Size=UDim2.new(1,-16,0.17,0) title.Position=UDim2.fromOffset(8,4)
                title.BackgroundTransparency=1 title.TextColor3=Color3.fromRGB(255,196,76)
                title.TextScaled=true title.Font=Enum.Font.GothamBold title.Text=kind=="Local" and "ATTENDEES HERE" or (kind=="Global" and "ALL-TIME ATTENDANCE" or "THIS WEEK • UTC")
                title.Parent=frame
                local label=Instance.new("TextLabel") label.Size=UDim2.new(1,-16,0.81,-8) label.Position=UDim2.new(0,8,0.18,0)
                label.BackgroundTransparency=1 label.TextColor3=Color3.fromRGB(230,230,255)
                label.TextScaled=true label.TextWrapped=false label.TextXAlignment=Enum.TextXAlignment.Left
                label.TextYAlignment=Enum.TextYAlignment.Top label.Font=Enum.Font.GothamMedium
                label.Text="Waiting for attendees…" label.Parent=frame
                local constraint=Instance.new("UITextSizeConstraint") constraint.MaxTextSize=32 constraint.MinTextSize=8 constraint.Parent=label
                table.insert(self.boards,{Kind=kind,Part=part,Label=label})
            else U.warn("TimeBoards BoardType must be Local, Global or Weekly: "..part.Name) end
        end
    end
    print("[WCE Time Board] Active boards: "..#self.boards)
    if #self.boards==0 then U.warn("No working time board. Run WorldSetup.leaderboard() in Studio Edit mode; if unavailable, insert the exact asset and register it.") end
    task.spawn(function()
        while not ctx.profiles.closing do
            task.wait(self.cfg.SampleSeconds)
            local now=os.clock()
            for p,r in pairs(self.live) do self:sample(p,r,now,os.time()) end
            self:renderBoards()
        end
    end)
    task.spawn(function()
        while not ctx.profiles.closing do
            task.wait(self.cfg.WriteInterval)
            self:writeNext()
        end
    end)
    task.spawn(function()
        while not ctx.profiles.closing do
            local ok,err=pcall(function() self:readBoards() end)
            if not ok then U.warn("Playtime board refresh failed: "..tostring(err)) end
            task.wait(self.cfg.BoardRefresh)
        end
    end)
    return self
end
function B:join(p)
    local data=self.ctx.profiles:get(p)
    if not data or self.live[p] then return end
    local folder=p:FindFirstChild("leaderstats")
    if not folder then folder=Instance.new("Folder") folder.Name="leaderstats" folder.Parent=p end
    if not folder:IsA("Folder") then U.warn("leaderstats is not a Folder for "..p.Name) return end
    local stat=folder:FindFirstChild("Minutes played")
    if not stat then stat=Instance.new("IntValue") stat.Name="Minutes played" stat.Parent=folder end
    if not stat:IsA("IntValue") then U.warn("Minutes played stat must be IntValue") stat=nil end
    local root=U.root(p)
    local now=os.clock()
    self.live[p]={Last=now,LastActive=now,Position=root and root.Position or nil,Character=p.Character,Stat=stat,Active=false,Total=data.Attendance.Total}
    if stat then stat.Value=math.floor(data.Attendance.Total/60) end
    self:send(p)
    -- This snapshot was loaded from persistent storage; safe to republish.
    self:enqueue(p.UserId,data)
    self:renderBoards()
end
function B:touch(p)
    local r=self.live[p]
    if r and U.root(p) then r.LastActive=os.clock() end
end
function B:send(p)
    local d=self.ctx.profiles:get(p)
    if not d then return end
    local a=d.Attendance
    local now=os.time()
    local daily=a.Day==D.day(now) and a.DaySeconds or 0
    local week=a.Week==D.week(os.time()) and a.WeekSeconds or 0
    local title=a.Days>=100 and "Practically a Resident" or a.Days>=30 and "Convention Regular"
        or a.Days>=7 and "Questionable Dedication" or a.Days>=2 and "Returning Customer" or "Attendee"
    self.ctx:send(p,"Attendance",{Total=a.Total,Week=week,Days=a.Days,Title=title,Daily=math.min(daily,self.cfg.QualifySeconds),
        Qualify=self.cfg.QualifySeconds,Qualified=a.LastQualified==D.day(now),Return=D.returnStatus(d,self.ctx.config,now),
        Active=self.live[p] and self.live[p].Active or false})
end
function B:sample(p,r,now,wall)
    if p.Parent~=Players then return end
    local d=self.ctx.profiles:get(p)
    local root=U.root(p)
    local elapsed=math.clamp(math.floor(now-r.Last),0,self.cfg.SampleSeconds)
    r.Last=now
    if p.Character~=r.Character then
        r.Character=p.Character r.Position=nil
        -- Respawning alone does not reset AFK grace.
    end
    if root then
        if r.Position then
            local distance=(root.Position-r.Position).Magnitude
            if distance>=1.5 and distance<=80 then r.LastActive=now end
        end
        r.Position=root.Position
    else r.Position=nil end
    r.Active=d~=nil and root~=nil and now-r.LastActive<=self.cfg.IdleGrace
    if d then
        if r.Active and elapsed>0 then
            local newDay=D.active(d,wall,elapsed,self.cfg.QualifySeconds)
            if newDay then self.ctx:notice(p,"Attendance recorded! "..d.Attendance.Days.." qualifying days.") end
        end
        if self.ctx.invites then
            -- Already server-validated active seconds. Referral storage runs
            -- asynchronously and never blocks attendance or account loading.
            local ok,err=pcall(self.ctx.invites.sample,self.ctx.invites,p,r.Active and elapsed or 0)
            if not ok then self.ctx.invites:warnOnce(err) end
        end
        local fresh,paid=D.returnReward(d,self.ctx.config,wall)
        if fresh or paid>0 then
            self.ctx:state(p)
            if fresh then
                self.ctx:notice(p,"Return streak: "..d.Attendance.ReturnStreak.." visits!"..(paid>0 and "  +$"..paid or ""))
            elseif paid>0 then self.ctx:notice(p,"Return reward: +$"..paid) end
        end
        -- Deferred rewards retry even at a later visit; same snapshot as claims.
        local gifts=D.grant(d,self.ctx.config)
        if #gifts>0 then self.ctx:state(p) self.ctx:notice(p,"Convention loyalty reward: "..table.concat(gifts,", ")) end
        r.Total=d.Attendance.Total
        if r.Stat and r.Stat.Parent then r.Stat.Value=math.floor(d.Attendance.Total/60) end
        self:send(p)
    end
end
function B:remove(p)
    local r=self.live[p]
    if r then self:sample(p,r,os.clock(),os.time()) end
    self.live[p]=nil
    self:renderBoards()
end
function B:enqueue(id,data)
    if not self.cloud or not U.integer(id,1,9007199254740991) or not data.Attendance then return end
    local a=data.Attendance
    if a.Total==0 and a.WeekSeconds==0 then return end
    local key=tostring(id)
    local pending=self.queue[key]
    local published=self.published[key]
    if not pending and published and published.Total>=a.Total
        and (published.Week>a.Week or (published.Week==a.Week and published.Weekly>=a.WeekSeconds)) then return end
    if not pending then
        local count=0 for _ in pairs(self.queue) do count+=1 end
        if count>=self.cfg.MaxQueue then return end -- best effort replica; profile remains authoritative
        pending={Total=0,Weekly=0,Week=-1,NextAt=0,Retries=0,WrittenTotal=published and published.Total or -1,WrittenWeekly=published and published.Weekly or -1,WrittenWeek=published and published.Week or -1}
        self.queue[key]=pending
    end
    pending.Total=math.max(pending.Total,a.Total)
    if a.Week>pending.Week then pending.Week=a.Week pending.Weekly=a.WeekSeconds
    elseif a.Week==pending.Week then pending.Weekly=math.max(pending.Weekly,a.WeekSeconds) end
end
function B:writeNext()
    if not self.cloud then return end
    local t=os.clock()
    -- Budget checks are advisory; UpdateAsync is still protected and retried.
    local budgetOK,budget=pcall(function() return DSS:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.SetIncrementSortedAsync) end)
    if budgetOK and budget<2 then return end
    for key,p in pairs(self.queue) do
        if p.NextAt<=t then
            local total,w,weekly=p.Total,p.Week,p.Weekly
            local ok=pcall(function()
                if p.WrittenTotal<total and total>0 then
                    self.lifetime:UpdateAsync(key,function(old) return math.max(type(old)=="number" and old or 0,total) end)
                    p.WrittenTotal=total
                end
                if w>=0 and weekly>0 and (p.WrittenWeek~=w or p.WrittenWeekly<weekly) then
                    local store=DSS:GetOrderedDataStore(self.cfg.WeeklyStore,"week_"..w)
                    store:UpdateAsync(key,function(old) return math.max(type(old)=="number" and old or 0,weekly) end)
                    p.WrittenWeek=w p.WrittenWeekly=weekly
                end
            end)
            if ok then
                local cacheCount=0 for _ in pairs(self.published) do cacheCount+=1 end
                if cacheCount>=self.cfg.MaxQueue*2 and not self.published[key] then self.published={} end
                self.published[key]={Total=p.WrittenTotal,Week=p.WrittenWeek,Weekly=p.WrittenWeekly}
                if p.Total==total and p.Week==w and p.Weekly==weekly then self.queue[key]=nil end
                p.Retries=0 p.NextAt=t
            else
                p.Retries+=1 p.NextAt=t+math.min(120,2^math.min(p.Retries,7))
                if p.Retries==1 then U.warn("Playtime board write will retry.") end
            end
            return
        end
    end
end
function B:name(id)
    local current=Players:GetPlayerByUserId(id)
    if current then return current.Name end
    local cached=self.nameCache[id]
    if cached then return cached end
    local name="User "..id
    local ok,result=pcall(function() return Players:GetNameFromUserIdAsync(id) end)
    if ok and type(result)=="string" then name=result end
    local n=0 for _ in pairs(self.nameCache) do n+=1 end
    if n>=200 then self.nameCache={} end
    self.nameCache[id]=name
    return name
end
function B:read(store)
    local budgetOK,budget=pcall(function() return DSS:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.GetSortedAsync) end)
    if budgetOK and budget<1 then return nil end
    local ok,result=pcall(function()
        return store:GetSortedAsync(false,self.cfg.PageSize,1):GetCurrentPage()
    end)
    if not ok or type(result)~="table" then return nil end
    local list={}
    for _,row in ipairs(result) do
        local id=tonumber(row.key)
        if U.integer(id,1,9007199254740991) and U.integer(row.value,1,4000000000) then
            table.insert(list,{Id=id,Name=self:name(id),Seconds=row.value})
        end
    end
    return rankRows(list,self.cfg.PageSize)
end
function B:readBoards()
    if not self.cloud then return end
    local needsGlobal,needsWeekly=false,false
    for _,board in ipairs(self.boards) do
        if board.Kind=="Global" then needsGlobal=true elseif board.Kind=="Weekly" then needsWeekly=true end
    end
    if needsGlobal then
        local rows=self:read(self.lifetime)
        if rows then self.cache.Global=rows self.cache.GlobalAt=os.time() end
    end
    if needsWeekly then
        local week=D.week(os.time())
        if self.cache.Week~=week then self.cache.Weekly=nil self.cache.Week=week end
        local store=DSS:GetOrderedDataStore(self.cfg.WeeklyStore,"week_"..week)
        local rows=self:read(store)
        if rows then self.cache.Weekly=rows self.cache.WeeklyAt=os.time() end
    end
end
function B:renderBoards()
    local list,weekList={},{}
    local week=D.week(os.time())
    for p,r in pairs(self.live) do
        local d=self.ctx.profiles:get(p)
        table.insert(list,{Id=p.UserId,Name=p.Name,Seconds=d and d.Attendance.Total or r.Total or 0})
        table.insert(weekList,{Id=p.UserId,Name=p.Name,Seconds=d and d.Attendance.Week==week and d.Attendance.WeekSeconds or 0})
    end
    local current=rankRows(list,self.cfg.PageSize)
    local currentWeek=rankRows(weekList,self.cfg.PageSize)
    -- A solo newcomer appears immediately, with their real live playtime.
    -- Merge saved historical ranks without overwriting the authoritative store.
    local global=mergeRows(self.cache.Global or {},current,self.cfg.PageSize)
    local weekly=mergeRows(self.cache.Week==week and self.cache.Weekly or {},currentWeek,self.cfg.PageSize)
    for _,board in ipairs(self.boards) do
        if board.Part.Parent then
            local rows=board.Kind=="Global" and global or board.Kind=="Weekly" and weekly or current
            if board.Rows and BoardArt then
                local ok,err=pcall(BoardArt.render,board,rows,formatTime)
                if not ok and not board.RenderWarned then board.RenderWarned=true U.warn("Time board render recovered: "..tostring(err)) end
            elseif board.Label and board.Label.Parent then
                local text=textRows(rows)
                if text~=board.Label.Text then board.Label.Text=text end
            end
        end
    end
end
return B
