-- WCE v1.1.6 | rig-aware locomotion and seating, exact wizard art retained.
local U=require(script.Parent.Util)
local A={}
local STOCK={
    R6={Idle="rbxassetid://180435571",Walk="rbxassetid://180426354",Sit="rbxassetid://178130996",Cheer="rbxassetid://129423030",Boo="rbxassetid://128853357"},
    R15={Idle="rbxassetid://507766666",Walk="rbxassetid://507777826",Sit="rbxassetid://2506281703",Cheer="rbxassetid://5915779043",CheerFallback="rbxassetid://507770677",Boo="rbxassetid://507770453"},
}
local function rigType(r)
    if r.Model:FindFirstChild("UpperTorso") and r.Model:FindFirstChild("LeftUpperLeg") then return "R15" end
    if r.Model:FindFirstChild("Torso") and r.Model:FindFirstChild("Left Leg") then return "R6" end
    return r.Hum.RigType==Enum.HumanoidRigType.R15 and "R15" or "R6"
end
local function load(r,info)
    info.Loading=true
    task.spawn(function()
        local ok,err=pcall(function()
            local animator=r.Hum:FindFirstChildOfClass("Animator") or Instance.new("Animator")
            animator.Parent=r.Hum
            local overrides=r.Model:FindFirstChild("WCEAnimations")
            for name,id in pairs(STOCK[rigType(r)]) do
                if r.Anim~=info or not r.Model.Parent then break end
                if not info.Tracks[name] then
                    local asset=Instance.new("Animation")
                    asset.Name="WCE_"..name
                    local choice=overrides and overrides:FindFirstChild(name)
                    asset.AnimationId=choice and choice:IsA("Animation") and choice.AnimationId or id
                    table.insert(info.Assets,asset)
                    local loaded,track=pcall(function() return animator:LoadAnimation(asset) end)
                    if loaded and track then
                        if r.Anim~=info then track:Destroy() break end
                        local reaction=name=="Cheer" or name=="CheerFallback" or name=="Boo"
                        track.Looped=not reaction
                        track.Priority=reaction and Enum.AnimationPriority.Action3 or name=="Sit" and Enum.AnimationPriority.Action or name=="Walk" and Enum.AnimationPriority.Movement or Enum.AnimationPriority.Idle
                        info.Tracks[name]=track
                    end
                end
            end
        end)
        info.Loading=false
        if r.Anim==info and (not ok or not info.Tracks.Walk or not info.Tracks.Idle or not info.Tracks.Sit) then
            U.warn("NPC animation load incomplete: "..r.Model.Name..". Movement remains enabled. "..tostring(err or ""))
        end
    end)
end
local function wizardJoints(r)
    -- Only direct body-to-body joints. No accessory welds, handles or tools.
    local list={}
    for _,o in ipairs(r.Model:GetDescendants()) do
        if o:IsA("Motor6D") and o.Part0 and o.Part1 and o.Part0.Parent==r.Model and o.Part1.Parent==r.Model then
            local signs={["Left Leg"]=1,["Right Leg"]=-1,LeftUpperLeg=1,RightUpperLeg=-1,
                ["Left Arm"]=-.55,["Right Arm"]=.55,LeftUpperArm=-.55,RightUpperArm=.55}
            local sign=signs[o.Part1.Name]
            if sign then table.insert(list,{Joint=o,Base=o.C0,Sign=sign,Leg=math.abs(sign)==1}) end
        end
    end
    return list
end
function A.start(r)
    if r.Anim then return end
    local custom=r.Model:FindFirstChild("Animate")
    if r.Model:GetAttribute("WCE_CustomAnimation")==true or (custom and custom:IsA("Script") and not custom.Disabled) then
        r.Anim={Custom=true} return
    end
    local info={Tracks={},Assets={},Loading=true,LastPosition=r.Root.Position}
    if r.Kind=="Wizard" then info.Joints=wizardJoints(r) end
    r.Anim=info
    load(r,info)
end
local function restore(a)
    if not a.Fallback then return end
    for _,entry in ipairs(a.Joints or {}) do
        if entry.Joint.Parent then entry.Joint.C0=entry.Base end
    end
    a.Fallback=false a.StaticSince=nil
end
local function locomotion(a,r,now)
    local v=r.Root.AssemblyLinearVelocity
    local speed=math.sqrt(v.X*v.X+v.Z*v.Z)
    if a.LastTime and now>a.LastTime then
        local delta=r.Root.Position-a.LastPosition
        local measured=math.sqrt(delta.X*delta.X+delta.Z*delta.Z)/(now-a.LastTime)
        -- Ignore teleports, but don't mistake low AssemblyLinearVelocity
        -- between physics updates for a stationary walking NPC.
        if measured<math.max(40,r.Hum.WalkSpeed*2.5) then speed=math.max(speed,measured) end
    end
    a.LastPosition=r.Root.Position a.LastTime=now
    if speed>.75 then a.LastMove=now a.LastSpeed=speed end
    local moving=speed>.75 or now-(a.LastMove or -math.huge)<.55
    return moving,moving and math.max(speed,a.LastSpeed or 0) or 0
