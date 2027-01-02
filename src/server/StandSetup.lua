local U=require(script.Parent.Util)
-- WCE v1.1.2 | Table registration; edit-time helpers never move map tables.
local S={}
local function live(o)
    return o and o:IsDescendantOf(workspace)
end
function S.top(node)
    if not node or node:GetAttribute("WCE_StandDisabled")==true then return nil end
    local root=node
    if node:IsA("ObjectValue") then root=node.Value end
    if not live(root) or root:GetAttribute("WCE_StandDisabled")==true then return nil end
    if root:IsA("BasePart") then return root end
    if not root:IsA("Model") then return nil end
    -- An authored tabletop is unambiguous. Otherwise use a substantial,
    -- visible, horizontal part, preferring the named portion of the table.
    local ranked={}
    for _,part in ipairs(root:GetDescendants()) do
        if part:IsA("BasePart") and part:GetAttribute("WCE_Tabletop")==true then return part end
        if part:IsA("BasePart") and part.Transparency<0.95 and part.Size.X>=2 and part.Size.Z>=1.2
            and part.Size.Y<=2 and part.CFrame.UpVector.Y>.94 then
            local name=string.lower(part.Name)
            if name=="tabletop" or name=="table top" or name=="top" then return part end
            table.insert(ranked,part)
        end
    end
    table.sort(ranked,function(a,b) return a.Size.X*a.Size.Z>b.Size.X*b.Size.Z end)
    if ranked[1] and (not ranked[2] or ranked[1].Size.X*ranked[1].Size.Z>ranked[2].Size.X*ranked[2].Size.Z*1.15) then return ranked[1] end
end
function S.isLarge(node,part)
    return node:GetAttribute("WCE_StandType")=="Large" or part:GetAttribute("WCE_StandType")=="Large"
end
-- Recognize ONLY the four exact authored model names, not every random
-- table in DealersDenProps. ObjectValue binding follows the real tabletop.
-- Safe both in edit mode and before Booths.new during a play session.
function S.registerNamedLarge()
    local base=workspace:FindFirstChild("WCEMap")
    local folder=base and base:FindFirstChild("DealerStands")
    local props=U.sceneFolder("DealersDenProps")
    if not folder or not props then return 0 end
    local registered={}
    for _,node in ipairs(folder:GetChildren()) do
        local top=S.top(node)
        if top then registered[top]=node end
    end
    local count=0
    for i=1,4 do
        local name="Large Dealer Stand "..i
        local original=props:FindFirstChild(name)
        if original then
            local top=S.top(original)
            if top and top.Transparency<.95 and top.CFrame.UpVector.Y>.94 then
                local node=registered[top]
                if not node then
                    node=Instance.new("ObjectValue") node.Name=name node.Value=top
                    node:SetAttribute("WCE_AutoNamedLarge",true) node.Parent=folder registered[top]=node
                end
                node:SetAttribute("WCE_StandType","Large")
                top:SetAttribute("WCE_StandType","Large")
                count+=1
                print("[WCE Stand] "..name.." registered as Large: "..top:GetFullName())
            else warn("[WCE Stand] "..name.." has an ambiguous tabletop. Mark its real top BasePart WCE_Tabletop=true or bind it manually.") end
        end
    end
    return count
end
local function edit()
    local run=game:GetService("RunService")
    assert(run:IsStudio() and not run:IsRunning(),"Stop Play before configuring stands.")
    local folder=workspace:WaitForChild("WCEMap"):WaitForChild("DealerStands")
    return folder,game:GetService("Selection"):Get()
end
local function waypoint(name)
    pcall(function() game:GetService("ChangeHistoryService"):SetWaypoint(name) end)
end
local function folderAt(parent,name)
    local f=parent:FindFirstChild(name)
    if not f then f=Instance.new("Folder") f.Name=name f.Parent=parent end
    assert(f:IsA("Folder"),name.." must be a Folder")
    return f
