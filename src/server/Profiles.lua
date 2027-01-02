-- Persistent player profiles | v1.1.22
local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")

local MachineData=require(script.Parent.MachineData)
local A=require(script.Parent.AchievementData)
local D=require(script.Parent.ArrivalData)
local M=require(script.Parent.MonetizationData)
local Access=require(script.Parent.EquipmentAccess)
local Profiles = {}
Profiles.__index = Profiles

function Profiles.new(config)
    local self = setmetatable({}, Profiles)
    self.config = config
    self.studio=RunService:IsStudio()
    self.testStore=self.studio and config.SaveInStudio==true
    self.persistent=not self.studio or self.testStore
    if self.testStore then
        -- Never resolve Studio names to either live namespace, even if a
        -- developer accidentally edits the configuration.
        local a,b=config.StudioDataStoreName,config.StudioTradeJournalName
        if type(a)~="string" or type(b)~="string" or a=="" or b=="" or a==b
            or a==config.DataStoreName or a==config.TradeJournalName
            or b==config.DataStoreName or b==config.TradeJournalName then
            self.persistent=false self.testStore=false
            warn("[WCE Studio Save] Invalid test store names. Session only; live data untouched.")
        else
            local ok,err=pcall(function()
                self.store=DataStoreService:GetDataStore(a)
                self.journal=DataStoreService:GetDataStore(b)
            end)
            if not ok then
                self.persistent=false self.testStore=false self.store=nil self.journal=nil
                warn("[WCE Studio Save] Test store unavailable; session only: "..tostring(err))
            end
        end
    elseif self.persistent then
        self.store=DataStoreService:GetDataStore(config.DataStoreName)
        self.journal=DataStoreService:GetDataStore(config.TradeJournalName)
    end
    self.records = {}
    self.loading = {}
    self.closing = false
    return self
end

-- Probe once, before any profile write in this Studio server. If Studio
-- access is disabled or the probe fails, use a clearly declared disposable
-- session rather than kicking at startup or ever overwriting a saved account.
function Profiles:checkStudio()
    if not self.studio or self.StudioChecked then return end
    if self.StudioChecking then
        while self.StudioChecking and not self.closing do task.wait(.1) end
        return
    end
    self.StudioChecking=true
    if self.testStore and self.persistent then
        -- The probe is read-only and runs exactly once before any Studio
        -- profile write. A hung API request cannot hold every join forever.
        local store=self.store
        local result={}
        task.spawn(function()
            result.OK,result.Error=pcall(store.GetAsync,store,"__wce_studio_access_probe")
            result.Done=true
        end)
        local deadline=os.clock()+((self.config.Startup or {}).StudioProbeTimeout or 8)
        while not result.Done and not self.closing and os.clock()<deadline do task.wait(.1) end
        local ok=result.Done and result.OK
        local err=result.Done and result.Error or "Studio API probe timed out"
        if ok then
            print("[WCE Studio Save] Isolated test profiles enabled: "..self.config.StudioDataStoreName)
        else
            self.persistent=false self.testStore=false self.store=nil self.journal=nil
            warn("[WCE Studio Save] Session only (no stored progress changed). Enable Studio Access to API Services in a private test experience. "..tostring(err))
        end
    elseif not self.persistent then
        print("[WCE Studio Save] Session-only profiles; automatic test saving is disabled.")
    end
    self.StudioChecked=true self.StudioChecking=false
end

function Profiles:peerAllowed(scope)
    return not self.persistent or (self.studio and self.testStore) or self.config.AllowPersistentPeerSales
        or (scope=="Machine" and self.config.AllowPersistentMachineSales==true)
end

-- One-time migration; cleaning/saving/trading cannot replenish sold stock.
local function grantStarterStock(data,c,value)
    local prior=type(value)=="table" and value or {}
    local function grant(id,quantity)
        local item=c.Items[id]
        if item and not item.Permit and not item.EarlyReward and not item.AttendanceReward and not item.AvatarReplica then
            data.Inventory[id]=math.min(c.MaxItemCount,(data.Inventory[id] or 0)+quantity)
        end
    end
    if prior.WCEStarterStockV1~=true then
        grant("normal_shirt",4) grant("absurd_pants",2)
    end
    if prior.WCEVarietyStockV1~=true then
        grant("questionable_shirt",2) grant("denim_jacket",2) grant("skater_pants",2)
        grant("teal_shirt",2) grant("starburst_jacket",2)
    end
    data.WCEStarterStockV1=true
    data.WCEVarietyStockV1=true
