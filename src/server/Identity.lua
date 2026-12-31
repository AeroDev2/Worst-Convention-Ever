-- Server-authoritative player / NPC nameplates | v0.10.0
local Players=game:GetService("Players")
local U=require(script.Parent.Util)
local I={}
I.__index=I
local NAME="WCE_Identity"
local roles={Staff="STAFF",Dealer="DEALER",Attendee="ATTENDEE",Tutorial="CUSTOMER",Event="EVENT ACTOR"}
function I.classify(model,player)
    -- Never infer player identity from a model name, clothing, R6/R15,
    -- DisplayName, a paid role, or a model-supplied Player attribute.
    if player and player.Character==model then return "Player" end
    if model:GetAttribute("WCE_Corpse")==true then return "Corpse" end
    if model:GetAttribute("WCE_DisableIdentity")==true then return nil end
    if model:GetAttribute("WCE_VisualActor")==true or model:FindFirstChildOfClass("Humanoid") then return "NPC" end
    return nil
end
local function label(parent,name,pos,size,text,color,fontsize)
    local l=Instance.new("TextLabel")
    l.Name=name l.Position=pos l.Size=size l.BackgroundTransparency=1
    l.Text=text l.RichText=false l.TextColor3=color l.TextStrokeColor3=Color3.fromRGB(30,0,30) l.TextStrokeTransparency=0.35
    l.TextSize=fontsize l.Font=Enum.Font.GothamBold
    l.TextTruncate=Enum.TextTruncate.AtEnd
    l.Parent=parent
    return l
end
function I.new(ctx)
    local self=setmetatable({cfg=ctx.config.Identity,PlayerConnections={},Pending={},HealthWatched=setmetatable({},{__mode="k"})},I)
    if not self.cfg.Enabled then return self end
    local function added(x)
        if x:IsA("Humanoid") or x:IsA("BasePart") and (x.Name=="Head" or x.Name=="HumanoidRootPart") then
            local model=x.Parent
            if model and model:IsA("Model") then self:schedule(model) end
        elseif x:IsA("Model") and x:GetAttribute("WCE_VisualActor")==true then self:schedule(x) end
    end
    workspace.DescendantAdded:Connect(added)
    Players.PlayerAdded:Connect(function(p) self:watchPlayer(p) end)
    Players.PlayerRemoving:Connect(function(p)
        local list=self.PlayerConnections[p]
        if list then for _,c in ipairs(list) do c:Disconnect() end end
        self.PlayerConnections[p]=nil
    end)
    for _,p in ipairs(Players:GetPlayers()) do self:watchPlayer(p) end
    for _,x in ipairs(workspace:GetDescendants()) do
        if x:IsA("Humanoid") or x:IsA("Model") and x:GetAttribute("WCE_VisualActor")==true then added(x) end
    end
    return self
end
function I:watchPlayer(p)
    if self.PlayerConnections[p] then return end
    local function refresh() if p.Character then self:schedule(p.Character) end end
    self.PlayerConnections[p]={p.CharacterAdded:Connect(function(model) self:schedule(model) end),
        p.CharacterAppearanceLoaded:Connect(function(model) self:schedule(model) end),
        p:GetAttributeChangedSignal("WCE_StaffRole"):Connect(refresh),
        p:GetPropertyChangedSignal("DisplayName"):Connect(refresh)}
    refresh()
end
function I:schedule(model)
    if self.Pending[model] then return end
    self.Pending[model]=true
    task.defer(function()
        self.Pending[model]=nil
        if not model:IsDescendantOf(workspace) then return end
        local ok,err=pcall(function() self:refresh(model) end)
        if not ok then U.warn("Identity tag unavailable: "..tostring(err)) end
    end)
end
function I:markNPC(model,role)
    if not self.cfg.Enabled or not role or not roles[role] or Players:GetPlayerFromCharacter(model) then return end
    model:SetAttribute("WCE_NPCRole",role)
    self:schedule(model)
end
-- HealthChanged runs even if ragdoll physics temporarily delays Humanoid.Died.
-- Keep normal living health bars and hide the native NPC bar at zero HP.
function I:watchNPCHealth(hum)
    local function hideDead()
        if hum.Health<=0 then
            hum.HealthDisplayType=Enum.HumanoidHealthDisplayType.AlwaysOff
            hum.HealthDisplayDistance=0
            hum.DisplayDistanceType=Enum.HumanoidDisplayDistanceType.None
        end
    end
    if not self.HealthWatched[hum] then
        self.HealthWatched[hum]=true
        hum.HealthChanged:Connect(hideDead)
        hum.Died:Connect(hideDead)
    end
    hideDead()
end
function I:refresh(model)
    local p=Players:GetPlayerFromCharacter(model)
    local kind=I.classify(model,p)
    local old=model:FindFirstChild(NAME)
    -- Only actual connected players receive a nameplate. NPC role metadata
    -- remains available for gameplay, but never creates a billboard.
    if kind~="Player" then
        if old and old:IsA("BillboardGui") then old:Destroy() end
        local hum=model:FindFirstChildOfClass("Humanoid")
        if hum then self:watchNPCHealth(hum) end
        if hum and hum.DisplayDistanceType~=Enum.HumanoidDisplayDistanceType.None then
            hum.DisplayDistanceType=Enum.HumanoidDisplayDistanceType.Subject
            hum.NameDisplayDistance=0
        end
        model:SetAttribute("WCE_EntityKind",kind)
        model:SetAttribute("WCE_PlayerUserId",nil)
        return
    end
    local head=U.part(model,"Head")
    -- Do not mark non-character decorative props. A head added after the
    -- Humanoid triggers another attempt through the shared descendant hook.
    if not head then return end
    local hum=model:FindFirstChildOfClass("Humanoid")
    local player=kind=="Player"
    local staff=player and p:GetAttribute("WCE_StaffRole")==true
    local title=p.DisplayName..(staff and "  •  STAFF" or "")
    local gui=old
    if gui and not gui:IsA("BillboardGui") then U.warn(NAME.." is reserved for runtime identity.") return end
    if gui and (gui.Adornee~=head or gui:GetAttribute("WCE_Kind")~=kind or gui:FindFirstChild("NameLine")) then gui:Destroy() gui=nil end
    if not gui then
        gui=Instance.new("BillboardGui") gui.Name=NAME
        gui.Adornee=head gui.AlwaysOnTop=false gui.LightInfluence=0
        gui.Size=UDim2.fromOffset(180,24)
        gui:SetAttribute("WCE_Kind",kind)
        label(gui,"Type",UDim2.fromOffset(0,0),UDim2.fromScale(1,1),title,Color3.fromRGB(255,255,220),15)
        gui.Parent=model
    end
    gui.MaxDistance=player and self.cfg.PlayerDistance or self.cfg.NPCDistance
    gui.StudsOffsetWorldSpace=Vector3.new(0,head.Size.Y/2+(player and 1.35 or 0.8),0)
    gui.PlayerToHideFrom=player and p or nil
    gui:FindFirstChild("Type").Text=title
    model:SetAttribute("WCE_EntityKind",kind)
    model:SetAttribute("WCE_PlayerUserId",player and p.UserId or nil)
    -- Only suppress the ordinary Roblox name, not the health bar. Existing
    -- visual-only actors already hide both; do not change that policy.
    if hum and hum.DisplayDistanceType~=Enum.HumanoidDisplayDistanceType.None then
        hum.DisplayDistanceType=Enum.HumanoidDisplayDistanceType.Subject
        hum.NameDisplayDistance=0
    end
end
return I
