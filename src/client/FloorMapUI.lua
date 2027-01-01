-- v1.1.32 | Dynamic, read-only map in the shared convention menu.
local RS=game:GetService("ReplicatedStorage")
local Http=game:GetService("HttpService")
local Run=game:GetService("RunService")
local shared=RS:WaitForChild("WCE")
local Rules=require(shared:WaitForChild("FloorMapRules"))
local Theme=require(shared:WaitForChild("UITheme"))
local M={}
local function make(class,parent,props)
    local o=Instance.new(class)
    for k,v in pairs(props) do o[k]=v end
    o.Parent=parent return o
end
local function ink(parent,text,size,color)
    return make("TextLabel",parent,{Text=text,TextSize=size,TextColor3=color or Theme.White,
        Font=Enum.Font.GothamMedium,BackgroundTransparency=1,TextWrapped=true})
end
function M.mount(content,player)
    local root=make("Frame",content,{Name="FloorMap",Size=UDim2.new(1,-8,0,240),BackgroundTransparency=1,ClipsDescendants=true})
    local canvas=make("Frame",root,{Name="Plan",AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),
        BackgroundColor3=Theme.Black,BackgroundTransparency=.28,BorderSizePixel=0,ClipsDescendants=true})
    local footer=ink(root,"",14,Theme.Muted)
    footer.AnchorPoint=Vector2.new(.5,1) footer.Position=UDim2.fromScale(.5,1) footer.Size=UDim2.new(1,0,0,24)
    local map,marker
    -- Native tool activation is suppressed only while this read-only menu
    -- is present. Restore the precise prior value even on close or respawn.
    local tools={}
    local cleaned=false
    local char=player.Character
    local function protect(o)
        if not cleaned and o:IsA("Tool") and tools[o]==nil then
            tools[o]=o.ManualActivationOnly
            o.ManualActivationOnly=true
        end
    end
    local connections={}
    local function cleanup()
        if cleaned then return end
        cleaned=true
        for _,c in ipairs(connections) do c:Disconnect() end
        for tool,prior in pairs(tools) do
            if tool.Parent then tool.ManualActivationOnly=prior end
        end
        table.clear(tools)
    end
    root.Destroying:Connect(cleanup)
    local function fitCanvas()
        if cleaned then return end
        if map and #map.Rooms>0 then
            local w,d=map.MaxX-map.MinX,map.MaxZ-map.MinZ
            local k=math.min(math.max(1,root.AbsoluteSize.X-4)/w,math.max(1,root.AbsoluteSize.Y-30)/d)
            canvas.Size=UDim2.fromOffset(w*k,d*k) canvas.Position=UDim2.new(.5,0,.5,-12)
        else canvas.Size=UDim2.new(1,0,1,-28) end
    end
    local function size()
        if cleaned then return end
        root.Size=UDim2.new(1,-8,0,math.max(120,content.AbsoluteWindowSize.Y-12))
        fitCanvas()
    end
    local function paint()
        if cleaned then return end
        local raw=shared:GetAttribute("WCE_FloorMap")
        local ok,data=pcall(function() return Http:JSONDecode(raw or "") end)
        canvas:ClearAllChildren() marker=nil map=nil
        if not ok or type(data)~="table" or type(data.Rooms)~="table" or #data.Rooms==0 then
            local t=ink(canvas,"First-floor map is not available yet.",16)
            t.Size=UDim2.fromScale(1,1) footer.Text="" size() return
        end
        map=data
        local width,depth=map.MaxX-map.MinX,map.MaxZ-map.MinZ
        local panels={}
        table.sort(map.Rooms,function(a,b) return a.W*a.D>b.W*b.D end)
        for _,r in ipairs(map.Rooms) do
            local x,z=Rules.project(map,r.X,r.Z)
            local f=make("Frame",canvas,{Name="Room",AnchorPoint=Vector2.new(.5,.5),
                Position=UDim2.fromScale(x,z),Size=UDim2.fromScale(r.W/width,r.D/depth),Rotation=r.A,
                BackgroundColor3=r.Panel and Color3.fromRGB(76,67,103) or Theme.Surface,BorderSizePixel=0,ZIndex=2})
            make("UIStroke",f,{Color=Theme.Edge,Thickness=1})
            if r.Panel then panels[#panels+1]=r
            else
                local t=ink(canvas,r.Label,14)
                t.AnchorPoint=Vector2.new(.5,.5) t.Position=UDim2.fromScale(x,z)
                t.Size=UDim2.fromScale(math.min(1,math.max(.07,r.W/width)),math.min(.19,math.max(.06,r.D/depth)))
                t.TextScaled=true t.ZIndex=3 make("UITextSizeConstraint",t,{MinTextSize=10,MaxTextSize=16})
            end
        end
        if #panels>0 then
            local x,z,w,d=0,0,0,0
            for _,r in ipairs(panels) do x+=r.X z+=r.Z w+=r.W d=math.max(d,r.D) end
            local a,b=Rules.project(map,x/#panels,z/#panels)
            local t=ink(canvas,"Panel rooms\n1–4",14)
            t.AnchorPoint=Vector2.new(.5,.5) t.Position=UDim2.fromScale(a,b)
            t.Size=UDim2.fromScale(math.min(.6,math.max(.13,w/width)),math.min(.24,math.max(.10,d/depth)))
            t.ZIndex=4 t.TextScaled=true make("UITextSizeConstraint",t,{MinTextSize=11,MaxTextSize=17})
        end
        marker=ink(canvas,"▲",23,Theme.Green)
        marker.Name="You" marker.AnchorPoint=Vector2.new(.5,.5) marker.Size=UDim2.fromOffset(26,26)
        marker.ZIndex=5 marker.TextStrokeColor3=Theme.Black marker.TextStrokeTransparency=.1 marker.Visible=false
        size()
    end
    -- Build the map before taking ownership of the player's tool input.
    paint()
    connections[#connections+1]=shared:GetAttributeChangedSignal("WCE_FloorMap"):Connect(paint)
    connections[#connections+1]=content:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(size)
    local elapsed=0
    connections[#connections+1]=root:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitCanvas)
    connections[#connections+1]=Run.Heartbeat:Connect(function(dt)
        elapsed+=dt if elapsed<.10 then return end elapsed=0
        if cleaned or not root.Parent or not marker or not map then return end
        local char=player.Character local hrp=char and char:FindFirstChild("HumanoidRootPart")
        local on=hrp and Rules.onFloor(map,hrp.Position.Y)
        local x,z=0,0
        if on then x,z=Rules.project(map,hrp.Position.X,hrp.Position.Z) end
        marker.Visible=on and x>=0 and x<=1 and z>=0 and z<=1 or false
        if marker.Visible then
            marker.Position=UDim2.fromScale(x,z)
            local l=hrp.CFrame.LookVector marker.Rotation=math.deg(math.atan2(l.X,-l.Z))
            footer.Text="▲ You"
        elseif hrp and not on then footer.Text="You are outside the first floor"
        else footer.Text="You are outside the mapped area" end
    end)
    if char then
        for _,o in ipairs(char:GetChildren()) do protect(o) end
        connections[#connections+1]=char.ChildAdded:Connect(protect)
    end
    return root,cleanup
end
return M