end

function Profiles:clean(value)
    local c = self.config
    local data = {Money = c.StartingMoney, OwnsHotel = false, Inventory = {}, EquipmentAccess={}, Permits = {}, HotelGuests={}, Furnishings={}, Appearance={Wearing={},Personal={},BodyColor="Native"}, Machines={}}
    if type(value) ~= "table" then grantStarterStock(data,c,value) A.clean(data,nil) D.clean(data,nil) M.clean(data,nil) Access.remember(data,c) return data end
    if type(value.Money) == "number" and value.Money == value.Money then
        data.Money = math.clamp(math.floor(value.Money), 0, c.MaxMoney)
    end
    data.OwnsHotel = value.OwnsHotel == true
    if type(value.Inventory) == "table" then
        -- Retain unknown item IDs for future catalogue revisions; never expose invalid entries for sale.
        for id, count in pairs(value.Inventory) do
            if type(id) == "string" and #id <= 80 and type(count) == "number" and count == count then
                local n = math.clamp(math.floor(count), 0, c.MaxItemCount)
                if n > 0 then data.Inventory[id] = n end
            end
        end
    end
    if type(value.EquipmentAccess)=="table" then
        local n=0
        for id,unlocked in pairs(value.EquipmentAccess) do
            if type(id)=="string" and #id<=80 and unlocked==true and n<1024 then data.EquipmentAccess[id]=true n+=1 end
        end
    end
    if type(value.Permits) == "table" then
        for id, status in pairs(value.Permits) do
            if type(id) == "string" and #id <= 80 and (status == "Pending" or status == "Granted") then
                data.Permits[id] = status
            end
        end
    end
    if type(value.HotelGuests)=="table" then
        local n=0
        for key,name in pairs(value.HotelGuests) do
            local id=type(key)=="string" and tonumber(key)
            if type(id)=="number" and id==id and id~=0 and id%1==0 and math.abs(id)<=9007199254740991
                and type(name)=="string" and #name<=80 and n<c.HotelAccess.MaxTrusted then
                data.HotelGuests[tostring(id)]=name n+=1
            end
        end
    end
    if type(value.Furnishings)=="table" then
        local n=0
        for id,p in pairs(value.Furnishings) do
            if type(id)=="string" and #id<=80 and type(p)=="table" and type(p.Item)=="string" and #p.Item<=80
                and type(p.Surface)=="string" and #p.Surface<=80
                and type(p.X)=="number" and p.X%1==0 and math.abs(p.X)<=c.Decor.MaxIndex
                and type(p.Z)=="number" and p.Z%1==0 and math.abs(p.Z)<=c.Decor.MaxIndex
                and type(p.Rotation)=="number" and p.Rotation%1==0 and p.Rotation>=0 and p.Rotation<=3
                and n<c.Decor.MaxPlaced then
                data.Furnishings[id]={Item=p.Item,Surface=p.Surface,X=p.X,Z=p.Z,Rotation=p.Rotation}
                n+=1
            end
        end
    end
    if type(value.Appearance)=="table" then
        local a=value.Appearance
        if type(a.Wearing)=="table" then
            for _,slot in ipairs(c.Avatar.Slots) do
                local item=a.Wearing[slot]
                if type(item)=="string" and #item>0 and #item<=80 then data.Appearance.Wearing[slot]=item if type(a.Personal)=="table" and a.Personal[slot]==true then data.Appearance.Personal[slot]=true end end
            end
        end
        if type(a.BodyColor)=="string" and c.Avatar.BodyColors[a.BodyColor] then data.Appearance.BodyColor=a.BodyColor end
    end
    grantStarterStock(data,c,value)
    data.Machines=MachineData.clean(c,value.Machines)
    data.PendingVending=MachineData.cleanPending(value.PendingVending)
    A.clean(data,value)
    D.clean(data,value)
    M.clean(data,value)
    Access.remember(data,c)
    return data
