-- WCE v1.1.5 | Stand-only interaction and server-replicated display.
local RS=game:GetService("ReplicatedStorage")
local Players=game:GetService("Players")
local T=require(script.Parent.CrowdTuning)
local Rules=require(script.Parent.StandRules)
local U=require(script.Parent.Util)
local P={}
local function radius(ctx)
    return math.clamp(math.max(T.StandUseRadius,ctx.config.InteractionDistance or 12),8,16)
end
function P.canUse(ctx,player,s)
    local part=s and s.Part
    if not part or not part:IsDescendantOf(workspace) or U.isDown(player.Character) then return false end
    local root=U.root(player)
    if not root then return false end
    -- No required facing/side or ray into a solid table. Validate actual
    -- server-side position, a narrow vertical band, and short radial distance.
    local position=s.Access and s.Access.WorldPosition or part.Position
    local delta=root.Position-position
    return math.abs(delta.Y)<=T.StandUseHeight
        and math.sqrt(delta.X*delta.X+delta.Z*delta.Z)<=radius(ctx)+2
end
local function surface(ctx,s)
    local part=s.Part
    local authored=part:FindFirstChild("StandDisplayAnchor")
    if authored and authored:IsA("Attachment") then
        return authored.WorldCFrame,part.Size.X,part.Size.Z
    end
    -- If the interaction marker is the visible table itself, use its top.
    if s.Attached or part.Transparency<0.95 and part.CanCollide and part.Size.Y<6 then
        return part.CFrame*CFrame.new(0,part.Size.Y/2+0.06,0),part.Size.X,part.Size.Z
    end
    -- Marker may be hidden inside separate table geometry. Probe for its top,
    -- ignoring transient actors and the actual interaction marker.
    local exclude={part}
    if ctx.runtime then table.insert(exclude,ctx.runtime) end
    for _,p in ipairs(Players:GetPlayers()) do if p.Character then table.insert(exclude,p.Character) end end
    if ctx.npcs then for _,r in ipairs(ctx.npcs.records) do table.insert(exclude,r.Model) end end
    local params=RaycastParams.new()
    params.FilterType=Enum.RaycastFilterType.Exclude params.FilterDescendantsInstances=exclude params.RespectCanCollide=true
    local hit=workspace:Raycast(part.Position+Vector3.new(0,3.2,0),Vector3.new(0,-6.2,0),params)
    local pos=hit and hit.Normal.Y>=0.7 and hit.Position
    local rotation=part.CFrame.Rotation
    if pos then
        local width=hit.Instance:IsA("BasePart") and hit.Instance.Size.X or 5
        local depth=hit.Instance:IsA("BasePart") and hit.Instance.Size.Z or 3
        return CFrame.new(pos+Vector3.new(0,0.06,0))*rotation,width,depth
    end
    return part.CFrame*CFrame.new(0,part.Size.Y/2+0.06,0),part.Size.X,part.Size.Z
end
local function attachment(part,name,cf)
    local a=Instance.new("Attachment") a.Name=name a.CFrame=part.CFrame:ToObjectSpace(cf) a.Parent=part
    return a
end
local function setText(label,value)
    if label.Text~=value then label.Text=value end
end
function P.setupPrompt(ctx,s,activate,parent)
    local prompt=Instance.new("ProximityPrompt")
    prompt.Name="WCEPrompt" prompt.ActionText="Claim free stand" prompt.ObjectText="Available stand"
    prompt.RequiresLineOfSight=false prompt.HoldDuration=0 prompt.MaxActivationDistance=radius(ctx)
    prompt.Style=Enum.ProximityPromptStyle.Custom
    prompt.KeyboardKeyCode=Enum.KeyCode.F prompt.GamepadKeyCode=Enum.KeyCode.ButtonX
    prompt:SetAttribute("WCE_StandPrompt",true)
    prompt.Parent=parent s.Prompt=prompt
    prompt.Triggered:Connect(function(player)
        if not prompt.Enabled or prompt.Parent~=parent or not P.canUse(ctx,player,s) then return end
        local ok,err=pcall(activate,player)
        if not ok then U.warn("Stand interaction: "..tostring(err)) end
    end)