end
function A.react(r,positive,now)
    local a=r.Anim
    if not a or a.Custom or not a.Tracks then return end
    local key=positive and "Cheer" or "Boo"
    local track=a.Tracks[key]
    if positive and (not track or track.Length<=0) then track=a.Tracks.CheerFallback end
    if not track or track.Length<=0 then return end
    for _,name in ipairs({"Cheer","CheerFallback","Boo"}) do
        local other=a.Tracks[name]
        if other and other.IsPlaying then other:Stop(.08) end
    end
    -- Stock reaction, shortened if necessary to fit between challenge rounds.
    track:Play(.1,1,math.max(1,track.Length/1.15))
    a.ReactionUntil=now+1.2
end
-- Default Roblox point clip, already loaded as the panel "Boo" gesture.
-- A short reach, not a fabricated grab animation; normal carry follows.
function A.grab(r,now)
    local a=r.Anim
    local track=a and a.Tracks and a.Tracks.Boo
    if not track or track.Length<=0 or r.Rage or r.Panel or r.Hum.SeatPart then return false end
    track:Play(.08,.85,math.clamp(track.Length/.55,1,4))
    a.ReactionUntil=now+.6
    return true
end
function A.update(r,down,now)
    local a=r.Anim
    if not a or a.Custom then return end
    if down or a.ReactionUntil and now>=a.ReactionUntil then
        for _,name in ipairs({"Cheer","CheerFallback","Boo"}) do
            local t=a.Tracks[name]
            if t and t.IsPlaying then t:Stop(.12) end
        end
        a.ReactionUntil=nil
    end
    if down then
        if a.Now and a.Tracks[a.Now] then a.Tracks[a.Now]:Stop(.12) end
        restore(a) a.Now=nil a.LastMove=nil a.LastTime=nil a.StaticSince=nil
        return
    end
    if not a.Loading and (not a.Tracks.Walk or not a.Tracks.Sit) and not a.Retried then
        a.RetryAt=a.RetryAt or now+4
        if now>=a.RetryAt then a.Retried=true load(r,a) end
    end
    if r.Hum.SeatPart and r.Hum.Sit then
        restore(a)
        a.LastMove=nil a.LastSpeed=nil a.LastTime=nil a.LastPosition=r.Root.Position
        if a.Now~="Sit" then
            local other=a.Tracks[a.Now]
            if other then other:Stop(.12) end
            a.Now="Sit"
        end
        local seated=a.Tracks.Sit
        if seated and not seated.IsPlaying then seated:Play(.12) end
        return
    end
    if a.Now=="Sit" then
        local seated=a.Tracks.Sit
        if seated then seated:Stop(.12) end
        a.Now=nil a.LastMove=nil a.LastTime=nil a.LastPosition=r.Root.Position
    end
    local moving,speed=locomotion(a,r,now)
    local want=moving and "Walk" or "Idle"
    local track=a.Tracks[want]
    if a.Now~=want then
        local other=a.Tracks[a.Now]
        if other then other:Stop(.18) end
        a.Now=want a.StaticSince=nil
    end
    if track then
        if not track.IsPlaying then track:Play(.18) end
        if moving then track:AdjustSpeed(math.clamp(speed/12,.65,2)) end
    end
    if not moving then restore(a) a.StaticSince=nil return end
    if not a.Joints or #a.Joints==0 then return end
    -- Imported wizard can contain valid motors but an incompatible motion
    -- clip. Inspect leg transforms; if they remain at rest for long enough
    -- while physically walking, supplement only the body motor poses.
    local legMoving=false
    for _,entry in ipairs(a.Joints) do
        if entry.Leg and entry.Joint.Parent then
            local _,angle=entry.Joint.Transform:ToAxisAngle()
            if math.abs(angle)>.07 or entry.Joint.Transform.Position.Magnitude>.04 then legMoving=true break end
        end
    end
    if track and track.Length>0 and legMoving then restore(a) a.StaticSince=nil return end
    a.StaticSince=a.StaticSince or now
    if now-a.StaticSince>=1.4 then
        a.Fallback=true
        a.Phase=(a.Phase or 0)+math.clamp(now-(a.FallbackTime or now-.1),0,.25)*math.clamp(speed*.65,5,12)
        a.FallbackTime=now
        for _,entry in ipairs(a.Joints) do
            if entry.Joint.Parent then entry.Joint.C0=entry.Base*CFrame.Angles(math.sin(a.Phase)*entry.Sign*.48,0,0) end
        end
    end
end
function A.destroy(r)
    local a=r.Anim r.Anim=nil
    if not a or a.Custom then return end
    restore(a)
    for _,track in pairs(a.Tracks) do track:Stop(0) track:Destroy() end
    for _,asset in ipairs(a.Assets) do asset:Destroy() end
end
return A