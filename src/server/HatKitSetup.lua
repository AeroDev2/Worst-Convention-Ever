-- WCE v1.1.3 | Studio edit-only, actual Creator Store kit import.
-- Source instance trees are never parented to the running world.
local K={}
local ID=4919187225
K.MaxHats=48 -- edit this before import for a larger catalogue; existing SKUs remain.
local function edit()
    local run=game:GetService("RunService")
    assert(run:IsStudio() and not run:IsRunning(),"Stop Play before importing the hat kit.")
end
local function hash(s,seed,factor)
    local h=seed
    for i=1,#s do h=(h*factor+string.byte(s,i))%2147483647 end
    return tostring(h)
end
function K.key(signature)
    return "kit_hat_"..hash(signature,0,131).."_"..hash(signature,97,137)
end
local function prop(o,name)
    local ok,v=pcall(function() return o[name] end)
    return ok and tostring(v) or ""
end
local function identity(o)
    local bits={o.Name,prop(o,"AttachmentPoint")}
    local children={}
    for _,d in ipairs(o:GetDescendants()) do
        if d:IsA("BasePart") or d:IsA("DataModelMesh") or d:IsA("Decal") or d:IsA("Texture") or d:IsA("SurfaceAppearance") or d:IsA("Attachment") then
            table.insert(children,table.concat({d.ClassName,d.Name,prop(d,"MeshId"),prop(d,"TextureID"),prop(d,"TextureId"),
                prop(d,"Texture"),prop(d,"Size"),prop(d,"Scale"),prop(d,"Offset"),prop(d,"Color"),
                prop(d,"ColorMap"),prop(d,"CFrame") and (d:IsA("Attachment") and prop(d,"CFrame") or ""),
                prop(d,"VertexColor"),prop(d,"Transparency")},"|"))
        end
    end
    table.sort(children)
    return table.concat(bits,"|").."|"..table.concat(children,";")
end
local function safeName(name)
    name=name:gsub("[%c]"," "):match("^%s*(.-)%s*$")
    if #name==0 then name="Vintage hat" end
    -- Preserve utf8 by cutting at character boundaries.
    if #name>120 then local _,cut=pcall(utf8.offset,name,40) name=type(cut)=="number" and name:sub(1,cut-1) or "Vintage hat" end
    return name
end
local function catalogSource(entries)
    local keys={}
    for key in pairs(entries) do table.insert(keys,key) end table.sort(keys)
    local lines={"-- WCE v1.1.3 | Exact Creator Store 2007–2009 Hats, ID 4919187225.","return {"}
    for _,key in ipairs(keys) do table.insert(lines,("    [%q]=%q,"):format(key,entries[key])) end
    table.insert(lines,"}") return table.concat(lines,"\n").."\n"
