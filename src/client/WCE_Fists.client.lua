-- WCE v1.1.10: native activation + hold repeat; never sends mouse position.
local Players=game:GetService("Players")
local RS=game:GetService("ReplicatedStorage")
local UIS=game:GetService("UserInputService")
local shared=RS:WaitForChild("WCE")
local remote=shared:WaitForChild("Gameplay")
local config=require(shared:WaitForChild("Config"))
local player=Players.LocalPlayer
local interval=config.Punch.Cooldown+.04
local active,serial,mouseHeld=nil,0,false
local characterConnections,toolConnections={},{}
local function stop(tool)
    if active and (not tool or tool==active) then
        active=nil serial+=1 mouseHeld=false
    end
end
local mouse=player:GetMouse()
local function vendingTarget()
    if UIS.PreferredInput==Enum.PreferredInput.Gamepad then
        local camera=workspace.CurrentCamera
        if not camera then return false end
        local center=camera.ViewportSize/2
        local ray=camera:ViewportPointToRay(center.X,center.Y)
        local params=RaycastParams.new() params.FilterType=Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances=player.Character and {player.Character} or {}
        local hit=workspace:Raycast(ray.Origin,ray.Direction*16,params)
        return hit and hit.Instance:GetAttribute("WCE_NativeVendingKey")==true
    end
    return mouse.Target and mouse.Target:GetAttribute("WCE_NativeVendingKey")==true
end
local function eligible(tool)
    local char=player.Character
    local hum=char and char:FindFirstChildOfClass("Humanoid")
    return tool and tool.Parent==char and hum and hum.Health>0 and not hum.Sit
        and not char:GetAttribute("WCE_Ragdolled") and not UIS:GetFocusedTextBox()
        and not (player.FindFirstChild and player:FindFirstChild("PlayerGui") and player.PlayerGui:GetAttribute("WCE_MenuOpen"))
end
local function start(tool,mouse)
    if not eligible(tool) or vendingTarget() then return end
    if active==tool then
        mouseHeld=mouseHeld or mouse==true
        return
    end
    stop() active=tool mouseHeld=mouse==true
    serial+=1 local token=serial
    task.spawn(function()
        while active==tool and serial==token and eligible(tool) and not vendingTarget() do
            -- Check the physical button too, in case focus changed and a
            -- Deactivated/InputEnded event was lost.
            if mouseHeld and not UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then break end
            -- Let the local camera controller align the body to the view
            -- just before the existing server-facing swing request.
            local ps=player.FindFirstChild and player:FindFirstChild("PlayerScripts")
            local action=ps and ps:FindFirstChild("WCE_LocalAction")
            if action and action:IsA("BindableEvent") then action:Fire("Punch") end
            remote:FireServer("PunchSwing",tool)
            task.wait(interval)
        end
        if serial==token then stop(tool) end
    end)
end
local function unbind(tool)
    local list=toolConnections[tool]
    if not list then return end
    stop(tool)
    for _,conn in ipairs(list) do conn:Disconnect() end
    toolConnections[tool]=nil
end
local function bind(tool)
    if not tool:IsA("Tool") or tool:GetAttribute("WCE_Fists")~=true or toolConnections[tool] then return end
    toolConnections[tool]={
        tool.Activated:Connect(function() start(tool,UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)) end),
        tool.Deactivated:Connect(function() stop(tool) end),
        tool.Unequipped:Connect(function() stop(tool) end),
    }
end
local function watch(char)
    stop()
    for _,conn in ipairs(characterConnections) do conn:Disconnect() end
    for tool in pairs(toolConnections) do unbind(tool) end
    characterConnections={}
    if not char then return end
    characterConnections={
        char.ChildAdded:Connect(bind),
        char.ChildRemoved:Connect(unbind),
        char:GetAttributeChangedSignal("WCE_Ragdolled"):Connect(function()
            if char:GetAttribute("WCE_Ragdolled") then stop() end
        end),
    }
    for _,tool in ipairs(char:GetChildren()) do bind(tool) end
end
-- Desktop fallback: an unconsumed primary mouse press with Fists equipped
-- works even over empty space. Native Tool events support touch/gamepad.
UIS.InputBegan:Connect(function(input,processed)
    if processed or input.UserInputType~=Enum.UserInputType.MouseButton1 then return end
    local char=player.Character
    local tool=char and char:FindFirstChildOfClass("Tool")
    if tool and tool:GetAttribute("WCE_Fists")==true then start(tool,true) end
end)
UIS.InputEnded:Connect(function(input)
    if input.UserInputType==Enum.UserInputType.MouseButton1 or input.KeyCode==Enum.KeyCode.ButtonR2 then stop() end
end)
UIS.WindowFocusReleased:Connect(function() stop() end)
player.CharacterAdded:Connect(watch)
player.CharacterRemoving:Connect(function() watch(nil) end)
watch(player.Character)
