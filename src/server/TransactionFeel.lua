-- Presentation only. No scheduler, asset loading, or authority over transactions.
local Players=game:GetService("Players")
local F={}
function F.enabled(ctx)
    return ctx.config.TransactionFeel and ctx.config.TransactionFeel.Enabled==true
end
function F.browseSeconds(ctx)
    return F.enabled(ctx) and math.clamp(tonumber(ctx.config.TransactionFeel.NPCBrowseSeconds) or .55,0,.9) or 0
end
function F.receipt(ctx,p,message)
    if F.enabled(ctx) and ctx.send then
        if pcall(ctx.send,ctx,p,"CommerceReceipt",{Text=message}) then return end
    end
    ctx:notice(p,message)
end
function F.snapshot(ctx,s,id,root)
    if not F.enabled(ctx) then return nil end
    local ok,scene=pcall(function()
        local pile=s.Piles and s.Piles[id]
        local unit=pile and pile.Units[#pile.Units]
        if not unit or not unit:IsDescendantOf(workspace) or not root or not root:IsDescendantOf(workspace) then return nil end
        return {Display=unit,Position=unit:GetPivot().Position,Root=root}
    end)
    return ok and scene or nil
end
function F.scene(ctx,phase,scene)
    if not F.enabled(ctx) or not scene then return end
    -- A cosmetic failure must never change the purchase outcome or NPC route.
    pcall(function()
        if not scene.Root:IsDescendantOf(workspace) then return end
        local radius=math.clamp(tonumber(ctx.config.TransactionFeel.Radius) or 36,8,48)
        local payload={Phase=phase,Position=scene.Position,Root=scene.Root,
            Display=phase=="Preview" and scene.Display or nil,Radius=radius}
        for _,p in ipairs(Players:GetPlayers()) do
            local root=p.Character and p.Character:FindFirstChild("HumanoidRootPart")
            if root and (not ctx.readyPlayers or ctx.readyPlayers[p]) and (root.Position-scene.Position).Magnitude<=radius then
                pcall(ctx.send,ctx,p,"CommerceScene",payload)
            end
        end
    end)
end
return F
