-- v1.1.7 | Creator Store 5352156968 art + existing WCE attendance data.
-- Never run third-party embedded Lua or create a second playtime data store.
local Players=game:GetService("Players")
local RunService=game:GetService("RunService")
local U=require(script.Parent.Util)
local A={AssetId=5352156968}
local V=Vector3.new
local function folder(parent,name)
    local f=parent:FindFirstChild(name)
    if not f then f=Instance.new("Folder") f.Name=name f.Parent=parent end
    assert(f:IsA("Folder"),name.." must be a Folder") return f
end
local function isText(o)
    return o and (o:IsA("TextLabel") or o:IsA("TextButton"))
end
local function isImage(o)
    return o and (o:IsA("ImageLabel") or o:IsA("ImageButton"))
end
local function rows(gui)
    local names=gui:FindFirstChild("Names",true)
    local scores=gui:FindFirstChild("Score",true)
    local photos=gui:FindFirstChild("Photos",true)
    if not (names and scores and photos) then return nil end
    local r={}
    for i=1,10 do
        local name=names:FindFirstChild("Name"..i,true)
        local score=scores:FindFirstChild("Score"..i,true)
        local photo=photos:FindFirstChild("Photo"..i,true)
        if isText(name) and isText(score) and isImage(photo) then
            r[i]={Name=name,Score=score,Photo=photo}
        else break end
    end
    return #r>0 and r or nil
end
local function screen(model)
    local preferred=model:FindFirstChild("ScoreBlock",true)
    local firstGui,part
    for _,x in ipairs(model:GetDescendants()) do
        if x:IsA("SurfaceGui") then
            local p=x.Adornee or x.Parent
            if p and p:IsA("BasePart") and p:IsDescendantOf(model) then
                if rows(x) then return p,x end
                if not firstGui then firstGui=x part=p end
            end
        end
    end
    return preferred and preferred:IsA("BasePart") and preferred or part,firstGui
end
local function sanitize(model)
    local stripped=0
    for _,x in ipairs(model:GetDescendants()) do
        if x:IsA("LuaSourceContainer") or x:IsA("Sound") or x:IsA("RemoteEvent") or x:IsA("RemoteFunction")
            or x:IsA("BindableEvent") or x:IsA("BindableFunction") or x:IsA("ProximityPrompt")
            or x:IsA("ClickDetector") or x:IsA("PackageLink") then
            x:Destroy() stripped+=1
        elseif x:IsA("BasePart") then
            x.Anchored=true
        elseif x:IsA("Humanoid") and x.Parent:IsA("Model") then
            x.Parent:SetAttribute("WCE_VisualActor",true)
            x.DisplayDistanceType=Enum.HumanoidDisplayDistanceType.None
        end
    end
    return stripped
end
local function editOnly()
    assert(RunService:IsStudio() and not RunService:IsRunning(),"Run leaderboard setup in Studio Edit mode, not Play")
end
function A.register(model)
    editOnly()
    assert(model and model:IsA("Model"),"Select the imported exact leaderboard model")
    assert(screen(model),"No display surface / ScoreBlock found in the selected leaderboard")
    local n=sanitize(model)
    local base=folder(workspace,"WCEMap")
    local boards=folder(base,"TimeBoards")
    model.Name="TimePlayedLeaderboard"
    model:SetAttribute("BoardType","Global")
    model:SetAttribute("WCE_TimeBoardAssetId",A.AssetId)
    model.Parent=boards
    print("[WCE Time Board] "..model:GetFullName().." configured; removed "..n.." bundled behaviors; existing WCE attendance data will drive it.")
    return model
end
local function import()
    local attempts={
        function() return game:GetObjects("rbxassetid://"..A.AssetId) end,
        function() return {game:GetService("AssetService"):LoadAssetAsync(A.AssetId)} end,
        function() return {game:GetService("InsertService"):LoadAsset(A.AssetId)} end,
    }
    for _,load in ipairs(attempts) do
        local ok,objects=pcall(load)
        if ok and type(objects)=="table" and #objects>0 then
            local model
            if #objects==1 and objects[1]:IsA("Model") then model=objects[1]
            else
                model=Instance.new("Model")
                for _,x in ipairs(objects) do x.Parent=model end
            end
            if screen(model) then sanitize(model) return model end
            model:Destroy()
        end
    end
    return nil
