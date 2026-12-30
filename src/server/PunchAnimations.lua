-- WCE v1.1.9 | Published/stock clips only. No generated poses, C0 or Transform changes.
local SS=game:GetService("ServerStorage")
local Run=game:GetService("RunService")
local U=require(script.Parent.Util)
local A={}
A.__index=A
-- The R6 Full Punch candidate is reported by community animation lists; its
-- ownership/loadability is not confirmed here. The fallback and R15 jab are
-- Roblox's stock lunge clips, and the brief reactions are stock non-loop
-- fall clips used provisionally for a stumble, not dedicated hurt animations.
-- https://devforum.roblox.com/t/r6-to-r15-animation-list-from-roblox/4079574
local definitions={
    PunchR6={Id="rbxassetid://204062532",Fallback="rbxassetid://129967478",Note="Full Punch candidate; stock lunge fallback"},
    PunchR15={Id="rbxassetid://12521002003",Note="Roblox migrated R6 lunge; provisional unarmed jab"},
    HitR6={Id="rbxassetid://125750759",Note="Roblox stock non-loop fall; brief provisional flinch"},
    HitR15={Id="rbxassetid://13842624498",Note="Roblox migrated non-loop fall; brief provisional flinch"},
}
local function folder(parent,name,create)
    local child=parent:FindFirstChild(name)
    if child then assert(child:IsA("Folder"),name.." must be a Folder") return child end
    if create then child=Instance.new("Folder") child.Name=name child.Parent=parent return child end
end
local function validId(id)
    return type(id)=="string" and id:match("^rbxassetid://[1-9]%d*$")~=nil
end
-- One-time editable slots, never reset a creator's chosen asset ID.
function A.setup()
    assert(Run:IsStudio() and not Run:IsRunning(),"Run combat animation setup in Studio Edit mode.")
    local f=folder(folder(SS,"WCEAssets",true),"CombatAnimations",true)
    for key,def in pairs(definitions) do
        local a=f:FindFirstChild(key)
        if not a then
            a=Instance.new("Animation") a.Name=key a.AnimationId=def.Id
            a:SetAttribute("WCE_DefaultDescription",def.Note) a.Parent=f
        end
        assert(a:IsA("Animation"),key.." must be an Animation")
        print("[WCE Punch Animation] "..key.." = "..a.AnimationId)
    end
    return f
end
local function rig(hum)
    return hum.RigType==Enum.HumanoidRigType.R15 and "R15" or "R6"
end
local function alive(model)
    local h=model and model:FindFirstChildOfClass("Humanoid")
    local root=model and U.part(model,"HumanoidRootPart")
    return h and root and h.Health>0 and not U.isDown(model) and model:IsDescendantOf(workspace) and h,root
end
function A.motionWeight(kind)
    -- Always partial, even if the player starts walking mid-action. With
    -- both tracks active their action weight sum is still below 1.0, so
    -- existing Core/Movement tracks can contribute on keyed joints.
    return kind=="Punch" and .62 or .32
end
function A.new(cfg)
    local self=setmetatable({cfg=cfg,ids={},records={},failed={},warned={}},A)
    local ok,f=pcall(function()
        local storage=folder(SS,"WCEAssets",false)
        return storage and folder(storage,"CombatAnimations",false)
    end)
    if not ok then warn("[WCE Punch Animation] "..tostring(f)) f=nil end
    for key,def in pairs(definitions) do
        local a=f and f:FindFirstChild(key)
        self.ids[key]=a and a:IsA("Animation") and validId(a.AnimationId) and a.AnimationId or def.Id
    end
    return self
end
function A:warnOnce(key,message)
    if self.warned[key] then return end
    self.warned[key]=true warn("[WCE Punch Animation] "..message)
end
function A:destroyEntry(entry)
    if not entry then return end
    if entry.Track then pcall(function() entry.Track:Stop(.05) entry.Track:Destroy() end) end
    if entry.Asset then entry.Asset:Destroy() end
end
function A:forget(hum)
    local r=self.records[hum] if not r then return end
    self.records[hum]=nil
    if r.Conn then r.Conn:Disconnect() end
    for _,e in pairs(r.Tracks) do self:destroyEntry(e) end
