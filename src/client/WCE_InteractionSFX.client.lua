-- WCE Crowd Repair v1.1.5 | Quiet local-only interaction feedback.
local Players=game:GetService("Players")
local SoundService=game:GetService("SoundService")
local ReplicatedStorage=game:GetService("ReplicatedStorage")
local ProximityPromptService=game:GetService("ProximityPromptService")
local player=Players.LocalPlayer
local gui=player:WaitForChild("PlayerGui")
local shared=ReplicatedStorage:WaitForChild("WCE")
local remote=shared:WaitForChild("Gameplay")
-- Roblox-published button.wav and electronic ping. No premium assets needed.
local presets={
    Click={Id="rbxassetid://12221967",Volume=0.16,Speed=1.25},
    Prompt={Id="rbxassetid://12221967",Volume=0.20,Speed=0.88},
    Earn={Id="rbxassetid://12221990",Volume=0.22,Speed=1.10},
    Purchase={Id="rbxassetid://12221990",Volume=0.17,Speed=0.86},
    Spend={Id="rbxassetid://12221967",Volume=0.13,Speed=0.82},
    Hit={Id="rbxassetid://12221967",Volume=0.13,Speed=1.65},
    Pickup={Id="rbxassetid://12221967",Volume=0.15,Speed=1.42},
}
local folder=Instance.new("Folder")
folder.Name="WCE_LocalInteractionSounds"
folder.Parent=SoundService
local sounds,last={},{}
local function play(key)
    if script:GetAttribute("Muted")==true then return end
    local now=os.clock()
    if now-(last[key] or -math.huge)<(key=="Earn" and 0.08 or 0.2) then return end
    last[key]=now
    local asset=shared:FindFirstChild("Assets")
    local bank=asset and asset:FindFirstChild("InteractionSounds")
    local override=bank and bank:FindFirstChild(key)
    local preset=presets[key]
    local sound=sounds[key]
    if not sound then
        sound=Instance.new("Sound")
        sound.Name=key sound.Looped=false sound.Parent=folder
        sounds[key]=sound
    end
    if override and override:IsA("Sound") and override.SoundId~="" then
        sound.SoundId=override.SoundId
        sound.Volume=math.clamp(override.Volume,0,1)
        sound.PlaybackSpeed=math.clamp(override.PlaybackSpeed,0.5,2)
    else
        sound.SoundId=preset.Id sound.Volume=preset.Volume sound.PlaybackSpeed=preset.Speed
    end
    -- Same local voice for each effect, preventing unbounded overlapping sounds.
    if sound.IsPlaying then sound:Stop() end
    sound:Play()
    -- If the published stock sound fails to load, try the Roblox bundled
    -- electronic ping path. Don't replay a successfully loaded sound.
    if (key=="Earn" or key=="Purchase") and not (override and override:IsA("Sound") and override.SoundId~="") then
        local serial=now
        task.delay(.7,function()
            if last[key]==serial and sound.Parent and not sound.IsLoaded then
                sound.SoundId="rbxasset://sounds/electronicpingshort.wav" sound:Play()
            end
        end)
    end
end
local connected=setmetatable({},{__mode="k"})
local function connectButton(obj)
    if not obj:IsA("GuiButton") or connected[obj] then return end
    local screen=obj:FindFirstAncestorWhichIsA("ScreenGui")
    if not screen or not (screen.Name=="WorstConventionEver" or screen.Name=="WCE_RuntimeHUD" or screen.Name=="WCE_HUDFallback") then return end
    connected[obj]=true
    obj.Activated:Connect(function()
        if obj.Active and screen.Enabled then play("Click") end
    end)
end
for _,obj in ipairs(gui:GetDescendants()) do connectButton(obj) end
gui.DescendantAdded:Connect(connectButton)
ProximityPromptService.PromptTriggered:Connect(function(prompt,who)
    if prompt.Name=="WCEPrompt" and (who==nil or who==player) then play("Prompt") end
end)
local balance,inventory
remote.OnClientEvent:Connect(function(kind,data)
    if kind=="CombatHit" then play("Hit") return end
    if kind~="State" or type(data)~="table" or type(data.Money)~="number" then return end
    local nextInventory=type(data.Inventory)=="table" and data.Inventory or {}
    if balance~=nil then
        if data.Money>balance then play("Earn")
        elseif data.Money<balance then
            local purchased=false
            for id,count in pairs(nextInventory) do
                if type(count)=="number" and count>((inventory and inventory[id]) or 0) then purchased=true break end
            end
            if purchased then
                local module=shared:FindFirstChild("Config")
                local ok,cfg=pcall(require,module)
                purchased=ok and cfg.TransactionFeel and cfg.TransactionFeel.Enabled==true
            end
            play(purchased and "Purchase" or "Spend")
        else
            for id,count in pairs(nextInventory) do
                if type(count)=="number" and count>((inventory and inventory[id]) or 0) then play("Pickup") break end
            end
        end
    end
    balance=data.Money
    inventory=table.clone(nextInventory)
end)
script.Destroying:Connect(function() folder:Destroy() end)