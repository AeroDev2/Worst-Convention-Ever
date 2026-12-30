-- WCE v1.1.3 | Edit-mode import of the user's exact Creator Store weapon set.
-- No new mesh assets; ambiguous groups require explicitly choosing the actual weapon.
local K={}
local ID=927060151
local kinds={Sword=true,Polearm=true,Gun=true}
local function edit()
    local r=game:GetService("RunService")
    assert(r:IsStudio() and not r:IsRunning(),"Stop Play before importing weapons.")
end
function K.classify(name,override)
    local n=name:lower():gsub("[%p_]"," ")
    if n=="ming qiang" then return "Gun" end
    if kinds[override] then return override end
    if n:find("gun",1,true) or n:find("musket",1,true) or n:find("matchlock",1,true)
        or n:find("firearm",1,true) or n:find("arquebus",1,true) or n:find("pistol",1,true) or n:find("rifle",1,true) or n:find("cannon",1,true) then return "Gun" end
    if n=="ji" or n=="ge" then return "Polearm" end
    for _,word in ipairs({"spear","polearm","halberd","guandao","guan dao","glaive","pike","lance","trident","staff","ji ","naginata","qiang","pudao","pu dao","chinese scythe"}) do
        if n:find(word,1,true) then return "Polearm" end
    end
    for _,word in ipairs({"sword","blade","dao","jian","sabre","saber","axe","mace","dagger","club","hammer","cleaver","scimitar","falchion","whip"}) do
        if n:find(word,1,true) then return "Sword" end
    end
end
local function hash(s,initial,factor)
    local h=initial
    for i=1,#s do h=(h*factor+s:byte(i))%2147483647 end
    return tostring(h)
end
local function prop(o,name)
    local ok,v=pcall(function() return o[name] end)
    return ok and tostring(v) or ""
end
local function signature(root,kind)
    local entries={}
    local nodes={root} for _,o in ipairs(root:GetDescendants()) do table.insert(nodes,o) end
    for _,o in ipairs(nodes) do
        if o:IsA("BasePart") or o:IsA("DataModelMesh") or o:IsA("SurfaceAppearance") or o:IsA("Decal") or o:IsA("Texture") then
            table.insert(entries,table.concat({o.ClassName,o.Name,prop(o,"Size"),prop(o,"MeshId"),prop(o,"TextureID"),
                prop(o,"TextureId"),prop(o,"Texture"),prop(o,"ColorMap"),prop(o,"Color"),prop(o,"Scale"),prop(o,"Offset")},"|"))
        end
    end
    table.sort(entries)
    return kind.."|"..root.Name.."|"..table.concat(entries,";")
end
local function catalogSource(entries)
    local keys={} for key in pairs(entries) do table.insert(keys,key) end table.sort(keys)
    local lines={"-- WCE v1.1.3 | exact weapon kit catalog, generated in Edit mode.","return {"}
    for _,key in ipairs(keys) do local e=entries[key] table.insert(lines,("    [%q]={Name=%q,Kind=%q},"):format(key,e.Name,e.Kind)) end
    table.insert(lines,"}") return table.concat(lines,"\n").."\n"
