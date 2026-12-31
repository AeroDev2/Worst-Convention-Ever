-- v1.1.19 | Studio Edit-only. Imported models remain movable map instances.
-- No third-party Lua, embedded audio, or other behavior is ever executed.
local Run=game:GetService("RunService")
local Tags=game:GetService("CollectionService")
local Art=require(script.Parent.ExactAssets)
local Config=require(game:GetService("ReplicatedStorage").WCE.Config)
local S={}
local V=Vector3.new
local slots={
    {Key="Dealers",Name="Dealer Den • Arcade Funk",Asset=470594308,Region="Dealers",Volume=.70},
    {Key="Panel",Name="Panel Room 1 • House",Asset=470594308,Region="Panel1",Volume=.40},
    {Key="Lounge",Name="Panel Room 2 • Lounge Jazz",Asset=11644532503,Region="Panel2",Volume=.65},
}
local function edit() assert(Run:IsStudio() and not Run:IsRunning(),"Stop Play; use the Studio Edit Command Bar.") end
local function folder(parent,name)
    local f=parent:FindFirstChild(name)
    if not f then f=Instance.new("Folder") f.Name=name f.Parent=parent end
    assert(f:IsA("Folder"),name.." must be a Folder")
    return f
end
local function findSlot(key)
    for _,s in ipairs(slots) do if s.Key==key then return s end end
end
local function existing(key)
    for _,m in ipairs(Tags:GetTagged("WCE_MusicSpeaker")) do
        if m:IsDescendantOf(workspace) and m:GetAttribute("WCE_MusicKey")==key then return m end
    end
end
local function soundId(id)
    if type(id)=="number" and id>=1 and id%1==0 then return "rbxassetid://"..string.format("%.0f",id) end
    if type(id)=="string" then
        if id:match("^[1-9]%d*$") then return "rbxassetid://"..id end
        if id:match("^rbxassetid://[1-9]%d*$") then return id end
    end
end
local function visible(model)
    local best,score
    for _,o in ipairs(model:GetDescendants()) do
        if o:IsA("BasePart") and o.Transparency<.95 then
            local n=o.Size.X*o.Size.Y*o.Size.Z
            if not best or n>score then best,score=o,n end
        end
    end
    return best
end
local function configure(model,s,id)
    local body=assert(visible(model),"No visible speaker geometry")
    local emitter=model:FindFirstChild("WCE_SpeakerEmitter",true)
    if not emitter then
        emitter=Instance.new("Attachment") emitter.Name="WCE_SpeakerEmitter"
        emitter.Position=V(0,math.min(body.Size.Y*.25,.7),0) emitter.Parent=body
    end
    assert(emitter:IsA("Attachment") and emitter.Parent:IsA("BasePart"),"Invalid speaker attachment")
    local sound=emitter:FindFirstChild("WCE_Track")
    if not sound then
        sound=Instance.new("Sound") sound.Name="WCE_Track"
        sound.Volume=s.Volume or Config.Music.DefaultVolume sound.RollOffMinDistance=Config.Music.MinDistance
        sound.RollOffMaxDistance=Config.Music.MaxDistance sound.Looped=true
        sound.Parent=emitter
    end
    assert(sound:IsA("Sound"),"WCE_Track must be a Sound")
    local asset=soundId(id)
    if asset then sound.SoundId=asset end
    sound.Playing=false
    model:SetAttribute("WCE_MusicKey",s.Key)
    if model:GetAttribute("WCE_MusicEnabled")==nil then model:SetAttribute("WCE_MusicEnabled",true) end
    Tags:AddTag(model,"WCE_MusicSpeaker")
    return sound
end
local function normalize(root)
    local model
    if root:IsA("Model") then model=root
    else
        model=Instance.new("Model")
        if root:IsA("BasePart") then root.Parent=model
        elseif root:IsA("Tool") or root:IsA("Folder") then
            for _,child in ipairs(root:GetChildren()) do child.Parent=model end
            root:Destroy()
        else root:Destroy() model:Destroy() return end
    end
    -- Strip all Script, ModuleScript, Sound, remote and prompt descendants.
    -- A Toolbox boombox sometimes wraps its art in a Tool: unwrap safely.
    for _,o in ipairs(model:GetDescendants()) do
        if o:IsA("Tool") then
            for _,child in ipairs(o:GetChildren()) do child.Parent=o.Parent end
            o:Destroy()
        end
    end
    local n=Art.sanitize(model,"Visual")
    if n<1 or n>180 or not visible(model) then model:Destroy() return end
    for _,p in ipairs(model:GetDescendants()) do
        if p:IsA("BasePart") then
            p.Anchored=true p.CanCollide=false p.CanTouch=false p.CanQuery=true
        end
    end
    return model
