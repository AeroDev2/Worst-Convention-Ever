-- v1.1.25 | Independent spatial sources; server assigns unique track IDs.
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
local records,states={},{}
local guiParent=player:WaitForChild("PlayerGui")
local rooms={}
local nextScan,nextRooms=0,0
local warned={}
local function remove(id)
    local rec=records[id]
    if rec then rec.Sound:Stop() rec.Sound:Destroy() records[id]=nil end
end
local function readState()
    local raw=shared:GetAttribute("WCE_MusicPlayback")
    local updated,used={},{}
    if type(raw)=="string" and raw~="" then
        local ok,list=pcall(function() return Http:JSONDecode(raw) end)
        if ok and type(list)=="table" then
            for _,s in ipairs(list) do
                if type(s)=="table" and Rules.assetId(s.Id) and not used[s.Id]
                    and type(s.Speaker)=="number" and type(s.StartAt)=="number" and type(s.EndAt)=="number"
                    and s.EndAt>s.StartAt and type(s.Volume)=="number" and type(s.Sequence)=="number" then
                    updated[s.Speaker]=s used[s.Id]=true
                end
            end
        end
    end
    -- Retain unchanged sources across unrelated scheduling updates.
    for id,rec in pairs(records) do
        if not updated[id] or updated[id].Sequence~=rec.Sequence then remove(id) end
    end
    states=updated nextScan=0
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
    local structure=workspace:FindFirstChild("Structure")
    readZones(workspace:FindFirstChild("Zones") or structure and structure:FindFirstChild("Zones"))
    readZones(base and base:FindFirstChild("Zones"))
    read(workspace:FindFirstChild("PanelRooms") or structure and structure:FindFirstChild("PanelRooms"),15)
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
local function create(state,model,emitter,track,now,minRange,maxRange)
    remove(state.Speaker)
    local sound=Instance.new("Sound")
    sound.Name="WCE_LocalMusic" sound.SoundId=state.Id sound.Looped=false sound.Volume=0
    sound.RollOffMode=Enum.RollOffMode.Linear
    sound.RollOffMaxDistance=maxRange
    sound.RollOffMinDistance=minRange
    sound.PlaybackSpeed=1
    local eq=Instance.new("EqualizerSoundEffect") eq.Name="WCE_RoomMuffle" eq.Parent=sound
    sound.Parent=emitter
    local rec={Model=model,Emitter=emitter,Track=track,Sound=sound,EQ=eq,Sequence=state.Sequence,
        Gain=0,Low=0,Mid=0,High=0,TargetGain=0,TargetLow=0,TargetMid=0,TargetHigh=0,CreatedAt=now}
    records[state.Speaker]=rec
    -- Load asynchronously; no audible pre-roll or playback before StartAt.
    task.spawn(function()
        pcall(function() game:GetService("ContentProvider"):PreloadAsync({sound}) end)
    end)
    return rec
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
    for _,rec in pairs(records) do rec.TargetGain=0 end
    local exclude={}
    local runtime=workspace:FindFirstChild("WCE_Runtime")
    if runtime then table.insert(exclude,runtime) end
    for _,p in ipairs(Players:GetPlayers()) do if p.Character then table.insert(exclude,p.Character) end end
    local candidates={}
    for _,model in ipairs(Tags:GetTagged("WCE_MusicSpeaker")) do
        table.insert(exclude,model)
        local id=model:GetAttribute("WCE_RuntimeMusicId")
        if id and states[id] and model:GetAttribute("WCE_MusicEnabled")~=false then candidates[id]=model end
    end
    local relevant={}
    local room=listener and Rules.roomAt(rooms,root.Position)
    for id,state in pairs(states) do
        local model=candidates[id]
        local emitter,track
        if model then emitter,track=source(model) end
        local rec=records[id]
        if not listener or not emitter or now>=state.EndAt then
            remove(id)
        else
            local distance=(listener-emitter.WorldPosition).Magnitude
            local speakerRoom,sourceBounds=Rules.roomAt(rooms,emitter.WorldPosition)
            local minRange,maxRange=Rules.distances(cfg,track.RollOffMinDistance,track.RollOffMaxDistance,
                sourceBounds,model:GetAttribute("WCE_MusicAutoRoomRange"))
            if distance>=maxRange+12 then remove(id)
            else
                local sameRoom=room==speakerRoom
                local blocked=sameRoom and room==nil and distance<maxRange and occlusion(exclude,listener,emitter.WorldPosition) or 0
                local outside=not sameRoom and Rules.outsideDistance(sourceBounds,root.Position) or nil
                local gain,lo,mid,hi=Rules.mix(cfg,distance,sameRoom,blocked,maxRange,outside)
                local target=gain*math.clamp(track.Volume,0,1)*math.clamp(state.Volume,0,1)
                local audible=target*math.clamp((maxRange-distance)/math.max(1,maxRange-minRange),0,1)
                relevant[#relevant+1]={Id=id,State=state,Model=model,Emitter=emitter,Track=track,Distance=distance,
                    Min=minRange,Max=maxRange,Gain=target,Low=lo,Mid=mid,High=hi,Audible=audible,Direct=sameRoom and blocked<.5}
            end
        end
    end
    table.sort(relevant,function(a,b)
        if a.Direct~=b.Direct then return a.Direct end
        if a.Audible~=b.Audible then return a.Audible>b.Audible end
        return a.Id<b.Id
    end)
    local chosen={}
    for index,v in ipairs(relevant) do
        -- One dominant local source; other rooms remain audible, but subdued.
        -- Limit simultaneous decoded streams on lower-end devices.
        if index<=(cfg.MaxLocalMusicSources or 4) and v.Audible>.001 then
            local rec=records[v.Id]
            if rec and (rec.Model~=v.Model or rec.Emitter~=v.Emitter or rec.Track~=v.Track or rec.Sequence~=v.State.Sequence) then
                remove(v.Id) rec=nil
            end
            if not rec then rec=create(v.State,v.Model,v.Emitter,v.Track,now,v.Min,v.Max) end
            chosen[v.Id]=true
            rec.Sound.RollOffMinDistance=math.min(v.Min,rec.Sound.RollOffMaxDistance-1)
            rec.Sound.RollOffMaxDistance=v.Max
            rec.Sound.RollOffMinDistance=v.Min
            rec.Distance,rec.MinRange,rec.MaxRange=v.Distance,v.Min,v.Max
            local mix=index==1 and 1 or v.Direct and 0 or relevant[1].Direct and .30 or .55
            rec.TargetGain=v.Gain*mix
            rec.TargetLow,rec.TargetMid,rec.TargetHigh=v.Low,v.Mid,v.High
        end
    end
    for id,rec in pairs(records) do
        if not chosen[id] and rec.Gain<.002 then remove(id) end
    end
