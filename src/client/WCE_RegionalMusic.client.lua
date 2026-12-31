-- v1.1.22 | Exactly one local spatial music source at a time.
-- The server picks the song and speaker, the listener controls room EQ.
local Players=game:GetService("Players")
local RS=game:GetService("ReplicatedStorage")
local Run=game:GetService("RunService")
local Tags=game:GetService("CollectionService")
local Http=game:GetService("HttpService")
local player=Players.LocalPlayer
local shared=RS:WaitForChild("WCE")
local cfg=require(shared:WaitForChild("Config")).Music
local Rules=require(shared:WaitForChild("MusicRules"))
if not cfg then return end
local rec,state
local rooms={}
local nextScan,nextRooms=0,0
local warned={}
local function remove()
    if rec then rec.Sound:Stop() rec.Sound:Destroy() rec=nil end
end
local function readState()
    -- Clear old Sound *before* accepting a new source; no overlapping fades.
    remove()
    state=nil
    local raw=shared:GetAttribute("WCE_MusicPlayback")
    if type(raw)~="string" or raw=="" then return end
    local ok,s=pcall(function() return Http:JSONDecode(raw) end)
    if ok and type(s)=="table" and Rules.assetId(s.Id) and type(s.Speaker)=="number"
        and type(s.StartAt)=="number" and type(s.EndAt)=="number" and s.EndAt>s.StartAt
        and type(s.Volume)=="number" and type(s.Sequence)=="number" then
        state=s
        nextScan=0
    end
end
shared:GetAttributeChangedSignal("WCE_MusicPlayback"):Connect(readState)
readState()
local function validPart(p)
    return p and p:IsA("BasePart") and p:IsDescendantOf(workspace)
end
local function scanRooms()
    local result,seen={},{}
    local function add(p,priority,key)
        if not validPart(p) or seen[p] or p:GetAttribute("WCE_MusicRoomDisabled")==true or #result>=cfg.MaxRooms then return end
        seen[p]=true
        local custom=p:GetAttribute("WCE_MusicRoomKey")
        local order=p:GetAttribute("WCE_MusicRoomPriority")
        table.insert(result,{Part=p,Key=type(custom)=="string" and custom~="" and custom or key or p:GetFullName(),
            Priority=type(order)=="number" and order or priority})
    end
    local function read(folder,priority,key)
        if not folder then return end
        for _,obj in ipairs(folder:GetChildren()) do
            local p=obj:IsA("BasePart") and obj or obj:FindFirstChild("Bounds") or obj:FindFirstChild("Zone")
            add(p,priority,key)
        end
    end
    local function readZones(folder)
        if not folder then return end
        for _,p in ipairs(folder:GetDescendants()) do
            if p:IsA("BasePart") and p.Anchored and not p.CanCollide and p.Transparency>=.9 then
                add(p,24,Rules.zoneKey(p.Name))
            end
        end
    end
    -- Explicit authored tags/volumes, then the general Zones room volumes.
    -- DealerZones remains separate because the game uses it for crowd/staff.
    for _,p in ipairs(Tags:GetTagged("WCE_MusicRoom")) do add(p,30) end
    local base=workspace:FindFirstChild("WCEMap")
    read(base and base:FindFirstChild("MusicRooms"),25)
    readZones(workspace:FindFirstChild("Zones"))
    readZones(base and base:FindFirstChild("Zones"))
    read(workspace:FindFirstChild("PanelRooms"),15)
    read(base and base:FindFirstChild("HotelRooms"),15)
    read(base and base:FindFirstChild("DealerZones"),10,"WCE_DealerDen")
    rooms=result
end
local function source(model)
    if not model:IsDescendantOf(workspace) then return end
    local emitter=model:FindFirstChild("WCE_SpeakerEmitter",true)
    local track=emitter and emitter:FindFirstChild("WCE_Track")
    if emitter and emitter:IsA("Attachment") and validPart(emitter.Parent) and track and track:IsA("Sound") then return emitter,track end
