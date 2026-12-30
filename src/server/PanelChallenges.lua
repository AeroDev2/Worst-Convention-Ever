-- v1.1.15 | Server-owned demonstrations, never a client-reported score.
local U=require(script.Parent.Util)
local Art=require(script.Parent.MerchantArt)
local Anim=require(script.Parent.WeaponAnimations)
local Audio=require(script.Parent.EventAudio)
local Dummy=require(script.Parent.PanelDummy)
local C={}
local V=Vector3.new
local combat={Duel="Sword",Laser="Laser",Magic="Magic",Fish="Fish",Spray="Spray",Grenade="Grenade",Toy="Toy"}
local tasks={
    Fashion={
        {"An attendee needs headwear that stays out of their eyes. Choose the fitting.","Check the fit","Cover both eyes","Glue it down"},
        {"Your customer needs to see while walking the convention.","Clear their field of view","Block their vision","Cover the exit signs"},
        {"Final inspection: the outfit must allow the attendee to move.","Check the range of movement","Weld both arms together","Attach it to the floor"},
    },
    Potion={
        {"The attendee is injured. Choose the right potion.","Healing","Growth","Shrink"},
        {"The attendee needs to fit under a tiny doorway.","Shrink","Growth","Healing"},
        {"The attendee wants to look enormous in the group photo.","Growth","Healing","Shrink"},
    },
    Furnish={
        {"The customer wants a floor lamp. Where should you put it?","On a clear patch of floor","Across the doorway","On the ceiling"},
        {"A guest needs a place to sit.","Chair, with room to approach","Chair blocking the entrance","Lamp on the chair"},
        {"A poster needs somewhere to go.","Clear wall space","Over the light switch","Flat on a walking path"},
    }
}
local function root(panel) return U.root(panel.Host) end
local function color(part,c) part.Color=c end
local function floor(panel,from,offset)
    local stage=panel.Stage
    local candidate=from+offset
    local params=RaycastParams.new() params.FilterType=Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances={panel.Character,stage.Model} params.RespectCanCollide=true
    local hit=workspace:Raycast(candidate+V(0,4,0),V(0,-10,0),params)
    if not hit or hit.Normal.Y<.65 then return end
    local feet=hit.Position+V(0,.1,0)
    if stage.Room and not U.inside(stage.Room,feet+V(0,2,0)) then return end
    if not U.isClear(from,feet+V(0,2.2,0),{panel.Character,stage.Model}) then return end
    return feet
end
local function spot(panel,distance)
    local playerRoot=root(panel) if not playerRoot then return end
    local look=playerRoot.CFrame.LookVector local right=playerRoot.CFrame.RightVector
    for _,off in ipairs({look*distance,right*distance,-right*distance,-look*distance,look*5,right*5,-right*5,-look*5}) do
        local point=floor(panel,playerRoot.Position,V(off.X,0,off.Z))
        if point then return point end
    end
end
local function marker(panel,point,walk)
    if not walk then
        local r=root(panel)
        if not r then return nil end
        local model,torso=Dummy.spawn(point,r.Position)
        if not model then return nil end
        panel.Challenge.Dummy=model panel.Challenge.Marker=torso
        return torso
    end
    local p=Instance.new("Part") p.Name="WCE_DemonstrationTarget"
    p.Size=V(4,.15,4)
    p.CFrame=CFrame.new(point+V(0,walk and .08 or 2.1,0))
    p.Anchored=true p.CanCollide=false p.CanTouch=false p.CanQuery=not walk
    p.Material=Enum.Material.Neon p.Color=Color3.fromRGB(80,240,150)
    p.Parent=workspace
    panel.Challenge.Marker=p
    return p