end
local titleGui=Instance.new("ScreenGui")
titleGui.Name="WCE_NowPlaying" titleGui.ResetOnSpawn=false titleGui.DisplayOrder=6
local title=Instance.new("TextLabel") title.Name="Song" title.BackgroundTransparency=1
title.AnchorPoint=Vector2.new(0,1) title.Position=UDim2.new(0,14,1,game:GetService("UserInputService").TouchEnabled and -120 or -18)
title.Size=UDim2.new(.6,-14,0,44) title.Text="" title.TextWrapped=true
title.TextXAlignment=Enum.TextXAlignment.Left title.TextYAlignment=Enum.TextYAlignment.Bottom
title.TextColor3=Color3.fromRGB(230,230,255) title.Font=Enum.Font.GothamMedium title.TextSize=13
title.Visible=false title.Parent=titleGui
local max=Instance.new("UISizeConstraint") max.MaxSize=Vector2.new(360,44) max.Parent=title
local stroke=Instance.new("UIStroke") stroke.Color=Color3.fromRGB(30,0,30)
stroke.Thickness=1.3 stroke.Transparency=.15 stroke.Parent=title
titleGui.Parent=player:WaitForChild("PlayerGui")
local function showTitle()
    local strongest,best=nil,.018
    for id,rec in pairs(records) do
        if rec.Started and rec.Sound.IsPlaying and rec.Distance and rec.MaxRange then
            local gain=rec.Sound.Volume*math.clamp((rec.MaxRange-rec.Distance)/math.max(1,rec.MaxRange-rec.MinRange),0,1)
            if gain>best then strongest=id best=gain end
        end
    end
    title.Visible=strongest~=nil
    if strongest then title.Text="♪ "..tostring(states[strongest].Title).."  ·  "..records[strongest].Model.Name end
end
Run.Heartbeat:Connect(function(dt)
    local now=workspace:GetServerTimeNow()
    if now>=nextScan then nextScan=now+cfg.UpdateSeconds scan(now) end
    local volume=guiParent:GetAttribute("WCE_MusicVolume")
    volume=type(volume)=="number" and math.clamp(volume,0,1) or 1
    for id,rec in pairs(records) do
        local state=states[id]
        if not state or now>=state.EndAt or not rec.Sound.Parent or not rec.Emitter:IsDescendantOf(workspace)
            or not Tags:HasTag(rec.Model,"WCE_MusicSpeaker") or rec.Model:GetAttribute("WCE_MusicEnabled")==false
            or rec.Model:GetAttribute("WCE_RuntimeMusicId")~=id then remove(id)
        else
            if not rec.Started and Rules.activeAt(state,now) then
                if rec.Sound.IsLoaded and rec.Sound.TimeLength>0 then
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
            rec.Sound.Volume=rec.Started and rec.Gain*endFade*volume*(cfg.MasterGain or 1) or 0
            rec.EQ.LowGain=rec.Low rec.EQ.MidGain=rec.Mid rec.EQ.HighGain=rec.High
        end
    end
    showTitle()
end)
