-- v1.1.39 | Editable StarterGui combat feedback; no gameplay authority.
local Players=game:GetService("Players")
local RS=game:GetService("ReplicatedStorage")
local UIS=game:GetService("UserInputService")
local GuiService=game:GetService("GuiService")
local Run=game:GetService("RunService")
local player=Players.LocalPlayer
local gui=player:WaitForChild("PlayerGui")
local shared=RS:WaitForChild("WCE")
local remote=shared:WaitForChild("Gameplay")
local cfg=require(shared:WaitForChild("Config"))
local screen=gui:WaitForChild("WCE_CombatHUD",15)
if not screen then warn("[WCE Combat] StarterGui template not synced") return end
local ret=screen:WaitForChild("Reticle",5)
local button=screen:WaitForChild("ChargeButton",5)
if not ret or not button then return end
local cross=ret.Cross
local hit=ret.Hit
local track=ret.Charge
local arms={Left=Vector2.new(-1,0),Right=Vector2.new(1,0),Up=Vector2.new(0,-1),Down=Vector2.new(0,1)}
local ranged={Gun=true,Laser=true,Magic=true,Grenade=true}
local combat={Gun=true,Laser=true,Magic=true,Grenade=true,Sword=true,Polearm=true,Fish=true}
local hitUntil,shotAt,charged,defeated=0,0,false,false
remote.OnClientEvent:Connect(function(kind,data)
    if kind=="CombatHit" then
        hitUntil=os.clock()+.23 defeated=type(data)=="table" and data.Defeated==true
    elseif kind=="CombatShot" then
        shotAt=os.clock() charged=type(data)=="table" and data.Charged==true
    end
end)
local replacedCursor=false
local previousCursor
local function cursor(replace)
    if replace and not replacedCursor then
        previousCursor=UIS.MouseIconEnabled replacedCursor=true UIS.MouseIconEnabled=false
    elseif not replace and replacedCursor then
        UIS.MouseIconEnabled=previousCursor replacedCursor=false
    end
end
Run.RenderStepped:Connect(function()
    local char=player.Character
    local h=char and char:FindFirstChildOfClass("Humanoid")
    local tool=char and char:FindFirstChildOfClass("Tool")
    local kind=tool and tool:GetAttribute("WCE_WeaponKind")
    local demo=tool and tool:GetAttribute("WCE_PanelDemo")
    local visible=tool and (combat[kind] or tool:GetAttribute("WCE_Fists") or demo)
        and h and h.Health>0 and not char:GetAttribute("WCE_Ragdolled")
        and not gui:GetAttribute("WCE_MenuOpen") and not gui:GetAttribute("WCE_MapOpen")
        and not gui:GetAttribute("WCE_HotbarBlocked") and not GuiService.MenuIsOpen and not UIS:GetFocusedTextBox()
        and workspace.CurrentCamera~=nil
    button.Visible=visible==true and kind=="Magic" and not demo and UIS.PreferredInput==Enum.PreferredInput.Touch
    ret.Visible=visible and true or false
    if not visible then cursor(false) return end
    local mouseAim=(ranged[kind] or demo) and UIS.PreferredInput==Enum.PreferredInput.KeyboardAndMouse
    local camera=workspace.CurrentCamera
    local pos=mouseAim and UIS:GetMouseLocation() or camera.ViewportSize*.5
    ret.Position=UDim2.fromOffset(pos.X,pos.Y)
    cursor(mouseAim)
    local now=os.clock()
    local serverNow=workspace:GetServerTimeNow()
    local started=tool:GetAttribute("WCE_ChargeAt")
    local readyAt=tool:GetAttribute("WCE_CombatReadyAt")
    local fraction=type(started)=="number" and math.clamp((serverNow-started)/(cfg.Projectiles.ChargeSeconds or 1.4),0,1) or 0
    local kick=math.max(0,1-(now-shotAt)/.22)*(charged and 7 or 4)
    local gap=11+kick+fraction*4
    for name,d in pairs(arms) do
        cross[name].Position=UDim2.new(.5,d.X*gap,.5,d.Y*gap)
        cross[name].BackgroundTransparency=type(readyAt)=="number" and readyAt>serverNow and .4 or 0
    end
    hit.Visible=now<hitUntil
    if hit.Visible then
        for _,mark in ipairs(hit:GetChildren()) do
            if mark:IsA("Frame") then
                mark.BackgroundColor3=defeated and Color3.fromRGB(255,209,120) or Color3.fromRGB(230,230,255)
                mark.BackgroundTransparency=math.clamp((now-(hitUntil-.08))/.08,0,1)
            end
        end
    end
    track.Visible=kind=="Magic" and type(started)=="number"
    if track.Visible then
        track.Fill.Size=UDim2.fromScale(fraction,1)
        track.Fill.BackgroundColor3=fraction>=1 and Color3.fromRGB(230,230,255) or Color3.fromRGB(150,220,255)
    end
    if button.Visible then button.Text=track.Visible and (fraction>=1 and "Release!" or "Charging…") or "Hold cast" end
end)
script.Destroying:Connect(function() cursor(false) end)
