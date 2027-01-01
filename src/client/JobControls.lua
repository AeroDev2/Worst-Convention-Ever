-- v1.1.30 | Focus and back navigation for the existing dynamic job panel.
-- All input methods execute the same GuiButton.Activated callback. No new remote.
local UIS=game:GetService("UserInputService")
local Gui=game:GetService("GuiService")
local CAS=game:GetService("ContextActionService")
local M={}
M.__index=M
local NAME="WCE_JobBack"
local function gamepad()
    return UIS.PreferredInput==Enum.PreferredInput.Gamepad
end
function M.new(panel,scroller,close,cancel)
    local self=setmetatable({panel=panel,scroller=scroller,closeButton=close,cancel=cancel,
        buttons={},keys={},active=false},M)
    panel:GetPropertyChangedSignal("Visible"):Connect(function()
        if not panel.Visible then self:stop() end
    end)
    UIS:GetPropertyChangedSignal("PreferredInput"):Connect(function()
        if not self.active then return end
        if gamepad() then self:focus()
        elseif self.buttons[Gui.SelectedObject] then Gui.SelectedObject=nil end
    end)
    Gui:GetPropertyChangedSignal("SelectedObject"):Connect(function()
        local selected=Gui.SelectedObject
        if self.active and selected and self.buttons[selected] then
            self.lastKey=self.buttons[selected]
            if selected:IsDescendantOf(scroller) then
                task.defer(function()
                    if not self.active or Gui.SelectedObject~=selected or not selected.Parent then return end
                    local top=selected.AbsolutePosition.Y-scroller.AbsolutePosition.Y
                    local y=scroller.CanvasPosition.Y
                    if top<0 then y+=top
                    elseif top+selected.AbsoluteSize.Y>scroller.AbsoluteWindowSize.Y then
                        y+=top+selected.AbsoluteSize.Y-scroller.AbsoluteWindowSize.Y
                    end
                    scroller.CanvasPosition=Vector2.new(scroller.CanvasPosition.X,math.clamp(y,0,
                        math.max(0,scroller.AbsoluteCanvasSize.Y-scroller.AbsoluteWindowSize.Y)))
                end)
            end
        elseif self.active and not selected and gamepad() and not Gui.MenuIsOpen then
            task.defer(function() if not Gui.SelectedObject then self:focus() end end)
        end
    end)
    -- Native Roblox menus take precedence; restore WCE focus only on return.
    Gui:GetPropertyChangedSignal("MenuIsOpen"):Connect(function()
        if self.active and not Gui.MenuIsOpen then self:focus() end
    end)
    return self
end
function M:focus()
    if not self.active or not self.panel.Visible or not gamepad() or Gui.MenuIsOpen or UIS:GetFocusedTextBox() then return end
    local target=self.keys[self.lastKey] or self.first or self.closeButton
    if target and target.Parent and target.Visible then Gui.SelectedObject=target end
end
function M:stop()
    if not self.active then return end
    self.active=false
    CAS:UnbindAction(NAME)
    if self.buttons[Gui.SelectedObject] then Gui.SelectedObject=nil end
    for b in pairs(self.buttons) do
        if b.Parent then b.NextSelectionUp=nil b.NextSelectionDown=nil b.NextSelectionLeft=nil b.NextSelectionRight=nil end
    end
    self.buttons={} self.keys={} self.lastKey=nil self.token=nil self.first=nil
end
function M:apply(rows,token)
    -- rows contain ordered {Button,Key} pairs. Preserve the selected action
    -- on mistake/quantity refresh, reset to the first action on a new stage.
    if self.token~=token then self.lastKey=nil end
    self.token=token self.buttons={} self.keys={}
    local close=self.closeButton
    self.buttons[close]="close" self.keys.close=close close.Selectable=true
    for _,row in ipairs(rows) do
        for _,entry in ipairs(row) do
            local b=entry.Button b.Selectable=true
            self.buttons[b]=entry.Key self.keys[entry.Key]=b
        end
    end
    self.first=rows[1] and rows[1][1] and rows[1][1].Button or close
    close.NextSelectionDown=self.first close.NextSelectionUp=rows[#rows] and rows[#rows][1].Button or close
    close.NextSelectionLeft=close close.NextSelectionRight=close
    for i,row in ipairs(rows) do
        for j,entry in ipairs(row) do
            local b=entry.Button
            b.NextSelectionLeft=row[math.max(1,j-1)].Button
            b.NextSelectionRight=row[math.min(#row,j+1)].Button
            local prev,nextRow=rows[i-1],rows[i+1]
            b.NextSelectionUp=prev and prev[math.min(j,#prev)].Button or close
            b.NextSelectionDown=nextRow and nextRow[math.min(j,#nextRow)].Button or close
        end
    end
    if not self.active then
        self.active=true
        CAS:BindActionAtPriority(NAME,function(_,state)
            if not self.active or not self.panel.Visible or Gui.MenuIsOpen or UIS:GetFocusedTextBox() then
                return Enum.ContextActionResult.Pass
            end
            if state==Enum.UserInputState.Begin then self.cancel() end
            return Enum.ContextActionResult.Sink
        end,false,Enum.ContextActionPriority.High.Value+50,Enum.KeyCode.ButtonB)
    end
    task.defer(function() self:focus() end)
end
return M