end
local function placeNearSpawn(model)
    local spawn=workspace:FindFirstChildWhichIsA("SpawnLocation",true)
    if not spawn then return false end
    local original=model:GetPivot()
    local part,gui=screen(model)
    local face=gui and gui.Face or Enum.NormalId.Front
    local front=part.CFrame:VectorToWorldSpace(Vector3.FromNormalId(face))
    local _,dim=model:GetBoundingBox()
    if dim.Magnitude>100 then return false end
    local radius=math.max(dim.X,dim.Z)/2+math.max(spawn.Size.X,spawn.Size.Z)/2+5
    local ray=RaycastParams.new() ray.FilterType=Enum.RaycastFilterType.Exclude ray.FilterDescendantsInstances={spawn}
    ray.RespectCanCollide=true
    local overlap=OverlapParams.new() overlap.FilterType=Enum.RaycastFilterType.Exclude overlap.FilterDescendantsInstances={spawn}
    overlap.RespectCanCollide=true
    for _,extra in ipairs({0,6,12,18}) do
        for _,dir in ipairs({V(0,0,-1),V(1,0,0),V(-1,0,0),V(0,0,1),V(1,0,1).Unit,V(-1,0,1).Unit}) do
            local p=spawn.Position+dir*(radius+extra)
            local hit=workspace:Raycast(p+V(0,4,0),V(0,-10,0),ray)
            if hit and hit.Normal.Y>=.8 then
                local toward=-dir
                local yaw=math.atan2(-toward.X,-toward.Z)-math.atan2(-front.X,-front.Z)
                model:PivotTo(CFrame.new(p)*CFrame.Angles(0,yaw,0)*original.Rotation)
                local box,size=model:GetBoundingBox()
                local target=V(hit.Position.X,hit.Position.Y+size.Y/2+.08,hit.Position.Z)
                model:PivotTo(model:GetPivot()+(target-box.Position))
                box,size=model:GetBoundingBox()
                local clear=true
                for _,block in ipairs(workspace:GetPartBoundsInBox(box,V(math.max(.1,size.X-.15),math.max(.1,size.Y-.2),math.max(.1,size.Z-.15)),overlap)) do
                    if block.CanCollide then clear=false break end
                end
                if clear then return true end
            end
        end
    end
    model:PivotTo(original)
    return false
end
function A.install()
    editOnly()
    local base=folder(workspace,"WCEMap")
    local boards=folder(base,"TimeBoards")
    for _,model in ipairs(boards:GetChildren()) do
        if model:IsA("Model") and model:GetAttribute("WCE_TimeBoardAssetId")==A.AssetId then
            print("[WCE Time Board] Existing creator-store board retained at "..model:GetFullName())
            return model
        end
    end
    local model=import()
    if not model then
        U.warn("Could not load exact Time Played Leaderboard 5352156968. Insert that asset via Studio Toolbox, position/select its Model, then run WorldSetup.useSelectedLeaderboard().")
        return nil
    end
    if not placeNearSpawn(model) then
        -- Never insert a huge board through a wall or into the spawn path.
        model:Destroy()
        U.warn("No clear automatic site near SpawnLocation. Insert the exact leaderboard via Toolbox, place it yourself, and use WorldSetup.useSelectedLeaderboard().")
        return nil
    end
    return A.register(model)