end
function K.collect(roots,art)
    edit()
    local f=art.folders()
    local catalog=game:GetService("ReplicatedStorage").WCE:FindFirstChild("HatKitCatalog")
    assert(catalog and catalog:IsA("ModuleScript"),"Install v1.1.3 first.")
    local entries={}
    -- Read a fresh copy, since Studio require caches ModuleScripts. Keep old
    -- SKU keys even if their source is no longer available; avoid save loss.
    local fresh=catalog:Clone()
    local ok,previous=pcall(require,fresh) fresh:Destroy()
    assert(ok and type(previous)=="table","Existing kit catalog failed to load; no changes made")
    for key,name in pairs(previous) do
        if type(key)=="string" and key:match("^kit_hat_%d+_%d+$") and type(name)=="string" then entries[key]=name end
    end
    local candidates={}
    for _,root in ipairs(roots) do
        local nodes={root}
        for _,d in ipairs(root:GetDescendants()) do table.insert(nodes,d) end
        for _,o in ipairs(nodes) do
            if (o:IsA("Accessory") or o:IsA("Hat")) and o:FindFirstChild("Handle") and o.Handle:IsA("BasePart") then
                local signature=identity(o)
                table.insert(candidates,{Object=o,Signature=signature,Key=K.key(signature),Name=safeName(o.Name)})
            end
        end
    end
    table.sort(candidates,function(a,b)
        if a.Name==b.Name then return a.Signature<b.Signature end
        return a.Name<b.Name
    end)
    local added,existing,skipped,duplicates,limited=0,0,0,0,0
    local total=0 for _ in pairs(entries) do total+=1 end
    local signatures={} local staged={}
    for _,c in ipairs(candidates) do
        if signatures[c.Key] then
            if signatures[c.Key]~=c.Signature then warn("[WCE Hat Kit] Signature collision, skipped "..c.Name) skipped+=1 else duplicates+=1 end
        else
            signatures[c.Key]=c.Signature
            local wearable=f.Wearables:FindFirstChild(c.Key)
            local display=f.StandDisplays:FindFirstChild(c.Key)
            local function own(x) return x and x:GetAttribute("WCE_HatKit")==true and x:GetAttribute("WCE_KitKey")==c.Key and x:GetAttribute("WCE_SourceAssetId")==ID and x:GetAttribute("WCE_AssetRevision")==2 end
            if own(wearable) and own(display) and wearable:IsA("Accessory") and display:IsA("Model") and wearable:FindFirstChild("Handle") then
                if not entries[c.Key] then total+=1 end
                entries[c.Key]=c.Name existing+=1
            elseif (wearable and not own(wearable)) or (display and not own(display))
                or (wearable and (not wearable:IsA("Accessory") or not wearable:FindFirstChild("Handle")))
                or (display and not display:IsA("Model")) then
                warn("[WCE Hat Kit] Conflicting non-kit/invalid existing object not replaced: "..c.Key) skipped+=1
            elseif total>=K.MaxHats and not entries[c.Key] then limited+=1
            else
                local success,acc,model=pcall(art.kitHat,c.Object,c.Key)
                if success and acc and model then
                    -- Recover one missing half of a genuinely tagged kit pair.
                    -- Keep the previously validated half and its stable inventory key.
                    if wearable then acc:Destroy() acc=nil end
                    if display then model:Destroy() model=nil end
                    table.insert(staged,{Acc=acc,Display=model,Key=c.Key})
                    if not entries[c.Key] then total+=1 end
                    entries[c.Key]=c.Name added+=1
                else skipped+=1 warn("[WCE Hat Kit] Skipped "..c.Name..": "..tostring(success and model or acc)) end
            end
        end
    end
    if added+existing==0 then
        warn("[WCE Hat Kit] No eligible wearable pairs found; no catalog changes. Asset may be unavailable or contain plain meshes.")
        return false
    end
    local oldSource=catalog.Source
    local commit,err=pcall(function()
        for _,pair in ipairs(staged) do if pair.Acc then pair.Acc.Parent=f.Wearables end if pair.Display then pair.Display.Parent=f.StandDisplays end end
        catalog.Source=catalogSource(entries)
    end)
    if not commit then
        for _,pair in ipairs(staged) do if pair.Acc then pair.Acc:Destroy() end if pair.Display then pair.Display:Destroy() end end
        pcall(function() catalog.Source=oldSource end)
        error("[WCE Hat Kit] Import rolled back: "..tostring(err))
    end
    print(string.format("[WCE Hat Kit] Exact ID=%s | %d candidates, %d added, %d already installed, %d invalid, %d duplicate, %d beyond cap. %d catalog SKUs.",
        tostring(ID),#candidates,added,existing,skipped,duplicates,limited,total))
    return true
end
function K.import(art)
    edit()
    local methods={
        {"GetObjects",function() return game:GetObjects("rbxassetid://"..ID) end},
        {"AssetService",function() return {game:GetService("AssetService"):LoadAssetAsync(ID)} end},
        {"InsertService",function() return {game:GetService("InsertService"):LoadAsset(ID)} end},
    }
    for _,method in ipairs(methods) do
        local ok,roots=pcall(method[2])
        if ok and type(roots)=="table" and #roots>0 then
            local success,result=pcall(K.collect,roots,art)
            for _,o in ipairs(roots) do o:Destroy() end
            if success and result then return true end
            warn("[WCE Hat Kit] "..method[1].." returned no usable import: "..tostring(result))
        else warn("[WCE Hat Kit] "..method[1].." could not load exact kit: "..tostring(roots)) end
    end
    warn("[WCE Hat Kit] Insert asset 4919187225 from Toolbox manually, select its outer model, then run the selected-import command in the guide.")
    return false
end
function K.importSelected(art)
    edit()
    local selection=game:GetService("Selection"):Get()
    assert(#selection==1,"Select ONLY the actual Creator Store hat kit's outer model.")
    local source=selection[1]
    -- Manual selection is explicitly developer-attested; never scan unrelated map art.
    local ok,result=pcall(K.collect,{source},art)
    if not ok then error(result) end
    if result then
        print("[WCE Hat Kit] Selected originals unchanged. Delete the temporary imported Toolbox model before Play.")
    end
    return result
end
return K