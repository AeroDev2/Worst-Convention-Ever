-- WCE Crowd Repair v1.0.4 | Public service counters only. Never use for room access.
local U=require(script.Parent.Util)
local C={}
function C.anchor(part)
    local a=part:FindFirstChild("CounterAccess")
    if a and a:IsA("Attachment") then return a end
    return part
end
function C.canUse(p,part,distance)
    if not part or not part:IsDescendantOf(workspace) or U.isDown(p.Character) then return false end
    local root=U.root(p)
    if not root then return false end
    local a=C.anchor(part)
    local delta=root.Position-(a==part and part.Position or a.WorldPosition)
    return math.abs(delta.Y)<=5 and math.sqrt(delta.X*delta.X+delta.Z*delta.Z)<=math.clamp(distance,8,16)
end
function C.prompt(part,action,object,callback,distance)
    local anchor=C.anchor(part)
    local p=Instance.new("ProximityPrompt")
    p.Name="WCEPrompt" p.ActionText=action p.ObjectText=object
    p.MaxActivationDistance=math.clamp(distance,8,16) p.RequiresLineOfSight=false p.HoldDuration=0
    p.Parent=anchor
    p.Triggered:Connect(function(player)
        if not p.Enabled or p.Parent~=anchor or not C.canUse(player,part,distance+2) then return end
        local ok,err=pcall(callback,player)
        if not ok then U.warn("Counter interaction: "..tostring(err)) end
    end)
    return p
end
return C
