-- v1.1.8: standard equip + hold activation, no fire interaction GUI.
local Players=game:GetService("Players")
local RS=game:GetService("ReplicatedStorage")
local UIS=game:GetService("UserInputService")
local GuiService=game:GetService("GuiService")
local player=Players.LocalPlayer
local shared=RS:WaitForChild("WCE")
local remote=shared:WaitForChild("Gameplay")
local config=require(shared:WaitForChild("Config"))
local guiParent=player:WaitForChild("PlayerGui")
local active,serial=nil,0
local connections={}
local characterConnection
local charging,chargeInput
local function blocked()
    return guiParent:GetAttribute("WCE_MapOpen") or guiParent:GetAttribute("WCE_MenuOpen") or GuiService.MenuIsOpen or UIS:GetFocusedTextBox()
end
local function stop(tool)
    if active and (not tool or active==tool) then
        active=nil serial+=1
        remote:FireServer("ExtinguisherSpray",false)
    end
end
local function target(demo,longRange)
    local camera=workspace.CurrentCamera
    if not camera then return end
    local ray
    if UIS.PreferredInput==Enum.PreferredInput.KeyboardAndMouse then
        local p=UIS:GetMouseLocation() ray=camera:ViewportPointToRay(p.X,p.Y)
    else local s=camera.ViewportSize ray=camera:ViewportPointToRay(s.X/2,s.Y/2) end
    local params=RaycastParams.new() params.FilterType=Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances={player.Character} params.RespectCanCollide=not demo
    local distance=longRange and config.Projectiles.AimDistance or 150
    if longRange then
        params.RespectCanCollide=false
        local excluded={player.Character}
        for _=1,24 do
            params.FilterDescendantsInstances=excluded
            local hit=workspace:Raycast(ray.Origin,ray.Direction*distance,params)
            if not hit then break end
            local obj=hit.Instance
            local model=obj:FindFirstAncestorOfClass("Model")
            local actor=model and model:FindFirstChildOfClass("Humanoid")
            if actor or obj==workspace.Terrain or obj:IsA("BasePart") and obj.CanCollide then return hit.Position end
            excluded[#excluded+1]=obj
        end
        return ray.Origin+ray.Direction*distance
    end
    local hit=workspace:Raycast(ray.Origin,ray.Direction*distance,params)
    return hit and hit.Position or ray.Origin+ray.Direction*distance
end
local function endCharge(tool,release)
    if not charging or tool and tool~=charging then return end
    local current=charging charging=nil chargeInput=nil
    local char=player.Character
    local h=char and char:FindFirstChildOfClass("Humanoid")
    if release and current.Parent==char and h and h.Health>0 and not char:GetAttribute("WCE_Ragdolled") and not blocked() then
        local item=config.Items[current:GetAttribute("WCE_ItemId") or ""]
        local aim=target(false,item and item.Spell~="Meteor")
        if aim then remote:FireServer("StaffCharge",current,"Release",aim) return end
    end
    remote:FireServer("StaffCharge",current,"Cancel")
end
local function startCharge(tool,input)
    if charging or blocked() or tool.Parent~=player.Character then return end
    local h=player.Character:FindFirstChildOfClass("Humanoid")
    if not h or h.Health<=0 or player.Character:GetAttribute("WCE_Ragdolled") then return end
    charging=tool chargeInput=input remote:FireServer("StaffCharge",tool,"Start")
end
local function bind(tool)
    if not tool:IsA("Tool") or connections[tool] then return end
    local demo=tool:GetAttribute("WCE_PanelDemo")==true
    local laser=tool:GetAttribute("WCE_LaserGun")==true
    if not demo and not laser and tool:GetAttribute("WCE_Extinguisher")~=true then return end
    local list={}
    connections[tool]=list
    list[#list+1]=tool.Activated:Connect(function()
        if tool.Parent~=player.Character or blocked() then return end
        if demo then
            local gui=player:FindFirstChildOfClass("PlayerGui") local aim=target(true)
            if gui and aim then remote:FireServer("PanelUse",gui:GetAttribute("WCE_PanelId"),gui:GetAttribute("WCE_PanelRound"),aim) end
            return
        end
        if laser then
            local kind=tool:GetAttribute("WCE_WeaponKind")
            if kind=="Magic" then
                -- Native desktop/gamepad tool hold; dedicated touch control below.
                if UIS.PreferredInput~=Enum.PreferredInput.Touch then startCharge(tool) end
                return
            end
            local item=config.Items[tool:GetAttribute("WCE_ItemId") or ""]
            local ranged=kind=="Gun" or kind=="Laser" or kind=="Magic" and item and item.Spell~="Meteor"
            local aim=target(kind=="Gun",ranged)
            if aim then remote:FireServer("LaserFire",aim) end
            return
        end
        if active==tool then return end
        stop() active=tool serial+=1 local token=serial
        task.spawn(function()
            while serial==token and active==tool and tool.Parent==player.Character do
                local char=player.Character
                local h=char and char:FindFirstChildOfClass("Humanoid")
                if not h or h.Health<=0 or char:GetAttribute("WCE_Ragdolled") then break end
                local aim=target()
                if aim then remote:FireServer("ExtinguisherSpray",aim) end
                task.wait(.25)
            end
            if active==tool and serial==token then stop(tool) end
        end)
    end)
    list[#list+1]=tool.Deactivated:Connect(function() if not chargeInput then endCharge(tool,true) end stop(tool) end)
    list[#list+1]=tool.Unequipped:Connect(function() endCharge(tool,false) stop(tool) end)
    list[#list+1]=tool.Destroying:Connect(function()
        endCharge(tool,false) stop(tool)
        for _,c in ipairs(list) do c:Disconnect() end connections[tool]=nil
    end)
end
local function watch(char)
    endCharge(nil,false) stop()
    if characterConnection then characterConnection:Disconnect() end
    characterConnection=char.ChildAdded:Connect(bind)
    for _,tool in ipairs(char:GetChildren()) do bind(tool) end
end
player.CharacterAdded:Connect(watch)
player.CharacterRemoving:Connect(function() endCharge(nil,false) stop() end)
UIS.WindowFocusReleased:Connect(function() endCharge(nil,false) stop() end)
GuiService:GetPropertyChangedSignal("MenuIsOpen"):Connect(function() if GuiService.MenuIsOpen then endCharge(nil,false) stop() end end)
for _,key in ipairs({"WCE_MapOpen","WCE_MenuOpen","WCE_HotbarBlocked"}) do
    guiParent:GetAttributeChangedSignal(key):Connect(function() if guiParent:GetAttribute(key) then endCharge(nil,false) stop() end end)
end
UIS.InputEnded:Connect(function(input)
    if input==chargeInput or not chargeInput and (input.UserInputType==Enum.UserInputType.MouseButton1 or input.KeyCode==Enum.KeyCode.ButtonR2) then endCharge(nil,true) end
end)
UIS:GetPropertyChangedSignal("PreferredInput"):Connect(function() endCharge(nil,false) end)
task.defer(function()
    local screen=guiParent:WaitForChild("WCE_CombatHUD",15)
    local button=screen and screen:FindFirstChild("ChargeButton")
    if not button then return end
    button.InputBegan:Connect(function(input)
        if input.UserInputType~=Enum.UserInputType.Touch then return end
        local tool=player.Character and player.Character:FindFirstChildOfClass("Tool")
        if tool and tool:GetAttribute("WCE_WeaponKind")=="Magic" and not tool:GetAttribute("WCE_PanelDemo") then startCharge(tool,input) end
    end)
end)
if player.Character then watch(player.Character) end
