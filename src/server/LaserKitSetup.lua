-- v1.1.8: exact free Creator Store laser pack; sanitized tools + actual-size displays.
-- No asset download in Play, no third-party behavior, no generated mesh art.
local RS=game:GetService("ReplicatedStorage")
local K={Id=119516335440824}
local function edit()
    local r=game:GetService("RunService")
    assert(r:IsStudio() and not r:IsRunning(),"Run laser import in Studio Edit mode.")
end
local function hash(s,seed,factor)
    local h=seed for i=1,#s do h=(h*factor+s:byte(i))%2147483647 end return tostring(h)
end
local function prop(o,p)
    local ok,v=pcall(function() return o[p] end) return ok and tostring(v) or ""
end
local function signature(o)
    local parts={}
    local nodes={o} for _,x in ipairs(o:GetDescendants()) do nodes[#nodes+1]=x end
    for _,x in ipairs(nodes) do
        if x:IsA("BasePart") or x:IsA("DataModelMesh") or x:IsA("SurfaceAppearance") or x:IsA("Decal") or x:IsA("Texture") then
            parts[#parts+1]=table.concat({x.ClassName,x.Name,prop(x,"Size"),prop(x,"MeshId"),prop(x,"TextureID"),
                prop(x,"TextureId"),prop(x,"Color"),prop(x,"Scale"),prop(x,"Texture"),prop(x,"ColorMap")},"|")
        end
    end
    table.sort(parts) return o.Name.."|"..table.concat(parts,";")
end
local function named(o)
    if o:GetAttribute("WCE_WeaponKind")=="Laser" then return true end
    if o:IsA("Tool") then return true end
    local name=o.Name:lower()
    if name:find("pack",1,true) or name:find("weapons",1,true) or name:find("collection",1,true) then return false end
    for _,word in ipairs({"laser","blaster","rifle","pistol","gun","cannon","carbine","raygun","shotgun","smg","railgun","phaser"}) do
        if name:find(word,1,true) then return true end
    end
    return false