end
local function create(model,emitter,track,now,minRange,maxRange)
    remove()
    local sound=Instance.new("Sound")
    sound.Name="WCE_LocalMusic" sound.SoundId=state.Id sound.Looped=false sound.Volume=0
    sound.RollOffMode=Enum.RollOffMode.Linear
    sound.RollOffMaxDistance=maxRange
    sound.RollOffMinDistance=minRange
    sound.PlaybackSpeed=1
    local eq=Instance.new("EqualizerSoundEffect") eq.Name="WCE_RoomMuffle" eq.Parent=sound
    sound.Parent=emitter
    rec={Model=model,Emitter=emitter,Track=track,Sound=sound,EQ=eq,Sequence=state.Sequence,
        Gain=0,Low=0,Mid=0,High=0,TargetGain=0,TargetLow=0,TargetMid=0,TargetHigh=0,CreatedAt=now}
    -- Load asynchronously; no audible pre-roll or playback before StartAt.
    task.spawn(function()
        pcall(function() game:GetService("ContentProvider"):PreloadAsync({sound}) end)
    end)
end
local function occlusion(exclude,listener,emitter)
    local params=RaycastParams.new()
    params.FilterType=Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances=exclude params.RespectCanCollide=true params.IgnoreWater=true
    local blocked=0
    for _,y in ipairs({0,1.1,-.65}) do
        local start=listener+Vector3.new(0,y,0)
        if workspace:Raycast(start,emitter-start,params) then blocked+=1 end
    end
    return blocked/3
end
local function scan(now)
    if now>=nextRooms then nextRooms=now+1 scanRooms() end
    local char=player.Character
    local root=char and char:FindFirstChild("HumanoidRootPart")
    local head=char and char:FindFirstChild("Head")
    local listener=validPart(root) and (validPart(head) and head.Position or root.Position+Vector3.new(0,1.5,0))
    if rec then rec.TargetGain=0 end
    if not state or now>=state.EndAt then remove() return end
    local model,emitter,track
    local exclude={}
    local runtime=workspace:FindFirstChild("WCE_Runtime")
    if runtime then table.insert(exclude,runtime) end
    for _,p in ipairs(Players:GetPlayers()) do if p.Character then table.insert(exclude,p.Character) end end
    for _,candidate in ipairs(Tags:GetTagged("WCE_MusicSpeaker")) do
        table.insert(exclude,candidate)
        if not emitter and candidate:GetAttribute("WCE_RuntimeMusicId")==state.Speaker
            and candidate:GetAttribute("WCE_MusicEnabled")~=false then
            local e,t=source(candidate)
            if e then model,emitter,track=candidate,e,t end
        end
    end
    if not emitter then remove() return end
    if rec and (rec.Model~=model or rec.Emitter~=emitter or rec.Track~=track or rec.Sequence~=state.Sequence) then remove() end
    if not listener then return end
    local distance=(listener-emitter.WorldPosition).Magnitude
    local room=Rules.roomAt(rooms,root.Position)
    local speakerRoom,sourceBounds=Rules.roomAt(rooms,emitter.WorldPosition)
    local minRange,maxRange=Rules.distances(cfg,track.RollOffMinDistance,track.RollOffMaxDistance,
        sourceBounds,model:GetAttribute("WCE_MusicAutoRoomRange"))
    if distance>=maxRange+12 then remove() return end
    if not rec then create(model,emitter,track,now,minRange,maxRange) end
    -- Maintain valid ordering even if the source was moved into a smaller room.
    rec.Sound.RollOffMinDistance=math.min(minRange,rec.Sound.RollOffMaxDistance-1)
    rec.Sound.RollOffMaxDistance=maxRange
    rec.Sound.RollOffMinDistance=minRange
    local sameRoom=room==speakerRoom
    local blocked=sameRoom and room==nil and distance<maxRange and occlusion(exclude,listener,emitter.WorldPosition) or 0
    local outside=not sameRoom and Rules.outsideDistance(sourceBounds,root.Position) or nil
    local gain,lo,mid,hi=Rules.mix(cfg,distance,sameRoom,blocked,maxRange,outside)
    rec.Distance,rec.MinRange,rec.MaxRange=distance,minRange,maxRange
    rec.TargetGain=gain*math.clamp(track.Volume,0,1)*math.clamp(state.Volume,0,1)
    rec.TargetLow,rec.TargetMid,rec.TargetHigh=lo,mid,hi
