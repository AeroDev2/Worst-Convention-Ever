-- WCE v1.1.5 | exact, developer-selected Creator Store assets. Preferred assets with explicit Creator Store fallbacks.
local RS=game:GetService("ReplicatedStorage")
local SS=game:GetService("ServerStorage")
local Run=game:GetService("RunService")
local A={}
local REV=2
local LASER_PACK=119516335440824
local TOY_PACK=329903824
local V=Vector3.new
A.Manifest={
    {Name="Wizard",Id=9868942034,Kind="Rig",Required=true},
    {Name="Knight",Id=91247507209654,Kind="Rig",Required=true},
    {Name="Extinguisher",Id=62077247,Kind="Tool",Size=1.8,Required=true},
    {Name="MoneyBill",Id=37885243,Kind="Money",Size=1.6,Required=true},
    {Name="ClassicSword",Id=47433,Kind="Tool",Item="classic_sword",Size=3.5,Required=true},
    {Name="LaserGun",Id=10538574949,Kind="Tool",Item="laser_gun",Size=2.6},
    {Name="ThrowableFish",Id=70777886126586,AlternateId=9223655599,Kind="Tool",Item="throwable_fish",Size=1.9},
    {Name="SprayCan",Id=24352070,Kind="Tool",Item="spray_can",Size=1.2},
    {Name="ConventionCat",Id=7128039262,Kind="Pet",Item="convention_cat",Size=2.2},
    {Name="KnightHelmet",Id=8252836184,Kind="Hat",Item="knight_helmet",Size=2.2},
    {Name="SpaceHelmet",Id=26943926,Alternates={524276830,29822695},Kind="Hat",Item="space_helmet",Size=2.3},
    {Name="SuitOfficials",Id=11330911907,Kind="Official"},
    {Name="SuitOfficialsAlternate",Id=18153353322,Kind="Official",OptionalService=true}, -- The Businessman
    {Name="ShopOfficialFallback",Id=134041291704759,Kind="Official",OptionalService=true}, -- Shop NPC V3
    {Name="SuspiciousSoda",Id=38858219,Alternates={3685228857,345989288,9298756218,134267177},Kind="Tool",Item="suspicious_soda",Size=1.1,MachineProduct=true},
    {Name="StockRedCap",Id=48474313,Kind="Hat",Item="stock_red_cap",Size=1.9},
    {Name="StockVisor",Id=2646473721,Kind="Hat",Item="stock_visor",Size=1.9},
    {Name="StaffVisor",Id=7643409,Alternates={2646473721},Kind="Hat"},
    {Name="MeteorStaff",Id=7009496785,Alternates={87388001,35931767,33551116},Kind="Tool",Item="meteor_staff"},
    {Name="WoodlandStaff",Id=10452348262,Alternates={14492665966,23458545},Kind="Tool",Item="woodland_staff"},
    {Name="IceStaff",Id=7894228999,Alternates={2779542284,29523741,13622367996},Kind="Tool",Item="ice_staff"},
    {Name="WindStaff",Id=2779544337,Alternates={99179691086627,10815709188},Kind="Tool",Item="wind_staff"},
    {Name="TerribleHat",Id=691531752,Alternates={48474313},Kind="Hat",Item="terrible_hat",Size=2.4},
    {Name="IncendiaryGrenade",Id=1191163916,Kind="Tool",Item="incendiary_grenade",Alternates={74796788,55861735}},
    {Name="SmokeGrenade",Id=5727059278,Kind="Tool",Item="smoke_grenade",Alternates={25634367}},
    {Name="BurstGrenade",Id=6393767252,Kind="Tool",Item="bounce_grenade",Alternates={74796788,55861735}},
    {Name="ToyBear",Id=329903824,Kind="Tool",Item="toy_bear",Alternates={4708429939,121584438074554},Match="bear"},
    {Name="ToyDuck",Id=329903824,Kind="Tool",Item="toy_duck",Alternates={24744440,66779955},Match="duck"},
    {Name="FusionCoil",Id=15914747847,Kind="Tool",Item="fusion_coil",Alternates={12124152417,12751718391}},
    {Name="SpeedCoil",Id=5003973095,Kind="Tool",Item="speed_coil",Alternates={99292023,2413977048,12403904845}},
    {Name="GravityCoil",Id=12844140259,Kind="Tool",Item="gravity_coil",Alternates={57634187,35008371}},
    {Name="GrowPotion",Id=10599872585,Kind="Tool",Item="grow_potion",Alternates={7209520398},Match="grow",MatchAlternates=true},
    {Name="ShrinkPotion",Id=10599872585,Kind="Tool",Item="shrink_potion",Alternates={7209520398},Match="shrink",MatchAlternates=true},
    {Name="HealPotion",Id=11460137833,Kind="Tool",Item="heal_potion",Alternates={21076520,17548316662}},
}
local byName,byId={},{}
local function sourceIds(def)
    local ids={def.Id}
    if def.AlternateId then table.insert(ids,def.AlternateId) end
    for _,id in ipairs(def.Alternates or {}) do table.insert(ids,id) end
    return ids
end
local function allowedId(def,id)
    for _,candidate in ipairs(sourceIds(def)) do if candidate==id then return true end end
    return false
end
for _,def in ipairs(A.Manifest) do byName[def.Name]=def byId[def.Id]=def if def.AlternateId then byId[def.AlternateId]=def end end
local function folder(parent,name)
    local f=parent:FindFirstChild(name)
    if f then assert(f:IsA("Folder"),name.." must be a Folder") return f end
    f=Instance.new("Folder") f.Name=name f.Parent=parent return f
end
function A.folders()
    local s=folder(SS,"WCEAssets")
    local r=folder(RS:WaitForChild("WCE"),"Assets")
    return {Tools=folder(s,"Tools"),EventActors=folder(s,"EventActors"),Pets=folder(s,"Pets"),
        Wearables=folder(r,"Wearables"),StandDisplays=folder(r,"StandDisplays"),
        EventProps=folder(r,"EventProps"),MachineProducts=folder(r,"MachineProducts"),Assets=r}
end
local function parentFor(def,f)
    if def.Kind=="Rig" or def.Kind=="Official" then return f.EventActors end
    if def.Kind=="Tool" then return f.Tools end
    if def.Kind=="Hat" then return f.Wearables end
    if def.Kind=="Pet" then return f.Pets end
    return f.Assets
end
local function getFolder(def)
    local base=SS:FindFirstChild("WCEAssets")
    local wce=RS:FindFirstChild("WCE") local assets=wce and wce:FindFirstChild("Assets")
    if def.Kind=="Rig" or def.Kind=="Official" then return base and base:FindFirstChild("EventActors") end
    if def.Kind=="Tool" then return base and base:FindFirstChild("Tools") end
    if def.Kind=="Pet" then return base and base:FindFirstChild("Pets") end
    if def.Kind=="Hat" then return assets and assets:FindFirstChild("Wearables") end
    return assets
end
-- Keep legacy mesh classes and modern avatar geometry. Never execute included
-- third-party scripts, sounds, remotes, prompts, dynamic packages or behaviors.
local visual={Model=true,Folder=true,Part=true,MeshPart=true,UnionOperation=true,
    WedgePart=true,CornerWedgePart=true,TrussPart=true,SpecialMesh=true,BlockMesh=true,
    CylinderMesh=true,FileMesh=true,Decal=true,Texture=true,SurfaceAppearance=true,
    Attachment=true,Bone=true,FaceControls=true,WrapLayer=true,WrapTarget=true,WrapDeformer=true}
local joints={Motor6D=true,Motor=true,Weld=true,ManualWeld=true,Snap=true,WeldConstraint=true}
local clothing={Humanoid=true,Animator=true,Accessory=true,Hat=true,Shirt=true,Pants=true,
    ShirtGraphic=true,BodyColors=true,CharacterMesh=true}
