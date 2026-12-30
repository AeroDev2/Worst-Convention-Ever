-- Visual-only pose relay: no aim, movement, tool or combat authority.
local Players=game:GetService("Players")
local RS=game:GetService("ReplicatedStorage")
local Rules=require(RS.WCE.LookRules)
local U=require(script.Parent.Util)
local L={}
function L.install(ctx,remote)
    local recent={}
    local cfg=ctx.config.FirstPerson
    local function clear(p)
        local r=recent[p]
        if r and r.Character and r.Character.Parent then r.Character:SetAttribute("WCE_LookPose",nil) end
        recent[p]=nil
    end
    local function allowed(p,char)
        if not cfg.Enabled or p.Character~=char or not char or not char:IsDescendantOf(workspace)
            or U.isDown(char) or (ctx.rigs and ctx.rigs.players[p] and ctx.rigs.players[p].Busy) then return false end
        local h=char:FindFirstChildOfClass("Humanoid")
        return h and h.Health>0 and not h.Sit and not h.SeatPart
    end
    remote.OnServerEvent:Connect(function(p,char,pose)
        -- Validate the supplied character before dereferencing anything.
        if typeof(char)~="Instance" or char~=p.Character then return end
        local r=recent[p]
        if pose==nil then clear(p) return end
        if typeof(pose)~="Vector3" or not Rules.valid(cfg,pose.X,pose.Y,pose.Z) then return end
        local now=os.clock()
        if r and now-r.At<.075 then return end
        if not allowed(p,char) then clear(p) return end
        if r and r.Character~=char then clear(p) end
        recent[p]={At=now,Character=char}
        if char:GetAttribute("WCE_LookPose")~=pose then char:SetAttribute("WCE_LookPose",pose) end
    end)
    Players.PlayerRemoving:Connect(clear)
    task.spawn(function()
        while not ctx.profiles.closing do
            task.wait(.4)
            local now=os.clock()
            for p,r in pairs(recent) do
                if now-r.At>.85 or not allowed(p,r.Character) then clear(p) end
            end
        end
        for p in pairs(recent) do clear(p) end
    end)
end
return L