end
function K.candidates(roots,manual)
    local result={}
    local function scan(o,chosen)
        local isGroup=o:IsA("Model") or o:IsA("BasePart") or o:IsA("Tool")
        if not isGroup and not o:IsA("Folder") then return end
        local children=o:GetChildren()
        local nested,models=0,0
        for _,c in ipairs(children) do
            if c:IsA("Model") or c:IsA("Tool") then
                if named(c) then nested+=1 end
                if c:FindFirstChildWhichIsA("BasePart",true) then models+=1 end
            end
        end
        local name=o.Name:lower()
        local wrapper=name:find("pack",1,true) or name:find("weapons",1,true) or name:find("collection",1,true)
        local explicit=o:GetAttribute("WCE_WeaponKind")=="Laser"
        -- A multi-gun wrapper is never turned into one giant Tool. Selecting
        -- an individual unrecognized model is an explicit manual override.
        if isGroup and (explicit or o:IsA("Tool") or ((named(o) or chosen and not wrapper and models<2) and nested<1 and not o:FindFirstChildWhichIsA("Tool",true)
            and (o:IsA("BasePart") or o:FindFirstChildWhichIsA("BasePart",true)))) then
            result[#result+1]=o return
        end
        for _,c in ipairs(children) do scan(c,false) end
    end
    for _,r in ipairs(roots) do scan(r,manual and #roots>1) end
    table.sort(result,function(a,b) return a.Name<b.Name end)
    return result
end
local function valid(o,key,cls)
    return o and o:IsA(cls) and o:GetAttribute("WCE_SourceAssetId")==K.Id
        and o:GetAttribute("WCE_WeaponKind")=="Laser" and o:GetAttribute("WCE_AssetRevision")==2
        and o:GetAttribute("WCE_KitKey")==key
end
function K.collect(roots,art,manual)
    edit()
    local shared=RS:WaitForChild("WCE")
    local catalog=shared:FindFirstChild("LaserPackCatalog")
    if not catalog then catalog=Instance.new("Folder") catalog.Name="LaserPackCatalog" catalog.Parent=shared end
    assert(catalog:IsA("Folder"),"LaserPackCatalog must be a Folder")
    local f=art.folders()
    local ready,new,seen=0,0,{}
    local count=#catalog:GetChildren()
    for _,source in ipairs(K.candidates(roots,manual)) do
        local sig=signature(source)
        local key="kit_laser_"..hash(sig,0,131).."_"..hash(sig,97,137)
        if not seen[key] then
            seen[key]=true
            local entry=catalog:FindFirstChild(key)
            local tool,display=f.Tools:FindFirstChild(key),f.StandDisplays:FindFirstChild(key)
            local toolOK=valid(tool,key,"Tool") and tool:FindFirstChild("Handle")
            local displayOK=valid(display,key,"Model")
            if (tool and not toolOK) or (display and not displayOK) or (entry and not entry:IsA("StringValue")) then
                warn("[WCE Laser Pack] Conflicting pair: "..key.." ("..source.Name..")")
            elseif count<24 or entry then
                if not toolOK or not displayOK then
                    local ok,a,b=pcall(art.kitWeapon,source,key,"Laser")
                    if ok and a and b then
                        if toolOK then a:Destroy() else a.Parent=f.Tools tool=a end
                        if displayOK then b:Destroy() else b.Parent=f.StandDisplays display=b end
                        new+=1
                    else
                        warn("[WCE Laser Pack] Rejected "..source.Name..": "..tostring(ok and b or a))
                        tool=nil display=nil
                    end
                end
                if valid(tool,key,"Tool") and valid(display,key,"Model") then
                    local name=source.Name:gsub("[%c]"," "):sub(1,120)
                    if name=="" then name="Laser weapon" end
                    if not entry then
                        entry=Instance.new("StringValue") entry.Name=key entry.Value=name
                        entry:SetAttribute("WCE_SourceAssetId",K.Id)
                        local size=math.max(display:GetAttribute("WCE_DisplayX") or 0,display:GetAttribute("WCE_DisplayZ") or 0)
                        entry:SetAttribute("WholesaleBase",math.clamp(math.floor(100+size*4),105,150))
                        entry.Parent=catalog count+=1
                    end
                    ready+=1
                    print("[WCE Laser Pack] READY "..name.." | "..key.." | grip review "..tostring(tool:GetAttribute("WCE_GripReview")))
                end
            else warn("[WCE Laser Pack] 24-SKU cap reached.") end
        end
    end
    print("[WCE Laser Pack] "..ready.." verified weapon pairs, "..new.." new; catalog entries "..count)
    if ready==0 then warn("No weapon pairs imported. Select individual laser models and set WCE_WeaponKind = Laser if needed.") end
    return ready
end
function K.import(art)
    edit()
    for _,load in ipairs({
        function() return game:GetObjects("rbxassetid://"..K.Id) end,
        function() return {game:GetService("AssetService"):LoadAssetAsync(K.Id)} end,
        function() return {game:GetService("InsertService"):LoadAsset(K.Id)} end,
    }) do
        local ok,roots=pcall(load)
        if ok and type(roots)=="table" and #roots>0 then
            local good,n=pcall(K.collect,roots,art,false)
            for _,r in ipairs(roots) do r:Destroy() end
            if good and n>0 then return n end
            warn("[WCE Laser Pack] Import incomplete: "..tostring(n))
        else warn("[WCE Laser Pack] Asset load unavailable: "..tostring(roots)) end
    end
    warn("[WCE Laser Pack] Insert exact asset 119516335440824 through Toolbox, select the pack or actual guns and run WorldSetup.useSelectedLasers().")
    return 0
end
function K.importSelected(art)
    edit()
    local selected=game:GetService("Selection"):Get()
    assert(#selected>0,"Select the actual laser weapons or pack from Toolbox")
    return K.collect(selected,art,true)
end
return K
