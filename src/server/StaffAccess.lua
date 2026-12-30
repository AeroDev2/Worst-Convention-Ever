-- Staff-only physical areas | v0.10.0
local Players=game:GetService("Players")
local U=require(script.Parent.Util)
local Access={}
Access.__index=Access
function Access.new(ctx)
    local self=setmetatable({ctx=ctx,areas={}},Access)
    for _,m in ipairs(U.children(ctx.map.StaffAreas)) do
        local b,e,x,i,o=U.part(m,"Bounds"),U.part(m,"Entry"),U.part(m,"Exit"),U.part(m,"Inside"),U.part(m,"Outside")
        if b and e and x and i and o and U.inside(b,i.Position) and U.inside(b,x.Position)
            and not U.inside(b,o.Position) and not U.inside(b,e.Position) then
            table.insert(self.areas,{Bounds=b,Inside=i,Outside=o,Entry=e,Exit=x})
        else U.warn("Staff area invalid: "..m.Name.." (check Bounds/Entry/Exit/Inside/Outside)") end
    end
    -- No landing point may be inside another staff area or private hotel.
    for _,a in ipairs(self.areas) do
        for _,b in ipairs(self.areas) do
            if U.inside(b.Bounds,a.Outside.Position) or (a~=b and U.inside(b.Bounds,a.Inside.Position)) then a.Invalid=true end
        end
        if ctx.hotel.anyRoomAt and (ctx.hotel:anyRoomAt(a.Inside.Position) or ctx.hotel:anyRoomAt(a.Outside.Position)) then a.Invalid=true end
        if a.Invalid then U.warn("Staff area overlap; entry disabled: "..a.Bounds.Parent.Name) end
        U.prompt(a.Entry,"Enter staff area",a.Bounds.Parent.Name,function(p)
            if not ctx.profiles:get(p) or not ctx.monetization:isStaff(p) then ctx:notice(p,"Staff only. Select your staff role in Inventory > Robux shop.") return end
            if not a.Invalid and U.inside(a.Bounds,a.Inside.Position) then self:move(p,a.Inside) end
        end,ctx.config.InteractionDistance)
        U.prompt(a.Exit,"Leave staff area",a.Bounds.Parent.Name,function(p) self:move(p,a.Outside) end,ctx.config.InteractionDistance)
    end
    task.spawn(function()
        while true do
            task.wait(0.5)
            for _,p in ipairs(Players:GetPlayers()) do self:check(p) end
        end
    end)
    return self
end
function Access:move(p,dest)
    local root=U.root(p)
    if not root or not dest:IsDescendantOf(workspace) then return end
    if self.ctx.hotel.anyRoomAt and self.ctx.hotel:anyRoomAt(dest.Position) then return end
    root.AssemblyLinearVelocity=Vector3.zero root.AssemblyAngularVelocity=Vector3.zero
    p.Character:PivotTo(dest.CFrame*root.CFrame:ToObjectSpace(p.Character:GetPivot()))
    if self.ctx.ragdolls then self.ctx.ragdolls:resetFall(p.Character) end
end
function Access:check(p)
    if self.ctx.monetization:isStaff(p) then return end
    local root=U.root(p)
    if not root then return end
    for _,a in ipairs(self.areas) do
        if U.inside(a.Bounds,root.Position) then
            if not U.inside(a.Bounds,a.Outside.Position) then self:move(p,a.Outside) end
            return
        end
    end
end
return Access
