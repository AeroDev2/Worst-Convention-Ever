-- WCE UI palette. Reserve these for UI ink and UI black, not world artwork.
local T={
    White=Color3.fromRGB(230,230,255),
    Black=Color3.fromRGB(30,0,30),
    Bg=Color3.fromRGB(29,27,39),Surface=Color3.fromRGB(44,41,56),
    Edge=Color3.fromRGB(76,70,89),Muted=Color3.fromRGB(188,184,199),
    Accent=Color3.fromRGB(251,191,65),Green=Color3.fromRGB(106,225,145),
    Red=Color3.fromRGB(255,126,124),
}
-- Normalize legacy ink in authored WCE GUI copies without changing the
-- builder's green wallet, transparency, font, gradients or artwork tint.
function T.ink(c)
    local r,g,b=math.floor(c.R*255+.5),math.floor(c.G*255+.5),math.floor(c.B*255+.5)
    if (r==230 and g==230 and b==255) or (r==255 and g==255 and (b==200 or b==220 or b==255))
        or (r>=225 and g>=225 and b>=225 and math.max(r,g,b)-math.min(r,g,b)<=16)
        or (r==255 and g==246 and b==213) or (r==228 and g==226 and b==220)
        or (r==238 and g==249 and b==255) then return T.White end
    if (r==0 and g==0 and b==0) or (r==15 and g==13 and b==20) then return T.Black end
    return c
end
function T.normalizeObject(o)
    if o:IsA("GuiObject") then
        o.BackgroundColor3=T.ink(o.BackgroundColor3)
        o.BorderColor3=T.ink(o.BorderColor3)
    end
    if o:IsA("TextLabel") or o:IsA("TextButton") or o:IsA("TextBox") then
        o.TextColor3=T.ink(o.TextColor3)
        o.TextStrokeColor3=T.ink(o.TextStrokeColor3)
        if o:IsA("TextBox") then o.PlaceholderColor3=T.ink(o.PlaceholderColor3) end
    elseif o:IsA("UIStroke") then o.Color=T.ink(o.Color)
    elseif o:IsA("UIGradient") then
        local points={}
        for _,k in ipairs(o.Color.Keypoints) do
            points[#points+1]=ColorSequenceKeypoint.new(k.Time,T.ink(k.Value))
        end
        o.Color=ColorSequence.new(points)
    end
end
function T.normalize(root)
    T.normalizeObject(root)
    for _,o in ipairs(root:GetDescendants()) do T.normalizeObject(o) end
end
return T
