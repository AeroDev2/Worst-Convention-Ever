-- Keep owner management and paid collection prompts private. The physical
-- keypad remains Roblox's native ClickDetectors on all input devices.
local Players=game:GetService("Players")
local Tags=game:GetService("CollectionService")
local name="WCE_OwnedVendingPrompt"
local player=Players.LocalPlayer
local connections={}
local function attach(p)
    if not p:IsA("ProximityPrompt") or connections[p] then return end
    local function update()
        if not p.Parent or not Tags:HasTag(p,name) then return end
        p.Enabled=p:GetAttribute("WCE_PromptOwner")==player.UserId
    end
    connections[p]={
        p:GetAttributeChangedSignal("WCE_PromptOwner"):Connect(update),
        p:GetPropertyChangedSignal("Enabled"):Connect(update),
    }
    update()
end
local function detach(p)
    local c=connections[p]
    if not c then return end
    connections[p]=nil
    for _,connection in ipairs(c) do connection:Disconnect() end
    if p.Parent then p.Enabled=true end -- packed machines become vacant install spots
end
Tags:GetInstanceAddedSignal(name):Connect(attach)
Tags:GetInstanceRemovedSignal(name):Connect(detach)
for _,p in ipairs(Tags:GetTagged(name)) do attach(p) end