end
local function fallback(part,face)
    local old=part:FindFirstChild("WCE_ThumbnailBoard")
    if old then old:Destroy() end
    local gui=Instance.new("SurfaceGui") gui.Name="WCE_ThumbnailBoard" gui.Face=face
    gui.SizingMode=Enum.SurfaceGuiSizingMode.PixelsPerStud gui.PixelsPerStud=55
    gui.LightInfluence=0 gui.MaxDistance=125 gui.Parent=part
    local frame=Instance.new("Frame") frame.Size=UDim2.fromScale(1,1)
    frame.BackgroundColor3=Color3.fromRGB(30,33,40) frame.BorderSizePixel=0 frame.Parent=gui
    local function label(pos,size,txt)
        local l=Instance.new("TextLabel") l.Position=pos l.Size=size l.BackgroundTransparency=1
        l.TextColor3=Color3.fromRGB(230,230,255) l.TextScaled=true l.Font=Enum.Font.GothamMedium
        l.Text=txt l.Parent=frame return l
    end
    local title=label(UDim2.fromScale(.02,.015),UDim2.fromScale(.96,.09),"MOST TIME PLAYED")
    title.Font=Enum.Font.GothamBold
    local r={}
    for i=1,10 do
        local y=.12+(i-1)*.087
        local rank=label(UDim2.fromScale(.02,y),UDim2.fromScale(.06,.08),tostring(i))
        local pic=Instance.new("ImageLabel") pic.Position=UDim2.fromScale(.10,y)
        pic.Size=UDim2.fromScale(.09,.08) pic.ScaleType=Enum.ScaleType.Fit pic.BackgroundTransparency=1 pic.Parent=frame
        local name=label(UDim2.fromScale(.21,y),UDim2.fromScale(.46,.08),"")
        name.TextXAlignment=Enum.TextXAlignment.Left name.TextTruncate=Enum.TextTruncate.AtEnd
        local score=label(UDim2.fromScale(.69,y),UDim2.fromScale(.28,.08),"")
        score.TextXAlignment=Enum.TextXAlignment.Right
        r[i]={Name=name,Score=score,Photo=pic,Rank=rank}
    end
    return gui,r
end
-- Preserve the pedestal and its facing; the old dummy is only a marker.
-- Feet, not hats/accessories, determine the placement height.
local function footY(model,root)
    local bottom
    for _,name in ipairs({"LeftFoot","RightFoot","Left Leg","Right Leg","LeftLowerLeg","RightLowerLeg"}) do
        local p=model:FindFirstChild(name)
        if p and p:IsA("BasePart") then
            local radius=(math.abs(p.CFrame.RightVector.Y)*p.Size.X+math.abs(p.CFrame.UpVector.Y)*p.Size.Y+math.abs(p.CFrame.LookVector.Y)*p.Size.Z)/2
            local y=p.Position.Y-radius
            bottom=bottom and math.min(bottom,y) or y
        end
    end
    return bottom or root.Position.Y-3
end
local function pedestal(first)
    if not first then return nil end
    local hum=first:FindFirstChildWhichIsA("Humanoid",true)
    first=hum and hum.Parent
    if not first or not first:IsA("Model") then return nil end
    local root=first:FindFirstChild("HumanoidRootPart")
    if not root or not root:IsA("BasePart") then return nil end
    local pos,rot=root.Position,root.CFrame.Rotation
    local floor=footY(first,root)
    first:SetAttribute("WCE_VisualActor",true)
    for _,p in ipairs(first:GetDescendants()) do
        if p:IsA("BasePart") then p.Transparency=1 p.CanCollide=false p.CanQuery=false p.CanTouch=false
        elseif p:IsA("Decal") or p:IsA("Texture") then p.Transparency=1
        elseif p:IsA("BillboardGui") or p:IsA("SurfaceGui") then p.Enabled=false
        elseif p:IsA("Humanoid") then p.DisplayDistanceType=Enum.HumanoidDisplayDistanceType.None end
    end
    return {Position=pos,Rotation=rot,Floor=floor}
