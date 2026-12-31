-- v1.1.25 | Read-only exact Tool art for visual inventory; independent of account bootstrap.
local RS=game:GetService("ReplicatedStorage")
local Art=require(script.Parent.MerchantArt)
local P={}
function P.start(ctx)
    task.spawn(function()
        local ok,err=pcall(function()
            local shared=RS:WaitForChild("WCE")
            local folder=shared:FindFirstChild("InventoryPreviews")
            if not folder then folder=Instance.new("Folder") folder.Name="InventoryPreviews" folder.Parent=shared end
            local published=0
            while not ctx.profiles.closing do
                for id,item in pairs(ctx.config.Items) do
                    if item.GearKind and item.GearKind~="Pet" and not folder:FindFirstChild(id) then
                        local success,tool=pcall(Art.tool,item.Template)
                        if success and tool then
                            tool.Name=id tool:SetAttribute("WCE_ItemId",id) tool.CanBeDropped=false
                            -- ExactAssets.tool already strips all executable descendants.
                            tool.Parent=folder
                            published+=1
                            if published%8==0 then task.wait() end
                        end
                    end
                end
                task.wait(12)
            end
        end)
        if not ok then warn("[WCE Inventory] Preview library unavailable: "..tostring(err)) end
    end)
end
return P
