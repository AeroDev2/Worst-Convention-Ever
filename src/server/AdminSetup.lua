-- WCE | Exact Vantage import, quarantined until its authorization/remote
-- source can be audited. Never run an unknown admin kit automatically.
local A={Id=137336461246137}
local SS=game:GetService("ServerStorage")
local Run=game:GetService("RunService")
local function edit() assert(Run:IsStudio() and not Run:IsRunning(),"Run in Studio Edit mode.") end
local function quarantine()
    local f=SS:FindFirstChild("WCEAdminQuarantine")
    if not f then f=Instance.new("Folder") f.Name="WCEAdminQuarantine" f.Parent=SS end
    assert(f:IsA("Folder"),"Quarantine must be a Folder.")
    return f
end
local function disable(root)
    local list={root}
    for _,o in ipairs(root:GetDescendants()) do table.insert(list,o) end
    for _,o in ipairs(list) do
        if o:IsA("BaseScript") then o.Disabled=true end
        if o.ClassName=="PackageLink" then o:Destroy() end -- no auto update / external changes
    end
end
function A.install()
    edit()
    assert(game.CreatorType==Enum.CreatorType.User and game.CreatorId>0,"Owner-only setup requires a published individually owned experience.")
    local f=quarantine()
    f:SetAttribute("OwnerUserId",game.CreatorId) -- documentation only: actual auth is OwnerAccess.allowed
    local old=f:FindFirstChild("Vantage")
    if old then disable(old) return old end
    for _,get in ipairs({
        function() return game:GetObjects("rbxassetid://"..A.Id) end,
        function() return {game:GetService("AssetService"):LoadAssetAsync(A.Id)} end,
        function() return {game:GetService("InsertService"):LoadAsset(A.Id)} end,
    }) do
        local ok,roots=pcall(get)
        if ok and type(roots)=="table" and #roots>0 then
            local container=Instance.new("Folder") container.Name="Vantage"
            local good,err=pcall(function()
                for _,o in ipairs(roots) do disable(o) o.Parent=container end
            end)
            if good then
                container:SetAttribute("WCE_SourceAssetId",A.Id)
                container.Parent=f
                print("[WCE Admin] Exact Vantage imported DISABLED; owner ID resolved from CreatorId. NOT active. Run WorldSetup.adminReport() to audit source.")
                return container
            end
            container:Destroy()
            for _,o in ipairs(roots) do if not o.Parent then o:Destroy() end end
            warn("[WCE Admin] Quarantine failed: "..tostring(err))
        end
    end
    warn("[WCE Admin] Vantage download failed. No admin scripts installed or enabled.")
end
function A.report()
    edit()
    local f=quarantine():FindFirstChild("Vantage")
    assert(f,"Run WorldSetup.admin() first.")
    disable(f)
    local list={}
    for _,o in ipairs(f:GetDescendants()) do
        if o:IsA("LuaSourceContainer") then
            local ok,source=pcall(function() return o.Source end)
            table.insert(list,{Path=o:GetFullName(),Class=o.ClassName,Source=ok and source or "[source unavailable]"})
        end
    end
    table.sort(list,function(a,b)return a.Path<b.Path end)
    local json=game:GetService("HttpService"):JSONEncode(list)
    -- A disabled import can be inspected without executing require() or any
    -- remote handlers. Copy this Output for a source-level owner-only audit.
    print("[WCE Admin] BEGIN VANTAGE AUDIT ("..#list.." scripts)")
    for i=1,#json,6000 do print(json:sub(i,i+5999)) end
    print("[WCE Admin] END VANTAGE AUDIT")
    return json
end
return A