end
function P.setup(ctx,s,activate)
    local part=s.Part
    -- Remove only our exact legacy floating sign, if an old runtime instance
    -- was accidentally retained in the place; normal Play sessions start clean.
    local legacy=part:FindFirstChild("WCE_StandSignAnchor")
    if legacy and legacy:IsA("Attachment") then
        local old=legacy:FindFirstChild("WCE_StandSign")
        if old and old:IsA("BillboardGui") then legacy:Destroy() end
    end
    local cf,width,depth=surface(ctx,s)
    s.DisplayCF=cf
    local override=part:GetAttribute("StandDisplayWidth")
    s.DisplayWidth=math.clamp(type(override)=="number" and override or (width>=2 and (s.Attached or s.Large or width<=12) and width or 5),2,60)
    local depthOverride=part:GetAttribute("StandDisplayDepth")
    s.DisplayDepth=math.clamp(type(depthOverride)=="number" and depthOverride or (depth>=1.5 and (s.Attached or depth<=10) and depth or 3),1.5,30)
    s.FullDisplayCF,s.FullDisplayWidth,s.FullDisplayDepth=cf,s.DisplayWidth,s.DisplayDepth
    s.Access=attachment(part,"WCE_StandAccess",cf*CFrame.new(0,0.75,0))
    -- Physical tent card, not a floating always-facing label. Two outward
    -- SurfaceGuis live on the two panels, at a readable close-up scale.
    local signAnchor=part:FindFirstChild("StandSignAnchor")
    local signCF
    if signAnchor and signAnchor:IsA("Attachment") then
        signCF=signAnchor.WorldCFrame
    elseif s.DisplayWidth>=3.6 and s.DisplayDepth>=2.7 then
        -- Keep the full long axis available for real-scale swords/polearms.
        local reserve=.70
        signCF=cf*CFrame.new(-s.DisplayWidth/2+.85,0,s.DisplayDepth/2-reserve/2)
        s.DisplayCF=cf*CFrame.new(0,0,-reserve/2)
        s.DisplayDepth=s.DisplayDepth-reserve
    elseif s.DisplayWidth>=4 then
        signCF=cf*CFrame.new(-s.DisplayWidth/2+.85,0,0)
        s.DisplayCF=cf*CFrame.new(.9,0,0)
        s.DisplayWidth=s.DisplayWidth-1.8
    else
        local reserve=math.min(0.72,s.DisplayDepth*0.4)
        signCF=cf*CFrame.new(0,0,s.DisplayDepth/2-reserve/2)
        s.DisplayCF=cf*CFrame.new(0,0,-reserve/2)
        s.DisplayDepth=s.DisplayDepth-reserve
    end
    s.SignCF=signCF
    s.DefaultDisplayCF,s.DefaultDisplayWidth,s.DefaultDisplayDepth=s.DisplayCF,s.DisplayWidth,s.DisplayDepth
    -- Remove only generated signs left over from prior versions.
    local stale=part:FindFirstChild("WCE_CounterSign")
    if stale and stale:IsA("Model") then stale:Destroy() end
    local stock=part:FindFirstChild("WCE_StandStock")
    if stock and stock:IsA("Folder") then stock:Destroy() end
    P.setupPrompt(ctx,s,activate,s.Access)
