-- WCE native adapter for the builder's Original Vending Machine.
-- Original Vend/Script credited cupcakescankill: rotate Spring around Z,
-- advance Chips1..3 along Shelf.LookVector, release the front chip and
-- let the original bottom/conveyor geometry deliver it. The legacy free
-- Tool grant is deliberately replaced by the WCE checkout/collection ledger.
local RunService=game:GetService("RunService")
local U=require(script.Parent.Util)
local M=require(script.Parent.MachineMechanics)
local N={}
N.Codes={"1A","1B","1C","2A","2B","2C","3A","3B","3C"}
N.Items={"rochip_classic","rochip_bbq","rochip_cheddar","rochip_nacho","rochip_ranch","rochip_hot","robar_chocolate","robar_caramel","robar_pb"}
local function part(p,name)
    local o=p and p:FindFirstChild(name)
    return o and o:IsA("BasePart") and o or nil
end
local function play(p,name)
    local s=p and p:FindFirstChild(name)
    if s and s:IsA("Sound") then s:Play() end
end
function N.inspect(art)
    if art:GetAttribute("WCE_NativeVending")~=true then return nil end
    local body,rows,keypad=art:FindFirstChild("Body"),art:FindFirstChild("Rows"),art:FindFirstChild("Keypad")
    local buttons=keypad and keypad:FindFirstChild("Buttons")
    local keys=buttons and buttons:FindFirstChild("Keys")
    local screen=part(keypad,"Screen")
    local gui=screen and screen:FindFirstChildWhichIsA("SurfaceGui")
    local text=gui and gui:FindFirstChildWhichIsA("TextLabel")
    local bottom,glass=part(body,"Bottom"),part(body,"Glass")
    local delivery=part(art,"Delivery")
    if not rows or not keys or not text or not bottom or not glass or not delivery then return nil end
    local n={Lanes={},Buttons={},Text=text,Screen=screen,Bottom=bottom,Glass=glass,Delivery=delivery,Slots={},Units={}}
    for _,code in ipairs(N.Codes) do
        local row=rows:FindFirstChild("Row "..code:sub(1,1))
        local col=row and row:FindFirstChild(code:sub(2,2))
        local shelf,spring=part(row,"Shelf"),part(col,"Spring")
        local labels=shelf and shelf:FindFirstChildWhichIsA("SurfaceGui")
        local label=labels and labels:FindFirstChild(code)
        local stock=col and col:FindFirstChild("Snacks")
        local marks={}
        for j=1,3 do marks[j]=spring and spring:FindFirstChild("WCE_Stock"..j) end
        if not shelf or not spring or not label or not label:IsA("TextLabel") or not stock
            or not marks[1] or not marks[2] or not marks[3] then return nil end
        for _,mark in ipairs(marks) do if not mark:IsA("Attachment") then return nil end end
        n.Lanes[code]={Shelf=shelf,Spring=spring,Label=label,Stock=stock,Marks=marks,Rest=spring.CFrame}
    end
    for _,key in ipairs({"1","2","3","A","B","C","Enter","Cancel"}) do
        local button=part((key=="Enter" or key=="Cancel") and buttons or keys,key)
        local detector=button and button:FindFirstChildWhichIsA("ClickDetector")
        if not detector then return nil end
        n.Buttons[key]=button
    end
    return n
end
-- Stable physical product numbers: preserve a lane until its listing is removed.
function N.assign(old,listings,order)
    local result,used={},{}
    for _,code in ipairs(N.Codes) do
        local id=old[code]
        if id and listings[id] and not used[id] then result[code]=id used[id]=true end
    end
    local remaining={}
    for _,id in ipairs(order or {}) do
        if listings[id] and not used[id] then table.insert(remaining,id) used[id]=true end
    end
    local tail={}
    for id in pairs(listings) do if not used[id] then table.insert(tail,id) end end
    table.sort(tail)
    for _,id in ipairs(tail) do table.insert(remaining,id) end
    local at=1
    for _,code in ipairs(N.Codes) do
        if not result[code] then result[code]=remaining[at] at+=1 end
    end
    return result
end
function N.fit(template)
    if not template then return nil end
    local size=template:IsA("Model") and template:GetExtentsSize() or template.Size
    -- No miniaturizing products. Check the ORIGINAL spring lanes and shelf
    -- clearance. Larger-depth compact items use one visible unit + reserve.
    local function fit(x,z) return x<=.94 and size.Y<=1.08 and z<=.84 end
    if fit(size.X,size.Z) then return 0,size end
    if fit(size.Z,size.X) then return math.pi/2,Vector3.new(size.Z,size.Y,size.X) end
