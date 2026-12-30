-- v1.1.15 | Persistent individual toy tools and real-sized displays.
local K={Id=329903824}
local function edit()
    local run=game:GetService("RunService")
    assert(run:IsStudio() and not run:IsRunning(),"Use Studio Edit mode to import toys.")
end
local function hash(s,h,m)
    for i=1,#s do h=(h*m+s:byte(i))%2147483647 end return tostring(h)
end
local function prop(o,k)
    local ok,v=pcall(function() return o[k] end) return ok and tostring(v) or ""
end
local function signature(o)
    local a={} local nodes={o}
    for _,d in ipairs(o:GetDescendants()) do table.insert(nodes,d) end
    for _,d in ipairs(nodes) do
        if d:IsA("BasePart") or d:IsA("DataModelMesh") or d:IsA("Decal") or d:IsA("Texture") then
            a[#a+1]=table.concat({d.ClassName,d.Name,prop(d,"Size"),prop(d,"MeshId"),prop(d,"TextureID"),prop(d,"Scale"),prop(d,"Color"),prop(d,"Texture")},"|")
        end
    end
    table.sort(a) return o.Name.."|"..table.concat(a,";")
end
local function plausible(o)
    local name=o.Name:lower()
    for _,word in ipairs({"bear","duck","ball","plush","toy car","teddy","doll","robot","yo-yo","yoyo","slime","plane","train","boat","top","turtle","dinosaur","duckie","rattle","truck","horse","slinky","blocks"}) do
        if name:find(word,1,true) then return true end
    end
    return false
end
function K.candidates(roots,manual)
    local list={}
    local function scan(o,selected)
        if o:IsA("Tool") and o:FindFirstChildWhichIsA("BasePart",true) then list[#list+1]=o return end
        if not (o:IsA("Model") or o:IsA("Folder") or o:IsA("BasePart")) then return end
        local name=o.Name:lower()
        local wrapper=name=="toys" or name:find("pack",1,true) or name:find("collection",1,true)
        local nested=0
        for _,d in ipairs(o:GetChildren()) do if d:IsA("Model") and plausible(d) then nested+=1 end end
        if not wrapper and nested==0 and not o:FindFirstChildWhichIsA("Tool",true) and (plausible(o) or selected)
            and (o:IsA("BasePart") or o:IsA("Model") and o:FindFirstChildWhichIsA("BasePart",true)) then
            list[#list+1]=o return
        end
        for _,d in ipairs(o:GetChildren()) do scan(d,false) end
    end
    for _,o in ipairs(roots) do scan(o,manual and #roots>1) end
    table.sort(list,function(a,b)return a.Name<b.Name end)
    return list
end
local function valid(o,key,cls)
    return o and o:IsA(cls) and o:GetAttribute("WCE_SourceAssetId")==K.Id and o:GetAttribute("WCE_KitKey")==key
        and o:GetAttribute("WCE_AssetRevision")==2 and o:GetAttribute("WCE_WeaponKind")=="Toy"
end
function K.collect(roots,art,manual)
    edit()
    local shared=game:GetService("ReplicatedStorage"):WaitForChild("WCE")
    local cat=shared:FindFirstChild("ToyPackCatalog")
    if not cat then cat=Instance.new("Folder") cat.Name="ToyPackCatalog" cat.Parent=shared end
    assert(cat:IsA("Folder"))
    local f=art.folders() local count=#cat:GetChildren() local ready=0 local seen={}
    for _,source in ipairs(K.candidates(roots,manual)) do
        local sig=signature(source) local key="kit_toy_"..hash(sig,0,131).."_"..hash(sig,97,137)
        if not seen[key] then
            seen[key]=true
            local entry=cat:FindFirstChild(key) local t=f.Tools:FindFirstChild(key) local d=f.StandDisplays:FindFirstChild(key)
            if (not t or valid(t,key,"Tool")) and (not d or valid(d,key,"Model")) and (not entry or entry:IsA("StringValue")) and (entry or count<16) then
                if not t or not d then
                    local ok,x,y=pcall(art.kitToy,source,key)
                    if ok and x and y then
                        if t then x:Destroy() else x.Parent=f.Tools t=x end
                        if d then y:Destroy() else y.Parent=f.StandDisplays d=y end
                    else warn("[WCE Toy Pack] Rejected "..source.Name..": "..tostring(ok and y or x)) end
                end
                if valid(t,key,"Tool") and valid(d,key,"Model") then
                    if not entry then
                        entry=Instance.new("StringValue") entry.Name=key entry.Value=source.Name:gsub("[%c]"," "):sub(1,120)
                        if entry.Value=="" then entry.Value="Convention toy" end
                        local lower=entry.Value:lower()
                        entry:SetAttribute("WCE_SourceAssetId",K.Id)
                        entry:SetAttribute("ToyEffect",(lower:find("bear",1,true) or lower:find("plush",1,true) or lower:find("doll",1,true)) and "Plush" or "Bounce")
                        entry.Parent=cat count+=1
                    end
                    ready+=1 print("[WCE Toy Pack] READY "..entry.Value.." | "..key)
                end
            end
        end
    end
    print("[WCE Toy Pack] "..ready.." individual verified variants")
    return ready
end
function K.import(art)
    edit()
    for _,load in ipairs({function() return game:GetObjects("rbxassetid://"..K.Id) end,
        function() return {game:GetService("AssetService"):LoadAssetAsync(K.Id)} end,
        function() return {game:GetService("InsertService"):LoadAsset(K.Id)} end}) do
        local ok,roots=pcall(load)
        if ok and type(roots)=="table" and #roots>0 then
            local good,n=pcall(K.collect,roots,art,false)
            for _,o in ipairs(roots) do o:Destroy() end
            if good and n>0 then return n end
            warn("[WCE Toy Pack] Import incomplete: "..tostring(n))
        end
    end
    warn("[WCE Toy Pack] No compatible kit entries. Individual teddy and duck fallback models remain available when imported.")
    return 0
end
function K.importSelected(art)
    edit() return K.collect(game:GetService("Selection"):Get(),art,true)
end
return K
