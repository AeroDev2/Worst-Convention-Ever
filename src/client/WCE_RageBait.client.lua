-- v1.1.33 | Learned contextual nuisance action; one native local prompt.
local Players=game:GetService("Players")
local Tags=game:GetService("CollectionService")
local player=Players.LocalPlayer
local gui=player:WaitForChild("PlayerGui")
local remote=game:GetService("ReplicatedStorage"):WaitForChild("WCE"):WaitForChild("Gameplay")
local prompt=Instance.new("ProximityPrompt")
prompt.Name="WCE_LearnedRageBait"
prompt.ActionText="Rage bait"
prompt.ObjectText="Attendee"
prompt.RequiresLineOfSight=true
prompt.MaxActivationDistance=10
prompt.HoldDuration=.35
prompt.KeyboardKeyCode=Enum.KeyCode.E
prompt.GamepadKeyCode=Enum.KeyCode.ButtonX
local selected=nil
local cooldown=0
prompt.Triggered:Connect(function(who)
    if who~=player or not selected or os.clock()<cooldown or gui:GetAttribute("WCE_HotbarBlocked") then return end
    cooldown=os.clock()+10
    remote:FireServer("RageBait",selected)
    selected=nil prompt.Parent=nil
end)
while player.Parent do
    task.wait(.25)
    local char=player.Character
    local root=char and char:FindFirstChild("HumanoidRootPart")
    local hum=char and char:FindFirstChildOfClass("Humanoid")
    local near,distance=nil,10
    if player:GetAttribute("WCE_RageBaitTrained") and os.clock()>=cooldown and root and hum and hum.Health>0
        and not char:GetAttribute("WCE_Ragdolled") and not gui:GetAttribute("WCE_HotbarBlocked")
        and not gui:GetAttribute("WCE_InventoryOpen") and not gui:GetAttribute("WCE_PanelId") then
        for _,model in ipairs(Tags:GetTagged("WCE_RageBaitTarget")) do
            local r=model:FindFirstChild("HumanoidRootPart")
            local h=model:FindFirstChildOfClass("Humanoid")
            if r and h and h.Health>0 and not model:GetAttribute("WCE_Aggro") and not model:GetAttribute("WCE_Ragdolled") then
                local d=(r.Position-root.Position).Magnitude
                if d<distance then near,distance=model,d end
            end
        end
    end
    if near~=selected then selected=near prompt.Parent=near and near:FindFirstChild("HumanoidRootPart") or nil end
end
prompt:Destroy()