end
function N.code(key,input)
    if key:match("^[123]$") then return key end
    if key:match("^[ABC]$") and input and input:match("^[123]$") then return input..key end
    return nil
end
function N.idle(m,brand)
    if not m.Native or m.Native.Input or m.Vend then return end
    m.Native.Text.Text=brand
end
function N.refresh(m,r,c,brand)
    local n=m.Native
    if not n or m.Vend then return end
    n.Slots=N.assign(n.Slots,r.Listings,m.Site.Preset and m.Site.Preset.Order or N.Items)
    for _,code in ipairs(N.Codes) do
        local id=n.Slots[code]
        local line=id and r.Listings[id]
        local template=line and M.source(c.Items[id],id)
        local angle,size=N.fit(template)
        local lane=n.Lanes[code]
        lane.Label.Text=code..(line and (" $"..line.Price) or " —")
        local sig=id and (id..":"..line.Stock..":"..tostring(angle)..":"..tostring(template)) or ""
        if not angle then sig="" end
        if lane.Signature~=sig then
            lane.Signature=sig
            for _,o in ipairs(lane.Stock:GetChildren()) do o:Destroy() end
            n.Units[code]={}
            if line and angle then
                local count=math.min(line.Stock,size.Z<=.49 and 3 or 1)
                for j=1,count do
                    local mark=lane.Marks[j].WorldCFrame
                    local y=lane.Shelf.Position.Y+lane.Shelf.Size.Y/2+size.Y/2
                    local cf=CFrame.new(mark.Position.X,y,mark.Position.Z)*mark.Rotation
                    local art=M.clone(template,lane.Stock,cf*CFrame.Angles(0,angle,0))
                    if art then table.insert(n.Units[code],{Art=art,Size=size,Frame=cf}) end
                end
            end
        end
    end
    N.idle(m,brand)
end
-- Derive the approach from the actual tray and shelf direction after a
-- cabinet is positioned; no map-specific waypoint or extra scene part.
function N.stockedCode(m,id)
    for _,code in ipairs(N.Codes) do
        local units=m.Native.Units[code]
        if m.Native.Slots[code]==id and units and units[1] and units[1].Art.Parent then return code end
    end
end
function N.approach(m)
    local n=m.Native
    local front=n.Lanes["1A"].Shelf.CFrame.LookVector
    local p=n.Delivery.Position
    return Vector3.new(p.X,m.Site.Part.Position.Y,p.Z)+Vector3.new(front.X,0,front.Z)*3
end
function N.selectNPC(m,code,price)
    play(m.Native.Screen,"Sound")
    m.Native.Text.Text=code.." $"..price
end
function N.bind(m,owner,checkout)
    local n=m.Native
    for key,p in pairs(n.Buttons) do
        local cd=p:FindFirstChildWhichIsA("ClickDetector")
        cd.MaxActivationDistance=12
        cd.MouseClick:Connect(function(player)
            if m.Site.Current~=m or m.Vend or m.Busy or not U.canInteract(player,p,12) then return end
            local root=U.root(player)
            local f=n.Lanes["1A"].Shelf.CFrame.LookVector
            if not root or (root.Position-p.Position):Dot(f)<-0.5 then return end
            local t=workspace:GetServerTimeNow()
            local input=n.Input
            if input and (t>input.Expires or not input.Player.Parent) then input=nil n.Input=nil end
            if input and (input.Player~=player or t-input.Last<.12) then return end
            if not input then input={Player=player,Code="",Last=0} n.Input=input end
            input.Expires=t+12 input.Last=t
            play(n.Screen,"Sound")
            if key=="Cancel" then n.Input=nil n.Text.Text="Cancelled" return end
            if key=="Enter" then
                local code,id,price=input.Code,input.Id,input.Price
                n.Input=nil
                if id and price then checkout(player,m,code,id,price,p) else n.Text.Text="Select 1A–3C" end
                return
            end
            local code=N.code(key,input.Code)
            if not code then n.Text.Text="Row first" return end
            input.Code=code input.Id=nil input.Price=nil
            local r=owner:record(m)
            local id=n.Slots[code]
            local line=r and id and r.Listings[id]
            if #code==2 then
                if line and line.Stock>0 and n.Units[code] and #n.Units[code]>0 then
                    input.Id=id input.Price=line.Price n.Text.Text=code.." $"..line.Price
                else n.Text.Text=code.." EMPTY" end
            else n.Text.Text=code end
        end)
    end
    -- Reproduce the original two anchored conveyor vectors, using assembly
    -- velocity instead of the legacy deprecated Part.Velocity property.
    n.Bottom.AssemblyLinearVelocity=n.Bottom.CFrame.LookVector*10
    local body=m.Art:FindFirstChild("Body")
    for _,p in ipairs(body:GetChildren()) do
        if p:IsA("BasePart") and p:GetAttribute("WCE_OriginalReverseConveyor")==true then
            p.AssemblyLinearVelocity=p.CFrame.LookVector*-10
        end
    end