function A.sanitize(root,kind)
    local rig=kind=="Rig" local equip=kind=="Tool" or kind=="Hat"
    for _,o in ipairs(root:GetDescendants()) do
        if not (visual[o.ClassName] or rig and clothing[o.ClassName] or (rig or equip) and joints[o.ClassName]) then
            o:Destroy()
        end
    end
    local all={root}
    for _,o in ipairs(root:GetDescendants()) do table.insert(all,o) end
    local count=0
    for _,o in ipairs(all) do
        if o:IsA("BasePart") then
            count+=1
            if rig then
                o.Anchored=false
                if o.Parent~=root then o.CanCollide=false o.CanTouch=false o.CanQuery=false o.Massless=true end
            else
                o.Anchored=not equip o.CanCollide=false o.CanTouch=false o.CanQuery=false o.Massless=true
            end
        elseif o:IsA("JointInstance") or o:IsA("WeldConstraint") then
            local p0,p1=o.Part0,o.Part1
            if not p0 or not p1 or not p0:IsDescendantOf(root) or not p1:IsDescendantOf(root) then o:Destroy() end
        end
    end
    return count
end
local function all(root)
    local result={root}
    for _,o in ipairs(root:GetDescendants()) do table.insert(result,o) end
    return result
end
local function first(root,predicate)
    for _,o in ipairs(all(root)) do if predicate(o) then return o end end
end
local function parts(root)
    local n,shown,meshes,decals=0,0,0,0
    for _,x in ipairs(all(root)) do
        if x:IsA("BasePart") then n+=1 if x.Transparency<1 then shown+=1 end end
        if x:IsA("MeshPart") or x:IsA("DataModelMesh") then meshes+=1 end
        if x:IsA("Decal") or x:IsA("Texture") then decals+=1 end
    end
    return n,shown,meshes,decals
end
local function visibleGeometry(root)
    local _,shown=parts(root)
    if shown>0 then return true end
    -- Some money decals are on transparent carriers; preserve them.
    for _,x in ipairs(root:GetDescendants()) do
        if (x:IsA("Decal") or x:IsA("Texture")) and x.Transparency<1 then return true end
    end
    return false
end
local function sourceMatches(def,x)
    local id=x:GetAttribute("WCE_SourceAssetId")
    return allowedId(def,id)
end
local function copyDefinition(def) local t={} for k,v in pairs(def) do t[k]=v end return t end
local function actualDefinition(def,x)
    local id=x and x:GetAttribute("WCE_SourceAssetId")
    if id and id~=def.Id and allowedId(def,id) then
        local copy=copyDefinition(def) copy.Id=id return copy
    end
    return def
end
local function check(def,x,strict)
    if not x then return false,"no template" end
    if x:GetAttribute("WCE_FallbackArt")==true or x:GetAttribute("WCE_FallbackActor")==true then return false,"generated substitute" end
    if strict and (not sourceMatches(def,x) or x:GetAttribute("WCE_AssetRevision")~=REV) then
        return false,"not imported by the exact-asset repair"
    end
    if not x.Archivable then return false,"template not Archivable" end
    if def.Kind=="Rig" then
        local h=x:IsA("Model") and x:FindFirstChildOfClass("Humanoid")
        local r=x:FindFirstChild("HumanoidRootPart") local head=x:FindFirstChild("Head")
        if not h or not r or not r:IsA("BasePart") or not head or not head:IsA("BasePart")
            or not x:FindFirstChildWhichIsA("Motor6D",true) then return false,"not a connected humanoid rig (Humanoid, Head, HumanoidRootPart, Motor6D required)" end
        local n=parts(x) if n<6 or n>180 then return false,"rig part count outside 6..180: "..n end
        local _,dim=x:GetBoundingBox()
        if dim.Y<2 or dim.Y>11 or dim.X>10 or dim.Z>10 then
            return false,"rig bounding size incompatible with the current walking NPC clearance"
        end
    elseif def.Kind=="Official" then
        if not x:IsA("Model") then return false,"not an imported model" end
        local body=x:FindFirstChild("Head") and (x:FindFirstChild("Torso") or x:FindFirstChild("UpperTorso"))
        local statue=x:GetAttribute("WCE_OfficialStatic")==true
        if not body and not statue then return false,"not a recognizable rig or validated static source model" end
        local n=parts(x)
        local _,dim=x:GetBoundingBox()
        if n<(statue and 1 or 5) or n>180 or dim.Y<2 or dim.Y>20 or dim.X>20 or dim.Z>20 then return false,"invalid static official dimensions" end
        if statue and (dim.X>dim.Y*1.35 or dim.Z>dim.Y*1.35) then return false,"static import is too wide to be a single clerk" end
    elseif def.Kind=="Tool" or def.Kind=="Hat" then
        if def.Kind=="Tool" and not x:IsA("Tool") or def.Kind=="Hat" and not x:IsA("Accessory") then return false,"wrong equip template class" end
        local h=x:FindFirstChild("Handle")
        if not h or not h:IsA("BasePart") then return false,"missing direct Handle" end
        local n=parts(x) if n<1 or n>64 then return false,"equipment part count outside 1..64: "..n end
    elseif not x:IsA("Model") and not x:IsA("BasePart") then return false,"not a visual model" end
    if not visibleGeometry(x) then return false,"no visible geometry or decals" end
    for _,o in ipairs(x:GetDescendants()) do
        if o:IsA("LuaSourceContainer") or o:IsA("RemoteEvent") or o:IsA("RemoteFunction") then return false,"third-party executable/remotes present" end
    end
    return true
end
-- Runtime uses a cached verified reference. No repeated scans through rigs in the
-- shopping/navigation loops. Import/prepare performs full structural validation.
local verified={}
function A.template(name)
    if type(name)=="string" and name:match("^WCE_NativeSnack_%w[%w_]*$") then
        local base=SS:FindFirstChild("WCEAssets")
        local tools=base and base:FindFirstChild("Tools")
        local x=tools and tools:FindFirstChild(name)
        local h=x and x:FindFirstChild("Handle")
        if x and x:IsA("Tool") and x.Archivable and x:GetAttribute("WCE_NativeSnack")==true
            and h and h:IsA("BasePart") then return x end
        return nil
    end
    local d=byName[name]
    if not d and type(name)=="string" and name:match("^kit_weapon_%d+_%d+$") then
        d={Name=name,Id=927060151,Kind="Tool"}
    end
    if not d and type(name)=="string" and name:match("^kit_laser_%d+_%d+$") then
        d={Name=name,Id=LASER_PACK,Kind="Tool"}
    end
    if not d and type(name)=="string" and name:match("^kit_toy_%d+_%d+$") then d={Name=name,Id=TOY_PACK,Kind="Tool"} end
    if not d then return nil end
    local p=getFolder(d)
    local x=p and p:FindFirstChild(name)
    if not x then return nil end
    if verified[name]==x and sourceMatches(d,x) and x:GetAttribute("WCE_AssetRevision")==REV then return x end
    if check(d,x,true) then verified[name]=x return x end
    return nil
end
function A.officialTemplate()
    for _,name in ipairs({"SuitOfficials","SuitOfficialsAlternate","ShopOfficialFallback"}) do
        local template=A.template(name)
        if template then return template,name end
    end
end
function A.ready(name) return A.template(name)~=nil end
function A.idFor(item)
    if item and item.HatKit==true then return 4919187225 end
    if item and item.LaserKit==true then return LASER_PACK end
    if item and item.WeaponKit==true then return 927060151 end
    if item and item.ToyKit==true then return TOY_PACK end
    local d=item and byName[item.Template]
    if d and (d.AlternateId or d.Alternates) then local x=A.template(d.Name) if x then return x:GetAttribute("WCE_SourceAssetId") end end
    return d and d.Id
end
-- Always use the imported source, not the preferred ID in Config.
function A.productReady(item,x)
    if not item or not x or not x.Archivable or not (x:IsA("Model") or x:IsA("BasePart")) then return false end
    if not item.AssetId then return true end
    local id=A.idFor(item)
    return id~=nil and x:GetAttribute("WCE_SourceAssetId")==id and x:GetAttribute("WCE_AssetRevision")==REV
        and (x:IsA("BasePart") or x:FindFirstChildWhichIsA("BasePart",true)~=nil)
