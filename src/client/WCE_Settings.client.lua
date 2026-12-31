-- v1.1.25 | Compact icon-only controls within Roblox's free topbar region.
local Players=game:GetService("Players")
local playerGui=Players.LocalPlayer:WaitForChild("PlayerGui")
local GuiService=game:GetService("GuiService")
local function make(class,parent,props)
    local obj=Instance.new(class)
    for k,v in pairs(props or {}) do obj[k]=v end
    obj.Parent=parent return obj
end
local gui=make("ScreenGui",playerGui,{Name="WCE_Topbar",ResetOnSpawn=false,DisplayOrder=11,
    ScreenInsets=Enum.ScreenInsets.TopbarSafeInsets,ClipToDeviceSafeArea=true})
local row=make("Frame",gui,{AnchorPoint=Vector2.new(1,.5),Position=UDim2.new(1,-4,.5,0),
    Size=UDim2.fromOffset(82,36),BackgroundTransparency=1})
local function action(name,x,glyph)
    local b=make("TextButton",row,{Name=name,Position=UDim2.fromOffset(x,0),Size=UDim2.fromOffset(36,36),
        Text=glyph,TextSize=23,TextColor3=Color3.fromRGB(245,241,237),Font=Enum.Font.GothamBold,
        BackgroundColor3=Color3.fromRGB(33,30,43),BackgroundTransparency=.12,BorderSizePixel=0})
    make("UICorner",b,{CornerRadius=UDim.new(0,12)})
    b.Activated:Connect(function()
        local e=playerGui:FindFirstChild("WCE_MenuRequest")
        if e and e:IsA("BindableEvent") then e:Fire(name) end
    end)
    return b
end
local bag=action("Inventory",0,"")
-- Original simple briefcase icon drawn from UI frames; no borrowed game UI art.
local handle=make("Frame",bag,{Position=UDim2.fromOffset(13,7),Size=UDim2.fromOffset(10,8),BackgroundTransparency=1})
make("UICorner",handle,{CornerRadius=UDim.new(0,3)})
make("UIStroke",handle,{Color=Color3.fromRGB(245,241,237),Thickness=2})
local body=make("Frame",bag,{Position=UDim2.fromOffset(8,13),Size=UDim2.fromOffset(20,15),BackgroundColor3=Color3.fromRGB(245,241,237),BorderSizePixel=0})
make("UICorner",body,{CornerRadius=UDim.new(0,4)})
make("Frame",body,{Position=UDim2.fromOffset(1,5),Size=UDim2.new(1,-2,0,2),BackgroundColor3=Color3.fromRGB(33,30,43),BorderSizePixel=0})
make("Frame",body,{Position=UDim2.fromOffset(8,4),Size=UDim2.fromOffset(4,5),BackgroundColor3=Color3.fromRGB(33,30,43),BorderSizePixel=0})
local settings=action("Settings",41,"⚙")
local dot=make("Frame",bag,{Position=UDim2.fromOffset(25,3),Size=UDim2.fromOffset(8,8),BackgroundColor3=Color3.fromRGB(251,191,65),Visible=false,BorderSizePixel=0})
make("UICorner",dot,{CornerRadius=UDim.new(1,0)})
local function fit()
    local r=GuiService.TopbarInset
    local w=r.Max.X-r.Min.X
    local h=r.Max.Y-r.Min.Y
    -- On very narrow screens prefer settings; the hub inventory button
    -- remains available if an icon cannot fit in the native safe area.
    row.Visible=w>=40 and h>=30
    bag.Visible=w>=85
    settings.Position=UDim2.fromOffset(41,0)
    playerGui:SetAttribute("WCE_TopbarInventory",row.Visible and bag.Visible)
end
GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(fit)
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
playerGui:GetAttributeChangedSignal("WCE_TradeOffer"):Connect(function() dot.Visible=playerGui:GetAttribute("WCE_TradeOffer")==true end)
fit()
