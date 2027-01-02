-- Worst Convention Ever | bootstrap v1.1.41.1
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local ServerStorage = game:GetService("ServerStorage")
local shared=ReplicatedStorage:WaitForChild("WCE")
shared:SetAttribute("WCE_BootStage",1)
task.delay(30,function()
    local stage=shared:GetAttribute("WCE_BootStage")
    if type(stage)~="number" or stage<4 then
        warn("[WCE Startup] Server not ready after 30 seconds; boot stage: "..tostring(stage).."/4. Inspect earlier Output errors.")
    end
end)
local Config = require(shared:WaitForChild("Config"))
-- Log the actual script revision, independently of the Config module, so
-- a mixed or stale Rojo sync can be distinguished from a real startup bug.
print("[WCE Startup] Server bootstrap v1.1.41.1 | config="..tostring(Config.Version))
if Config.Version~="v1.1.41.1" then warn("[WCE Startup] Mixed server/config revisions. Reconnect Rojo and verify source.") end
local U = require(script.Parent.Util)
local Profiles = require(script.Parent.Profiles)
local Hotel = require(script.Parent.Hotel)
local Commerce = require(script.Parent.Commerce)
local Chaos = require(script.Parent.Chaos)
local Staff = require(script.Parent.Staff)
local Permits = require(script.Parent.Permits)
local Trades = require(script.Parent.Trades)
local NPCs = require(script.Parent.NPCs)
local Booths = require(script.Parent.Booths)
local Panels = require(script.Parent.Panels)
local useHandlers = require(script.Parent.NPCUse)
local Furniture=require(script.Parent.Furniture)
local Avatar=require(script.Parent.Avatar)
local Shops=require(script.Parent.Shops)
local Jobs=require(script.Parent.Jobs)
local Machines=require(script.Parent.Machines)
local Badges=require(script.Parent.Badges)
local BadgeCatalog=require(script.Parent.BadgeCatalog)
local A=require(script.Parent.AchievementData)
local Attendance=require(script.Parent.Attendance)
local Welcome=require(script.Parent.Welcome)
local MiniEvents=require(script.Parent.MiniEvents)
local Opportunities=require(script.Parent.MapOpportunities)
local MerchantArt=require(script.Parent.MerchantArt)
local Gear=require(script.Parent.MerchGear)
local SoloCrowd=require(script.Parent.SoloCrowd)
local Monetization=require(script.Parent.Monetization)
local MonetizationCatalog=require(script.Parent.MonetizationCatalog)
local StaffAccess=require(script.Parent.StaffAccess)
local Ragdolls=require(script.Parent.Ragdolls)
local Elevators=require(script.Parent.Elevators)
local ClassicClothing=require(script.Parent.ClassicClothing)
local Identity=require(script.Parent.Identity)
local JobMenus=require(ReplicatedStorage.WCE:WaitForChild("JobMenus"))
Players.CharacterAutoLoads=true
Players.RespawnTime=0
local function ensure(parent, name, class)
    local obj = parent:FindFirstChild(name)
    if obj then assert(obj:IsA(class),name .. " must be a " .. class) return obj end
    obj = Instance.new(class)
    obj.Name = name obj.Parent = parent
    return obj
end
local remote = ensure(shared,"Gameplay","RemoteEvent")
local lookRemote=ensure(shared,"LookPose","UnreliableRemoteEvent")
local base = ensure(workspace,"WCEMap","Folder")
local map = {}
for _, name in ipairs({"ReceptionDesks","HotelRooms","MoneySpawns","HatSpawns","DealerBuyers","DealerZones",
    "FireTargets","FloodZones","Staff","StaffPatrols","ExtinguisherStations","MisconductTriggers",
    "MerchandiseSpawns","PermitDesks","DealerStands","NPCShoppers","PanelAttendees","PanelStages","MerchandiseShops","JobSites","Machines","MachineSpots","WelcomeDesks","WelcomeBuyers","TimeBoards","MiniEvents","SoloNPCSpawns","SoloWalkPoints","StaffAreas","Elevators"}) do
    map[name] = ensure(base,name,"Folder")
    -- Runtime opportunity setup reports its own availability after geometry checks.
    local auto={MoneySpawns=true,FireTargets=true,FloodZones=true,ExtinguisherStations=true,MiniEvents=true,Staff=true,StaffPatrols=true,Elevators=true}
    if #map[name]:GetChildren() == 0 and not auto[name] then U.warn("No assets yet in WCEMap/" .. name) end
end

-- Anchor named platforms and reserve their shaft as a no-walk zone
-- before asset preparation or profile loading can yield.
local platformOK,platforms=pcall(function()
    return require(script.Parent.PlatformSetup).prepareAll(base,Config.Elevator,true)
end)
if not platformOK then U.warn("Platform setup recovered: "..tostring(platforms)) end
local ctx = {config=Config, map=map, profiles=Profiles.new(Config), hour=Config.InitialHour,hourAbsolute=Config.InitialHour,
    readyPlayers={},joinTickets={},stateWarnings={},
    runtime=ensure(workspace,"WCE_Runtime","Folder"),simplePlatforms=platformOK and platforms or {}}
function ctx:send(player, kind, payload)
    if player and player.Parent == Players then remote:FireClient(player,kind,payload) end