end
function A.updateAvatar(board,id)
    board.TopWanted=id
    if board.TopAvatar and (board.TopId~=id or not board.TopAvatar.Parent) then
        board.TopAvatar:Destroy() board.TopAvatar=nil board.TopId=nil
    end
    if not board.Pedestal or not id or id<=0 or board.TopId==id or board.TopBusy or os.clock()<(board.TopRetry or 0) then return end
    board.TopBusy=true
    task.spawn(function()
        local avatar
        local ok,err=pcall(function()
            avatar=Players:CreateHumanoidModelFromUserIdAsync(id)
            assert(avatar and avatar:IsA("Model"),"avatar service did not return a model")
            if board.TopWanted~=id or not board.Model.Parent then return end
            local hum=avatar:FindFirstChildOfClass("Humanoid")
            local root=avatar:FindFirstChild("HumanoidRootPart")
            assert(hum and root and root:IsA("BasePart"),"incomplete ranked avatar")
            avatar.Name="WCE_FirstPlaceAvatar"
            avatar:SetAttribute("WCE_VisualActor",true)
            avatar:SetAttribute("WCE_DisableIdentity",true)
            avatar:SetAttribute("WCE_RankedUserId",id)
            hum.DisplayDistanceType=Enum.HumanoidDisplayDistanceType.None
            for _,o in ipairs(avatar:GetDescendants()) do
                if o:IsA("LuaSourceContainer") or o:IsA("BillboardGui") or o:IsA("ProximityPrompt") or o:IsA("ClickDetector") then o:Destroy()
                elseif o:IsA("BasePart") then o.CanCollide=false o.CanTouch=false o.CanQuery=false o.Anchored=o==root end
            end
            local p=board.Pedestal
            local height=root.Position.Y-footY(avatar,root)
            local goal=CFrame.new(p.Position.X,p.Floor+height,p.Position.Z)*p.Rotation
            avatar:PivotTo(goal*root.CFrame:ToObjectSpace(avatar:GetPivot()))
            avatar.Parent=board.Model
            board.TopAvatar=avatar board.TopId=id avatar=nil
        end)
        if avatar then avatar:Destroy() end
        if not ok then
            board.TopRetry=os.clock()+20
            U.warn("Ranked avatar load failed; the mannequin stays hidden: "..tostring(err))
        else board.TopRetry=0 end
        board.TopBusy=false
    end)
end
function A.bind(model)
    if not model:IsA("Model") or model:GetAttribute("WCE_TimeBoardAssetId")~=A.AssetId then return nil end
    local part,original=screen(model)
    if not part then return nil end
    local sets={}
    for _,g in ipairs(model:GetDescendants()) do
        if g:IsA("SurfaceGui") then
            local r=rows(g)
            if r then g.Enabled=true g.MaxDistance=125 table.insert(sets,r)
            elseif g.Parent==part or g.Name=="Timer" or g.Name=="NoDataFound" or g.Name=="NoAPIServices" then g.Enabled=false end
        end
    end
    if #sets==0 then
        local _,r=fallback(part,original and original.Face or Enum.NormalId.Front)
        sets[1]=r
    end
    local first=model:FindFirstChild("First Place Avatar",true)
    local plinth=pedestal(first)
    return {Kind=model:GetAttribute("BoardType") or "Global",Part=part,Model=model,Rows=sets,Pedestal=plinth,Thumbs={}}
end
local function thumbnail(board,id)
    if id<=0 then return "" end -- synthetic Studio test user
    local cache=board.Thumbs
    local old=cache[id]
    local now=os.clock()
    if old and (old.Image or old.Retry>now) then return old.Image or "" end
    if not old then
        local n=0 for _ in pairs(cache) do n+=1 end
        if n>=128 then board.Thumbs={} cache=board.Thumbs end
    end
    local entry={Retry=now+30} cache[id]=entry
    task.spawn(function()
        local ok,url,ready=pcall(function()
            return Players:GetUserThumbnailAsync(id,Enum.ThumbnailType.HeadShot,Enum.ThumbnailSize.Size150x150)
        end)
        if ok and ready and type(url)=="string" then entry.Image=url end
    end)
    return ""
end
function A.render(board,list,formatTime)
    for _,set in ipairs(board.Rows) do
        for i,row in ipairs(set) do
            local e=list[i]
            row.Name.Text=e and e.Name or ""
            row.Score.Text=e and formatTime(e.Seconds) or ""
            row.Photo.Image=e and thumbnail(board,e.Id) or ""
            if row.Rank then row.Rank.Visible=e~=nil end
            row.Photo.Visible=e~=nil
        end
    end
    local leader=list[1]
    A.updateAvatar(board,leader and leader.Id)
end
return A
