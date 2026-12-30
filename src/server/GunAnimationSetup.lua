-- WCE v1.1.17 | Import published stock clips, never animate a rig ourselves.
-- No third-party code is executed or copied into the game.
local S={}
local SS=game:GetService("ServerStorage")
local Run=game:GetService("RunService")
local roles={"Hold","Fire","Reload"}
local packs={
    {Id=16144700088,Rig="R6",Musket=true}, -- Musket Animation r6
    {Id=5614210554,Musket=true}, -- Musket; rig verified from clips or source rig
    {Id=83731641911572,Rig="R6"}, -- R6 gun animations (hold/fire only)
}
local function edit() assert(Run:IsStudio() and not Run:IsRunning(),"Run in Studio Edit mode.") end
local function folder(parent,name)
    local f=parent:FindFirstChild(name)
    if not f then f=Instance.new("Folder") f.Name=name f.Parent=parent end
    assert(f:IsA("Folder"),name.." must be a Folder")
    return f
end
local function idOf(a)
    return a and a:IsA("Animation") and a.AnimationId:match("^rbxassetid://([1-9]%d*)$")
end
function S.role(name)
    name=name:lower():gsub("[^%w]","")
    if name:find("reload",1,true) or name:find("loading",1,true) or name=="load" then return "Reload" end
    if name:find("recoil",1,true) or name:find("shoot",1,true) or name:find("fire",1,true) then return "Fire" end
    if name:find("hold",1,true) or name:find("aim",1,true) or name:find("idle",1,true) then return "Hold" end
end
function S.setup()
    edit()
    local f=folder(folder(SS,"WCEAssets"),"GunAnimations")
    for _,rig in ipairs({"R6","R15"}) do
        for _,role in ipairs(roles) do
            local key=rig..role
            if not f:FindFirstChild(key) then
                local a=Instance.new("Animation") a.Name=key a.Parent=f
            end
        end
    end
    return f
end
local function rigOf(clip,pack)
    local node=clip
    while node do
        local name=node.Name:lower()
        if name:find("r15",1,true) then return "R15" end
        if name:find("r6",1,true) then return "R6" end
        if node:IsA("Model") then
            local h=node:FindFirstChildOfClass("Humanoid")
            if h then return h.RigType.Name end
        end
        node=node.Parent
    end
    -- Inspect the original keyframed poses, if accessible. Never guess a rig
    -- for an unidentified generic animation from a mixed-rig package.
    local source=clip
    if clip:IsA("Animation") then
        local ok,result=pcall(function()
            return game:GetService("AnimationClipProvider"):GetAnimationClipAsync(clip.AnimationId)
        end)
        if ok and result then source=result end
    end
    local rig
    for _,o in ipairs(source:GetDescendants()) do
        if o:IsA("Pose") then
            if o.Name=="UpperTorso" or o.Name=="RightUpperArm" then rig="R15" break end
            if o.Name=="Torso" or o.Name=="Right Arm" then rig="R6" end
        end
    end
    if source~=clip then source:Destroy() end
    return rig or pack.Rig
end
local function status(f)
    local count=0
    for _,rig in ipairs({"R6","R15"}) do
        for _,role in ipairs(roles) do
            local key=rig..role local a=f:FindFirstChild(key)
            if idOf(a) then count+=1 print("[WCE Gun Clips] "..key.." = "..a.AnimationId)
            else warn("[WCE Gun Clips] "..key.." missing; use a published stock "..role.." clip for "..rig..".") end
        end
    end
    return count
end
local function collect(roots,pack,f)
    local candidates={}
    for _,root in ipairs(roots) do
        local nodes={root}
        for _,o in ipairs(root:GetDescendants()) do table.insert(nodes,o) end
        for _,o in ipairs(nodes) do
            if o:IsA("Animation") or o:IsA("KeyframeSequence") then table.insert(candidates,o) end
        end
    end
    -- Named published Animation instances first. Unpublished sequences are
    -- kept for the creator to publish via Animation Editor, not faked as IDs.
    table.sort(candidates,function(a,b)
        if a.ClassName~=b.ClassName then return a:IsA("Animation") end
        return a.Name<b.Name
    end)
    for _,clip in ipairs(candidates) do
        local role=S.role(clip.Name)
        if role and (role~="Reload" or pack.Musket) then
            local rig=rigOf(clip,pack)
            local key=rig and rig..role
            local slot=key and f:FindFirstChild(key)
            if slot and slot:IsA("Animation") and not idOf(slot) then
                if idOf(clip) then
                    local fetched=false
                    local ok=pcall(function()
                        game:GetService("ContentProvider"):PreloadAsync({clip},function(_,result)
                            if result==Enum.AssetFetchStatus.Success then fetched=true end
                        end)
                    end)
                    if ok and fetched then
                        slot.AnimationId=clip.AnimationId
                        slot:SetAttribute("WCE_SourceAssetId",pack.Id)
                        slot:SetAttribute("WCE_SourceClip",clip.Name)
                        print("[WCE Gun Clips] Imported "..key.." from "..pack.Id.." ("..clip.Name..")")
                    else warn("[WCE Gun Clips] Published clip inaccessible: "..clip.AnimationId.." ("..clip.Name..")") end
                elseif clip:IsA("KeyframeSequence") then
                    local review=folder(f,"UnpublishedStockClips")
                    local n=key.."_"..pack.Id
                    if not review:FindFirstChild(n) then
                        local copy=clip:Clone()
                        if copy then
                            -- Keyframes, poses and markers only; no arbitrary scripts.
                            for _,o in ipairs(copy:GetDescendants()) do
                                if not (o:IsA("Keyframe") or o:IsA("Pose") or o:IsA("KeyframeMarker")) then o:Destroy() end
                            end
                            copy.Name=n copy.Parent=review
                            warn("[WCE Gun Clips] "..key.." has an unpublished source. Publish with Animation Editor, then fill "..slot:GetFullName()..".AnimationId")
                        end
                    end
                end
            end
        end
    end
end
function S.import()
    local f=S.setup()
    for _,pack in ipairs(packs) do
        if idOf(f.R6Hold) and idOf(f.R6Fire) and idOf(f.R6Reload) and idOf(f.R15Hold) and idOf(f.R15Fire) and idOf(f.R15Reload) then break end
        for _,get in ipairs({
            function() return game:GetObjects("rbxassetid://"..pack.Id) end,
            function() return {game:GetService("AssetService"):LoadAssetAsync(pack.Id)} end,
            function() return {game:GetService("InsertService"):LoadAsset(pack.Id)} end,
        }) do
            local ok,roots=pcall(get)
            if ok and type(roots)=="table" and #roots>0 then
                local good,err=pcall(collect,roots,pack,f)
                for _,o in ipairs(roots) do o:Destroy() end
                if not good then warn("[WCE Gun Clips] "..tostring(err)) end
                break -- successful download; do not fetch the same model three times
            end
        end
    end
    return status(f)
end
function S.useSelected(rig)
    edit()
    assert(rig=="R6" or rig=="R15","Specify the original animation rig R6/R15")
    local f=S.setup()
    local selected=game:GetService("Selection"):Get()
    assert(#selected>0,"Select an actual stock musket animation pack or named clips.")
    collect(selected,{Id=0,Rig=rig,Musket=true},f)
    return status(f)
end
return S
