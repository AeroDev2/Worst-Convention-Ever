-- v1.1.22 | One song from one physical speaker per server.
-- Shared atomic playback state uses server time; no server Sounds are played.
-- A runtime speaker ID cannot be copied by duplicating a model in Edit mode.
local RS=game:GetService("ReplicatedStorage")
local Tags=game:GetService("CollectionService")
local Http=game:GetService("HttpService")
local shared=RS:WaitForChild("WCE")
local cfg=require(shared:WaitForChild("Config")).Music
local Rules=require(shared:WaitForChild("MusicRules"))
if not cfg then return end

local sequence=0
local speakerIds=setmetatable({},{__mode="k"})
local speakerById={}
local nextSpeakerId=0
local played={}
local active,lastTrack,lastSpeaker
local gapUntil=0
local random=Random.new()
local lastReport
local function report(message)
    if lastReport~=message then lastReport=message print("[WCE Music] "..message) end
end
local function publish(state)
    -- One attribute update is atomic for clients, unlike separate Start/ID values.
    shared:SetAttribute("WCE_MusicPlayback",state and Http:JSONEncode(state) or "")
end
publish(nil)

local function scanSpeakers()
    local ids,live={},{}
    local models=Tags:GetTagged("WCE_MusicSpeaker")
    table.sort(models,function(a,b) return a:GetFullName()<b:GetFullName() end)
    for _,model in ipairs(models) do
        local emitter=model:FindFirstChild("WCE_SpeakerEmitter",true)
        local settings=emitter and emitter:FindFirstChild("WCE_Track")
        if model:IsDescendantOf(workspace) and emitter and emitter:IsA("Attachment")
            and emitter.Parent and emitter.Parent:IsA("BasePart") and settings and settings:IsA("Sound") then
            -- Old per-speaker audio is configuration only: no legacy global sound.
            if settings.Playing then settings.Playing=false end
            if model:GetAttribute("WCE_MusicEnabled")==false then
                model:SetAttribute("WCE_CurrentTrack",nil)
                model:SetAttribute("WCE_CurrentTrackId",nil)
            else
                local id=speakerIds[model]
                if not id then nextSpeakerId+=1 id=nextSpeakerId speakerIds[model]=id end
                if model:GetAttribute("WCE_RuntimeMusicId")~=id then model:SetAttribute("WCE_RuntimeMusicId",id) end
                live[id]=model
                ids[#ids+1]=id
                if not active or active.Speaker~=id then
                    if model:GetAttribute("WCE_CurrentTrack")~=nil then model:SetAttribute("WCE_CurrentTrack",nil) end
                    if model:GetAttribute("WCE_CurrentTrackId")~=nil then model:SetAttribute("WCE_CurrentTrackId",nil) end
                end
            end
        end
    end
    speakerById=live
    return ids
end
local function scanTracks()
    local base=workspace:FindFirstChild("WCEMap")
    local folder=base and base:FindFirstChild("MusicPlaylist")
    local result={}
    if folder then
        local entries=folder:GetChildren()
        table.sort(entries,function(a,b) return a.Name<b.Name end)
        for _,entry in ipairs(entries) do
            if entry:IsA("Sound") then
                if entry.Playing then entry.Playing=false end
                local id=Rules.assetId(entry.SoundId)
                local duration=entry:GetAttribute("DurationSeconds")
                if id and Rules.validDuration(duration) and entry:GetAttribute("WCE_MusicEnabled")~=false then
                    result[#result+1]={Id=id,Duration=duration,Name=entry.Name,Volume=math.clamp(entry.Volume,0,1),Entry=entry}
                end
            end
        end
    end
    return result
end
local function stillValid(state,tracks)
    if not speakerById[state.Speaker] then return false end
    for _,track in ipairs(tracks) do
        if track.Entry==state.Entry and track.Id==state.Id then return true end
    end
    return false
end
while true do
    local now=workspace:GetServerTimeNow()
    local speakers=scanSpeakers()
    local tracks=scanTracks()
    if active and (now>=active.EndAt or not stillValid(active,tracks)) then
        -- Stop the old source first. The client also stops at EndAt even
        -- if this replication update is late or the object is streamed out.
        local previous=active.Model
        if previous and previous.Parent then
            previous:SetAttribute("WCE_CurrentTrack",nil)
            previous:SetAttribute("WCE_CurrentTrackId",nil)
        end
        active=nil
        publish(nil)
        gapUntil=now+cfg.TrackGapSeconds
    end
    if not active and now>=gapUntil then
        if #speakers==0 then
            report("No configured physical speakers. Run WorldSetup.music() in Edit mode and save.")
        elseif #tracks==0 then
            report("No playable playlist entries. Assign authorized audio IDs under WCEMap/MusicPlaylist.")
        else
            local speaker=Rules.nextSpeaker(speakers,lastSpeaker)
            local track=Rules.nextTrack(tracks,played,lastTrack,function(n) return random:NextInteger(1,n) end)
            if track and speaker then
                sequence+=1
                local starts=now+cfg.StartLeadSeconds
                local state={Sequence=sequence,Id=track.Id,Title=track.Name,Speaker=speaker,
                    StartAt=starts,EndAt=starts+track.Duration,Volume=track.Volume}
                publish(state)
                local model=speakerById[speaker]
                active={Speaker=speaker,Id=track.Id,EndAt=state.EndAt,Entry=track.Entry,Model=model}
                model:SetAttribute("WCE_CurrentTrack",track.Name)
                model:SetAttribute("WCE_CurrentTrackId",track.Id)
                lastTrack,lastSpeaker=track.Id,speaker
                report("Now playing: "..track.Name.." | "..track.Id.." | "..speakerById[speaker]:GetFullName())
            end
        end
    end
    task.wait(.25)
end