end
function A:getTrack(hum,key)
    local r=self.records[hum]
    if not r then
        r={Tracks={},Loading={}} self.records[hum]=r
        r.Conn=hum.Destroying:Connect(function() self:forget(hum) end)
    end
    if r.Loading[key] then return end
    local entry=r.Tracks[key]
    local def=definitions[key]
    local primary=self.ids[key]
    local fallback=def.Fallback or (primary~=def.Id and def.Id)
    local id=not self.failed[primary] and primary or fallback
    if not id or self.failed[id] then return end
    if entry and entry.Id==id then return entry end
    if entry then self:destroyEntry(entry) r.Tracks[key]=nil end
    r.Loading[key]=true
    local asset=Instance.new("Animation") asset.Name="WCE_"..key asset.AnimationId=id
    local ok,track=pcall(function()
        local animator=hum:FindFirstChildOfClass("Animator")
        if not animator then animator=Instance.new("Animator") animator.Parent=hum end
        return animator:LoadAnimation(asset)
    end)
    r.Loading[key]=nil
    if self.records[hum]~=r or not hum.Parent then
        if ok and track then track:Destroy() end asset:Destroy() return
    end
    if not ok or not track then
        asset:Destroy() self.failed[id]=true
        self:warnOnce(id,key.." failed to load "..id.."; see CombatAnimations slots.")
        -- Try one different stock source if present, never loop the same ID.
        if id==primary and fallback and fallback~=id then return self:getTrack(hum,key) end
        return
    end
    track.Priority=Enum.AnimationPriority.Action
    track.Looped=false
    entry={Id=id,Track=track,Asset=asset,Serial=0}
    r.Tracks[key]=entry
    -- LoadAnimation can return before content is available or denied. Detect
    -- tracks that never loaded; retire only this bad clip, not locomotion.
    task.delay(3,function()
        if self.records[hum]~=r or r.Tracks[key]~=entry or track.Length>0 then return end
        self.failed[id]=true r.Tracks[key]=nil self:destroyEntry(entry)
        self:warnOnce(id,key.." did not load "..id.."; check asset permissions.")
        if hum.Parent and not self.failed[def.Fallback or def.Id] then
            pcall(self.getTrack,self,hum,key)
        end
    end)
    return entry
end
function A:prepare(model)
    task.spawn(function()
        local h=alive(model)
        if not h then return end
        for _,kind in ipairs({"Punch","Hit"}) do
            local ok,err=pcall(self.getTrack,self,h,kind..rig(h))
            if not ok then self:warnOnce(kind.."prepare",tostring(err)) end
        end
    end)
end
function A:play(model,kind,stillValid)
    local requested=os.clock()
    task.spawn(function()
        local ok,err=pcall(function()
            local h=alive(model)
            if not h or (stillValid and not stillValid()) then return end
            local entry=self:getTrack(h,kind..rig(h))
            if not entry or not h.Parent or U.isDown(model) or h.Health<=0
                or os.clock()-requested>.35 or (stillValid and not stillValid()) then return end
            local t=entry.Track
            local duration=kind=="Punch" and self.cfg.AttackSeconds or self.cfg.HitSeconds
            local speed=t.Length>0 and math.clamp(t.Length/duration,1,3) or 1.25
            entry.Serial+=1 local serial=entry.Serial
            if t.IsPlaying then t:Stop(.04) end
            t:Play(.055,A.motionWeight(kind),speed)
            -- Fade only our own track. No WalkSpeed, MoveTo, input, state,
            -- joint, ragdoll, velocity or existing locomotion modifications.
            task.delay(duration,function()
                if entry.Serial==serial then pcall(function() t:Stop(.10) end) end
            end)
        end)
        if not ok then self:warnOnce(kind.."play",tostring(err)) end
    end)
end
function A:stop(model,kind)
    local hum=model and model:FindFirstChildOfClass("Humanoid")
    local r=hum and self.records[hum]
    local entry=r and r.Tracks[kind..rig(hum)]
    if entry then entry.Serial+=1 pcall(function() entry.Track:Stop(.08) end) end
end
return A