end
function ctx:notice(player,message) self:send(player,"Notice",message) end
function ctx:broadcast(kind,payload) remote:FireAllClients(kind,payload) end
function ctx:announce(message) self:broadcast("Announcement",message) end
local Access=require(script.Parent.EquipmentAccess)
function ctx:state(player)
    -- A profile is not a completed join. Async monetization callbacks and
    -- periodic services may request state before player setup has finished.
    if not self.readyPlayers[player] then return false end
    local data=self.profiles:get(player)
    if not data or player.Parent~=Players then return false end
    local function optional(key,callback,fallback)
        local ok,value=pcall(callback)
        if ok then return value end
        if not self.stateWarnings[key] then
            self.stateWarnings[key]=true U.warn("State "..key.." recovered: "..tostring(value))
        end
        return fallback
    end
    if self.gear then optional("equipment sync",function() self.gear:sync(player,data) end) end
    A.peak(data)
    local room = self.hotel and self.hotel.assignments[player]
    local inventory = {}
    for id,count in pairs(data.Inventory) do
        if Config.Items[id] then inventory[id]=count end
    end
    local placedCount=0 for _ in pairs(data.Furnishings) do placedCount+=1 end
    local equipment,wardrobe=Access.partition(data,Config,function(item)
        return optional("catalog "..tostring(item.Name),function()
            return (not self.assetReady or self.assetReady(item)) and (not self.clothing or self.clothing:ready(item))
        end,false)
    end)
    local gearState=optional("active gear",function() return self.gear and self.gear:state(player) or {} end,{})
    self:send(player,"State",{Ready=true,Money=data.Money,OwnsHotel=data.OwnsHotel,Room=room and room.Id or nil,
        Inventory=inventory,Equipment=equipment,Wardrobe=wardrobe,ActiveGear=gearState,Permits=data.Permits,Equipped=data.Appearance.Wearing,PlacedCount=placedCount,
        PeerEnabled=optional("peer permission",function() return self.trades and self.trades:enabled(player) or false end,false),
        StaffRole=optional("staff role",function() return self.monetization and self.monetization:isStaff(player) or false end,false),
        VendorRole=optional("vendor role",function() return self.monetization and self.monetization:vendor(player) or false end,false)})
    local ticket=self.joinTickets[player]
    if ticket and not ticket.SnapshotSent then
        ticket.SnapshotSent=true
        print("[WCE Startup] First account snapshot sent for "..player.UserId)
    end
    return true
end

ctx.clothing=ClassicClothing.new(ctx)
ctx.hasArt=MerchantArt.ready
ctx.assetReady=MerchantArt.itemReady
ctx.assetId=MerchantArt.idFor
local artOK,artErr=pcall(MerchantArt.prepare,ctx)
if not artOK then U.warn("Merch art preparation recovered: "..tostring(artErr)) end
local catalogOK,catalogErr=pcall(MerchantArt.catalogStatus,Config)
if not catalogOK then U.warn("Catalog diagnostic: "..tostring(catalogErr)) end
do
    local total,ready=0,0
    for _,item in pairs(Config.Items) do
        if item.LaserKit then
            total+=1
            local ok,available=pcall(ctx.assetReady,item)
            if ok and available then ready+=1 end
        end
    end
    print("[WCE Laser Pack] Exact catalog ready: "..ready.." / "..total.." variants")
    if ready==0 then U.warn("Exact laser pack not installed. Run WorldSetup.update1117() in Studio Edit mode.") end
end
-- Restocking is optional, never a prerequisite for player profiles,
-- circulation, hotel, events, or the rest of the gameplay server.
local restockOK,restockResult=pcall(function()
    return require(script.Parent.StandRestock).new(ctx)
end)
if restockOK then
    ctx.restock=restockResult
else
    U.warn("StandRestock initialization failed; continuing without personal restock: "..tostring(restockResult))
end
-- Install optional visual templates on PUBLIC pickup markers. Keep all prompts separate from artwork.
local visualRoot = shared:FindFirstChild("Assets")
local hats = visualRoot and visualRoot:FindFirstChild("Hats")
local merchandise=visualRoot and visualRoot:FindFirstChild("Merchandise")
local pickupNodes=map.HatSpawns:GetChildren()
for _,node in ipairs(map.MerchandiseSpawns:GetChildren()) do table.insert(pickupNodes,node) end
for _, node in ipairs(pickupNodes) do
    local item = Config.Items[node:GetAttribute("ItemId")]
    local template = item and ((merchandise and merchandise:FindFirstChild(item.Template)) or (hats and hats:FindFirstChild(item.Template)))
    local exactId=MerchantArt.idFor(item)
    if exactId then
        local displays=visualRoot and visualRoot:FindFirstChild("StandDisplays")
        template=displays and displays:FindFirstChild(node:GetAttribute("ItemId"))
        if not template or template:GetAttribute("WCE_SourceAssetId")~=exactId or template:GetAttribute("WCE_AssetRevision")~=2 then template=nil end
    end
    if node:IsA("BasePart") and item and ctx.assetReady(item) and not (item.EarlyReward or item.AttendanceReward or item.AvatarReplica) and template and template.Archivable and (template:IsA("Model") or template:IsA("BasePart")) then
        local visual = template:Clone()
        if not visual then continue end
        visual.Name = "WCE_HatVisual"
        for _, desc in ipairs(visual:GetDescendants()) do
            if desc:IsA("LuaSourceContainer") or desc:IsA("ProximityPrompt") or desc:IsA("ClickDetector") then desc:Destroy() end
            if desc:IsA("BasePart") then desc.Anchored=true desc.CanCollide=false desc.CanTouch=false desc.CanQuery=false end
        end
        if visual:IsA("BasePart") then visual.Anchored=true visual.CanCollide=false visual.CanTouch=false visual.CanQuery=false end
        visual:PivotTo(node.CFrame)
        visual.Parent=node
    end
