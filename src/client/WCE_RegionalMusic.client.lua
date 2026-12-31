-- v1.1.19 | One synchronized spatial playback per local listener/speaker.
-- Server-authored Sound objects are editable settings only, never globally
-- playing. Client-owned instances provide independent room EQ and crossfades.
local Players=game:GetService("Players")
local RS=game:GetService("ReplicatedStorage")
local Run=game:GetService("RunService")
local Tags=game:GetService("CollectionService")
local player=Players.LocalPlayer
local shared=RS:WaitForChild("WCE")
local cfg=require(shared:WaitForChild("Config")).Music
local Rules=require(shared:WaitForChild("MusicRules"))
if not cfg then return end
local records={}
local rooms={}
local nextScan,nextRooms=0,0
local warned=setmetatable({},{__mode="k"})
local function remove(model)
    local rec=records[model]
    if rec then rec.Sound:Destroy() records[model]=nil end
end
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
    -- Explicit authored tags/volumes, then the map's already existing rooms.
    for _,p in ipairs(Tags:GetTagged("WCE_MusicRoom")) do add(p,30) end
    local base=workspace:FindFirstChild("WCEMap")
    read(base and base:FindFirstChild("MusicRooms"),25)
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
local function create(model,emitter,track)
    local rec=records[model]
    if rec and (rec.Emitter~=emitter or rec.Track~=track or rec.Id~=track.SoundId) then remove(model) rec=nil end
    if rec then return rec end
    if not track.SoundId:match("^rbxassetid://[1-9]%d*$") then
        if not warned[model] then
            warned[model]=true warn("[WCE Music] "..model.Name.." needs an uploaded/authorized SoundId on WCE_Track.")
        end
        return
    end
    warned[model]=nil
    local sound=Instance.new("Sound")
    sound.Name="WCE_LocalMusic" sound.SoundId=track.SoundId sound.Looped=true sound.Volume=0
    sound.RollOffMode=Enum.RollOffMode.InverseTapered
    sound.RollOffMinDistance=math.clamp(track.RollOffMinDistance,1,100)
    sound.RollOffMaxDistance=math.max(sound.RollOffMinDistance+1,math.min(track.RollOffMaxDistance,cfg.MaxDistance))
    sound.PlaybackSpeed=math.clamp(track.PlaybackSpeed,.5,2)
    local eq=Instance.new("EqualizerSoundEffect") eq.Name="WCE_RoomMuffle" eq.Parent=sound
    sound.Parent=emitter
    sound:Play()
    rec={Emitter=emitter,Track=track,Sound=sound,EQ=eq,Id=track.SoundId,Gain=0,Low=0,Mid=0,High=0,
        TargetGain=0,TargetLow=0,TargetMid=0,TargetHigh=0,StartedAt=os.clock()}
    records[model]=rec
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
    -- Set all unseen targets silent; remove objects deleted or streamed out.
    for model,rec in pairs(records) do
        rec.TargetGain=0
        if not rec.Sound.Parent or not rec.Emitter:IsDescendantOf(workspace) or not Tags:HasTag(model,"WCE_MusicSpeaker") then remove(model) end
    end
    if not listener then return end
    local room=Rules.roomAt(rooms,root.Position)
    local candidates={}
    local exclude={}
    local runtime=workspace:FindFirstChild("WCE_Runtime")
    if runtime then table.insert(exclude,runtime) end
    for _,p in ipairs(Players:GetPlayers()) do if p.Character then table.insert(exclude,p.Character) end end
    for _,model in ipairs(Tags:GetTagged("WCE_MusicSpeaker")) do
        local emitter,track=source(model)
        if emitter and model:GetAttribute("WCE_MusicEnabled")~=false then
            local distance=(listener-emitter.WorldPosition).Magnitude
            if distance<cfg.MaxDistance+12 then
                table.insert(candidates,{Model=model,Emitter=emitter,Track=track,Distance=distance})
            end
            table.insert(exclude,model)
        end
    end
    table.sort(candidates,function(a,b) return a.Distance<b.Distance end)
    local totalGain=0
    local active={}
    for i=1,math.min(#candidates,cfg.MaxSpeakers) do
        local c=candidates[i]
        local rec=create(c.Model,c.Emitter,c.Track)
        if rec then
            rec.Sound.RollOffMinDistance=math.clamp(c.Track.RollOffMinDistance,1,100)
            rec.Sound.RollOffMaxDistance=math.max(rec.Sound.RollOffMinDistance+1,math.min(c.Track.RollOffMaxDistance,cfg.MaxDistance))
            local speakerRoom=Rules.roomAt(rooms,c.Emitter.WorldPosition)
            local sameRoom=room==speakerRoom
            -- Distinct room boundaries are sufficient; trace only when
            -- geometry could further distinguish unmarked/open spaces.
            local blocked=sameRoom and room==nil and c.Distance<cfg.MaxDistance and occlusion(exclude,listener,c.Emitter.WorldPosition) or 0
            local gain,lo,mid,hi=Rules.mix(cfg,c.Distance,sameRoom,blocked)
            rec.TargetGain=gain*math.clamp(c.Track.Volume,0,1)
            rec.TargetLow,rec.TargetMid,rec.TargetHigh=lo,mid,hi
            rec.LastNearby=now
            active[#active+1]=rec totalGain+=rec.TargetGain
        end
    end
    -- Only attenuate if several adjacent full-volume speakers overlap.
    local mixScale=totalGain>1.2 and 1.2/totalGain or 1
    for _,rec in ipairs(active) do rec.TargetGain*=mixScale end
    for model,rec in pairs(records) do
        if now-(rec.LastNearby or rec.StartedAt)>8 and rec.Gain<.003 then remove(model) end
    end
end
Run.Heartbeat:Connect(function(dt)
    local now=os.clock()
    if now>=nextScan then nextScan=now+cfg.UpdateSeconds scan(now) end
    for model,rec in pairs(records) do
        if not rec.Sound.Parent then records[model]=nil
        else
            if not rec.Synchronized and rec.Sound.IsLoaded and rec.Sound.TimeLength>0 then
                -- Shared server clock lets late joiners / returning listeners
                -- hear the loop at its current phase, not start it over.
                if not rec.Sound.IsPlaying then rec.Sound:Play() end
                rec.Sound.TimePosition=(workspace:GetServerTimeNow()*rec.Sound.PlaybackSpeed)%rec.Sound.TimeLength
                rec.Synchronized=true
            elseif not rec.Synchronized and now-rec.StartedAt>20 and not warned[model] then
                warned[model]=true warn("[WCE Music] Audio did not load: "..model.Name.." | check asset permission/moderation.")
            end
            rec.Gain=Rules.approach(rec.Gain,rec.TargetGain,dt,cfg.FadeSeconds)
            rec.Low=Rules.approach(rec.Low,rec.TargetLow,dt,cfg.FadeSeconds)
            rec.Mid=Rules.approach(rec.Mid,rec.TargetMid,dt,cfg.FadeSeconds)
            rec.High=Rules.approach(rec.High,rec.TargetHigh,dt,cfg.FadeSeconds)
            rec.Sound.Volume=rec.Synchronized and rec.Gain or 0
            rec.EQ.LowGain=rec.Low rec.EQ.MidGain=rec.Mid rec.EQ.HighGain=rec.High
        end
    end
end)