end
local function ensureSign(ctx,s)
    if s.Sign and s.Sign.Parent then return end
    if not s.SignCF then return end
    local part,signCF=s.Part,s.SignCF
    local sign=Instance.new("Model") sign.Name="WCE_CounterSign"
    local labels={}
    local h,w,angle=0.78,1.58,math.rad(22)
    local tone=Color3.fromRGB(57,49,40)
    for _,side in ipairs({-1,1}) do
        local face=Instance.new("Part")
        face.Name=side==-1 and "Front" or "Back" face.Size=Vector3.new(w,h,0.07)
        face.CFrame=signCF*CFrame.new(0,h*math.cos(angle)/2+0.025,side*h*math.sin(angle)/2)
            *CFrame.Angles(-side*angle,0,0)
        face.Color=tone face.Material=Enum.Material.SmoothPlastic face.Anchored=true
        face.CanCollide=false face.CanQuery=false face.CanTouch=false face.CastShadow=false face.Parent=sign
        local gui=Instance.new("SurfaceGui")
        gui.Name="NameCard" gui.Adornee=face gui.Face=side==-1 and Enum.NormalId.Front or Enum.NormalId.Back
        gui.AlwaysOnTop=false gui.LightInfluence=0.15 gui.MaxDistance=ctx.config.Booth.SignDistance or 100
        gui.SizingMode=Enum.SurfaceGuiSizingMode.FixedSize gui.CanvasSize=Vector2.new(240,116)
        gui.Parent=face
        local frame=Instance.new("Frame")
        frame.Size=UDim2.fromScale(1,1) frame.BackgroundColor3=Color3.fromRGB(219,208,180)
        frame.BorderSizePixel=0 frame.Parent=gui
        local function line(y,height,color,bold)
            local l=Instance.new("TextLabel")
            l.Position=UDim2.new(0,8,0,y) l.Size=UDim2.new(1,-16,0,height)
            l.Text="" l.BackgroundTransparency=1 l.TextColor3=color l.TextScaled=true
            l.Font=bold and Enum.Font.GothamBold or Enum.Font.GothamMedium l.TextWrapped=true l.Parent=frame
            return l
        end
        table.insert(labels,{Title=line(7,72,Color3.fromRGB(51,45,38),true),
            Status=line(82,24,Color3.fromRGB(86,80,65),false)})
    end
    sign.Parent=part s.Sign=sign s.SignLabels=labels
end
function P.fallback(ctx,s,activate)
    -- Use the existing marker if optional world art cannot be configured.
    if s.Prompt then s.Prompt:Destroy() s.Prompt=nil end
    if s.Access then s.Access:Destroy() s.Access=nil end
    if s.Sign then s.Sign:Destroy() s.Sign=nil end
    s.SignLabels=nil s.DisplayCF=nil s.SignCF=nil
    P.setupPrompt(ctx,s,activate,s.Part)
end
local function displayFolder(s)
    if s.Visual and s.Visual.Parent then return s.Visual end
    local f=Instance.new("Folder") f.Name="WCE_StandStock" f.Parent=s.Part s.Visual=f
    return f
end
local function clear(s)
    if s.Visual then s.Visual:Destroy() s.Visual=nil end
    s.Piles={}
end
local function piece(parent,name,size,cf,color,shape)
    local p=Instance.new("Part") p.Name=name p.Size=size p.CFrame=cf p.Color=color
    p.Anchored=true p.CanCollide=false p.CanTouch=false p.CanQuery=false
    p.CastShadow=false p.Material=Enum.Material.SmoothPlastic
    if shape then p.Shape=shape end
    p.Parent=parent return p
end
local function tint(id)
    local h=0 for i=1,#id do h=(h*31+string.byte(id,i))%359 end
    return Color3.fromHSV(h/359,0.57,0.89)
end
-- Only the real imported art is shown. No generic size normalization or
-- procedural replacement models for products. Clothing is folded separately.
local permittedVisual={Model=true,Folder=true,Part=true,MeshPart=true,UnionOperation=true,
    WedgePart=true,CornerWedgePart=true,TrussPart=true,SpecialMesh=true,FileMesh=true,BlockMesh=true,CylinderMesh=true,Decal=true,Texture=true,SurfaceAppearance=true,Attachment=true,Bone=true}
local function displaySource(id,item,requiredId)
    local shared=RS:FindFirstChild("WCE")
    local assets=shared and shared:FindFirstChild("Assets")
    local displays=assets and assets:FindFirstChild("StandDisplays")
    local source=displays and (displays:FindFirstChild(id) or (not requiredId and item.Template and displays:FindFirstChild(item.Template)))
    if not source or not source.Archivable or not (source:IsA("BasePart") or source:IsA("Model")) then return nil end
    if requiredId and (source:GetAttribute("WCE_SourceAssetId")~=requiredId or source:GetAttribute("WCE_AssetRevision")~=2) then return nil end
    return source
