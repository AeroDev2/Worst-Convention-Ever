-- WCE v1.0.7 | bounded server-owned spatial event SFX, no music.
local Debris=game:GetService("Debris")
local SoundService=game:GetService("SoundService")
local Audio={}
function Audio.play(ctx,key,parent,seconds,loop)
    local def=ctx.config.EventSounds and ctx.config.EventSounds[key]
    if not def or not (def.Id or def.Path) then return nil end
    if not parent then parent=SoundService end
    if parent~=SoundService and not parent:IsDescendantOf(workspace) then return nil end
    local ok,sound=pcall(function()
        local s=Instance.new("Sound")
        s.Name="WCE_Event_"..key s.SoundId=def.Path or ("rbxassetid://"..tostring(def.Id))
        s.Volume=math.clamp(def.Volume or .3,0,1)
        s.RollOffMode=Enum.RollOffMode.InverseTapered
        s.RollOffMinDistance=8 s.RollOffMaxDistance=math.max(12,def.Range or 42)
        s.Looped=loop==true or (loop==nil and def.Loop==true) s.Parent=parent s:Play()
        Debris:AddItem(s,math.clamp(seconds or (s.Looped and 180 or 6),1,240))
        return s
    end)
    if ok then return sound end
    return nil
end
function Audio.stop(sound)
    if sound then sound:Destroy() end
end
return Audio
