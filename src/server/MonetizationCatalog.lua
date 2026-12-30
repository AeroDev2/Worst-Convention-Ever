-- Worst Convention Ever | server-only paid catalog v0.10.0
-- Create products/passes for THIS experience in Creator Dashboard. ID 0 = unavailable.
-- Keep retired product IDs and their original dollar amounts forever for late receipts.
return {
    EnablePrompts=false, -- only enable after private published-place QA
    StaffPass=0,
    AvatarVendorPass=0, -- do not sell until a useful approved replica catalog exists
    CashPacks={
        small={Id=0,Amount=500,Name="Emergency Convention Funds"},
        medium={Id=0,Amount=1500,Name="Questionable Financial Assistance"},
        large={Id=0,Amount=5000,Name="Convention Bailout Package"},
    },
    RetiredCashProducts={}, -- [oldProductId]=originalCashAmount
    -- Approved original/licensed replica templates only. No arbitrary asset imports.
    -- [ROBLOX_AVATAR_ASSET_ID]={Item="replica_example",Cost=20},
    -- Config.Items.replica_example must have AvatarReplica=true, matching WearSlot,
    -- valid wearable template, SellPrice, NO Permit or ShopPrice.
    AvatarReplicas={},
    MaxDailyCopies=20,
    CopyCooldown=3,
    -- Disposable Studio preview only; NO prompts or cash receipts in Studio.
    StudioPreviewStaff=false,
    StudioPreviewAvatarVendor=false,
}
-- Worst Convention Ever v0.10.0
