-- Small, local, on-demand effects. No RenderStepped binding or permanent GUI.
local TweenService=game:GetService("TweenService")
local Debris=game:GetService("Debris")
local M={}
local cream=Color3.fromRGB(230,230,255)
local plum=Color3.fromRGB(30,0,30)
local accent=Color3.fromRGB(255,210,118)
local tweens=setmetatable({},{__mode="k"})
local function scaleFor(obj)
    local scale=obj:FindFirstChild("WCE_ReceiptScale")
    if not scale then
        -- Preserve any designer-authored scaling.
        if obj:FindFirstChildWhichIsA("UIScale") then return nil end
        scale=Instance.new("UIScale")
        scale.Name="WCE_ReceiptScale" scale.Parent=obj
    end
    return scale
end
local function animate(obj,target,duration,style,initial)
    if not obj.Parent then return end
    local scale=scaleFor(obj)
    if not scale then return end
    if tweens[scale] then tweens[scale]:Cancel() end
    if initial then scale.Scale=initial end
    local t=TweenService:Create(scale,TweenInfo.new(duration,style,Enum.EasingDirection.Out),{Scale=target})
    tweens[scale]=t
    t.Completed:Once(function()
        if tweens[scale]==t then tweens[scale]=nil end
        t:Destroy()
    end)
    t:Play()
end
function M.pulse(obj)
    animate(obj,1,.19,Enum.EasingStyle.Back,.93)
end
local function relevant(input)
    return input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch or input.KeyCode==Enum.KeyCode.ButtonA
end
function M.press(button)
    local held=false
    local function release()
        if not held then return end
        held=false
        animate(button,1,.14,Enum.EasingStyle.Back)
    end
    button.InputBegan:Connect(function(input)
        if button.Active and relevant(input) then
            held=true
            animate(button,.96,.07,Enum.EasingStyle.Quad)
        end
    end)
    button.InputEnded:Connect(function(input) if relevant(input) then release() end end)
    button.MouseLeave:Connect(release)
    button.SelectionLost:Connect(release)
    button:GetPropertyChangedSignal("Active"):Connect(function() if not button.Active then release() end end)
    button.Activated:Connect(function()
        if held then release() elseif button.Active then M.pulse(button) end
    end)
end
local effects={}
local function reserve(obj)
    for i=#effects,1,-1 do if not effects[i].Parent then table.remove(effects,i) end end
    while #effects>=4 do table.remove(effects,1):Destroy() end
    table.insert(effects,obj)
end
function M.scene(gui,data)
    if type(data)~="table" or typeof(data.Position)~="Vector3" or typeof(data.Root)~="Instance"
        or not data.Root:IsA("BasePart") or not data.Root:IsDescendantOf(workspace) then return end
    local camera=workspace.CurrentCamera
    local radius=math.clamp(tonumber(data.Radius) or 36,8,48)
    if not camera or (camera.CFrame.Position-data.Position).Magnitude>radius+4
        or (data.Root.Position-data.Position).Magnitude>22 then return end
    if data.Phase=="Preview" then
        local unit=data.Display
        if typeof(unit)~="Instance" or not (unit:IsA("BasePart") or unit:IsA("Model")) or not unit:IsDescendantOf(workspace) then return end
        local highlight=Instance.new("Highlight")
        highlight.Name="WCE_TransactionPreview"
        highlight.Adornee=unit highlight.DepthMode=Enum.HighlightDepthMode.Occluded
        highlight.FillColor=accent highlight.OutlineColor=accent highlight.FillTransparency=.88 highlight.OutlineTransparency=.2
        highlight.Parent=unit
        reserve(highlight) Debris:AddItem(highlight,1)
    elseif data.Phase=="Commit" then
        local marker=Instance.new("BillboardGui")
        marker.Name="WCE_TransactionHandoff"
        marker.Adornee=data.Root marker.Size=UDim2.fromOffset(24,24)
        marker.StudsOffsetWorldSpace=data.Position-data.Root.Position+Vector3.new(0,.25,0)
        marker.MaxDistance=radius marker.AlwaysOnTop=false
        marker.Parent=gui
        reserve(marker) Debris:AddItem(marker,.85)
        local dot=Instance.new("TextLabel")
        dot.BackgroundTransparency=1 dot.Size=UDim2.fromScale(1,1)
        dot.Font=Enum.Font.GothamBold dot.TextSize=20 dot.Text="•"
        dot.TextColor3=accent dot.TextStrokeColor3=plum dot.TextStrokeTransparency=.2 dot.Parent=marker
        TweenService:Create(marker,TweenInfo.new(.22,Enum.EasingStyle.Quad,Enum.EasingDirection.Out),
            {StudsOffsetWorldSpace=Vector3.new(0,1.5,0)}):Play()
        task.delay(.22,function()
            if not marker.Parent then return end
            dot.Text="✓" dot.TextColor3=cream
            task.delay(.22,function()
                if not marker.Parent then return end
                TweenService:Create(dot,TweenInfo.new(.28),{TextTransparency=1,TextStrokeTransparency=1}):Play()
            end)
        end)
    end
end
return M