end

-- Durable two-account transaction protocol. A PREPARING journal becomes exactly
-- one immutable decision. Profiles are frozen until the decision is applied.
function Profiles:owns(value, token)
    return type(value) == "table" and type(value.Lock) == "table" and value.Lock.Token == token
end
function Profiles:decision(id, want)
    local ok, result = pcall(function()
        return self.journal:UpdateAsync("trade_" .. id, function(old)
            if type(old) ~= "table" then return nil end
            if old.State == "PREPARING" then
                if want == "ABORT" or os.time() >= old.Expires then old.State = "ABORT"
                elseif want == "COMMIT" then old.State = "COMMIT" end
            end
            return old
        end)
    end)
    if ok and type(result) == "table" and (result.State == "COMMIT" or result.State == "ABORT") then
        return result.State
    end
    return nil
end
function Profiles:prepare(record, id, after)
    local before = self:clean(record.Data)
    local ok, result = pcall(function()
        return self.store:UpdateAsync(record.Key, function(old)
            if not self:owns(old,record.Token) then return nil end
            if old.Pending then
                if old.Pending.Id == id then old.Lock.Expires=os.time()+self.config.LeaseSeconds return old end
                return nil
            end
            return {Schema=2,Data=before,Pending={Id=id,After=after},
                Lock={Token=record.Token,Expires=os.time()+self.config.LeaseSeconds}, LastTrade=old.LastTrade}
        end)
    end)
    if ok and self:owns(result,record.Token) and result.Pending and result.Pending.Id==id then
        record.LastSave=os.time()
        return true
    end
    return false
end
function Profiles:finalize(record,id,decision)
    local ok,result=pcall(function()
        return self.store:UpdateAsync(record.Key,function(old)
            if not self:owns(old,record.Token) then return nil end
            if old.Pending then
                if old.Pending.Id~=id then return nil end
                local data=decision=="COMMIT" and old.Pending.After or old.Data
                return {Schema=2,Data=self:clean(data),LastTrade={Id=id,Decision=decision},
                    Lock={Token=record.Token,Expires=os.time()+self.config.LeaseSeconds}}
            end
            if decision=="ABORT" or (old.LastTrade and old.LastTrade.Id==id and old.LastTrade.Decision==decision) then
                old.Lock.Expires=os.time()+self.config.LeaseSeconds
                return old
            end
            return nil
        end)
    end)
    if ok and self:owns(result,record.Token) and not result.Pending then
        record.LastSave=os.time()
        return result
    end
    return nil
end
function Profiles:abandon(record)
    -- Never replace an uncertain account's data with an in-memory snapshot.
    -- Clear only our lease, retaining any prepared transaction for recovery.
    if not self.persistent then return end
    pcall(function()
        self.store:UpdateAsync(record.Key,function(old)
            if not self:owns(old,record.Token) then return nil end
            old.Lock=nil
            return old
        end)
    end)