end
local function sample(source,id,item,requiredId)
    local clone=source:Clone()
    if not clone then return nil end
    local wrapper=Instance.new("Model") wrapper.Name=id
    local ok,size=pcall(function()
        for _,o in ipairs(clone:GetDescendants()) do if not permittedVisual[o.ClassName] then o:Destroy() end end
        assert(permittedVisual[clone.ClassName])
        clone.Parent=wrapper
        local count=0
        for _,o in ipairs(wrapper:GetDescendants()) do
            if o:IsA("BasePart") then
                count+=1 o.Anchored=true o.CanCollide=false o.CanTouch=false
                o.CanQuery=item.GearKind~=nil and o.Transparency<1
                o.CastShadow=false
            end
        end
        assert(count>=1 and count<=(requiredId and 128 or 64))
        -- Measure in the source's authored frame. Weapon kit displays already
        -- lie lengthwise; non-kit weapons/fish may be standing vertically.
        wrapper.WorldPivot=source:GetPivot()
        local box,dim=wrapper:GetBoundingBox()
        if (item.GearKind=="Sword" or item.GearKind=="Polearm" or item.GearKind=="Gun" or item.GearKind=="Fish" or item.GearKind=="Magic") and not item.LongDisplay then
            local axes={{Vector3.new(1,0,0),dim.X},{Vector3.new(0,1,0),dim.Y},{Vector3.new(0,0,1),dim.Z}}
            table.sort(axes,function(a,b) return a[2]>b[2] end)
            if item.GearKind=="Magic" then
                -- Stand staffs upright, using their true dimensions. Bake the
                -- orientation into the cloned geometry before measuring again.
                wrapper.WorldPivot=box*CFrame.fromMatrix(Vector3.new(0,0,0),axes[2][1],axes[1][1])
                wrapper:PivotTo(CFrame.new())
            else
                wrapper.WorldPivot=box*CFrame.fromMatrix(Vector3.new(0,0,0),axes[1][1],axes[3][1])
            end
            box,dim=wrapper:GetBoundingBox()
        end
        local x,z=source:GetAttribute("WCE_DisplayX"),source:GetAttribute("WCE_DisplayZ")
        if item.LongDisplay then
            dim=Vector3.new(math.max(dim.X,type(x)=="number" and x or 0),dim.Y,math.max(dim.Z,type(z)=="number" and z or 0))
        end
        assert(dim.X>0 and dim.Z>0 and dim.Y>0)
        return dim
    end)
    if not ok then wrapper:Destroy() if clone.Parent==nil then clone:Destroy() end return nil end
    return wrapper,size