end
local function physical(u,folder)
    local art=u.Art
    local root
    if art:IsA("BasePart") then root=art else
        local cf,size=art:GetBoundingBox()
        root=Instance.new("Part") root.Name="WCE_VendedProductCollider"
        root.Size=size root.CFrame=cf root.Transparency=1 root.Anchored=true root.Parent=art
        for _,p in ipairs(art:GetDescendants()) do
            if p:IsA("BasePart") and p~=root then
                p.Massless=true p.CanCollide=false p.CanTouch=false
                local weld=Instance.new("WeldConstraint") weld.Part0=root weld.Part1=p weld.Parent=root
                p.Anchored=false
            end
        end
    end
    art.Parent=folder
    root.CanCollide=true root.CanTouch=true root.CanQuery=true root.Anchored=false
    pcall(root.SetNetworkOwner,root,nil)
    return root
end
function N.vend(m,code,attempt,alive,landed)
    local n,lane=m.Native,m.Native.Lanes[code]
    local units=n.Units[code]
    if not lane or not units or not units[1] then return false end
    local spring=lane.Spring
    local starting={}
    for i,u in ipairs(units) do starting[i]=u.Art:GetPivot() end
    play(n.Glass,"Vend")
    n.Text.Text="Dispensing "..code
    -- Preserve the original coil rotation and 0.6-stud displacement. One
    -- bounded Heartbeat connection, not a new thread per chip or animation.
    local duration=.85
    local elapsed=0
    local travel=math.max(.6,units[1].Size.Z/2+.36)
    while elapsed<duration and alive() do
        elapsed+=RunService.Heartbeat:Wait()
        if not alive() then break end
        local alpha=math.min(elapsed/duration,1)
        spring.CFrame=lane.Rest*CFrame.Angles(0,0,alpha*2*math.pi)
        for i,u in ipairs(units) do
            if u.Art.Parent then u.Art:PivotTo(starting[i]+lane.Shelf.CFrame.LookVector*(travel*alpha)) end
        end
    end
    if spring.Parent then spring.CFrame=lane.Rest end
    if not alive() then return false end
    local first=units[1]
    attempt.Art=first.Art
    local root=physical(first,m.Art)
    attempt.Root=root
    -- Do not tween the product to the collection point. Let the original
    -- glass, shelf lip, gravity and moving Bottom actually deliver it.
    local arrived=false
    local function reach()
        if arrived or not alive() then return end
        arrived=true play(n.Bottom,"Hit") n.Text.Text="Collect item" landed(root)
    end
    local touch=root.Touched:Connect(function(p) if p==n.Bottom then reach() end end)
    attempt.Touch=touch
    while alive() and root.Parent and not arrived do
        -- Contact can be missed for a fast object; check actual tray geometry.
        local q=n.Bottom.CFrame:PointToObjectSpace(root.Position)
        if math.abs(q.X)<=n.Bottom.Size.X/2+.2 and math.abs(q.Z)<=n.Bottom.Size.Z/2+.2
            and q.Y>=-n.Bottom.Size.Y/2 and q.Y<=n.Bottom.Size.Y/2+root.Size.Magnitude*.5+.12 then reach() break end
        task.wait(.10)
    end
    touch:Disconnect() attempt.Touch=nil
    return arrived
end
function N.reset(m,code)
    local n=m.Native
    if not n then return end
    n.Input=nil
    local lane=n.Lanes[code]
    if lane then
        lane.Signature=nil
        if lane.Spring.Parent then lane.Spring.CFrame=lane.Rest end
    end
end
return N
