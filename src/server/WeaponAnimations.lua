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
    if mode~="Sword" and mode~="Polearm" and mode~="Gun" then return end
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
                local t=track(animator,id,Enum.AnimationPriority.Action2,false)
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
    if t then pcall(function() t:Play(.08,1,1) end) end
end
function W.clear(e)
    e.Disposed=true
    for _,key in ipairs({"AttackTrack","CarryTrack"}) do
        if e[key] then pcall(function() e[key]:Stop(.08) e[key]:Destroy() end) e[key]=nil end
    end
end
return W