-- v1.1.28 | Dedicated attendance calendar: render ONLY server snapshots.
-- The authored ScreenGui is a template. The live calendar uses WCE's shared
-- menu / close button / cursor management, not a second competing modal.
local StarterGui=game:GetService("StarterGui")
local shared=game:GetService("ReplicatedStorage"):WaitForChild("WCE")
local Theme=require(shared:WaitForChild("UITheme"))
local R={}
local function time(seconds)
    seconds=math.max(0,seconds or 0)
    return string.format("%dh %02dm",math.floor(seconds/3600),math.floor(seconds/60)%60)
end
local function valid(root)
    if not root then return false end
    for _,name in ipairs({"Streak","Record","Progress","Grace","Date","Activity","Payout"}) do
        if not root:FindFirstChild(name) then return false end
    end
    local track=root:FindFirstChild("ProgressTrack")
    local row=root:FindFirstChild("Rewards")
    if not track or not track:FindFirstChild("Fill") or not row or not row:IsA("ScrollingFrame") then return false end
    for i=1,7 do
        local tile=row:FindFirstChild("Day"..i)
        if not tile then return false end
        for _,name in ipairs({"Day","Amount","Status","Outline"}) do
            if not tile:FindFirstChild(name) then return false end
        end
    end
    return true
end
local function resize(scroller)
    if not scroller.Parent then return false end
    local tiles={}
    for i=1,7 do
        local tile=scroller:FindFirstChild("Day"..i)
        if not tile then return false end
        tiles[i]=tile
    end
    local width=math.max(84,math.floor((scroller.AbsoluteSize.X-6*5-2)/7))
    for _,tile in ipairs(tiles) do tile.Size=UDim2.fromOffset(width,118) end
    scroller.CanvasSize=UDim2.fromOffset(width*7+6*5,124)
    scroller.ScrollingEnabled=width*7+6*5>scroller.AbsoluteSize.X
end
function R.render(content,playerGui,data,config)
    local root=content:FindFirstChild("ReturnCalendar")
    if root and not valid(root) then root:Destroy() root=nil end
    if not root then
        local template
        for _,container in ipairs({playerGui,StarterGui}) do
            local gui=container:FindFirstChild("WCE_ReturnCalendar")
            local candidate=gui and gui:FindFirstChild("ReturnCalendar")
            if valid(candidate) then template=candidate break end
        end
        if not template then return false end
        root=template:Clone()
        root.Visible=true root.Parent=content
        Theme.normalize(root)
        local row=root:FindFirstChild("Rewards")
        assert(row and row:IsA("ScrollingFrame"),"Rewards row missing from authored calendar")
        row.ScrollingDirection=Enum.ScrollingDirection.X
        row:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() resize(row) end)
        resize(row)
    end
    local r=data.Return or {}
    local rewards=r.Rewards or config.Attendance.ReturnCash
    if type(rewards)~="table" or #rewards~=7 then return false end
    local index=math.clamp(r.Index or 1,1,7)
    root.Streak.Text=tostring(r.Streak or 0).." visit streak"
    root.Record.Text="Best: "..tostring(r.Best or 0).."  •  "..tostring(data.Days or 0).." lifetime visits"
    root.Progress.Text=r.Recorded and "Today's reward earned!"
        or ("Today's reward • "..math.floor(data.Daily or 0).." / "..tostring(data.Qualify or 120).." active sec")
    root.Progress.TextColor3=r.Recorded and Theme.Green or Theme.White
    root.ProgressTrack.Fill.Size=UDim2.fromScale(r.Recorded and 1 or math.clamp((data.Daily or 0)/math.max(1,data.Qualify or 120),0,1),1)
    root.ProgressTrack.Fill.BackgroundColor3=r.Recorded and Theme.Green or Theme.Accent
    root.Grace.Text=r.GraceEnding and "Grace day: play today to keep your streak."
        or "Miss one day and keep your streak. Two missed days restart it."
    root.Grace.TextColor3=r.GraceEnding and Theme.Accent or Theme.Muted
    local date=type(r.Day)=="number" and os.date("!%b %d, %Y",r.Day*86400) or ""
    root.Date.Text=date.."  •  UTC"
    root.Activity.Text="Active time  "..time(data.Total).."    This week  "..time(data.Week)
    local pending=r.Pending or 0
    root.Payout.Text=pending>0 and ("$"..pending.." earned; waiting for wallet space.")
        or "Rewards are added automatically after active play."
    local row=root.Rewards
    for i=1,7 do
        local tile=row["Day"..i]
        local completed=i<index or (i==index and r.Recorded)
        local today=i==index
        tile.Day.Text="VISIT "..i
        tile.Amount.Text="$"..tostring(rewards[i])
        tile.Status.Text=today and (completed and "Earned" or "Today") or (completed and "Earned" or "Upcoming")
        tile.Status.TextColor3=completed and Theme.Green or today and Theme.Accent or Theme.Muted
        tile.Outline.Color=today and Theme.Accent or completed and Theme.Green or Theme.Edge
        tile.Outline.Thickness=today and 2 or 1
        tile.BackgroundColor3=today and Color3.fromRGB(57,48,53) or Theme.Surface
        tile.Amount.TextColor3=today and Theme.Accent or Theme.White
    end
    -- Nothing is claimed by clicking a card, and no client date or progress
    -- is sent back. Preserve the current scroll position on periodic updates.
    return true
end
return R
