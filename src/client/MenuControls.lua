-- v1.1.27 | Author-owned top-left utility controls and hotbar-adjacent inventory.
local M={}
function M.bind(parent,guiService,uis,cas,onMenu)
    local active={}
    local suppressed=setmetatable({},{__mode="k"})
    local function disconnect(key)
        local old=active[key]
        if old then for _,c in ipairs(old.Connections) do c:Disconnect() end end
        active[key]=nil
    end
    local function controls(key,candidate)
        if not candidate or candidate.Name~=key or not candidate:IsA("ScreenGui") then return end
        local row=candidate:FindFirstChild("Row")
        if not row or not row:IsA("GuiObject") then return end
        local names=key=="WCE_Topbar" and {"Settings","Trade","RobuxShop"} or {"Inventory"}
        local buttons={}
        for _,name in ipairs(names) do
            local b=row:FindFirstChild(name)
            if not b or not b:IsA("GuiButton") then return end
            buttons[name]=b
        end
        if key=="WCE_Topbar" then
            local map=row:FindFirstChild("Map")
            if map and map:IsA("GuiButton") then buttons.Map=map end
            local calendar=row:FindFirstChild("ConventionCalendar")
            if calendar and calendar:IsA("GuiButton") then buttons.ConventionCalendar=calendar end
        end
        return row,buttons
    end
    local function fit()
        local top=active.WCE_Topbar
        if top then
            local inset=guiService.TopbarInset
            local w,h=inset.Max.X-inset.Min.X,inset.Max.Y-inset.Min.Y
            top.Row.Visible=w>=40 and h>=30
            local extra=top.Buttons.Map and 40 or 0
            if top.Buttons.Map then top.Buttons.Map.Visible=w>=40 end
            top.Buttons.Settings.Visible=w>=40+extra
            top.Buttons.Trade.Visible=w>=80+extra
            top.Buttons.RobuxShop.Visible=w>=120+extra
            parent:SetAttribute("WCE_MapIcon",top.Gui.Enabled and top.Row.Visible and top.Buttons.Map~=nil and top.Buttons.Map.Visible)
            local cal=top.Buttons.ConventionCalendar
            if cal then
                -- Preserve every utility on wide displays; prioritize the
                -- event calendar and map on narrow ones. Remaining actions
                -- retain the existing hub/inventory fallback.
                local order=w>=200 and {"Map","Settings","Trade","RobuxShop","ConventionCalendar"}
                    or {"ConventionCalendar","Map","Settings","Trade","RobuxShop"}
                local x=0
                for _,name in ipairs(order) do
                    local b=top.Buttons[name]
                    if b then b.Position=UDim2.new(0,x,0,0) b.Visible=w>=x+40 x+=40 end
                end
            end
            parent:SetAttribute("WCE_CalendarIcon",cal~=nil and cal.Visible and top.Gui.Enabled and top.Row.Visible)
            parent:SetAttribute("WCE_MapIcon",top.Gui.Enabled and top.Row.Visible and top.Buttons.Map~=nil and top.Buttons.Map.Visible)
            local dot=top.Buttons.Trade:FindFirstChild("OfferDot")
            if dot and dot:IsA("GuiObject") then dot.Visible=parent:GetAttribute("WCE_TradeOffer")==true end
            local legacy=top.Row:FindFirstChild("Inventory")
            if legacy and legacy:IsA("GuiObject") then legacy.Visible=false end
        end
        if not top then parent:SetAttribute("WCE_MapIcon",false) parent:SetAttribute("WCE_CalendarIcon",false) end
        local dock=active.WCE_InventoryDock
        local ready=false
        if dock then
            local width=parent:GetAttribute("WCE_HotbarWidth") or 0
            local visible=math.max(0,width)
            local b=dock.Buttons.Inventory
            dock.Row.AnchorPoint=Vector2.new(visible>0 and 1 or .5,1)
            dock.Row.Position=UDim2.new(.5,visible>0 and -visible/2-5 or 0,1,-5)
            ready=dock.Gui.Enabled and dock.Row.Visible and b.Visible
        end
        parent:SetAttribute("WCE_TopbarInventory",ready)
        parent:SetAttribute("WCE_UtilityIcons",top~=nil and top.Gui.Enabled and top.Row.Visible and top.Buttons.RobuxShop.Visible)
    end
    local function scanOne(key)
        local old=active[key]
        local row,buttons
        if old then row,buttons=controls(key,old.Gui) end
        local changed=not row or old.Gui.Parent~=parent or old.Row~=row
        if not changed and (old.Buttons.Map~=buttons.Map or old.Buttons.ConventionCalendar~=buttons.ConventionCalendar) then changed=true end
        if not changed then
            for name,b in pairs(buttons) do if old.Buttons[name]~=b then changed=true break end end
        end
        if changed then
            disconnect(key)
            for _,candidate in ipairs(parent:GetChildren()) do
                local r,bs=controls(key,candidate)
                if r then
                    local rec={Gui=candidate,Row=r,Buttons=bs,Connections={}}
                    active[key]=rec
                    candidate.ResetOnSpawn=false
                    if suppressed[candidate]~=nil then candidate.Enabled=suppressed[candidate] suppressed[candidate]=nil end
                    for name,b in pairs(bs) do
                        local kind=name
                        table.insert(rec.Connections,b.Activated:Connect(function()
                            onMenu(kind,key=="WCE_Topbar" and "topbar" or "toolbar")
                        end))
                    end
                    table.insert(rec.Connections,candidate:GetPropertyChangedSignal("Enabled"):Connect(fit))
                    table.insert(rec.Connections,candidate:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit))
                    print("[WCE Menu] Bound authored "..key)
                    break
                end
            end
        end
        local rec=active[key]
        for _,candidate in ipairs(parent:GetChildren()) do
            if candidate.Name==key and candidate:IsA("ScreenGui") and (not rec or candidate~=rec.Gui) then
                if suppressed[candidate]==nil then suppressed[candidate]=candidate.Enabled end
                candidate.Enabled=false
            end
        end
    end
    local function scan() scanOne("WCE_Topbar") scanOne("WCE_InventoryDock") fit() end
    local pending=false
    local function schedule()
        if pending then return end
        pending=true task.defer(function() pending=false scan() end)
    end
    parent.ChildAdded:Connect(schedule) parent.ChildRemoved:Connect(schedule)
    local names={Row=true,Inventory=true,Settings=true,Trade=true,RobuxShop=true,OfferDot=true,Map=true,ConventionCalendar=true}
    parent.DescendantAdded:Connect(function(o) if names[o.Name] then schedule() end end)
    parent.DescendantRemoving:Connect(function(o) if names[o.Name] then schedule() end end)
    guiService:GetPropertyChangedSignal("TopbarInset"):Connect(fit)
    parent:GetAttributeChangedSignal("WCE_TradeOffer"):Connect(fit)
    parent:GetAttributeChangedSignal("WCE_HotbarWidth"):Connect(fit)
    scan()
    cas:BindActionAtPriority("WCE_InventoryToggle",function(_,inputState)
        if uis:GetFocusedTextBox() or guiService.MenuIsOpen then return Enum.ContextActionResult.Pass end
        if inputState==Enum.UserInputState.Begin then onMenu("Inventory","keyboard") end
        return Enum.ContextActionResult.Sink
    end,false,Enum.ContextActionPriority.High.Value+100,Enum.KeyCode.I)
    cas:BindActionAtPriority("WCE_MapToggle",function(_,inputState)
        if uis:GetFocusedTextBox() or guiService.MenuIsOpen then return Enum.ContextActionResult.Pass end
        if parent:GetAttribute("WCE_MenuOpen") and not parent:GetAttribute("WCE_MapOpen") then return Enum.ContextActionResult.Pass end
        if inputState==Enum.UserInputState.Begin then onMenu("Map","shortcut") end
        return Enum.ContextActionResult.Sink
    end,false,Enum.ContextActionPriority.High.Value+100,Enum.KeyCode.M,Enum.KeyCode.DPadUp)
    cas:BindActionAtPriority("WCE_ConventionCalendarToggle",function(_,inputState)
        if uis:GetFocusedTextBox() or guiService.MenuIsOpen then return Enum.ContextActionResult.Pass end
        if parent:GetAttribute("WCE_MenuOpen") and not parent:GetAttribute("WCE_ConventionCalendarOpen") then return Enum.ContextActionResult.Pass end
        if inputState==Enum.UserInputState.Begin then onMenu("ConventionCalendar","shortcut") end
        return Enum.ContextActionResult.Sink
    end,false,Enum.ContextActionPriority.High.Value+100,Enum.KeyCode.C,Enum.KeyCode.DPadRight)
    print("[WCE Menu] Inventory, map and convention calendar shortcuts bound.")
    return {isBound=function() return active.WCE_Topbar~=nil and active.WCE_InventoryDock~=nil end}
end
return M
