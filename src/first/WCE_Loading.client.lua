-- v1.1.41.1 | ReplicatedFirst: do not require ordinary replicated modules here.
-- Milestones are observed, never time-simulated. This GUI is initial-join only.
local Players=game:GetService("Players")
local First=game:GetService("ReplicatedFirst")
local RS=game:GetService("ReplicatedStorage")
local Tween=game:GetService("TweenService")
local Run=game:GetService("RunService")
local started=os.clock()

-- Prepare a tiny, opaque, asset-free cover before waiting for PlayerGui.
-- A normal Frame does not depend on a CanvasGroup render texture. The
-- client engine must create PlayerGui before any ScreenGui can be drawn.
local gui=Instance.new("ScreenGui")
gui.Name="WCE_Loading" gui.ResetOnSpawn=false gui.IgnoreGuiInset=true
gui.DisplayOrder=10000
pcall(function() gui.ScreenInsets=Enum.ScreenInsets.None end)
local background=Instance.new("Frame")
background.Name="Backdrop" background.Size=UDim2.fromScale(1,1)
background.BackgroundColor3=Color3.fromRGB(17,17,23)
background.BackgroundTransparency=0
background.BorderSizePixel=0 background.Active=true background.Parent=gui

local player=Players.LocalPlayer
while not player do task.wait() player=Players.LocalPlayer end
local playerGui=player:WaitForChild("PlayerGui")
gui.Parent=playerGui -- the dark cover is available at the first possible UI frame
print(string.format("[WCE Startup] Opaque loading cover v1.1.41.1 mounted after %.2fs.",os.clock()-started))

-- Build the remaining lightweight text and progress bar after mounting.
local content=Instance.new("Frame")
content.Name="Content" content.AnchorPoint=Vector2.new(.5,.5)
content.Position=UDim2.fromScale(.5,.5) content.Size=UDim2.new(.82,0,0,218)
content.BackgroundTransparency=1 content.ZIndex=2 content.Parent=background
local limit=Instance.new("UISizeConstraint") limit.MaxSize=Vector2.new(460,218) limit.Parent=content
local function label(name,text,y,height,size,color,font)
    local t=Instance.new("TextLabel")
    t.Name=name t.ZIndex=3 t.BackgroundTransparency=1 t.Position=UDim2.fromOffset(0,y)
    t.Size=UDim2.new(1,0,0,height) t.Text=text t.TextSize=size t.TextColor3=color
    t.Font=font t.TextWrapped=true t.TextXAlignment=Enum.TextXAlignment.Left t.Parent=content
    return t
end
local ink=Color3.fromRGB(230,230,255)
local muted=Color3.fromRGB(169,167,179)
local accent=Color3.fromRGB(255,201,105)
label("Title","Worst Convention\nEver",0,88,34,ink,Enum.Font.GothamBold)
local status=label("Status","Connecting to the convention…",100,38,15,muted,Enum.Font.GothamMedium)
local track=Instance.new("Frame")
track.ZIndex=3 track.Name="ProgressTrack" track.Position=UDim2.fromOffset(0,147)
track.Size=UDim2.new(1,0,0,5) track.BorderSizePixel=0
track.BackgroundColor3=Color3.fromRGB(62,59,73) track.Parent=content
local rounding=Instance.new("UICorner") rounding.CornerRadius=UDim.new(1,0) rounding.Parent=track
local fill=Instance.new("Frame")
fill.ZIndex=4 fill.Name="Progress" fill.Size=UDim2.fromScale(.05,1)
fill.BorderSizePixel=0 fill.BackgroundColor3=accent fill.Parent=track
rounding:Clone().Parent=fill
local percent=label("Percent","5%",157,24,13,accent,Enum.Font.GothamMedium)
percent.TextXAlignment=Enum.TextXAlignment.Right
local hint=label("Detail","",184,52,13,muted,Enum.Font.Gotham)
hint.TextYAlignment=Enum.TextYAlignment.Top
-- Let at least one rendered frame pass with the custom cover installed
-- before removing the engine loading screen. Never wait for map assets.
Run.RenderStepped:Wait()
Run.RenderStepped:Wait()
if gui.Parent~=playerGui then return end
First:RemoveDefaultLoadingScreen()
print("[WCE Startup] Loading screen v1.1.41.1 visible.")

