-- Shared server utilities | v0.10.0
local U = {}
function U.root(player)
    local char = player.Character
    if not char then return nil end
    local hum = char:FindFirstChildOfClass("Humanoid")
    local root = char:FindFirstChild("HumanoidRootPart")
    if hum and hum.Health > 0 and root and root:IsA("BasePart") then return root, hum end
    return nil
end
function U.near(player, part, distance)
    local root = U.root(player)
    return root ~= nil and part ~= nil and part:IsA("BasePart") and part:IsDescendantOf(workspace)
        and (root.Position - part.Position).Magnitude <= distance
end
function U.inside(part, pos)
    if not part or not part:IsA("BasePart") or not part:IsDescendantOf(workspace) then return false end
    local p = part.CFrame:PointToObjectSpace(pos)
    local s = part.Size * 0.5
    return math.abs(p.X) <= s.X and math.abs(p.Y) <= s.Y and math.abs(p.Z) <= s.Z
end
function U.hourIn(hour, first, last)
    -- Equal endpoints mean always open/active.
    if first == last then return true end
    if first < last then return hour >= first and hour < last end
    return hour >= first or hour < last
end
function U.integer(v, min, max)
    return type(v) == "number" and v == v and v >= min and v <= max and v % 1 == 0
end
function U.str(v)
    return type(v) == "string" and #v > 0 and #v <= 80
end
function U.part(instance, name)
    if not instance then return nil end
    if name then instance = instance:FindFirstChild(name) end
    if instance and instance:IsA("BasePart") then return instance end
    return nil
end
function U.firstBlocker(a, b, exclude)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = exclude or {}
    params.RespectCanCollide = true
    return workspace:Raycast(a, b-a, params)
end
function U.isClear(a, b, exclude)
    return U.firstBlocker(a, b, exclude) == nil
end
function U.isDown(model)
    return model~=nil and model.GetAttribute~=nil and model:GetAttribute("WCE_Ragdolled")==true
end
function U.canInteract(player, part, distance)
    if U.isDown(player.Character) then return false end
    local root = U.root(player)
    if root == nil or not U.near(player, part, distance) then return false end
    -- Markers often sit inside their visible prop (crates, tables, suitcases).
    -- A blocker that physically contains the marker is the prop itself, not a
    -- wall between the player and the interaction; ignore it and re-cast.
    local exclude = {player.Character, part}
    while true do
        local hit = U.firstBlocker(root.Position, part.Position, exclude)
        if hit == nil then return true end
        if not U.inside(hit.Instance, part.Position) then return false end
        table.insert(exclude, hit.Instance)
    end
end
function U.prompt(part, action, object, callback, distance, onError)
    local p = Instance.new("ProximityPrompt")
    p.Name = "WCEPrompt"
    p.ActionText = action
    p.ObjectText = object
    p.MaxActivationDistance = distance
    -- Markers often sit inside/behind visible props (tables, suitcases), so
    -- line of sight would hide prompts. Distance checks still gate every action.
    p.RequiresLineOfSight = false
    p.HoldDuration = 0.2
    p.Parent = part
    p.Triggered:Connect(function(player)
        if not p.Enabled or p.Parent~=part or not U.canInteract(player, part, distance + 2) then return end
        local ok, err = pcall(callback, player)
        if not ok then
            warn("[WCE] Prompt: ", err)
            if onError then onError(player) end
        end
    end)
    return p
end
function U.children(folder)
    if not folder then return {} end
    return folder:GetChildren()
end
function U.warn(message)
    warn("[WCE] " .. message)
end
-- Prefer the original map path, then the builder's consolidated Structure.
-- Only named containers (not loose parts or unrelated art) are accepted.
function U.sceneFolder(name)
    local function valid(o) return o and (o:IsA("Folder") or o:IsA("Model")) end
    local direct=workspace:FindFirstChild(name)
    if valid(direct) then return direct end
    local structure=workspace:FindFirstChild("Structure")
    if not valid(structure) then return nil end
    local found=structure:FindFirstChild(name)
    if valid(found) then return found end
    local match,queue,index=nil,{structure},1
    while index<=#queue and index<=512 do
        for _,o in ipairs(queue[index]:GetChildren()) do
            if valid(o) then
                if o.Name==name then
                    if match then return nil end -- never guess among duplicates
                    match=o
                elseif o:IsA("Folder") or not o:FindFirstChildWhichIsA("BasePart") then
                    if #queue>=512 then return nil end
                    queue[#queue+1]=o
                end
            end
        end
        index+=1
    end
    return match
end
function U.scaleNPCHealth(hum,multiplier)
    if not hum or hum:GetAttribute("WCE_HealthScaled") then return end
    local ratio=hum.Health/math.max(1,hum.MaxHealth)
    hum.MaxHealth=math.max(1,hum.MaxHealth*(multiplier or .5))
    hum.Health=hum.MaxHealth*ratio
    hum:SetAttribute("WCE_HealthScaled",true)
end
return U
