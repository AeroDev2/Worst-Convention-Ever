-- WCE v1.1.9 | Edit-mode-only setup for map artwork, no game logic installer.
local RunService=game:GetService("RunService")
local Config=require(game:GetService("ReplicatedStorage").WCE.Config)
local Platforms=require(script.Parent.PlatformSetup)
local Art=require(script.Parent.TimeBoardArt)
local W={}
local function assertEdit()
    assert(RunService:IsStudio() and not RunService:IsRunning(),"Run this from Studio's Command Bar in Edit mode")
end
function W.hud()
    assertEdit()
    local template=require(game:GetService("ReplicatedStorage").WCE.HUDTemplate)
    local gui=template.create(game:GetService("StarterGui"))
    print("[WCE HUD] Editable layout: "..gui:GetFullName())
    return gui
end
-- Exact café props and a saved job workstation, never installed during Play.
function W.cafe(counter)
    assertEdit()
    return require(script.Parent.CafeSetup).install(counter)
end
function W.cafeOnSelected()
    assertEdit()
    local selected=game:GetService("Selection"):Get()
    assert(#selected==1 and selected[1]:IsA("BasePart"),"Select the café countertop BasePart")
    return W.cafe(selected[1])
end
function W.useSelectedCafeAsset(key)
    assertEdit()
    return require(script.Parent.CafeSetup).adopt(key)
end
function W.uiPalette()
    assertEdit()
    local theme=require(game:GetService("ReplicatedStorage").WCE.UITheme)
    local starter=game:GetService("StarterGui")
    -- Only our ScreenGuis, never a builder's unrelated GUI or world art.
    for _,name in ipairs({"WorstConventionEver","WCE_Topbar","WCE_InventoryDock","WCE_ReturnCalendar","WCE_Invite"}) do
        local gui=starter:FindFirstChild(name)
        if gui and gui:IsA("ScreenGui") then theme.normalize(gui) end
    end
    local map=workspace:FindFirstChild("WCEMap")
    if map then
        for _,obj in ipairs(map:GetDescendants()) do
            if obj:IsA("SurfaceGui") or obj:IsA("BillboardGui") then theme.normalize(obj) end
        end
    end
    print("[WCE UI] Saved WCE GUI ink updated to RGB 230,230,255; styling preserved.")
end
function W.ceilingLights(root,source)
    assertEdit()
    return require(script.Parent.CeilingLights).replace(Config.CeilingLights,root,source)
end
function W.combatAnimations()
    assertEdit()
    return require(script.Parent.PunchAnimations).setup()
end
function W.update119()
    assertEdit()
    local gui=W.hud()
    local f=W.combatAnimations()
    print("[WCE Setup v1.1.9] HUD migrated; editable combat slots: "..f:GetFullName())
    return gui,f
end
function W.lasers()
    assertEdit()
    return require(script.Parent.LaserKitSetup).import(require(script.Parent.MerchantArt))
end
function W.useSelectedLasers()
    assertEdit()
    return require(script.Parent.LaserKitSetup).importSelected(require(script.Parent.MerchantArt))
end
-- Run once outside Play. Imports remain ordinary editable place instances.
function W.toys()
    assertEdit() return require(script.Parent.ToyKitSetup).import(require(script.Parent.ExactAssets))
end
function W.useSelectedToys()
    assertEdit() return require(script.Parent.ToyKitSetup).importSelected(require(script.Parent.ExactAssets))
end
function W.panelDummy()
    assertEdit()
    return require(script.Parent.PanelDummy).prepare()
end
function W.admin()
    assertEdit()
    return require(script.Parent.AdminSetup).install()
end
function W.adminReport()
    assertEdit()
    return require(script.Parent.AdminSetup).report()
end
function W.music(ids)
    assertEdit()
    return require(script.Parent.MusicSetup).install(ids)
end
function W.setMusicTrack(name,id)
    assertEdit()
    return require(script.Parent.MusicSetup).setTrack(name,id)
end
function W.addMusicTrack(name,id,duration)
    assertEdit()
    return require(script.Parent.MusicSetup).addTrack(name,id,duration)
end
function W.useSelectedMusicSpeaker(key)
    assertEdit()
    return require(script.Parent.MusicSetup).useSelected(key)
end
function W.useSelectedMusicRooms()
    assertEdit()
    return require(script.Parent.MusicSetup).useSelectedRooms()
end
function W.gunAnimations()
    assertEdit()
    return require(script.Parent.GunAnimationSetup).import()
end
function W.useSelectedGunAnimations(rig)
    assertEdit()
    return require(script.Parent.GunAnimationSetup).useSelected(rig)
end
function W.setMingGrip(rig,grip)
    assertEdit()
    assert((rig=="R6" or rig=="R15") and typeof(grip)=="CFrame","Use R6/R15 and an authored CFrame grip")
    local a=require(script.Parent.ExactAssets).template("kit_weapon_375294153_1670477343")
    assert(a,"Ming_qiang model missing")
    a:SetAttribute("WCE_GunGrip"..rig,grip)
    a:SetAttribute("WCE_GunGripManual"..rig,true)
end
-- Identify broken embedded content without deleting or replacing map art.
function W.assetReferences()
    assertEdit()
    local ids={["119387630516857"]=true,["128216333"]=true}
    local hits=0
    for _,root in ipairs({workspace,game:GetService("ServerStorage"),game:GetService("ReplicatedStorage"),game:GetService("StarterGui")}) do
        for _,o in ipairs(root:GetDescendants()) do
            local properties=o:IsA("MeshPart") and {"MeshId","TextureID"}
                or o:IsA("SpecialMesh") and {"MeshId","TextureId"}
                or (o:IsA("Decal") or o:IsA("Texture")) and {"Texture"}
                or (o:IsA("ImageLabel") or o:IsA("ImageButton")) and {"Image"}
                or o:IsA("Sound") and {"SoundId"} or o:IsA("Animation") and {"AnimationId"}
                or o:IsA("Shirt") and {"ShirtTemplate"} or o:IsA("Pants") and {"PantsTemplate"}
                or o:IsA("SurfaceAppearance") and {"ColorMap","NormalMap","MetalnessMap","RoughnessMap"}
                or {}
            for _,prop in ipairs(properties) do
                local ok,v=pcall(function() return o[prop] end)
                if ok and type(v)=="string" then
                    local id=v:match("rbxassetid://(%d+)") or v:match("[?&]id=(%d+)")
                    if ids[id] then
                        hits+=1 print("[WCE Asset Reference] "..id.." | "..o:GetFullName().."."..prop)
                    end
                end
            end
        end
    end
    if hits==0 then print("[WCE Asset Reference] No direct saved references to the two reported IDs. May be dynamically loaded or embedded in a mesh/model.") end
    return hits
end
-- Cumulative setup: an optional art failure does not skip the next subsystem.
-- All imported templates remain editable/saved; runtime is never the only
-- source of a stationary asset. Run this once after Rojo sync, then SAVE.
function W.update1117()
    assertEdit()
    local art=require(script.Parent.ExactAssets)
    local function step(label,fn)
        print("[WCE Setup 1.1.17] "..label)
        local ok,a,b=pcall(fn)
        if not ok then warn("[WCE Setup 1.1.17] "..label..": "..tostring(a)) end
        return ok and a,b
    end
    step("Repair missing named assets",art.repairAll)
    step("Fix HUD",W.hud)
    step("Panel dummy",W.panelDummy)
    local function packReady(flag)
        local n,m=0,0
        for _,item in pairs(Config.Items) do if item[flag] then
            n+=1 if art.itemReady(item) then m+=1 end
        end end
        return n>0 and n==m
    end
    if not packReady("HatKit") then step("Repair hat kit",function() return require(script.Parent.HatKitSetup).import(art) end) end
    -- Repair the existing gun classification before checking the kit.
    step("Ming_qiang grip and metadata",art.repairMingQiang)
    if not packReady("WeaponKit") then step("Repair medieval weapon pack",function() return require(script.Parent.WeaponKitSetup).import(art) end) end
    if not packReady("LaserKit") then step("Repair laser weapons pack",W.lasers) end
    if not packReady("ToyKit") then step("Repair toys pack",W.toys) end
    step("Musket stock clips",W.gunAnimations)
    step("Vantage quarantine (inactive until audit)",W.admin)
    step("Broken embedded content references",W.assetReferences)
    art.status()
    print("[WCE Setup 1.1.17] FINISHED. Save your place now. Missing entries above need Roblox/Toolbox verification. Vantage remains disabled until audited.")
end
function W.update1116()
    assertEdit()
    W.hud()
    require(script.Parent.ExactAssets).repairMingQiang()
    return W.panelDummy()
end
function W.update1115()
    assertEdit()
    local assets=require(script.Parent.ExactAssets)
    local keys={"SpaceHelmet","SuspiciousSoda","StaffVisor","TerribleHat","MeteorStaff","WoodlandStaff","IceStaff","WindStaff",
        "IncendiaryGrenade","SmokeGrenade","BurstGrenade","ToyBear","ToyDuck","FusionCoil","SpeedCoil","GravityCoil","GrowPotion","ShrinkPotion","HealPotion"}
    local ready,missing=0,{}
    for _,key in ipairs(keys) do
        local ok,result=pcall(assets.importOne,key,false)
        if ok and result then ready+=1 else table.insert(missing,key) warn("[WCE Setup] "..key.." unavailable: "..tostring(result)) end
    end
    local laserOK,laserCount=pcall(W.lasers)
    if not laserOK or not laserCount or laserCount==0 then warn("[WCE Setup] Laser pack not installed; the existing LaserGun is still offered if ready.") end
    local toyOK,toyCount=pcall(W.toys)
    if not toyOK or toyCount==0 then warn("[WCE Setup] Toys pack failed or yielded no recognizable items; see individual fallback results.") end
    print("[WCE Setup v1.1.15] Ready "..ready.."/"..#keys.." requested/replacement assets. Save the place.")
    if #missing>0 then warn("[WCE Setup] Still missing: "..table.concat(missing,", ")..". Insert original via Toolbox, select it and use ExactAssets.adoptSelected with its named key.") end
    return ready,#keys,toyOK and toyCount or 0
end
function W.update1112()
    assertEdit()
    local assets=require(script.Parent.ExactAssets)
    local keys={"StaffVisor"}
    for _,key in ipairs(assets.MagicKeys) do table.insert(keys,key) end
    for _,key in ipairs(keys) do
        local ok,result=pcall(assets.importOne,key,false)
        if not ok or not result then
            warn("[WCE Setup] "..key.." unavailable: "..(ok and "see exact asset download/validation details above" or tostring(result)))
        end
    end
    local magic,visor,missing=assets.magicStatus()
    local ready=magic+(visor and 1 or 0)
    print("[WCE Setup v1.1.12] Exact staff/visor assets: "..ready.."/5; purchasable magical staffs: "..magic.."/4; visor: "..(visor and "READY" or "MISSING")..". Save the place.")
    if ready<5 then
        warn("[WCE Setup] For each missing exact asset, insert it from Toolbox, select the original root, then run require(game.ServerScriptService.WCE.ExactAssets).adoptSelected(\"AssetKey\"). Missing: "..table.concat(missing,", ")..(not visor and "; StaffVisor" or ""))
    end
    return ready
end
function W.update1111() return W.update1112() end
function W.update118()
    assertEdit()
    local ok,gui=pcall(W.hud)
    if not ok then warn("[WCE HUD] "..tostring(gui)) end
    local good,n=pcall(W.lasers)
    if not good then warn("[WCE Laser Pack] "..tostring(n)) end
    print("[WCE Setup v1.1.8] HUD: "..(ok and gui:GetFullName() or "not configured").."; exact laser pairs: "..tostring(good and n or 0))
    return ok and good and n>0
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
function W.adoptMachine(kind,public)
    assertEdit()
    return require(script.Parent.MachineSetup).adopt(kind,public)
end
function W.machineSpot(kind)
    assertEdit()
    return require(script.Parent.MachineSetup).spot(kind)
end
function W.machineClawDemo()
    assertEdit()
    return require(script.Parent.MachineSetup).demo()
end
function W.hotelArcade()
    assertEdit()
    return require(script.Parent.LobbyArcadeSetup).install()
end
function W.organizeMachines()
    assertEdit()
    return require(script.Parent.LobbyArcadeSetup).organize()
end
function W.hotelArcadeReport()
    assertEdit()
    return require(script.Parent.LobbyArcadeSetup).report()
end
function W.nativeVending()
    assertEdit()
    return require(script.Parent.NativeVendingSetup).install()
end
return W
