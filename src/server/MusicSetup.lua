local U=require(script.Parent.Util)
-- v1.1.25 | Studio Edit-only. Imported models remain movable map instances.
-- No third-party Lua, embedded audio, or other behavior is ever executed.
local Run=game:GetService("RunService")
local Tags=game:GetService("CollectionService")
local Art=require(script.Parent.ExactAssets)
local shared=game:GetService("ReplicatedStorage").WCE
local Config=require(shared.Config)
local Rules=require(shared.MusicRules)
local Catalog=require(shared.MusicCatalog)
local S={Revision="v1.1.25"}
local V=Vector3.new
local slots={
    {Key="Dealers",Name="Dealer Den Speaker",OldName="Dealer Den • Arcade Funk",Asset=470594308,Region="Dealers",Volume=.70},
    {Key="Panel",Name="Panel Room 1 Speaker",OldName="Panel Room 1 • House",Asset=470594308,Region="Panel1",Volume=.40},
    {Key="Lounge",Name="Panel Room 2 Boombox",OldName="Panel Room 2 • Lounge Jazz",Asset=11644532503,Region="Panel2",Volume=.65},
    {Key="Extra1",Name="Movable Speaker 1",Asset=470594308,Volume=.65,Staging=3,CloneFrom={"Dealers","Panel"}},
    {Key="Extra2",Name="Movable Boombox 2",Asset=11644532503,Volume=.65,Staging=4,CloneFrom={"Lounge"}},
}
S.SpeakerSlots=#slots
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
local soundId=Rules.assetId
local function playlist()
    return folder(folder(workspace,"WCEMap"),"MusicPlaylist")
