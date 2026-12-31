-- v1.1.25 | Independent physical speakers, globally unique simultaneous audio IDs.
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
local active,gaps,lastTrack={},{},{}
local lastSpeaker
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
        if #ids>=(cfg.MaxSpeakers or 24) then break end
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
                if not active[id] then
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
    local changed=false
    local used={}
    for id,record in pairs(active) do
        if now>=record.EndAt or not stillValid(record,tracks) then
            if record.Model and record.Model.Parent then
                record.Model:SetAttribute("WCE_CurrentTrack",nil)
                record.Model:SetAttribute("WCE_CurrentTrackId",nil)
            end
            active[id]=nil
            gaps[id]=now+cfg.TrackGapSeconds
            changed=true
        else
            used[record.Id]=true
        end
    end
    -- Fair allocation even when the number of enabled speakers exceeds
    -- the number of unique tracks. Never reuse an ID while it is assigned.
    local first=Rules.nextSpeaker(speakers,lastSpeaker)
    local index=1
    for i,id in ipairs(speakers) do if id==first then index=i break end end
    for offset=0,#speakers-1 do
        local speaker=speakers[(index+offset-1)%#speakers+1]
        if not active[speaker] and now>=(gaps[speaker] or 0) then
            local available={}
            for _,track in ipairs(tracks) do
                if not used[track.Id] then available[#available+1]=track end
            end
            local track=Rules.nextTrack(available,{},lastTrack[speaker],function(n) return random:NextInteger(1,n) end)
            if track then
                sequence+=1
                local starts=now+cfg.StartLeadSeconds
                local state={Sequence=sequence,Id=track.Id,Title=track.Name,Speaker=speaker,
                    StartAt=starts,EndAt=starts+track.Duration,Volume=track.Volume}
                local model=speakerById[speaker]
                active[speaker]={Speaker=speaker,Id=track.Id,EndAt=state.EndAt,Entry=track.Entry,Model=model,State=state}
                used[track.Id]=true
                lastTrack[speaker],lastSpeaker=track.Id,speaker
                model:SetAttribute("WCE_CurrentTrack",track.Name)
                model:SetAttribute("WCE_CurrentTrackId",track.Id)
                print("[WCE Music] Now playing: "..track.Name.." | "..track.Id.." | "..model:GetFullName())
                changed=true
            end
        end
    end
    if changed then
        local schedule={}
        for _,record in pairs(active) do schedule[#schedule+1]=record.State end
        table.sort(schedule,function(a,b) return a.Speaker<b.Speaker end)
        publish(schedule)
    end
    if #speakers==0 then
        report("No configured physical speakers. Run WorldSetup.music() in Edit mode and save.")
    elseif #tracks==0 then
        report("No playable playlist entries. Assign authorized audio IDs under WCEMap/MusicPlaylist.")
    end
    task.wait(.25)
end
