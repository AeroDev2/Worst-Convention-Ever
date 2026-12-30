-- Convention bureaucracy | v1.1.4
local U=require(script.Parent.Util)
local Counter=require(script.Parent.CounterAccess)
local Permits={}
Permits.__index=Permits
function Permits.new(ctx)
    local self=setmetatable({ctx=ctx,sessions={}},Permits)
    for _,part in ipairs(U.children(ctx.map.PermitDesks)) do
        if part:IsA("BasePart") then
            Counter.prompt(part,"Apply for permit","Inexplicably official convention bureaucracy",function(p)
                if not ctx.profiles:get(p) then return end
                self.sessions[p]={Part=part,Expires=os.clock()+ctx.config.DeskSessionSeconds}
                ctx:send(p,"Panel",{Kind="Permits"})
            end,ctx.config.InteractionDistance)
        else U.warn("Permit desk must be a BasePart: "..part.Name) end
    end
    return self
end
function Permits:canSell(data,id)
    local item=self.ctx.config.Items[id]
    return item~=nil and not (item.EarlyReward or item.AttendanceReward) and (not item.Permit or (data.Permits and data.Permits[item.Permit]=="Granted"))
end
function Permits:apply(player,id,online)
    local c,ctx=self.ctx.config,self.ctx
    local data=ctx.profiles:get(player)
    local session=self.sessions[player]
    if not data or not U.str(id) or not c.Permits[id] then return false end
    if not online and (not session or session.Expires<os.clock() or not Counter.canUse(player,session.Part,c.InteractionDistance+2)) then return false end
    local permit=c.Permits[id]
    if data.Permits[id] then ctx:notice(player,"This permit application already exists.") return end
    if permit.Requires and data.Permits[permit.Requires]~="Granted" then ctx:notice(player,"First obtain "..c.Permits[permit.Requires].Name..".") return end
    if ctx.assetReady then
        local hasItems,ready=false,false
        for _,item in pairs(c.Items) do
            if item.Permit==id and item.ShopPrice then hasItems=true if ctx.assetReady(item) then ready=true break end end
        end
        if hasItems and not ready then ctx:notice(player,"No usable stock for this permit is installed yet. No fee charged.") return false end
    end
    if data.Money<permit.Fee then ctx:notice(player,"You cannot afford the bureaucracy.") return end
    data.Money-=permit.Fee data.Permits[id]="Pending"
    ctx:state(player)
    ctx:notice(player,"Application filed. "..permit.Mission..".")
    return true
end
function Permits:complete(player,missionKind,selected)
    local data=self.ctx.profiles:get(player)
    if not data then return false end
    local candidates={}
    for id,permit in pairs(self.ctx.config.Permits) do
        if data.Permits[id]=="Pending" and permit.MissionKind==missionKind and (not selected or selected==id) then table.insert(candidates,id) end
    end
    table.sort(candidates)
    local id=candidates[1]
    if not id then return false end
    data.Permits[id]="Granted"
    self.ctx:notice(player,"Approved: "..self.ctx.config.Permits[id].Name)
    self.ctx:state(player)
    return true
end
function Permits:panelSuccess(player,selected)
    if selected then return self:complete(player,"PanelSuccess",selected) end
    local d=self.ctx.profiles:get(player)
    if not d then return false end
    local pending={}
    for id,permit in pairs(self.ctx.config.Permits) do
        if d.Permits[id]=="Pending" and permit.MissionKind=="PanelSuccess" then table.insert(pending,id) end
    end
    -- Compatibility with a single existing pending application. Multiple
    -- pending applications require the player to explicitly select a topic.
    if #pending==1 then return self:complete(player,"PanelSuccess",pending[1]) end
    if #pending>1 then self.ctx:notice(player,"Choose a specific certification panel to qualify a permit.") end
    return false
end
function Permits:remove(p) self.sessions[p]=nil end
return Permits