local function progress(loaded,boot,join,hud,synced,character)
    -- 5: screen created. 20: initial replication. 20: four server phases.
    -- 30: three account phases. 10 each: HUD and snapshot. 5: character.
    local total=5+(loaded and 20 or 0)+math.clamp(boot,0,4)*5+math.clamp(join,0,3)*10
        +(hud and 10 or 0)+(synced and 10 or 0)+(character and 5 or 0)
    return math.floor(total),loaded and boot>=4 and join>=3 and hud and synced and character
end
local previous=5
local animation
while gui.Parent and player.Parent==Players do
    local loaded=game:IsLoaded()
    local shared=RS:FindFirstChild("WCE")
    local boot=shared and shared:GetAttribute("WCE_BootStage") or 0
    local join=player:GetAttribute("WCE_JoinStage") or 0
    local err=player:GetAttribute("WCE_JoinError")
    local hud=playerGui:GetAttribute("WCE_HUDConnected")==true
    local active
    for _,child in ipairs(playerGui:GetChildren()) do
        if child.Name=="WCE_RuntimeHUD" and child:IsA("ScreenGui") and child.Enabled
            and child:GetAttribute("WCE_ActiveHUD")==true then active=child break end
    end
    local applied=playerGui:GetAttribute("WCE_AccountSynced")==true
        and active~=nil and active:IsA("ScreenGui") and active.Enabled
        and active:GetAttribute("WCE_ActiveHUD")==true
    local synced=applied and player:GetAttribute("WCE_AccountConfirmed")==true
    local char=player.Character
    local character=char~=nil and char:FindFirstChild("HumanoidRootPart")~=nil and char:FindFirstChildOfClass("Humanoid")~=nil
    local total,complete=progress(loaded,boot,join,hud,synced,character)
    percent.Text=tostring(total).."%"
    if total~=previous then
        if animation then animation:Cancel() end
        animation=Tween:Create(fill,TweenInfo.new(.18,Enum.EasingStyle.Quad,Enum.EasingDirection.Out),{Size=UDim2.fromScale(total/100,1)})
        animation:Play() previous=total
    end
    local elapsed=os.clock()-started
    hint.Text="" status.TextColor3=muted
    if err then
        status.Text="Account unavailable"
        status.TextColor3=Color3.fromRGB(242,154,139)
        hint.Text=tostring(err)
    elseif complete then
        status.Text="Ready"
        print("[WCE Startup] Loading screen complete.")
        task.wait(.22)
        -- Fade ordinary GUI objects in place; no offscreen CanvasGroup is
        -- necessary for the cover or transition.
        local info=TweenInfo.new(.40,Enum.EasingStyle.Quad,Enum.EasingDirection.Out)
        Tween:Create(background,info,{BackgroundTransparency=1}):Play()
        for _,obj in ipairs(background:GetDescendants()) do
            if obj:IsA("TextLabel") then
                Tween:Create(obj,info,{TextTransparency=1}):Play()
            elseif obj:IsA("Frame") and obj.BackgroundTransparency<1 then
                Tween:Create(obj,info,{BackgroundTransparency=1}):Play()
            end
        end
        task.wait(.42)
        gui:Destroy()
        break
    else
        if not loaded then status.Text="Receiving the convention…"
        elseif boot<4 then
            status.Text=({[0]="Waiting for the server…","Preparing game systems…","Registering the convention…","Connecting gameplay services…"})[boot] or "Preparing game systems…"
        elseif join<3 then status.Text=player:GetAttribute("WCE_JoinDetail") or "Connecting to account…"
        elseif not hud then status.Text="Preparing your interface…"
        elseif not applied then status.Text="Synchronizing account…"
        elseif not synced then status.Text="Confirming account…"
        elseif not character then status.Text="Waiting for your character…"
        end
        if elapsed>70 then
            hint.Text=Run:IsStudio() and "Startup is taking unusually long. Check Studio Output for [WCE] errors." or "Startup is taking unusually long. You may need to rejoin."
        elseif elapsed>18 then
            hint.Text="Still working. Waiting for the current step to finish."
        end
    end
    task.wait(.1)
end
if gui.Parent then gui:Destroy() end
