-- v1.1.23 | Retain the latest authoritative account snapshot while the HUD
-- is constructed, then retry a failed application without losing the data.
local I={}
I.__index=I
function I.valid(data)
    return type(data)=="table" and data.Ready==true and type(data.Money)=="number"
        and type(data.Inventory)=="table" and type(data.Permits)=="table"
end
function I.new(onError)
    return setmetatable({OnError=onError,Applied=false},I)
end
function I:flush()
    if not self.Apply or self.Draining or not self.Pending then return false end
    self.Draining=true
    while self.Pending do
        local data=self.Pending
        self.Pending=nil
        local ok,result=pcall(self.Apply,data)
        if not ok or result~=true then
            -- If a newer packet arrived during application, preserve that one.
            if not self.Pending then self.Pending=data end
            local reason=ok and "HUD not ready" or tostring(result)
            if self.LastError~=reason and self.OnError then self.OnError(reason) end
            self.LastError=reason
            self.Draining=false
            return false
        end
        self.Applied=true self.LastError=nil
    end
    self.Draining=false
    return true
end
function I:receive(data)
    if not I.valid(data) then return false end
    self.Pending=data
    self:flush()
    return true
end
function I:bind(apply)
    self.Apply=apply
    return self:flush()
end
function I:nextAction(localSynced,serverConfirmed)
    -- Server acknowledgement alone never proves THIS client's HUD is ready.
    if not self.Applied or not localSynced then return "Ready" end
    if not serverConfirmed then return "ReadyAck" end
end
return I
