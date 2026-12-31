-- v1.1.28 | Shared geometry thumbnails for inventory and native Tool hotbar.
local config=require(game:GetService("ReplicatedStorage").WCE.Config)
local cfg=config.Hotbar
local V=Vector3.new
local P={}
local function create(class,parent,props)
    local o=Instance.new(class)
    for k,v in pairs(props or {}) do o[k]=v end
    o.Parent=parent
    return o
end
local artClasses={SpecialMesh=true,BlockMesh=true,CylinderMesh=true,FileMesh=true,
    SurfaceAppearance=true,Decal=true,Texture=true}
function P.source(id,item,player,shared)
    for _,parent in ipairs({player.Character or player,player:FindFirstChildOfClass("Backpack") or player}) do
        for _,tool in ipairs(parent:GetChildren()) do
            if tool:IsA("Tool") and tool:GetAttribute("WCE_ItemId")==id then return tool end
        end
    end
    local previews=shared:FindFirstChild("InventoryPreviews")
    local exact=previews and previews:FindFirstChild(id)
    if exact then return exact end
    local assets=shared:FindFirstChild("Assets")
    local wear=assets and assets:FindFirstChild("Wearables")
    local display=assets and assets:FindFirstChild("StandDisplays")
    return wear and wear:FindFirstChild(item.Template or "") or display and (display:FindFirstChild(id) or display:FindFirstChild(item.Template or ""))