end
function A.itemReady(item)
    if not item then return false end
    if item.NativeSnack then
        local w=RS:FindFirstChild("WCE") local assets=w and w:FindFirstChild("Assets")
        local f=assets and assets:FindFirstChild("MachineProducts")
        local display=f and f:FindFirstChild(item.Template)
        return A.template(item.Template)~=nil and display~=nil and display:GetAttribute("WCE_NativeSnack")==true
            and A.productReady(item,display)
    end
    if item.HatKit==true then
        local w=RS:FindFirstChild("WCE") local assets=w and w:FindFirstChild("Assets")
        local wear=assets and assets:FindFirstChild("Wearables")
        local display=assets and assets:FindFirstChild("StandDisplays")
        local x=wear and wear:FindFirstChild(item.Template)
        local m=display and display:FindFirstChild(item.Template)
        local h=x and x:FindFirstChild("Handle")
        return x~=nil and m~=nil and x:IsA("Accessory") and m:IsA("Model") and x.Archivable and m.Archivable
            and h~=nil and h:IsA("BasePart") and (h:FindFirstChild("HatAttachment")~=nil or h:FindFirstChild("HairAttachment")~=nil)
            and m:FindFirstChildWhichIsA("BasePart",true)~=nil
            and x:GetAttribute("WCE_SourceAssetId")==4919187225 and m:GetAttribute("WCE_SourceAssetId")==4919187225
            and x:GetAttribute("WCE_AssetRevision")==REV and m:GetAttribute("WCE_AssetRevision")==REV
            and x:GetAttribute("WCE_KitKey")==item.Template and m:GetAttribute("WCE_KitKey")==item.Template
    end
    if item.WeaponKit==true or item.LaserKit==true or item.ToyKit==true then
        local id=item.ToyKit and TOY_PACK or item.LaserKit and LASER_PACK or 927060151
        local w=RS:FindFirstChild("WCE") local assets=w and w:FindFirstChild("Assets")
        local displays=assets and assets:FindFirstChild("StandDisplays")
        local x=A.template(item.Template)
        local m=displays and displays:FindFirstChild(item.Template)
        return x~=nil and x:GetAttribute("WCE_WeaponKind")==item.GearKind and x:GetAttribute("WCE_KitKey")==item.Template
            and m~=nil and m:IsA("Model") and m.Archivable and m:GetAttribute("WCE_KitKey")==item.Template
            and m:GetAttribute("WCE_SourceAssetId")==id and m:GetAttribute("WCE_AssetRevision")==REV
            and m:GetAttribute("WCE_WeaponKind")==item.GearKind and m:FindFirstChildWhichIsA("BasePart",true)~=nil
    end
    if byName[item.Template] then
        if not A.ready(item.Template) then return false end
        if byName[item.Template].MachineProduct then
            local w=RS:FindFirstChild("WCE") local assets=w and w:FindFirstChild("Assets")
            local products=assets and assets:FindFirstChild("MachineProducts")
            if not A.productReady(item,products and products:FindFirstChild(item.Template)) then return false end
        end
        if item.GearKind and byName[item.Template].Item then
            local w=RS:FindFirstChild("WCE") local assets=w and w:FindFirstChild("Assets")
            local f=assets and assets:FindFirstChild("StandDisplays")
            local m=f and f:FindFirstChild(byName[item.Template].Item)
            return m~=nil and m:IsA("Model") and m.Archivable and m:GetAttribute("WCE_SourceAssetId")==A.idFor(item) and m:GetAttribute("WCE_AssetRevision")==REV
        end
        -- Exact hats must have a real display as well as their wearable.
        if item.WearSlot=="Hat" then
            local w=RS:FindFirstChild("WCE") local assets=w and w:FindFirstChild("Assets")
            local f=assets and assets:FindFirstChild("StandDisplays")
            local def=byName[item.Template]
            local m=f and f:FindFirstChild(def.Item or item.Template)
            return m~=nil and m:IsA("Model") and m.Archivable and m:GetAttribute("WCE_SourceAssetId")==A.idFor(item)
                and m:GetAttribute("WCE_AssetRevision")==REV
        end
        return true
    end
    -- Existing developer-configured merchandise outside this manifest is unchanged,
    -- except hats require real wearables rather than earlier WCE-generated pieces.
    if item.WearSlot=="Hat" and not item.AvatarReplica then
        local w=RS:FindFirstChild("WCE") local assets=w and w:FindFirstChild("Assets")
        local f=assets and assets:FindFirstChild("Wearables")
        local x=f and item.Template and f:FindFirstChild(item.Template)
        return x~=nil and x:IsA("Accessory") and x:GetAttribute("WCE_FallbackArt")~=true
    end
    return true
end
local function cloneTree(source)
    -- Command bar may receive legacy unarchivable descendants; allow cloning in
    -- the temporary imported container, not on the user's original selection.
    if not source.Archivable then return nil end
    return source:Clone()
end
local function geometry(source)
    -- Flatten ALL geometry, even inside old Tool/HopperBin/Accessory wrappers.
    -- Cloning a wrapper then deleting its Tool previously lost the whole model.
    local m=Instance.new("Model")
    for _,o in ipairs(all(source)) do
        if o:IsA("BasePart") and o.Archivable then
            local visible=o.Transparency<1
            if not visible then
                for _,child in ipairs(o:GetChildren()) do
                    if (child:IsA("Decal") or child:IsA("Texture")) and child.Transparency<1 then visible=true break end
                end
            end
            if not visible then continue end
            local c=o:Clone()
            if c then
                for _,child in ipairs(c:GetDescendants()) do if child:IsA("BasePart") then child:Destroy() end end
                c.Parent=m
            end
        end
    end
    local n=A.sanitize(m,"Visual")
    if n<1 or n>128 or not visibleGeometry(m) then m:Destroy() return nil,"no visible art or >128 parts" end
    return m
end
local function fit(m,maxSize,scaleUp)
    local _,dim=m:GetBoundingBox()
    local longest=math.max(dim.X,dim.Y,dim.Z)
    if longest<.001 then return false end
    if maxSize and (longest>maxSize or scaleUp) then
        m:ScaleTo(m:GetScale()*math.clamp(maxSize/longest,.02,20))
    end
    local box=m:GetBoundingBox()
    m:PivotTo(CFrame.new()*box:ToObjectSpace(m:GetPivot()))
    m.WorldPivot=CFrame.new()
    return true
end
local function weldAssembly(container,handle)
    -- Preserve real handles/grip/mesh textures. Rebuild only physics connections.
    for _,o in ipairs(container:GetDescendants()) do if o:IsA("JointInstance") or o:IsA("WeldConstraint") then o:Destroy() end end
    for _,o in ipairs(container:GetDescendants()) do
        if o:IsA("BasePart") then
            o.Anchored=false o.CanCollide=false o.CanTouch=false o.CanQuery=false o.Massless=true
            if o~=handle then local w=Instance.new("WeldConstraint") w.Part0=handle w.Part1=o w.Parent=handle end
        end
    end
end
local function findHandle(model)
    local h=model:FindFirstChild("Handle",true)
    if h and h:IsA("BasePart") then return h end
    return model:FindFirstChildWhichIsA("BasePart",true)
