-- Brief NPC-only speech; distinct from Roblox player chat and player nameplates.
local Debris=game:GetService("Debris")
local TextService=game:GetService("TextService")
local D={}
local active={}
local ink=Color3.fromRGB(230,230,255)
local plum=Color3.fromRGB(30,0,30)
local function prune()
    for i=#active,1,-1 do if not active[i].Parent then table.remove(active,i) end end
end
function D.show(head,line,owner,duration)
    if not head or not head.Parent or type(line)~="string" or line=="" then return nil end
    prune()
    if not owner and #active>=3 then return nil end
    local old=head:FindFirstChild("WCE_NPCSpeech")
    if old then old:Destroy() end
    local text="NPC · "..line
    local width=math.clamp(24+#text*6,104,owner and 184 or 148)
    local height=math.clamp(math.ceil(#text*6/(width-16))*16+8,26,owner and 88 or 54)
    -- Measure wrapped text rather than clipping long announcements or using
    -- the former oversized fixed white card.
    local measured,bounds=pcall(function()
        return TextService:GetTextSize(text,13,Enum.Font.GothamMedium,Vector2.new(width-14,1000))
    end)
    if measured then height=math.clamp(bounds.Y+8,26,owner and 88 or 54) end
    local gui=Instance.new("BillboardGui")
    gui.Name="WCE_NPCSpeech" gui.Adornee=head gui.Size=UDim2.fromOffset(width,height+6)
    gui.StudsOffsetWorldSpace=Vector3.new(0,head.Size.Y/2+(owner and 1.35 or .85),0)
    gui.SizeOffset=Vector2.new(0,owner and .94 or .45)
    gui.MaxDistance=owner and 42 or 32 gui.AlwaysOnTop=false gui.LightInfluence=0
    local card=Instance.new("Frame")
    card.Size=UDim2.new(1,0,0,height) card.BackgroundColor3=plum
    card.BackgroundTransparency=.40 card.BorderSizePixel=0 card.Parent=gui
    local corner=Instance.new("UICorner") corner.CornerRadius=UDim.new(0,6) corner.Parent=card
    local textLabel=Instance.new("TextLabel")
    textLabel.Size=UDim2.new(1,-12,1,-4) textLabel.Position=UDim2.fromOffset(6,2)
    textLabel.BackgroundTransparency=1 textLabel.TextColor3=ink textLabel.TextStrokeColor3=plum
    textLabel.TextStrokeTransparency=.72 textLabel.Font=Enum.Font.GothamMedium
    textLabel.TextSize=13 textLabel.TextWrapped=true textLabel.Text=text textLabel.Parent=card
    local tail=Instance.new("Frame")
    tail.Size=UDim2.fromOffset(6,6) tail.AnchorPoint=Vector2.new(.5,.5)
    tail.Position=UDim2.fromOffset(width/2,height+2) tail.Rotation=45
    tail.BackgroundColor3=plum tail.BackgroundTransparency=.40 tail.BorderSizePixel=0 tail.Parent=gui
    gui.Parent=head
    if not owner then active[#active+1]=gui end
    Debris:AddItem(gui,math.clamp(duration or 2.6,1,8))
    return gui
end
return D