end
shared:SetAttribute("WCE_BootStage",2)
ctx.identity=Identity.new(ctx)
ctx.ragdolls=Ragdolls.new(ctx)
ctx.hotel=Hotel.new(ctx)
ctx.furniture=Furniture.new(ctx)
ctx.avatar=Avatar.new(ctx)
local rigOK,rigModule=pcall(function() return require(script.Parent.RigChoice).new(ctx) end)
if rigOK then ctx.rigs=rigModule else U.warn("Optional rig switching disabled: "..tostring(rigModule)) end
local lookOK,lookErr=pcall(function() require(script.Parent.PlayerLook).install(ctx,lookRemote) end)
if not lookOK then U.warn("Optional first-person pose relay: "..tostring(lookErr)) end
-- Use registered room volumes if available. Keep all other startup systems
-- independent of this optional edit/runtime map integration.
local siteOK,siteResult=pcall(function()
    local sites=require(script.Parent.SiteSetup)
    ctx.siteSetup=sites
    sites.hidePreviews(base)
end)
if not siteOK then U.warn("Panel room registration recovered: "..tostring(siteResult)) end
-- Add only runtime fallback markers before services snapshot the map.
local opportunityOK,opportunityPoints=pcall(Opportunities.setup,ctx)
if not opportunityOK then U.warn("Opportunity setup recovered: "..tostring(opportunityPoints)) end
-- Static art and layouts must already exist in the saved Edit-mode map.
if ctx.siteSetup then
    local ok,err=pcall(ctx.siteSetup.reportServices,base)
    if not ok then U.warn("Service verification: "..tostring(err)) end
end
ctx.commerce=Commerce.new(ctx)
ctx.shops=Shops.new(ctx)
ctx.chaos=Chaos.new(ctx)
ctx.staff=Staff.new(ctx)
if opportunityOK then Opportunities.staffFallback(ctx,opportunityPoints) end
ctx.permits=Permits.new(ctx)
ctx.trades=Trades.new(ctx)
ctx.npcs=NPCs.new(ctx)
ctx.gear=Gear.new(ctx)
local namedOK,namedCount=pcall(function() return require(script.Parent.StandSetup).registerNamedLarge() end)
if not namedOK then U.warn("Named large stand registration recovered: "..tostring(namedCount))
elseif namedCount>0 then print("[WCE Stand] "..namedCount.." named large tables ready.") end
ctx.booths=Booths.new(ctx)
ctx.panels=Panels.new(ctx)
ctx.jobs=Jobs.new(ctx,JobMenus)
ctx.machines=Machines.new(ctx)
ctx.badges=Badges.new(ctx,BadgeCatalog)
ctx.attendance=Attendance.new(ctx)
do
    local ok,result=pcall(function() return require(script.Parent.Invites).new(ctx) end)
    if ok then ctx.invites=result else U.warn("Friend invitations unavailable: "..tostring(result)) end
end
ctx.welcome=Welcome.new(ctx)
ctx.miniEvents=MiniEvents.new(ctx)
ctx.soloCrowd=SoloCrowd.new(ctx)
ctx.monetization=Monetization.new(ctx,MonetizationCatalog)
ctx.staffAccess=StaffAccess.new(ctx)
ctx.elevators=Elevators.new(ctx)
local travelOK,travel=pcall(function() return require(script.Parent.Travel).new(ctx) end)
if travelOK then ctx.travel=travel else U.warn("Fast travel unavailable: "..tostring(travel)) end
local punchOK,punch=pcall(function() return require(script.Parent.Punch).new(ctx) end)
if punchOK then ctx.punch=punch else U.warn("Optional fist combat unavailable: "..tostring(punch)) end
for _,entry in ipairs({{"panelAudience","PanelAudience"},{"specialNPCs","SpecialNPCs"}}) do
    local ok,result=pcall(function() return require(script.Parent[entry[2]]).new(ctx) end)
    if ok then ctx[entry[1]]=result else U.warn(entry[2].." unavailable: "..tostring(result)) end
end
function ctx.npcUse(rig,target,humanoid)
    if ctx.gear and ctx.gear:npcAttack(rig,target,humanoid) then return true end
    for id,count in pairs(rig.Owned) do
        local handler=count>0 and useHandlers[id]
        if handler then
            local ok,used=pcall(handler,rig,target,humanoid)
            if ok and used==true then return true end
        end
    end
    return false
end

shared:SetAttribute("WCE_BootStage",3)

