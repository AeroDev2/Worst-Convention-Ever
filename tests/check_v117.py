"""Offline syntax and deterministic behavior checks. Uses Linux liblua5.4.
The Lua proxy lowers the subset of Luau syntax in WCE; no Roblox simulation.
Run python3 tests/check_v117.py in the repository checkout.
"""
from pathlib import Path
import ctypes as C
import ctypes.util
import json
import re

ROOT = Path(__file__).resolve().parents[1]
lib=C.CDLL(ctypes.util.find_library("lua5.4") or "liblua5.4.so.0")
lib.luaL_newstate.restype=C.c_void_p
lib.luaL_openlibs.argtypes=[C.c_void_p]
lib.luaL_loadstring.argtypes=[C.c_void_p,C.c_char_p];lib.luaL_loadstring.restype=C.c_int
lib.lua_pcallk.argtypes=[C.c_void_p,C.c_int,C.c_int,C.c_int64,C.c_int64,C.c_void_p];lib.lua_pcallk.restype=C.c_int
lib.lua_tolstring.argtypes=[C.c_void_p,C.c_int,C.c_void_p];lib.lua_tolstring.restype=C.c_char_p
lib.lua_settop.argtypes=[C.c_void_p,C.c_int];lib.lua_close.argtypes=[C.c_void_p]
st=lib.luaL_newstate();lib.luaL_openlibs(st)
def lower(s):
    lhs=r"\b[A-Za-z_]\w*(?:\.[A-Za-z_]\w*|\[[^\]\n]+\])*"
    s=re.sub(r"("+lhs+r")\s*([+\-*/])=", lambda m:f"{m[1]} = {m[1]} {m[2]} ",s)
    return re.sub(r"\bcontinue\b","break",s)

def load(src,execute=True):
    err=lib.luaL_loadstring(st,src.encode())
    if err==0 and execute: err=lib.lua_pcallk(st,0,0,0,0,None)
    if err: raise RuntimeError(lib.lua_tolstring(st,-1,None).decode())
    lib.lua_settop(st,0)

def literal(s):
    delim="===="
    while "]"+delim+"]" in s: delim+="="
    return "["+delim+"["+s+"]"+delim+"]"

def module(name):
    return "assert(load("+literal(lower((ROOT/"src/server"/(name+".lua")).read_text()))+"))()"

files=sorted(ROOT.glob("src/*/*.lua"))
for file in files: load(lower(file.read_text()),False)
project=json.loads((ROOT/"default.project.json").read_text())
paths={}
def nodes(node,prefix=()):
    assert node["$ignoreUnknownInstances"] is True
    if "$path" in node: paths["/".join(prefix)]=ROOT/node["$path"]
    for name,child in node.items():
        if not name.startswith("$"): nodes(child,(*prefix,name))
nodes(project["tree"])
assert set(paths.values())==set(files)
assert {s.split("/")[0] for s in paths}=={"ReplicatedStorage","ServerScriptService","StarterPlayer"}
print(f"PASS: {len(files)} script syntax proxies, exact map-safe Rojo file mappings")

load(r'''
local R='''+module("RagdollRules")+r'''
local c={MinAirSeconds=.2,FallDistance=18,FallSpeed=38}
local s={}
assert(not R.sample(s,c,0,40,0,true,false))
assert(not R.sample(s,c,.1,39,-10,false,false))
assert(not R.sample(s,c,.2,34,-40,false,false))
assert(not R.sample(s,c,.3,26,-75,false,false))
assert(not R.sample(s,c,.4,19,-85,false,false)) -- qualifying BUT still midair
assert(R.qualified(s,c,.4,19,-85))
assert(not R.sample(s,c,.41,17,0,false,false)) -- impact zeroed speed; FloorMaterial delayed
assert(R.sample(s,c,.41,17,0,true,false)) -- same simulation-frame landing
assert(not R.sample(s,c,.42,17,0,true,false)) -- exactly once
local function fall(y,t,v,ground,except) return R.sample(s,c,t,y,v,ground,except) end
R.reset(s)
assert(not fall(40,1,-10,false,false))
assert(not fall(37,1.1,-20,false,false))
assert(not fall(35,1.3,-30,true,false)) -- short fall
R.reset(s)
assert(not fall(50,2,-45,false,false))
assert(not fall(45,2.1,-60,false,false))
assert(not fall(39,2.2,-75,false,true)) -- swim/climb/seat cancelled
assert(not fall(15,2.3,0,true,false))
R.reset(s)
assert(not fall(50,3,-45,false,false))
assert(not fall(5,3.1,0,true,false)) -- discontinuous teleport
print("PASS: severe fall triggers once at landing, retained impact speed, no in-air/short/teleport/excluded knockdown")
''')

