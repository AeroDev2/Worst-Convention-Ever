local U=require(script.Parent.Util)
-- v1.1.31 | Read-only replicated schematic, independent of account bootstrap.
-- Server supplies the zones even when a streaming client cannot see them.
local RS=game:GetService("ReplicatedStorage")
local Http=game:GetService("HttpService")
local shared=RS:WaitForChild("WCE")
local module=shared:WaitForChild("FloorMapRules",10)
if not module then warn("[WCE Map] FloorMapRules not synced") return end
local Rules=require(module)
local function collect()
    local entries,seen={},{}
    local zones=U.sceneFolder("Zones")
    local map=workspace:FindFirstChild("WCEMap")
    local hasDealer=false
    local function add(p,kind)
        if not p:IsA("BasePart") or seen[p] or not p.Anchored or p.CanCollide or p.Transparency<.9
            or p.CFrame.UpVector.Y<.98 or p:GetAttribute("WCE_MapHidden")==true or #entries>=240 then return end
        seen[p]=true
        local name=p:GetAttribute("WCE_MapLabel") or p.Name
        if type(name)~="string" then name=p.Name end
        local f=p:GetAttribute("WCE_MapFloor")
        local n,all=Rules.panelNumber(p.Name)
        if n or all or kind=="panel" then
            name=(n and "PanelRoom"..n) or (all and "PanelRooms") or p.Name
        elseif kind=="dealer" then name="Dealers den"
        end
        local key=name:lower():gsub("[^%w]","")
        if key:find("dealer",1,true) then hasDealer=true end
        local pos,size,cf=p.Position,p.Size,p.CFrame
        if size.X<1 or size.Z<1 or size.X>5000 or size.Z>5000 then return end
        entries[#entries+1]={Name=name:sub(1,60),X=pos.X,Z=pos.Z,Y=pos.Y-size.Y/2,W=size.X,D=size.Z,
            Angle=math.deg(math.atan2(cf.RightVector.Z,cf.RightVector.X)),Floor=type(f)=="number" and f or nil}
    end
    local function scan(folder,kind)
        if folder then for _,p in ipairs(folder:GetDescendants()) do add(p,kind) end end
    end
    -- Known ground-floor panel volumes establish the floor datum; preserve
    -- other room names from the builder's Zones folder.
    scan(U.sceneFolder("PanelRooms"),"panel")
    scan(zones)
    scan(map and map:FindFirstChild("Zones"))
    if not hasDealer then scan(map and map:FindFirstChild("DealerZones"),"dealer") scan(U.sceneFolder("DealerZones"),"dealer") end
    local floor=zones and zones:GetAttribute("WCE_MapGroundY")
    return Rules.build(entries,floor)
end
local last
while true do
    local ok,result=pcall(function() return Http:JSONEncode(collect()) end)
    if ok and result~=last then
        shared:SetAttribute("WCE_FloorMap",result) last=result
    elseif not ok then warn("[WCE Map] Zone scan: "..tostring(result)) end
    task.wait(10)
end
