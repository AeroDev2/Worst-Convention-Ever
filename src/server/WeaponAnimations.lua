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
    e.AttackDuration=({Sword=.72,Polearm=.70,Gun=.4,Laser=.35,Fish=.48,Magic=.60,Grenade=.48})[mode]
    e.AttackWeight=(mode=="Sword" or mode=="Polearm") and .96 or .72
    if not e.AttackDuration and not e.NPC then return end
    local cfg=ctx.config.WeaponAnimations or {}
    local rig=hum.RigType==Enum.HumanoidRigType.R15 and "R15" or "R6"
    local clips=cfg[mode] or (mode=="Grenade" and cfg.Fish)
    local id=clips and clips[rig]
    local override=e.Model:GetAttribute("WCE_AttackAnimation"..rig)
    if type(override)=="number" and override>0 then id=override end
    if type(id)~="number" or id<=0 then
        if e.AttackDuration then report(mode..rig,mode.." "..rig.." has no configured attack animation.") end
        id=nil
    end
    task.spawn(function()
        if e.Disposed then return end
        local success,err=pcall(function()
            local animator=hum:FindFirstChildOfClass("Animator")
            if not animator then animator=Instance.new("Animator") animator.Parent=hum end
            if id then
                local t=track(animator,id,Enum.AnimationPriority.Action2,false)
                if t then if e.Disposed then t:Destroy() else e.AttackTrack=t end end
            end
            local carry=cfg.Carry and cfg.Carry[rig]
            local holdOverride=e.Model:GetAttribute("WCE_CarryAnimation"..rig)
            local customHold=type(holdOverride)=="number" and holdOverride>0
            if customHold then carry=holdOverride end
            if e.NPC and not e.NativeKnight and carry and not e.Disposed then
                local t=track(animator,carry,Enum.AnimationPriority.Action,true)
                if t then
                    if e.Disposed then t:Destroy() else e.CarryTrack=t e.CarryBaseWeight=customHold and .9 or 1 W.update(e,false) end
                end
            end
        end)
        if not success then report(mode..rig.."load",tostring(err)) end
    end)
end
function W.update(e,down)
    if e.Disposed then return end
    if down and e.AttackTrack and e.AttackTrack.IsPlaying then
        pcall(function() e.AttackTrack:Stop(.12) end)
    end
    local carry=e.CarryTrack
    if not carry then return end
    if down or not e.Model.Parent then
        if carry.IsPlaying then carry:Stop(.12) end
        return
    end
    local swinging=e.AttackTrack and e.AttackTrack.IsPlaying
    -- The stock toolnone pose owns the carrying arm rather than letting
    -- locomotion swing it partly through the held tool. Leave custom clips
    -- at the original blend weight, and give attacks precedence as before.
    local weight=swinging and .05 or (e.CarryBaseWeight or .9)
    if not carry.IsPlaying then carry:Play(.14,weight,1)
    elseif e.CarryWeight~=weight then carry:AdjustWeight(weight,.12) end
    e.CarryWeight=weight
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
        t:Play(.06,e.AttackWeight or .72,speed)
        if e.CarryTrack then e.CarryTrack:AdjustWeight(.05,.06) e.CarryWeight=.05 end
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