-- Server-only extension point. Other server scripts may award cash, grant items or report misconduct.
local api = ensure(ServerStorage,"WCE_API","Folder")
-- No event engine is required from the bootstrap, no event geometry is
-- registered here, and no work is added to the account snapshot.
function ctx:loadConventionEvents()
    if self.conventionEvents then return self.conventionEvents end
    if not Config.ConventionEvents.Enabled or self.ConventionLoading then return nil,"Event engine disabled or loading" end
    self.ConventionLoading=true
    local ok,result=pcall(function() return require(script.Parent.ConventionEvents).new(self) end)
    self.ConventionLoading=false
    if not ok then U.warn("Convention events unavailable: "..tostring(result)) return nil,tostring(result) end
    self.conventionEvents=result
    return result
end
function ctx:sendConventionCalendar(player)
    if self.conventionEvents then self.conventionEvents:calendar(player) return end
    local rules=require(script.Parent.ConventionEventRules)
    self:send(player,"ConventionCalendar",rules.calendar(Config.ConventionEvents,self.hourAbsolute,false))
end
function ctx:scheduleConventionEvents()
    if not Config.ConventionEvents.Enabled or not Config.ConventionEvents.AutoRun or self.ConventionScheduled then return end
    self.ConventionScheduled=true
    task.delay(math.max(30,Config.ConventionEvents.StartupDelay or 30),function()
        if self.profiles.closing then return end
        local event,why=self:loadConventionEvents()
        if event and event:hasReadyPlayer() then event:start(true)
        else self.ConventionScheduled=false if why then U.warn(why) end end
    end)
end
if game:GetService("RunService"):IsStudio() then
    local eventTest=ensure(api,"ConventionEvent","BindableFunction")
    eventTest.OnInvoke=function(id)
        if id=="Cancel" then
            if ctx.conventionEvents then return ctx.conventionEvents:cancel() end
            return false,"No event is running"
        end
        if id~="DanceBattle" and id~="MedievalBattle" then return false,"Unknown event" end
        local event,why=ctx:loadConventionEvents()
        if event then return event:force(id) end
        return false,why
    end
end
local economy = ensure(api,"Economy","BindableFunction")
economy.OnInvoke = function(operation,player,value,amount)
    if typeof(player)~="Instance" or not player:IsA("Player") then return false end
    local data=ctx.profiles:get(player)
    if not data then return false end
    if operation=="AwardMoney" or operation=="SpendMoney" then
        if not U.integer(value,1,Config.MaxMoney) then return false end
        local nextMoney=data.Money+(operation=="AwardMoney" and value or -value)
        if nextMoney<0 or nextMoney>Config.MaxMoney then return false end
        data.Money=nextMoney
    elseif operation=="GrantItem" then
        if not U.str(value) or not Config.Items[value] or (Config.Items[value].EarlyReward or Config.Items[value].AttendanceReward or Config.Items[value].AvatarReplica) or not U.integer(amount,1,Config.MaxItemCount) then return false end
        local count=(data.Inventory[value] or 0)+amount
        if count>Config.MaxItemCount then return false end
        data.Inventory[value]=count
    elseif operation=="ReportMisconduct" then
        if not U.str(value) then return false end
        ctx.staff:report(player,value) return true
    elseif operation=="CompletePermitMission" then
        if not U.str(value) then return false end
        return ctx.permits:complete(player,value)
    elseif operation=="GetMoney" then return data.Money
    else return false end
    ctx:state(player)
    return true
end