end
-- Select actual table tops or unambiguous table Models ONCE. Optional second
-- arg retires all old invisible standalone markers AFTER replacement count check.
function S.bindSelected(kind,retireLegacy)
    local folder,selected=edit()
    assert(kind=="Standard" or kind=="Large","Use Standard or Large.")
    local tops,seen={},{}
    for _,obj in ipairs(selected) do
        local part=S.top(obj)
        assert(part and part.Transparency<.95 and part.CFrame.UpVector.Y>.94,
            "Select the real horizontal tabletop (not a legacy marker): "..obj:GetFullName())
        if not seen[part] then seen[part]=true table.insert(tops,part) end
    end
    assert(#tops>0,"Select your actual tables or their top parts.")
    local legacy,registered={},{}
    for _,node in ipairs(folder:GetChildren()) do
        local top=S.top(node)
        if top then
            if node:IsA("BasePart") and node.Transparency>=.95 then table.insert(legacy,node)
            else registered[top]=node end
        end
    end
    if retireLegacy then
        local count=0 for _ in pairs(registered) do count+=1 end
        for _,part in ipairs(tops) do if not registered[part] then count+=1 end end
        assert(count>=#legacy,"Not enough actual registered tables to replace all legacy markers. Register the rest first, or retire specific markers.")
    end
    waypoint("Before WCE stand registration")
    for _,part in ipairs(tops) do
        local node=registered[part]
        if not node then
            node=Instance.new("ObjectValue") node.Name=part.Parent:IsA("Model") and part.Parent.Name or part.Name
            node.Value=part node.Parent=folder
        end
        node:SetAttribute("WCE_StandType",kind)
        part:SetAttribute("WCE_StandType",kind)
        game:GetService("CollectionService"):AddTag(part,"WCE_DealerTable")
        print("[WCE Stand] "..kind.." linked to "..part:GetFullName())
    end
    if retireLegacy then
        for _,node in ipairs(legacy) do node:SetAttribute("WCE_StandDisabled",true) end
        print("[WCE Stand] Retired "..#legacy.." old invisible markers (preserved, not deleted).")
    end
    waypoint("Register WCE dealer tables")
    print("[WCE Stand] "..#tops.." table(s) registered. Tables remain in their original hierarchy.")
end
function S.retireSelectedLegacy()
    local folder,selected=edit()
    for _,node in ipairs(selected) do
        assert(node.Parent==folder and node:IsA("BasePart") and node.Transparency>=.95,
            "Select only old invisible standalone DealerStands markers.")
    end
    waypoint("Before retiring WCE stand markers")
    for _,node in ipairs(selected) do node:SetAttribute("WCE_StandDisabled",true) end
    waypoint("Retire WCE stand markers")
    print("[WCE Stand] Retired "..#selected.." selected markers.")
end
-- If the physical suitcase art lives beside (rather than inside) its pickup
-- marker, select the exact existing suitcase Model or BasePart once. Move it
-- to storage instead of leaving permanent copies littering the convention.
function S.useSelectedSuitcase()
    local _,selected=edit()
    assert(#selected>=1,"Select the existing suitcase Model(s) or BasePart(s).")
    for _,obj in ipairs(selected) do
        assert(obj:IsA("Model") or obj:IsA("BasePart"),"Select suitcase art, not a folder.")
        for _,other in ipairs(selected) do
            assert(obj==other or not obj:IsDescendantOf(other),"Don't select both a suitcase model and its child.")
        end
    end
    waypoint("Before storing WCE suitcases")
    local assets=folderAt(game:GetService("ServerStorage"),"WCEAssets")
    local f=folderAt(assets,"DealerRestock")
    local existing=f:FindFirstChild("Suitcase")
    local map=workspace:FindFirstChild("WCEMap")
    for index,obj in ipairs(selected) do
        local node=obj
        while node and node.Parent and node.Parent~=map do
            if node.Parent.Name=="MerchandiseSpawns" or node.Parent.Name=="HatSpawns" then
                local id=node:GetAttribute("ItemId")
                if type(id)=="string" then
                    obj:SetAttribute("ItemId",id)
                    obj:SetAttribute("PickupQuantity",node:GetAttribute("PickupQuantity"))
                end
                break
            end
            node=node.Parent
        end
        if not existing then obj.Name="Suitcase" existing=obj
        else obj.Name="SuitcaseSource_"..index.."_"..obj.Name end
        obj.Parent=f
    end
    waypoint("Store WCE suitcases")
    print("[WCE Stand] "..#selected.." original suitcase(s) stored in ServerStorage.WCEAssets.DealerRestock. First is the runtime visual template; all configured ItemIds are retained.")
end
return S