end
-- No model scaling. Place measured rectangular footprints in actual table
-- bounds, trying lengthwise, crosswise and diagonal orientations. First
-- priority: one of each type; additional copies are shown only if room remains.
function P.pack(width,depth,requests,obstacles)
    local placed,out={},{}
    for _,obstacle in ipairs(obstacles or {}) do placed[#placed+1]=obstacle end
    local margin,gap=.04,.07
    local left,right=-width/2+margin,width/2-margin
    local front,back=-depth/2+margin,depth/2-margin
    local sorted={}
    for i,req in ipairs(requests) do sorted[i]=req end
    table.sort(sorted,function(a,b)
        if a.Copy~=b.Copy then return a.Copy<b.Copy end
        local al,bl=math.max(a.X,a.Z),math.max(b.X,b.Z)
        if al~=bl then return al>bl end
        return a.Id<b.Id
    end)
    for _,req in ipairs(sorted) do
        local best
        for order,deg in ipairs({0,90,15,-15,30,-30,45,-45,60,-60,75,-75}) do
            -- Folded clothing stays square. Diagonal AABB is conservative.
            if req.Classic and deg~=0 then break end
            local rad=math.rad(deg)
            local co,si=math.abs(math.cos(rad)),math.abs(math.sin(rad))
            local w,d=co*req.X+si*req.Z,si*req.X+co*req.Z
            if w<=right-left+.0001 and d<=back-front+.0001 then
                local xs,zs,xSeen,zSeen={},{},{},{}
                local function candidate(list,seen,value,lo,hi)
                    if value<lo-.0001 or value>hi+.0001 then return end
                    local key=math.floor(value*10000+.5)
                    if not seen[key] then seen[key]=true table.insert(list,value) end
                end
                local function px(v) candidate(xs,xSeen,v,left,right-w) end
                local function pz(v) candidate(zs,zSeen,v,front,back-d) end
                px(left) px(right-w) pz(front) pz(back-d)
                for _,p in ipairs(placed) do px(p.X+p.W+gap) px(p.X-w-gap) pz(p.Z+p.D+gap) pz(p.Z-d-gap) end
                if req.Side then px(req.Side<0 and -w-gap/2 or gap/2) end
                for _,x in ipairs(xs) do for _,z in ipairs(zs) do
                    if x>=left-.0001 and z>=front-.0001 and x+w<=right+.0001 and z+d<=back+.0001 then
                        local free=true
                        for _,p in ipairs(placed) do
                            if x<p.X+p.W+gap-.0001 and x+w>p.X-gap+.0001 and z<p.Z+p.D+gap-.0001 and z+d>p.Z-gap+.0001 then free=false break end
                        end
                        if free then
                            local cx,cz=x+w/2,z+d/2
                            local split=req.Side and (req.Side<0 and math.max(0,x+w) or math.max(0,-x)) or 0
                            local score=split*100+order*.5+(z-front)*.12+(x-left)*.01
                            if not best or score<best.Score then best={X=x,Z=z,W=w,D=d,Angle=rad,CenterX=cx,CenterZ=cz,Score=score} end
                        end
                    end
                end end
            end
            if best and ((best.Score<1 and order==1) or order==2) then break end
        end
        if best then
            table.insert(placed,best)
            out[req.Id]=out[req.Id] or {}
            out[req.Id][req.Copy]=best
        end
    end
    return out
end
-- Prefer whole-model clearance. If the real ornamental heads are wider
-- than the table, only the first example of each staff uses a narrower
-- standing rack footprint. No art is shrunk; ornamental tips can overhang.
function P.staffPack(width,depth,requests,obstacles)
    local full=P.pack(width,depth,requests,obstacles)
    local function count(layout)
        local staff,other=0,0
        for _,r in ipairs(requests) do
            if r.Copy==1 and layout[r.Id] and layout[r.Id][1] then
                if r.Staff then staff+=1 else other+=1 end
            end
        end
        return staff,other
    end
    local first,other=count(full)
    local target=0
    for _,r in ipairs(requests) do if r.Staff and r.Copy==1 then target+=1 end end
    if first==target then return full end
    local compact={}
    for _,r in ipairs(requests) do
        if not r.Staff then compact[#compact+1]=r
        elseif r.Copy==1 then
            compact[#compact+1]={Id=r.Id,Copy=1,X=math.min(r.X,1.05),Z=math.min(r.Z,1.05),Side=r.Side,Staff=true}
        end
    end
    local alternate=P.pack(width,depth,compact,obstacles)
    local improved,remaining=count(alternate)
    if improved>first and remaining>=other then return alternate end
    return full
end

-- Roblox classic 585x559 template coordinates. Only one image GUI per pile.
-- The top piece moves down with each unit sold; no duplicate GUI per unit.
local function foldedColor(id,item)
    local c=item.FoldColor
    if type(c)=="table" and type(c[1])=="number" and type(c[2])=="number" and type(c[3])=="number" then
        return Color3.fromRGB(math.clamp(c[1],0,255),math.clamp(c[2],0,255),math.clamp(c[3],0,255))
    end
    return tint(id)
end
local function topArt(ctx,item)
    local source=ctx.clothing and ctx.clothing:template(item)
    local tex=source and (item.WearSlot=="Shirt" and source.ShirtTemplate or source.PantsTemplate)
    if not tex or tex=="" then return nil end
    local gui=Instance.new("SurfaceGui")
    gui.Name="FoldedTexture" gui.Face=Enum.NormalId.Top gui.AlwaysOnTop=false
    gui.LightInfluence=0.3 gui.MaxDistance=65
    gui.SizingMode=Enum.SurfaceGuiSizingMode.FixedSize gui.CanvasSize=Vector2.new(128,128)
    local function image(x,y,w,h,left,width)
        local label=Instance.new("ImageLabel")
        label.Name="Fabric" label.BackgroundTransparency=1 label.BorderSizePixel=0
        label.Position=UDim2.fromScale(left,0) label.Size=UDim2.fromScale(width,1)
        label.Image=tex label.ImageRectOffset=Vector2.new(x,y) label.ImageRectSize=Vector2.new(w,h)
        label.Parent=gui
    end
    if item.WearSlot=="Shirt" then image(231,74,128,128,0,1)
    else
        -- Upper 64 pixels of each FRONT leg. Excludes the foot/lower-leg area.
        image(217,355,64,64,0,0.5) image(308,355,64,64,0.5,0.5)
    end
    return gui,tex
end
P.foldedColor=foldedColor
P.topArt=topArt
local function prepareLayout(ctx,s,entries,categories)
    local requests,models={},{}
    local usesMagic=false
    local sides={}
    if s.Large then for index,cat in ipairs(categories) do sides[cat]=index==1 and -1 or 1 end end
    for _,e in ipairs(entries) do
        local id,item=e.Id,e.Item
        local classic=item.WearSlot=="Shirt" or item.WearSlot=="Pants"
        local side=sides[Rules.category(item)]
        if classic then
            table.insert(requests,{Id=id,Copy=1,X=2,Z=2,Classic=true,Side=side})
        else
            local required=ctx.assetId and ctx.assetId(item)
            local src=displaySource(id,item,required)
            local m,dim
            if src then m,dim=sample(src,id,item,required) end
            if m then
                models[id]=m
                if item.GearKind=="Magic" then usesMagic=true end
                -- Reserve stable sample slots for quantities that may fluctuate.
                for n=1,math.clamp(item.DisplayLimit or 3,1,3) do
                    table.insert(requests,{Id=id,Copy=n,X=dim.X,Z=dim.Z,Side=side,Staff=item.GearKind=="Magic"})
                end
            end
        end
    end
    s.DisplayCF,s.DisplayWidth,s.DisplayDepth=s.DefaultDisplayCF,s.DefaultDisplayWidth,s.DefaultDisplayDepth
    if usesMagic and s.FullDisplayCF then
        -- Reserve the actual sign footprint rather than an entire strip of table.
        s.DisplayCF,s.DisplayWidth,s.DisplayDepth=s.FullDisplayCF,s.FullDisplayWidth,s.FullDisplayDepth
        local obstacles={}
        if s.SignCF then
            local rel=s.DisplayCF:ToObjectSpace(s.SignCF)
            local w=math.abs(rel.RightVector.X)*1.66+math.abs(rel.LookVector.X)*.76
            local d=math.abs(rel.RightVector.Z)*1.66+math.abs(rel.LookVector.Z)*.76
            obstacles[1]={X=rel.X-w/2,Z=rel.Z-d/2,W=w,D=d}
        end
        s.Placements=P.staffPack(s.DisplayWidth,s.DisplayDepth,requests,obstacles)
    else s.Placements=P.pack(s.DisplayWidth,s.DisplayDepth,requests) end
    -- Templates live under an unparented Folder, not Workspace or the table.
    s.DisplayTemplates=Instance.new("Folder")
    for id,m in pairs(models) do m.Name=id m.Parent=s.DisplayTemplates end
end
local function stamp(unit,s,id)
    unit:SetAttribute("WCE_DisplayItem",id)
    unit:SetAttribute("WCE_DisplayOwner",s.Owner.UserId)
    unit:SetAttribute("WCE_DisplayStand",s.Id)
    unit:SetAttribute("WCE_DisplayRental",s.RentalSerial or 0)
end
local function visualStock(ctx,s,entries)
    if not s.DisplayCF then return 0,0 end
    local keyparts={tostring(s.Owner and s.Owner.UserId or 0),tostring(s.RentalSerial or 0)}
    local categories=Rules.order(ctx.config,s)
    if s.Large then for _,cat in ipairs(categories) do table.insert(keyparts,"category:"..cat) end end
    for _,e in ipairs(entries) do
        table.insert(keyparts,e.Id)
    end
    local key=table.concat(keyparts,"|")
    if s.SampleKey~=key or not s.Visual or not s.Visual.Parent then
        clear(s)
        if s.DisplayTemplates then s.DisplayTemplates:Destroy() s.DisplayTemplates=nil end
        s.Placements=nil s.SampleKey=key
    end
    if #entries==0 then return 0,0 end
    local folder=displayFolder(s)
    s.Piles=s.Piles or {}
    if not s.Placements then prepareLayout(ctx,s,entries,categories) end
    local visible,merch=0,0
    for _,e in ipairs(entries) do
        local id,item=e.Id,e.Item
        local placements=s.Placements[id]
        local pile=s.Piles[id]
        if not pile then pile={Units={}} s.Piles[id]=pile end
        local classic=item.WearSlot=="Shirt" or item.WearSlot=="Pants"
        if classic and placements and placements[1] then
            local pos=placements[1]
            local cf=s.DisplayCF*CFrame.new(pos.CenterX,0,pos.CenterZ)
            local count=math.min(e.Qty,ctx.config.Booth.MaxVisiblePerPile or 16)
            local source=ctx.clothing and ctx.clothing:template(item)
            local tex=source and (item.WearSlot=="Shirt" and source.ShirtTemplate or source.PantsTemplate)
            if pile.Gui and (pile.Texture~=tex or #pile.Units>count) then pile.Gui:Destroy() pile.Gui=nil end
            for j=#pile.Units,count+1,-1 do pile.Units[j]:Destroy() pile.Units[j]=nil end
            local color=foldedColor(id,item)
            for j=#pile.Units+1,count do
                local layerColor=j%2==0 and color:Lerp(Color3.new(0,0,0),0.08) or color
                pile.Units[j]=piece(folder,"Folded_"..id.."_"..j,Vector3.new(2,0.2,2),cf*CFrame.new(0,0.1+(j-1)*0.208,0),layerColor)
            end
            if not pile.Gui and tex then pile.Gui,pile.Texture=topArt(ctx,item) end
            if pile.Gui then pile.Gui.Parent=pile.Units[count] end
            visible+=count
        elseif not classic then
            local template=s.DisplayTemplates and s.DisplayTemplates:FindFirstChild(id)
            local count=0
            if template and placements then
                for j=1,math.min(e.Qty,math.clamp(item.DisplayLimit or 3,1,3)) do
                    if not placements[j] then break end
                    count=j
                end
            end
            for j=#pile.Units,count+1,-1 do pile.Units[j]:Destroy() pile.Units[j]=nil end
            for j=#pile.Units+1,count do
                local pos=placements[j]
                local unit=template:Clone() unit.Name="Display_"..id.."_"..j
                local box,dim=unit:GetBoundingBox()
                local cf=s.DisplayCF*CFrame.new(pos.CenterX,dim.Y/2+.025,pos.CenterZ)*CFrame.Angles(0,pos.Angle,0)
                unit:PivotTo(cf*box:ToObjectSpace(unit:GetPivot()))
                stamp(unit,s,id)
                unit.Parent=folder pile.Units[j]=unit
            end
            merch+=#pile.Units
        end
    end
    return visible,merch
end

-- Pure state/snapshot logic; "display stock" means listed real stock, not the
-- stricter NPC eligibility count. Player-only merchandise can still be displayed.
function P.available(ctx,p,data,id)
    local n=data and (data.Inventory[id] or 0) or 0
    return math.max(0,n)
end
function P.snapshot(ctx,s)
    local result={Count=0,Types=0,Entries={},Key="vacant"}
    if not s.Owner then return result end
    local data=ctx.profiles:get(s.Owner)
    result.Key="owner:"..tostring(s.Owner.UserId or s.Owner.DisplayName or s.Owner)
    local ids={}
    for id in pairs(s.Listings) do table.insert(ids,id) end
    table.sort(ids)
    for _,id in ipairs(ids) do
        local item=ctx.config.Items[id]
        local qty=P.available(ctx,s.Owner,data,id)
        local price=s.Listings[id]
        if item and (not ctx.assetReady or ctx.assetReady(item)) and qty>0 and U.integer(price,1,ctx.config.Booth.MaxPrice) then
            table.insert(result.Entries,{Id=id,Item=item,Qty=qty,Price=price})
            result.Count+=qty result.Types+=1
        end
        result.Key=result.Key.."|"..id..":"..tostring(qty)..":"..tostring(price)
    end
    return result
end
function P.refresh(ctx,s)
    if not s.Prompt or not s.Part:IsDescendantOf(workspace) then return false end
    local snapshot=P.snapshot(ctx,s)
    -- Recheck readiness too: asynchronous apparel loading can finish while the
    -- inventory is unchanged, and the actual fabric should then appear.
    local ready={}
    for _,e in ipairs(snapshot.Entries) do
        if e.Item.WearSlot=="Shirt" or e.Item.WearSlot=="Pants" then
            local template=ctx.clothing and ctx.clothing:template(e.Item)
            table.insert(ready,template and (e.Item.WearSlot=="Shirt" and template.ShirtTemplate or template.PantsTemplate) or "-")
        end
    end
    local displayKey=snapshot.Key..table.concat(ready,"|")
    if s.DisplayKey==displayKey then return false end
    if s.Owner then ensureSign(ctx,s)
    elseif s.Sign then s.Sign:Destroy() s.Sign=nil s.SignLabels=nil end
    -- Ownership / stock messages update on every relevant change, samples only
    -- rebuild when the represented SKU set changes (not for each sale).
    local title=s.Owner and s.Owner.DisplayName or "Available"
    local status
    if not s.Owner then status="Free to claim"
    elseif snapshot.Count>0 then status="Open"
    elseif next(s.Listings) then status="Sold out"
    else status="Setting up" end
    for _,labels in ipairs(s.SignLabels or {}) do setText(labels.Title,title) setText(labels.Status,status) end
    local fee=Rules.fee(ctx.config,s)
    s.Prompt.ActionText=s.Owner and "Browse stand" or (s.Large and "Rent large stand ($"..fee..")" or "Claim free stand")
    s.Prompt.ObjectText=s.Owner and (title.."'s stand") or (s.Large and "Large stand • Two categories" or "Available stand")
    s.Part:SetAttribute("WCE_DisplayStockUnits",snapshot.Count)
    s.Part:SetAttribute("WCE_StandOpen",s.Owner~=nil)
    s.Part:SetAttribute("WCE_StandOwnerId",s.Owner and s.Owner.UserId or nil)
    local visible,merch=visualStock(ctx,s,snapshot.Entries)
    local garments=0
    for _,e in ipairs(snapshot.Entries) do
        if e.Item.WearSlot=="Shirt" or e.Item.WearSlot=="Pants" then garments+=e.Qty end
    end
    s.Part:SetAttribute("WCE_VisibleGarmentUnits",visible)
    s.Part:SetAttribute("WCE_VisibleMerchUnits",merch or 0)
    s.Part:SetAttribute("WCE_GarmentOverflow",math.max(0,garments-visible))
    s.Part:SetAttribute("WCE_DisplayOverflow",math.max(0,snapshot.Count-visible-(merch or 0)))
    s.DisplayKey=displayKey
    return true
end
return P