-- Studio-only diagnostics. No network remote and no production grant path.
if game:GetService("RunService"):IsStudio() then
    -- Studio server commands use only the isolated test store or session
    -- memory. There is no client-supplied player ID or published grant path.
    local cmdOK,cmdErr=pcall(function()
        local chat=game:GetService("TextChatService")
        local function command(name,alias,callback)
            local c=ensure(chat,name,"TextChatCommand")
            c.PrimaryAlias=alias c.Enabled=true
            c.Triggered:Connect(function(source,message)
                if not game:GetService("RunService"):IsStudio() or not source then return end
                local p=Players:GetPlayerByUserId(source.UserId)
                if not p then return end
                local ok,result,detail=pcall(callback,p,tostring(message))
                if not ok then U.warn("Studio command: "..tostring(result)) ctx:notice(p,"Studio command failed. See Output.")
                elseif detail then ctx:notice(p,detail) end
            end)
        end
        command("WCE_StudioSave","/wcesave",function(p) return ctx.profiles:saveStudio(p) end)
        command("WCE_StudioReset","/wcereset",function(p,message)
            if not message:lower():match("^%s*/wcereset%s+confirm%s*$") then
                return false,"Type /wcereset confirm to erase only this Studio test account and restart Play."
            end
            return ctx.profiles:resetStudio(p)
        end)
    end)
    if not cmdOK then U.warn("Studio save/reset commands: "..tostring(cmdErr)) end
    local debugProgress=ensure(api,"DebugProgress","BindableFunction")
    debugProgress.OnInvoke=function(operation,p)
        if not game:GetService("RunService"):IsStudio() or typeof(p)~="Instance" or not p:IsA("Player") or p.Parent~=Players then return false end
        if operation=="Save" then return ctx.profiles:saveStudio(p) end
        if operation=="Reset" then return ctx.profiles:resetStudio(p) end
        return false
    end
    local debugMerch=ensure(api,"DebugMerch","BindableFunction")
    debugMerch.OnInvoke=function(operation,player)
        if operation=="Status" then
            local counts={Hat=0,Weapon=0,Laser=0,Magic=0}
            for id,item in pairs(Config.Items) do
                if counts[item.Category]~=nil then
                    local valid=MerchantArt.itemReady(item)
                    if valid then counts[item.Category]+=1 end
                    print("[WCE DebugMerch] "..item.Category.." "..id.." "..(valid and "READY" or "MISSING").." | "..item.Name)
                end
            end
            print("[WCE DebugMerch] Hats="..counts.Hat.." Weapons="..counts.Weapon.." Lasers="..counts.Laser.." Staffs="..counts.Magic)
            return counts
        elseif operation=="TestLicense" then
            if not ctx.profiles.studio or (ctx.profiles.persistent and not ctx.profiles.testStore) then return false,"Test grants require a Studio test account." end
            if typeof(player)~="Instance" or not player:IsA("Player") or player.Parent~=Players then return false,"Select connected player." end
            local data=ctx.profiles:get(player)
            if not data then return false,"Account not ready." end
            for _,id in ipairs({"garments","medieval_armor","medieval_weapons","lasers","magic"}) do data.Permits[id]="Granted" end
            data.Money=math.max(data.Money,2000)
            ctx:state(player)
            return true,"Studio test account only: test permits and at least $2000. Buy from actual wholesale counter."
        end
        return false,"Unknown debug merchandise operation."
    end
    local debugEvents=ensure(api,"DebugEvents","BindableFunction")
    debugEvents.OnInvoke=function(kind)
        if kind=="AssetStatus" then return MerchantArt.status() end
        if kind=="Fire" then
            if not MerchantArt.ready("Extinguisher") then return false,"Exact extinguisher asset 62077247 missing." end
            for _,part in ipairs(ctx.chaos.targets) do
                if ctx.chaos:fire(part) then return true,part:GetFullName() end
            end
            return false,"No available real fire prop."
        elseif kind=="Flood" then
            if not Config.Events.FloodEnabled then return false,"Flood events are disabled." end
            for _,part in ipairs(ctx.chaos.floodZones) do
                if ctx.chaos:flood(part) then return true,part:GetFullName() end
            end
            return false,"No available flood zone."
        elseif kind=="Outfit" or kind=="Chase" or kind=="Spill" then
            if kind=="Chase" and not (MerchantArt.ready("Wizard") and MerchantArt.ready("Knight") and MerchantArt.ready("ClassicSword")) then return false,"Exact wizard, knight or sword asset missing; check AssetStatus." end
            for _,p in ipairs(Players:GetPlayers()) do
                local site=ctx.miniEvents:siteFor(p,kind,os.clock())
                if site and ctx.miniEvents:start(site,os.clock()) then return true,site.Model.Name end
            end
            return false,"No site ready (or no hidden, physically clear NPC entrance)."
        elseif kind=="CashCount" then
            local count=0 for _,drops in pairs(ctx.commerce.cash) do for _,drop in pairs(drops) do
                if drop.Expires>os.clock() then count+=1 end
            end end
            return count,Config.Money.GlobalCap
        end
        return false,"Unknown event."
    end
end

-- Trusted server-only character physics API.
local physicsAPI=ensure(api,"Ragdoll","BindableFunction")
physicsAPI.OnInvoke=function(operation,model,seconds)
    if typeof(model)~="Instance" or not model:IsA("Model") then return false end
    if operation=="Knockdown" then return ctx.ragdolls:knockdown(model,seconds) end
    if operation=="ResetFall" then ctx.ragdolls:resetFall(model) return true end
    return false
end
-- Trusted server scripts can extend the achievement catalog without new remotes.
local achievementAPI=ensure(api,"Achievements","BindableFunction")
achievementAPI.OnInvoke=function(operation,player,event,amount)
    if operation~="Record" or typeof(player)~="Instance" or not player:IsA("Player") or not U.str(event)
        or not U.integer(amount,1,10000) then return false end
    local known=false
    for _,def in pairs(BadgeCatalog.Definitions) do
        if type(def)=="table" and def.Kind~="Early" and def.Event==event then known=true break end
    end
    if not known or event=="Join" then return false end
    return A.add(ctx.profiles:get(player),event,amount)
end

-- Idempotent handshake. The client can attach after the server's first
-- message, or the first request can arrive before account loading finishes.
-- Never repeat profile acquisition, starter grants, tutorial progress or fees.
local function protectedJoinStep(name,fn)
    local ok,result=pcall(fn)
    if not ok then U.warn("Startup "..name.." recovered: "..tostring(result)) end
    return ok,result
end
local function sendSnapshot(player)
    if not ctx.readyPlayers[player] or not ctx.profiles:get(player) then return false end
    local ticket=ctx.joinTickets[player]
    if not ticket or ticket.Sending then return false end
    ticket.Sending=true
    local ok,sent=protectedJoinStep("account snapshot",function() return ctx:state(player) end)
    ticket.Sending=false
    if not ok or not sent then return false end
    -- A slow optional sync must not lock out subsequent account snapshots.
    if ticket.Syncing then return true end
    ticket.Syncing=true
    protectedJoinStep("clock",function() ctx:send(player,"Clock",ctx.hour) end)
    protectedJoinStep("hotel status",function() ctx.hotel:status(player,true) end)
    protectedJoinStep("cash sync",function() ctx.commerce:syncCash(player) end)
    protectedJoinStep("panel room sync",function() ctx.panels:syncPlayer(player) end)
    protectedJoinStep("tutorial sync",function() ctx.welcome:send(player) end)
    protectedJoinStep("attendance sync",function() ctx.attendance:send(player) end)
    protectedJoinStep("monetization sync",function() ctx.monetization:show(player) end)
    ticket.Syncing=false
    return true