end
local function import(id)
    local methods={
        function()
            local objects=game:GetObjects("rbxassetid://"..id)
            local wrapper=Instance.new("Model")
            for _,obj in ipairs(objects) do obj.Parent=wrapper end
            return wrapper
        end,
        function() return game:GetService("AssetService"):LoadAssetAsync(id) end,
        function() return game:GetService("InsertService"):LoadAsset(id) end,
    }
    for i,loader in ipairs(methods) do
        local ok,root=pcall(loader)
        if ok and typeof(root)=="Instance" then
            local good,model=pcall(normalize,root)
            if good and model then model:SetAttribute("WCE_SourceAssetId",id) return model end
            if root.Parent==nil then pcall(root.Destroy,root) end
        end
    end
    warn("[WCE Music] Creator Store model "..id.." could not be imported. Insert it with Toolbox, select it, and use WorldSetup.useSelectedMusicSpeaker(key).")
end
local function bounds(node)
    return node and (node:IsA("BasePart") and node or node:FindFirstChild("Bounds") or node:FindFirstChild("Zone"))
end
local function region(base,s)
    local list
    if s.Region=="Dealers" then list=base:FindFirstChild("DealerZones")
    else list=workspace:FindFirstChild("PanelRooms") end
    if not list then return end
    if s.Region~="Dealers" then
        local expected=s.Region=="Panel1" and "panelroom1" or "panelroom2"
        for _,o in ipairs(list:GetChildren()) do
            if o.Name:lower():gsub("%s","")==expected then return bounds(o) end
        end
    else
        local biggest,volume
        for _,o in ipairs(list:GetChildren()) do
            local p=bounds(o)
            if p and p:IsA("BasePart") then
                local n=p.Size.X*p.Size.Y*p.Size.Z
                if not biggest or n>volume then biggest,volume=p,n end
            end
        end
        return biggest
    end
end
local function place(base,model,s)
    local room=region(base,s)
    local cf,size=model:GetBoundingBox()
    local rel=cf:ToObjectSpace(model:GetPivot())
    local rp=RaycastParams.new() rp.RespectCanCollide=true
    rp.FilterType=Enum.RaycastFilterType.Exclude rp.FilterDescendantsInstances={base:FindFirstChild("MusicSpeakers")}
    local op=OverlapParams.new() op.RespectCanCollide=true op.MaxParts=1
    op.FilterType=Enum.RaycastFilterType.Exclude op.FilterDescendantsInstances=rp.FilterDescendantsInstances
    local function try(pos,y,facing)
        local hit=workspace:Raycast(V(pos.X,y+3,pos.Z),V(0,-7,0),rp)
        if not hit or hit.Normal.Y<.65 or math.abs(hit.Position.Y-y)>1.5 then return false end
        local center=hit.Position+V(0,size.Y/2+.08,0)
        local aim=V(facing.X,center.Y,facing.Z)
        if (aim-center).Magnitude<.1 then aim=center+V(0,0,-1) end
        local target=CFrame.lookAt(center,aim)
        if #workspace:GetPartBoundsInBox(target,V(size.X+.5,math.max(.1,size.Y-.13),size.Z+.5),op)>0 then return false end
        model:PivotTo(target*rel)
        return true
    end
    if room and room:IsA("BasePart") then
        local y=room.Position.Y-room.Size.Y/2
        local x=math.max(0,room.Size.X/2-math.max(2,size.X/2+1))
        local z=math.max(0,room.Size.Z/2-math.max(2,size.Z/2+1))
        for _,offset in ipairs({V(-x,0,-z),V(x,0,-z),V(-x,0,z),V(x,0,z),V(0,0,-z),V(0,0,z),V(-x,0,0),V(x,0,0)}) do
            if try(room.CFrame:PointToWorldSpace(offset),y,room.Position) then return true end
        end
    end
    -- Safe fallback: existing public ground-floor walk points, never a
    -- guessed world coordinate. Keep the original art editable.
    local walk=base:FindFirstChild("SoloWalkPoints")
    if walk then
        local index=0
        for _,p in ipairs(walk:GetChildren()) do
            if p:IsA("BasePart") and p:GetAttribute("NPCOutdoor")~=true and p.Position.Y<8 then
                index+=1
                if index%3==0 and try(p.Position,p.Position.Y-2,p.Position+V(0,0,-1)) then
                    warn("[WCE Music] "..s.Key.." placed near a walk point; move the model into its desired room.")
                    return true
                end
            end
        end
    end
    -- Keep asset visible/selected in Studio rather than hide it or create
    -- replacement art. Staging is explicit and only used if no safe floor found.
    if room and room:IsA("BasePart") then
        model:PivotTo(CFrame.new(room.Position+V(0,-room.Size.Y/2+size.Y/2+.12,0))*rel)
    else
        local spawn=workspace:FindFirstChildWhichIsA("SpawnLocation",true)
        local pos=spawn and spawn.Position or V(0,3,0)
        model:PivotTo(CFrame.new(pos+V(0,size.Y/2+1,0))*rel)
    end
    warn("[WCE Music] "..s.Key.." needs manual placement; no clear floor position was found. Move the selected acoustic speaker model.")
    return false