end
function Profiles:transaction(a,b,afterA,afterB,scope)
    local ra,rb=self.records[a],self.records[b]
    if not ra or not rb or ra==rb or not self:get(a) or not self:get(b) or ra.Busy or rb.Busy then
        return false,"Account busy; please try again."
    end
    if self.canPeer and (not self.canPeer(a) or not self.canPeer(b)) then return false,"Player transfers are unavailable for one participant." end
    if not self.persistent then
        ra.Data=self:clean(afterA) rb.Data=self:clean(afterB)
        return true
    end
    if not self:peerAllowed(scope) then return false,"Persistent trading is disabled." end
    ra.Busy=true rb.Busy=true ra.Frozen=true rb.Frozen=true
    local id=HttpService:GenerateGUID(false)
    local known=false
    local attemptedPrepare=false
    local committed=false
    local success,err=pcall(function()
        local created=self.journal:UpdateAsync("trade_"..id,function(old)
            if old then return nil end
            return {State="PREPARING",Expires=os.time()+self.config.TradeDecisionSeconds,A=a.UserId,B=b.UserId}
        end)
        if not created or created.State~="PREPARING" then
            known=true return -- no account was prepared
        end
        attemptedPrepare=true
        local first=self:prepare(ra,id,self:clean(afterA))
        local second=first and self:prepare(rb,id,self:clean(afterB))
        local decision=self:decision(id,first and second and "COMMIT" or "ABORT")
        if not decision then return end
        local fa=self:finalize(ra,id,decision)
        local fb=self:finalize(rb,id,decision)
        if not fa or not fb then return end
        if decision=="COMMIT" then
            ra.Data=self:clean(fa.Data) rb.Data=self:clean(fb.Data) committed=true
        end
        known=true
    end)
    if not success then warn("[WCE] Transfer interrupted:",err) end
    if not attemptedPrepare then known=true end
    ra.Busy=false rb.Busy=false
    if known then
        ra.Frozen=false rb.Frozen=false
        return committed,committed and nil or "Transfer cancelled; no exchange occurred."
    end
    -- A request may have committed even if it timed out. Fail closed and recover
    -- from the journal on next login; normal autosaves must never overwrite Pending.
    ra.Uncertain=true rb.Uncertain=true ra.Closing=true rb.Closing=true
    if a.Parent==Players then a:Kick("Transfer interrupted. Rejoin to recover your saved account.") end
    if b.Parent==Players then b:Kick("Transfer interrupted. Rejoin to recover your saved account.") end
    return false,"Transfer requires account recovery."
end

-- Atomic profile grant: receipt ID and the dollars share one UpdateAsync.
-- Existing locks and trade freeze exclude competing purchase/save/transfer writes.
function Profiles:creditReceipt(player,id,product,amount)
    local r=self.records[player]
    local d=self:get(player)
    if self.studio or not self.persistent or not r or not d or r.Busy then return false end
    if d.Monetization.Invalid then return false end
    if d.Monetization.Receipts[id] then return d.Monetization.Receipts[id]==product,false end
    local snapshot=self:clean(d)
    local valid,new=M.credit(snapshot,self.config,id,product,amount)
    if not valid or not new then return false end
    r.Busy=true r.Frozen=true
    local ok,result=pcall(function()
        return self.store:UpdateAsync(r.Key,function(old)
            if not self:owns(old,r.Token) or old.Pending then return nil end
            local saved=self:clean(old.Data)
            if saved.Monetization.Invalid then return nil end
            -- The same receipt is never applied again, even if delivery is retried.
            if saved.Monetization.Receipts[id] then
                if saved.Monetization.Receipts[id]~=product then return nil end
                old.Lock.Expires=os.time()+self.config.LeaseSeconds
                return old
            end
            -- Reject any unexpected divergent durable receipt history.
            for key,pid in pairs(saved.Monetization.Receipts) do
                if snapshot.Monetization.Receipts[key]~=pid then return nil end
            end
            return {Schema=2,Data=snapshot,LastTrade=old.LastTrade,
                Lock={Token=r.Token,Expires=os.time()+self.config.LeaseSeconds}}
        end)
    end)
    if ok and self:owns(result,r.Token) and not result.Pending
        and type(result.Data)=="table" and type(result.Data.Monetization)=="table"
        and type(result.Data.Monetization.Receipts)=="table" and result.Data.Monetization.Receipts[id]==product then
        local cleaned,confirmed=pcall(self.clean,self,result.Data)
        if cleaned and not confirmed.Monetization.Invalid and confirmed.Monetization.Receipts[id]==product then
            r.Data=confirmed r.LastSave=os.time() r.Frozen=false r.Busy=false
            if self.onSaved then pcall(self.onSaved,player,r.Data) end
            return true,true
        end
    end
    -- No normal autosave may overwrite an uncertain payment. Release only lease.
    r.Uncertain=true r.Closing=true r.Busy=false
    warn("[WCE] Cash receipt unresolved:",player.UserId,product,id)
    if player.Parent==Players then player:Kick("Your purchase is pending. Rejoin to recover your account; do not buy it again.") end
    return false
end