end

local rate = {}
remote.OnServerEvent:Connect(function(player,action,a,b,d)
    if not U.str(action) then return end
    if action=="ReadyAck" then
        local ticket=ctx.joinTickets[player]
        if ticket and ticket.SnapshotSent and ctx.readyPlayers[player] and not ticket.Confirmed then
            ticket.Confirmed=true
            player:SetAttribute("WCE_AccountConfirmed",true)
            player:SetAttribute("WCE_JoinDetail","Account confirmed")
            print("[WCE Startup] Account handshake confirmed for "..player.UserId)
            ctx:scheduleConventionEvents()
        end
        return
    end
    local now=os.clock()
    local r=rate[player] or {Time=now,Tokens=12}
    rate[player]=r
    r.Tokens=math.min(12,r.Tokens+(now-r.Time)*5)
    r.Time=now
    if r.Tokens<1 then return end
    r.Tokens-=1
    if action=="Ready" then
        sendSnapshot(player)
        return
    end
    if not ctx.readyPlayers[player] or not ctx.profiles:get(player) then ctx:notice(player,"Your account is still loading.") return end
    if action=="ConventionCalendar" or action=="ConventionJoin" or action=="ConventionLeave" then
        if action=="ConventionCalendar" then ctx:sendConventionCalendar(player)
        elseif ctx.conventionEvents then
            if action=="ConventionJoin" and U.str(a) then ctx.conventionEvents:join(player,a)
            elseif action=="ConventionLeave" and U.str(a) then ctx.conventionEvents:leave(player,a) end
        end
        return
    end
    if ctx.conventionEvents and ctx.conventionEvents:busy(player) and (action=="FastTravel" or action=="RigToggle" or action=="StartPanel" or action=="JobAction" or action=="MachineAction" or action=="ElevatorRequest" or action=="QuickWear" or action=="AvatarWear" or action=="GearToggle" or action=="GearEquip" or action=="GearAdd" or action=="GearRemove") then
        ctx:notice(player,"Finish or leave the convention event first.")
        if action=="RigToggle" then ctx:send(player,"RigStatus",{Busy=false}) end
        return
    end
    if U.isDown(player.Character) then
        -- Always permit explicit cleanup/cancel on a downed player; never allow
        -- another paid or item transaction while the character is incapacitated.
        if action=="JobAction" and type(a)=="table" and a.Action=="Leave shift" then ctx.jobs:act(player,a)
        elseif action=="MachineAction" and type(a)=="table" and a.Action=="Close" then ctx.machines:act(player,a)
        elseif action=="PanelCancel" then ctx.panels:cancel(player,a) end
        return
    end
    if action=="ExtinguisherSpray" then ctx.chaos:spray(player,a)
    elseif action=="StaffCharge" then ctx.gear:staffCharge(player,a,b,d)
    elseif action=="LaserFire" then ctx.gear:fireLaser(player,a)
    elseif action=="PunchSwing" then if ctx.punch then ctx.punch:request(player,a) end
    elseif action=="FastTravel" then if ctx.travel then ctx.travel:go(player,a) end
    elseif action=="ElevatorRequest" then ctx.elevators:act(player,a,b)
    elseif action=="Monetization" then ctx.monetization:act(player,a,b)
    elseif action=="GuideAction" then ctx.welcome:act(player,a,b)
    elseif action=="ClaimRoom" then ctx.hotel:claim(player,a)
    elseif action=="CollectCash" then ctx.commerce:collect(player,a)
    elseif action=="SellItem" then ctx.commerce:sell(player,a)
    elseif action=="TradeOffer" then ctx.trades:offer(player,a,b,d)
    elseif action=="ReplyOffer" then ctx.trades:reply(player,a,b)
    elseif action=="ApplyPermit" then ctx.permits:apply(player,a)
    elseif action=="ApplyOnlinePermit" then ctx.permits:apply(player,a,true)
    elseif action=="OpenWholesale" then ctx.shops:openOnline(player)
    elseif action=="BuyCategory" then ctx.shops:buyCategory(player,a,b,d)
    elseif action=="OpenOwnedStand" then ctx.booths:openOwned(player)
    elseif action=="StockBoothCategory" then ctx.booths:stockCategory(player,a,b,d)
    elseif action=="SwitchBoothCategory" then ctx.booths:switchCategory(player,a,b,d)
    elseif action=="ClaimBooth" then ctx.booths:claim(player,a)
    elseif action=="MoveBooth" then ctx.booths:move(player,a,b,d)
    elseif action=="RestockBooth" then ctx.booths:restock(player,a)
    elseif action=="RestockBoothCategory" then ctx.booths:restockCategory(player,a)
    elseif action=="ListBoothCategory" then ctx.booths:listCategory(player,a)
    elseif action=="ClearBoothCategory" then ctx.booths:clearCategory(player,a)
    elseif action=="ListBooth" then ctx.booths:list(player,a,b)
    elseif action=="CloseBooth" then ctx.booths:close(player)
    elseif action=="BuyBooth" then ctx.booths:buy(player,a,b)
    elseif action=="PanelDirectory" then ctx.panels:directory(player,a,b=="Refresh")
    elseif action=="StartPanel" then ctx.panels:start(player,a,b,d)
    elseif action=="AttendPanel" then ctx.panels:attend(player,a)
    elseif action=="PanelCancel" then ctx.panels:cancel(player,a)
    elseif action=="PanelUse" then ctx.panels:use(player,a,b,d)
    elseif action=="PanelAnswer" then ctx.panels:answer(player,a,b,d)
    elseif action=="PanelReact" then ctx.panels:react(player,a,b)
    elseif action=="PanelExchange" then ctx.panels:offer(player,a)
    elseif action=="RageBait" then ctx.npcs:playerBait(player,a)
    elseif action=="HotelGuest" then ctx.hotel:guest(player,a,b)
    elseif action=="RoomManage" then local r=ctx.hotel:control(player) if r then ctx.hotel:showControl(player,r) end
    elseif action=="OpenDecor" then ctx.furniture:open(player)
    elseif action=="DecorPlace" then ctx.furniture:place(player,a)
    elseif action=="DecorStore" then ctx.furniture:store(player,a)
    elseif action=="ShopBuy" then ctx.shops:buy(player,a,b)
    elseif action=="RigToggle" then
        if ctx.rigs then ctx.rigs:request(player,a) else ctx:send(player,"RigStatus",{Busy=false}) ctx:notice(player,"Rig switching unavailable.") end
    elseif action=="GearToggle" then ctx.gear:toggle(player,a)
    elseif action=="GearEquip" then ctx.gear:take(player,a)
    elseif action=="GearAdd" then ctx.gear:take(player,a,true)
    elseif action=="GearRemove" then ctx.gear:removeSelection(player,a)
    elseif action=="InventoryDrop" then if ctx.gear.drops then ctx.gear.drops:dropPlayer(player,a) end
    elseif action=="StandPickup" then ctx.booths:pickupDisplay(player,a)
    elseif action=="DroppedPickup" then if typeof(a)=="Instance" and ctx.gear and ctx.gear.drops then ctx.gear.drops:pickup(a,player) end
    elseif action=="QuickWear" then
        local item=U.str(a) and Config.Items[a]
        if a=="Native" and U.str(b) then ctx.avatar:wear(player,b,"Native",true) elseif item and item.WearSlot then ctx.avatar:wear(player,item.WearSlot,a,true) end
    elseif action=="AvatarWear" then ctx.avatar:wear(player,a,b)
    elseif action=="AvatarColor" then ctx.avatar:setColor(player,a)
    elseif action=="JobAction" then ctx.jobs:act(player,a)
    elseif action=="MachineAction" then ctx.machines:act(player,a)
    end
end)