load(r'''
math.clamp=function(v,a,b)return math.max(a,math.min(v,b))end
Vector3={new=function(x,y,z)
    local mt={}
    mt.__add=function(a,b)return Vector3.new(a.X+b.X,a.Y+b.Y,a.Z+b.Z)end
    mt.__sub=function(a,b)return Vector3.new(a.X-b.X,a.Y-b.Y,a.Z-b.Z)end
    mt.__div=function(a,b)return Vector3.new(a.X/b,a.Y/b,a.Z/b)end
    mt.__mul=function(a,b)return Vector3.new(a.X*b,a.Y*b,a.Z*b)end
    return setmetatable({X=x,Y=y,Z=z},mt)
end}
local V=Vector3.new
script={Parent={}}
game={GetService=function()return {}end}
require=function()return {}end
local P='''+module("PlatformSetup")+r'''
local stops=P.offsets(5,15)
assert(#stops==5 and stops[1]==0 and stops[2]==15 and stops[3]==30 and stops[4]==45 and stops[5]==60)
local Q='''+module("ElevatorQueue")+r'''
local q=Q.new()
assert(Q.add(q,"5",nil,5) and Q.add(q,"2",nil,5) and not Q.add(q,"5",nil,5))
assert(Q.pop(q)=="5" and Q.pop(q)=="2" and not Q.pop(q))
print("PASS: five elevator stops at 0/15/30/45/60, duplicate request rejection and FIFO")
local G='''+module("MerchGear")+r'''
local v=G.fishVelocity(V(0,2,0),V(22,2,0),.4,196.2)
assert(math.abs(v.X-55)<.001 and math.abs(v.Y-39.24)<.001)
assert(math.abs(2+v.Y*.4-196.2*.4*.4/2-2)<.001)
local a={Parent=true,Destroy=function(s)s.Parent=nil end}
local b={Parent=true,Destroy=function(s)s.Parent=nil end}
local c={Parent=true,Destroy=function(s)s.Parent=nil end}
local g=setmetatable({ctx={config={Gear={MaxFlyingFish=2}}},fish={}},G)
g.fish[a]={At=0,Expires=20,DamageUntil=1,Hit=true}
g.fish[b]={At=5,Expires=25,DamageUntil=6,Hit=false}
assert(g:fishCapacity(5) and not a.Parent and b.Parent)
g.fish[c]={At=5,Expires=25,DamageUntil=6,Hit=false}
assert(not g:fishCapacity(5.1) and b.Parent and c.Parent)
assert(g:fishCapacity(26) and not b.Parent and not c.Parent)
print("PASS: real ballistic velocity, capped lingering fish, oldest landed fish evicted, active throws preserved, expiry")
''')
load(r'''
local profiles={}
local player={UserId=11,Name="SoloAttendee"}
local other={UserId=12,Name="ReturningAttendee"}
local mockArt={render=function(board,rows,format)
    board.Result=rows
    board.Formatted=rows[1] and format(rows[1].Seconds) or ""
end}
script={Parent={Util="util",ArrivalData="arrival",TimeBoardArt="board"}}
require=function(name)
    if name=="arrival" then return {week=function()return 91 end} end
    if name=="board" then return mockArt end
    return {}
end
game={GetService=function()return {}end}
local B='''+module("Attendance")+r'''
local global={Kind="Global",Part={Parent=true},Rows={}}
local weekly={Kind="Weekly",Part={Parent=true},Rows={}}
local label={Parent=true,Text=""}
local localBoard={Kind="Local",Part={Parent=true},Label=label}
local b=setmetatable({live={[player]={Total=0}},boards={global,weekly,localBoard},
    cfg={PageSize=3},cache={},ctx={profiles={get=function(_,p)return profiles[p] end}}},B)
b:renderBoards()
assert(#global.Result==1 and global.Result[1].Id==11 and global.Result[1].Seconds==0)
assert(global.Formatted=="0h 00m 00s" and label.Text:find("SoloAttendee"))
profiles[player]={Attendance={Total=180,Week=91,WeekSeconds=100}}
profiles[other]={Attendance={Total=80,Week=90,WeekSeconds=80}}
b.live[other]={Total=80}
b.cache.Global={{Id=11,Name="Old",Seconds=150},{Id=13,Name="Historical",Seconds=240}}
b.cache.Week=90
b.cache.Weekly={{Id=13,Name="Historical",Seconds=240}}
b:renderBoards()
assert(#global.Result==3 and global.Result[1].Id==13 and global.Result[2].Id==11 and global.Result[2].Seconds==180)
assert(global.Result[2].Name=="SoloAttendee" and global.Result[3].Id==12)
assert(#weekly.Result==2 and weekly.Result[1].Id==11 and weekly.Result[1].Seconds==100 and weekly.Result[2].Seconds==0)
print("PASS: solo player visible immediately, live/cached global rank merge without duplicates, weekly rollover")
''')
load(r'''
-- Match the actual setup guard including the engine's possible self entry.
Vector3={new=function(x,y,z)return {X=x,Y=y,Z=z}end}
script={Parent={}}
require=function()return {}end
local P='''+module("PlatformSetup")+r'''
local function obj(name,class,parent,anchored)
    local o={Name=name,ClassName=class,Parent=parent,Anchored=anchored}
    function o:IsA(c)
        return self.ClassName==c or c=="BasePart" and self.ClassName=="Part"
            or c=="JointInstance" and (self.ClassName=="Weld" or self.ClassName=="Motor6D" or self.ClassName=="Snap")
    end
    function o:GetFullName() return self.Name end
    return o
end
local root=obj("ElevatorFloor","Part",nil,false)
local wall=obj("Wall","Part",nil,true)
local column=obj("Column","Part",nil,true)
local free=obj("UnanchoredProp","Part",nil,false)
local control=obj("WCE_ElevatorControl","Part",root,true)
local bounds=obj("WCE_ElevatorBounds","Part",root,true)
local weld=obj("OldWeld","Weld",wall) weld.Part0=root weld.Part1=wall weld.Enabled=true
local snap=obj("LegacySnap","Snap",column) snap.Part0=column snap.Part1=root snap.Enabled=true
local int=obj("ControlWeld","Weld",root) int.Part0=root int.Part1=control int.Enabled=true
local wallWeld=obj("UnrelatedWeld","Weld",wall) wallWeld.Part0=wall wallWeld.Part1=column wallWeld.Enabled=true
local motor=obj("UnsupportedMotor","Motor6D",root) motor.Part0=root motor.Part1=wall motor.Enabled=true
local freeWeld=obj("MovingArtWeld","Weld",root) freeWeld.Part0=free freeWeld.Part1=root freeWeld.Enabled=true
function root:GetConnectedParts(recursive)
    local list={root,control,bounds}
    if weld.Enabled then table.insert(list,wall) end
    if snap.Enabled then table.insert(list,column) end
    return list
end
function root:GetJoints() return {weld,int} end
local plan=P.connectionPlan(root,{weld,snap,int,wallWeld})
assert(#plan==2 and weld.Enabled and snap.Enabled) -- edit-mode planning makes no mutations
assert(not pcall(P.connectionPlan,root,{weld,snap,motor})) -- reject motor w/o deleting first weld
assert(weld.Enabled and motor.Enabled and snap.Enabled)
assert(not pcall(P.connectionPlan,root,{weld,snap,freeWeld})) -- moving artwork isn't static
assert(freeWeld.Enabled and weld.Enabled)
assert(not pcall(P.connectionPlan,root,{weld})) -- unresolved connected column is reported
assert(P.disableStaticLinks(plan)==2 and not weld.Enabled and not snap.Enabled)
assert(wallWeld.Enabled and int.Enabled and motor.Enabled and freeWeld.Enabled)
assert(P.externalPart(root)==nil and #P.connectionPlan(root,{weld,snap,int,wallWeld})==0)
weld.Enabled=true
assert(P.externalPart(root)==wall)
print("PASS: named floor self-entry ignored; edit-mode dry run; static links isolated only; other geometry intact; unexplained/dynamic links refused; departure guard")
''')
# v1.1.8 checks use actual implementation functions with minimal engine mocks.
load(r'''
local mt={}
local function v(x,y,z) return setmetatable({X=x,Y=y,Z=z},mt) end
mt.__add=function(a,b)return v(a.X+b.X,a.Y+b.Y,a.Z+b.Z)end
mt.__sub=function(a,b)return v(a.X-b.X,a.Y-b.Y,a.Z-b.Z)end
mt.__mul=function(a,b)return v(a.X*b,a.Y*b,a.Z*b)end
mt.__index=function(a,k)
    if k=="Magnitude" then return math.sqrt(a.X*a.X+a.Y*a.Y+a.Z*a.Z) end
    if k=="Unit" then local m=a.Magnitude return v(a.X/m,a.Y/m,a.Z/m) end
    if k=="Dot" then return function(a,b)return a.X*b.X+a.Y*b.Y+a.Z*b.Z end end
end
Vector3={new=v,zero=v(0,0,0)}
game={GetService=function()return {}end}
workspace={Raycast=function(self)return self.Hit end}
Enum={RaycastFilterType={Exclude=1}}
RaycastParams={new=function()return {}end}
script={Parent={AchievementData="ach",Util="util",EventAudio="audio"}}
local rewards=0
require=function(name) if name=="ach" then return {add=function()rewards=rewards+1 end}
    elseif name=="audio" then return {stop=function()end}
    else return {} end end
local Chaos='''+module("Chaos")+r'''
local p={Character={}}
local part={Position=v(10,0,0),IsDescendantOf=function()return true end,GetClosestPointOnSurface=function(self)return self.Position end}
local data={Money=400}
local c=setmetatable({ctx={config={Events={ExtinguishReward=15},MaxMoney=100000},profiles={get=function()return data end},state=function()end,notice=function()end},
    fires={},tools={[p]={Parent=p.Character}},sprays={}},Chaos)
assert(c:agentHit(v(0,0,0),v(1,0,0),part,16,{}))
workspace.Hit={Instance={}}
assert(not c:agentHit(v(0,0,0),v(1,0,0),part,16,{}))
workspace.Hit={Instance=part}
assert(c:agentHit(v(0,0,0),v(1,0,0),part,16,{}))
assert(not c:agentHit(v(0,0,0),v(0,0,1),part,16,{}))
assert(not c:agentHit(v(0,0,0),v(1,0,0),part,8,{}))
local destroyed=0
c.fires[part]={Expires=os.clock()+100,Effect={Destroy=function()destroyed=destroyed+1 end}}
c.tools[p].Parent={}
assert(not c:extinguish(p,part) and data.Money==400)
c.tools[p].Parent=p.Character
assert(c:extinguish(p,part) and destroyed==1 and data.Money==415 and rewards==1)
assert(not c:extinguish(p,part) and data.Money==415)
local D='''+module("HotelDoors")+r'''
local a={Model={},Closed={Base={Position=v(1,0,0)}}}
local b={Model={},Closed={Base={Position=v(7,0,0)}}}
local candidates={b,a}
assert(D.choose(candidates,{},v(0,0,0))==a)
assert(D.choose(candidates,{[a.Model]=true},v(0,0,0))==nil)
assert(D.choose(candidates,{},v(6,0,0),b.Model)==b)
assert(D.choose(candidates,{},v(0,0,0),b.Model)==nil)
print("PASS: extinguisher range, direction, obstruction and no duplicate/unequipped reward; physical door proximity and one-to-one matching")
''')
load(r'''
local function obj(name,cls,kids,attributes)
    local o={Name=name,ClassName=cls,Children=kids or {},Attrs=attributes or {}}
    function o:IsA(c) return c==self.ClassName or c=="BasePart" and self.ClassName=="Part" end
    function o:GetChildren() return self.Children end
    function o:GetAttribute(k) return self.Attrs[k] end
    function o:FindFirstChildWhichIsA(cls,recursive)
        for _,child in ipairs(self.Children) do
            if child:IsA(cls) then return child end
            if recursive then local result=child:FindFirstChildWhichIsA(cls,true) if result then return result end end
        end
    end
    return o
end
game={GetService=function()return {}end}
local K='''+module("LaserKitSetup")+r'''
local gun=obj("Laser Rifle","Model",{obj("barrel","Part")})
local pistol=obj("Pistol","Tool",{obj("Handle","Part")})
local group=obj("Laser Weapons pack","Model",{gun,pistol})
local found=K.candidates({group},false)
assert(#found==2 and found[1]==gun and found[2]==pistol)
local strange=obj("Mk IV","Model",{obj("Shape","Part")},{WCE_WeaponKind="Laser"})
assert(K.candidates({strange},true)[1]==strange)
local a=obj("kit_laser_101_102","StringValue",nil,{WCE_SourceAssetId=119516335440824,WholesaleBase=120}) a.Value="Laser Rifle"
local b=obj("kit_laser_201_202","StringValue",nil,{WCE_SourceAssetId=119516335440824,WholesaleBase=110}) b.Value="Pistol"
local counterfeit=obj("kit_laser_999_999","StringValue",nil,{WCE_SourceAssetId=1}) counterfeit.Value="Wrong"
local folder=obj("LaserPackCatalog","Folder",{a,b,counterfeit})
script={Parent={FindFirstChild=function(_,n)if n=="LaserPackCatalog" then return folder end end,WaitForChild=function(_,n)return n end}}
require=function() return {} end
local c=assert(load('''+literal(lower((ROOT/"src/shared/Config.lua").read_text()))+r'''))()
assert(c.Items[a.Name].Category=="Laser" and c.Items[b.Name].GearKind=="Laser" and c.Items[a.Name].Template==a.Name)
assert(c.Items[a.Name].Permit=="lasers" and c.Items[a.Name].ShopPrice==120 and c.Items[a.Name].LongDisplay and c.Items[a.Name].LaserKit)
assert(not c.Items[counterfeit.Name] and c.Permits.lasers.Requires=="medieval_weapons")
-- Real permit, category planning and commit rather than just catalog flags.
local rules='''+module("StandRules")+r'''
local tuning='''+module("CrowdTuning")+r'''
script={Parent={Util="util",CounterAccess="counter",CrowdTuning="tuning",StandRules="rules"}}
require=function(n)
    if n=="util" then return {str=function(s)return type(s)=="string"end,integer=function(n,lo,hi)return type(n)=="number" and n>=lo and n<=hi and n%1==0 end}
    elseif n=="rules" then return rules elseif n=="tuning" then return tuning else return {} end
end
local Permits='''+module("Permits")+r'''
local Shops='''+module("Shops")+r'''
local p={} local d={Money=2000,Inventory={},Permits={}}
local ctx={config=c,profiles={get=function()return d end},notice=function()end,state=function()end,assetReady=function(item)return item.LaserKit end}
ctx.permits=setmetatable({ctx=ctx,sessions={}},Permits)
local shops=setmetatable({ctx=ctx,sessions={}},Shops)
assert(not shops:plan(p,d,nil,"Laser",5))
assert(not ctx.permits:apply(p,"lasers",true) and d.Money==2000)
d.Permits.medieval_weapons="Granted"
assert(ctx.permits:apply(p,"lasers",true) and d.Permits.lasers=="Pending")
assert(not shops:plan(p,d,nil,"Laser",5))
assert(ctx.permits:panelSuccess(p,"lasers"))
assert(d.Permits.lasers=="Granted" and ctx.permits:canSell(d,a.Name))
local plan=assert(shops:plan(p,d,nil,"Laser",5))
assert(plan.Units==5 and plan.Variants==2)
assert(not shops:commit(p,d,plan,"wrong"))
assert(shops:commit(p,d,plan,plan.Key))
assert(d.Inventory[a.Name]+d.Inventory[b.Name]==5 and d.Money==1850-plan.Cost)
local stand={Listings={}}
assert(not rules.block(c,stand,a.Name))
stand.Listings[a.Name]={Quantity=1}
assert(not rules.block(c,stand,b.Name) and rules.categories(c,stand).Laser==1)
print("PASS: pack wrapper separated; exact provenance catalog; permit prerequisite, pending certification, granted category wholesale, validated mixed purchase and stand listing category")
''')
load(r'''
local root={AssemblyLinearVelocity={Magnitude=16}}
local hum={Health=100,Sit=false,FloorMaterial="Concrete"}
local p={Character={FindFirstChildOfClass=function()return hum end,FindFirstChild=function()return root end}}
script={Parent={Util="util"}}
require=function()return {isDown=function()return false end}end
Enum={Material={Air="Air"}}
local R='''+module("RigChoice")+r'''
local r=R.new({profiles={get=function()return {}end}})
assert(r:allowed(p,false))
hum.FloorMaterial="Air";assert(not r:allowed(p,false))
hum.FloorMaterial="Concrete";hum.Sit=true;assert(not r:allowed(p,false))
hum.Sit=false;r.ctx.jobs={shifts={[p]={}}};assert(not r:allowed(p,false))
print("PASS: moving grounded rig switch permitted; midair/seated/active shift blocked")
''')
load(r'''
local root={Position={},CFrame={ToObjectSpace=function()return 1 end}}
local hum={Sit=false}
local p={Character={GetPivot=function()return 1 end,PivotTo=function(self,t)self.Moved=t end}}
local other={}
local room={Owner=p,Inside={}}
local notices,arrived,reset=0,0,0
script={Parent={Util="util"}}
require=function()return {root=function()return root,hum end,isDown=function()return false end} end
local tnow=100
os.clock=function()return tnow end
local T='''+module("Travel")+r'''
local ctx={config={TravelCooldown=8},profiles={get=function(_,p)return p and {} end},
    hotel={assignments={},status=function()end},notice=function()notices=notices+1 end,
    send=function(_,_,kind,id)assert(kind=="TravelResult") arrived=arrived+1 end,
    ragdolls={resetFall=function()reset=reset+1 end}}
local t=T.new(ctx)
function t:clearPosition(player,marker,room) return marker and 42 end
function t:candidates(id) return {{}} end
assert(not t:go(p,"arbitrary position") and not t:go(p,"Hotel") and arrived==0)
ctx.hotel.assignments[p]={Owner=other,Inside={}}
assert(not t:go(p,"Hotel") and arrived==0)
ctx.hotel.assignments[p]=room
assert(t:go(p,"Hotel") and arrived==1 and reset==1 and p.Character.Moved==42)
assert(not t:go(p,"DealersDen"))
tnow=109 ctx.jobs={shifts={[p]={}}}
assert(not t:go(p,"DealersDen"))
ctx.jobs.shifts[p]=nil
assert(t:go(p,"PanelRoom1") and arrived==2)
t:remove(p)
assert(t.last[p]==nil)
print("PASS: only whitelisted travel, own claimed room only, cooldown and active-job gate, successful arrival and fall-state reset")
''')
load(r'''
Color3={fromRGB=function(...)return {...}end}
Vector2={new=function(x,y)return {X=x,Y=y}end}
UDim2={new=function(xs,xo,ys,yo)return {X={Scale=xs,Offset=xo},Y={Scale=ys,Offset=yo}}end}
local function node(cls,children)
    local o=children or {} o.Attrs={}
    function o:IsA(c)return c==cls end
    function o:FindFirstChild(n)return self[n]end
    function o:SetAttribute(k,v)self.Attrs[k]=v end
    function o:GetAttribute(k)return self.Attrs[k]end
    return o
end
local function row(cls,names)
    local o=node("Frame")
    for _,n in ipairs(names) do o[n]=node(cls) end
    return o
end
local dock=node("Frame",{AnchorPoint=Vector2.new(1,0),Position=UDim2.new(1,-12,0,18),Size=UDim2.new(.7,0,0,226),AbsoluteSize=Vector2.new(294,226)})
dock.CollapseArrow=node("TextButton",{AnchorPoint=Vector2.new(0,0),Position=UDim2.new(0,-29,0,4),Text="›"})
dock.HUD=node("Frame",{Clock=node("TextLabel"),Room=node("TextLabel"),WalletRow=row("TextLabel",{"Cash","Earnings"}),MenuRow=row("TextButton",{"Inventory","Panels","Business"}),Links=row("TextButton",{"Guide","Attendance"}),Footer=row("TextButton",{"Travel","Rig"})})
local gui=node("ScreenGui",{Dock=dock}) gui:SetAttribute("WCE_HUDTemplate",1)
local H=assert(load('''+literal(lower((ROOT/"src/shared/HUDTemplate.lua").read_text()))+r'''))()
assert(H.valid(gui))
local oldSize=dock.Size
assert(H.migrate(gui)==gui and gui:GetAttribute("WCE_HUDTemplate")==2)
assert(dock.AnchorPoint.X==0 and dock.Position.X.Scale==0 and dock.Position.X.Offset==12 and dock.Position.Y.Offset==18 and dock.Size==oldSize)
assert(dock.CollapseArrow.Position.X.Scale==1 and dock.CollapseArrow.Position.X.Offset==0 and dock.CollapseArrow.Text=="‹")
assert(dock.HUD.Links.Guide.Text=="Tutorial")
assert(H.collapsePosition(dock,dock.Position).X.Offset==-294)
dock.AbsoluteSize=Vector2.new(196,226)
assert(H.collapsePosition(dock,dock.Position).X.Offset==-196)
dock.AnchorPoint=Vector2.new(.25,0)
assert(H.collapsePosition(dock,dock.Position).X.Offset==-147)
dock.Position=UDim2.new(0,24,0,18)
H.migrate(gui) assert(dock.Position.X.Offset==24)
print("PASS: actual HUD migration to left, preserved styling and Y, right-edge tab, responsive collapse, one-time migration")
''')
load(r'''
local mt={}
function mt.__sub(a,b)return Vector3.new(a.X-b.X,a.Y-b.Y,a.Z-b.Z)end
function mt.__index(a,k)
    local mag=math.sqrt(a.X*a.X+a.Y*a.Y+a.Z*a.Z)
    if k=="Magnitude" then return mag end
    if k=="Unit" then return Vector3.new(a.X/mag,a.Y/mag,a.Z/mag) end
    if k=="Dot" then return function(a,b)return a.X*b.X+a.Y*b.Y+a.Z*b.Z end end
end
Vector3={new=function(x,y,z)return setmetatable({X=x,Y=y,Z=z},mt)end}
local v=Vector3.new
workspace={}
local function model(x,y,z)
    local m={Attrs={}}
    function m:GetAttribute(k)return self.Attrs[k] end
    function m:IsDescendantOf()return true end
    m.Root={Position=v(x,y,z),CFrame={LookVector=v(1,0,0)},AssemblyLinearVelocity=v(16,0,0)}
    function m.Root:IsDescendantOf()return true end
    m.Hum={Health=100,Sit=false}
    function m.Hum:TakeDamage(d)self.Health=self.Health-d end
    return m
end
local p={Character=model(0,0,0)}
local q={Character=model(4,0,0)}
local players={p,q}
game={GetService=function()return {GetPlayers=function()return players end}end}
local audio,reports,plays,queue=0,0,{},{}
local blocked={}
local anim={play=function(_,m,kind)plays[#plays+1]={Model=m,Kind=kind}end,stop=function()end,prepare=function()end}
script={Parent={Util="util",EventAudio="audio",PunchAnimations="anim"}}
require=function(n)
    if n=="util" then return {root=function(p)return p.Character.Root,p.Character.Hum end,isDown=function(m)return m.Attrs.Down end,isClear=function(_,b)return not blocked[b]end,warn=function(e)error(e)end}
    elseif n=="audio" then return {play=function()audio=audio+1 end}
    elseif n=="anim" then return {new=function()return anim end} end
end
local now=100
os.clock=function()return now end
task={delay=function(_,f)queue[#queue+1]=f end}
local function flush()local old=queue queue={} for _,f in ipairs(old)do f()end end
local P='''+module("Punch")+r'''
local npc=model(2,0,0) local farther=model(3,0,0) local behind=model(-1,0,0)
local above=model(1,4,0) local far=model(6,0,0) local fixed=model(.5,0,0)
local records={}
for _,m in ipairs({npc,farther,behind,above,far,fixed})do records[#records+1]={Model=m,Root=m.Root,Hum=m.Hum,Fixed=m==fixed}end
local hotel={}
local cfg={Enabled=true,Range=5,MinDot=.45,VerticalRange=3,Cooldown=.75,Windup=.15,NPCDamage=6,PlayerDamage=0,ReportInterval=6}
local ctx={config={Punch=cfg},profiles={get=function()return {}end},hotel={anyRoomAt=function(_,pos)return hotel[pos]end},npcs={records=records},staff={staff={},report=function()reports=reports+1 end}}
local s=P.new(ctx)
local tool={Parent=p.Character}
local r={Tool=tool,Connections={}}
s.players[p]=r
assert(s:findTarget(p,p.Character.Root,p.Character).Model==npc)
blocked[npc.Root.Position]=true
assert(s:findTarget(p,p.Character.Root,p.Character).Model==farther)
blocked[npc.Root.Position]=nil
assert(s:attack(p,r,tool) and not s:attack(p,r,tool))
assert(npc.Hum.Health==100) -- windup not instant hit
p.Character.Root.Position=v(.2,0,0) -- allowed to move during punch
flush()
assert(npc.Hum.Health==94 and q.Character.Hum.Health==100 and farther.Hum.Health==100 and audio==1 and reports==1)
assert(plays[1].Kind=="Punch" and plays[2].Kind=="Hit" and plays[2].Model==npc)
assert(p.Character.Root.AssemblyLinearVelocity.X==16)
now=101
hotel[npc.Root.Position]=true farther.Attrs.Down=true
assert(s:attack(p,r,tool)) flush()
assert(q.Character.Hum.Health==100 and audio==2 and plays[#plays].Model==q.Character and reports==1)
now=102
hotel[p.Character.Root.Position]=true
assert(not s:attack(p,r,tool))
hotel[p.Character.Root.Position]=nil
ctx.jobs={shifts={[p]={}}} assert(not s:attack(p,r,tool))
ctx.jobs.shifts[p]=nil
p.Character.Hum.Sit=true assert(not s:attack(p,r,tool)) p.Character.Hum.Sit=false
assert(not s:attack(p,r,{Parent=p.Character}))
assert(s:attack(p,r,tool)) tool.Parent={} flush() assert(audio==2)
now=103 tool.Parent=p.Character
assert(s:attack(p,r,tool)) q.Character.Root.Position=v(-4,0,0) flush() assert(audio==2)
now=107 q.Character.Root.Position=v(4,0,0)
assert(s:attack(p,r,tool)) flush() assert(audio==3 and reports==2)
local A='''+module("PunchAnimations")+r'''
assert(A.motionWeight("Punch")>0 and A.motionWeight("Hit")>0 and A.motionWeight("Punch")+A.motionWeight("Hit")<1)
print("PASS: server melee nearest valid target, wall and range gates, moving hit, cooldown, windup revalidation, NPC damage, non-damaging PvP, hotel/minigame/seat safety, staff report throttle, partial action weights")
''')
assert 'Skip anytime.' in (ROOT/"src/server/Welcome.lua").read_text()
assert 'No fee, no commitment' not in (ROOT/"src/server/Welcome.lua").read_text()
lib.lua_close(st)
