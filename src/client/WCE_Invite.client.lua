-- v1.1.29 | Authored top-right envelope, native Roblox experience invite dialog.
-- No reward is issued from a client event (including prompt closure).
local Players=game:GetService("Players")
local Social=game:GetService("SocialService")
local GuiService=game:GetService("GuiService")
local StarterGui=game:GetService("StarterGui")
local RS=game:GetService("ReplicatedStorage")
local RunService=game:GetService("RunService")
local player=Players.LocalPlayer
local parent=player:WaitForChild("PlayerGui")
local settings=require(RS:WaitForChild("WCE"):WaitForChild("Config")).Invites
local gui,button,connection
local busy=false
local serial=0
local function notice(message)
    local ok=pcall(function()
        StarterGui:SetCore("SendNotification",{Title="Invite friends",Text=message,Duration=4})
    end)
    if not ok then warn("[WCE Invite] "..message) end
end
local function finish()
    busy=false
    if button then button.Active=settings.Enabled end
end
local function prompt()
    if busy or not settings.Enabled then return end
    busy=true serial+=1
    local ticket=serial
    if button then button.Active=false end
    task.delay(45,function() if serial==ticket then finish() end end)
    task.spawn(function()
        local ok,allowed=pcall(Social.CanSendGameInviteAsync,Social,player)
        if serial~=ticket or not busy then return end
        if not ok or not allowed then
            finish()
            notice(RunService:IsStudio() and "Test invitations in a published Roblox client." or "Invitations are not available right now.")
            return
        end
        local opened,err=pcall(function()
            local options=Instance.new("ExperienceInviteOptions")
            options.PromptMessage=string.format("Get $%d when a friend plays %d active min (max %d).",
                settings.Cash,math.ceil(settings.ActiveSeconds/60),settings.MaxRewarded)
            Social:PromptGameInvite(player,options)
        end)
        if not opened then
            finish()
            notice("Couldn't open the invitation menu. Try again shortly.")
            warn("[WCE Invite] "..tostring(err))
        end
    end)
end
Social.GameInvitePromptClosed:Connect(function(who)
    if who==player then finish() end
end)
local function fit()
    if not gui or not button then return end
    local inset=GuiService.TopbarInset
    local width,height=inset.Max.X-inset.Min.X,inset.Max.Y-inset.Min.Y
    -- Native safe area normally has plenty of space. On small phones use
    -- the upper-right corner immediately below the native bar instead of
    -- overlapping the existing left-side WCE buttons.
    local top=width>=160 and height>=30
    gui.ScreenInsets=top and Enum.ScreenInsets.TopbarSafeInsets or Enum.ScreenInsets.CoreUISafeInsets
    button.AnchorPoint=Vector2.new(1,top and .5 or 0)
    button.Position=UDim2.new(1,-5,top and .5 or 0,top and 0 or 5)
end
local function scan()
    if gui and gui.Parent==parent and button and button.Parent==gui then
        for _,candidate in ipairs(parent:GetChildren()) do
            if candidate~=gui and candidate.Name=="WCE_Invite" and candidate:IsA("ScreenGui") then candidate.Enabled=false end
        end
        return
    end
    if connection then connection:Disconnect() connection=nil end
    gui=nil button=nil
    for _,candidate in ipairs(parent:GetChildren()) do
        if candidate.Name=="WCE_Invite" and candidate:IsA("ScreenGui") then
            local b=candidate:FindFirstChild("Invite")
            if b and b:IsA("GuiButton") then
                gui=candidate button=b
                gui.ResetOnSpawn=false gui.Enabled=settings.Enabled
                button.Active=settings.Enabled and not busy
                connection=button.Activated:Connect(prompt)
                fit()
                break
            end
        end
    end
    for _,candidate in ipairs(parent:GetChildren()) do
        if candidate~=gui and candidate.Name=="WCE_Invite" and candidate:IsA("ScreenGui") then candidate.Enabled=false end
    end
end
local pending=false
local function schedule()
    if pending then return end
    pending=true task.defer(function() pending=false scan() end)
end
parent.ChildAdded:Connect(schedule)
parent.ChildRemoved:Connect(schedule)
parent.DescendantAdded:Connect(function(o) if o.Name=="Invite" then schedule() end end)
parent.DescendantRemoving:Connect(function(o) if o==button then schedule() end end)
GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(fit)
scan()