end
function S.install(ids)
    edit()
    assert(ids==nil or type(ids)=="table","Expected a table of track IDs")
    local base=folder(workspace,"WCEMap")
    local speakers=folder(base,"MusicSpeakers")
    folder(base,"MusicRooms")
    local ready,tracks=0,0
    for _,s in ipairs(slots) do
        local ok,err=pcall(function()
            local model=existing(s.Key)
            if not model then
                model=import(s.Asset)
                if not model then return end
                model.Name=s.Name
                place(base,model,s)
                configure(model,s,ids and ids[s.Key])
                model.Parent=speakers
            end
            -- Idempotent: rerun never repositions a previously installed model.
            local sound=configure(model,s,ids and ids[s.Key])
            ready+=1
            if soundId(sound.SoundId) then tracks+=1 end
            print("[WCE Music] "..s.Key.." | "..model:GetFullName().." | "..(sound.SoundId~="" and sound.SoundId or "assign your uploaded audio ID"))
        end)
        if not ok then warn("[WCE Music] "..s.Key..": "..tostring(err)) end
    end
    print(string.format("[WCE Music Setup] FINISHED. Saved speakers %d/3, configured tracks %d/3. Save the place.",ready,tracks))
    return ready,tracks
end
function S.setTrack(key,id)
    edit()
    local s=assert(findSlot(key),"Choose Dealers, Panel, or Lounge.")
    local model=assert(existing(key),"Install the speaker first with WorldSetup.music().")
    assert(soundId(id),"Supply a valid uploaded audio asset ID.")
    return configure(model,s,id)
end
function S.useSelected(key,id)
    edit()
    local s=assert(findSlot(key),"Choose Dealers, Panel, or Lounge.")
    assert(not existing(key),"A speaker for this key already exists. Move it, or deliberately remove it before adoption.")
    local selected=game:GetService("Selection"):Get()
    assert(#selected==1,"Select just the original imported speaker Model, Tool or BasePart.")
    local original=selected[1]
    assert(original:IsDescendantOf(workspace),"Select an imported speaker from Workspace.")
    local clone=assert(normalize(original:Clone()),"No safe visible speaker art")
    local base=folder(workspace,"WCEMap")
    clone.Name=s.Name
    clone:SetAttribute("WCE_AdoptedSpeaker",true)
    configure(clone,s,id)
    clone.Parent=folder(base,"MusicSpeakers")
    game:GetService("Selection"):Set({clone})
    print("[WCE Music] Adopted sanitized copy. Delete the original Toolbox object separately; no scripts from it are required.")
    return clone
end
function S.useSelectedRooms()
    edit()
    local n=0
    for _,p in ipairs(game:GetService("Selection"):Get()) do
        if p:IsA("BasePart") and not p.CanCollide and p:IsDescendantOf(workspace) then
            Tags:AddTag(p,"WCE_MusicRoom") n+=1
        end
    end
    print("[WCE Music] Tagged "..n.." selected non-colliding room volumes. Resize/position them in Edit mode as needed.")
    return n
end
return S
