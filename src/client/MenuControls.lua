-- v1.1.26 | Bind the authored topbar to the persistent client controller.
-- No spawn-sensitive BindableEvent in PlayerGui, no server request to open menus.
local M={}
function M.bind(parent,guiService,uis,cas,onMenu)
    local gui,row,bag,settings,dot
    local guiConnections={}
    local suppressed=setmetatable({},{__mode="k"})
    local binding={}
    local function disconnect()
        for _,c in ipairs(guiConnections) do c:Disconnect() end
        guiConnections={}
        gui,row,bag,settings,dot=nil,nil,nil,nil,nil
        parent:SetAttribute("WCE_TopbarInventory",false)
    end
    local function controls(candidate)
        if not candidate or candidate.Name~="WCE_Topbar" or not candidate:IsA("ScreenGui") then return end
        local r=candidate:FindFirstChild("Row")
        local b=r and r:FindFirstChild("Inventory")
        local s=r and r:FindFirstChild("Settings")
        if r and r:IsA("GuiObject") and b and b:IsA("GuiButton") and s and s:IsA("GuiButton") then
            return r,b,s
        end
    end
    local function fit()
        if not gui or gui.Parent~=parent then return end
        local inset=guiService.TopbarInset
        local w,h=inset.Max.X-inset.Min.X,inset.Max.Y-inset.Min.Y
        -- The authored right-aligned buttons retain their Studio positions.
        row.Visible=w>=40 and h>=30
        bag.Visible=w>=85
        parent:SetAttribute("WCE_TopbarInventory",gui.Enabled and row.Visible and bag.Visible)
        if dot then dot.Visible=parent:GetAttribute("WCE_TradeOffer")==true end
    end
    local function scan()
        local r,b,s=controls(gui)
        if not r or gui.Parent~=parent or r~=row or b~=bag or s~=settings then
            disconnect()
            for _,candidate in ipairs(parent:GetChildren()) do
                local cr,cb,cs=controls(candidate)
                if cr then
                    gui,row,bag,settings=candidate,cr,cb,cs
                    dot=bag:FindFirstChild("OfferDot")
                    if dot and not dot:IsA("GuiObject") then dot=nil end
                    gui.ResetOnSpawn=false
                    if suppressed[gui]~=nil then gui.Enabled=suppressed[gui] suppressed[gui]=nil end
                    table.insert(guiConnections,bag.Activated:Connect(function() onMenu("Inventory","topbar") end))
                    table.insert(guiConnections,settings.Activated:Connect(function() onMenu("Settings","topbar") end))
                    table.insert(guiConnections,gui:GetPropertyChangedSignal("Enabled"):Connect(fit))
                    table.insert(guiConnections,gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit))
                    print("[WCE Menu] Bound authored StarterGui topbar: "..gui.Name)
                    break
                end
            end
        end
        -- Ignore obsolete runtime topbars and late duplicate copies.
        for _,other in ipairs(parent:GetChildren()) do
            if other~=gui and other.Name=="WCE_Topbar" and other:IsA("ScreenGui") then
                if suppressed[other]==nil then suppressed[other]=other.Enabled end
                other.Enabled=false
            end
        end
        fit()
    end
    local pending=false
    local function schedule()
        if pending then return end
        pending=true
        task.defer(function() pending=false scan() end)
    end
    parent.ChildAdded:Connect(schedule)
    parent.ChildRemoved:Connect(schedule)
    -- A ScreenGui can arrive before its descendants during startup.
    parent.DescendantAdded:Connect(function(obj)
        if obj.Name=="Row" or obj.Name=="Inventory" or obj.Name=="Settings" then schedule() end
    end)
    parent.DescendantRemoving:Connect(function(obj)
        if obj==row or obj==bag or obj==settings then schedule() end
    end)
    guiService:GetPropertyChangedSignal("TopbarInset"):Connect(fit)
    parent:GetAttributeChangedSignal("WCE_TradeOffer"):Connect(fit)
    scan()
    -- I is also a Roblox camera shortcut. Bind above camera/high-priority
    -- actions, but never steal text entry or the native settings menu.
    cas:BindActionAtPriority("WCE_InventoryToggle",function(_,inputState)
        if uis:GetFocusedTextBox() or guiService.MenuIsOpen then return Enum.ContextActionResult.Pass end
        if inputState==Enum.UserInputState.Begin then onMenu("Inventory","keyboard") end
        return Enum.ContextActionResult.Sink
    end,false,Enum.ContextActionPriority.High.Value+100,Enum.KeyCode.I)
    function binding.isBound() return gui~=nil and gui.Parent==parent end
    print("[WCE Menu] Inventory keyboard shortcut bound.")
    return binding
end
return M