end
local function gear(self,panel,kind)
    local ids={}
    for id,item in pairs(self.ctx.config.Items) do
        if item.GearKind==kind and (not self.ctx.assetReady or self.ctx.assetReady(item)) then ids[#ids+1]=id end
    end
    table.sort(ids)
    for _,id in ipairs(ids) do
        local item=self.ctx.config.Items[id]
        local tool=Art.tool(item.Template)
        if tool then
            tool.Name="DEMO • "..item.Name tool:SetAttribute("WCE_PanelDemo",true)
            tool:SetAttribute("WCE_WeaponKind",kind)
            tool.ToolTip="Loaned for this demonstration only"
            local h=panel.Character:FindFirstChildOfClass("Humanoid")
            local bag=panel.Host:FindFirstChildOfClass("Backpack")
            if not h or not bag then tool:Destroy() return end
            local ch=panel.Challenge
            ch.Tool=tool ch.Item=item ch.Animation={Model=tool,Id=id,Character=panel.Character}
            h:UnequipTools()
            tool.Parent=bag h:EquipTool(tool)
            Anim.load(self.ctx,ch.Animation,item,h)
            if kind=="Coil" and self.ctx.gear and self.ctx.gear.actions then
                ch.CoilRecord={Player=panel.Host}
                self.ctx.gear.actions:coil(ch.CoilRecord,item)
            end
            return true
        end
    end
end
function C.clean(self,panel)
    local ch=panel.Challenge if not ch then return end
    panel.Challenge=nil
    if ch.Animation then Anim.clear(ch.Animation) end
    if ch.Tool then ch.Tool:Destroy() end
    if ch.Dummy then ch.Dummy:Destroy() elseif ch.Marker then ch.Marker:Destroy() end
    if ch.Accessory then ch.Accessory:Destroy() end
    if ch.Highlight then ch.Highlight:Destroy() end
    if ch.CoilRecord and self.ctx.gear then self.ctx.gear.actions:coil(ch.CoilRecord,nil) end
    if ch.Volunteer then
        ch.Volunteer.PracticeGoal=nil
        ch.Volunteer.PracticePanel=nil
    end
end
local function volunteer(panel)
    for r in pairs(panel.NPCs) do
        if r.Panel==panel and r.PanelArrived and r.Model and r.Model.Parent and r.Hum.Health>0 and r.Root
            and not U.isDown(r.Model) and (not panel.Stage.Room or U.inside(panel.Stage.Room,r.Root.Position)) then return r end
    end
end
local function choose(self,panel,kind)
    local choices=tasks[kind][panel.Round] or tasks[kind][1]
    local correct=choices[2] local options={choices[2],choices[3],choices[4]}
    for i=#options,2,-1 do local j=self.rng:NextInteger(1,i) options[i],options[j]=options[j],options[i] end
    return choices[1],options,table.find(options,correct)
end
function C.begin(self,panel)
    C.clean(self,panel)
    local kind=panel.Topic.Challenge
    local ch={Kind=kind,Progress=0,Goal=1,Next=0}
    panel.Challenge=ch
    local mode,prompt,choices
    local weapon=combat[kind]
    if weapon then
        if not gear(self,panel,weapon) then return nil,"No usable demonstration equipment has been imported for this category." end
        mode="World" ch.Goal=panel.Round==1 and 1 or 2
        local r=panel.Round>1 and (kind=="Duel" or kind=="Laser" or kind=="Magic") and volunteer(panel)
        if r then
            ch.Volunteer=r
            local close=spot(panel,kind=="Duel" and 5 or 10)
            if close then r.PracticePanel=panel r.PracticeGoal=close+V(0,2,0) end
            ch.Highlight=Instance.new("Highlight") ch.Highlight.FillTransparency=.75 ch.Highlight.OutlineColor=Color3.fromRGB(80,240,150)
            ch.Highlight.Adornee=r.Model ch.Highlight.Parent=r.Model
            ch.NextCounter=os.clock()+3
            prompt=kind=="Duel" and "Spar with the volunteer: land two swings. Back away when the outline turns orange. No real damage." or "Aim at the highlighted volunteer and demonstrate two shots. No real damage."
        else
            local point=spot(panel,kind=="Duel" and 5 or 11)
            if not point then return nil,"No clear demonstration space. Move toward the middle of the room." end
            if not marker(panel,point,false) then return nil,"White R6 practice dummy unavailable. Run WorldSetup.panelDummy() in Edit mode." end
            prompt=({Duel="Approach the white training dummy and swing at it.",Laser="Aim at the white practice dummy and fire.",Magic="Cast at the white practice dummy.",Fish="Aim and demonstrate a fish throw at the target.",Spray="Approach and spray the practice dummy.",Grenade="Aim and demonstrate a safe practice throw.",Toy="Demonstrate the toy at the marked play area."})[kind]
        end
    elseif kind=="Coil" or kind=="Pet" or kind=="Fashion" and panel.Round>=2 then
        mode="Walk" ch.Goal=kind=="Coil" and 3 or 2
        if kind=="Coil" and not gear(self,panel,"Coil") then return nil,"No usable coil is available for this demonstration." end
        if kind=="Fashion" then
            local hum=panel.Character:FindFirstChildOfClass("Humanoid")
            for _,item in pairs(self.ctx.config.Items) do
                if item.WearSlot=="Hat" and (not panel.PermitId or item.Permit==panel.PermitId) and (not self.ctx.assetReady or self.ctx.assetReady(item)) then
                    local template=self.ctx.avatar and self.ctx.avatar:template(item,"Hat",panel.Character)
                    if template and hum then
                        local accessory=template:Clone() accessory.Name="WCE_FittingLoaner"
                        local ok=pcall(hum.AddAccessory,hum,accessory)
                        if ok and accessory.Parent==panel.Character then ch.Accessory=accessory break else accessory:Destroy() end
                    end
                end
            end
        end
        local point=spot(panel,kind=="Coil" and 12 or 8)
        if not point then return nil,"No clear walking demonstration space." end
        marker(panel,point,true)
        prompt=kind=="Coil" and "Keep the loaned coil equipped and run through the green checkpoints." or kind=="Pet" and "Walk to each green marker to demonstrate a safe convention route." or "Walk the runway in the demonstration fitting. Reach each green checkpoint."
    elseif kind=="Fold" then
        mode="Timing" ch.Period=2.4 ch.StartAt=workspace:GetServerTimeNow()+.6
        ch.WindowStart=.38 ch.WindowEnd=.72
        prompt="Press Fold when the indicator is inside the green zone."
    elseif tasks[kind] then
        mode="Choice" prompt,choices,ch.Correct=choose(self,panel,kind)
    else return nil,"Unknown challenge: "..tostring(kind) end
    ch.Mode=mode
    return {Mode=mode,Prompt=prompt,Choices=choices,Goal=ch.Goal,Progress=0,Period=ch.Period,StartAt=ch.StartAt,WindowStart=ch.WindowStart,WindowEnd=ch.WindowEnd}
end
local function advance(self,panel)
    local ch=panel.Challenge ch.Progress+=1
    self.ctx:send(panel.Host,"PanelProgress",{Id=panel.Id,Round=panel.Round,Progress=ch.Progress,Goal=ch.Goal})
    if ch.Progress>=ch.Goal then self:result(panel,true) return true end
end
function C.answer(self,panel,answer,now)
    local ch=panel.Challenge
    if not ch then return end
    if ch.Mode=="Choice" and U.integer(answer,1,3) then return answer==ch.Correct end
    if ch.Mode=="Timing" and answer==1 and now>=ch.StartAt then
        local phase=((now-ch.StartAt)%ch.Period)/ch.Period
        return phase>=ch.WindowStart-.06 and phase<=ch.WindowEnd+.06
    end
end
function C.use(self,panel,point)
    local ch=panel.Challenge local r=root(panel)
    if not ch or ch.Mode~="World" or not r or not ch.Tool or ch.Tool.Parent~=panel.Character or os.clock()<ch.Next
        or typeof(point)~="Vector3" or point.X~=point.X or point.Y~=point.Y or point.Z~=point.Z or point.Magnitude>1000000 then return end
    local target=ch.Volunteer and ch.Volunteer.Root or ch.Marker
    if not target or not target.Parent then return end
    local origin=r.Position+V(0,.2,0)
    local delta=target.Position-origin local aim=point-origin
    if aim.Magnitude<.01 or delta.Magnitude<.01 then return end
    local close=ch.Kind=="Duel" or ch.Kind=="Spray"
    local reach=close and 7 or 28
    ch.Next=os.clock()+.65
    Anim.play(ch.Animation)
    -- Real equipment visuals using the existing trusted projectile controllers;
    -- these practice releases can never damage another attendee.
    local g=self.ctx.gear
    if g and (ch.Kind=="Laser" or ch.Kind=="Magic") and g.bolts then
        g.bolts:shoot(ch.Kind=="Magic" and ch.Item.Spell or "Laser",origin,aim.Unit,panel.Character,panel.Host,nil,true,point)
    elseif g and ch.Kind=="Fish" then
        g:launchFish({Player=panel.Host},ch.Animation,r,aim.Unit,nil,true)
    elseif g and g.actions and (ch.Kind=="Grenade" or ch.Kind=="Toy") then
        g.actions:throw(ch.Animation,ch.Item,r,point,nil,panel.Host,true)
    end
    Audio.play(self.ctx,close and (ch.Kind=="Spray" and "Spray" or "Sword") or (ch.Kind=="Laser" or ch.Kind=="Magic") and "Laser" or "Fish",r,1)
    local excluded={panel.Character,target,panel.Stage.Model}
    if ch.Volunteer then table.insert(excluded,ch.Volunteer.Model) elseif ch.Dummy then table.insert(excluded,ch.Dummy) end
    local aligned=(close and r.CFrame.LookVector:Dot(delta.Unit)>.05) or (not close and (aim.Unit:Dot(delta.Unit)>.96 or (point-target.Position).Magnitude<=3))
    if delta.Magnitude<=reach and aligned and U.isClear(origin,target.Position,excluded) then
        if ch.Dummy then
            local flash=Instance.new("Highlight")
            flash.Adornee=ch.Dummy flash.FillTransparency=1 flash.OutlineColor=Color3.fromRGB(90,235,150)
            flash.Parent=ch.Dummy
            game:GetService("Debris"):AddItem(flash,.25)
        end
        if not advance(self,panel) and ch.Volunteer then
            local nextSpot=spot(panel,ch.Kind=="Duel" and 5 or 10)
            if nextSpot then ch.Volunteer.PracticeGoal=nextSpot+V(0,2,0) end
        end
    end
end
function C.tick(self,panel)
    local ch=panel.Challenge local r=root(panel)
    if not ch or not r then return end
    if ch.Volunteer and (not ch.Volunteer.Model.Parent or ch.Volunteer.Hum.Health<=0 or ch.Volunteer.Panel~=panel or U.isDown(ch.Volunteer.Model)) then
        if ch.Highlight then ch.Highlight:Destroy() ch.Highlight=nil end
        ch.Volunteer.PracticeGoal=nil ch.Volunteer.PracticePanel=nil ch.Volunteer=nil
        local point=spot(panel,6)
        if not point or not marker(panel,point,false) then self:finish(panel,false,"Practice volunteer unavailable.",false,true) end
    elseif ch.Volunteer and ch.Kind=="Duel" then
        local n=ch.Volunteer local now=os.clock()
        local distance=(n.Root.Position-r.Position).Magnitude
        if ch.CounterAt and now>=ch.CounterAt then
            ch.CounterAt=nil ch.Highlight.OutlineColor=Color3.fromRGB(80,240,150)
            if distance<=4.8 and U.isClear(n.Root.Position,r.Position,{n.Model,panel.Character}) then
                ch.CounterHits=(ch.CounterHits or 0)+1
                if self.ctx.punch then self.ctx.punch:react(panel.Character) end
                self.ctx:notice(panel.Host,"Practice counter! Step away from orange outlines.")
                if ch.CounterHits>=2 then self:result(panel,false) return end
            end
        elseif not ch.CounterAt and now>=(ch.NextCounter or 0) and distance<=7 then
            ch.NextCounter=now+3.4 ch.CounterAt=now+1.15
            ch.Highlight.OutlineColor=Color3.fromRGB(255,150,60)
            if self.ctx.punch and self.ctx.punch.anim then self.ctx.punch.anim:play(n.Model,"Punch") end
        end
    elseif ch.Mode=="Walk" and ch.Marker and (r.Position-ch.Marker.Position).Magnitude<4.3
        and (not ch.Tool or ch.Tool.Parent==panel.Character) then
        if not advance(self,panel) then
            local point=spot(panel,ch.Kind=="Coil" and 12 or 8)
            if point and (point-r.Position).Magnitude>4.7 then ch.Marker.Position=point+V(0,.08,0) else self:finish(panel,false,"No clear checkpoint.",false,true) end
        end
    end
end
return C