end
local function rootTool(source,def)
    if def.Match then
        local function matches(o)
            local name=o.Name:lower()
            if name:find(def.Match,1,true) then return true end
            if def.Match=="grow" then return name:find("growth",1,true) or name:find("giant",1,true) or name:find("bigger",1,true) end
            if def.Match=="shrink" then return name:find("smaller",1,true) or name:find("tiny",1,true) end
            return false
        end
        local matched=first(source,function(o) return o:IsA("Tool") and matches(o) and o:FindFirstChildWhichIsA("BasePart",true) end)
        if not matched then
            matched=first(source,function(o) return (o:IsA("Model") or o:IsA("BasePart")) and matches(o)
                and (o:IsA("BasePart") or o:FindFirstChildWhichIsA("BasePart",true))
                and not o:FindFirstChildWhichIsA("Tool",true) and not (o.Name:lower():find("pack",1,true) or o.Name:lower():find(" and ",1,true)) end)
        end
        if not matched then return nil,"pack variant not found: "..def.Match end
        source=matched
    end
    local proper=first(source,function(o) return o:IsA("Tool") and o:FindFirstChild("Handle") and o.Handle:IsA("BasePart") end)
    local tool
    if proper then
        tool=cloneTree(proper)
        if not tool then return nil,"Tool is not cloneable" end
        A.sanitize(tool,"Tool")
    else
        -- Legacy physical model rather than Tool: keep all original pieces,
        -- normalize size, and configure a real Handle without designing a new item.
        local m,why=geometry(source)
        if not m then return nil,why end
        if not fit(m,def.Size,false) then m:Destroy() return nil,"invalid visual size" end
        tool=Instance.new("Tool")
        local handle=findHandle(m)
        handle.Name="Handle" handle.Parent=tool
        for _,o in ipairs(m:GetChildren()) do o.Parent=tool end
        m:Destroy()
    end
    local h=tool:FindFirstChild("Handle")
    if not h or not h:IsA("BasePart") then tool:Destroy() return nil,"no Tool Handle" end
    weldAssembly(tool,h)
    tool.RequiresHandle=true tool.CanBeDropped=false
    return tool
end
local function rootHat(source,legacy)
    -- Require an actual wearable, not a made-up attachment on an arbitrary mesh.
    local proper=first(source,function(o) return (o:IsA("Accessory") or o:IsA("Hat"))
        and o:FindFirstChild("Handle") and o.Handle:IsA("BasePart") end)
    if not proper then return nil,"source has no preconfigured Accessory/Hat" end
    local acc
    if proper:IsA("Accessory") then
        acc=cloneTree(proper)
        if not acc then return nil,"Accessory is not cloneable" end
    else
        acc=Instance.new("Accessory")
        for _,o in ipairs(proper:GetChildren()) do local c=o:Clone() if c then c.Parent=acc end end
        local h=acc:FindFirstChild("Handle")
        if h and not h:FindFirstChild("HatAttachment") then
            local a=Instance.new("Attachment") a.Name="HatAttachment" a.CFrame=proper.AttachmentPoint a.Parent=h
        end
    end
    A.sanitize(acc,"Hat")
    local h=acc:FindFirstChild("Handle")
    if not h then acc:Destroy() return nil,"accessory missing Handle" end
    if not h:FindFirstChildWhichIsA("Attachment") then
        -- Historical Accoutrement objects can become Accessory instances
        -- while retaining their original AttachmentPoint instead of an Attachment.
        local ok,point=pcall(function() return proper.AttachmentPoint end)
        if not legacy or not ok or typeof(point)~="CFrame" then acc:Destroy() return nil,"no original attachment on Accessory Handle" end
        local a=Instance.new("Attachment") a.Name="HatAttachment" a.CFrame=point a.Parent=h
    end
    weldAssembly(acc,h)
    return acc
end
local function rootRig(source)
    local m=first(source,function(o) return o:IsA("Model") and o:FindFirstChildOfClass("Humanoid")
        and o:FindFirstChild("Head") and o:FindFirstChildWhichIsA("Motor6D",true) end)
    if not m then
        -- Some old starter character models contain a standard rig but have no Humanoid.
        m=first(source,function(o) return o:IsA("Model") and o:FindFirstChild("Head")
            and (o:FindFirstChild("Torso") or o:FindFirstChild("LowerTorso"))
            and o:FindFirstChildWhichIsA("Motor6D",true) end)
    end
    if not m then return nil,"model has no connected humanoid/standard Motor6D rig. Real artwork cannot be made to walk by renaming it." end
    local c=cloneTree(m) if not c then return nil,"rig not cloneable" end
    local h=c:FindFirstChildOfClass("Humanoid")
    local torso=c:FindFirstChild("Torso") or c:FindFirstChild("LowerTorso")
    if not h and torso and torso:IsA("BasePart") then h=Instance.new("Humanoid") h.Parent=c end
    local r=c:FindFirstChild("HumanoidRootPart")
    -- Add an invisible physical root only to a structurally recognizable old rig.
    -- No replacement character bodies, heads, hats or armor.
    if not r and h and torso and torso:IsA("BasePart") and c:FindFirstChildWhichIsA("Motor6D",true) then
        r=Instance.new("Part") r.Name="HumanoidRootPart"
        r.Size=V(2,2,1) r.CFrame=torso.CFrame r.Transparency=1 r.CanCollide=false r.Parent=c
        local j=Instance.new("Motor6D") j.Name="RootJoint" j.Part0=r j.Part1=torso j.Parent=r
    end
    A.sanitize(c,"Rig")
    if not r or not r:IsA("BasePart") then c:Destroy() return nil,"no valid HumanoidRootPart" end
    c.PrimaryPart=r r.CanCollide=false
    local _,dim=c:GetBoundingBox()
    local want=dim.Y<2 and 4.8/math.max(.1,dim.Y) or 1
    local scale=math.min(want,10.7/math.max(.1,dim.Y),9.7/math.max(.1,dim.X),9.7/math.max(.1,dim.Z))
    if math.abs(scale-1)>.001 then c:ScaleTo(c:GetScale()*scale) end
    return c
end
local function rootOfficial(source)
    -- A static clerk can use actual older models, including multi-character kits.
    -- Try EACH recognizable body before rejecting a kit; prefer an outfit with
    -- classic clothing and a real Humanoid rather than its enclosing container.
    local candidates={}
    for _,o in ipairs(all(source)) do
        if o:IsA("Model") then
            local head=o:FindFirstChild("Head")
            local torso=o:FindFirstChild("Torso") or o:FindFirstChild("UpperTorso")
            if head and head:IsA("BasePart") and torso and torso:IsA("BasePart") then
                local score=(o:FindFirstChildOfClass("Shirt") and 4 or 0)+(o:FindFirstChildOfClass("Pants") and 4 or 0)
                    +(o:FindFirstChildOfClass("Humanoid") and 2 or 0)
                table.insert(candidates,{Model=o,Score=score})
            end
        end
    end
    table.sort(candidates,function(a,b) return a.Score>b.Score end)
    local last="no recognizable humanoid model inside the asset"
    for _,candidate in ipairs(candidates) do
        local c=cloneTree(candidate.Model)
        if c then
            local ok,valid,why=pcall(function()
                A.sanitize(c,"Rig")
                local h=c:FindFirstChildOfClass("Humanoid")
                if not h then h=Instance.new("Humanoid") h.Parent=c end
                h.RequiresNeck=false h.BreakJointsOnDeath=false
                for _,o in ipairs(c:GetDescendants()) do
                    if o:IsA("BasePart") then o.Anchored=true o.CanCollide=false o.CanTouch=false o.CanQuery=false end
                end
                return check({Kind="Official"},c,false)
            end)
            if ok and valid then return c end
            last=tostring(ok and why or valid)
            c:Destroy()
        else last="official model is not cloneable" end
    end
    -- Source may be a stylized static mesh, NOT a Roblox R6/R15 rig. A
    -- stationary clerk needs no Humanoid or Motor6Ds. Accept only a compact
    -- recognizable-size actual model from the exact source, never invent art.
    local models={}
    for _,o in ipairs(all(source)) do
        if o:IsA("Model") then table.insert(models,o) end
    end
    for _,o in ipairs(models) do
        local c=cloneTree(o)
        if c then
            A.sanitize(c,"Rig")
            c:SetAttribute("WCE_OfficialStatic",true)
            local ok,valid=pcall(check,{Kind="Official"},c,false)
            if ok and valid then
                for _,p in ipairs(c:GetDescendants()) do if p:IsA("BasePart") then p.Anchored=true p.CanCollide=false p.CanTouch=false p.CanQuery=false end end
                return c
            end
            c:Destroy()
        end
    end
    return nil,last
end
local function build(def,source)
    local target,why
    if def.Kind=="Rig" then target,why=rootRig(source)
    elseif def.Kind=="Official" then target,why=rootOfficial(source)
    elseif def.Kind=="Tool" then target,why=rootTool(source,def)
    elseif def.Kind=="Hat" then target,why=rootHat(source,true)
    else
        target,why=geometry(source)
        if target and not fit(target,def.Size,false) then target:Destroy() return nil,"invalid visual size" end
    end
    if not target then return nil,why end
    local ok,reason=check(def,target,false)
    if not ok then target:Destroy() return nil,reason end
    return target