end
local function entry(parent,name,duration,id)
    assert(type(name)=="string" and #name>0 and #name<=100,"Supply a track title.")
    assert(Rules.validDuration(duration),"DurationSeconds must be 1–3600 seconds.")
    assert(id==nil or id==0 or soundId(id),"Supply a valid Roblox audio asset ID.")
    local sound=parent:FindFirstChild(name)
    if not sound then
        sound=Instance.new("Sound")
        sound.Name=name sound.Volume=1
        sound:SetAttribute("DurationSeconds",duration)
        sound:SetAttribute("WCE_MusicEnabled",true)
        sound.Parent=parent
    end
    assert(sound:IsA("Sound"),name.." must be a Sound")
    sound.Playing=false sound.Looped=false
    if not Rules.validDuration(sound:GetAttribute("DurationSeconds")) then sound:SetAttribute("DurationSeconds",duration) end
    if soundId(id) then sound.SoundId=soundId(id) end
    return sound
end
local function preparePlaylist(ids)
    assert(ids==nil or type(ids)=="table","Pass a table of song titles and uploaded audio IDs, not speaker names.")
    local parent=playlist()
    local known={}
    for _,song in ipairs(Catalog) do known[song.Name]=true end
    if ids then
        for name,id in pairs(ids) do
            assert(known[name],"Unknown song title: "..tostring(name)..". Use WorldSetup.addMusicTrack() for new tracks.")
            assert(id==0 or soundId(id),"Invalid uploaded audio ID for "..name)
        end
    end
    local firstMigration=parent:GetAttribute("WCE_StorePlaylistInstalled")~=true
    for _,song in ipairs(Catalog) do
        local existingTrack=parent:FindFirstChild(song.Name)
        local id=ids and ids[song.Name]
        -- Default IDs for fresh entries; do not overwrite an edited ID,
        -- cleared ID or disabled track on subsequent installs.
        if id==nil and (not existingTrack or firstMigration and existingTrack:IsA("Sound")
            and not soundId(existingTrack.SoundId)) then id=song.Id end
        entry(parent,song.Name,song.Duration,id)
    end
    if firstMigration then
        local previous
        for _,title in ipairs(Catalog.PreviousTitles or {}) do
            local old=parent:FindFirstChild(title)
            if old and old:IsA("Sound") then
                previous=previous or folder(parent,"PreviousUploadSlots")
                old.Playing=false old.Looped=false
                old.Parent=previous
            end
        end
        parent:SetAttribute("WCE_StorePlaylistInstalled",true)
    end
    local ready,count=0,0
    for _,obj in ipairs(parent:GetChildren()) do
        if obj:IsA("Sound") then
            obj.Playing=false obj.Looped=false
            count+=1
            if soundId(obj.SoundId) and Rules.validDuration(obj:GetAttribute("DurationSeconds"))
                and obj:GetAttribute("WCE_MusicEnabled")~=false then ready+=1 end
        end
    end
    return ready,count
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
local function configure(model,s)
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
        sound.RollOffMaxDistance=Config.Music.MaxDistance sound.Looped=false
        sound.Parent=emitter
    end
    assert(sound:IsA("Sound"),"WCE_Track must be a Sound")
    if sound.RollOffMinDistance==Config.Music.LegacyMinDistance then sound.RollOffMinDistance=Config.Music.MinDistance end
    if sound.RollOffMaxDistance==Config.Music.LegacyMaxDistance then sound.RollOffMaxDistance=Config.Music.MaxDistance end
    if model:GetAttribute("WCE_MusicAutoRoomRange")==nil then model:SetAttribute("WCE_MusicAutoRoomRange",true) end
    -- Retire previous v1.1.19 per-speaker soundtrack IDs. This is a volume/rolloff template now.
    sound.Playing=false sound.SoundId="" sound.Looped=false
    if model.Name==s.OldName then model.Name=s.Name end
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
    if not s.Region then return nil end -- free placement, no reserved zone
    local list
    if s.Region=="Dealers" then list=base:FindFirstChild("DealerZones")
    else list=U.sceneFolder("PanelRooms") end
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
    local occupied=OverlapParams.new()
    occupied.FilterType=Enum.RaycastFilterType.Include
    occupied.FilterDescendantsInstances={base:FindFirstChild("MusicSpeakers")}
    occupied.MaxParts=1
    local function try(pos,y,facing)
        local hit=workspace:Raycast(V(pos.X,y+3,pos.Z),V(0,-7,0),rp)
        if not hit or hit.Normal.Y<.65 or math.abs(hit.Position.Y-y)>1.5 then return false end
        local center=hit.Position+V(0,size.Y/2+.08,0)
        local aim=V(facing.X,center.Y,facing.Z)
        if (aim-center).Magnitude<.1 then aim=center+V(0,0,-1) end
        local target=CFrame.lookAt(center,aim)
        local footprint=V(size.X+.5,math.max(.1,size.Y-.13),size.Z+.5)
        if #workspace:GetPartBoundsInBox(target,footprint,op)>0
            or #workspace:GetPartBoundsInBox(target,footprint,occupied)>0 then return false end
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
        local offset=s.Staging or (s.Region=="Dealers" and 0 or s.Region=="Panel1" and 1 or 2)
        model:PivotTo(CFrame.new(pos+V(offset*(math.max(8,size.X+2)),size.Y/2+1,0))*rel)
    end
    warn("[WCE Music] "..s.Key.." needs manual placement; no clear floor position was found. Move the selected acoustic speaker model.")
    return false
end
local function copyInstalled(s)
    local candidates={}
    for _,candidate in ipairs(Tags:GetTagged("WCE_MusicSpeaker")) do
        if candidate:IsDescendantOf(workspace) and candidate.Archivable then
            local rank
            if candidate:GetAttribute("WCE_SourceAssetId")==s.Asset then rank=1
            else
                for _,key in ipairs(s.CloneFrom or {}) do
                    if candidate:GetAttribute("WCE_MusicKey")==key then rank=2 break end
                end
            end
            if rank then candidates[#candidates+1]={Model=candidate,Rank=rank} end
        end
    end
    table.sort(candidates,function(a,b)
        if a.Rank~=b.Rank then return a.Rank<b.Rank end
        return a.Model:GetFullName()<b.Model:GetFullName()
    end)
    for _,entry in ipairs(candidates) do
        local candidate=entry.Model
        local copy
        local ok,model=pcall(function() copy=candidate:Clone() return normalize(copy) end)
        if ok and model then
            model:SetAttribute("WCE_DuplicatedFrom",candidate.Name)
            print("[WCE Music] Reused existing speaker art: "..candidate:GetFullName().." -> "..s.Name)
            return model
        end
        if copy then pcall(copy.Destroy,copy) end
        warn("[WCE Music] Unable to copy "..candidate.Name..": "..tostring(model))
    end
end
function S.install(ids)
    edit()
    print("[WCE Music Setup "..S.Revision.."] Installing "..#slots.." registered speaker slots.")
    assert(Config.Music and Config.Music.MaxRoomReach,"Stale music configuration. Restart Studio, reconnect Rojo, then rerun setup.")
    local tracks,count=preparePlaylist(ids)
    local base=folder(workspace,"WCEMap")
    local speakers=folder(base,"MusicSpeakers")
    folder(base,"MusicRooms")
    local ready,selected,newlyAdded,extras=0,{},{},{}
    local configured={}
    for _,s in ipairs(slots) do
        local ok,err=pcall(function()
            local model=existing(s.Key)
            if not model then
                -- Reuse original map art, even if a manually adopted model
                -- lacks a Creator Store source-ID attribute.
                model=copyInstalled(s) or import(s.Asset)
                if not model then
                    warn("[WCE Music] MISSING slot "..s.Key.." ("..s.Name..").")
                    return
                end
                model.Name=s.Name
                model:SetAttribute("WCE_MusicEnabled",true)
                model:SetAttribute("WCE_MusicAutoRoomRange",true)
                model:SetAttribute("WCE_RuntimeMusicId",nil)
                model:SetAttribute("WCE_CurrentTrack",nil)
                model:SetAttribute("WCE_CurrentTrackId",nil)
                place(base,model,s)
                configure(model,s)
                model.Parent=speakers
                newlyAdded[#newlyAdded+1]=model
            else
                -- Idempotent: never reposition or replace an installed model.
                configure(model,s)
            end
            configured[model]=true
            selected[#selected+1]=model
            if s.CloneFrom then extras[#extras+1]=model end
            ready+=1
            print("[WCE Music] Saved speaker: "..model:GetFullName())
        end)
        if not ok then warn("[WCE Music] "..s.Key..": "..tostring(err)) end
    end
    -- Also retire older fixed IDs on any extra copies; keep all their art,
    -- positions, tags, volume and range. Only the playlist determines music.
    for _,model in ipairs(Tags:GetTagged("WCE_MusicSpeaker")) do
        if not configured[model] and model:IsDescendantOf(workspace) then
            local e=model:FindFirstChild("WCE_SpeakerEmitter",true)
            local settings=e and e:FindFirstChild("WCE_Track")
            if settings and settings:IsA("Sound") then settings.Playing=false settings.SoundId="" settings.Looped=false end
        end
    end
    -- Always select the two free-placement speakers when ready, including
    -- idempotent reruns, so they can be located immediately with F.
    if #selected>0 then game:GetService("Selection"):Set(#extras>0 and extras or (#newlyAdded>0 and newlyAdded or selected)) end
    print(string.format("[WCE Music Setup %s] FINISHED. Saved speakers %d/%d, playable playlist entries %d/%d. Save the place.",S.Revision,ready,#slots,tracks,count))
    return ready,tracks
end
-- Separate direct Edit-mode remedy for places where the original three
-- speakers are already installed. Never fetch another model or move originals.
function S.ensureExtras()
    edit()
    local base=folder(workspace,"WCEMap")
    local speakers=folder(base,"MusicSpeakers")
    local function locate(key,name)
        local found=existing(key)
        if found and found:IsA("Model") then return found end
        for _,m in ipairs(speakers:GetChildren()) do
            if m:IsA("Model") and (m:GetAttribute("WCE_MusicKey")==key or m.Name==name) then return m end
        end
    end
    local extras={}
    for _,spec in ipairs({{Slot=slots[4],SourceKey="Dealers",SourceName=slots[1].Name},
        {Slot=slots[5],SourceKey="Lounge",SourceName=slots[3].Name}}) do
        local slot=spec.Slot
        local model=locate(slot.Key,slot.Name)
        if not model then
            local source=locate(spec.SourceKey,spec.SourceName)
            if not source and slot.Key=="Extra1" then source=locate("Panel",slots[2].Name) end
            assert(source,"Could not find original speaker art for "..slot.Name.." in WCEMap/MusicSpeakers.")
            local old=source.Archivable
            source.Archivable=true
            local copied,clone=pcall(source.Clone,source)
            source.Archivable=old
            assert(copied and clone,"Could not clone "..source.Name)
            model=assert(normalize(clone),"Original has no usable visible geometry: "..source.Name)
            model.Name=slot.Name
            model:SetAttribute("WCE_DuplicatedFrom",source.Name)
            model:SetAttribute("WCE_RuntimeMusicId",nil)
            model:SetAttribute("WCE_CurrentTrack",nil)
            model:SetAttribute("WCE_CurrentTrackId",nil)
            model:SetAttribute("WCE_MusicEnabled",true)
            -- Stage immediately beside the known model, not at a guessed
            -- origin or distant marker. Selection makes both easy to locate.
            local cf,size=source:GetBoundingBox()
            local _,newSize=model:GetBoundingBox()
            model:PivotTo(model:GetPivot()+cf.RightVector*(size.X/2+newSize.X/2+2))
            configure(model,slot)
            model.Parent=speakers
        else configure(model,slot) end
        model:SetAttribute("WCE_MusicEnabled",true)
        extras[#extras+1]=model
        print("[WCE Music Extra] "..model:GetFullName().." | position "..tostring(model:GetPivot().Position))
    end
    -- Panel rooms are expected to play by default; never move their props.
    for _,slot in ipairs({slots[2],slots[3]}) do
        local m=locate(slot.Key,slot.Name)
        if m then configure(m,slot) m:SetAttribute("WCE_MusicEnabled",true) end
    end
    game:GetService("Selection"):Set(extras)
    print("[WCE Music Setup "..S.Revision.."] EXTRAS READY 2/2. Move the selected props to their desired rooms and save.")
    return #extras
end
function S.setTrack(name,id)
    edit()
    local parent=playlist()
    local existingTrack=assert(parent:FindFirstChild(name),"Run WorldSetup.music() first, or add a new title with addMusicTrack().")
    assert(existingTrack:IsA("Sound"),"Playlist entry must be a Sound.")
    assert(soundId(id),"Supply a valid uploaded audio asset ID.")
    existingTrack.Playing=false existingTrack.SoundId=soundId(id)
    return existingTrack
end
function S.addTrack(name,id,duration)
    edit()
    assert(soundId(id),"Supply a valid uploaded audio asset ID.")
    local sound=entry(playlist(),name,duration,id)
    sound:SetAttribute("DurationSeconds",duration)
    print("[WCE Music] Playlist entry saved: "..sound:GetFullName())
    return sound
end
function S.useSelected(key)
    edit()
    local s=assert(findSlot(key),"Choose Dealers, Panel, Lounge, Extra1, or Extra2.")
    assert(not existing(key),"A speaker for this key already exists. Move it, or deliberately remove it before adoption.")
    local selected=game:GetService("Selection"):Get()
    assert(#selected==1,"Select just the original imported speaker Model, Tool or BasePart.")
    local original=selected[1]
    assert(original:IsDescendantOf(workspace),"Select an imported speaker from Workspace.")
    local clone=assert(normalize(original:Clone()),"No safe visible speaker art")
    local base=folder(workspace,"WCEMap")
    clone.Name=s.Name
    clone:SetAttribute("WCE_AdoptedSpeaker",true)
    clone:SetAttribute("WCE_MusicEnabled",true)
    configure(clone,s)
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
