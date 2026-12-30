-- Stock animation playback only; no C0/Transform animation or generated poses.
local W={}
local missing={}
local function report(key,text)
    if not missing[key] then missing[key]=true warn("[WCE Weapon Animation] "..text) end
end
local function track(animator,id,priority,loop)
    local a=Instance.new("Animation") a.AnimationId="rbxassetid://"..id
    local ok,t=pcall(animator.LoadAnimation,animator,a)
    a:Destroy()
    if not ok or not t then report(tostring(id),"Asset "..id.." failed: "..tostring(t)) return nil end
    t.Looped=loop t.Priority=priority
    return t
end
function W.load(ctx,e,item,hum)
    local mode=item.GearKind
    if mode~="Sword" and mode~="Polearm" and mode~="Gun" and mode~="Laser" and mode~="Fish" then return end
    e.AttackDuration=({Sword=.55,Polearm=.68,Gun=.4,Laser=.35,Fish=.48})[mode]
    local cfg=ctx.config.WeaponAnimations or {}
    local rig=hum.RigType==Enum.HumanoidRigType.R15 and "R15" or "R6"
    local id=cfg[mode] and cfg[mode][rig]
    local override=e.Model:GetAttribute("WCE_AttackAnimation"..rig)
    if type(override)=="number" and override>0 then id=override end
    if type(id)~="number" or id<=0 then
        report(mode..rig,mode.." "..rig.." has no configured attack animation. No synthetic motion used.")
        id=nil
    end
    task.spawn(function()
        if e.Disposed then return end
        local success,err=pcall(function()
            local animator=hum:FindFirstChildOfClass("Animator")
            if not animator then animator=Instance.new("Animator") animator.Parent=hum end
            if id then
                local t=track(animator,id,Enum.AnimationPriority.Action,false)
                if t then if e.Disposed then t:Destroy() else e.AttackTrack=t end end
            end

        end)
        if not success then report(mode..rig.."load",tostring(err)) end
    end)
end
function W.update(e,down)
    -- Never play a full-body tool-idle animation over NPC locomotion.
    if down and e.AttackTrack and e.AttackTrack.IsPlaying then
        pcall(function() e.AttackTrack:Stop(.12) end)
    end
end
function W.play(e)
    local t=e.AttackTrack
    if not t then return end
    local duration=e.AttackDuration or .55
    e.AttackSerial=(e.AttackSerial or 0)+1
    local serial=e.AttackSerial
    pcall(function()
        if t.IsPlaying then t:Stop(.04) end
        local speed=t.Length>0 and math.clamp(t.Length/duration,1,3) or 1
        t:Play(.06,.62,speed)
    end)
    task.delay(duration,function()
        if e.AttackSerial==serial then pcall(function() t:Stop(.1) end) end
    end)
end
function W.clear(e,finishAttack)
    e.Disposed=true
    for _,key in ipairs({"AttackTrack","CarryTrack"}) do
        local t=e[key]
        if t then
            e[key]=nil
            local function destroy() pcall(function() t:Stop(.08) t:Destroy() end) end
            -- The final thrown fish leaves the hand immediately, but its
            -- already-started throw action can finish (bounded lifetime).
            if finishAttack and key=="AttackTrack" and t.IsPlaying then
                task.delay((e.AttackDuration or .55)+.12,destroy)
            else destroy() end
        end
    end
end
return W