end
local titleGui=Instance.new("ScreenGui")
titleGui.Name="WCE_NowPlaying" titleGui.ResetOnSpawn=false titleGui.DisplayOrder=6
local title=Instance.new("TextLabel") title.Name="Song" title.BackgroundTransparency=1
title.AnchorPoint=Vector2.new(0,1) title.Position=UDim2.new(0,14,1,game:GetService("UserInputService").TouchEnabled and -120 or -18)
title.Size=UDim2.new(.6,-14,0,44) title.Text="" title.TextWrapped=true
title.TextXAlignment=Enum.TextXAlignment.Left title.TextYAlignment=Enum.TextYAlignment.Bottom
title.TextColor3=Color3.fromRGB(228,226,220) title.Font=Enum.Font.GothamMedium title.TextSize=13
title.Visible=false title.Parent=titleGui
local max=Instance.new("UISizeConstraint") max.MaxSize=Vector2.new(360,44) max.Parent=title
local stroke=Instance.new("UIStroke") stroke.Color=Color3.fromRGB(15,13,20)
stroke.Thickness=1.3 stroke.Transparency=.15 stroke.Parent=title
titleGui.Parent=player:WaitForChild("PlayerGui")
local function showTitle()
    local audible=rec and rec.Started and rec.Sound.IsPlaying and rec.Distance and rec.MaxRange
        and rec.Distance<rec.MaxRange and rec.Gain*math.clamp((rec.MaxRange-rec.Distance)/math.max(1,rec.MaxRange-rec.MinRange),0,1)>.018
    title.Visible=audible==true
    if audible then title.Text="♪ "..tostring(state.Title).."  ·  "..rec.Model.Name end
end
Run.Heartbeat:Connect(function(dt)
    local now=workspace:GetServerTimeNow()
    -- Strict hard deadline, including delayed replication of the next song.
    if not state or now>=state.EndAt then remove() title.Visible=false return end
    if now>=nextScan then nextScan=now+cfg.UpdateSeconds scan(now) end
    if not rec then title.Visible=false return end
    if not rec.Sound.Parent or not rec.Emitter:IsDescendantOf(workspace)
        or not Tags:HasTag(rec.Model,"WCE_MusicSpeaker") or rec.Model:GetAttribute("WCE_MusicEnabled")==false
        or rec.Model:GetAttribute("WCE_RuntimeMusicId")~=state.Speaker then remove() title.Visible=false return end
    if not rec.Started and Rules.activeAt(state,now) then
        if rec.Sound.IsLoaded and rec.Sound.TimeLength>0 then
            -- Joining late or streaming back in resumes the current position.
            -- If the uploaded asset is shorter than the scheduled duration,
            -- do not loop it or replay its beginning.
            rec.Started=true
            local elapsed=now-state.StartAt
            if elapsed<rec.Sound.TimeLength then
                rec.Sound:Play()
                rec.Sound.TimePosition=elapsed
            end
        elseif now-rec.CreatedAt>12 and not warned[state.Id] then
            warned[state.Id]=true
            warn("[WCE Music] Audio did not load: "..tostring(state.Title).." ("..state.Id..") | check asset permission/moderation.")
        end
    end
    rec.Gain=Rules.approach(rec.Gain,rec.TargetGain,dt,cfg.FadeSeconds)
    rec.Low=Rules.approach(rec.Low,rec.TargetLow,dt,cfg.FadeSeconds)
    rec.Mid=Rules.approach(rec.Mid,rec.TargetMid,dt,cfg.FadeSeconds)
    rec.High=Rules.approach(rec.High,rec.TargetHigh,dt,cfg.FadeSeconds)
    local endFade=math.clamp((state.EndAt-now)/cfg.EndFadeSeconds,0,1)
    rec.Sound.Volume=rec.Started and rec.Gain*endFade or 0
    rec.EQ.LowGain=rec.Low rec.EQ.MidGain=rec.Mid rec.EQ.HighGain=rec.High
    showTitle()
end)