-- A cancelled request may still finish at Roblox's backend. The worker
-- keeps its lease token and clears only its own lease when it eventually
-- returns, never writing a new empty profile over an existing account.
function Profiles:cancelLoad(player)
    local ticket=self.loading[player]
    if ticket then ticket.Cancelled=true end
end
function Profiles:load(player,progress)
    if self.closing or self.loading[player] or self.records[player] then return false,"Account already loading or unavailable." end
    local ticket={}
    self.loading[player]=ticket
    local function alive()
        return not ticket.Cancelled and not self.closing and player.Parent==Players
    end
    local function stage(message)
        if alive() and progress then pcall(progress,message) end
    end
    local token,key,data
    local ok,err=pcall(function()
        stage("Checking account storage")
        self:checkStudio()
        if not alive() then return end
        token=HttpService:GenerateGUID(false)
        key="player_"..player.UserId
        if not self.persistent then
            stage(self.studio and "Opening Studio session (no saving)" or "Opening account")
            data=self:clean(nil)
        else
            for attempt=1,6 do
                if not alive() then break end
                stage("Reading saved account ("..attempt.."/6)")
                local success,result=pcall(function()
                    return self.store:UpdateAsync(key,function(old)
                        if not alive() then return nil end
                        local value=type(old)=="table" and old or {}
                        local lock=value.Lock
                        if type(lock)=="table" and lock.Token~=token
                            and type(lock.Expires)=="number" and lock.Expires>os.time() then
                            return nil
                        end
                        return {Schema=2,Data=self:clean(value.Data),Pending=value.Pending,LastTrade=value.LastTrade,
                            Lock={Token=token,Expires=os.time()+self.config.LeaseSeconds}}
                    end)
                end)
                if success and self:owns(result,token) then
                    if not alive() then break end
                    if result.Pending then
                        stage("Recovering previous transaction")
                        local record={Key=key,Token=token,LastSave=os.time()}
                        local id=result.Pending.Id
                        local decision=type(id)=="string" and self:decision(id,nil)
                        if decision and alive() then
                            local resolved=self:finalize(record,id,decision)
                            if resolved then data=self:clean(resolved.Data) break end
                        end
                    else
                        data=self:clean(result.Data)
                        break
                    end
                end
                if not success then warn("[WCE] Profile load failed:",player.UserId,result)
                elseif not result then stage("Account session busy; retrying") end
                if attempt<6 and alive() then task.wait(math.min(attempt*2,8)) end
            end
        end
    end)
    if self.loading[player]==ticket then self.loading[player]=nil end
    if not ok or not data or not alive() then
        -- Even a failed request could have committed its lock. Abandon
        -- can only remove this exact token and never changes saved data.
        if self.persistent and token and key then
            task.spawn(function() self:abandon({Key=key,Token=token}) end)
        end
        if not ok then warn("[WCE] Account initialization failed:",player.UserId,err) end
        return false,ticket.Cancelled and "Account loading timed out." or "Your convention account could not be loaded safely. Please rejoin shortly."
    end
    self.records[player]={Data=data,Key=key,Token=token,LastSave=os.time(),Busy=false,Closing=false}
    return true
end

function Profiles:get(player)
    local record = self.records[player]
    if record and not record.Closing and not record.Frozen and not self.closing then
        if not self.persistent or os.time() - record.LastSave < self.config.LeaseSeconds - 15 then
            return record.Data
        end
    end
    return nil
end

function Profiles:write(player, record, release)
    if not self.persistent then return true end
    local data = self:clean(record.Data) -- snapshot before yielding
    local ok, result = pcall(function()
        return self.store:UpdateAsync(record.Key, function(old)
            if not self:owns(old,record.Token) or old.Pending then
                return nil -- a stale server must never overwrite another server's profile
            end
            local value = {Schema = 2, Data = data, LastTrade=old.LastTrade}
            if not release then
                value.Lock = {Token = record.Token, Expires = os.time() + self.config.LeaseSeconds}
            end
            return value
        end)
    end)
    if ok and type(result) == "table" and ((release and result.Lock == nil)
        or (not release and type(result.Lock) == "table" and result.Lock.Token == record.Token)) then
        record.LastSave = os.time()
        -- Derived board entries only follow a confirmed profile write.
        if self.onSaved then
            local ok,err=pcall(self.onSaved,player,data)
            if not ok then warn("[WCE] Board enqueue failed:",err) end
        end
        return true
    end
    if ok then
        record.Closing = true
        if player.Parent == Players then player:Kick("Your account session changed. Please rejoin.") end
        return false, "lock lost"
    end
    warn("[WCE] Profile save failed:", player.UserId, result)
    return false, "request failed"
