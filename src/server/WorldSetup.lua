-- WCE v1.1.7.1 | Edit-mode-only setup for map artwork, no game logic installer.
local RunService=game:GetService("RunService")
local Config=require(game:GetService("ReplicatedStorage").WCE.Config)
local Platforms=require(script.Parent.PlatformSetup)
local Art=require(script.Parent.TimeBoardArt)
local W={}
local function assertEdit()
    assert(RunService:IsStudio() and not RunService:IsRunning(),"Run this from Studio's Command Bar in Edit mode")
end
function W.elevators()
    assertEdit()
    local base=workspace:FindFirstChild("WCEMap")
    if not base then base=Instance.new("Folder") base.Name="WCEMap" base.Parent=workspace end
    return Platforms.prepareAll(base,Config.Elevator)
end
function W.leaderboard()
    assertEdit() return Art.install()
end
function W.useSelectedLeaderboard()
    assertEdit()
    local selected=game:GetService("Selection"):Get()
    assert(#selected==1 and selected[1]:IsA("Model"),"Select the imported 5352156968 leaderboard Model")
    return Art.register(selected[1])
end
function W.setup()
    assertEdit()
    local ok,result=pcall(W.elevators)
    if not ok then warn("[WCE Setup] Elevator: "..tostring(result)) end
    local good,board=pcall(W.leaderboard)
    if not good then warn("[WCE Setup] Leaderboard: "..tostring(board)) end
    local elevatorCount=ok and #result or 0
    local boardReady=good and board~=nil
    print("[WCE Setup v1.1.7.1] Elevators prepared: "..elevatorCount.."; leaderboard: "
        ..(boardReady and board:GetFullName() or "not configured"))
    if elevatorCount==0 then warn("[WCE Setup] No elevator prepared; read the elevator-specific warning.") end
    if not boardReady then warn("[WCE Setup] Insert exact Creator Store asset 5352156968, select its Model and run WorldSetup.useSelectedLeaderboard().") end
    return elevatorCount>0 and boardReady
end
return W
