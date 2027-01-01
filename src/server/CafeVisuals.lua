-- v1.1.30 | Optional café presentation; money/order state belongs to Jobs.
local V={}
local Setup=require(script.Parent.CafeSetup)
local function dispose(station,key)
    local obj=station[key]
    if obj then obj:Destroy() station[key]=nil end
end
function V.clear(station)
    dispose(station,"CafeCup") dispose(station,"CafeHighlight")
    station.CafeOrder=nil
end
function V.update(station,payload)
    if not station.Site:GetAttribute("WCE_CafeSite") then return end
    if not payload.Order then V.clear(station) return end
    if station.CafeOrder~=payload.Order then V.clear(station) station.CafeOrder=payload.Order end
    local props=station.Site:FindFirstChild("CafeProps")
    if not props then return end
    if payload.Step>1 and not station.CafeCup then
        local source=props:FindFirstChild("CoffeeCup")
        local anchor=station.Site:FindFirstChild("DrinkAnchor")
        if source and anchor and anchor:IsA("BasePart") then
            local cup=Setup.copyVisual(source)
            if cup then
                cup.Name="WCE_PreparedCup"
                local box,size=cup:GetBoundingBox()
                cup:PivotTo(anchor.CFrame*CFrame.new(0,size.Y/2,0)*box:ToObjectSpace(cup:GetPivot()))
                for _,p in ipairs(cup:GetDescendants()) do
                    if p:IsA("BasePart") then p.CanQuery=false end
                end
                cup.Parent=station.Site station.CafeCup=cup
            end
        end
    end
    local cup=station.CafeCup
    if cup then
        local p=cup:FindFirstChildWhichIsA("BasePart",true)
        if p then
            local steam=p:FindFirstChild("WCE_BrewSteam")
            if payload.Mode=="Timing" and payload.Equipment~="IceCooler" then
                if not steam then
                    steam=Instance.new("Smoke") steam.Name="WCE_BrewSteam"
                    steam.Color=Color3.fromRGB(215,218,230) steam.Opacity=.15
                    steam.Size=.25 steam.RiseVelocity=2 steam.Parent=p
                end
                steam.Enabled=true
            elseif steam then steam:Destroy() end
        end
    end
    local target=payload.Equipment and props:FindFirstChild(payload.Equipment)
    if target then
        if not station.CafeHighlight then
            local h=Instance.new("Highlight") h.Name="WCE_WorkingAppliance"
            h.FillTransparency=.94 h.OutlineTransparency=.55
            h.OutlineColor=Color3.fromRGB(251,191,65)
            h.DepthMode=Enum.HighlightDepthMode.Occluded h.Parent=station.Site
            station.CafeHighlight=h
        end
        station.CafeHighlight.Adornee=target
    else dispose(station,"CafeHighlight") end
end
return V