end

-- Only the current Studio player can invoke these via a server-side chat
-- command. No live datastore name or arbitrary player ID is accepted.
function Profiles:saveStudio(player)
    if not self.studio or not RunService:IsStudio() then return false,"Studio only." end
    local r=self.records[player]
    if not self:get(player) or not r or r.Busy then return false,"Account busy; try again." end
    if not self.persistent or not self.testStore then return false,"Session only. Enable Studio API access before saving." end
    r.Busy=true
    local ok,result,reason=pcall(self.write,self,player,r,false)
    r.Busy=false
    if not ok then return false,"Test save failed: "..tostring(result) end
    return result,result and "Test progress saved." or ("Test save failed: "..tostring(reason))
end

function Profiles:resetStudio(player)
    if not self.studio or not RunService:IsStudio() then return false,"Studio only." end
    local r=self.records[player]
    if not self:get(player) or not r or r.Busy then return false,"Account busy; try again." end
    if self.persistent and not self.testStore then return false,"Not an isolated test store." end
    local fresh=self:clean(nil)
    r.Busy=true r.Frozen=true
    if self.persistent then
        local ok,result=pcall(function()
            return self.store:UpdateAsync(r.Key,function(old)
                if not self:owns(old,r.Token) or old.Pending then return nil end
                return {Schema=2,Data=fresh,Lock={Token=r.Token,Expires=os.time()+self.config.LeaseSeconds}}
            end)
        end)
        if not ok or not self:owns(result,r.Token) or result.Pending then
            -- A timed-out update may have committed. Never autosave the old
            -- snapshot over an uncertain reset; release only our lease.
            r.Uncertain=true r.Closing=true r.Busy=false
            if player.Parent==Players then player:Kick("Test reset not confirmed. Restart Play to check your test save.") end
            return false,"Test reset not confirmed."
        end
        r.LastSave=os.time()
    end
    r.Data=fresh r.Closing=true r.Busy=false
    -- Restarting prevents rooms, stands, tools and machine sessions from
    -- carrying stale references into the fresh profile. Release writes only
    -- fresh data, not live state, and relinquishes the lease.
    if player.Parent==Players then player:Kick("Studio test progress reset. Stop and start Play again.") end
    return true,"Test progress reset. Restart Play."
end
function Profiles:autosave()
    for player, record in pairs(self.records) do
        if not record.Busy and not record.Closing then
            if os.time() - record.LastSave >= self.config.LeaseSeconds - 15 and self.persistent then
                record.Closing = true
                if player.Parent == Players then player:Kick("Account saving is unavailable. Please rejoin shortly.") end
            else
                record.Busy = true
                task.spawn(function()
                    self:write(player, record, false)
                    record.Busy = false
                end)
            end
        end
    end
end

function Profiles:release(player)
    self:cancelLoad(player)
    local record = self.records[player]
    if not record or record.Releasing then return end
    record.Releasing = true
    record.Closing = true
    while record.Busy do task.wait(0.15) end
    if record.Uncertain then
        self:abandon(record)
    else
        for attempt = 1, 3 do
            local ok, reason = self:write(player, record, true)
            if ok or reason == "lock lost" then break end
            task.wait(attempt)
        end
    end
    if self.records[player] == record then self.records[player] = nil end
end

function Profiles:shutdown()
    self.closing = true
    for player in pairs(self.records) do task.spawn(function() self:release(player) end) end
    local deadline = os.clock() + 25
    while (next(self.records) or next(self.loading)) and os.clock() < deadline do
        task.wait(0.15)
    end
end
return Profiles