end
local function tag(x,def,method)
    x:SetAttribute("WCE_FallbackArt",nil) x:SetAttribute("WCE_FallbackActor",nil)
    x:SetAttribute("WCE_SourceAssetId",def.Id) x:SetAttribute("WCE_AssetRevision",REV)
    x:SetAttribute("WCE_AssetOrigin",method)
end
function A.kitHat(source,key)
    if type(key)~="string" or not key:match("^kit_hat_%d+_%d+$") then return nil,"Invalid kit key" end
    local acc,why=rootHat(source,true)
    if not acc then return nil,why end
    local def={Id=4919187225,Kind="Hat",Name=key}
    local valid,problem=check(def,acc,false)
    local h=acc:FindFirstChild("Handle")
    -- Headwear only. Legacy hats are converted by rootHat from their original
    -- AttachmentPoint; face/body accessories are not relabelled as hats.
    local attachment=h and (h:FindFirstChild("HatAttachment") or h:FindFirstChild("HairAttachment"))
    if not valid or not attachment or not attachment:IsA("Attachment") or parts(acc)>16 then
        acc:Destroy() return nil,problem or "Not a supported head wearable (max 16 parts)"
    end
    pcall(function() acc.AccessoryType=Enum.AccessoryType.Hat end)
    local m,reason=geometry(acc)
    if not m then acc:Destroy() return nil,reason end
    -- Normalize display orientation to the original head attachment while
    -- retaining the exact wearable geometry and all relative transforms.
    for _,p in ipairs(m:GetChildren()) do
        if p:IsA("BasePart") then p.CFrame=attachment.CFrame:Inverse()*h.CFrame:ToObjectSpace(p.CFrame) end
    end
    if not fit(m,1.9,false) then acc:Destroy() m:Destroy() return nil,"Invalid display dimensions" end
    acc.Name=key m.Name=key
    for _,obj in ipairs({acc,m}) do
        tag(obj,def,"Creator Store 2007–2009 Hats kit")
        obj:SetAttribute("WCE_KitKey",key) obj:SetAttribute("WCE_HatKit",true)
    end
    return acc,m
end
-- Orient real geometry using all visible part bounds in a neutral frame.
-- FileMesh renders may extend beyond their physical BasePart bounds; expose
-- the actual measured dimensions and let the developer supply a grip override.
local function axesBySize(size)
    local axes={{V(1,0,0),size.X},{V(0,1,0),size.Y},{V(0,0,1),size.Z}}
    table.sort(axes,function(a,b) return a[2]>b[2] end)
    return axes[1][1],axes[3][1],axes[1][2]
end
function A.kitWeapon(source,key,kind)
    local laser=kind=="Laser"
    if type(key)~="string" or not key:match(laser and "^kit_laser_%d+_%d+$" or "^kit_weapon_%d+_%d+$")
        or not ({Sword=true,Polearm=true,Gun=true,Laser=true})[kind] then return nil,"invalid key or kind" end
    local tool
    local shot
    if kind=="Gun" or laser then
        for _,o in ipairs(source:GetDescendants()) do
            local name=o.Name:lower()
            if o:IsA("Sound") and (name:find("fire",1,true) or name:find("shot",1,true) or name:find("shoot",1,true)) and o.SoundId:match("^rbxassetid://%d+$") then
                shot=o.SoundId break
            end
        end
    end
    local inferred=false
    if source:IsA("Tool") and source:FindFirstChild("Handle") and source.Handle:IsA("BasePart") then
        tool=source:Clone()
        if not tool then return nil,"not cloneable" end
        A.sanitize(tool,"Tool")
    else
        local m,why=geometry(source)
        if not m then return nil,why end
        local box,size=m:GetBoundingBox()
        local long,thin,length=axesBySize(size)
        local grip=source:FindFirstChild("WCE_Grip",true)
        local authored=grip and grip:IsA("Attachment") and grip.WorldCFrame
        local existing=source:FindFirstChild("Handle",true)
        local handlePart=existing and existing:IsA("BasePart") and existing
        -- Keep a correctly positioned authored grip whenever supplied.
        -- Otherwise use an invisible physics handle (never replacement art).
        -- Non-Tool models have no trustworthy grip orientation; flag review.
        local handleCF
        if authored then handleCF=authored
        elseif handlePart then handleCF=handlePart.CFrame
        else
            local basis=CFrame.fromMatrix(box.Position-box:VectorToWorldSpace(long)*length*.30,
                box:VectorToWorldSpace(thin),box:VectorToWorldSpace(long))
            handleCF=basis inferred=true
        end
        tool=Instance.new("Tool")
        local h=Instance.new("Part") h.Name="Handle" h.Size=V(.3,.3,.3)
        h.Transparency=1 h.CFrame=handleCF h.Parent=tool
        for _,p in ipairs(m:GetChildren()) do
            if p.Name=="Handle" then p.Name="OriginalHandleArt" end
            p.Parent=tool
        end
        m:Destroy()
        tool.Grip=CFrame.new()
        if not authored then inferred=true end
    end
    local h=tool:FindFirstChild("Handle")
    local n=parts(tool)
    if not h or not h:IsA("BasePart") or n>32 or n<1 or not visibleGeometry(tool) then
        tool:Destroy() return nil,"missing handle/visible geometry or >32 parts"
    end
    weldAssembly(tool,h) tool.RequiresHandle=true tool.CanBeDropped=false
    local m,why=geometry(tool)
    if not m then tool:Destroy() return nil,why end
    -- Orient display independent of the Tool grip. Longest axis becomes table
    -- X, smallest becomes table Y; preserve every original mesh and transform.
    for _,p in ipairs(m:GetChildren()) do p.CFrame=h.CFrame:ToObjectSpace(p.CFrame) end
    m.WorldPivot=CFrame.new()
    local box,size=m:GetBoundingBox()
    local long,thin=axesBySize(size)
    local basis=box*CFrame.fromMatrix(V(0,0,0),long,thin)
    for _,p in ipairs(m:GetChildren()) do p.CFrame=basis:ToObjectSpace(p.CFrame) end
    m.WorldPivot=CFrame.new()
    local final,size2=m:GetBoundingBox()
    if math.max(size2.X,size2.Y,size2.Z)>24 or math.max(size2.X,size2.Y,size2.Z)<.05 then
        tool:Destroy() m:Destroy() return nil,"unreasonable weapon dimensions (review in Studio)"
    end
    m:PivotTo(CFrame.new()*final:ToObjectSpace(m:GetPivot()))
    m.WorldPivot=CFrame.new()
    local def={Id=laser and LASER_PACK or 927060151,Kind="Tool",Name=key}
    for _,o in ipairs({tool,m}) do
        o.Name=key tag(o,def,laser and "Creator Store Laser Weapons pack" or "Creator Store Medieval Chinese Weapon Set")
        o:SetAttribute("WCE_KitKey",key) o:SetAttribute("WCE_WeaponKind",kind)
    end
    tool:SetAttribute("WCE_GripReview",inferred)
    if shot then tool:SetAttribute("WCE_ShotSoundId",shot) end
    m:SetAttribute("WCE_DisplayX",size2.X) m:SetAttribute("WCE_DisplayY",size2.Y) m:SetAttribute("WCE_DisplayZ",size2.Z)
    for _,o in ipairs(m:GetDescendants()) do
        if o:IsA("SpecialMesh") and o.MeshType==Enum.MeshType.FileMesh then
            m:SetAttribute("WCE_BoundsReview",true) break
        end
    end
    return tool,m