local function playerAdded(player)
    if player.Parent~=Players or ctx.joinTickets[player] or ctx.readyPlayers[player] then return end
    local ticket={}
    ctx.joinTickets[player]=ticket
    player:SetAttribute("WCE_JoinStage",1)
    player:SetAttribute("WCE_JoinDetail","Connecting to account")
    player:SetAttribute("WCE_JoinError",nil)
    player:SetAttribute("WCE_AccountConfirmed",false)
    local function alive()
        return ctx.joinTickets[player]==ticket and not ticket.Failed and player.Parent==Players
    end
    local function fail(message)
        if not alive() then return end
        ticket.Failed=true
        ctx.readyPlayers[player]=nil
        ctx.profiles:cancelLoad(player)
        local record=ctx.profiles.records[player]
        if record then record.Closing=true end
        player:SetAttribute("WCE_JoinError",message)
        U.warn("Account startup failed for "..player.UserId..": "..message)
        -- Show the cause before disconnecting; never substitute a fresh
        -- persistent account when a service or existing lease is unavailable.
        task.delay(1.5,function()
            if player.Parent==Players and ctx.joinTickets[player]==ticket then player:Kick(message) end
        end)
    end
    task.delay((Config.Startup or {}).JoinTimeout or 55,function()
        if alive() and not ticket.Confirmed then
            local phase=ticket.SnapshotSent and "client HUD acknowledgement"
                or (player:GetAttribute("WCE_JoinDetail") or "account initialization")
            fail("Account startup timed out at "..phase..". Please rejoin; your saved progress was not reset.")
        end
    end)
    local ok,loaded,reason=pcall(ctx.profiles.load,ctx.profiles,player,function(message)
        if alive() then player:SetAttribute("WCE_JoinDetail",message) end
    end)
    if not alive() then return end
    if not ok or not loaded then
        fail(ok and (reason or "Account unavailable. Please rejoin.") or "Account initialization failed. Please rejoin and check Output.")
        if not ok then U.warn("Profile exception: "..tostring(loaded)) end
        return
    end
    player:SetAttribute("WCE_JoinStage",2)
    player:SetAttribute("WCE_JoinDetail","Initializing player services")
    print("[WCE Startup] Profile ready for "..player.UserId.." | persistent="..tostring(ctx.profiles.persistent))
    -- Each optional feature is isolated. A malformed board, accessory, etc.
    -- cannot prevent a valid profile from reaching the player's HUD.
    for _,step in ipairs({{"monetization","join"},{"badges","join"},{"attendance","join"},{"invites","join"},
            {"welcome","join"},{"miniEvents","join"},{"avatar","watch"},{"rigs","watch"},
            {"gear","join"},{"punch","join"}}) do
        if not alive() then return end
        local name,method=step[1],step[2]
        local service=ctx[name]
        if service then
            player:SetAttribute("WCE_JoinDetail","Initializing "..name)
            protectedJoinStep(name,function() service[method](service,player) end)
        end
    end
    if not alive() then return end
    player:SetAttribute("WCE_JoinStage",3)
    player:SetAttribute("WCE_JoinDetail","Synchronizing interface")
    ctx.readyPlayers[player]=true
    sendSnapshot(player)
    ctx:notice(player,"Welcome to a convention of unspecified purpose.")