end
function K.collect(roots,art,manual)
    edit()
    local catalog=game:GetService("ReplicatedStorage").WCE:FindFirstChild("WeaponKitCatalog")
    assert(catalog and catalog:IsA("ModuleScript"),"Install v1.1.3 before importing.")
    local fresh=catalog:Clone()
    local ok,previous=pcall(require,fresh) fresh:Destroy()
    assert(ok and type(previous)=="table","Cannot read existing weapon catalog.")
    local entries={}
    for key,e in pairs(previous) do
        if type(key)=="string" and key:match("^kit_weapon_%d+_%d+$") and type(e)=="table" and type(e.Name)=="string" and kinds[e.Kind] then entries[key]=e end
    end
    if art.repairMingQiang then art.repairMingQiang() end
    local f=art.folders()
    local candidates={}
    local function scan(o)
        local kind=K.classify(o.Name,o:GetAttribute("WCE_WeaponKind"))
        local isTool=o:IsA("Tool")
        local group=o:IsA("Model") or o:IsA("BasePart") or isTool
        -- Never convert the enclosing multi-weapon kit into one tool.
        local children=o:GetChildren()
        local namedChildren=0
        for _,c in ipairs(children) do
            if (c:IsA("Model") or c:IsA("Tool") or c:IsA("BasePart")) and K.classify(c.Name,c:GetAttribute("WCE_WeaponKind")) then namedChildren+=1 end
        end
        if group and kind and (isTool or (not o:FindFirstChildWhichIsA("Tool",true) and namedChildren<2) or kinds[o:GetAttribute("WCE_WeaponKind")]) and not o.Name:lower():find("weapon set",1,true) then
            table.insert(candidates,{Object=o,Kind=kind})
        else
            if isTool then warn("[WCE Weapons] Unknown tool "..o.Name..": set WCE_WeaponKind to Sword, Polearm or Gun.") end
            for _,c in ipairs(children) do
                if c:IsA("Model") or c:IsA("Folder") or c:IsA("Tool") or c:IsA("BasePart") then scan(c) end
            end
        end
    end
    for _,r in ipairs(roots) do scan(r) end
    table.sort(candidates,function(a,b) return a.Object.Name<b.Object.Name end)
    local staged,seen={},{}
    local total=0 for _ in pairs(entries) do total+=1 end
    local ready=0
    for _,c in ipairs(candidates) do
        local sig=signature(c.Object,c.Kind)
        local key=c.Object.Name:lower():gsub("[%p_]"," ")=="ming qiang" and "kit_weapon_375294153_1670477343" or "kit_weapon_"..hash(sig,0,131).."_"..hash(sig,97,137)
        if not seen[key] then
            seen[key]=true
            local name=c.Object.Name:gsub("[%c]"," "):match("^%s*(.-)%s*$")
            if #name==0 or #name>120 then name="Imported "..c.Kind end
            local t,m=f.Tools:FindFirstChild(key),f.StandDisplays:FindFirstChild(key)
            local function valid(o,cls)
                return o and o:IsA(cls) and o:GetAttribute("WCE_SourceAssetId")==ID and o:GetAttribute("WCE_KitKey")==key
                    and o:GetAttribute("WCE_AssetRevision")==2 and o:GetAttribute("WCE_WeaponKind")==c.Kind
            end
            if valid(t,"Tool") and valid(m,"Model") and t:FindFirstChild("Handle") then
                if not entries[key] then total+=1 end
                entries[key]={Name=name,Kind=c.Kind} ready+=1
            elseif (t and (not valid(t,"Tool") or not t:FindFirstChild("Handle"))) or (m and not valid(m,"Model")) then
                warn("[WCE Weapons] Conflicting existing pair "..key.." ("..name.."). Inspect before repairing.")
            elseif total<40 or entries[key] then
                local good,tool,display=pcall(art.kitWeapon,c.Object,key,c.Kind)
                if good and tool and display then
                    if not entries[key] then total+=1 end
                    entries[key]={Name=name,Kind=c.Kind}
                    local importedTool,importedDisplay=tool,display
                    print(string.format("[WCE Weapons] %s | %s | %s | display %.2f × %.2f × %.2f | grip review %s",
                        name,c.Kind,key,display:GetAttribute("WCE_DisplayX"),display:GetAttribute("WCE_DisplayY"),
                        display:GetAttribute("WCE_DisplayZ"),tostring(tool:GetAttribute("WCE_GripReview"))))
                    if display:GetAttribute("WCE_BoundsReview") then warn("[WCE Weapons] Legacy FileMesh bounds review: "..name.." ("..key..")") end
                    if c.Kind=="Gun" and not tool:GetAttribute("WCE_ShotSoundId") then warn("[WCE Weapons] No source gunshot sound found for "..name.."; set WCE_ShotSoundId on Tool.") end
                    if t then importedTool:Destroy() importedTool=nil end
                    if m then importedDisplay:Destroy() importedDisplay=nil end
                    table.insert(staged,{Tool=importedTool,Display=importedDisplay}) ready+=1
                else warn("[WCE Weapons] Skipped "..name..": "..tostring(good and display or tool)) end
            else warn("[WCE Weapons] 40-item safety cap reached: "..name) end
        end
    end
    if ready==0 then warn("[WCE Weapons] No verified weapon pairs. Inspect the actual kit in Toolbox; mark ambiguous objects WCE_WeaponKind and import selection.") return false end
    local old=catalog.Source
    local commit,err=pcall(function()
        for _,pair in ipairs(staged) do if pair.Tool then pair.Tool.Parent=f.Tools end if pair.Display then pair.Display.Parent=f.StandDisplays end end
        catalog.Source=catalogSource(entries)
    end)
    if not commit then
        for _,pair in ipairs(staged) do if pair.Tool then pair.Tool:Destroy() end if pair.Display then pair.Display:Destroy() end end
        pcall(function() catalog.Source=old end)
        error("Weapon import rolled back: "..tostring(err))
    end
    print("[WCE Weapons] Verified "..ready.." weapon pairs, "..#staged.." new. Total catalog: "..total)
    if manual then print("[WCE Weapons] Remove raw Toolbox import before Play. Only cleaned templates are used.") end
    return true
end
function K.import(art)
    edit()
    for _,load in ipairs({
        function() return game:GetObjects("rbxassetid://"..ID) end,
        function() return {game:GetService("AssetService"):LoadAssetAsync(ID)} end,
        function() return {game:GetService("InsertService"):LoadAsset(ID)} end,
    }) do
        local ok,roots=pcall(load)
        if ok and type(roots)=="table" and #roots>0 then
            local success,result=pcall(K.collect,roots,art,false)
            for _,o in ipairs(roots) do o:Destroy() end
            if success and result then return true end
            warn("[WCE Weapons] Import failed: "..tostring(result))
        else warn("[WCE Weapons] Load unavailable: "..tostring(roots)) end
    end
    return false
end
function K.importSelected(art)
    edit()
    local selection=game:GetService("Selection"):Get()
    assert(#selection>0,"Select actual kit or individual weapon models, not the map.")
    return K.collect(selection,art,true)
end
return K