end
-- Individual imported artifacts only; no kit wrapper or generated toy art.
function A.kitToy(source,key)
    local def={Name=key,Id=TOY_PACK,Kind="Tool"}
    local tool,why=build(def,source)
    if not tool then return nil,why end
    local display,reason=geometry(tool)
    if not display or not fit(display,nil,false) then
        tool:Destroy() if display then display:Destroy() end
        return nil,reason or "invalid toy display"
    end
    for _,o in ipairs({tool,display}) do
        o.Name=key tag(o,def,"Creator Store toy kit")
        o:SetAttribute("WCE_KitKey",key) o:SetAttribute("WCE_WeaponKind","Toy")
    end
    return tool,display
end
local function archive(old,key)
    if not old then return end
    local backup=folder(SS,"WCE_Asset_Backups_v1_0_7_1")
    local name=key local i=1
    while backup:FindFirstChild(name) do i+=1 name=key.."_"..i end
    -- Never discard original art. Disable executable Scripts in the archived copy.
    for _,obj in ipairs(old:GetDescendants()) do
        if obj:IsA("BaseScript") then obj.Disabled=true end
    end
    old.Name=name old.Parent=backup
end
local function displayTo(def,target,dest,key,archiveExisting,size)
    if not dest then return true end
    local existing=dest:FindFirstChild(key)
    if existing and existing:GetAttribute("WCE_SourceAssetId")==def.Id
        and existing:GetAttribute("WCE_AssetRevision")==REV and visibleGeometry(existing) then return true end
    local m,why=geometry(target)
    if not m then return false,why end
    -- A designated tabletop sample uses the exact mesh/texture. Normalizing
    -- the pivot and scale is not an artistic replacement.
    if not fit(m,size,false) then m:Destroy() return false,"display size invalid" end
    m.Name=key tag(m,def,"Derived from "..def.Name)
    if existing then
        if archiveExisting then archive(existing,"Display_"..key)
        else existing:Destroy() end -- play-session clone only; authored place remains intact
    end
    m.Parent=dest
    return true
end
local function display(def,target,f,archiveExisting)
    def=actualDefinition(def,target)
    local dest=def.Item and f.StandDisplays or def.Name=="Extinguisher" and f.EventProps
    local ok,why=displayTo(def,target,dest,def.Item or def.Name,archiveExisting,def.Name=="Extinguisher" and 1.8 or nil)
    if def.MachineProduct then
        local productOk,productWhy=displayTo(def,target,f.MachineProducts,def.Name,archiveExisting,1.1)
        if not productOk then return false,productWhy end
    end
    return ok,why
end
local function commit(def,target,f,method)
    local dest=parentFor(def,f)
    local old=dest:FindFirstChild(def.Name)
    -- Only replace once real, validated new art exists.
    tag(target,def,method) target.Name=def.Name
    if old then archive(old,def.Name) end
    target.Parent=dest
    verified[def.Name]=target
    local ok,why=display(def,target,f,true)
    if not ok then warn("[WCE Exact Assets] "..def.Name.." installed, display derivation failed: "..tostring(why)) end
    local n,shown,meshes,decals=parts(target)
    print(string.format("[WCE Exact Assets] INSTALLED %s ID=%s via %s | %d parts (%d visible), %d mesh objects, %d decals/textures | %s",
        def.Name,tostring(def.Id),method,n,shown,meshes,decals,target:GetFullName()))
    return true,ok==true
end
local function editOnly()
    assert(Run:IsStudio() and not Run:IsRunning(),"Stop Play. Run in the Roblox Studio EDIT MODE Command Bar.")
end
local function loadMethods(id,edit)
    local methods={
        {name="GetObjects",fn=function()
            local objects=game:GetObjects("rbxassetid://"..tostring(id))
            if type(objects)~="table" or #objects==0 then error("no objects returned") end
            local wrapper=Instance.new("Model")
            for _,o in ipairs(objects) do if typeof(o)=="Instance" then o.Parent=wrapper end end
            return wrapper
        end},
        {name="AssetService.LoadAssetAsync",fn=function() return game:GetService("AssetService"):LoadAssetAsync(id) end},
        {name="InsertService.LoadAsset",fn=function() return game:GetService("InsertService"):LoadAsset(id) end},
    }
    -- GetObjects is Studio Command Bar-only; never call it from a live script.
    if not edit then table.remove(methods,1) end
    return methods
end
local function reuseLocal(def,f)
    local reuse=({StaffVisor="StockVisor",TerribleHat="StockRedCap"})[def.Name]
    local existing=reuse and A.template(reuse)
    if existing and allowedId(def,existing:GetAttribute("WCE_SourceAssetId")) then
        local actual=copyDefinition(def) actual.Id=existing:GetAttribute("WCE_SourceAssetId")
        local target=existing:Clone()
        if target then
            local result,ready=commit(actual,target,f,"Previously imported Creator Store accessory")
            return result and ready
        end
    end
    return false
end
local function installOne(key,force,edit)

    local def=byName[key] or byId[key] assert(def,"Unknown manifest asset: "..tostring(key))
    local f=A.folders()
    local current=parentFor(def,f):FindFirstChild(def.Name)
    if not force and check(def,current,true) then
        local ready,why=display(def,current,f,true)
        if not ready then
            warn("[WCE Exact Assets] "..def.Name.." template exists, but display unavailable: "..tostring(why))
            return false
        end
        print("[WCE Exact Assets] ALREADY READY "..def.Name.." ID="..tostring(current:GetAttribute("WCE_SourceAssetId")))
        return true
    end
    local failures={}
    local original=def
    local ids=sourceIds(def)
    if type(key)=="number" and allowedId(def,key) then ids={key} end
    for _,id in ipairs(ids) do
        def=copyDefinition(original) def.Id=id
        if id~=original.Id and not original.MatchAlternates then def.Match=nil end
    for _,method in ipairs(loadMethods(def.Id,edit)) do
        local loaded,source=pcall(method.fn)
        if loaded and typeof(source)=="Instance" then
            -- Imported container NEVER parents to Workspace. The converted clone
            -- is checked before anything enters the experience's template folders.
            local ok,target,why=pcall(build,def,source)
            if (not ok or not target) and def.Kind=="Rig" and def.Required then
                local reviewOK,reviewErr=pcall(function()
                    local review=folder(SS,"WCE_ExactAssetReview")
                    local key=def.Name.."_"..tostring(def.Id)
                    if not review:FindFirstChild(key) then
                        local art=source:Clone()
                        if art then
                            local n=A.sanitize(art,"Rig")
                            if n>0 and n<=180 and visibleGeometry(art) then
                                art.Name=key art:SetAttribute("WCE_ReviewSourceId",def.Id)
                                art.Parent=review
                                warn("[WCE Exact Assets] "..def.Name.." original art retained in inactive WCE_ExactAssetReview; needs rig validation. NOT ready.")
                            else art:Destroy() end
                        end
                    end
                end)
                if not reviewOK then warn("[WCE Exact Assets] Review copy skipped: "..tostring(reviewErr)) end
            end
            source:Destroy()
            if ok and target then
                local committed,result,displayReady=pcall(commit,def,target,f,method.name)
                if committed and result then return displayReady==true end
                if target.Parent==nil then target:Destroy() end
                table.insert(failures,tostring(id).." "..method.name.." install: "..tostring(result))
            else table.insert(failures,tostring(id).." "..method.name.." asset validation: "..tostring(ok and why or target)) end
        else table.insert(failures,tostring(id).." "..method.name.." download: "..tostring(source)) end
    end
    end
    def=original
    -- Marketplace hats may be blocked by model insertion but still load as
    -- their genuine avatar accessory. This is a Roblox asset extraction, not
    -- a hand-designed fallback hat or character.
    if def.Kind=="Hat" then
      for _,id in ipairs(ids) do
        def=copyDefinition(original) def.Id=id
        local desc=Instance.new("HumanoidDescription") desc.HatAccessory=tostring(def.Id)
        local made,rig=pcall(function()
            return game:GetService("Players"):CreateHumanoidModelFromDescriptionAsync(desc,Enum.HumanoidRigType.R6)
        end)
        desc:Destroy()
        if made and rig then
            local converted,target,why=pcall(build,def,rig) rig:Destroy()
            if converted and target then
                local installed,result,displayReady=pcall(commit,def,target,f,"Roblox avatar accessory pipeline, exact hat")
                if installed and result then return displayReady==true end
                if not target.Parent then target:Destroy() end
                table.insert(failures,"Avatar accessory install: "..tostring(result))
            else table.insert(failures,"Avatar accessory validation: "..tostring(converted and why or target)) end
        else table.insert(failures,"Avatar accessory load: "..tostring(rig)) end
    end
      end
    def=original
    if reuseLocal(def,f) then return true end
    warn("[WCE Exact Assets] MISSING "..def.Name.." ID="..tostring(def.Id).." — preferred and approved alternatives failed. "..table.concat(failures," | "))
    return false