end
function P.geometry(tool,viewport,width,height,item)
    local h=tool:FindFirstChild("Handle")
    local reference=h and h:IsA("BasePart") and h.CFrame
    if not reference then
        local first=tool:IsA("BasePart") and tool or tool:FindFirstChildWhichIsA("BasePart",true)
        reference=first and first.CFrame
    end
    if not reference then return false end
    local model=Instance.new("Model")
    local count=0
    local sources=tool:GetDescendants()
    if tool:IsA("BasePart") then table.insert(sources,tool) end
    for _,src in ipairs(sources) do
        if src:IsA("BasePart") and src.Archivable then
            local shown=src.Transparency<.99
            if not shown then
                for _,child in ipairs(src:GetChildren()) do
                    if (child:IsA("Decal") or child:IsA("Texture")) and child.Transparency<1 then shown=true break end
                end
            end
            if shown then
                count+=1
                if count>(cfg.MaxPreviewParts or 64) then model:Destroy() return false end
                local clone=src:Clone()
                if clone then
                    for _,child in ipairs(clone:GetDescendants()) do
                        if not artClasses[child.ClassName] then child:Destroy() end
                    end
                    clone.CFrame=reference:ToObjectSpace(src.CFrame)
                    clone.Anchored=true clone.CanCollide=false clone.CanTouch=false clone.CanQuery=false
                    clone.LocalTransparencyModifier=0 clone.Parent=model
                end
            end
        end
    end
    if not model:FindFirstChildWhichIsA("BasePart") then model:Destroy() return false end
    model.WorldPivot=CFrame.identity
    local box,dim=model:GetBoundingBox()
    local kind=tool:GetAttribute("WCE_WeaponKind")
    local itemId=tool:GetAttribute("WCE_ItemId")
    item=item or (itemId and config.Items[itemId])
    kind=item and item.GearKind or kind
    local axes={{V(1,0,0),dim.X,1},{V(0,1,0),dim.Y,2},{V(0,0,1),dim.Z,3}}
    table.sort(axes,function(a,b) return a[2]==b[2] and a[3]<b[3] or a[2]>b[2] end)
    local long,side=axes[1][1],axes[2][1]
    local sword=kind=="Sword"
    local staff=kind=="Polearm" or kind=="Magic"
    local gun=kind=="Gun" or kind=="Laser"
    local longItem=(sword or staff or gun) and axes[1][2]>2.2 and axes[1][2]>axes[2][2]*1.35
    local basis
    if longItem then
        -- Frame the actual geometry in a broad-side plane (long axis +
        -- widest perpendicular axis). For irregular mesh collision bounds,
        -- a quarter-turn override selects the alternate face.
        local grip=h and h:IsA("BasePart") and tool:IsA("Tool") and tool.Grip.Position or V(0,0,0)
        if (box.Position-grip):Dot(long)<0 then long=-long end
        if tool:GetAttribute("WCE_PreviewFlip")==true then long=-long end
        local quarter=tool:GetAttribute("WCE_PreviewQuarterTurn")
        if quarter==nil then quarter=item and item.PreviewQuarterTurn end
        if quarter==true then side=axes[3][1] end
        basis=CFrame.fromMatrix(V(0,0,0),side,long)
    else
        -- The two largest dimensions form the recognizable broad face.
        -- Prefer local up on upright objects if it lies in that plane.
        local up,right=long,side
        if side.Y~=0 then up,right=side,long end
        if up.Y==0 and gun then up,right=side,long end
        if up.Y<0 then up=-up end
        basis=CFrame.fromMatrix(V(0,0,0),right,up)
        if tool:GetAttribute("WCE_PreviewQuarterTurn")==true then
            basis=basis*CFrame.Angles(0,math.pi/2,0)
        end
    end
    -- Optional per-asset yaw is applied in preview space; no Tool grip or
    -- world geometry is changed. Useful for unusually oriented stock meshes.
    local yaw=tool:GetAttribute("WCE_PreviewYaw")
    if type(yaw)=="number" and yaw==yaw and math.abs(yaw)<=360 then
        basis=basis*CFrame.Angles(0,math.rad(yaw),0)
    end
    if basis then
        for _,part in ipairs(model:GetChildren()) do part.CFrame=basis:ToObjectSpace(part.CFrame) end
        model.WorldPivot=CFrame.identity
        box,dim=model:GetBoundingBox()
    end
    local center=box.Position
    local aspect=math.max(.65,width/math.max(1,height))
    local frameY,frameX=dim.Y,dim.X
    if longItem then
        -- Show the grip end of swords, the head of polearms/magic staffs,
        -- and the muzzle end of long guns. Optical crop, not physical scaling.
        local direction=sword and -1 or 1
        center+=V(0,dim.Y*.34*direction,0)
        local segment=dim.Y*.36
        -- Rotate around the optical center so the selected end stays framed.
        local tilt=CFrame.Angles(0,0,-math.pi/4)
        local pivot=CFrame.new(center)
        for _,part in ipairs(model:GetChildren()) do
            part.CFrame=pivot*tilt*pivot:ToObjectSpace(part.CFrame)
        end
        local diagonal=math.sqrt(.5)
        frameX=(segment+dim.X)*diagonal
        frameY=frameX
    end
    -- Tight perspective approximates orthographic framing. Use most of
    -- the tile's available dimension; a slender blade naturally has less
    -- filled pixel area than a broad helmet even at the same visual span.
    local fov=22
    local extent=math.max(frameY,frameX/aspect,.10)
    local scale=tool:GetAttribute("WCE_PreviewScale")
    scale=type(scale)=="number" and math.clamp(scale,.5,4) or 1
    local distance=(extent/(2*math.tan(math.rad(fov/2))*1.10)+math.max(0,dim.Z)*.5)*scale
    distance=math.max(distance,dim.Z*.5+.08)
    local camera=create("Camera",viewport,{FieldOfView=fov,CFrame=CFrame.lookAt(center+V(0,0,distance),center)})
    model.Parent=viewport viewport.CurrentCamera=camera
    return true
end

function P.draw(source,viewport,width,height,item)
    viewport:ClearAllChildren() viewport.CurrentCamera=nil
    if source then
        local ok,yes=pcall(P.geometry,source,viewport,width,height,item)
        if ok and yes then return true end
        viewport:ClearAllChildren() viewport.CurrentCamera=nil
    end
    local image=source and source:IsA("Tool") and source.TextureId or nil
    if source and source:IsA("Shirt") then image=source.ShirtTemplate end
    if source and source:IsA("Pants") then image=source.PantsTemplate end
    local asset=item and (item.CatalogAssetId or item.AssetId or (source and source:GetAttribute("WCE_SourceAssetId")))
    if (not image or image=="") and type(asset)=="number" and asset>0 then
        image="rbxthumb://type=Asset&id="..asset.."&w=150&h=150"
    end
    if not image or image=="" then return false end
    local label=create("ImageLabel",viewport,{Size=UDim2.fromScale(1,1),BackgroundTransparency=1,Image=image,ScaleType=Enum.ScaleType.Fit})
    if source and source:IsA("Shirt") then label.ImageRectOffset=Vector2.new(231,74) label.ImageRectSize=Vector2.new(128,128) end
    if source and source:IsA("Pants") then label.ImageRectOffset=Vector2.new(217,355) label.ImageRectSize=Vector2.new(128,64) end
    return true
end
return P
