-- v1.1.39 | Local-only anticipation and authoritative collection motion.
local Run=game:GetService("RunService")
local Players=game:GetService("Players")
local player=Players.LocalPlayer
local M={}
function M.new(drops,enabled)
    local self={Effects={},Art={},Drops=drops}
    enabled=enabled~=false
    function self:attach(id,visual)
        if not enabled then return end
        self.Art[id]={Visual=visual,Base=visual:GetPivot(),Phase=math.random()*6.28}
    end
    function self:remove(id)
        self.Art[id]=nil
        local a=drops[id] drops[id]=nil
        if a then a:Destroy() end
    end
    function self:collect(data)
        if type(data)~="table" then return end
        local id=data.Id
        local a=drops[id] local art=self.Art[id]
        self.Art[id]=nil drops[id]=nil
        if not a then return end
        if not art or not art.Visual.Parent or #self.Effects>=4 then a:Destroy() return end
        local parts={}
        if art.Visual:IsA("BasePart") then parts[1]=art.Visual end
        for _,o in ipairs(art.Visual:GetDescendants()) do if o:IsA("BasePart") then parts[#parts+1]=o end end
        self.Effects[#self.Effects+1]={Anchor=a,Visual=art.Visual,Base=art.Visual:GetPivot(),Start=os.clock(),Parts=parts}
    end
    local elapsed=0
    if not enabled then return self end
    Run.RenderStepped:Connect(function(dt)
        local now=os.clock()
        local char=player.Character
        local root=char and char:FindFirstChild("HumanoidRootPart")
        -- At most four collected models, for .23 seconds each, no new physics.
        for i=#self.Effects,1,-1 do
            local e=self.Effects[i]
            local t=math.clamp((now-e.Start)/.23,0,1)
            if t>=1 or not root or not e.Anchor.Parent then
                e.Anchor:Destroy() table.remove(self.Effects,i)
            else
                local pos=e.Base.Position:Lerp(root.Position-Vector3.new(0,1,0),t*t)+Vector3.new(0,math.sin(t*math.pi)*.65,0)
                e.Visual:PivotTo(CFrame.new(pos)*e.Base.Rotation*CFrame.Angles(0,t*.7,0))
                for _,part in ipairs(e.Parts) do if part.Parent then part.LocalTransparencyModifier=t^2 end end
            end
        end
        elapsed+=dt
        if elapsed<.07 then return end elapsed=0
        for id,art in pairs(self.Art) do
            if not drops[id] or not art.Visual.Parent then self.Art[id]=nil
            else
                local near=root and (root.Position-art.Base.Position).Magnitude<11
                if near then
                    art.Visual:PivotTo(art.Base+Vector3.new(0,.13+.10*math.sin(now*4+art.Phase),0))
                    art.Near=true
                elseif art.Near then art.Visual:PivotTo(art.Base) art.Near=false end
            end
        end
    end)
    return self
end
return M