end
function A.importOne(key,force)
    editOnly()
    return installOne(key,force,true)
end
-- Existing valid Creator Store art is safe to reuse without network access;
-- no script startup depends on an external asset request.
function A.repairCached()
    local f=A.folders()
    for _,key in ipairs({"StaffVisor","TerribleHat"}) do
        if not A.template(key) then
            local ok,err=pcall(reuseLocal,byName[key],f)
            if not ok then warn("[WCE Exact Assets] Cached accessory repair: "..tostring(err)) end
        end
    end
end
function A.repairAll()
    editOnly()
    -- Try original first for absent models. For locally repaired hats, retry
    -- the exact original only on explicit force/importOne request.
    A.repairCached()
    local ready,total=0,0
    for _,d in ipairs(A.Manifest) do
        if not d.OptionalService then
            total+=1
            local ok,result=pcall(installOne,d.Name,false,true)
            if ok and result then ready+=1
            elseif not ok then warn("[WCE Exact Assets] "..d.Name.." repair error: "..tostring(result)) end
        end
    end
    if not A.officialTemplate() then A.importOfficials() end
    print("[WCE Asset Repair] Edit-mode import: "..ready.."/"..total.." preferred or approved stock assets.")
    return ready,total
end
-- Studio-only, best effort safety net. These templates last only until Stop;
-- the edit installer persists them and is the supported published workflow.
-- Do not let network access, a rejected import or an invalid model block Main.
function A.repairStudio(ctx,onReady)
    if not Run:IsStudio() or not Run:IsRunning() then return end
    local missing={}
    for _,d in ipairs(A.Manifest) do
        if not d.OptionalService and not A.template(d.Name) then table.insert(missing,d.Name) end
    end
    if #missing==0 then return end
    print("[WCE Asset Repair] Studio background recovery of "..#missing.." absent templates. Edit setup saves them permanently.")
    task.spawn(function()
        for _,key in ipairs(missing) do
            if ctx.profiles.closing then break end
            local ok,ready=pcall(installOne,key,false,false)
            if ok and ready then
                local good,err=pcall(onReady,key)
                if not good then warn("[WCE Asset Repair] Refresh "..key..": "..tostring(err)) end
            elseif not ok then warn("[WCE Asset Repair] "..key..": "..tostring(ready)) end
            task.wait(.2)
        end
        if not ctx.profiles.closing then A.status() A.catalogStatus(ctx.config) end
    end)
end
function A.importOfficials()
    editOnly()
    for _,name in ipairs({"SuitOfficials","SuitOfficialsAlternate","ShopOfficialFallback"}) do
        local ok,result=pcall(A.importOne,name,false)
        if ok and result then
            local template=A.template(name)
            if template then
                print("[WCE Officials] Using "..name.." | source ID "..tostring(template:GetAttribute("WCE_SourceAssetId")))
                return true,name
            end
        else warn("[WCE Officials] "..name.." unavailable: "..tostring(result)) end
    end
    warn("[WCE Officials] No validated clerk asset. Service desk signs/prompts remain usable; use manual Toolbox selection.")
    return false
end
function A.importAll(requiredOnly)
    editOnly()
    local good,total=0,0
    for _,def in ipairs(A.Manifest) do
        if not requiredOnly or def.Required then
            total+=1
            local ok,ready=pcall(A.importOne,def.Name,false)
            if ok and ready then good+=1
            elseif not ok then warn("[WCE Exact Assets] "..def.Name.." error: "..tostring(ready)) end
            if def.Name=="ClassicSword" then
                print(string.format("[WCE Exact Assets] Original five: %d/5 confirmed. Inspect per-asset messages above.",good))
            end
        end
    end
    print(string.format("[WCE Exact Assets] %d/%d requested imports confirmed. Missing items remain unavailable. Use status() or Toolbox + adoptSelected().",good,total))
    A.status()
    return good,total
end
function A.adoptSelected(key)
    editOnly()
    local def=byName[key] or byId[key] assert(def,"Unknown manifest asset")
    local selected=game:GetService("Selection"):Get()
    assert(#selected==1,"Select exactly ONE original asset root inserted from the supplied Creator Store page in Explorer.")
    local source=selected[1]
    local existing=parentFor(def,A.folders()):FindFirstChild(def.Name)
    assert(source~=existing,"Select a newly inserted original asset from Toolbox, not an existing WCE template.")
    assert(source:GetAttribute("WCE_FallbackArt")~=true and source:GetAttribute("WCE_FallbackActor")~=true,"Cannot adopt generated art")
    local ok,customId=pcall(function() return source.SourceAssetId end)
    -- Roblox may not expose SourceAssetId or use it on the outer wrapper.
    -- A positive, readable conflicting ID must not be falsely certified.
    if ok and type(customId)=="number" and customId>0 and allowedId(def,customId) then
        local d=copyDefinition(def) d.Id=customId if customId~=def.Id and not def.MatchAlternates then d.Match=nil end def=d
    elseif type(key)=="number" and key==def.AlternateId then
        def=copyDefinition(def) def.Id=key
        if ok and type(customId)=="number" and customId>0 and customId~=key then error("Selection source does not match alternate fish ID.") end
    elseif ok and type(customId)=="number" and customId>0 and customId~=def.Id then
        error("Selection reports source "..tostring(customId)..", expected "..tostring(def.Id)..". Select the correct original root.")
    end
    local t,why=build(def,source)
    assert(t,"Selected model rejected: "..tostring(why))
    -- Manual origin is explicit; exact Store ID is asserted by the selecting developer.
    local result,displayReady=commit(def,t,A.folders(),"Manual Toolbox selection (developer confirmed)")
    if result and displayReady then archive(source,"RawToolbox_"..def.Name) end
    return result and displayReady
end
-- "Original requested 5/5" refers only to the original v1.0 assets.
-- Report the five v1.1.11 additions separately; Magic requires both the
-- equip template and the matching exact tabletop display.
A.MagicKeys={"MeteorStaff","WoodlandStaff","IceStaff","WindStaff"}
function A.magicStatus()
    local count=0
    local missing={}
    for _,key in ipairs(A.MagicKeys) do
        if A.itemReady({Template=key,GearKind="Magic"}) then count+=1
        else
            local reason=A.template(key) and "stand display missing or invalid" or "equipment template missing or invalid"
            table.insert(missing,key.." ("..reason..")")
        end
    end
    return count,A.ready("StaffVisor"),missing
end
function A.status()
    local good,required=0,0
    local count,total=0,0
    for _,def in ipairs(A.Manifest) do
        local x=A.template(def.Name)
        if not def.OptionalService then total+=1 end
        if x then
            if not def.OptionalService then count+=1 end
            if def.Required then good+=1 end
            print("[WCE Exact Assets] READY "..def.Name.." ID="..tostring(x:GetAttribute("WCE_SourceAssetId")).." | "..tostring(x:GetAttribute("WCE_AssetOrigin")))
        elseif not def.OptionalService then
            local p=getFolder(def) local existing=p and p:FindFirstChild(def.Name)
            local _,why=check(def,existing,true)
            warn("[WCE Exact Assets] MISSING "..def.Name.." ID="..tostring(def.Id).." | "..tostring(why))
        end
        if def.Required then required+=1 end
    end
    local official,key=A.officialTemplate()
    if official then print("[WCE Officials] Selected "..key.." ID="..tostring(official:GetAttribute("WCE_SourceAssetId"))) end
    print(string.format("[WCE Exact Assets] Original requested assets ready: %d/%d",good,required))
    print("[WCE Asset Repair] Named templates ready: "..count.."/"..total)
    local magic,visor,missing=A.magicStatus()
    print("[WCE Magic] Purchasable staffs (including approved alternatives): "..magic.."/4; staff visor: "..(visor and "READY" or "MISSING"))
    if magic<4 or not visor then
        warn("[WCE Magic] "..table.concat(missing,", ")..(not visor and "; missing StaffVisor" or "")..
            ". Stop Play, run WorldSetup.update1117() in Studio Edit mode, then save the place. Read import failure details if still unavailable.")
    end
    return good,required
end
-- For the old kit importer only, the inferred handle can run along the
-- long axis of a non-Tool mesh. Preserve authored grips. If the handle is
-- clearly near an end, align that long axis to the stock gun pose's forward
-- direction. This is a static Tool grip, not a custom animation.
function A.mingGrip(tool)
    if tool:GetAttribute("WCE_GripReview")~=true then return false end
    if typeof(tool:GetAttribute("WCE_GunGripR6"))=="CFrame" and typeof(tool:GetAttribute("WCE_GunGripR15"))=="CFrame" then return true end
    local h=tool:FindFirstChild("Handle")
    if not h then return false end
    local lo={math.huge,math.huge,math.huge}
    local hi={-math.huge,-math.huge,-math.huge}
    for _,p in ipairs(tool:GetDescendants()) do
        if p:IsA("BasePart") and p.Transparency<1 then
            for _,x in ipairs({-.5,.5}) do for _,y in ipairs({-.5,.5}) do for _,z in ipairs({-.5,.5}) do
                local q=h.CFrame:PointToObjectSpace(p.CFrame:PointToWorldSpace(V(p.Size.X*x,p.Size.Y*y,p.Size.Z*z)))
                for k,v in ipairs({q.X,q.Y,q.Z}) do lo[k]=math.min(lo[k],v) hi[k]=math.max(hi[k],v) end
            end end end
        end
    end
    local axes={V(1,0,0),V(0,1,0),V(0,0,1)}
    local index=1
    for k=2,3 do if hi[k]-lo[k]>hi[index]-lo[index] then index=k end end
    local span=hi[index]-lo[index]
    -- Do not attempt to orient a symmetric/centered or non-finite model.
    if span<=.1 or span==math.huge or math.abs(hi[index]+lo[index])<span*.12 then return false end
    local forward=axes[index]*(hi[index]+lo[index]>0 and 1 or -1)
    local up=tool.Grip.UpVector
    if math.abs(up:Dot(forward))>.92 then up=tool.Grip.LookVector end
    if math.abs(up:Dot(forward))>.92 then return false end
    local back=-forward
    local right=up:Cross(back).Unit
    up=back:Cross(right).Unit
    local grip=CFrame.fromMatrix(tool.Grip.Position,right,up,back)
    for _,rig in ipairs({"R6","R15"}) do
        if typeof(tool:GetAttribute("WCE_GunGrip"..rig))~="CFrame" then tool:SetAttribute("WCE_GunGrip"..rig,grip) end
    end
    print("[WCE Weapons] Ming_qiang inferred static gun grip corrected; verify barrel direction in Studio.")
    return true
end
-- Distinguish a template import from a purchasable/visible category.
function A.catalogStatus(config)
    local groups={}
    for id,item in pairs(config.Items) do
        if A.idFor(item) then
            local group=item.Category or "Other"
            local row=groups[group] or {Ready=0,Total=0} groups[group]=row
            row.Total+=1
            if A.itemReady(item) then row.Ready+=1
            else warn("[WCE Catalog] UNAVAILABLE "..id.." | "..tostring(item.Name)) end
        end
    end
    local keys={} for k in pairs(groups) do table.insert(keys,k) end table.sort(keys)
    for _,k in ipairs(keys) do local r=groups[k] print("[WCE Catalog] "..k.." "..r.Ready.."/"..r.Total.." fully integrated") end
    return groups
end
-- Existing exact kit geometry and account IDs stay intact.
function A.repairMingQiang()
    local key="kit_weapon_375294153_1670477343"
    local f=A.folders()
    local tool=f.Tools:FindFirstChild(key)
    local display=f.StandDisplays:FindFirstChild(key)
    local function valid(o,class)
        return o and o:IsA(class) and o.Archivable and o:GetAttribute("WCE_SourceAssetId")==927060151
            and o:GetAttribute("WCE_KitKey")==key and o:GetAttribute("WCE_AssetRevision")==REV
    end
    if valid(tool,"Tool") and valid(display,"Model") and tool:FindFirstChild("Handle") and display:FindFirstChildWhichIsA("BasePart",true) then
        tool:SetAttribute("WCE_WeaponKind","Gun")
        display:SetAttribute("WCE_WeaponKind","Gun")
        local ok,err=pcall(function()
            A.mingGrip(tool)
            -- Roll around the barrel's local forward axis, not the gun's
            -- arbitrary imported mesh axes. The reported old pose is inverted.
            if tool:GetAttribute("WCE_GunGripRevision")~=2 then
                for _,rig in ipairs({"R6","R15"}) do
                    if tool:GetAttribute("WCE_GunGripManual"..rig)~=true then
                        local grip=tool:GetAttribute("WCE_GunGrip"..rig)
                        if typeof(grip)~="CFrame" then grip=tool.Grip end
                        tool:SetAttribute("WCE_GunGrip"..rig,grip*CFrame.Angles(0,0,math.pi))
                    end
                end
                tool:SetAttribute("WCE_GunGripRevision",2)
            end
        end)
        if not ok then warn("[WCE Weapons] Grip review: "..tostring(err)) end
        print("[WCE Weapons] Ming_qiang classified as Gun; original stock ID preserved.")
        return true
    end
    return false
end
function A.prepare(ctx)
    local f=A.folders()
    A.repairMingQiang()
    A.repairCached()
    for _,def in ipairs(A.Manifest) do
        local x=A.template(def.Name)
        if not x then
            -- Runtime selection never uses an older template by name. Detach stale
            -- art from the live template tree; it remains saved in the edit place.
            local previous=parentFor(def,f):FindFirstChild(def.Name)
            if previous then archive(previous,"Unavailable_"..def.Name) end
            local dest=def.Item and f.StandDisplays or def.Name=="Extinguisher" and f.EventProps
            local old=dest and dest:FindFirstChild(def.Item or def.Name)
            if old then archive(old,"UnavailableDisplay_"..old.Name) end
            if def.MachineProduct then
                local oldProduct=f.MachineProducts:FindFirstChild(def.Name)
                if oldProduct then archive(oldProduct,"UnavailableProduct_"..oldProduct.Name) end
            end
        else
            local ok,result,why=pcall(display,def,x,f,false)
            if not ok or not result then warn("[WCE Exact Assets] Display unavailable for "..def.Name..": "..tostring(ok and why or result)) end
        end
    end
    A.status()
    return f
end
function A.tool(name)
    local def=byName[name]
    if type(name)=="string" and name:match("^WCE_NativeSnack_%w[%w_]*$") then def={Kind="Tool"} end
    if not def and type(name)=="string" and name:match("^kit_weapon_%d+_%d+$") then def={Name=name,Id=927060151,Kind="Tool"} end
    if not def and type(name)=="string" and name:match("^kit_laser_%d+_%d+$") then def={Name=name,Id=LASER_PACK,Kind="Tool"} end
    if not def and type(name)=="string" and name:match("^kit_toy_%d+_%d+$") then def={Name=name,Id=TOY_PACK,Kind="Tool"} end
    if not def or def.Kind~="Tool" then return nil end
    local src=A.template(name)
    if not src then return nil end
    local tool=src:Clone()
    if not tool then return nil end
    local n=A.sanitize(tool,"Tool")
    local h=tool:FindFirstChild("Handle")
    if n<1 or n>64 or not h or not h:IsA("BasePart") then tool:Destroy() return nil end
    weldAssembly(tool,h)
    tool.CanBeDropped=false tool.RequiresHandle=true tool.ManualActivationOnly=false tool.Enabled=true
    return tool
end
return A