end
Players.PlayerRemoving:Connect(function(player)
    if ctx.conventionEvents then pcall(ctx.conventionEvents.leave,ctx.conventionEvents,player,nil,true) end
    ctx.readyPlayers[player]=nil ctx.joinTickets[player]=nil
    ctx.profiles:cancelLoad(player)
    -- A malformed asset or one failing teardown must not stop other cleanup
    -- or keep a profile lease held. Each cleanup is independent.
    for _,name in ipairs({"gear","elevators","monetization","attendance","miniEvents","welcome","badges","machines","jobs","panels","booths","trades","permits","avatar","furniture","shops","hotel","commerce","chaos","staff"}) do
        local ok,err=pcall(function() ctx[name]:remove(player) end)
        if not ok then U.warn("Cleanup "..name.." failed: "..tostring(err)) end
    end
    if ctx.invites then ctx.invites:remove(player) end
    if ctx.rigs then ctx.rigs:remove(player) end
    if ctx.travel then ctx.travel:remove(player) end
    if ctx.punch then
        local ok,err=pcall(ctx.punch.remove,ctx.punch,player)
        if not ok then U.warn("Fists cleanup recovered: "..tostring(err)) end
    end
    rate[player]=nil
    ctx.profiles:release(player)
end)
Players.PlayerAdded:Connect(playerAdded)
shared:SetAttribute("WCE_BootStage",4)
for _, player in ipairs(Players:GetPlayers()) do task.spawn(playerAdded,player) end
task.spawn(function()
    while true do task.wait(Config.SaveInterval) ctx.profiles:autosave() end
end)
game:BindToClose(function() ctx.profiles:shutdown() end)
task.spawn(function()
    local start=os.clock()
    while true do
        ctx.hourAbsolute=Config.InitialHour+(os.clock()-start)*24/(Config.DayMinutes*60)
        ctx.hour=ctx.hourAbsolute%24
        Lighting.ClockTime=ctx.hour
        ctx:broadcast("Clock",ctx.hour)
        task.wait(1)
    end
end)
print("[WCE] " .. Config.Version .. " started. Persistent profiles: " .. tostring(ctx.profiles.persistent))
-- World UI in WCEMap (including imported leaderboard surfaces) can still
-- contain legacy colors. Palette work is isolated from profile startup.
task.defer(function()
    local ok,err=pcall(function()
        local theme=require(shared.UITheme)
        for _,obj in ipairs(base:GetDescendants()) do
            if obj:IsA("SurfaceGui") or obj:IsA("BillboardGui") then theme.normalize(obj) end
        end
        base.DescendantAdded:Connect(function(obj)
            if obj:IsA("SurfaceGui") or obj:IsA("BillboardGui") then
                task.defer(function() if obj.Parent then theme.normalize(obj) end end)
            elseif (obj:IsA("GuiObject") or obj:IsA("UIStroke") or obj:IsA("UIGradient"))
                and (obj:FindFirstAncestorWhichIsA("SurfaceGui") or obj:FindFirstAncestorWhichIsA("BillboardGui")) then
                theme.normalizeObject(obj)
            end
        end)
    end)
    if not ok then U.warn("World UI palette: "..tostring(err)) end
end)
-- Lights are independent of account bootstrap and never replace map assets during Play.
task.defer(function()
    local ok,err=pcall(function() require(script.Parent.CeilingLights).start(Config.CeilingLights) end)
    if not ok then U.warn("Ceiling light cycle: "..tostring(err)) end
end)
-- Studio best-effort background recovery is intentionally after bootstrap.
local previewsOK,previewsErr=pcall(function() require(script.Parent.InventoryPreviews).start(ctx) end)
if not previewsOK then U.warn("Inventory preview startup: "..tostring(previewsErr)) end
local recoveryOK,recoveryErr=pcall(MerchantArt.repairStudio,ctx,function(key)
    if key=="StaffVisor" and ctx.staff then
        for _,npc in ipairs(ctx.staff.staff) do
            if npc.Model.Parent and npc.Hum.Health>0 then pcall(ctx.staff.uniform,ctx.staff,npc.Model,npc.Hum) end
        end
    end
    if (key=="TerribleHat" or key=="Wizard" or key=="Knight") and ctx.miniEvents and ctx.miniEvents.mobiles then
        ctx.miniEvents.mobiles:refreshCache()
    end
    if ctx.machines then
        for id,item in pairs(Config.Items) do
            if item.Template==key then ctx.machines:assetRecovered(id) end
        end
    end
    for _,p in ipairs(Players:GetPlayers()) do
        if ctx.profiles:get(p) then pcall(ctx.state,ctx,p) end
    end
end)
if not recoveryOK then U.warn("Asset recovery unavailable: "..tostring(recoveryErr)) end
