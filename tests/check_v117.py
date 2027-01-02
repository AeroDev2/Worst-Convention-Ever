"""Offline syntax and deterministic behavior checks. Uses Linux liblua5.4.
The Lua proxy lowers the subset of Luau syntax in WCE; no Roblox simulation.
Run python3 tests/check_v117.py in the repository checkout.
"""
from pathlib import Path
import ctypes as C
import ctypes.util
import json
import re
import xml.etree.ElementTree as ET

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
assert set(paths.values())==set(files)|set(ROOT.glob("src/ui/*.rbxmx"))|{ROOT/"assets/OriginalVendingMachine.rbxm"}
assert paths["ServerStorage/WCE_NativeVendingSource"]==ROOT/"assets/OriginalVendingMachine.rbxm"
assert paths["StarterGui/WCE_Topbar"]==ROOT/"src/ui/WCE_Topbar.rbxmx"
assert {s.split("/")[0] for s in paths}=={"ReplicatedStorage","ServerScriptService","StarterPlayer","ReplicatedFirst","StarterGui","ServerStorage"}
print(f"PASS: {len(files)} script syntax proxies, exact map-safe Rojo file mappings")
# XML well-formedness alone is insufficient: Rojo parses UDim offsets
# as signed i32 pixel values, unlike the fractional scale components.
models=sorted(ROOT.glob("src/**/*.rbxmx"))
for model in models:
    root=ET.parse(model).getroot()
    def integer(node, lo, hi):
        value=(node.text or "").strip()
        assert re.fullmatch(r"[+-]?[0-9]+",value), f"{model.name}: {node.tag} has non-integer value {value!r}"
        assert lo<=int(value)<=hi, f"{model.name}: {node.tag} is out of range: {value}"
    for item in root.iter():
        if item.tag in ("UDim","UDim2"):
            for field in ("O",) if item.tag=="UDim" else ("XO","YO"):
                node=item.find(field)
                assert node is not None, f"{model.name}: missing {field}"
                integer(node,-2147483648,2147483647)
        elif item.tag=="int":
            integer(item,-2147483648,2147483647)
        elif item.tag=="int64":
            integer(item,-9223372036854775808,9223372036854775807)
        elif item.tag=="token":
            integer(item,0,4294967295)
print(f"PASS: {len(models)} rbxmx models have valid integer offsets and typed integer/enum properties")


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
assert(H.migrateLegacy(gui)==gui and gui:GetAttribute("WCE_HUDTemplate")==2)
assert(dock.AnchorPoint.X==0 and dock.Position.X.Scale==0 and dock.Position.X.Offset==12 and dock.Position.Y.Offset==18 and dock.Size==oldSize)
assert(dock.CollapseArrow.Position.X.Scale==1 and dock.CollapseArrow.Position.X.Offset==0 and dock.CollapseArrow.Text=="‹")
assert(dock.HUD.Links.Guide.Text=="Tutorial")
assert(H.collapsePosition(dock,dock.Position).X.Offset==-294)
-- Roblox parenting mock: inserting WalletDock and moving WalletRow.
local row=dock.HUD.WalletRow
row.Size=UDim2.new(1,0,0,28)
local function parentable(o,old)
    return setmetatable(o,{__newindex=function(t,k,v)
        if k=="Parent" then
            if old then old[t.Name]=nil end
            old=v if v then v[t.Name]=t end
        else rawset(t,k,v) end
    end})
end
row.Name="WalletRow" parentable(row,dock.HUD)
dock.FindFirstChildWhichIsA=function()return nil end
UDim={new=function(a,b)return {Scale=a,Offset=b}end}
Instance={new=function(cls)return parentable(node(cls))end}
assert(H.migrate(gui)==gui and gui:GetAttribute("WCE_HUDTemplate")==3)
assert(gui.WalletDock.WalletRow==row and not dock.HUD.WalletRow)
assert(gui.WalletDock.Position.X.Offset==12 and gui.WalletDock.Position.Y.Offset==18)
assert(dock.Position.Y.Offset==65 and dock.Size.Y.Offset==195)
assert(H.valid(gui))
dock.AbsoluteSize=Vector2.new(196,195)
assert(H.collapsePosition(dock,dock.Position).X.Offset==-196)
dock.AnchorPoint=Vector2.new(.25,0)
assert(H.collapsePosition(dock,dock.Position).X.Offset==-147)
dock.Position=UDim2.new(0,24,0,65)
H.migrate(gui) assert(dock.Position.X.Offset==24 and gui.WalletDock.WalletRow==row)
-- The existing editable template may have ResetOnSpawn=true, and a
-- second StarterGui clone can arrive after the active runtime fallback.
gui.Name="WorstConventionEver" gui.ResetOnSpawn=true gui.Enabled=true
local stale=node("ScreenGui") stale.Name="WCE_HUDFallback" stale.Enabled=true
local other=node("ScreenGui") other.Name="UnrelatedUI" other.Enabled=true
local children={gui,stale,other}
local parent={GetChildren=function()return children end}
gui.Parent=parent stale.Parent=parent other.Parent=parent
local owned,fallback,hidden=H.claimRuntime(parent)
assert(owned==gui and not fallback and hidden==1)
assert(gui.Name=="WCE_RuntimeHUD" and gui.ResetOnSpawn==false and gui.Enabled and gui:GetAttribute("WCE_ActiveHUD"))
assert(not stale.Enabled and other.Enabled)
local late=node("ScreenGui") late.Name="WorstConventionEver" late.Enabled=true late.Parent=parent
children[#children+1]=late
assert(H.suppressDuplicates(parent,gui)==1 and not late.Enabled)
late.Enabled=true late:SetAttribute("WCE_ActiveHUD",true)
assert(H.suppressDuplicates(parent,gui)==1 and not late.Enabled and not late:GetAttribute("WCE_ActiveHUD"))
assert(gui.Enabled and other.Enabled)
print("PASS: runtime HUD identity survives respawn and rejects late duplicate template while preserving unrelated GUI")
-- Late authored wallet must change style without replacing live labels or values.
local sourceWallet=node("Frame",{WalletRow=node("Frame",{Cash=node("TextLabel"),Earnings=node("TextLabel")})})
local authored=node("ScreenGui",{Dock=gui.Dock,WalletDock=sourceWallet})
local targetWallet=gui.WalletDock
local function styled(obj,decorations)
    obj.Decorations=decorations or {}
    function obj:GetChildren()return self.Decorations end
end
for _,w in ipairs({sourceWallet,targetWallet}) do
    styled(w) styled(w.WalletRow) styled(w.WalletRow.Cash) styled(w.WalletRow.Earnings)
end
local stroke={ClassName="UIStroke",Archivable=true}
local clone
function stroke:Clone() clone={ClassName="UIStroke",Thickness=2.7} return clone end
sourceWallet.BackgroundTransparency=1
sourceWallet.WalletRow.Cash.FontFace="CustomSemiBold"
sourceWallet.WalletRow.Cash.Text="$0"
sourceWallet.WalletRow.Cash.Decorations={stroke}
local live=targetWallet.WalletRow.Cash live.Text="$3500"
targetWallet.BackgroundTransparency=.1
assert(H.copyWalletStyle(authored,gui))
assert(targetWallet.WalletRow.Cash==live and live.Text=="$3500")
assert(targetWallet.BackgroundTransparency==1 and live.FontFace=="CustomSemiBold" and clone.Parent==live)
print("PASS: late authored transparent wallet, exact font and UIStroke copied without replacing live cash or placeholder text")
print("PASS: HUD left-side migration, independent permanent wallet, responsive collapse, idempotent migration")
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
local audio,reports,provocations,plays,queue=0,0,0,{},{}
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
local above=model(1,4,0) local far=model(7,0,0) local fixed=model(.5,0,0)
local records={}
for _,m in ipairs({npc,farther,behind,above,far,fixed})do records[#records+1]={Model=m,Root=m.Root,Hum=m.Hum,Fixed=m==fixed}end
local hotel={}
local cfg={Enabled=true,Range=6,MinDot=.15,VerticalRange=3,Cooldown=.75,Windup=.1,NPCDamage=6,PlayerDamage=0}
local ctx={config={Punch=cfg},profiles={get=function()return {}end},hotel={anyRoomAt=function(_,pos)return hotel[pos]end},npcs={records=records,provoked=function(_,m,player,char)assert(m==npc and player==p and char==p.Character) provocations=provocations+1 end},staff={staff={},report=function()reports=reports+1 end}}
local s=P.new(ctx)
local tool={Parent=p.Character}
local r={Tool=tool,Connections={}}
s.players[p]=r
assert(s:findTarget(p,p.Character.Root,p.Character).Model==npc)
blocked[npc.Root.Position]=true
assert(s:findTarget(p,p.Character.Root,p.Character).Model==farther)
blocked[npc.Root.Position]=nil
local off=model(1,0,4)
assert(P.selectTarget(v(0,0,0),v(1,0,0),{{Model=off,Root=off.Root}},cfg,function()return true end).Model==off)
assert(not P.selectTarget(v(0,0,0),v(1,0,0),{{Model=behind,Root=behind.Root}},cfg,function()return true end))
assert(s:request(p,tool) and not s:request(p,tool) and not s:request(p,{}))
assert(npc.Hum.Health==100) -- windup not instant hit
p.Character.Root.Position=v(.2,0,0) -- allowed to move during punch
flush()
assert(npc.Hum.Health==94 and q.Character.Hum.Health==100 and farther.Hum.Health==100 and audio==1 and reports==0 and provocations==1)
assert(plays[1].Kind=="Punch" and plays[2].Kind=="Hit" and plays[2].Model==npc)
assert(p.Character.Root.AssemblyLinearVelocity.X==16)
now=101
hotel[npc.Root.Position]=true farther.Attrs.Down=true
assert(s:attack(p,r,tool)) flush()
assert(q.Character.Hum.Health==100 and audio==2 and plays[#plays].Model==q.Character and reports==0 and provocations==1)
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
assert(s:attack(p,r,tool)) flush() assert(audio==3 and reports==0 and provocations==1)
-- NPC strikes also use the actual windup, live range and target check.
CFrame={lookAt=function(pos,face)return {Position=pos,LookVector=(face-pos).Unit}end}
local fighterModel=model(2,0,0)
local fighter={Model=fighterModel,Root=fighterModel.Root,Hum=fighterModel.Hum}
local keep=true
assert(s:npcPunch(fighter,q,7,5.5,function()return keep end))
assert(q.Character.Hum.Health==100 and plays[#plays].Model==fighterModel and plays[#plays].Kind=="Punch")
flush() assert(q.Character.Hum.Health==93 and plays[#plays].Kind=="Hit" and plays[#plays].Model==q.Character)
assert(s:npcPunch(fighter,q,7,5.5,function()return keep end))
keep=false flush() assert(q.Character.Hum.Health==93)
keep=true
assert(s:npcPunch(fighter,q,7,5.5,function()return keep end))
q.Character.Root.Position=v(10,0,0) flush() assert(q.Character.Hum.Health==93)
q.Character.Root.Position=v(4,0,0)
blocked[q.Character.Root.Position]=true
assert(not s:npcPunch(fighter,q,7,5.5,function()return keep end))
blocked[q.Character.Root.Position]=nil
hotel[q.Character.Root.Position]=true
assert(not s:npcPunch(fighter,q,7,5.5,function()return keep end))
print("PASS: real NPC punch plays attacker and victim tracks, revalidates anger/range/walls/hotel before damage")
local A='''+module("PunchAnimations")+r'''
assert(A.motionWeight("Punch")>0 and A.motionWeight("Hit")>0 and A.motionWeight("Punch")+A.motionWeight("Hit")<1)
print("PASS: server melee nearest valid target, wall and range gates, moving hit, cooldown, windup revalidation, NPC damage, non-damaging PvP, hotel/minigame/seat safety, no staff report, actual victim only, partial action weights")
''')
assert 'Skip anytime.' in (ROOT/"src/server/Welcome.lua").read_text()
assert 'No fee, no commitment' not in (ROOT/"src/server/Welcome.lua").read_text()
load(r'''
-- Actual attendee behavior with lightweight character and navigation fakes.
local mt={}
function mt.__sub(a,b)return Vector3.new(a.X-b.X,a.Y-b.Y,a.Z-b.Z)end
function mt.__index(a,k)
    if k=="Magnitude" then return math.sqrt(a.X*a.X+a.Y*a.Y+a.Z*a.Z) end
end
Vector3={new=function(x,y,z)return setmetatable({X=x,Y=y,Z=z},mt)end}
local v=Vector3.new
workspace={}
local function rig(x)
    local m={Attrs={},Parent=workspace}
    function m:IsA(c)return c=="Model"end
    function m:GetAttribute(k)return self.Attrs[k]end
    function m:SetAttribute(k,val)self.Attrs[k]=val end
    function m:IsDescendantOf()return self.Parent~=nil end
    m.Root={Position=v(x,0,0),Anchored=false}
    function m.Root:IsDescendantOf()return true end
    m.Hum={Health=100,WalkSpeed=12,Sit=false}
    function m.Hum:TakeDamage(d)self.Health=self.Health-d end
    return m
end
local p,q={Character=rig(4)},{Character=rig(9)}
local model,bystander=rig(0),rig(2)
local r={Model=model,Root=model.Root,Hum=model.Hum,Owned={},Booth={},Machine={},Explore=true,DenReturn=true}
local b={Model=bystander,Root=bystander.Root,Hum=bystander.Hum,Owned={}}
local panel={NPCs={[r]=true},Rejected={}}
r.Panel=panel r.Seat={} r.PanelSeat=2 r.PanelArrived=true
local now=100
os.clock=function()return now end
local U={root=function(p)if p and p.Character.Hum.Health>0 then return p.Character.Root,p.Character.Hum end end,
    isDown=function(m)return m.Attrs.Down end,isClear=function()return true end}
game={GetService=function()return {}end}
script={Parent={Util="util",CrowdNavigation="nav",CrowdTuning="tuning",CrowdAnimation="anim",ClassicClothing="clothing"}}
require=function(n)if n=="util" then return U else return {} end end
local NPCs='''+module("NPCs")+r'''
local punches,walks,stops,prepare,uses=0,0,0,0,0
local safe={}
local nav={stop=function()stops=stops+1 end,allows=function()return true end,walk=function()walks=walks+1 return "Moving"end}
local cfg={AttendeeCombat={RetaliationSeconds=28,LoseDistance=85,PunchRange=5.5},Panel={RageDamage=7,RageAttackCooldown=1.4,NPCChaseSpeed=18}}
local ctx={config=cfg,profiles={get=function()return {}end},hotel={anyRoomAt=function(_,pos)return safe[pos]end},punch={anim={prepare=function()prepare=prepare+1 end},npcPunch=function(_,npc,player,damage,range,guard)
    assert(npc==r and player==r.Rage.Player and damage==7 and range==5.5 and guard())
    punches=punches+1
end}}
local n=setmetatable({ctx=ctx,records={r,b},byModel={[model]=r,[bystander]=b},nav=nav},NPCs)
ctx.npcs=n
assert(n:provoked(model,p,p.Character))
assert(r.Rage.Player==p and r.Rage.Character==p.Character and r.Rage.Until==128 and not b.Rage)
assert(not r.Booth and not r.Machine and not r.Panel and not r.Explore and not r.DenReturn and not panel.NPCs[r] and panel.Rejected[r])
assert(model.Attrs.WCE_Aggro and prepare==1)
assert(n:rageStep(r,now) and punches==1 and r.Hum.WalkSpeed==18)
now=100.5
assert(n:provoked(model,p,p.Character) and r.Rage.Until==128.5)
assert(n:rageStep(r,now) and punches==1) -- no cooldown reset by another hit
now=101.5
assert(n:rageStep(r,now) and punches==2)
now=101.6
assert(n:provoked(model,q,q.Character) and r.Rage.Player==q and r.Rage.AttackAt>now)
assert(n:rageStep(r,now) and walks==1 and punches==2)
q.Character.Root.Position=v(4,0,0)
ctx.gear={prepareCombat=function()end,attackRange=function()return 28 end}
ctx.npcUse=function(npc,target,hum) uses=uses+1 return true end
now=104
assert(n:rageStep(r,now) and uses==1 and punches==2)
safe[q.Character.Root.Position]=true
assert(not n:rageStep(r,now) and not r.Rage and not model.Attrs.WCE_Aggro)
assert(not n:provoked(model,q,q.Character))
assert(n:provoked(model,p,p.Character))
local old=p.Character p.Character=rig(2)
assert(not n:rageStep(r,now) and not r.Rage)
assert(not n:provoked(model,p,old))
assert(n:provoked(model,p,p.Character))
p.Character.Root.Position=v(86,0,0)
assert(not n:rageStep(r,now) and not r.Rage)
p.Character.Root.Position=v(4,0,0)
assert(n:provoked(model,p,p.Character))
now=140
assert(not n:rageStep(r,now) and not r.Rage)
b.Fixed=true
assert(not n:provoked(bystander,p,p.Character))
assert(not n:provoked(rig(1),p,p.Character))
print("PASS: retaliation isolates victim, drops trade/panel, preserves cooldown on repeated hits and target switch, punches/chases/uses weapons, disengages at room/respawn/range/expiry")
-- Real merchandise damage dispatch and weapon choice, not merely config.
script={Parent={Util="util",MerchantArt="art",EventAudio="audio",WeaponAnimations="animations"}}
local G='''+module("MerchGear")+r'''
local reactions=0
ctx.punch={react=function(_,target)assert(target==model) reactions=reactions+1 end,anim={prepare=function()end}}
ctx.config.Items={a={GearKind="Sword"},z={GearKind="Fish"},soda={GearKind="Soda"}}
local gear=setmetatable({ctx=ctx,npcs={}},G)
assert(gear:damage(model,model.Hum,10,p,p.Character) and model.Hum.Health==90 and reactions==1 and r.Rage.Player==p)
n:calm(r)
assert(gear:damage(model,model.Hum,3,p,old) and not r.Rage) -- projectile from previous character
local blocked={Health=100,TakeDamage=function()end}
assert(not gear:damage(model,blocked,3,p,p.Character) and not r.Rage)
b.Fixed=false
assert(gear:damage(model,model.Hum,4,nil,bystander) and r.Rage.Other==b and r.Rage.Character==bystander and not b.Rage)
local deadline=r.Rage.Until
assert(gear:damage(model,model.Hum,1,nil,bystander) and r.Rage.Until==deadline and not b.Rage)
ctx.npcUse=function(_,target) assert(target.Character==bystander) return true end
ctx.gear={prepareCombat=function()end,attackRange=function()return 28 end}
now=now+1
assert(n:rageStep(r,now))
b.Hum.Health=0
assert(not n:rageStep(r,now) and not r.Rage)
b.Hum.Health=100
local oldServices=game.GetService
game.GetService=function(self,key)if key=="Debris" then return {AddItem=function()end} end return oldServices(self,key) end
Instance={new=function()return {}end}
UDim2={fromOffset=function()return {}end,fromScale=function()return {}end}
Color3={fromRGB=function()return {}end}
Enum={Font={GothamMedium="Gotham"}}
U.part=function(m)return m.Root end
n.rng={NextNumber=function(_,a,b)return a end,NextInteger=function(_,a,b)return a end}
r.RageBaitAt=now-1
n:bait(r,now)
assert(b.Rage and b.Rage.Other==r and not r.Rage and r.RageBaitAt>now)
n:calm(b)
p.Attrs={}
function p:GetAttribute(k)return self.Attrs[k]end
function p:SetAttribute(k,v)self.Attrs[k]=v end
assert(not n:playerBait(p,bystander))
p:SetAttribute("WCE_RageBaitTrained",true)
assert(n:playerBait(p,bystander) and b.Rage.Player==p)
n:calm(b)
assert(not n:playerBait(p,bystander) and not b.Rage)
print("PASS: trained player and NPC bait provoke only the target, validate learned permission and enforce cooldown")
print("PASS: actual NPC damage triggers victim-only grudge, reciprocal damage on contact and disengagement on attacker death")
r.Owned={a=1,z=1,soda=2} r.LastPurchase={a=8,z=4,soda=12}
local equipped={}
function gear:ready(npc,id)return true end
function gear:npcEquip(npc,id)equipped[#equipped+1]=id self.npcs[npc]={Tool={Id=id,Model={Parent=npc.Model}}} return true end
assert(gear:prepareCombat(r,now) and equipped[1]=="a")
assert(gear:prepareCombat(r,now+.1) and #equipped==1)
r.Owned.a=nil
assert(gear:prepareCombat(r,now+3) and equipped[2]=="z")
assert(gear:attackRange(r)==18)
print("PASS: weapon damage provokes only actual living victim/current attacker, no failed damage grudge, weapon equipped from NPC-owned inventory")
''')
load(r'''
-- Exercise the actual LocalScript hold loop with cooperative fake input.
local function signal()
    local s={handlers={}}
    function s:Connect(fn)
        self.handlers[fn]=true
        return {Disconnect=function()self.handlers[fn]=nil end}
    end
    function s:Fire(...)for fn in pairs(self.handlers)do fn(...)end end
    return s
end
local tool={Activated=signal(),Deactivated=signal(),Unequipped=signal()}
function tool:IsA(c)return c=="Tool"end
function tool:GetAttribute(k)return k=="WCE_Fists"end
local char={ChildAdded=signal(),ChildRemoved=signal(),down=signal(),Hum={Health=100,Sit=false}}
function char:GetChildren()return {tool}end
function char:FindFirstChildOfClass(c)if c=="Tool" then return tool elseif c=="Humanoid" then return self.Hum end end
function char:GetAttribute()return self.Down end
function char:GetAttributeChangedSignal()return self.down end
tool.Parent=char
local player={Character=char,CharacterAdded=signal(),CharacterRemoving=signal()}
local mouse={} function player:GetMouse()return mouse end
local calls=0
local remote={FireServer=function(_,action,t)assert(action=="PunchSwing" and t==tool) calls=calls+1 end}
local shared={WaitForChild=function(_,n)if n=="Gameplay" then return remote else return n end end}
local UIS={InputBegan=signal(),InputEnded=signal(),WindowFocusReleased=signal(),Pressed=false,
    IsMouseButtonPressed=function(self)return self.Pressed end,GetFocusedTextBox=function()return nil end}
game={GetService=function(_,n)if n=="Players" then return {LocalPlayer=player} elseif n=="ReplicatedStorage" then return {WaitForChild=function()return shared end} else return UIS end end}
Enum={UserInputType={MouseButton1="mouse1"},KeyCode={ButtonR2="r2"},PreferredInput={Gamepad="pad"}}
require=function()return {Punch={Cooldown=.75}}end
local runners={}
task={spawn=function(fn)local c=coroutine.create(fn) local ok,e=coroutine.resume(c) assert(ok,e) runners[#runners+1]=c end,
    wait=function(t)assert(t>=.75) coroutine.yield()end}
local function step()
    for i=#runners,1,-1 do
        local c=runners[i]
        if coroutine.status(c)~="dead" then local ok,e=coroutine.resume(c) assert(ok,e) end
        if coroutine.status(c)=="dead" then table.remove(runners,i) end
    end
end
assert(load('''+literal(lower((ROOT/"src/client/WCE_Fists.client.lua").read_text()))+r'''))()
local click={UserInputType="mouse1"}
UIS.Pressed=true
UIS.InputBegan:Fire(click,false)
tool.Activated:Fire() -- native + desktop input, one loop only
assert(calls==1)
step() step() step() assert(calls==4)
UIS.Pressed=false UIS.InputEnded:Fire(click)
step() assert(calls==4 and #runners==0)
UIS.Pressed=true UIS.InputBegan:Fire(click,false)
assert(calls==5)
UIS.Pressed=false -- missed release still stops repeating
step() assert(calls==5)
tool.Activated:Fire() -- touch/gamepad native activation
step() assert(calls==7)
tool.Deactivated:Fire() step() assert(calls==7)
UIS.Pressed=true UIS.InputBegan:Fire(click,false)
assert(calls==8)
UIS.WindowFocusReleased:Fire() step() assert(calls==8)
UIS.InputBegan:Fire(click,true) step() assert(calls==8)
mouse.Target={GetAttribute=function(_,k)return k=="WCE_NativeVendingKey" end}
UIS.InputBegan:Fire(click,false) tool.Activated:Fire() assert(calls==8)
mouse.Target=nil
UIS.InputBegan:Fire(click,false) assert(calls==9)
tool.Parent={} char.ChildRemoved:Fire(tool)
step() assert(calls==9 and #runners==0)
print("PASS: real client hold loop repeats on empty-space click, no native double-fire, release/lost release/focus/processed GUI/unequip safety")
''')
load(r'''
local W='''+module("WeaponAnimations")+r'''
local queue={}
task={delay=function(_,f)queue[#queue+1]=f end}
math.clamp=function(v,a,b)return math.min(b,math.max(a,v))end
local track={Length=.5,IsPlaying=false,Play=function(self,fade,weight,speed)self.IsPlaying=true self.Weight=weight end,Stop=function(self)self.IsPlaying=false end,Destroy=function(self)self.Destroyed=true end}
local e={AttackTrack=track,AttackDuration=.48}
W.play(e) assert(track.IsPlaying and track.Weight>0 and track.Weight<1)
W.clear(e,true) assert(track.IsPlaying and not track.Destroyed and not e.AttackTrack)
for _,f in ipairs(queue)do f()end
assert(track.Destroyed and not track.IsPlaying)
print("PASS: weapon attacks blend with movement, last fish release keeps its animation briefly and disposes it")
''')
assert 'staff:report' not in (ROOT/"src/server/Punch.lua").read_text()
assert 'staff:report' not in (ROOT/"src/server/MerchGear.lua").read_text()
load(r'''
-- Real impact and travel functions, deterministic engine fakes.
local mt={}
local v
function mt.__add(a,b)return v(a.X+b.X,a.Y+b.Y,a.Z+b.Z)end
function mt.__sub(a,b)return v(a.X-b.X,a.Y-b.Y,a.Z-b.Z)end
function mt.__mul(a,b)return v(a.X*b,a.Y*b,a.Z*b)end
function mt.__index(a,k)
    local length=math.sqrt(a.X*a.X+a.Y*a.Y+a.Z*a.Z)
    if k=="Magnitude" then return length elseif k=="Unit" then return v(a.X/length,a.Y/length,a.Z/length)end
end
v=function(x,y,z)return setmetatable({X=x,Y=y,Z=z},mt)end
Vector3={new=v}
CFrame={lookAt=function(a,b)return {Position=a}end}
workspace={}
local function model(x,player)
    local m={Parent=workspace,Player=player,Attrs={}}
    function m:GetAttribute(k)return self.Attrs[k]end
    function m:IsDescendantOf()return self.Parent~=nil end
    local root={Position=v(x,0,0),AssemblyMass=2}
    function root:ApplyImpulse(i)self.Impulse=i end
    local h={Health=100,MaxHealth=100}
    m.Root=root m.Hum=h
    function m:FindFirstChildOfClass()return h end
    return m
end
local caster=model(0,true) caster.Hum.Health=50
local target,near,far,safe=model(5),model(7),model(20),model(6)
local player={Character=caster}
local U={part=function(m)return m.Root end,isDown=function()return false end,isClear=function()return true end}
local players={GetPlayerFromCharacter=function(_,m)return m.Player and player end}
game={GetService=function(_,name)return name=="Players" and players or {}end}
script={Parent={Util="util",EventAudio="audio"}}
require=function(n)return n=="util" and U or {}end
local P='''+module("CombatProjectiles")+r'''
local G='''+module("MerchGear")+r'''
local registry={}
for _,m in ipairs({target,near,far,safe})do registry[m]={Model=m,Root=m.Root,Hum=m.Hum}end
local frost,hits=0,0
local ctx={profiles={get=function()return {}end},npcs={byModel=registry,actor=function(_,m)return registry[m] end},staff={staff={}},
    hotel={anyRoomAt=function(_,p)return p==safe.Root.Position end},
    ragdolls={knockdown=function(_,m,t)assert(m==target and (t==2 or t==1)) frost=frost+1 end}}
local p=setmetatable({ctx=ctx,gear=setmetatable({ctx=ctx,damage=function(_,m,h,d,source,character)assert(source==player and character==caster or source==nil and character==far) h.Health=h.Health-d hits=hits+1 return true end},G),
    records={},count=0,cfg={MaxActive=8}},P)
function p:burst()end
local grove=0
function p:grove(rec,pos)assert(rec.Spec.Grove==5) grove=grove+1 end
local function record(kind)
    return {Kind=kind,Spec=P.spec(kind,{LaserSpeed=85,LaserRange=45},8),Character=caster,Player=player,Velocity=v(10,0,0)}
end
p:hit(record("Meteor"),target,target.Root.Position)
assert(target.Hum.Health==84 and near.Hum.Health==84 and far.Hum.Health==100 and safe.Hum.Health==100 and hits==2)
p:hit(record("Woodland"),target,target.Root.Position)
assert(target.Hum.Health==80 and caster.Hum.Health==50 and grove==1)
p:hit(record("Ice"),target,target.Root.Position)
assert(frost==1 and target.Hum.Health==70)
p:hit(record("Wind"),target,target.Root.Position)
assert(target.Root.Impulse.X==180 and target.Hum.Health==63 and frost==2)
local before=hits
local ambient=record("Laser") ambient.Ambient=true
p:hit(ambient,target,target.Root.Position) assert(hits==before)
p:hit(record("Laser"),safe,safe.Root.Position) assert(hits==before)
local other=model(4,true) p:hit(record("Laser"),other,other.Root.Position) assert(hits==before)
local bolt=record("Laser") bolt.Position=v(0,0,0) bolt.Velocity=v(85,0,0) bolt.Gravity=0 bolt.Distance=0 bolt.Expires=5
bolt.Part={Parent=workspace,Destroy=function(self)self.Parent=nil end}
p.records[bolt]=true p.count=1
function p:trace(r,delta)
    if r.Position.X+delta.X>=5 then return {Position=v(5,0,0),Normal=v(-1,0,0)},target end
end
p:tick(.02,1) assert(p.count==1 and hits==before and bolt.Part.CFrame.Position.X>0)
p:tick(.02,1.02) assert(p.count==1 and hits==before)
p:tick(.02,1.04) assert(p.count==0 and hits==before+1 and target.Hum.Health==55 and not bolt.Part.Parent)
-- Meteor reaches horizontal range in midair; it remains active until a real surface.
local meteor=record("Meteor")
meteor.Position=v(44.9,12,0) meteor.Velocity=v(37,-5,0) meteor.Gravity=48 meteor.Distance=44.9 meteor.Expires=10
meteor.Part={Parent=workspace,Destroy=function(self) self.Parent=nil end}
p.records[meteor]=true p.count=1
local bursts=0
function p:burst(r,pos) bursts=bursts+1 end
function p:trace(r,delta)
    if r.Position.Y+delta.Y<=0 then return {Position=v(r.Position.X,0,0),Normal=v(0,1,0)},nil end
end
p:tick(.1,2)
assert(p.count==1 and bursts==0 and meteor.Position.Y>0 and meteor.Velocity.X==0)
for i=1,20 do p:tick(.1,2+i*.1) end
assert(p.count==0 and bursts==1)
-- Safety expiration is cleanup, not a fabricated impact.
local lost=record("Meteor")
lost.Part={Parent=workspace,Destroy=function(self) self.Parent=nil end} lost.Expires=1
p.records[lost]=true p.count=1 p:tick(.1,9)
assert(p.count==0 and bursts==1)
local pos,vel=P.advance(v(0,0,0),v(10,10,0),20,.5)
assert(pos.X==5 and pos.Y==2.5 and vel.Y==0)
local npc={Kind="Laser",Spec=P.spec("Laser",{LaserSpeed=85,LaserRange=45},8),Character=far,Target=target,Velocity=v(10,0,0)}
local old=near.Hum.Health
p:hit(npc,near,near.Root.Position)
assert(near.Hum.Health==old-8)
npc.Ambient=true
p:hit(npc,near,near.Root.Position)
assert(near.Hum.Health==old-16)
assert(not p.gear:canHit(caster,nil,far,target,false))
assert(p.gear:canHit(caster,nil,far,caster,false))
assert(not p.gear:canHit(caster,nil,far,caster,true))
assert(not p.gear:canHit(other,player,caster,nil,false))
ctx.panels={canPvP=function(_,a,b)return a==caster and b==other end}
assert(p.gear:canHit(other,player,caster,nil,false))
assert(not p.gear:canHit(other,player,caster,nil,true))
ctx.panels=nil
print("PASS: NPC-targeted and indiscriminate projectiles hit real bystanders; practice and unrelated player hits remain isolated")
local ranged={LaserSpeed=230,LaserRange=425,MagicRange=425}
for _,name in ipairs({"Laser","Woodland","Ice","Wind"}) do
    local spec=P.spec(name,ranged,8)
    assert(spec.Range>=400 and P.lifetime(name,spec)>spec.Range/spec.Speed)
end
assert(P.spec("Meteor",ranged,8).Range==45)
-- Actual stepped bolt collides over 400 studs away and expires cleanly beyond 425.
local farBolt=record("Laser")
farBolt.Spec=P.spec("Laser",ranged,8) farBolt.Position=v(0,0,0) farBolt.Velocity=v(230,0,0)
farBolt.Distance=0 farBolt.Gravity=0 farBolt.Expires=P.lifetime("Laser",farBolt.Spec)
farBolt.Part={Parent=workspace,Destroy=function(self)self.Parent=nil end}
p.records[farBolt]=true p.count=1
function p:trace(r,delta)
    if r.Position.X+delta.X>=410 then return {Position=v(410,0,0),Normal=v(-1,0,0)},nil end
end
local prev=bursts
for i=1,25 do p:tick(.1,i*.1) end
assert(p.count==0 and bursts==prev+1)
p.count=8 assert(not p:shoot("Laser",v(0,0,0),v(1,0,0),caster,player))
print("PASS: swept impacts beyond 400 studs, range-dependent lifetime, meteor range boundary descends without explosion, actual collision bursts once, expiration only cleans up, woodland grove, ice and wind knockdown, hotel/PvP/ambient immunity")
''')
load(r'''
local player,profile={}, {Inventory={}}
local hints,states,allowed=0,0,true
local model={Parent=true,Destroy=function(self)self.Parent=nil end}
local body={Position=0,Parent=model}
local root={Position=0}
local U={canInteract=function()return allowed end,root=function()return root end,isDown=function()return false end}
local players={GetPlayers=function()return {player}end}
game={GetService=function(_,n)return n=="Players" and players or {}end}
U.integer=function(v,lo,hi)return type(v)=="number" and v%1==0 and v>=lo and v<=hi end
script={Parent={Util="util",MerchantArt="art",ArrivalData="arrival"}}
require=function(n)return n=="util" and U or {}end
local Arrival='''+module("ArrivalData")+r'''
require=function(n)return n=="util" and U or n=="arrival" and Arrival or {}end
local D='''+module("DroppedGear")+r'''
local ctx={profiles={get=function()return profile end},config={MaxItemCount=2,Items={staff={Name="Magic staff"}}},
    notice=function()hints=hints+1 end,state=function()states=states+1 end}
local d=setmetatable({ctx=ctx,cfg={ClickRange=10,HintRange=4,HintCooldown=10},records={},hint={}},D)
-- Mock distance as a property-bearing subtraction result.
local pos=setmetatable({},{__sub=function()return {Magnitude=1}end})
body.Position=pos root.Position=pos
local rec={Model=model,Body=body,Id="staff",Expires=100}
d.records[model]=rec
player.Character={}
d:tick(1) assert(hints==1 and not profile.Inventory.staff and d.records[model]==rec)
d:tick(2) assert(hints==1 and not profile.Inventory.staff)
allowed=false assert(not d:claim(rec,player,3))
allowed=true profile.Inventory.staff=2 assert(not d:claim(rec,player,3))
profile.Inventory.staff=1
assert(d:claim(rec,player,3) and profile.Inventory.staff==2 and states==1 and not model.Parent)
assert(not d:claim(rec,player,3) and profile.Inventory.staff==2)
ctx.config.Items.soda={Name="Soda"}
ctx.config.MiniEvents={SpillItems={"soda"},MaxSpilledItems=24}
local function spill()
    local m={Parent=true,Destroy=function(self)self.Parent=nil end}
    local b={Parent=m,Position=pos}
    local x={Model=m,Body=b,Id="soda",Expires=math.huge,Spill=true}
    d.records[m]=x return x
end
local a,b=spill(),spill()
assert(d:spillCount()==2)
d:tick(9000) assert(d:spillCount()==2)
assert(d:claim(a,player,9000) and d:claim(b,player,9000))
assert(profile.Inventory.soda==2 and d:spillCount()==0)
assert(not d:claim(a,player,9000))
print("PASS: proximity only hints, validated click collects exactly one item, capacity/reach/duplicate gates, persistent spills allow consecutive claims after arbitrary elapsed time")
''')
load(r'''
-- Board refresh replaces avatar instances rather than mutating the old dummy.
local requests,queue={},{}
local function signalModel(id)
    local root={Position={Y=3},CFrame={ToObjectSpace=function()return 1 end}}
    function root:IsA(c)return c=="BasePart"end
    local hum={}
    local m={Root=root,Hum=hum,Id=id,Attrs={}}
    function m:IsA(c)return c=="Model"end
    function m:FindFirstChild(n)if n=="HumanoidRootPart" then return root end end
    function m:FindFirstChildOfClass()return hum end
    function m:SetAttribute(k,val)self.Attrs[k]=val end
    function m:GetDescendants()return {}end
    function m:GetPivot()return 1 end
    function m:PivotTo(cf)self.Pose=cf end
    function m:Destroy()self.Destroyed=true self.Parent=nil end
    return m
end
local made={}
local players={CreateHumanoidModelFromUserIdAsync=function(_,id)requests[#requests+1]=id local m=signalModel(id) made[id]=m return m end}
game={GetService=function(_,name)return name=="Players" and players or {}end}
Vector3={new=function()end}
CFrame={new=function()return 1 end}
Enum={HumanoidDisplayDistanceType={None="None"}}
script={Parent={Util="util"}}
require=function()return {warn=function(e)error(e)end}end
task={spawn=function(fn)queue[#queue+1]=fn end}
os.clock=function()return 100 end
local A='''+module("TimeBoardArt")+r'''
local board={Model={Parent=true},Pedestal={Position={X=0,Z=0},Floor=0,Rotation=1}}
A.updateAvatar(board,11)
A.updateAvatar(board,22) -- request changes while first load pending
queue[1]() assert(made[11].Destroyed and not board.TopAvatar and not board.TopId)
A.updateAvatar(board,22) queue[2]()
assert(board.TopId==22 and board.TopAvatar==made[22] and made[22].Attrs.WCE_RankedUserId==22)
A.updateAvatar(board,22) assert(#queue==2)
A.updateAvatar(board,33) assert(made[22].Destroyed and not board.TopId)
queue[3]() assert(board.TopId==33 and board.TopAvatar.Id==33)
A.updateAvatar(board,nil) assert(made[33].Destroyed and not board.TopAvatar)
print("PASS: exact ranked user model replacement, stale request discarded, no placeholder-clothes apply, no duplicate load")
''')
# Both exact asset manifest and catalog must agree; no synthetic stand references.
load(r'''
game={GetService=function()return {FindFirstChild=function()return nil end}end}
Vector3={new=function()end}
script={Parent={WaitForChild=function()return nil end}}
require=function()return {}end
local A='''+module("ExactAssets")+r'''
local c=assert(load('''+literal(lower((ROOT/"src/shared/Config.lua").read_text()))+r'''))()
local expected={meteor_staff=7009496785,woodland_staff=10452348262,ice_staff=7894228999,wind_staff=2779544337}
for id,asset in pairs(expected) do
    local item=c.Items[id]
    assert(item.Category=="Magic" and item.Permit=="magic" and item.GearKind=="Magic" and A.idFor(item)==asset)
end
assert(c.Permits.magic.Requires=="medieval_weapons" and A.idFor({Template="StaffVisor"})==7643409)
assert(c.WeaponAnimations.Sword.R6==32659706 and c.WeaponAnimations.Sword.R15==13978504790 and c.WeaponAnimations.Carry.R6==182393478 and c.WeaponAnimations.Carry.R15==507768375)
print("PASS: all four exact magic asset IDs, visor ID, permit/category and official sword/carry animation mapping")
''')

# v1.1.12: test real transfer/identity/carry functions with deterministic engine fakes.
load(r'''
table.find=function(t,v) for i,x in ipairs(t) do if x==v then return i end end end
local rules='''+module("StandRules")+r'''
local cfg={Booth={LargeRentalPrice=80},Items={shirt={WearSlot="Shirt"},sword={Category="Weapon"}}}
local old={Large=true,Listings={shirt=42,sword=99}}
local small={Large=false}
local large={Large=true}
assert(rules.movePlan(cfg,old,large).Fee==0)
assert(rules.movePlan(cfg,old,large).Listings.sword==99)
assert(not rules.movePlan(cfg,old,small).Listings)
assert(not rules.movePlan(cfg,old,small,"Invalid").Listings)
local plan=rules.movePlan(cfg,old,small,"Weapon")
assert(plan.Fee==0 and plan.Keep=="Weapon" and plan.Listings.sword==99 and not plan.Listings.shirt)
assert(rules.movePlan(cfg,{Large=false,Listings={shirt=42}},large).Fee==80)
assert(old.Listings.shirt==42 and old.Listings.sword==99)

workspace={}
game={GetService=function()return {}end}
script={Parent={StandRules="rules",CrowdTuning="tuning",Util="util"}}
require=function(n)
    if n=="rules" then return rules elseif n=="tuning" then return {StandSessionSeconds=30} end
    return {warn=function()end}
end
local B='''+module("Booths")+r'''
local p={DisplayName="Seller"}
local function part()
    local a={}
    return {IsDescendantOf=function()return true end,GetAttribute=function(_,k)return a[k]end,
        SetAttribute=function(_,k,v)a[k]=v end}
end
old.Id=1 old.Part=part() old.Owner=p old.Name="Old" old.SaleStats={Gross=80,Units=1,NPCOrders=1,PeerOrders=0,Rent=80}
old.Part:SetAttribute("WCE_NPCUnitsSold",1)
small.Part=part() small.Id=2 small.Listings={}
large.Part=part() large.Id=3 large.Listings={}
local account={Money=100,Inventory={shirt=4,sword=2}} local visitor={Booth=old}
local ctx={config=cfg,profiles={get=function()return account end},
    notice=function()end,state=function()end,commerce={dealerOpen=function()return true end},
    npcs={records={visitor},releaseShop=function(_,r)r.Booth=nil end}}
local b=setmetatable({ctx=ctx,owned={[p]=old},sessions={},session=function(self)return self.Selected end,
    show=function()end,refresh=function()end},B)
b.Selected=small
b:move(p,2,nil,0) assert(old.Owner==p and not small.Owner)
b:move(p,2,"Weapon",0)
assert(not old.Owner and small.Owner==p and b.owned[p]==small and not visitor.Booth)
assert(small.Listings.sword==99 and not small.Listings.shirt and small.SaleStats.Gross==80 and small.SaleStats.Rent==80)
assert(account.Money==100 and account.Inventory.shirt==4 and account.Inventory.sword==2)
b.Selected=large
b:move(p,3,nil,0) assert(small.Owner==p and not large.Owner and account.Money==100)
b:move(p,3,nil,80) assert(large.Owner==p and not small.Owner and account.Money==20 and large.SaleStats.Rent==160)
b:move(p,3,nil,80) assert(account.Money==20 and large.Listings.sword==99)
print("PASS: stand move preserves prices, inventory, sales, category capacity, shoppers and atomic upgrade fee")
''')
load(r'''
game={GetService=function()return {}end}
script={Parent={Util="util"}} require=function()return {}end
Enum={HumanoidHealthDisplayType={AlwaysOff="Off"},HumanoidDisplayDistanceType={None="None"}}
local I='''+module("Identity")+r'''
local health,death
local hum={Health=100,HealthDisplayType="On",HealthDisplayDistance=50,
    HealthChanged={Connect=function(_,fn)health=fn end},Died={Connect=function(_,fn)death=fn end}}
local i=setmetatable({HealthWatched={}},I)
i:watchNPCHealth(hum) assert(hum.HealthDisplayType=="On")
hum.Health=0 health()
assert(hum.HealthDisplayType=="Off" and hum.HealthDisplayDistance==0 and hum.DisplayDistanceType=="None")
death()
print("PASS: alive NPC keeps health bar; zero-health change immediately hides native display")
''')
load(r'''
local W='''+module("WeaponAnimations")+r'''
Enum={AnimationPriority={Action="Action",Action2="Action2"},HumanoidRigType={R15="R15"}}
task={spawn=function(fn)fn()end}
Instance={new=function()return {Destroy=function()end}end}
local a={LoadAnimation=function()
    return {Play=function(self)self.IsPlaying=true end,Stop=function(self)self.IsPlaying=false end}
end}
local hum={RigType="R6",FindFirstChildOfClass=function()return a end}
local model={Parent={},GetAttribute=function()end}
local c={config={WeaponAnimations={Carry={R6=123},Sword={R6=456}}}}
local knight={NPC=true,NativeKnight=true,Model=model}
local buyer={NPC=true,Model=model}
W.load(c,knight,{GearKind="Sword"},hum)
W.load(c,buyer,{GearKind="Sword"},hum)
assert(knight.AttackTrack and not knight.CarryTrack)
assert(buyer.AttackTrack and buyer.CarryTrack and buyer.CarryTrack.IsPlaying and buyer.CarryWeight==1)
print("PASS: knight retains stock swing but bypasses generic carry; ordinary buyer retains carry")
''')


# v1.1.13: look limits, head-first threshold and separate Studio stores.
load(r'''
math.clamp=function(v,a,b)return math.max(a,math.min(v,b))end
math.atan2=math.atan
local R=assert(load('''+literal(lower((ROOT/"src/shared/LookRules.lua").read_text()))+r'''))()
local c={HeadYaw=70,BodyStart=60,PitchLimit=85,HipTilt=15}
local rad=math.rad
assert(R.turn(c,rad(20),.05,false)==0)
assert(R.turn(c,rad(80),.05,false)>0 and R.turn(c,rad(-80),.05,false)<0)
assert(R.turn(c,rad(20),.05,true)==rad(20))
local y,p,t=R.pose(c,rad(180),rad(90))
assert(math.abs(y-rad(70))<.0001 and t<=rad(15)+.0001 and math.abs(p+t-rad(85))<.0001)
assert(R.valid(c,y,p,t) and not R.valid(c,math.huge,0,0) and not R.valid(c,0,0,rad(16)))
assert(not R.valid(c,0,rad(85),rad(15)))
-- Travel direction aligned with camera: small head turn becomes body turn.
assert(math.abs(R.travelTurn(c,rad(20),rad(20),1,.05,false)-rad(20))<.001)
assert(R.travelTurn(c,rad(20),rad(110),1,.05,false)==0)
assert(R.travelTurn(c,rad(20),rad(-160),1,.05,false)==0)
assert(R.travelTurn(c,rad(40),0,0,.05,true)>0)
print("PASS: head-only small turns, bounded head yaw and hip pitch, body catch-up and pose validation")
''')
load(r'''
local studio=true
local players={}
local names={}
local stored={}
local deny=false
local function store(name)
    names[#names+1]=name
    return {GetAsync=function()if deny then error("API access disabled")end end,
        UpdateAsync=function(_,key,fn) local value=fn(stored[key]); if value then stored[key]=value end return value end}
end
game={GetService=function(_,name)
    if name=="Players" then return players elseif name=="RunService" then return {IsStudio=function()return studio end}
    elseif name=="DataStoreService" then return {GetDataStore=function(_,n)return store(n)end} end
    return {}
end}
script={Parent={}} require=function()return {}end
task={wait=function()end,spawn=function(fn)fn()end}
warn=function()end
local P='''+module("Profiles")+r'''
local cfg={SaveInStudio=true,StudioDataStoreName="Test_Player",StudioTradeJournalName="Test_Trade",
    DataStoreName="Live_Player",TradeJournalName="Live_Trade",LeaseSeconds=180,AllowPersistentPeerSales=false}
local s=P.new(cfg)
assert(s.studio and s.testStore and s.persistent and names[1]=="Test_Player" and names[2]=="Test_Trade")
s:checkStudio() assert(s.StudioChecked and s:peerAllowed())
local p={Parent=players,Kick=function(self,msg)self.Kicked=msg end}
s.clean=function()return {Money=400,Inventory={starter=4}}end
local r={Data={Money=900,Inventory={}},Key="test",Token="lease",LastSave=os.time()}
s.records[p]=r stored.test={Data=r.Data,Lock={Token=r.Token}}
assert(s:resetStudio(p) and p.Kicked and r.Closing and r.Data.Money==400 and stored.test.Data.Money==400)
assert(stored.test.Lock.Token=="lease" and not s:get(p))
deny=true
local fallback=P.new(cfg)
fallback:checkStudio()
assert(not fallback.persistent and not fallback.testStore and not fallback.store)
studio=false
local live=P.new(cfg)
assert(live.persistent and not live.testStore and names[#names-1]=="Live_Player" and names[#names]=="Live_Trade")
assert(not live:resetStudio(p))
print("PASS: isolated Studio namespace, lease-checked reset, safe session-only fallback and no live reset")
''')


# v1.1.14: passive NPC weld must reproduce Tool grip, not R6 accessory axes.
load(r'''
game={GetService=function()return {}end}
Vector3={new=function(x,y,z)return {X=x,Y=y,Z=z}end}
script={Parent={}}
require=function()return {}end
local meta={}
meta.__mul=function(a,b)
    return setmetatable({x=a.x+b.x,y=a.y+b.y,z=a.z+b.z,rx=a.rx+b.rx},meta)
end
local function frame(x,y,z,rx)
    return setmetatable({x=x,y=y,z=z,rx=rx},meta)
end
CFrame={new=function(x,y,z)return frame(x,y,z,0)end,
        Angles=function(x,y,z)return frame(0,0,0,x)end}
typeof=function(v)return getmetatable(v)==meta and "CFrame" or type(v)end
local G='''+module("MerchGear")+r'''
local r6Attachment={CFrame=frame(0,-1,0,0),IsA=function(_,kind)return kind=="Attachment"end}
local r15Attachment={CFrame=frame(.04,-.2,.06,-math.pi/2),IsA=r6Attachment.IsA}
local function hand(name,h,attachment)
    return {Name=name,Size={Y=h},FindFirstChild=function(_,n)
        assert(n=="RightGripAttachment")
        return attachment
    end}
end
local original=frame(.12,.4,.3,.7)
local tool={Grip=original,Attrs={},GetAttribute=function(self,n)return self.Attrs[n]end}
local c0,c1=G.npcGripFrames(tool,hand("Right Arm",2,r6Attachment))
assert(c0.y==-1 and math.abs(c0.rx+math.pi/2)<.00001 and c1==original)
assert(r6Attachment.CFrame.rx==0 and tool.Grip==original)
-- An already-corrected custom R6 accessory attachment must not receive a second rotation.
r6Attachment.CFrame=frame(0,-1,0,-math.pi/2)
c0,c1=G.npcGripFrames(tool,hand("Right Arm",2,r6Attachment))
assert(math.abs(c0.rx+math.pi/2)<.00001)
c0,c1=G.npcGripFrames(tool,hand("Right Arm",3,nil))
assert(c0.y==-1.5 and math.abs(c0.rx+math.pi/2)<.00001)
c0,c1=G.npcGripFrames(tool,hand("RightHand",.5,r15Attachment))
assert(c0==r15Attachment.CFrame and c1==original)
c0,c1=G.npcGripFrames(tool,hand("RightHand",.5,nil))
assert(c0.y==-.25 and math.abs(c0.rx+math.pi/2)<.00001)
local override=frame(0,0,0,.3)
tool.Attrs.WCE_NPCGripR6=override
c0,c1=G.npcGripFrames(tool,hand("Right Arm",2,nil))
assert(c1==override and tool.Grip==original)
c0,c1=G.npcGripFrames(tool,hand("RightHand",.5,r15Attachment))
assert(c1==original)
tool.Attrs.WCE_NPCGripR6="invalid"
c0,c1=G.npcGripFrames(tool,hand("Right Arm",2,nil))
assert(c1==original)
print("PASS: native R6 grip frame, R15 attachment orientation, missing attachment fallback, isolated per-tool override")
''')

# v1.1.15: category manifest / permit linkage and existing stock fallback readiness.
load(r'''
game={GetService=function()return {FindFirstChild=function()return nil end}end}
Vector3={new=function()end}
script={Parent={WaitForChild=function()return nil end}}
require=function()return {}end
local A='''+module("ExactAssets")+r'''
local c=assert(load('''+literal(lower((ROOT/"src/shared/Config.lua").read_text()))+r'''))()
local expected={grenades=3,toys=2,coils=3,potions=3}
for permit,want in pairs(expected) do
    local n=0
    assert(c.Permits[permit].Topic.Challenge and not c.Permits[permit].Topic.Cues)
    for id,item in pairs(c.Items) do
        if item.Permit==permit then
            assert(item.GearKind and item.Effect and item.ShopPrice and A.idFor(item)==item.AssetId)
            n=n+1
        end
    end
    assert(n==want)
end
assert(c.Permits.coils.Fee>=800 and c.Permits.coils.Requires=="potions")
assert(c.Booth.NPCPremiumBudget>=math.ceil(c.Items.fusion_coil.ShopPrice*1.15))
print("PASS: new catalog, all four permits, training challenges, premium buyers can afford expensive coils")
''')
load(r'''
local created,removed,animations=0,0,0
local function tool()
    created=created+1
    local t={Attrs={},Activated={Connect=function()return {Disconnect=function()end}end}}
    function t:AddTag()end
    function t:SetAttribute(k,v)self.Attrs[k]=v end
    function t:Destroy() self.Parent=nil removed=removed+1 end
    return t
end
game={GetService=function()return {}end}
Vector3={new=function()end}
local Access='''+module("EquipmentAccess")+r'''
script={Parent={MerchantArt="art",WeaponAnimations="anim",EquipmentAccess="access"}}
require=function(n)
    if n=="art" then return {tool=tool}
    elseif n=="access" then return Access
    elseif n=="anim" then return {load=function()animations=animations+1 end,clear=function()end,gunGrip=function(t)return t.Grip end} end
    return {}
end
local G='''+module("MerchGear")+r'''
Enum={HumanoidRigType={R15="R15"}}
local h={Health=100,RigType="R6"}
local char={FindFirstChildOfClass=function()return h end}
local bag={}
local p={Character=char,FindFirstChildOfClass=function()return bag end}
local r={Player=p,Tools={},Selected={}}
local cfg={Items={a={Name="Sword",GearKind="Sword"},b={Name="Potion",GearKind="Potion"},hat={WearSlot="Hat"},pet={GearKind="Pet"},gun={Name="Gun",GearKind="Gun",Permit="weapons"},exclusive={GearKind="Toy",Permit="weapons",EarlyReward=true},locked={GearKind="Magic",Permit="magic"}}}
local ctx={config=cfg}
local g=setmetatable({ctx=ctx,players={[p]=r}},G)
local data={Inventory={a=5,b=1,hat=4,pet=1},Permits={weapons="Granted"}}
g:sync(p,data)
assert(created==0 and not next(r.Tools))
assert(data.EquipmentAccess.a and data.EquipmentAccess.pet and not data.EquipmentAccess.b)
local available=Access.available(data,cfg)
assert(available.a=="Free" and available.b=="Consumable" and available.gun=="Free" and not available.locked and not available.exclusive)
local equipment,wardrobe=Access.partition(data,cfg)
assert(equipment.a=="Free" and equipment.gun=="Free" and equipment.b=="Consumable" and equipment.pet=="Free")
assert(equipment.hat==nil and wardrobe.hat=="Free" and not wardrobe.a and not equipment.exclusive)
assert(data.Inventory.hat==4 and Access.canUse(data,cfg,"hat"))

r.Selected.a=true r.Selected.b=true r.Selected.gun=true
g:sync(p,data)
assert(created==3 and r.Tools.a.Model.Parent==bag and r.Tools.b.Model.Parent==bag and not r.Tools.gun.Model.CanBeDropped)
assert(r.Tools.gun.Model.Attrs.WCE_LaserGun==true)
g:sync(p,data) assert(created==3 and removed==0)
r.Tools.a.Model.Parent=char g:sync(p,data) assert(r.Tool.Id=="a" and animations==1)
data.Inventory.a=nil g:sync(p,data) assert(r.Tools.a and r.Tool.Id=="a" and removed==0)
r.Tools.a.Model.Parent=bag r.Tools.b.Model.Parent=char g:sync(p,data) assert(r.Tool.Id=="b" and animations==2)
data.Inventory.b=nil g:sync(p,data) assert(not r.Tools.b and not r.Selected.b and not r.Tool and removed==1)
r.Selected.a=nil g:sync(p,data) assert(not r.Tools.a and removed==2 and Access.canUse(data,cfg,"a"))
assert(not Access.canUse(data,cfg,"b"))
print("PASS: wholesale creates no Tools, separate wardrobe and equipment state, reusable personal gear remains after sale, consumables use live stock, permit and exclusive access enforced")
''')
load(r'''
Vector3={new=function()end}
script={Parent={Util="util"}}
require=function(k) if k=="util" then return {integer=function(v,a,b)return type(v)=="number" and v%1==0 and v>=a and v<=b end} end return {} end
local C='''+module("PanelChallenges")+r'''
local self={}
local panel={Challenge={Mode="Choice",Correct=2}}
assert(C.answer(self,panel,2,0)==true and C.answer(self,panel,1,0)==false and C.answer(self,panel,99,0)==nil)
panel.Challenge={Mode="World",Progress=0}
assert(C.answer(self,panel,1,0)==nil and panel.Challenge.Progress==0)
panel.Challenge={Mode="Walk",Progress=0}
assert(C.answer(self,panel,1,0)==nil)
panel.Challenge={Mode="Timing",StartAt=10,Period=2,WindowStart=.38,WindowEnd=.72}
assert(C.answer(self,panel,1,9)==nil and C.answer(self,panel,1,10.99)==true and C.answer(self,panel,1,11.9)==false)
C.clean(self,panel) assert(not panel.Challenge)
print("PASS: challenge choice and timing are server-validated; world and walking progress cannot be submitted as answers")
''')

load(r'''
game={GetService=function()return {}end}
Vector3={new=function()end}
script={Parent={}}
require=function()return {}end
local P='''+module("BoothPresentation")+r'''
local owner={}
local d={Inventory={sword=5,potion=2}}
local ctx={gear={state=function()return {Tool="sword",Pet="potion"}end}}
assert(P.available(ctx,owner,d,"sword")==5 and P.available(ctx,owner,d,"potion")==2)
local K='''+module("WeaponKitSetup")+r'''
assert(K.classify("Ming_qiang","Polearm")=="Gun")
assert(K.classify("qiang")=="Polearm")
local Chaos='''+module("Chaos")+r'''
assert(Chaos.flood({ctx={config={Events={FloodEnabled=false}}}},nil)==false)
print("PASS: equipped personal copies do not reserve dealer stock, Ming_qiang overrides stale classification, disabled flood refuses manual execution")
''')

# v1.1.17: actual source identity and strict single-account owner gate.
load(r'''
game={CreatorType="User",CreatorId=7123,GetService=function()return {}end}
Enum={CreatorType={User="User",Group="Group"}}
local O='''+module("OwnerAccess")+r'''
assert(O.allowed({UserId=7123}) and not O.allowed({UserId=1}) and not O.allowed(nil))
game.CreatorType="Group" assert(not O.allowed({UserId=7123}))
game.CreatorType="User" game.CreatorId=0 assert(not O.allowed({UserId=0}))
print("PASS: exact individual owner only, group/unpublished/other accounts denied")
Vector3={new=function()end}
local A='''+module("ExactAssets")+r'''
local original=38858219
local actual=3685228857
A.template=function(name)
    if name=="SuspiciousSoda" then return {GetAttribute=function(_,k)if k=="WCE_SourceAssetId" then return actual end end} end
end
local item={Template="SuspiciousSoda",AssetId=original}
local x={Archivable=true,IsA=function(_,name)return name=="Model" end,FindFirstChildWhichIsA=function()return {}end}
local attrs={WCE_SourceAssetId=actual,WCE_AssetRevision=2}
function x:GetAttribute(k)return attrs[k]end
assert(A.idFor(item)==actual and A.productReady(item,x))
attrs.WCE_SourceAssetId=original assert(not A.productReady(item,x))
attrs.WCE_SourceAssetId=actual attrs.WCE_AssetRevision=1 assert(not A.productReady(item,x))
print("PASS: vending/spill use verified actual replacement ID; reject stale and wrong-source art")
''')
load(r'''
local W='''+module("WeaponAnimations")+r'''
Enum={AnimationPriority={Action="Action",Action2="Action2"},HumanoidRigType={R15="R15"}}
math.clamp=function(n,a,b)return math.max(a,math.min(n,b))end
local now=100
os={clock=function()return now end}
local queue={}
task={spawn=function(fn)fn()end,delay=function(t,fn)queue[#queue+1]=fn end}
Instance={new=function()return {Destroy=function()end}end}
local tracks={}
local a={LoadAnimation=function(_,clip)
    local tr={Length=1,Play=function(self)self.IsPlaying=true end,Stop=function(self)self.IsPlaying=false end,Destroy=function(self)self.Destroyed=true end,AdjustWeight=function()end}
    tracks[clip.AnimationId]=tr return tr
end}
local hum={RigType="R6",FindFirstChildOfClass=function()return a end}
local char={}
local ids={WCE_GunHoldAnimationR6=111,WCE_GunFireAnimationR6=222,WCE_GunReloadAnimationR6=333}
local model={Parent=char,GetAttribute=function(_,k)return ids[k]end,SetAttribute=function(_,k,v)ids[k]=v end}
local cfg={config={WeaponAnimations={Carry={R6=123}}}}
local e={Model=model,Character=char,Next=0}
W.load(cfg,e,{GearKind="Gun"},hum)
assert(e.CarryTrack==tracks["rbxassetid://111"] and e.CarryTrack.IsPlaying)
assert(e.AttackTrack==tracks["rbxassetid://222"] and e.ReloadTrack==tracks["rbxassetid://333"])
e.Next=now+3.5 W.play(e) assert(e.AttackTrack.IsPlaying)
now=100.4 queue[1]() assert(e.ReloadTrack.IsPlaying and not e.AttackTrack.IsPlaying)
model.Parent={} W.update(e,true) assert(not e.ReloadTrack.IsPlaying and not e.CarryTrack.IsPlaying)
now=101 model.Parent=char W.update(e,false) assert(e.ReloadTrack.IsPlaying and e.Next==103.5)
now=103.6 W.update(e,false) assert(not e.ReloadTrack.IsPlaying)
W.clear(e) assert(e.Disposed and not e.AttackTrack and not e.ReloadTrack and not e.CarryTrack)
print("PASS: dedicated gun hold/fire/reload tracks, server cooldown unchanged, unequip/reequip and cleanup")
''')
# v1.1.19: room priority, movement, realistic EQ, smoothing and range.
load(r'''
local R=assert(load('''+literal(lower((ROOT/"src/shared/MusicRules.lua").read_text()))+r'''))()
local function v(x,y,z) return {X=x,Y=y,Z=z} end
local function box(x,y,z,sx,sy,sz)
    return {Parent=true,Size=v(sx,sy,sz),
        CFrame={PointToObjectSpace=function(_,q)return v(q.X-x,q.Y-y,q.Z-z)end},
        GetAttribute=function()return nil end}
end
local hall=box(0,0,0,50,14,30)
local panel=box(16,0,0,10,14,10)
local upstairs=box(0,15,0,50,14,30)
local rooms={{Part=hall,Key="Hall",Priority=0},{Part=panel,Key="Panel",Priority=20},{Part=upstairs,Key="Upstairs",Priority=0}}
assert(R.roomAt(rooms,v(0,0,0))=="Hall")
assert(R.roomAt(rooms,v(16,0,0))=="Panel")
assert(R.roomAt(rooms,v(0,15,0))=="Upstairs")
assert(R.roomAt(rooms,v(40,0,0))==nil)
-- Changing the speaker position changes its room without changing its registration.
local cfg={MaxDistance=115,LeakDistance=65,AdjacentVolume=.2,AdjacentLow=-2,AdjacentMid=-17,AdjacentHigh=-34}
local g,l,m,h=R.mix(cfg,10,true,0)
assert(g==1 and l==0 and m==0 and h==0)
local leak,lo,mid,hi=R.mix(cfg,10,false,0)
assert(leak>0 and leak<.2 and lo>mid and mid>hi)
local through,bl,bm,bh=R.mix(cfg,10,true,1)
assert(through==leak and bl==lo and bm==mid and bh==hi)
local partial=R.mix(cfg,10,true,1/3)
assert(partial>leak and partial<1)
assert(R.mix(cfg,70,false,0)==0 and R.mix(cfg,115,true,0)==0)
local a=R.approach(1,leak,.1,.48)
assert(a<1 and a>leak and R.approach(a,leak,.1,.48)<a)
print("PASS: oriented room classification, priority and vertical separation, moved emitters, silence at distance, wall bass preservation and continuous crossfade")
''')

# v1.1.20: unique playlist shuffle, deterministic emitter rotation and
# exclusive server schedule. No real Roblox assets or audio are loaded.
load(r'''
local R=assert(load('''+literal(lower((ROOT/"src/shared/MusicRules.lua").read_text()))+r'''))()
local catalog=assert(load('''+literal(lower((ROOT/"src/shared/MusicCatalog.lua").read_text()))+r'''))()
assert(#catalog==8)
local names={}
for _,song in ipairs(catalog) do
    assert(not names[song.Name] and R.validDuration(song.Duration))
    assert(not song.Name:find("Arcade") and R.assetId(song.Id)) names[song.Name]=true
end
assert(#catalog.PreviousTitles==8 and catalog.PreviousTitles[1]=="Button Room Song")
assert(names["Paparazzi (a)"] and names["Coin Bonus (a)"] and names["Shiny Life A"])
local expected={9042125220,9044702906,9044539308,1843011547,1837768444,1839918406,1845870546,9046274992}
for i,song in ipairs(catalog) do assert(tonumber(song.Id)==expected[i]) end
assert(R.assetId("123456")=="rbxassetid://123456" and not R.assetId(0) and not R.assetId("https://x"))
assert(not R.validDuration(0) and not R.validDuration(math.huge))
local tracks={{Id="rbxassetid://1",Duration=3},{Id="rbxassetid://2",Duration=4},
    {Id="rbxassetid://1",Duration=3},{Id="rbxassetid://3",Duration=5},
    {Id="",Duration=4},{Id="rbxassetid://4",Duration=0}}
local played,last={},nil
local function pick(n) assert(n>=1) return 1 end
local sequence={}
for i=1,9 do
    local song=R.nextTrack(tracks,played,last,pick)
    assert(song.Id~=last) last=song.Id sequence[i]=song.Id
end
for i=1,9,3 do
    assert(sequence[i]~=sequence[i+1] and sequence[i]~=sequence[i+2] and sequence[i+1]~=sequence[i+2])
end
assert(not R.nextTrack({},played,last,pick))
local only=R.nextTrack({tracks[1]},played,last,pick)
assert(only==tracks[1])
assert(R.nextTrack({tracks[1]},played,only.Id,pick)==only)
assert(R.nextSpeaker({3,1,5},nil)==1)
assert(R.nextSpeaker({3,1,5},1)==3)
assert(R.nextSpeaker({3,1,5},3)==5)
assert(R.nextSpeaker({3,1,5},5)==1)
assert(R.nextSpeaker({1,5},3)==5)
assert(R.nextSpeaker({1,5},5)==1)
assert(not R.nextSpeaker({},1))
assert(not R.activeAt({StartAt=10,EndAt=12},9.99))
assert(R.activeAt({StartAt=10,EndAt=12},10))
assert(not R.activeAt({StartAt=10,EndAt=12},12))
print("PASS: eight verified listing IDs; unique shuffled tracks, no repeat at cycle boundaries, single-speaker rotation, deadline")
-- Execute the actual server loop using fake Roblox objects and a clock.
math.clamp=function(x,a,b)return math.max(a,math.min(b,x))end
local now=0
local function instance(class,name,attrs,children)
    local o={Name=name,ClassName=class,Attributes=attrs or {},Children=children or {}}
    function o:IsA(c)return self.ClassName==c end
    function o:GetAttribute(k)return self.Attributes[k]end
    function o:SetAttribute(k,v)self.Attributes[k]=v end
    function o:GetFullName()return self.Name end
    function o:GetChildren()return self.Children end
    function o:FindFirstChild(k,recursive)
        for _,v in ipairs(self.Children) do
            if v.Name==k then return v end
            if recursive then local x=v:FindFirstChild(k,true) if x then return x end end
        end
    end
    function o:IsDescendantOf()return true end
    for _,c in ipairs(o.Children) do c.Parent=o end
    return o
end
local function speaker(name)
    local t=instance("Sound","WCE_Track") t.Playing=true
    local e=instance("Attachment","WCE_SpeakerEmitter",nil,{t})
    local part=instance("BasePart","Part",nil,{e})
    return instance("Model",name,nil,{part})
end
local speakers={speaker("A"),speaker("B"),speaker("C")}
local function track(name,id)
    local t=instance("Sound",name,{DurationSeconds=2})
    t.SoundId=id t.Volume=1 t.Playing=true
    return t
end
local songs={track("One","rbxassetid://1"),track("Two","rbxassetid://2"),track("Bad","")}
local folder=instance("Folder","MusicPlaylist",nil,songs)
local base=instance("Folder","WCEMap",nil,{folder})
local world=instance("Workspace","Workspace",nil,{base})
for _,speaker in ipairs(speakers) do speaker.Parent=world end
function world:GetServerTimeNow()return now end
local shared=instance("Folder","WCE")
function shared:WaitForChild(n)return n end
local state,history,ended={}, {}, {}
local cfg={TrackGapSeconds=.6,StartLeadSeconds=.35,MaxSpeakers=24}
function shared:SetAttribute(k,v)
    assert(k=="WCE_MusicPlayback")
    local nextState={}
    local ids={}
    if v~="" then
        for _,song in ipairs(v) do
            assert(not ids[song.Id],"duplicate song simultaneously")
            ids[song.Id]=true
            assert(song.EndAt>song.StartAt and song.EndAt>now)
            if not state[song.Speaker] or state[song.Speaker].Sequence~=song.Sequence then
                assert(song.StartAt>=now)
                history[#history+1]=song
            end
            nextState[song.Speaker]=song
        end
    end
    for id,old in pairs(state) do if not nextState[id] then ended[#ended+1]=old end end
    state=nextState
end
local services={ReplicatedStorage={WaitForChild=function()return shared end},
    CollectionService={GetTagged=function()return speakers end},
    HttpService={JSONEncode=function(_,v)return v end}}
local env=setmetatable({
    game={GetService=function(_,n)return services[n]end},workspace=world,
    require=function(n) return n=="Config" and {Music=cfg} or R end,
    Random={new=function()return {NextInteger=function(_,a,b)return a end}end},
    task={wait=function(dt)
        local count=0
        for _,sp in ipairs(speakers) do
            local current=state[sp:GetAttribute("WCE_RuntimeMusicId")]
            if current then
                count=count+1
                assert(sp:GetAttribute("WCE_CurrentTrack")==current.Title and sp:GetAttribute("WCE_CurrentTrackId")==current.Id)
            else assert(sp:GetAttribute("WCE_CurrentTrack")==nil and sp:GetAttribute("WCE_CurrentTrackId")==nil) end
        end
        if now==0 then assert(count==2,"both distinct tracks must play at once") end
        now=now+dt
        if now>12 then error("END_TEST",0) end
        if now>=1 then speakers[2]:SetAttribute("WCE_MusicEnabled",false) end
    end},
    print=function()end
},{__index=_G})
local body=assert(load('''+literal(lower((ROOT/"src/server/MusicDirector.server.lua").read_text()))+r''',"director","t",env))
local ok,err=pcall(body)
assert(not ok and err=="END_TEST",tostring(err))
assert(#history>=4 and #ended>=3)
assert(history[1].Speaker==1 and history[2].Speaker==2)
assert(history[1].Id~=history[2].Id)
assert(not songs[1].Playing and not songs[2].Playing)
local third=false
for i=3,#history do
    assert(history[i].Speaker~=2)
    if history[i].Speaker==3 then third=true end
end
assert(third,"unassigned speaker never got a slot")
print("PASS: actual director independently schedules unique song IDs, disables sources, and allocates scarce tracks fairly")
''')
client=(ROOT/"src/client/WCE_RegionalMusic.client.lua").read_text()
assert 'sound.Looped=false' in client
assert 'rec.Sound.TimePosition=elapsed' in client
assert 'now>=state.EndAt' in client and 'updated[id].Sequence~=rec.Sequence' in client
assert 'WCE_MusicVolume' in client and 'used[s.Id]=true' in client
print("PASS: client retains unchanged sources, no duplicate IDs, non-looping playback, shared time resume and per-listener volume")

# v1.1.21: exercise the real setup's playlist portion against editable mock
# instances. Check first install, migration and rerun do not lose authored IDs.
setup=(ROOT/"src/server/MusicSetup.lua").read_text()
playlist_setup=setup[setup.index("local function folder("):setup.index("local function findSlot(")] + setup[setup.index("local soundId=Rules.assetId"):setup.index("local function visible(")] + "\nreturn preparePlaylist"
load(r'''
local Rules=assert(load('''+literal(lower((ROOT/"src/shared/MusicRules.lua").read_text()))+r'''))()
local Catalog=assert(load('''+literal(lower((ROOT/"src/shared/MusicCatalog.lua").read_text()))+r'''))()
local methods={}
function methods:IsA(c) return self.ClassName==c end
function methods:GetAttribute(k) return self.Attributes[k] end
function methods:SetAttribute(k,v) self.Attributes[k]=v end
function methods:GetChildren()
    local result={}
    for _,o in ipairs(self.Children) do result[#result+1]=o end
    return result
end
function methods:FindFirstChild(n)
    for _,o in ipairs(self.Children) do if o.Name==n then return o end end
end
local mt={
    __index=function(o,k)
        if k=="Parent" then return rawget(o,"_parent") end
        return methods[k]
    end,
    __newindex=function(o,k,v)
        if k~="Parent" then rawset(o,k,v) return end
        local old=rawget(o,"_parent")
        if old then for i,c in ipairs(old.Children) do if c==o then table.remove(old.Children,i) break end end end
        rawset(o,"_parent",v)
        if v then v.Children[#v.Children+1]=o end
    end
}
local Instance={new=function(c)
    return setmetatable({ClassName=c,Name=c,Children={},Attributes={},SoundId="",Volume=.5,Playing=false},mt)
end}
local workspace=Instance.new("Workspace")
local base=Instance.new("Folder") base.Name="WCEMap" base.Parent=workspace
local list=Instance.new("Folder") list.Name="MusicPlaylist" list.Parent=base
local old=Instance.new("Sound") old.Name="Button Room Song" old.SoundId="rbxassetid://999" old.Volume=.21
old:SetAttribute("DurationSeconds",54.96) old.Parent=list old.Playing=true
local custom=Instance.new("Sound") custom.Name="Custom track" custom.SoundId="rbxassetid://111"
custom:SetAttribute("DurationSeconds",60) custom.Parent=list
local s=Instance.new("Sound") s.Name=Catalog[1].Name s.SoundId="rbxassetid://888"
s:SetAttribute("DurationSeconds",123) s.Parent=list
local env=setmetatable({workspace=workspace,Instance=Instance,Rules=Rules,Catalog=Catalog},{__index=_G})
local prepare=assert(load('''+literal(lower(playlist_setup))+r''',"setup","t",env))()
local ready,total=prepare()
assert(ready==9 and total==9)
assert(old.Parent==list:FindFirstChild("PreviousUploadSlots") and old.SoundId=="rbxassetid://999" and old.Volume==.21)
assert(not old.Playing and old:GetAttribute("DurationSeconds")==54.96)
assert(custom.Parent==list and s.SoundId=="rbxassetid://888" and s:GetAttribute("DurationSeconds")==123)
for i=2,#Catalog do
    local o=list:FindFirstChild(Catalog[i].Name)
    assert(o and o.SoundId==Rules.assetId(Catalog[i].Id))
end
local cleared=list:FindFirstChild(Catalog[2].Name) cleared.SoundId=""
old.Parent=list -- explicit restoration is respected after the one-time migration
ready,total=prepare()
assert(ready==9 and total==10 and cleared.SoundId=="" and old.Parent==list)
ready,total=prepare({[Catalog[2].Name]="12345"})
assert(ready==10 and total==10 and cleared.SoundId=="rbxassetid://12345")
print("PASS: Creator Store playlist installation, one-time safe archive, custom IDs/durations preserved, repeat setup and explicit override")
''')


# v1.1.22: authored zones, extended room reach and boundary leakage.
load(r'''
local R=assert(load('''+literal(lower((ROOT/"src/shared/MusicRules.lua").read_text()))+r'''))()
local function v(x,y,z)return {X=x,Y=y,Z=z}end
local function room(key,x,y,z,width,height,length,priority)
    return {Key=key,Priority=priority,Part={Parent=true,Size=v(width,height,length),
        CFrame={PointToObjectSpace=function(_,q)return v(q.X-x,q.Y-y,q.Z-z)end},GetAttribute=function()return nil end}}
end
local den=room("WCE_DealerDen",0,8,0,240,16,120,24)
local hallway=room("Hallway",125,8,0,10,16,120,24)
local panel=room("Panel",145,8,0,30,16,120,24)
local old=room("WCE_DealerDen",0,8,0,260,16,160,10)
local upper=room("Upper",0,24,0,240,16,120,24)
local rs={den,hallway,panel,old,upper}
local name,bounds=R.roomAt(rs,v(-110,1,0))
assert(name=="WCE_DealerDen" and bounds==den)
assert(R.roomAt(rs,v(145,1,0))=="Panel")
assert(R.roomAt(rs,v(0,25,0))=="Upper")
assert(R.zoneKey("Dealers Den Zone")=="WCE_DealerDen")
assert(R.zoneKey("Panel Room 1")==nil)
assert(R.outsideDistance(den,v(125,1,0))==5)
assert(R.outsideDistance(den,v(130,20,0))==math.sqrt(116))
local c={MinDistance=60,MaxDistance=260,MaxRoomReach=650,RoomFillFraction=.48,RoomExtraRange=100,
    LegacyMinDistance=14,LegacyMaxDistance=115,LeakDistance=135,AdjacentVolume=.36,
    AdjacentLow=-1.5,AdjacentMid=-13,AdjacentHigh=-29}
local mn,mx=R.distances(c,14,115,den,true)
assert(mn>120 and mx>360 and mx<=650)
local m1,m2=R.distances(c,14,115,nil,true)
assert(m1==60 and m2==260)
local m3,m4=R.distances(c,20,80,den,false)
assert(m3==20 and m4==80)
local normal=R.mix(c,230,true,0,mx)
local leak,bass,mid,high=R.mix(c,235,false,0,mx,5)
local far=R.mix(c,260,false,0,mx,90)
assert(normal>.9 and leak>.33 and leak<normal and far<leak and far>0)
assert(bass>mid and mid>high and high<-25)
assert(R.mix(c,300,false,0,mx,136)==0 and R.mix(c,mx,true,0,mx)==0)
print("PASS: general Zones override legacy bounds, three-dimensional room geometry, auto room fill and adjacent bass measured from the room boundary")
''')

# Real profile acquisition: simulate an in-flight write completing after a
# cancellation and confirm the saved account and other players' leases survive.
load(r'''
local players={}
local fakeClock=0
os={time=function()return 10000 end,clock=function()fakeClock=fakeClock+.01 return fakeClock end}
local studio=false
local stored={player_17={Data={Money=987},LastTrade="keep"}}
local late,foreign=false,false
local p={Parent=players,UserId=17}
local writes=0
local store={GetAsync=function()end}
function store:UpdateAsync(key,fn)
    writes=writes+1
    local value=fn(stored[key])
    if value then stored[key]=value end
    if late and value and value.Lock then
        late=false
        self.profile:cancelLoad(p)
        if foreign then stored[key].Lock={Token="foreign",Expires=os.time()+180} end
    end
    return value
end
game={GetService=function(_,n)
    if n=="Players" then return players elseif n=="RunService" then return {IsStudio=function()return studio end}
    elseif n=="DataStoreService" then return {GetDataStore=function()return store end}
    elseif n=="HttpService" then return {GenerateGUID=function()return "lease" end}end
    return {}
end}
script={Parent={}} require=function()return {}end
warn=function()end
task={wait=function()end,spawn=function(fn)fn()end}
local P='''+module("Profiles")+r'''
local cfg={SaveInStudio=true,StudioDataStoreName="Test_Player",StudioTradeJournalName="Test_Trade",
    DataStoreName="Live_Player",TradeJournalName="Live_Trade",LeaseSeconds=180,Startup={StudioProbeTimeout=.001}}
local function profile()
    local s=P.new(cfg) s.clean=function(_,data)return {Money=data and data.Money or 400}end store.profile=s
    return s
end
local s=profile()
late=true
assert(not s:load(p) and s:get(p)==nil and s.loading[p]==nil)
assert(stored.player_17.Data.Money==987 and stored.player_17.LastTrade=="keep" and stored.player_17.Lock==nil)
s=profile()
late=true foreign=true
assert(not s:load(p) and stored.player_17.Lock.Token=="foreign" and stored.player_17.Data.Money==987)
stored.player_17.Lock=nil
s=profile()
local steps={}
assert(s:load(p,function(message)steps[#steps+1]=message end))
assert(s:get(p).Money==987 and #steps>=2 and not s:load(p))
studio=true
local test=profile()
local queued
-- Simulate a suspended read-only API probe; the queued call runs after timeout.
task={spawn=function(fn)queued=fn end,wait=function()end}
test:checkStudio()
assert(test.StudioChecked and not test.persistent and test.store==nil)
assert(queued) queued()
assert(not test.persistent and not test.testStore)
print("PASS: cancelled late account load releases only its own lease, keeps durable money and trade history; stalled Studio probe fails safely")
''')

# Exercise actual join and snapshot functions with optional feature exceptions,
# early requests and repeated requests; no profile reload or duplicate grants.
main=(ROOT/"src/server/Main.server.lua").read_text()
join_src=main[main.index("local function protectedJoinStep("):main.index("local rate = {}")] + main[main.index("local function playerAdded("):main.index("Players.PlayerRemoving:Connect")] + "\nreturn playerAdded,sendSnapshot"
load(r'''
local players={}
local callbacks={}
local p={UserId=17,Parent=players,Attr={}}
function p:SetAttribute(k,v)self.Attr[k]=v end
function p:Kick(m)self.Kicked=m end
local n={loads=0,notices=0,states=0,grants=0}
local profiles={records={}}
function profiles:get(p)return self.records[p] and {}end
function profiles:load(p,progress)n.loads=n.loads+1 progress("Loading") self.records[p]={}return true end
function profiles:cancelLoad(p)self.cancelled=p end
local ctx={readyPlayers={},joinTickets={},profiles=profiles,
    state=function(self,p)n.states=n.states+1 self.joinTickets[p].SnapshotSent=true return true end,
    send=function()end,notice=function()n.notices=n.notices+1 end,hour=12,
    hotel={status=function()end},commerce={syncCash=function()end},
    panels={syncPlayer=function()error("optional panel sync")end},
    welcome={join=function()end,send=function()end},
    attendance={join=function()error("optional board")end,send=function()end},
    badges={join=function()n.grants=n.grants+1 end},
    monetization={join=function()end,show=function()end}}
local env=setmetatable({Players=players,ctx=ctx,Config={Startup={JoinTimeout=55}},
    U={warn=function()end},task={delay=function(_,fn)callbacks[#callbacks+1]=fn end}},{__index=_G})
local add,snapshot=assert(load('''+literal(lower(join_src))+r''',"join","t",env))()
assert(not snapshot(p) and n.loads==0)
add(p)
assert(p.Attr.WCE_JoinStage==3 and n.grants==1 and n.loads==1 and n.states==1)
assert(ctx.readyPlayers[p] and ctx.joinTickets[p].SnapshotSent)
add(p)
assert(snapshot(p) and snapshot(p) and n.states==3 and n.grants==1 and n.loads==1)
ctx.hotel.status=function()coroutine.yield("slow optional sync")end
local slow=coroutine.create(function() assert(snapshot(p)) end)
local ok,detail=coroutine.resume(slow)
assert(ok and detail=="slow optional sync" and ctx.joinTickets[p].Syncing)
assert(snapshot(p) and n.states==5) -- critical State still reaches the client
assert(coroutine.resume(slow) and not ctx.joinTickets[p].Syncing)
ctx.hotel.status=function()end
ctx.joinTickets[p].Confirmed=true
callbacks[1]()
assert(not p.Kicked and ctx.readyPlayers[p])
local q={Parent=players,UserId=18,Attr={}}
q.SetAttribute=p.SetAttribute q.Kick=p.Kick
-- A client that never acknowledges a sent snapshot gets a real error.
add(q) callbacks[2]()
assert(q.Attr.WCE_JoinError and not ctx.readyPlayers[q] and profiles.cancelled==q)
callbacks[3]()
assert(q.Kicked)
print("PASS: real player join isolates optional failures, retries snapshots without repeating grants, rejects unconfirmed startup after deadline")
''')
client=(ROOT/"src/client/WCE_Client.client.lua").read_text()
loading=(ROOT/"src/first/WCE_Loading.client.lua").read_text()
assert 'account:nextAction(playerGui:GetAttribute("WCE_AccountSynced")==true,' in client
assert client.index('if kind=="State" then account:receive(data) end') < client.index('if not game:IsLoaded() then game.Loaded:Wait() end')
assert 'if action=="ReadyAck" then' in main and 'ticket.Confirmed=true' in main
assert loading.index("gui.Parent=playerGui") < loading.index("First:RemoveDefaultLoadingScreen()")
progress_src=loading[loading.index("local function progress("):loading.index("local previous=5")]+"\nreturn progress"
load(r'''
math.clamp=function(x,a,b)return math.max(a,math.min(b,x))end
local progress=assert(load('''+literal(lower(progress_src))+r'''))()
assert(progress(false,0,0,false,false,false)==5)
local n,done=progress(true,4,3,true,true,true)
assert(n==100 and done)
for _,args in ipairs({{false,4,3,true,true,true},{true,3,3,true,true,true},
    {true,4,2,true,true,true},{true,4,3,false,true,true},{true,4,3,true,false,true},
    {true,4,3,true,true,false}}) do
    local n,done=progress(table.unpack(args)) assert(n<100 and not done)
end
print("PASS: real loading-screen milestones never show 100% without initial replication, server, profile, HUD snapshot and character")
''')
assert 'readZones(workspace:FindFirstChild("Zones") or structure' in (ROOT/"src/client/WCE_RegionalMusic.client.lua").read_text()
assert 'Key="Extra1"' in setup and 'Key="Extra2"' in setup
print("PASS: two additional movable Edit-mode slots, new Zones folder recognized; legacy DealerZones retained")



# v1.1.23: retained initial snapshot, failure recovery, stale acknowledgement.
load(r'''
local I=assert(load('''+literal(lower((ROOT/"src/shared/AccountInbox.lua").read_text()))+r'''))()
local errors=0
local inbox=I.new(function()errors=errors+1 end)
local function packet(n)return {Ready=true,Money=n,Inventory={},Permits={}}end
assert(inbox:nextAction(false,true)=="Ready")
assert(inbox:receive(packet(400)))
assert(inbox:receive(packet(480)))
assert(not inbox:receive({Money=0}) and inbox.Pending.Money==480)
local amounts={}
local fail=true
assert(not inbox:bind(function(data)
    if fail then error("temporary display issue")end
    amounts[#amounts+1]=data.Money
    if data.Money==500 then inbox:receive(packet(501)) end
    return true
end))
assert(not inbox.Applied and errors==1 and inbox.Pending.Money==480)
assert(not inbox:flush() and errors==1)
inbox:receive(packet(499)) -- newer state supersedes failed packet
fail=false
assert(inbox:flush() and inbox.Applied and amounts[1]==499)
assert(inbox:nextAction(false,true)=="Ready" and inbox:nextAction(true,false)=="ReadyAck")
assert(inbox:nextAction(true,true)==nil)
assert(inbox:receive(packet(500)) and amounts[2]==500 and amounts[3]==501)
print("PASS: early snapshots retained, newer state wins, application failures retry, stale server acknowledgement cannot suppress local Ready")
''')

# Exercise actual five-slot installer + candidate-copy selection. No external
# assets or proprietary models are downloaded by the test.
setup=(ROOT/"src/server/MusicSetup.lua").read_text()
slot_src=setup[setup.index("local slots={"):setup.index("local function edit()")]
install_src=slot_src+setup[setup.index("local function copyInstalled("):setup.index("function S.setTrack(")]+"\nreturn S.install"
load(r'''
local world={}
local models={}
local byKey={}
local clones,imports,placements=0,0,0
local selected
local function model(name,key,asset)
    local o={Name=name,Archivable=true,Attr={WCE_MusicKey=key,WCE_SourceAssetId=asset}}
    function o:IsDescendantOf(w)return self.Parent==w or self.Parent and self.Parent.Parent==w end
    function o:GetAttribute(k)return self.Attr[k]end
    function o:SetAttribute(k,v)self.Attr[k]=v end
    function o:GetFullName()return self.Name end
    function o:FindFirstChild()return nil end
    function o:Clone()
        clones=clones+1
        local c=model(self.Name)
        for k,v in pairs(self.Attr) do c.Attr[k]=v end
        return c
    end
    function o:Destroy()self.Parent=nil end
    return o
end
local base={Parent=world}
local speakers={Parent=world}
-- No source IDs on two manually adopted originals. Installer must still
-- reuse the correct original art, not attempt another network download.
for _,v in ipairs({{"Dealer Den Speaker","Dealers"},{"Panel Room 1 Speaker","Panel",470594308},{"Panel Room 2 Boombox","Lounge"}}) do
    local m=model(table.unpack(v))
    m.Parent=speakers
    models[#models+1]=m byKey[v[2]]=m
end
local api={Revision="v1.1.23"}
local env=setmetatable({S=api,workspace=world,Config={Music={MaxRoomReach=650}},
    edit=function()end,preparePlaylist=function()return 8,8 end,
    folder=function(_,name)return name=="MusicSpeakers" and speakers or base end,
    Tags={GetTagged=function()return models end},
    existing=function(key)return byKey[key]end,
    normalize=function(m)return m end,
    import=function()imports=imports+1 return nil end,
    place=function(_,m,s)placements=placements+1 m.Placed=true end,
    configure=function(m,s)
        m.Attr.WCE_MusicKey=s.Key
        if not byKey[s.Key] then models[#models+1]=m byKey[s.Key]=m end
    end,
    game={GetService=function()return {Set=function(_,list)selected=list end}end},
    warn=function()end,print=function()end
},{__index=_G})
local install=assert(load('''+literal(lower(install_src))+r''',"install","t",env))()
local ready,count=install()
assert(ready==5 and count==8 and #models==5 and imports==0 and clones==2 and placements==2)
assert(byKey.Extra1.Name=="Movable Speaker 1" and byKey.Extra2.Name=="Movable Boombox 2")
assert(byKey.Extra2:GetAttribute("WCE_DuplicatedFrom")=="Panel Room 2 Boombox")
assert(byKey.Extra1.Parent==speakers and byKey.Extra2.Parent==speakers)
assert(#selected==2 and selected[1]==byKey.Extra1 and selected[2]==byKey.Extra2)
assert(install()==5 and #models==5 and clones==2 and placements==2 and #selected==2)
print("PASS: five-slot installer reuses existing art including missing provenance; selects both extras; rerun neither duplicates nor moves models")
''')

# v1.1.24: execute the first-render handoff with fake GUI and render services.
# The cover exists before the PlayerGui wait and is mounted before its content;
# the default Roblox screen is removed only after render frames.
loading=(ROOT/"src/first/WCE_Loading.client.lua").read_text()
prefix=loading[:loading.index("local function progress(")]
load(r'''
local playerGui={Name="PlayerGui"}
local created={}
local player={}
local root,cover
local waited,frames,removed=0,0,false
local function instance(cls)
    local o={Class=cls}
    function o:Clone()return instance(cls)end
    created[#created+1]=o
    if cls=="ScreenGui" then root=o end
    if cls=="Frame" and not cover then cover=o end
    if cls=="TextLabel" then assert(root.Parent==playerGui,"cover must already be visible")end
    assert(cls~="CanvasGroup","avoid offscreen render texture for earliest cover")
    return o
end
function player:WaitForChild(n)
    assert(n=="PlayerGui" and root and cover and cover.Parent==root)
    assert(cover.BackgroundTransparency==0 and root.Parent==nil)
    waited=waited+1
    return playerGui
end
local service={Players={LocalPlayer=player},ReplicatedFirst={},ReplicatedStorage={},TweenService={},RunService={RenderStepped={}}}
function service.RunService.RenderStepped:Wait()
    frames=frames+1
    assert(root.Parent==playerGui and cover.BackgroundTransparency==0 and not removed)
end
function service.ReplicatedFirst:RemoveDefaultLoadingScreen()
    assert(waited==1 and frames==2 and root.Parent==playerGui)
    removed=true
end
local env=setmetatable({game={GetService=function(_,n)return service[n]end},
    Instance={new=instance},Color3={fromRGB=function(...)return {...}end},
    Vector2={new=function(...)return {...}end},UDim={new=function(...)return {...}end},
    UDim2={fromScale=function(...)return {...}end,fromOffset=function(...)return {...}end,new=function(...)return {...}end},
    Enum={ScreenInsets={None=1},Font={GothamBold=1,GothamMedium=2,Gotham=3},
        TextXAlignment={Left=1,Right=2},TextYAlignment={Top=1}},
    os={clock=function()return 0 end},print=function()end},{__index=_G})
assert(load('''+literal(lower(prefix))+r''',"loading cover","t",env))()
assert(removed and frames==2 and cover.Class=="Frame")
print("PASS: early opaque frame created before PlayerGui, mounted before content, engine screen removed after rendering handoff")
''')
assert 'GroupTransparency=1' not in loading
assert 'Tween:Create(background,info,{BackgroundTransparency=1})' in loading
# v1.1.25: real drop handler with mocked art and geometry, not a live physics test.
drop=(ROOT/"src/server/DroppedGear.lua").read_text()
handler=drop[drop.index("function D:dropPlayer("):drop.index("function D:spawn(npc")]
load(r'''
local D={}
local p={Character={FindFirstChildOfClass=function()return {Health=100}end}}
local data={Inventory={sword=2}}
local notices={}
local ctx={profiles={get=function(_,player)return player==p and data end},
    config={Items={sword={Name="Sword",GearKind="Sword",Template="Sword"}}},
    notice=function(_,_,msg)notices[#notices+1]=msg end, state=function()end,
    gear={sync=function()end},panels={hosts={}},runtime={}}
local mt={}
local function vec(x,y,z)return setmetatable({X=x,Y=y,Z=z},mt)end
mt.__add=function(a,b)return vec(a.X+b.X,a.Y+b.Y,a.Z+b.Z)end
mt.__mul=function(a,b)return vec(a.X*b,a.Y*b,a.Z*b)end
local root={Position=vec(0,3,0),CFrame={LookVector=vec(0,0,-1)}}
local art={Archivable=true}
local clear,fail=true,false
local env=setmetatable({D=D,U={str=function(v)return type(v)=="string"end,root=function()return root end,isDown=function()return false end},
    Art={template=function()return art end},Vector3={new=vec},RaycastParams={new=function()return {}end},
    Enum={RaycastFilterType={Exclude=1}},workspace={Raycast=function(_,start,dir)
        if dir.Y<0 and clear then return {Position=vec(0,0,-2.8)} end
    end}},{__index=_G})
assert(load('''+literal(lower(handler))+r''',"drop","t",env))()
local drops=setmetatable({ctx=ctx,records={},cfg={MaxDrops=2},
    spawnSpill=function(self,id,template,start,landing,playerDrop)
        assert(id=="sword" and template==art and playerDrop==true)
        if fail then return false end
        self.records[#self.records+1]={PlayerDrop=true} return true
    end},{__index=D})
assert(not drops:dropPlayer(p,"unknown") and data.Inventory.sword==2)
fail=true assert(not drops:dropPlayer(p,"sword") and data.Inventory.sword==2)
fail=false clear=false assert(not drops:dropPlayer(p,"sword") and data.Inventory.sword==2)
clear=true assert(drops:dropPlayer(p,"sword") and data.Inventory.sword==1)
assert(drops:dropPlayer(p,"sword") and not data.Inventory.sword)
drops.records={} assert(not drops:dropPlayer(p,"sword") and #drops.records==0)
data.Inventory.sword=1 drops.records={{},{}}
assert(not drops:dropPlayer(p,"sword") and data.Inventory.sword==1)
ctx.panels.hosts[p]=true drops.records={}
assert(not drops:dropPlayer(p,"sword") and data.Inventory.sword==1)
print("PASS: actual player drop handler rejects free copies, missing floor, failure, cap and panel host; consumes exactly one stock unit on success")
''')
main=(ROOT/"src/server/Main.server.lua").read_text()
gear=(ROOT/"src/server/MerchGear.lua").read_text()
inventory=(ROOT/"src/client/InventoryUI.lua").read_text()
hotbar=(ROOT/"src/client/WCE_Hotbar.client.lua").read_text()
assert 'ctx.gear:take(player,a,true)' in main and 'if not carryOnly then' in gear
assert 'ctx.gear:removeSelection(player,a)' in main
assert 'Preview.draw(' in inventory and 'Preview.draw(' in hotbar
assert 'WCE_InventoryDragging' in hotbar and 'InventoryDrop' in inventory
assert 'TextScaled=true' in inventory and 'FillDirectionMaxCells=columns' in inventory
topbar=ET.parse(ROOT/"src/ui/WCE_Topbar.rbxmx").getroot().find("Item")
assert topbar.attrib["class"]=="ScreenGui"
def prop(item,name):
    return item.find(f"Properties/*[@name='{name}']").text
def child(item,name):
    return next(c for c in item.findall("Item") if prop(c,"Name")==name)
assert prop(topbar,"ScreenInsets")=="3" and prop(topbar,"ResetOnSpawn")=="false"
assert prop(topbar,"Name")=="WCE_Topbar" and prop(topbar,"Enabled")=="true"
dock=ET.parse(ROOT/"src/ui/WCE_InventoryDock.rbxmx").getroot().find("Item")
assert prop(dock,"ScreenInsets")=="2" and prop(dock,"ResetOnSpawn")=="false"
assert prop(dock,"Name")=="WCE_InventoryDock"
assert child(child(dock,"Row"),"Inventory").attrib["class"]=="TextButton"
assert child(topbar,"Row").find("Properties/Vector2[@name='AnchorPoint']/X").text=="0"
for name in ["Map","Settings","Trade","RobuxShop"]:
    control=child(child(topbar,"Row"),name)
    assert control.attrib["class"]=="TextButton" and prop(control,"Active")=="true"
assert "WCE_MenuRequest" not in (ROOT/"src/client/WCE_Client.client.lua").read_text()
assert "Instance.new" not in (ROOT/"src/client/WCE_Settings.client.lua").read_text()
assert 'function S.ensureExtras()' in setup and 'EXTRAS READY 2/2' in setup
print("PASS: shared geometry thumbnail path, occupied-card/hotbar drag contracts, explicit server carry/drop handlers, safe-area settings and extra speaker remedy")

# v1.1.26: exercise the real topbar controller against deterministic signals.
menu=(ROOT/"src/client/MenuControls.lua").read_text()
load(r'''
local function signal()
    local callbacks={}
    local s={}
    function s:Connect(fn)
        local c={connected=true,fn=fn}
        function c:Disconnect() self.connected=false end
        callbacks[#callbacks+1]=c
        return c
    end
    function s:Fire(...)
        for _,c in ipairs(callbacks) do if c.connected then c.fn(...) end end
    end
    return s
end
local deferred={}
task={defer=function(fn) deferred[#deferred+1]=fn end}
local function flush() while #deferred>0 do table.remove(deferred,1)() end end
local function obj(name,class)
    local o={Name=name,Class=class,Enabled=true,Visible=true,children={},attrs={},signals={},
        Activated=signal(),ChildAdded=signal(),ChildRemoved=signal(),DescendantAdded=signal(),DescendantRemoving=signal()}
    function o:IsA(c) return self.Class==c or self.Class=="TextButton" and (c=="GuiButton" or c=="GuiObject") or self.Class=="Frame" and c=="GuiObject" end
    function o:FindFirstChild(n) for _,v in ipairs(self.children) do if v.Name==n then return v end end end
    function o:GetChildren() return self.children end
    function o:GetPropertyChangedSignal(n) self.signals[n]=self.signals[n] or signal() return self.signals[n] end
    function o:GetAttributeChangedSignal(n) return self:GetPropertyChangedSignal("attr:"..n) end
    function o:GetAttribute(n) return self.attrs[n] end
    function o:SetAttribute(n,v) local old=self.attrs[n] self.attrs[n]=v if old~=v then self:GetAttributeChangedSignal(n):Fire() end end
    function o:add(child) self.children[#self.children+1]=child child.Parent=self self.ChildAdded:Fire(child) end
    function o:remove(child)
        for i,v in ipairs(self.children) do if v==child then table.remove(self.children,i) break end end
        child.Parent=nil self.ChildRemoved:Fire(child)
    end
    return o
end
local p=obj("PlayerGui","PlayerGui")
local gs=obj("GuiService","GuiService")
gs.TopbarInset={Min={X=0,Y=0},Max={X=300,Y=40}}
local uis={GetFocusedTextBox=function(self)return self.focus end}
local cas={}
Enum={ContextActionPriority={High={Value=3000}},KeyCode={I="I",M="M",DPadUp="DPadUp"},ContextActionResult={Pass="pass",Sink="sink"},UserInputState={Begin="begin"}}
function cas:BindActionAtPriority(action,fn,touch,priority,key,secondary)
    assert(priority>3000 and not touch)
    if action=="WCE_InventoryToggle" then assert(key=="I") self.fn=fn
    else assert(action=="WCE_MapToggle" and key=="M" and secondary=="DPadUp") self.map=fn end
end
local M=assert(load('''+literal(lower(menu))+r'''))()
local events={}
local binding=M.bind(p,gs,uis,cas,function(kind,source) events[#events+1]=kind..":"..source end)
assert(not binding.isBound() and not p:GetAttribute("WCE_TopbarInventory"))
assert(cas.fn(nil,"begin")=="sink" and events[1]=="Inventory:keyboard")
assert(cas.fn(nil,"end")=="sink" and #events==1)
uis.focus=true assert(cas.fn(nil,"begin")=="pass" and #events==1) uis.focus=false
gs.MenuIsOpen=true assert(cas.fn(nil,"begin")=="pass" and #events==1) gs.MenuIsOpen=false
Vector2={new=function(x,y)return {X=x,Y=y}end}
UDim2={new=function(xs,xo,ys,yo)return {X={Scale=xs,Offset=xo},Y={Scale=ys,Offset=yo}}end}
local old=obj("WCE_Topbar","ScreenGui")
p:add(old) flush() assert(not old.Enabled)
local function authored(key,names)
    local g=obj(key,"ScreenGui")
    local r=obj("Row","Frame")
    local bs={}
    for _,name in ipairs(names) do
        local button=obj(name,"TextButton") r:add(button) bs[name]=button
    end
    local dot=obj("OfferDot","Frame")
    if bs.Trade then bs.Trade:add(dot) end
    g:add(r)
    return g,r,bs,dot
end
local top,row,bs,dot=authored("WCE_Topbar",{"Settings","Trade","RobuxShop"})
local dock,dr,db=authored("WCE_InventoryDock",{"Inventory"})
p:add(top) flush() assert(not binding.isBound() and not p:GetAttribute("WCE_TopbarInventory"))
p:add(dock) flush() assert(binding.isBound() and p:GetAttribute("WCE_TopbarInventory"))
db.Inventory.Activated:Fire() bs.Settings.Activated:Fire() bs.Trade.Activated:Fire() bs.RobuxShop.Activated:Fire()
assert(events[2]=="Inventory:toolbar" and events[3]=="Settings:topbar" and events[4]=="Trade:topbar" and events[5]=="RobuxShop:topbar")
p:SetAttribute("WCE_TradeOffer",true) assert(dot.Visible)
p:SetAttribute("WCE_HotbarWidth",200) assert(dr.AnchorPoint.X==1 and dr.Position.X.Offset==-105)
p:SetAttribute("WCE_HotbarWidth",0) assert(dr.AnchorPoint.X==.5 and dr.Position.X.Offset==0)
gs.TopbarInset.Max.X=60 gs:GetPropertyChangedSignal("TopbarInset"):Fire()
assert(not bs.Trade.Visible and not bs.RobuxShop.Visible and not p:GetAttribute("WCE_UtilityIcons") and db.Inventory.Visible)
gs.TopbarInset.Max.X=300 gs:GetPropertyChangedSignal("TopbarInset"):Fire()
assert(bs.Trade.Visible and p:GetAttribute("WCE_UtilityIcons"))
local dock2,dr2,db2=authored("WCE_InventoryDock",{"Inventory"})
p:add(dock2) flush() assert(not dock2.Enabled)
db.Inventory.Activated:Fire() assert(#events==6)
p:remove(dock) flush()
assert(binding.isBound() and dock2.Enabled and p:GetAttribute("WCE_TopbarInventory"))
db.Inventory.Activated:Fire() assert(#events==6)
db2.Inventory.Activated:Fire() assert(events[7]=="Inventory:toolbar")
p:remove(dock2) flush()
assert(not binding.isBound() and not p:GetAttribute("WCE_TopbarInventory"))
local mapBtn=obj("Map","TextButton")
row:add(mapBtn) p.DescendantAdded:Fire(mapBtn) flush()
assert(p:GetAttribute("WCE_MapIcon"))
mapBtn.Activated:Fire() assert(events[#events]=="Map:topbar")
assert(cas.map(nil,"begin")=="sink" and events[#events]=="Map:shortcut")
p:SetAttribute("WCE_MenuOpen",true)
assert(cas.map(nil,"begin")=="pass")
p:SetAttribute("WCE_MapOpen",true)
assert(cas.map(nil,"begin")=="sink")
gs.MenuIsOpen=true assert(cas.map(nil,"begin")=="pass") gs.MenuIsOpen=false
gs.TopbarInset.Max.X=60 gs:GetPropertyChangedSignal("TopbarInset"):Fire()
assert(mapBtn.Visible and not bs.Settings.Visible and not bs.Trade.Visible and not bs.RobuxShop.Visible and p:GetAttribute("WCE_MapIcon"))
gs.TopbarInset.Max.X=300 gs:GetPropertyChangedSignal("TopbarInset"):Fire()
assert(mapBtn.Visible and bs.RobuxShop.Visible)
print("PASS: direct menu callbacks, I/M/D-pad shortcuts, map priority, modal guards, safe-area utilities, late/replacement controls and narrow fallback")
''')
# v1.1.27: clock transitions and acoustic reach without modifying stored audio.
load(r'''
local L=assert(load('''+literal(lower((ROOT/"src/server/CeilingLights.lua").read_text()))+r'''))()
local c={OnHour=18,OffHour=6}
assert(not L.night(6,c) and not L.night(12,c) and not L.night(17.999,c))
assert(L.night(18,c) and L.night(23.99,c) and L.night(0,c) and L.night(5.999,c))
local R=assert(load('''+literal(lower((ROOT/"src/shared/MusicRules.lua").read_text()))+r'''))()
local base={MinDistance=60,MaxDistance=260,MaxRoomReach=730,LegacyMinDistance=14,LegacyMaxDistance=115}
local a,b=R.distances(base,60,260,nil)
base.RangeMultiplier=1.12
local x,y=R.distances(base,60,260,nil)
assert(x>a and y>b and math.abs(x/a-1.12)<.000001 and math.abs(y/b-1.12)<.000001)
print("PASS: precise night/day boundaries and 12% extended music reach")
local signal={}
function signal:Connect(fn) self.fn=fn end
local added={}
function added:Connect(fn) self.fn=fn end
local lighting={ClockTime=12,GetPropertyChangedSignal=function(_,key)assert(key=="ClockTime") return signal end}
local lamp={Enabled=true,IsA=function(_,class)return class=="Light" end}
local neon={Material="Neon",IsA=function(_,class)return class=="BasePart" end}
local root={DescendantAdded=added,GetFullName=function()return "Workspace.Lights" end,GetDescendants=function()return {lamp,neon}end}
local env=setmetatable({game={GetService=function(_,key)return key=="Lighting" and lighting or {} end},
    workspace={FindFirstChild=function(_,name)if name=="Lights" then return root end end},
    Enum={Material={Neon="Neon",SmoothPlastic="SmoothPlastic"}}},{__index=_G})
local Light=assert(load('''+literal(lower((ROOT/"src/server/CeilingLights.lua").read_text()))+r''',"light","t",env))()
Light.start(c)
assert(lamp.Enabled==false and neon.Material=="SmoothPlastic")
lighting.ClockTime=18 signal.fn()
assert(lamp.Enabled==true and neon.Material=="Neon")
lighting.ClockTime=6 signal.fn()
assert(lamp.Enabled==false and neon.Material=="SmoothPlastic")
local newcomer={Enabled=true,IsA=lamp.IsA}
added.fn(newcomer) assert(newcomer.Enabled==false)
print("PASS: actual night controller sets daytime lights off, restores neon at night, and handles new fixtures")
''')
assert "MasterGain=.45" in (ROOT/"src/shared/Config.lua").read_text()
assert "rec.Gain*endFade*volume*(cfg.MasterGain or 1)" in (ROOT/"src/client/WCE_RegionalMusic.client.lua").read_text()
assert "local height=cardWidth" in inventory
assert "slot.Holder.LayoutOrder=i" in hotbar and "SelectedScale" in hotbar and "slot.Button.Size=UDim2.fromOffset(equipped and expanded or width,equipped and expanded or height)" in hotbar
assert "CFrame.Angles(0,0,-math.pi/4)" in (ROOT/"src/client/ItemPreview.lua").read_text()
assert "H.copyWalletStyle" in (ROOT/"src/shared/HUDTemplate.lua").read_text()
print("PASS: 45% local music master, square item cards, fixed-layout expanding toolbar, diagonal crop, late wallet-style recovery")
# v1.1.28: test the real persistent reward functions using authoritative dates.
load(r'''
local U={integer=function(v,lo,hi)return type(v)=="number" and v==v and v%1==0 and v>=lo and v<=hi end,
    str=function(v)return type(v)=="string" and #v>0 end}
script={Parent={Util="util"}} require=function()return U end
local D='''+module("ArrivalData")+r'''
local c={MaxMoney=1000,MaxItemCount=10,Items={},Attendance={ReturnCash={15,20,25,30,35,45,70},
    ReturnGraceDays=1,Rewards={{Key="lifetime",Day=2,Cash=25}}}}
local day=20000
local function wall(i)return (day+i)*86400+10 end
local d={Money=400,Inventory={}}
D.clean(d,nil)
assert(d.Attendance.ReturnStreak==0 and d.Attendance.ReturnLastDay==-1)
local function qualify(i)
    for _=1,7 do assert(not D.active(d,wall(i),15,120)) end
    assert(D.active(d,wall(i),15,120))
    return D.returnReward(d,c,wall(i))
end
local fresh,paid=qualify(0)
assert(fresh and paid==15 and d.Money==415 and d.Attendance.ReturnStreak==1)
assert(D.returnStatus(d,c,wall(0)).Recorded and D.returnStatus(d,c,wall(0)).Index==1)
local a,b=D.returnReward(d,c,wall(0))
assert(not a and b==0 and d.Money==415)
assert(D.returnStatus(d,c,wall(1)).Index==2)
assert(D.returnStatus(d,c,wall(2)).GraceEnding and D.returnStatus(d,c,wall(2)).Streak==1)
fresh,paid=qualify(2) -- missed one day
assert(fresh and paid==20 and d.Attendance.ReturnStreak==2 and d.Attendance.Days==2)
assert(#D.grant(d,c)==1 and d.Attendance.Claims.lifetime and #D.grant(d,c)==0)
assert(D.returnStatus(d,c,wall(5)).Streak==0)
fresh,paid=qualify(5) -- missed two consecutive days
assert(fresh and paid==15 and d.Attendance.ReturnStreak==1 and d.Attendance.ReturnBest==2 and d.Attendance.Days==3)
for i=6,11 do qualify(i) end
assert(d.Attendance.ReturnStreak==7 and D.returnStatus(d,c,wall(11)).Index==7)
assert(D.returnStatus(d,c,wall(12)).Index==1)
d.Money=1000
fresh,paid=qualify(12)
assert(fresh and paid==0 and d.Attendance.ReturnPending==15 and d.Attendance.ReturnStreak==8)
local saved={Attendance=d.Attendance,Guide=d.Guide}
local copy={Money=1000,Inventory={}}
D.clean(copy,saved)
assert(copy.Attendance.ReturnStreak==8 and copy.Attendance.ReturnPending==15)
copy.Money=990
fresh,paid=D.returnReward(copy,c,wall(12))
assert(not fresh and paid==10 and copy.Attendance.ReturnPending==5)
copy.Money=990
fresh,paid=D.returnReward(copy,c,wall(12))
assert(not fresh and paid==5 and copy.Attendance.ReturnPending==0)
local legacy={Money=400,Inventory={}}
D.clean(legacy,{Attendance={Days=32,LastQualified=day,Day=day,DaySeconds=120,Claims={lifetime=true}}})
fresh,paid=D.returnReward(legacy,c,wall(0))
assert(fresh and paid==15 and legacy.Attendance.Days==32 and legacy.Attendance.Claims.lifetime)
assert(not D.returnReward(legacy,c,wall(-1)))
print("PASS: active day qualification, single payout, one missed day grace, reset after two, best/lifetime preservation, cycle rollover, wallet cap & migration")
''')
load(r'''
Color3={fromRGB=function(r,g,b)return {R=r/255,G=g/255,B=b/255}end}
local T=assert(load('''+literal(lower((ROOT/"src/shared/UITheme.lua").read_text()))+r'''))()
local function same(c,r,g,b)return c.R==r/255 and c.G==g/255 and c.B==b/255 end
assert(same(T.White,230,230,255) and same(T.Black,30,0,30))
for _,v in ipairs({{245,241,237},{255,255,200},{255,255,220},{255,255,255},{235,233,243},{230,230,255}}) do
    assert(T.ink(Color3.fromRGB(table.unpack(v)))==T.White)
end
assert(T.ink(Color3.fromRGB(0,0,0))==T.Black)
local green=Color3.fromRGB(106,225,145)
assert(T.ink(green)==green)
print("PASS: signature palette normalizes legacy whites/black without recoloring wallet green")
''')
calendar=ET.parse(ROOT/"src/ui/WCE_ReturnCalendar.rbxmx").getroot().find("Item")
assert prop(calendar,"Enabled")=="false" and prop(calendar,"ResetOnSpawn")=="false"
cal=child(calendar,"ReturnCalendar")
row=child(cal,"Rewards")
for i in range(1,8):
    tile=child(row,"Day"+str(i))
    for n in ("Day","Amount","Status","Outline"): child(tile,n)
assert 'PreviewQuarterTurn=true' in (ROOT/"src/shared/Config.lua").read_text()
assert 'name.Visible=permit' in inventory and 'card.MouseEnter' in inventory
assert 'WCE_DragItemId' in inventory and 'Name="DragPreviewSlot"' in hotbar and 'Preview.source(id,item,player,shared)' in hotbar
print("PASS: authored seven-slot return calendar, hover-only item names and shared drag preview path")
# v1.1.29: referral ledger, persistent offline delivery, and join attribution.
load(r'''
local L='''+module("InviteLedger")+r'''
assert(not L.claim(nil,1,1,75))
assert(not L.claim(nil,1,0,75))
assert(not L.claim(nil,1,2,-75))
local claim=L.claim(nil,12,42,75)
assert(claim.Inviter==42 and not claim.Done)
assert(L.claim(claim,12,99,100).Inviter==42)
local host=L.credit(nil,12,claim,100)
assert(L.total(host)==75)
for i=1,5 do assert(L.total(L.credit(host,12,claim,100))==75) end
assert(L.total(L.credit(host,13,L.claim(nil,13,42,75),1))==75) -- configured cap
assert(L.complete(claim,12,claim).Done)
local d={Money=990,InviteRewards={Credited=0,Pending=0,Count=0}}
assert(L.apply(d,75,1,1000)==10 and d.Money==1000 and d.InviteRewards.Pending==65)
assert(L.apply(d,75,1,1000)==0 and d.InviteRewards.Pending==65)
d.Money=900
assert(L.pay(d,1000)==65 and d.Money==965 and d.InviteRewards.Pending==0)
assert(L.apply(d,0,0,1000)==0 and d.InviteRewards.Credited==75)
print("PASS: invite ledger locks first attribution, deduplicates credit, honors caps, and imports cumulative cash exactly once")
''')
load(r'''
local L='''+module("InviteLedger")+r'''
local U={integer=function(v,lo,hi)return type(v)=="number" and v==v and v%1==0 and v>=lo and v<=hi end,
    str=function(v)return type(v)=="string" and #v>0 end}
script={Parent={Util="util"}}
require=function()return U end
local Arrival='''+module("ArrivalData")+r'''
local data,online,records={},{},{}
local studio=false
local players={GetPlayerByUserId=function(_,id)return online[id]end}
local failHost=false
local calls=0
local function clone(v)
    if type(v)~="table" then return v end
    local out={} for k,x in pairs(v) do out[k]=clone(x) end return out
end
local store={}
function store:GetAsync(key) calls=calls+1 return clone(records[key]) end
function store:UpdateAsync(key,fn)
    calls=calls+1
    if failHost and key:match("^host_") then failHost=false error("mock failure") end
    local value=fn(clone(records[key]))
    if value~=nil then records[key]=clone(value) end
    return clone(value)
end
game={GetService=function(_,n)
    if n=="Players" then return players end
    if n=="RunService" then return {IsStudio=function()return studio end} end
    if n=="DataStoreService" then return {GetDataStore=function(_,name)assert(name=="WCE_referrals") return store end} end
    return {}
end}
script={Parent={InviteLedger="ledger"}} require=function()return L end
local Invites='''+module("Invites")+r'''
local ctx={config={MaxMoney=10000,DataStoreName="live",TradeJournalName="trades",StudioDataStoreName="test",
    StudioTradeJournalName="test_trades",Invites={Enabled=true,Cash=75,ActiveSeconds=120,MaxRewarded=100,
    SyncSeconds=60,RetrySeconds=20,StoreName="WCE_referrals"}},
    profiles={persistent=true,get=function(_,p)return data[p]end},state=function()end,notice=function()end}
local oldClock=os.clock
local now=0
os.clock=function()return now end
task={spawn=function(fn)fn()end}
local function player(id,source)
    local p={UserId=id,Parent=players,GetJoinData=function() return source or {} end}
    local d={Money=400,Inventory={}}
    Arrival.clean(d,nil)
    data[p]=d online[id]=p
    return p,d
end
local service=Invites.new(ctx)
local guest,g=player(12,{ReferredByPlayerId=42})
service:join(guest) assert(g.InviteRewards.Referrer==42)
for i=1,23 do now=now+5 service:sample(guest,5) end
assert(not records.host_42)
service:sample(guest,0) assert(not records.host_42)
now=now+5 service:sample(guest,5)
assert(records.guest_12.Done and L.total(records.host_42)==75)
assert(g.InviteRewards.GuestSettled)
local host,h=player(42)
service:join(host) service:sample(host,0)
assert(h.Money==475 and h.InviteRewards.Count==1)
now=now+61 service:sample(host,0) assert(h.Money==475)
-- Save and reload the exact profile; reward cannot be re-imported.
local saved=clone(h)
service:remove(host)
local host2,h2=player(42)
h2.Money=saved.Money Arrival.clean(h2,saved)
service:join(host2) service:sample(host2,0) assert(h2.Money==475)
-- A fresh profile for the same guest still cannot pay another referrer.
service:remove(guest)
local again,againData=player(12,{ReferredByPlayerId=99})
service:join(again) service:sample(again,0)
assert(againData.InviteRewards.GuestSettled and againData.InviteRewards.Referrer==42)
assert(not records.host_99 and L.total(records.host_42)==75)
-- A self-reference or launchData alone is not a qualifying referral.
local selfPlayer,selfData=player(21,{ReferredByPlayerId=21,LaunchData="42"})
service:join(selfPlayer) service:sample(selfPlayer,5)
assert(selfData.InviteRewards.Referrer==0 and not records.guest_21)
-- A crash after reservation, but before host credit, must recover on
-- ordinary join even when the most recent profile snapshot was lost.
local interrupted,interruptedData=player(52,{ReferredByPlayerId=42})
service:join(interrupted)
interruptedData.InviteRewards.Seconds=115 failHost=true
now=now+5 service:sample(interrupted,5)
assert(records.guest_52 and not records.guest_52.Done and L.total(records.host_42)==75)
service:remove(interrupted)
local recovery,recovered=player(52,{})
service:join(recovery) service:sample(recovery,0)
assert(records.guest_52.Done and L.total(records.host_42)==150)
assert(recovered.InviteRewards.GuestSettled and h2.Money==550)
-- Real live store is never accessed by a Studio test player.
studio=true
local mock=Invites.new(ctx)
local testPlayer=player(81,{ReferredByPlayerId=42})
local before=calls
mock:join(testPlayer) mock:sample(testPlayer,120)
assert(calls==before and not records.guest_81)
os.clock=oldClock
print("PASS: actual invite service waits for active play, credits offline inviter, survives reload and interrupted delivery, rejects fake/self referrals, isolates Studio")
''')
invite=ET.parse(ROOT/"src/ui/WCE_Invite.rbxmx").getroot().find("Item")
assert prop(invite,"ResetOnSpawn")=="false" and prop(invite,"ScreenInsets")=="3"
assert child(invite,"Invite").attrib["class"]=="TextButton"
assert child(child(invite,"Invite"),"Envelope").attrib["class"]=="Frame"
client=(ROOT/"src/client/WCE_Invite.client.lua").read_text()
assert "CanSendGameInviteAsync" in client and "PromptGameInvite" in client and "ExperienceInviteOptions" in client
assert "FireServer" not in client and "GameInvitePromptClosed" in client
assert "Enum.ScreenInsets.CoreUISafeInsets" in client
print("PASS: authored top-right envelope, safe-area adaptation and native invitation prompt with no client reward remote")
# v1.1.30: complete café orders through the actual existing Jobs state machine.
load(r'''
local t=0
local serial=0
local zone={}
workspace={GetServerTimeNow=function()return t end,FindFirstChild=function(_,k)
    if k=="Zones" then return {FindFirstChild=function(_,name)if name=="Cafe" then return zone end end} end
end}
game={GetService=function(_,name)
    assert(name=="HttpService")
    return {GenerateGUID=function()serial=serial+1 return "id"..serial end}
end}
task={spawn=function()end}
Enum={KeyCode={F="F",ButtonX="X"}}
local root={Position={}}
local hum={UnequipTools=function(self)self.unequipped=true end}
local U={
    sceneFolder=function(name)return workspace:FindFirstChild(name)end,
    str=function(v)return type(v)=="string" and #v>0 and #v<=80 end,
    integer=function(v,a,b)return type(v)=="number" and v%1==0 and v>=a and v<=b end,
    children=function(x)return x or {} end,
    part=function(o,k)return o and o:FindFirstChild(k) end,
    root=function(p)if p.Character and p.Alive then return p.Root,hum end end,
    inside=function(z,pos)return z==zone and pos.Inside end,
    hourIn=function(h,a,b)return a==b or h>=a and h<b end,
    warn=function()end,
}
local Counter={canUse=function(p,part,r)return p.Near and p.Alive end,
    prompt=function(part,action,name,cb,r)return {Callback=cb} end}
local A={add=function(profile,key,n)profile[key]=(profile[key] or 0)+n end}
local presentations,clears=0,0
local Visual={update=function(station,payload)presentations=presentations+1 end,clear=function()clears=clears+1 end}
script={Parent={Util="Util",CounterAccess="Counter",AchievementData="A",CafeVisuals="Visual"}}
require=function(k)return ({Util=U,Counter=Counter,A=A,Visual=Visual})[k] end
local Jobs='''+module("Jobs")+r'''
local menus=assert(load('''+literal(lower((ROOT/"src/shared/JobMenus.lua").read_text()))+r'''))()
local cfg={StationRadius=10,PromptDistance=8,TickSeconds=.25,IdleSeconds=65,ActionInterval=.65,TimingGrace=.30,
    MaxMistakes=3,OrderCooldown=4,FailedCooldown=5,MaxStations=24,MaxStationsPerSite=8}
for _,menu in pairs(menus) do assert(Jobs.validMenu(menu,cfg),menu.Name) end
local equipment={}
for _,recipe in ipairs(menus.coffee.Recipes) do
    for _,step in ipairs(recipe.Steps) do equipment[step.Equipment]=true end
end
for _,key in ipairs({"EspressoMachine","CoffeeMachine","CoffeePackaging","CoffeeCup","IceCooler","FlavorSyrup"}) do
    assert(equipment[key],"No recipe uses "..key)
end
local attributes={}
local part={Name="Barista1",Parent=true,IsA=function(_,k)return k=="BasePart" end,
    SetAttribute=function(_,k,v)attributes[k]=v end}
local work={IsA=function(_,k)return k=="Folder" end,GetChildren=function()return {part} end}
local site={Name="WCE Cafe",IsA=function(_,k)return k=="Model" end,GetAttribute=function(_,k)
    return ({JobType="coffee",WCE_CafeSite=true,DisplayName="Convention Coffee"})[k] end,
    FindFirstChild=function(_,k)if k=="Workstations" then return work end end}
local p={UserId=1,Parent=true,Character={},Root={Position={Inside=false}},Near=true,Alive=true}
local q={UserId=2,Parent=true,Character={},Root={Position={Inside=true}},Near=true,Alive=true}
local data={[p]={Money=400},[q]={Money=400}}
local payload,lastKind,notices,states=nil,nil,0,0
local ctx={config={Jobs=cfg,MaxMoney=100000},map={JobSites={site}},hour=12,
    profiles={get=function(_,p)return data[p] end},panels={hosts={}},machines={attempts={}},
    notice=function()notices=notices+1 end,send=function(_,player,kind,pkt)payload=pkt lastKind=kind end,
    state=function()states=states+1 end,attendance={touch=function()end}}
local jobs=Jobs.new(ctx,menus)
assert(#jobs.stations==1)
local station=jobs.stations[1]
assert(station.Prompt.KeyboardKeyCode=="F" and station.Prompt.GamepadKeyCode=="X")
jobs:join(p,station) assert(not jobs.shifts[p] and notices==1)
p.Root.Position.Inside=true
jobs:join(p,station) local s=assert(jobs.shifts[p])
assert(hum.unequipped and attributes.WCEWorkerUserId==1 and lastKind=="JobOpen" and payload.Cafe)
jobs:join(q,station) assert(not jobs.shifts[q] and station.Worker==s)
jobs:join(p,station) assert(jobs.shifts[p]==s and lastKind=="JobOpen")
local rand=math.random math.random=function()return 2 end -- actual iced recipe
t=2 jobs:tick() math.random=rand
assert(s.Order and s.Order.Recipe.Name=="Administrative Iced Coffee" and payload.Equipment=="CoffeeCup")
local function act(action,order,revision,dt)
    t=t+(dt or .8)
    jobs:act(p,{Shift=s.Id,Order=order or s.Order.Id,Revision=revision or s.Revision,Action=action})
end
local stale=s.Revision
act("Small cup") assert(s.Order.Mistakes==1 and s.Order.Step==1)
act("Iced cup",nil,stale) assert(s.Order.Step==1)
act("Iced cup") assert(s.Order.Step==2 and payload.Equipment=="CoffeePackaging")
act("Cold brew") assert(s.Order.Step==3 and payload.Equipment=="CoffeeMachine" and payload.Timing)
act("Stop brewing",nil,nil,.8) assert(s.Order.Mistakes==2 and s.Order.Step==3)
act("Stop brewing",nil,nil,3.1) assert(s.Order.Step==4 and payload.Equipment=="IceCooler")
act("Ice") assert(s.Order.Step==5 and payload.Equipment=="FlavorSyrup")
act("Caramel") assert(payload.Mode=="Serve")
local order=s.Order.Id local rev=s.Revision
act("Serve") assert(s.Order and data[p].Money==400) -- minimum service time
t=math.max(t+1,s.Order.ReadyAt+.1)
jobs:act(p,{Shift=s.Id,Order=order,Revision=rev,Action="Serve"})
assert(not s.Order and data[p].Money==424 and data[p].JobOrder==1 and s.Served==1 and states==1)
jobs:act(p,{Shift=s.Id,Order=order,Revision=rev,Action="Serve"})
assert(data[p].Money==424 and states==1)
t=s.NextAt+.1 jobs:tick() assert(s.Order and s.Revision>rev and payload.Streak==1)
p.Root.Position.Inside=false jobs:tick()
assert(not jobs.shifts[p] and not station.Worker and not attributes.WCEWorkerUserId and clears>=1 and presentations>5)
jobs:join(q,station) assert(jobs.shifts[q] and station.Worker.Player==q)
jobs:remove(q) assert(not station.Worker and not jobs.shifts[q])
assert(data[q].Money==400)
print("PASS: actual cafe recipes and all six appliance stages, zone and station exclusivity, stale revisions, timing miss, minimum prep, single payout, automatic orders and cleanup")
''')
# Exercise actual controller-focus module with lightweight UI/service doubles.
load(r'''
local function event()
    local e={callbacks={}}
    function e:Connect(f)table.insert(self.callbacks,f)end
    function e:fire()for _,f in ipairs(self.callbacks)do f()end end
    return e
end
local function watch(o)
    o.events={}
    function o:GetPropertyChangedSignal(k)self.events[k]=self.events[k] or event() return self.events[k] end
    return o
end
local uis=watch({PreferredInput="Gamepad",GetFocusedTextBox=function()return nil end})
local gui=watch({MenuIsOpen=false})
local cas={}
function cas:BindActionAtPriority(name,fn,touch,priority,key)self.fn=fn self.key=key end
function cas:UnbindAction(name)self.fn=nil end
game={GetService=function(_,s)return ({UserInputService=uis,GuiService=gui,ContextActionService=cas})[s] end}
Enum={PreferredInput={Gamepad="Gamepad"},KeyCode={ButtonB="B"},UserInputState={Begin="Begin"},
    ContextActionPriority={High={Value=3000}},ContextActionResult={Pass="Pass",Sink="Sink"}}
task={defer=function(f)f() end}
local panel=watch({Visible=true})
local function button()
    return {Parent=true,Visible=true,IsDescendantOf=function()return false end}
end
local close,a,b,c=button(),button(),button(),button()
local JS=assert(load('''+literal(lower((ROOT/"src/client/JobControls.lua").read_text()))+r'''))()
local cancels=0
local jc=JS.new(panel,{},close,function()cancels=cancels+1 panel.Visible=false panel.events.Visible:fire() end)
jc:apply({{{Button=a,Key="a"},{Button=b,Key="b"}},{{Button=c,Key="c"}}},"order:1")
assert(gui.SelectedObject==a and a.NextSelectionRight==b and b.NextSelectionDown==c and c.NextSelectionUp==a)
assert(close.NextSelectionDown==a and cas.key=="B")
gui.SelectedObject=b gui.events.SelectedObject:fire()
local a2,b2=button(),button()
jc:apply({{{Button=a2,Key="a"},{Button=b2,Key="b"}}},"order:1")
assert(gui.SelectedObject==b2)
jc:apply({{{Button=a2,Key="a"},{Button=b2,Key="b"}}},"order:2")
assert(gui.SelectedObject==a2)
uis.PreferredInput="Touch" uis.events.PreferredInput:fire() assert(gui.SelectedObject==nil)
uis.PreferredInput="Gamepad" uis.events.PreferredInput:fire() assert(gui.SelectedObject==a2)
gui.MenuIsOpen=true assert(cas.fn(nil,"Begin")=="Pass" and cancels==0)
gui.MenuIsOpen=false local fn=cas.fn
assert(fn(nil,"Begin")=="Sink" and cancels==1 and cas.fn==nil and gui.SelectedObject==nil)
print("PASS: actual job controller focus graph, same-stage restoration, input switching, native-menu bypass, B cancellation and cleanup")
''')
# Exact source IDs, no runtime imports, and authored palette contracts.
setup=(ROOT/"src/server/CafeSetup.lua").read_text()
visuals=(ROOT/"src/server/CafeVisuals.lua").read_text()
for key,id_ in {"EspressoMachine":10769615315,"CoffeePackaging":140718443490728,
                "CoffeeMachine":382833140,"CoffeeCup":1471275477,
                "IceCooler":12557567139,"FlavorSyrup":10769547572}.items():
    assert f'Key="{key}",Id={id_}' in setup
assert "Run:IsStudio() and not Run:IsRunning()" in setup
assert "function C.copyVisual(root)" in setup and "child:Destroy()" in setup
assert "Existing editable layout retained" in setup and "place(existing,assets)" in setup
assert "GetPartBoundsInBox" in setup and 'FindFirstChild("Cafe")' in setup
assert "GetObjects" not in visuals and "LoadAsset" not in visuals
assert "CafeSetup).install" not in (ROOT/"src/server/Main.server.lua").read_text()
for f in (ROOT/"src/ui").glob("*.rbxmx"):
    colors=[tuple(round(float(t.find(k).text)*255) for k in "RGB") for t in ET.parse(f).iter("Color3")]
    assert (230,230,255) in colors and (255,255,220) not in colors
print("PASS: exact six cafe asset IDs, Edit-only importer, geometry-only copies, idempotent placement contract, and all authored GUI whites")

# Exercise the documented Command Bar recovery itself, including a cached
# original module table and partially synchronized Studio sources.
cafe_command=re.search(r"```lua\n(.*?)\n```", (ROOT/"docs/v1.1.30.md").read_text(), re.S).group(1)
load(r'''
local command=assert(load(''' + literal(cafe_command) + r''', "Cafe setup"))
local function test(mode)
    local installs,normalized,copies,destroyed=0,0,0,0
    local function node(class,props)
        local n=props or {}
        function n:IsA(k) return class==k end
        function n:FindFirstChild(name) return self[name] end
        return n
    end
    local function script(source,api)
        local n=node("ModuleScript",{Source=source})
        function n:Clone()
            copies=copies+1
            return {Api=api,Destroy=function() destroyed=destroyed+1 end}
        end
        return n
    end
    local theme={White="230,230,255",normalize=function() normalized=normalized+1 end}
    if mode=="old theme" then theme.White="255,255,220" end
    local server=node("Folder",{CafeSetup=script("",{install=function() installs=installs+1 end})})
    if mode=="missing cafe" then server.CafeSetup=nil end
    local shared=node("Folder",{
        Config=script(mode=="old version" and 'Version = "v1.1.29"' or 'Version = "v1.1.30"',{}),
        UITheme=script("",theme),
    })
    local map=node("Folder",{GetDescendants=function() return {node("SurfaceGui"),node("BillboardGui"),node("Part")} end})
    local services={
        RunService={IsRunning=function() return mode=="Play" end},
        ServerScriptService=node("Folder",{WCE=server}),
        ReplicatedStorage=node("Folder",{WCE=shared}),
        StarterGui=node("Folder",{WorstConventionEver=node("ScreenGui"),Unrelated=node("ScreenGui")}),
    }
    local env=setmetatable({
        game={GetService=function(_,name) return services[name] end},
        workspace=node("Folder",{WCEMap=map}),
        Color3={fromRGB=function(r,g,b) return r..","..g..","..b end},
        -- Original instances deliberately return stale cached results.
        require=function(instance) return instance.Api or {} end,
        print=function() end,
    }, {__index=_G})
    local ok,err=pcall(assert(load(string.dump(command),"Cafe setup","b",env)))
    assert(copies==destroyed,"temporary clone leaked")
    if mode=="synced" then
        assert(ok,err)
        assert(installs==1 and normalized==3 and copies==2)
    else
        assert(not ok and installs==0 and normalized==0,tostring(err))
        local expected={["old version"]="does not have v1.1.30",["missing cafe"]="CafeSetup not synced",["old theme"]="UITheme is outdated",Play="Stop Play first"}
        assert(string.find(err,expected[mode],1,true),err)
    end
end
for _,mode in ipairs({"synced","old version","missing cafe","old theme","Play"}) do test(mode) end
print("PASS: documented cafe Edit-mode setup bypasses stale module cache, validates sync before modifications, cleans temporary copies, and refuses Play")
''')
# v1.1.31: actual pure layout/shoulder math with representative rotated
# zones, two stacked floors, map pin range and near-plane edge cases.
maprules=(ROOT/"src/shared/FloorMapRules.lua").read_text()
load(r'''
local M=assert(load(''' + literal(lower(maprules)) + r'''))()
local parts={
    {Name="PanelRoom1",X=197,Z=180,Y=1,W=38,D=58,Angle=0},
    {Name="PanelRoom2",X=197,Z=240,Y=1,W=38,D=58,Angle=0},
    {Name="PanelRoom3",X=197,Z=180,Y=16,W=38,D=58,Angle=0},
    {Name="PanelRoom4",X=197,Z=240,Y=16,W=38,D=58,Angle=0},
    {Name="Cafe",X=80,Z=100,Y=1,W=40,D=20,Angle=90},
    {Name="Lounge",X=80,Z=100,Y=16,W=40,D=20,Angle=90},
    {Name="Cafe duplicate",X=80,Z=100,Y=1,W=40,D=20,Angle=90},
    {Name="Excluded",X=10,Z=10,Y=1,W=2,D=2,Angle=0,Floor=2},
}
local m=M.build(parts)
assert(m.FloorY==1 and #m.Rooms==3)
assert(m.Rooms[1].Panel and m.Rooms[2].Panel and m.Rooms[1].Label==m.Rooms[2].Label)
assert(m.Rooms[3].Label=="Cafe" and math.abs(m.MinX-66)<.0001 and math.abs(m.MinZ-76)<.0001)
local x,z=M.project(m,80,100) assert(x>0 and x<1 and z>0 and z<1)
assert(M.onFloor(m,4) and not M.onFloor(m,19))
assert(#M.build({}).Rooms==0)
assert(M.build({{Name="Upper",X=0,Z=0,Y=16,W=5,D=5,Angle=0}},1).FloorY==1)
print("PASS: ground-only zone geometry, rotated bounds, duplicate removal, grouped panel rooms and floor-aware player pin")
''')
viewmodel=(ROOT/"src/client/FirstPersonViewmodel.lua").read_text()
load(r'''
local game={GetService=function() return {} end}
local M=assert(load(''' + literal(lower(viewmodel)) + r''',nil,"t",setmetatable({game=game},{__index=_G})))()
local function p(y,d)return {Y=y,Depth=d} end
assert(M.capDrop({p(1,-1),p(2,-.1)},.7,.12)==0)
assert(M.capDrop({p(-3,1),p(-2,2)},.7,.12)==0)
local cap={p(-.2,.5),p(.4,2),p(.1,1),p(.3,-.1)}
for _,fov in ipairs({50,70,100}) do
    local t=math.tan(math.rad(fov/2))
    local offset=M.capDrop(cap,t,.12)
    assert(offset>0)
    for _,v in ipairs(cap) do assert(v.Y+v.Depth*t-offset<=-.119999) end
end
assert(M.capDrop({p(2,-.02),p(0,.4)},.7,.12)>2)
print("PASS: viewmodel proximal cap stays behind the lower viewport plane across FOV and near-plane crossings")
''')
assert "p.Anchored=true p.CanCollide=false p.CanTouch=false p.CanQuery=false" in viewmodel
assert "copy.CFrame=view:ToObjectSpace(src.CFrame)-Vector3.new(0,drops.Right,0)" in viewmodel
assert 'src.LocalTransparencyModifier=1' in viewmodel
assert 'model.Parent=camera' not in viewmodel and 'self.model.Parent=camera' not in viewmodel
assert 'Instance.new("WorldModel")' in viewmodel and 'Instance.new("ViewportFrame")' in viewmodel
assert 'model.Parent=world' in viewmodel and 'self.gui.Parent=self.playerGui' in viewmodel
fp=(ROOT/"src/client/WCE_FirstPerson.client.lua").read_text()
assert "viewmodel:clear(false)" in fp and "visibleArms(" not in fp
assert 'RangeMultiplier=1.12' in (ROOT/"src/shared/Config.lua").read_text()
print("PASS: render-only WorldModel, synchronized gear offsets, native pose pipeline retained, music range preserved")

# v1.1.32: execute the real shared close callback, including its lexical
# bindings. A source-level syntax check alone missed the v1.1.31 nil global.
client=(ROOT/"src/client/WCE_Client.client.lua").read_text()
close_code=client[client.index('local view={InventoryTab='):client.index('close.Activated:Connect(closePanel)')+len('close.Activated:Connect(closePanel)')]
assert close_code.index("local view=")<close_code.index("local function closePanel")
load(r'''
local current,panelData,placement,activeRound,stopPlacement
local attrs,closeCallback={},nil
local panel={Visible=true}
local playerGui={SetAttribute=function(_,k,v) attrs[k]=v end}
local close={Activated={Connect=function(_,f) closeCallback=f end}}
local left,stopped,released,destroyed,warnings=0,0,0,0,0
local function leaveJob() if current=="Job" then left=left+1 end end
local function leaveMachine() if current=="Machine" then left=left+1 end end
local function warn() warnings=warnings+1 end
''' + lower(close_code) + r'''
view.JobControls={stop=function() stopped=stopped+1 end}
for _,kind in ipairs({"Map","Map","Inventory","Settings","Job","Machine"}) do
    current=kind panelData={} panel.Visible=true
    attrs.WCE_MapOpen=kind=="Map" attrs.WCE_InventoryOpen=true attrs.WCE_HotbarBlocked=true
    if kind=="Map" then
        view.MapRoot={Parent=panel,Destroy=function(self) destroyed=destroyed+1 self.Parent=nil end}
        view.MapCleanup=function() released=released+1 end
    end
    closeCallback()
    assert(current==nil and panelData==nil and not panel.Visible)
    assert(not attrs.WCE_MapOpen and not attrs.WCE_InventoryOpen and not attrs.WCE_HotbarBlocked)
    assert(view.MapRoot==nil and view.MapCleanup==nil)
end
assert(released==2 and destroyed==2 and stopped==6 and left==2 and warnings==0)
current="Map" panel.Visible=true
view.MapRoot={Parent=panel,Destroy=function(self) destroyed=destroyed+1 self.Parent=nil end}
view.MapCleanup=function() error("simulated cleanup failure") end
closeCallback()
assert(not panel.Visible and current==nil and warnings==1 and destroyed==3)
view.releaseMap()
assert(warnings==1 and destroyed==3)
print("PASS: real shared close handler, repeated maps, other menus, cleanup failure, input flags, focus stop")
''')
# Execute construction/teardown against simple instance doubles, with a
# native camera reference that must never acquire any clone descendants.
load(r'''
local function signal()
    return {Connect=function(_,f) return {Disconnect=function(self) self.Disconnected=true end} end}
end
local made={}
local function new(class)
    local o={ClassName=class,Name=class,DescendantAdded=signal(),DescendantRemoving=signal()}
    function o:FindFirstChild() return nil end
    function o:GetChildren() return {} end
    function o:GetDescendants() return {} end
    function o:IsA(c) return self.ClassName==c end
    function o:Destroy()
        self.Destroyed=true self.Parent=nil
        for _,d in ipairs(made) do if d.Parent==self then d:Destroy() end end
    end
    made[#made+1]=o
    return o
end
local env=setmetatable({
    game={GetService=function() return {} end},
    Instance={new=new},
    Enum={ScreenInsets={None="None"},FieldOfViewMode={Vertical="Vertical"},HumanoidDisplayDistanceType={None="None"}},
    UDim2={fromScale=function(x,y) return {X=x,Y=y} end},
    Color3={fromRGB=function() return {} end},
    Vector3={new=function() return {} end},
    CFrame={identity={},new=function() return {} end}
},{__index=_G})
local M=assert(load(''' + literal(lower(viewmodel)) + r''',nil,"t",env))()
local playerGui=new("PlayerGui")
local nativeCamera=new("Camera")
nativeCamera.FieldOfView=70
local char=new("Model")
local realArm=new("Part") realArm.Parent=char realArm.LocalTransparencyModifier=0
local realTool=new("Part") realTool.Parent=char realTool.LocalTransparencyModifier=0
local vm=M.new(playerGui)
for _,rig in ipairs({"R6","R15"}) do
    vm:step(char,{RigType=rig},nil,nativeCamera,true,true)
    assert(vm.gui.Parent==playerGui and vm.gui.IgnoreGuiInset and vm.gui.ScreenInsets=="None")
    assert(vm.frame.Parent==vm.gui and not vm.frame.Interactable and not vm.frame.Active)
    assert(vm.renderCamera.Parent==vm.frame and vm.renderCamera~=nativeCamera and vm.renderCamera.FieldOfView==70)
    assert(vm.model.Parent==vm.world and vm.world.ClassName=="WorldModel" and vm.world.Parent==vm.frame)
    for _,o in ipairs(made) do assert(o.Parent~=nativeCamera) end
    local gui,model,connections=vm.gui,vm.model,vm.connections
    vm:hide(realArm,"arm") vm:hide(realTool,"tool")
    assert(realArm.LocalTransparencyModifier==1 and realTool.LocalTransparencyModifier==1)
    vm:step(char,{RigType=rig},nil,nativeCamera,false,false)
    assert(realArm.LocalTransparencyModifier==0 and realTool.LocalTransparencyModifier==0)
    assert(gui.Destroyed and model.Destroyed and vm.model==nil and vm.gui==nil)
    for _,c in ipairs(connections) do assert(c.Disconnected) end
end
print("PASS: R6/R15 render-only scene construction, no native-camera descendants, transparency restoration and teardown")
''')

# Mount the actual map with a missing snapshot (the ordinary initial state).
# Deferred Destroying is deliberately simulated: the owner must restore input
# synchronously before reopening, including Tools equipped while the map is up.
mapui=(ROOT/"src/client/FloorMapUI.lua").read_text()
load(r'''
table.clear=function(t) for k in pairs(t) do t[k]=nil end end
local signals={}
local function sig()
    local s={}
    function s:Connect(f)
        self.Callback=f self.Connected=true
        return {Disconnect=function() self.Connected=false end}
    end
    signals[#signals+1]=s
    return s
end
local function new(class)
    local o={ClassName=class,Destroying=sig(),AbsoluteSize={X=800,Y=500}}
    function o:ClearAllChildren() end
    function o:GetPropertyChangedSignal() return sig() end
    function o:IsA(c) return self.ClassName==c end
    return o
end
local shared={WaitForChild=function(_,x) return x end,GetAttribute=function() return nil end,
    GetAttributeChangedSignal=function() return sig() end}
local services={ReplicatedStorage={WaitForChild=function() return shared end},
    HttpService={JSONDecode=function() error("not yet replicated") end},RunService={Heartbeat=sig()}}
local env=setmetatable({game={GetService=function(_,k) return services[k] end},
    require=function() return {} end,Instance={new=new},Enum={Font={GothamMedium="Medium"}},
    UDim2={new=function(...) return {...} end,fromScale=function(...) return {...} end},
    Vector2={new=function(...) return {...} end}},{__index=_G})
local M=assert(load(''' + literal(lower(mapui)) + r''',nil,"t",env))()
local content=new("ScrollingFrame") content.AbsoluteWindowSize={Y=400}
local char=new("Model") char.ChildAdded=sig()
local normal,manual=new("Tool"),new("Tool")
normal.Parent=char manual.Parent=char normal.ManualActivationOnly=false manual.ManualActivationOnly=true
local tools={normal,manual}
function char:GetChildren() return tools end
local player={Character=char}
local root,cleanup=M.mount(content,player)
assert(normal.ManualActivationOnly and manual.ManualActivationOnly)
local late=new("Tool") late.Parent=char late.ManualActivationOnly=false
local delayed=char.ChildAdded.Callback
delayed(late) assert(late.ManualActivationOnly)
cleanup()
assert(not normal.ManualActivationOnly and manual.ManualActivationOnly and not late.ManualActivationOnly)
assert(not char.ChildAdded.Connected)
delayed(normal) assert(not normal.ManualActivationOnly)
tools[#tools+1]=late
local root2,cleanup2=M.mount(content,player)
assert(normal.ManualActivationOnly and late.ManualActivationOnly)
root.Destroying.Callback() -- old map's deferred teardown is harmless
assert(normal.ManualActivationOnly and late.ManualActivationOnly)
cleanup2() root2.Destroying.Callback()
assert(not normal.ManualActivationOnly and manual.ManualActivationOnly and not late.ManualActivationOnly)
print("PASS: actual map mount/cleanup, late tool equip, deferred signals and reopen restore precise input state")
''')

load(r'''
-- Exercise the actual entertainment state machine without Roblox rendering.
local t=0
local function v(x,y,z)
    return setmetatable({X=x,Y=y,Z=z},{
        __index=function(a,k)
            if k=="Magnitude" then return math.sqrt(a.X*a.X+a.Y*a.Y+a.Z*a.Z) end
            if k=="Unit" then local n=math.sqrt(a.X*a.X+a.Y*a.Y+a.Z*a.Z) return v(a.X/n,a.Y/n,a.Z/n) end
        end,
        __add=function(a,b)return v(a.X+b.X,a.Y+b.Y,a.Z+b.Z)end,
        __sub=function(a,b)return v(a.X-b.X,a.Y-b.Y,a.Z-b.Z)end,
        __mul=function(a,b)return v(a.X*b,a.Y*b,a.Z*b)end})
end
Vector3={new=v}
local function cf(a,b,c)
    local pos=type(a)=="table" and a or v(a or 0,b or 0,c or 0)
    local obj={Position=pos}
    return setmetatable(obj,{__index=function(a,k)
        if k=="Rotation" then return cf(v(0,0,0)) end
        if k=="ToObjectSpace" then return function(a,b)return cf(b.Position-a.Position)end end
    end,__mul=function(a,b)return cf(a.Position+b.Position)end,__add=function(a,b)return cf(a.Position+b)end})
end
CFrame={new=cf,lookAt=function(a,b)return cf(a)end,Angles=function()return cf()end}
Color3={fromRGB=function(...)return {...}end,fromHSV=function(...)return {...}end}
Enum={Material={SmoothPlastic="plastic",Wood="wood",Metal="metal",Neon="neon"},ModelStreamingMode={Persistent="persistent"}}
table.find=function(a,b)for i,x in ipairs(a)do if x==b then return i end end end
workspace={GetServerTimeNow=function()return t end}
local function new(class)
    local a={ClassName=class,Triggered={Connect=function()end}}
    function a:IsA(c)return c==class end
    function a:Destroy()self.Parent=nil self.Destroyed=true end
    function a:PivotTo(c)self.CFrame=c end
    return setmetatable(a,{__index=function(a,k)if k=="Position" and a.CFrame then return a.CFrame.Position end end})
end
Instance={new=new}
local owners={}
local players={GetPlayerFromCharacter=function(_,m)return owners[m]end}
game={GetService=function(_,n)return n=="Players" and players or {FindFirstChild=function()end}end}
local function model(x)
    local m={Parent=workspace}
    local root={Parent=m,CFrame=cf(x,1,0),Position=v(x,1,0)}
    local h={Health=100}
    function h:TakeDamage(d)self.Health=self.Health-d end
    function h:MoveTo(pos)self.Goal=pos end
    m.Root=root m.Hum=h
    function m:GetPivot()return root.CFrame end
    function m:PivotTo(c)root.CFrame=c root.Position=c.Position end
    function m:FindFirstChildOfClass()return h end
    return m
end
local U={root=function(p)if p and p.Character and p.Character.Hum.Health>0 then return p.Character.Root,p.Character.Hum end end,
    inside=function(_,pos)return math.abs(pos.Z)<100 end,isDown=function()return false end,isClear=function()return true end,
    warn=function(msg)error(msg)end}
script={Parent={Util="util"}}
require=function()return U end
local A='''+module("AbsurdPanels")+r'''
local a,b,c={sword=2},{fish=1},{}
assert(A.rotate({{Stock=a,Id="sword"},{Stock=b,Id="fish"},{Stock=c}},100))
assert(a.sword==1 and not a.fish and b.sword==1 and not b.fish and c.fish==1)
a,b={sword=1,fish=100},{fish=1}
assert(not A.rotate({{Stock=a,Id="sword"},{Stock=b,Id="fish"}},100))
assert(a.sword==1 and a.fish==100 and b.fish==1 and not b.sword)
local host,guest={Character=model(0)},{Character=model(1)}
for _,p in ipairs({host,guest}) do function p:SetAttribute(k,v)self[k]=v end end
owners[host.Character]=host owners[guest.Character]=guest
local profiles={[host]={Inventory={sword=1}},[guest]={Inventory={fish=2}}}
local ctx={runtime={},profiles={get=function(_,p)return profiles[p]end},
    config={MaxItemCount=100,Items={sword={Name="Sword",GearKind="Sword"},fish={Name="Fish",GearKind="Fish"}}},
    notice=function()end,send=function()end,state=function()end}
local fights,uses,reacts={},0,{}
ctx.npcs={stop=function()end,nav={forget=function()end},reactPanel=function(_,panel,pos)reacts[#reacts+1]=pos end,
    beginNPCrage=function(_,r,other)r.Rage={Other=other} fights[#fights+1]=r end,
    beginRage=function(_,r,p)r.Rage={Player=p} fights[#fights+1]=r end}
ctx.gear={npcs={},players={},ready=function()return true end,playerActive=function(_,g)return g.Tool end,
    clear=function(_,g)g.Tool=nil end,npcEquip=function(self,r,id)self.npcs[r]={Tool={Id=id}}end,
    take=function(self,p,id)self.received=id end,use=function()uses=uses+1 end}
local self={ctx=ctx,hosts={},rng={NextInteger=function(_,a,b)return a end,NextNumber=function(_,a,b)return a or .4 end}}
function self:finish(p,success,reason)p.Finished=success A.clean(self,p)end
local function start(kind)
    t=0
    local stage={Id=1,Room={},Host={CFrame=cf(0,3,0),Position=v(0,3,0)},Audience={Position=v(0,0,5)}}
    local p={Id="abc",Topic={Name=kind,Challenge=kind},Host=host,Character=host.Character,Stage=stage,AudienceRadius=35,
        NPCs={},Attendees={[guest]=true},Gathering=true}
    stage.Active=p self.hosts[host]=p
    local rows={}
    for i=1,2 do local m=model(4+i) local r={Model=m,Root=m.Root,Hum=m.Hum,Panel=p,PanelArrived=true,PanelSeat=i,Owned={}}
        p.NPCs[r]=true rows[i]=r end
    A.prepare(self,p)
    return p,rows
end
local function begin(p)p.Gathering=false A.begin(self,p)end
local function advance(p,when)t=when A.tick(self,p,t,t)end
local p,r=start("Tomfoolery")
begin(p) assert(p.Entertainment.Phase=="Cheer" and reacts[#reacts] and #fights==0)
advance(p,2.5) assert(p.Entertainment.Phase=="Fight" and #fights==2)
assert(A.combatMembership(p,host.Character) and A.combatMembership(p,guest.Character))
assert(not A.combatMembership(p,model(8)))
advance(p,57.5) assert(p.Finished and not r[1].ChaosPanel)
p,r=start("Exchange")
r[1].Owned.sword=1 r[2].Owned.fish=1
ctx.gear.players[guest]={Tool={Id="fish"}}
A.offer(self,p,guest) assert(p.Entertainment.Offers[guest])
A.offer(self,p,guest) assert(not p.Entertainment.Offers[guest])
A.offer(self,p,guest)
begin(p) advance(p,2.5)
assert(profiles[guest].Inventory.fish==1 and profiles[guest].Inventory.sword==1 and ctx.gear.received=="sword")
assert(not r[1].Owned.sword and r[1].Owned.fish==1)
advance(p,3.2) assert(uses>0)
advance(p,28) assert(p.Finished and not p.Entertainment.Prompt)
p,r=start("RageBait") begin(p)
assert(not r[1].RageBaitAt)
advance(p,5) assert(r[1].RageBaitAt>5 and r[2].RageBaitAt>5 and not r[1].Rage and p.Finished and host.WCE_RageBaitTrained and guest.WCE_RageBaitTrained)
p,r=start("Door") begin(p)
assert(p.Entertainment.Phase=="Boo" and reacts[#reacts]==false and p.Entertainment.Door)
advance(p,3.5) assert(p.Entertainment.Phase=="Suction" and p.Entertainment.Realm.Parent==ctx.runtime)
local original=host.Character.Root.Position
advance(p,6) assert(p.Entertainment.Phase=="Realm" and A.membership(p,guest))
assert(host.Character.Root.Position.Z>4000 and r[1].PanelDimension==p)
local deadChar=guest.Character deadChar.Hum.Health=0
guest.Character=model(18) owners[guest.Character]=guest
advance(p,36)
assert(p.Finished and not p.Entertainment.Realm and not r[1].PanelDimension)
assert(host.Character.Root.Position.X==original.X and host.Character.Root.Position.Z==original.Z)
assert(guest.Character.Root.Position.X==18 and guest.Character.Root.Position.Z==0)
print("PASS: four real entertainment state machines, opt-in/cancel and conservation/cap, phase and PvP scope, original-character portal return")
''')

# v1.1.34: test the real audience fallback and the independent special actor.
load(r'''
local t=10
os.clock=function()return t end
local function v(x,y,z)
    return setmetatable({X=x,Y=y,Z=z},{
        __index=function(a,k)
            if k=="Magnitude" then return math.sqrt(a.X*a.X+a.Y*a.Y+a.Z*a.Z) end
            if k=="Unit" then local n=math.sqrt(a.X*a.X+a.Y*a.Y+a.Z*a.Z) return v(a.X/n,a.Y/n,a.Z/n) end
            if k=="Dot" then return function(a,b)return a.X*b.X+a.Y*b.Y+a.Z*b.Z end end
        end,
        __add=function(a,b)return v(a.X+b.X,a.Y+b.Y,a.Z+b.Z)end,
        __sub=function(a,b)return v(a.X-b.X,a.Y-b.Y,a.Z-b.Z)end,
        __mul=function(a,b)return v(a.X*b,a.Y*b,a.Z*b)end})
end
Vector3={new=v}
local function cf(a)
    local pos=a or v(0,0,0)
    return setmetatable({Position=pos},{__index=function(a,k)
        if k=="Rotation" then return cf() end
        if k=="ToObjectSpace" then return function(a,b)return cf(b.Position-a.Position)end end
    end,__mul=function(a,b)return cf(a.Position+b.Position)end})
end
CFrame={new=cf,lookAt=function(a,b)return cf(a)end}
Color3={fromRGB=function(...)return {...}end}
local function model(x)
    local m={Parent=true,Head={},Hum={Health=100},Root={Position=v(x,3,0),CFrame=cf(v(x,3,0))}}
    function m:FindFirstChildOfClass(k)return k=="Humanoid" and self.Hum end
    function m:GetDescendants()return {}end
    function m:GetPivot()return self.Root.CFrame end
    function m:PivotTo(c)self.Root.Position=c.Position self.Root.CFrame=c end
    function m:SetAttribute(k,val)self[k]=val end
    function m:Destroy()self.Parent=nil self.Destroyed=true end
    function m.Hum:MoveTo(p)self.Goal=p end
    return m
end
local player={Character=model(1)}
local players={GetPlayers=function()return {player}end}
game={GetService=function(_,name)return name=="Players" and players or {}end}
local U={part=function(m)return m and m.Root end,root=function(p)return p.Character.Root end,isDown=function(m)return m.Down end,
    inside=function(_,p)return p.X<60 end,isClear=function()return true end,warn=function()end}
local template={Clone=function()return model(0)end}
local Actors={template=function()return template end,sanitize=function()end}
local Anim={update=function()end,destroy=function()end}
local Exact={}
script={Parent={Util="Util",Actors="Actors",CrowdAnimation="Anim",ExactAssets="Exact"}}
require=function(k)return ({Util=U,Actors=Actors,Anim=Anim,Exact=Exact})[k]end
local A='''+module("PanelAudience")+r'''
local S='''+module("SpecialNPCs")+r'''
local ctx={runtime={},config={Panel={AudienceCap=8,MinimumAudience=4,SpawnReserve=16,SpawnLifetime=180}},hotel={anyRoomAt=function()return false end}}
local roster={}
ctx.npcs={records=roster,byModel={},alive=function(_,r)return r.Model.Parent and r.Hum.Health>0 end,
    register=function(_,m,fixed,role,extra)
        assert(extra==true and role=="Attendee")
        if #roster>=5 then return end
        local r={Model=m,Root=m.Root,Hum=m.Hum,PanelExtra=true}
        roster[#roster+1]=r return r
    end,
    stop=function(_,r)r.Stopped=true end,
    unregister=function(_,r)r.Unregistered=true return true end,
    nav={registerAmbient=function()end}}
ctx.soloCrowd={template=template,ground={rootAt=function(_,p)if p.X~=8 then return p end end}}
local a=setmetatable({ctx=ctx,extras={}},A)
local panel={Stage={Model={Name="Room1"},Room={},Audience={Position=v(0,3,0)},Seats={}},NPCs={}}
panel.Stage.Active=panel
for i=1,8 do panel.Stage.Seats[i]={Position=v(i*4,3,0),CFrame=cf(v(i*4,3,0))} end
local real=model(4);local late=model(45)
local arrived={Model=real,Hum=real.Hum,Root=real.Root,Seat=v(4,3,0),Panel=panel,PanelSeat=1}
local delayed={Model=late,Hum=late.Hum,Root=late.Root,Seat=v(12,3,0),Panel=panel,PanelSeat=3}
panel.NPCs[arrived]=true panel.NPCs[delayed]=true
assert(a:ensure(panel)==4 and arrived.PanelArrived)
assert(delayed.Panel==nil and delayed.Stopped and panel.Rejected[delayed] and not panel.NPCs[delayed])
assert(#roster==3)
local seats={} for r in pairs(panel.NPCs) do assert(not seats[r.PanelSeat]) seats[r.PanelSeat]=true end
assert(not seats[2]) -- blocked physical seat
assert(a:ensure(panel)==4 and #roster==3)
local spare=roster[1];spare.Panel=nil
a.extras[spare]=t-61 a:retire(t)
assert(spare.Unregistered and spare.Model.Destroyed and not a.extras[spare])
assert(roster[2].Model.Parent) -- active panel never retired
panel.Stage.Active=nil assert(a:ensure(panel)==0)
print("PASS: actual arrived-seat minimum, blocked seat, displaced late invitation, duplicate prevention, bounded extra lifetime and active panel safety")
local m=model(0); local r={Model=m,Root=m.Root,Hum=m.Hum,SpeechAt={}}
local rootResult=ctx.soloCrowd.ground
rootResult.rootAt=function()return v(1,3,0)end
local s=setmetatable({ctx=ctx,owner=r,records={r},byModel={[m]=r},cfg={InspectionSeconds=3,ObserveRadius=45,SpeakCooldown=7},ground=rootResult,
    nav={stop=function()end,forget=function()end,Traffic={flatClear=function()return true end},Policy={}}},S)
local lines={}
function s:say(_,key,line)lines[#lines+1]=line return true end
local punches=0
ctx.punch={anim={play=function(_,actor,kind)assert(actor==m and kind=="Punch")punches=punches+1 end}}
assert(s:punchContact(m,player,player.Character) and m.Hum.Health==100 and punches==1)
assert(s:punchContact(m,player,player.Character) and punches==1)
assert(lines[#lines]=="Thanks for the fist bump bro")
local art={Destroy=function(self)self.Destroyed=true end}
local escrow=0
ctx.gear={beginInspection=function()escrow=escrow+1 return art,true,{}end,
    clearInspectionArt=function()end,
    returnInspection=function(_,p,e,char,vault,enabled)assert(p==player and char==player.Character and enabled)escrow=escrow-1 end}
local entry={}
t=15
assert(s:meleeContact(m,player,player.Character,entry) and escrow==1 and s.loan)
assert(s:meleeContact(m,player,player.Character,entry) and escrow==1)
s:finishLoan() s:finishLoan()
assert(escrow==0 and art.Destroyed and not s.loan)
assert(s:dodge(m,player.Character,v(1,0,0)) and m.Hum.Goal and m.Hum.WalkSpeed==22)
local previous=m.Hum.Goal
s.nav.Traffic.flatClear=function()return false end t=18
assert(s:dodge(m,player.Character,v(1,0,0)) and m.Hum.Goal==previous)
ctx.npcs.byModel[late]=delayed
s:observeFight(late,player.Character)
assert(lines[#lines]=="Very realistic role play!")
s:observeWeapon(player,player.Character)
assert(lines[#lines]=="Amazing prop artists nowadays!")
s:panelChaos(panel)
assert(lines[#lines]=="Wow I wonder what that one was about")
assert(not s:record(late) and not s:punchContact(late,player,player.Character))
assert(not ctx.npcs.byModel[m])
m.Hum.Health=0 assert(not s:record(m))
print("PASS: independent owner registry, harmless fist bump rate limit, single loan and idempotent return, safe dodge and observation dialogue")
''')

# Verify the live integration points are mapped and use the owner registry rather
# than granting ordinary gear or crowd membership to the venue owner.
assert 'specialNPCs:punchContact' in (ROOT/'src/server/Punch.lua').read_text()
assert 'specialNPCs:dodge' in (ROOT/'src/server/CombatProjectiles.lua').read_text()
gear=(ROOT/'src/server/MerchGear.lua').read_text()
assert 'e.Model.Parent=vault' in gear and 'e.Model.Parent=backpack' in gear
assert 'r.Tools[e.Id]==e' in gear and 'Access.canUse(data,self.ctx.config,e.Id)' in gear
assert 'self.ctx.panelAudience.ensure' in (ROOT/'src/server/Panels.lua').read_text()
assert 'r.PanelExtra' in (ROOT/'src/server/SoloCrowd.lua').read_text()
print("PASS: owner contact integration, real Tool escrow/authorization, and reserved attendance population")
# v1.1.35: real event scoring, phase progression and isolation rules.
load(r'''
local R='''+module("ConventionEventRules")+r'''
local schedule={{Id="DanceBattle",Hour=10},{Id="MedievalBattle",Hour=14},{Id="DanceBattle",Hour=18}}
local rows=R.upcoming(schedule,18.1,4)
assert(#rows==4 and rows[1].At==34 and rows[2].At==38 and rows[3].At==42 and rows[4].At==58)
assert(rows[1].Key~=rows[4].Key)
local a={Armed=false,Index=1,Team=1,Score=0,Correct=0,Speed=0}
local b={Armed=true,Index=2,Team=2,Score=0,Correct=0,Speed=0}
assert(not R.score(a,2,2,0) and a.Score==0)
a.Armed=true
assert(R.score(a,2,2,.9) and a.Score==2 and not R.score(a,2,2,1))
assert(R.score(b,1,2,.3) and b.Score==-1)
assert(R.winner({a,b},function()return true end)==a)
a.Answered=false b.Answered=false
assert(R.score(a,1,1,.5) and R.score(b,1,1,.1))
assert(R.contact(nil,nil,"Signup")==nil and R.contact(a,nil,"Battle")==false)
assert(R.contact(a,b,"Prep")==false and R.contact(a,b,"Battle")==true)
b.Team=1 assert(R.contact(a,b,"Battle")==false) b.Team=2
b.Out=true assert(R.contact(a,b,"Battle")==false)
assert(R.battleResult({a,b},function(x)return not x.Out end)==1)
assert(R.battleResult({a,b},function()return false end)==0)
assert(R.battleResult({a,b},function()return true end)==nil)
print("PASS: convention event schedule across midnight, cue arming/debounce, scoring, winner and team combat rules")
''')
local_event=(ROOT/"src/server/ConventionEvents.lua").read_text()
load(r'''
local function v(x,y,z) return setmetatable({X=x,Y=y,Z=z},{__sub=function(a,b)return v(a.X-b.X,a.Y-b.Y,a.Z-b.Z)end}) end
Vector3={new=v} Color3={fromRGB=function() return {} end}
Enum={Material={SmoothPlastic=1,Neon=2}}
game={GetService=function()return{}end}
script={Parent=setmetatable({},{__index=function(_,k)return k end})}
local R='''+module("ConventionEventRules")+r'''
require=function(k) if k=="ConventionEventRules" then return R else return {} end end
local E=assert(load('''+literal(lower(local_event))+r'''))()
local function row(i)
    local a={Index=i,Root={Position=v(0,3,0)},Model={},Hum={Health=100},Spot={Floor=v(0,0,0),Pads={}},Team=i}
    for j=1,4 do a.Spot.Pads[j]={Part={},Text={},Floor=v(3*j,0,0)} end
    return a
end
local one,two=row(1),row(2)
local idCF={VectorToObjectSpace=function(_,d)return d end}
local e={Id="test",Kind="DanceBattle",Rows={one,two},Site={CF=idCF},Round=0}
local n,finished=0,false
local s=setmetatable({active=e,cfg={DanceReset=1,DanceCueSeconds=2,DanceCues=5,DanceCash=20,DancePrize="prize"},rng={NextInteger=function(_,a)return a end,NextNumber=function(_,a)return a end}},E)
function s:present(r) return r and not r.Out end
function s:announce() end function s:status() end
function s:award(r,cash,prize) assert(r==one and cash==20 and prize=="prize") n=n+1 end
function s:finish() finished=true end
s:startRound(e,0)
local t=0
for round=1,5 do
    for cue=1,5 do
        assert(e.Phase=="DanceReset" and e.Round==round)
        one.Root.Position=v(0,3,0) two.Root.Position=v(0,3,0)
        t=e.Ends s:dance(e,t)
        assert(e.Phase=="DanceCue")
        one.Root.Position=v(3,3,0) two.Root.Position=v(6,3,0)
        s:dance(e,t+.2) s:dance(e,t+.3)
        assert(one.Score==2*cue and two.Score==-cue)
        t=e.Ends s:dance(e,t)
    end
    assert(e.Phase=="DanceResult" and n==round)
    t=e.Ends s:dance(e,t)
end
assert(finished and n==5)
s.byModel={[one.Model]=one,[two.Model]=two} s.active={Phase="Battle"}
assert(s:policy(one.Model,two.Model)==true and s:policy({},two.Model)==false)
s.active.Phase="Prep" assert(s:policy(one.Model,two.Model)==false and not s:allowPunch(one.Model))
print("PASS: five real dance rounds, 25 server-measured cues, one award per round, and participant isolation")
''')

# Revision: calendar is data-only and construction does not launch a worker.
main=(ROOT/'src/server/Main.server.lua').read_text()
config=(ROOT/'src/shared/Config.lua').read_text()
client=(ROOT/'src/client/WCE_Client.client.lua').read_text()
assert 'AutoRun=false' in config and 'MaxParticipants=4' in config
assert main.count('require(script.Parent.ConventionEvents)')==1
assert 'function ctx:loadConventionEvents()' in main
assert '{"conventionEvents","ConventionEvents"}' not in main
assert 'protectedJoinStep("convention calendar"' not in main
assert 'ctx:scheduleConventionEvents()' in main
assert 'WCE_EventStatus' not in (ROOT/'default.project.json').read_text()
assert 'addRow(button(content,"Convention calendar"' in client
assert 'Enum.KeyCode.C,Enum.KeyCode.DPadRight' in client
assert 'if changed then' in client and 'view.CalendarTimer.Text' in client
load(r'''
local R='''+module("ConventionEventRules")+r'''
local cfg={Schedule={{Id="DanceBattle",Hour=10},{Id="MedievalBattle",Hour=14},{Id="DanceBattle",Hour=18}},Enabled=true}
local calendar=R.calendar(cfg,23.5,false)
assert(calendar.Enabled and not calendar.Automatic and calendar.Rows[1].DayOffset==1)
assert(calendar.Rows[1].Name=="Dance battle" and calendar.Hour==23.5)
local c,b=R.siteLimits({MaxParticipants=4,MaxSiteSamples=144})
assert(c==4 and b==144)
c,b=R.siteLimits({MaxParticipants=1000,MaxSiteSamples=100000})
assert(c==6 and b==192)
Vector3={new=function()end} Color3={fromRGB=function()return {}end}
local player={}
local roster={player}
game={GetService=function()return {GetPlayers=function()return roster end}end}
script={Parent=setmetatable({},{__index=function(_,k)return k end})}
require=function(k)if k=="ConventionEventRules" then return R elseif k=="Util" then return {warn=function()end} else return {} end end
Random={new=function()return {}end}
local worker,spawns=nil,0
task={spawn=function(f)spawns=spawns+1 worker=f end,wait=function()end}
local E=assert(load('''+literal(lower(local_event))+r'''))()
local ctx={config={ConventionEvents=cfg},hour=9,joinTickets={},readyPlayers={},profiles={get=function()return {}end}}
local e=E.new(ctx)
assert(spawns==0 and not e.active and not e.Automatic)
local opened=0
function e:open(slot,now,forced) opened=opened+1 assert(forced and slot.Id=="DanceBattle") self.active={} return true end
assert(not e:force("DanceBattle") and opened==0)
ctx.joinTickets[player]={Confirmed=true} ctx.readyPlayers[player]=true
assert(e:force("DanceBattle") and opened==1 and spawns==1 and not e.Automatic)
assert(not e:force("DanceBattle") and spawns==1)
e:start(false) assert(spawns==1)
function e:tick() self.active=nil end
worker() assert(not e.Running and not e.active)
assert(spawns==1 and opened==1)
function e:open() error("simulated geometry failure") end
function e:finish()self.active=nil end
local ok,err=e:force("DanceBattle")
assert(not ok and tostring(err):find("simulated geometry failure") and not e.Opening and not e.active and spawns==1)
function e:open()self.active={}return true end
assert(e:force("DanceBattle") and spawns==2)
assert(e:cancel() and e.active and e.CancelRequested==e.active)
worker() assert(not e.active and not e.Running and not e.CancelRequested)
-- The constructor and ordinary calendar path are independent of geometry.
print("PASS: idle event constructor, confirmed-player requirement, one manual worker, no idle scheduler, calendar and geometry limits")
''')
print("PASS: stable bootstrap isolation, calendar access and unchanged authored GUI mapping")
# Actual site finder: refuse an arbitrary workspace scan and respect sampled-geometry budget.
load(r'''
local R='''+module("ConventionEventRules")+r'''
local mt={}
local function v(x,y,z)return setmetatable({X=x,Y=y,Z=z},mt)end
mt.__add=function(a,b)return v(a.X+b.X,a.Y+b.Y,a.Z+b.Z)end
Vector3={new=v}
local cfmt={}
local function cf(x,y,z)
    return setmetatable({Position=v(x,y,z),UpVector=v(0,1,0),Rotation={}},cfmt)
end
cfmt.__mul=function(a,b)return a end
cfmt.__index={PointToWorldSpace=function(self,val)return self.Position+val end}
CFrame={new=function(x,y,z)if type(x)=="table" then return cf(x.X,x.Y,x.Z)end return cf(x,y,z)end}
OverlapParams={new=function()return {}end} RaycastParams={new=function()return {}end}
Enum={RaycastFilterType={Exclude=1}}
local zone={Name="Main area",Anchored=true,CanCollide=false,Position=v(0,5,0),Size=v(80,10,80),CFrame=cf(0,5,0)}
function zone:IsA(k)return k=="BasePart"end
function zone:GetAttribute()return nil end
local folder={GetChildren=function()return {zone}end}
local raycasts,checks,yields,blocked=0,0,0,false
workspace={Zones=folder,FindFirstChild=function(self,k)return self[k]end,
    GetChildren=function()error("unexpected workspace scan")end,
    Raycast=function(_,origin)raycasts=raycasts+1 return {Normal=v(0,1,0),Position=v(origin.X,0,origin.Z)} end,
    GetPartBoundsInBox=function()checks=checks+1 return blocked and checks%35==0 and {true} or {} end}
task={wait=function()yields=yields+1 end}
script={Parent=setmetatable({},{__index=function(_,k)return k end})}
require=function(k)
    if k=="ConventionEventRules" then return R end
    if k=="CrowdGround" then return {exclusions=function()return {}end}end
    return {part=function()end,sceneFolder=function(name)return workspace:FindFirstChild(name)end}
end
local S='''+module("ConventionEventSites")+r'''
local ctx={profiles={},config={ConventionEvents={MaxParticipants=4,MaxSiteSamples=144}},
    hotel={anyRoomAt=function()return nil end},soloCrowd={ground={Reference=0,nav={Policy={floorAllowed=function()return true end,zoneAt=function()end}}}}}
local site,why=S.find(ctx,"DanceBattle")
assert(site,why)
assert(#site.Spots==4 and #site.Spots[1].Pads==4 and raycasts==37 and checks==37 and yields==4)
raycasts,checks,yields,blocked=0,0,0,true
ctx.config.ConventionEvents.MaxSiteSamples=36
local bad,reason=S.find(ctx,"DanceBattle")
assert(not bad and reason and raycasts<=36 and checks<=36)
print("PASS: real site finder on mocked clear/blocked floor, four-station cap, cached query parameters, yielded hard sampling budget")
''')

# v1.1.36: exercise the actual NPC browse/commit path, including stale quotes,
# blocked approaches, disabled effects, a failed purchase, and receipt routing.
load(r"""
local time=20
local savedClock=os.clock
os.clock=function()return time end
math.clamp=function(x,a,b)return math.max(a,math.min(b,x))end
table.find=function(t,v)for i,x in ipairs(t)do if x==v then return i end end end
local mt={}
local function v(x,y,z)return setmetatable({X=x,Y=y,Z=z,Magnitude=math.sqrt(x*x+y*y+z*z)},mt)end
mt.__sub=function(a,b)return v(a.X-b.X,a.Y-b.Y,a.Z-b.Z)end
Vector3={new=v}
workspace={}
local function part(pos)
    local attrs={}
    return {Position=pos,IsDescendantOf=function()return true end,
        GetPivot=function(self)return {Position=self.Position}end,
        GetAttribute=function(_,k)return attrs[k]end,SetAttribute=function(_,k,val)attrs[k]=val end}
end
local function player(x)
    local root=part(v(x,0,0))
    return {Character={FindFirstChild=function()return root end}}
end
local owner,far,notReady=player(1),player(60),player(2)
local messages={}
game={GetService=function()return {GetPlayers=function()return {owner,far,notReady}end}end}
local F="""+module("TransactionFeel")+r"""
local U={isClear=function()return true end}
local T={ApproachArrival=3,ApproachMaxDistance=8,StandBatch=3,StandServiceInterval=4}
local N={near=function()return true end}
script={Parent=setmetatable({},{__index=function(_,k)return k end})}
require=function(k)if k=="TransactionFeel" then return F elseif k=="Util" then return U elseif k=="CrowdTuning" then return T elseif k=="CrowdNavigation" then return N else return {}end end
local B="""+module("Booths")+r"""
local s={Owner=owner,Part=part(v(0,0,0)),Listings={shirt=10},SaleStats={},Piles={shirt={Units={part(v(0,1,0))}}}}
local r={Booth=s,Root=part(v(1,0,0)),ShopGoal=v(1,0,0)}
local calls,paid,soldUnits,refreshes,notices,stock=0,0,0,0,0,12
local demand,accept,approach=true,true,true
local ctx={config={TransactionFeel={Enabled=true,NPCBrowseSeconds=.55,Radius=36}},
    readyPlayers={[owner]=true,[far]=true},
    send=function(_,p,k,d)table.insert(messages,{p,k,d})end,
    notice=function()notices=notices+1 end,
    npcs={rng={NextInteger=function(_,lo,hi)return lo end}},
    commerce={batchQuantity=function()return math.min(stock,3)end,
    npcSale=function(_,p,buyer,id,price,booth,q)
        calls=calls+1
        assert(p==owner and buyer==r and id=="shirt" and booth and price==s.Listings.shirt)
        if not accept then return false end
        paid=paid+price*q stock=stock-q
        return true
    end}}
local b=setmetatable({ctx=ctx,exclusions=function()return {}end,walkUp=function()return approach end,
    options=function()return demand and stock>0 and {"shirt"} or {}end,
    recordSale=function(_,stand,p,stats,price,n,source)assert(stand==s and p==owner and stats==s.SaleStats and source=="NPC")soldUnits=soldUnits+n end,
    refresh=function()refreshes=refreshes+1 end},B)
local function waiting()
    local ok,reason=b:npcBuy(r,s)
    assert(not ok and reason=="Wait")
end
waiting()
assert(calls==0 and paid==0 and #messages==1 and messages[1][1]==owner and messages[1][3].Phase=="Preview")
time=20.25 waiting() assert(#messages==1 and paid==0)
time=20.6
assert(b:npcBuy(r,s))
assert(calls==1 and paid==30 and soldUnits==3 and stock==9 and refreshes==1 and not r.StandPreview)
assert(#messages==2 and messages[2][3].Phase=="Commit" and messages[2][3].Display==nil)
waiting() assert(calls==1)
time=25 waiting()
s.Listings.shirt=15
time=25.6 waiting() assert(calls==1 and r.StandPreview.Price==15)
time=26.2
demand=false
assert(not b:npcBuy(r,s) and calls==1)
demand=true
-- Changed rental: old quote cannot commit even if price is identical.
s.SaleStats={}
waiting() assert(calls==1)
time=26.8 accept=false
local count=#messages
assert(not b:npcBuy(r,s) and calls==2 and paid==30 and not r.StandPreview and #messages==count)
-- Exact disabled behavior: no preview/commit scene, no cosmetic debit.
ctx.config.TransactionFeel.Enabled=false accept=true time=30
assert(b:npcBuy(r,s) and calls==3 and paid==75 and #messages==count)
F.receipt(ctx,owner,"normal") assert(notices==1)
ctx.config.TransactionFeel.Enabled=true
F.receipt(ctx,owner,"confirmed")
assert(messages[#messages][2]=="CommerceReceipt")
ctx.send=function()error("cosmetic transport failed")end
F.receipt(ctx,owner,"fallback") assert(notices==2)
os.clock=savedClock
print("PASS: real NPC browse, no optimistic sale, rate limit, repricing/rental revalidation, rejection, disabled mode, nearby-only preview/commit and receipt fallback")
""")
# Inspect the actual wallet function, not a duplicate implementation.
client=(ROOT/"src/client/WCE_Client.client.lua").read_text()
wallet=client[client.index("local earnedTotal,earningsUntil="):client.index("local function placeEarnings()")]
load(r"""
local t=10
local savedClock=os.clock
os.clock=function()return t end
local config={TransactionFeel={Enabled=true}}
local earnings={}
local colors={Green="gain",Accent="spend"}
local pulses=0
script={Parent={TransactionFeel="Feel"}}
require=function()return {pulse=function()pulses=pulses+1 end}end
"""+lower(wallet)+r"""
showEarnings(0) assert(not earnings.Visible and pulses==0)
showEarnings(10) assert(earnings.Text=="+$10" and earnings.TextColor3=="gain")
showEarnings(5) assert(earnings.Text=="+$15")
showEarnings(-7) assert(earnings.Text=="−$7" and earnings.TextColor3=="spend")
showEarnings(-2) assert(earnings.Text=="−$9")
showEarnings(2) assert(earnings.Text=="+$2")
t=20 showEarnings(4) assert(earnings.Text=="+$4")
config.TransactionFeel.Enabled=false
showEarnings(-9) assert(earnings.Text=="+$4" and pulses==6)
os.clock=savedClock
print("PASS: real wallet gain/spend aggregation, expiry, zero-delta suppression and presentation toggle")
""")
feel=(ROOT/"src/client/TransactionFeel.lua").read_text()
serverfeel=(ROOT/"src/server/TransactionFeel.lua").read_text()
assert "while #effects>=4" in feel and "Debris:AddItem(marker,.85)" in feel and "Debris:AddItem(highlight,1)" in feel
assert "Enum.UserInputType.Touch" in feel and "Enum.KeyCode.ButtonA" in feel and "button.Activated" in feel
assert "RenderStepped:Connect" not in feel and 'Instance.new("Part")' not in feel and ":Clone(" not in feel
assert "task.spawn" not in serverfeel and "task.wait" not in serverfeel and "GetDescendants" not in serverfeel
assert "r.StandPreview=nil r.Booth=nil" in (ROOT/"src/server/NPCs.lua").read_text()
print("PASS: capped local nonphysical effects, native confirmation paths, cleared customer references and no new server workers")

# v1.1.37: actual packer prioritizes each in-stock staff and preserves sign.
load(r'''
game={GetService=function()return {}end}
script={Parent={}}
require=function()return {}end
local P='''+module("BoothPresentation")+r'''
local sign={X=-2.5,Z=.5,W=1.66,D=.76}
local requests={}
for _,id in ipairs({"meteor","woodland","ice","wind"}) do
    for copy=1,3 do requests[#requests+1]={Id=id,Copy=copy,X=2.1,Z=2.1,Staff=true} end
end
local function separated(a,b)
    return a.X+a.W<=b.X or b.X+b.W<=a.X or a.Z+a.D<=b.Z or b.Z+b.D<=a.Z
end
local narrow=P.staffPack(5,2.8,requests,{sign})
local prior={sign}
for _,id in ipairs({"meteor","woodland","ice","wind"}) do
    local pos=assert(narrow[id] and narrow[id][1],id.." missing")
    assert(pos.W>=1.05 and pos.D>=1.05)
    assert(pos.X>=-2.5 and pos.X+pos.W<=2.5 and pos.Z>=-1.4 and pos.Z+pos.D<=1.4)
    for _,other in ipairs(prior) do assert(separated(pos,other)) end
    prior[#prior+1]=pos
end
local wide=P.staffPack(18,8,requests,{sign})
for _,id in ipairs({"meteor","woodland","ice","wind"}) do
    assert(wide[id][1] and wide[id][2] and wide[id][3])
    assert(wide[id][1].W>=2.09 and wide[id][1].D>=2.09)
end
print("PASS: compact standing staff layout includes four variants and the sign; ample space preserves all measured footprints and extra copies")
''')

load(r'''
local now=100
local oldClock=os.clock
os.clock=function()return now end
math.clamp=function(x,a,b)return math.max(a,math.min(b,x))end
table.find=function(t,v)for i,x in ipairs(t)do if x==v then return i end end end
game={GetService=function()return {}end}
workspace={}
Vector3={new=function()end}
local U={integer=function(x,a,b)return type(x)=="number" and x%1==0 and x>=a and x<=b end,
    isDown=function(m)return m.Down end,part=function(m,k)return m.Root end}
local T={MaxDealerBatch=3,RepeatPurchaseSeconds=25,PurchaseCooldown=8}
script={Parent=setmetatable({},{__index=function(_,k)return k end})}
require=function(k)
    if k=="Util" then return U elseif k=="CrowdTuning" then return T
    elseif k=="ClassicClothing" then return {isClassic=function()return false end} end
    return {}
end
local N='''+module("NPCs")+r'''
local B='''+module("Booths")+r'''
local C='''+module("Commerce")+r'''
local model={Parent=workspace,IsDescendantOf=function()return true end}
local hum={Health=100}
local root={IsDescendantOf=function()return true end}
local r={BudgetCap=320,Budget=170,BuyAt=0,Owned={},Model=model,Root=root,Hum=hum}
local owner={}
local data={Money=400,Inventory={laser=4,shirt=12}}
local ctx={config={Booth={NPCBudget=180,NPCPremiumBudget=320,NPCPriceMultiplier=2,MaxPrice=1000},MaxMoney=10000,
    Items={laser={Category="Laser",SellPrice=100,GearKind="Laser"},shirt={Category="Shirt",SellPrice=25}}},
    gear={ready=function()return true end},profiles={get=function()return data end}}
local n=setmetatable({ctx=ctx},N) ctx.npcs=n
local b=setmetatable({ctx=ctx},B)
local c=setmetatable({ctx=ctx},C)
local stand={Listings={laser=140,shirt=25}}
n.LaserReserve=b:laserReserve({[stand]={Stock={"laser","shirt"}}})
assert(n.LaserReserve==140 and n:spendable(r,"shirt")==30 and n:spendable(r,"laser")==170)
assert(n:afford(r,"laser",140) and n:afford(r,"shirt",25))
assert(c:batchQuantity(owner,r,"shirt",25,3)==1 and c:batchQuantity(owner,r,"laser",140,3)==1)
assert(#b:options(r,stand,{"shirt","laser"})==1 and b:options(r,stand,{"shirt","laser"})[1]=="laser")
r.Budget=130
assert(n:affordReason(r,"laser",140)=="Saving shopping budget" and not n:afford(r,"shirt",25))
r.BudgetCap=180
assert(n:spendable(r,"shirt")==130 and n:afford(r,"shirt",25,3))
r.Budget=320
assert(n:affordReason(r,"laser",250)=="Price over demand limit")
r.LastPurchase={laser=99}
assert(n:affordReason(r,"laser",140)=="Repeat purchase cooldown")
n.LaserReserve=b:laserReserve({[stand]={Stock={"shirt"}}})
assert(n.LaserReserve==nil and n:spendable(r,"shirt")==320)
os.clock=oldClock
print("PASS: valid laser listings reserve existing premium budget, prioritize eligible laser quotes, respect price and repeat limits, bound batches and release reserve when delisted")
''')

load(r'''
local now=100
local oldClock=os.clock
os.clock=function()return now end
game={GetService=function()return {}end}
workspace={}
Vector3={new=function()end}
local U={part=function(m,k)return m.Root end,isDown=function(m)return m.Down end}
script={Parent=setmetatable({},{__index=function(_,k)return k end})}
require=function(k)if k=="Util" then return U else return {} end end
local G='''+module("MerchGear")+r'''
local hum={Health=100}
local root={AssemblyLinearVelocity={Magnitude=0}}
local model={Parent=workspace,Root=root,FindFirstChildOfClass=function()return hum end,IsDescendantOf=function()return true end}
local npc={Model=model,Hum=hum,Root=root,Owned={old=1,new=1},NavState="Idle"}
local r={NPC=npc,Tool={Id="old",Model={Parent=model}}}
local equipped,destroyed={},0
local g=setmetatable({ctx={config={TransactionFeel={Enabled=true,CustomerShowSeconds=1.1},
    Items={old={GearKind="Sword"},new={GearKind="Laser"},gun={GearKind="Gun"}}}},npcs={[npc]=r}},G)
function g:makePurchaseVisual(n,item)
    return {Parent=model,Destroy=function(self)self.Parent=nil destroyed=destroyed+1 end}
end
function g:npcEquip(n,id)
    self:clearShowcase(r) r.PurchaseEquip=nil
    equipped[#equipped+1]=id r.Tool={Id=id,Model={Parent=model}}
    return true
end
local ok,kind=g:npcPurchase(npc,"new")
assert(ok and kind=="Offhand" and r.Showcase and r.Tool.Id=="old" and #equipped==0)
assert(npc.Owned.new==1 and npc.PurchaseShowUntil>now)
g:showcaseStep(npc,r,100.5) assert(r.Showcase and destroyed==0)
g:showcaseStep(npc,r,101.2) assert(not r.Showcase and destroyed==1 and r.Tool.Id=="old")
npc.Booth={}
g:showcaseStep(npc,r,106) assert(#equipped==0)
npc.Booth=nil
g:showcaseStep(npc,r,106) assert(equipped[1]=="new" and not r.PurchaseEquip and npc.Owned.new==1)
now=110
assert(g:npcPurchase(npc,"old"))
npc.Rage={}
g:showcaseStep(npc,r,110.1) assert(destroyed==2 and not r.Showcase and not r.PurchaseEquip)
npc.Rage=nil
r.Tool=nil
local ok,kind=g:npcPurchase(npc,"old") assert(ok and kind=="Reach" and not r.Showcase)
r.Tool={Id="gun",Model={Parent=model}}
assert(g:npcPurchase(npc,"new") and not r.Showcase and r.Tool.Id=="new")
os.clock=oldClock
print("PASS: occupied NPC keeps primary, temporarily shows passive item, cleans up on expiry/combat, later selects only owned item, and avoids two-handed conflict")
''')

# Resizing an old calendar after its tiles were removed must be a harmless no-op.
calendar=(ROOT/"src/client/ReturnCalendar.lua").read_text()
resize=calendar[calendar.index("local function resize(scroller)"):calendar.index("function R.render(")]
load(r'''
UDim2={fromOffset=function(x,y)return {X=x,Y=y}end}
local row={Parent={},AbsoluteSize={X=650},FindFirstChild=function(self,k)return self[k] end}
'''+lower(resize)+r'''
assert(resize(row)==false)
for i=1,7 do row["Day"..i]={} end
resize(row) assert(row.Day1.Size.X>=84 and row.Day7.Size.X==row.Day1.Size.X)
row.Day1=nil
assert(resize(row)==false)
row.Parent=nil
assert(resize(row)==false)
print("PASS: late calendar resize ignores incomplete/destroyed tiles and still sizes seven valid cards")
''')
# v1.1.38: reproduce the actual stand "Unavailable" state, then take the
# exact server paths used by the replacement and the Buy & list buttons.
load(r'''
math.clamp=function(v,a,b)return math.max(a,math.min(b,v))end
table.find=function(t,v)for i,x in ipairs(t)do if x==v then return i end end end
workspace={}
game={GetService=function()return {}end}
local rules='''+module("StandRules")+r'''
local U={str=function(v)return type(v)=="string"end,integer=function(v,a,b)return type(v)=="number" and v%1==0 and v>=a and v<=b end}
local Feel={receipt=function()end}
local presentation={available=function(_,_,d,id)return d and d.Inventory[id] or 0 end,snapshot=function()return {Count=0}end}
script={Parent=setmetatable({},{__index=function(_,k)return k end})}
require=function(k)
    if k=="StandRules" then return rules elseif k=="Util" then return U
    elseif k=="TransactionFeel" then return Feel elseif k=="BoothPresentation" then return presentation end
    return {}
end
local Shops='''+module("Shops")+r'''
local Permits='''+module("Permits")+r'''
local B='''+module("Booths")+r'''
local p,other={DisplayName="Seller"},{DisplayName="Other"}
local d={Money=125,Inventory={shirt=4,staff=1},Permits={magic="Granted",lasers="Granted",spacegear="Granted",hat="Pending"}}
local cfg={MaxMoney=100000,MaxItemCount=100,Booth={MaxListings=10,MaxPrice=1000,NPCPriceMultiplier=2,NPCPremiumBudget=320},
    Wholesale={MinBatch=5,PriceMultiplier=.8},
    Items={shirt={WearSlot="Shirt",ShopPrice=10,SellPrice=10},
    staff={Category="Magic",Permit="magic",ShopPrice=120,SellPrice=100},
    staff2={Category="Magic",Permit="magic",ShopPrice=125,SellPrice=100},
    laser={Category="Laser",Permit="lasers",ShopPrice=100,SellPrice=90},
    laser2={Category="Laser",Permit="lasers",ShopPrice=110,SellPrice=90},
    laser3={Category="Laser",Permit="lasers",ShopPrice=120,SellPrice=90},
    laser4={Category="Laser",Permit="lasers",ShopPrice=130,SellPrice=90},
    hat={Category="Hat",Permit="hat",ShopPrice=20,SellPrice=20},
    helmet={Category="Space",Permit="spacegear",ShopPrice=40,SellPrice=30}}}
local ctx={config=cfg,profiles={get=function(_,who)if who==p or who==other then return d end end},
    assetReady=function(item)return item~=cfg.Items.helmet end,
    clothing={ready=function()return true end},
    notice=function()end,state=function()end,announce=function()end,commerce={dealerOpen=function()return true end}}
ctx.permits=setmetatable({ctx=ctx},Permits)
ctx.shops=setmetatable({ctx=ctx},Shops)
local attrs={}
local part={GetAttribute=function(_,k)return attrs[k]end,SetAttribute=function(_,k,v)attrs[k]=v end}
local s={Id=1,RentalSerial=2,Owner=p,Part=part,Name="Stand",Listings={shirt=44},Announced=true,
    AutoPending={shirt=true},ManualRemoved={staff=true}}
local b=setmetatable({ctx=ctx,owned={[p]=s},session=function()return s end,
    refresh=function()end,show=function()end},B)
local payload=b:payload(p,s)
assert(payload.Wholesale.Magic.Ready==2 and payload.Wholesale.Magic.SlotBlocked)
assert(payload.Groups.Magic.Listable==0 and payload.Groups.Magic.EligibleOwned==1)
assert(not payload.Wholesale.Laser.Orders["3"] and payload.Wholesale.Laser.Ready==4)
assert(payload.Wholesale.Hat.Locked==1 and payload.Wholesale.Space.Missing==1)
-- Wholesale remains independent of stand space.
assert(ctx.shops:categories(p,d,nil).Laser.Orders["all"].Variants==4)
local cash=d.Money
assert(not b:switchCategory(other,"Magic","Clothing",payload.RentalKey))
assert(not b:switchCategory(p,"Space","Clothing",payload.RentalKey))
assert(not b:switchCategory(p,"Hat","Clothing",payload.RentalKey))
assert(not b:switchCategory(p,"bogus","Clothing",payload.RentalKey))
assert(not b:switchCategory(p,"Magic","Clothing","1:old"))
assert(not b:switchCategory(p,"Magic","Laser",payload.RentalKey))
assert(s.Listings.shirt==44 and d.Money==cash)
assert(b:switchCategory(p,"Magic","Clothing",payload.RentalKey))
assert(s.Listings.staff and not s.Listings.shirt and not s.AutoPending and not s.ManualRemoved.staff)
assert(d.Inventory.shirt==4 and d.Inventory.staff==1 and d.Money==cash)
-- Switch from occupied category to one with no inventory: no debit, no
-- forced fee, valid stock quote immediately afterwards.
assert(b:switchCategory(p,"Laser","Magic",payload.RentalKey))
assert(not next(s.Listings) and d.Inventory.staff==1 and d.Money==cash)
payload=b:payload(p,s)
local mixed=payload.Wholesale.Laser.Orders["3"]
local one=payload.Wholesale.Laser.Orders["1"]
assert(mixed.Cost>cash and one.Cost<=cash and one.Units==1)
b:stockCategory(p,"Laser",mixed.Key,1) assert(d.Money==cash and not next(s.Listings))
b:stockCategory(p,"Laser",mixed.Key,3) assert(d.Money==cash and not next(s.Listings))
b:stockCategory(p,"Laser",one.Key,1) assert(d.Money==cash-one.Cost and d.Inventory.laser==1 and s.Listings.laser)
b:stockCategory(p,"Laser",one.Key,1) assert(d.Money==cash-one.Cost and d.Inventory.laser==1)
-- A large stand has a free second category. It must never remove an old
-- listing until both slots really are occupied and the seller chooses one.
s.Large=true
assert(not b:switchCategory(p,"Magic","Laser",payload.RentalKey))
assert(s.Listings.laser)
b:listCategory(p,"Magic") assert(s.Listings.staff and s.Listings.laser)
assert(b:switchCategory(p,"Clothing","Magic",payload.RentalKey))
assert(s.Listings.shirt and s.Listings.laser and not s.Listings.staff)
assert(d.Inventory.shirt==4 and d.Inventory.staff==1 and d.Inventory.laser==1)
print("PASS: actual stand categories distinguish occupied slots and eligible stock, safe validated switching, affordable single-item purchase, stale quote rejection and large-table capacity")
''')
# Test the actual UI's pure status/quote helpers, not a separate mock copy.
client=(ROOT/"src/client/WCE_Client.client.lua").read_text()
choice=client[client.index("function view.standCategoryStatus("):client.index("local function permitStatus(")]
load(r'''
local view={}
'''+lower(choice)+r'''
local data={Categories={"Clothing"},CategorySlots=1}
local empty={Listed=0,Units=0,Listable=0,EligibleOwned=0}
local ready={Ready=4,Locked=0,Missing=0,Orders={}}
local text,full,replace=view.standCategoryStatus(data,empty,ready)
assert(text=="Switch category" and full and replace)
local text,full,replace=view.standCategoryStatus(data,empty,{Ready=0,Locked=4,Missing=0,Orders={}})
assert(text=="Permit needed" and full and not replace)
assert(view.standCategoryStatus(data,empty,{Ready=0,Locked=0,Missing=1,Orders={}})=="Models unavailable")
assert(view.standCategoryStatus(data,{Listed=0,Listable=0,EligibleOwned=1,Units=0},nil)=="Switch category")
assert(view.standCategoryStatus(data,{Listed=1,Listable=0,Units=0},ready)=="0 stocked · 1 listed")
data.Categories={}
ready.Orders={["3"]={Cost=330},["1"]={Cost=100}}
assert(view.standCategoryStatus(data,empty,ready)=="Order stock")
local q,n=view.standStockQuote(ready,125) assert(n==1 and q.Cost==100)
q,n=view.standStockQuote(ready,500) assert(n==3 and q.Cost==330)
q,n=view.standStockQuote(ready,50) assert(n==1 and q.Cost==100)
assert(view.standStockQuote(nil,100)==nil)
print("PASS: actual UI category status distinguishes switch, permit, missing assets, stocked/sold out and affordable quote selection")
''')
# v1.1.39: real utility functions are present immediately (not lazily after a
# raycast), and moved folders/health are resolved without touching the map.
load(r'''
local U='''+module("Util")+r'''
local function node(name,class,children)
    local n={Name=name,Class=class,Children=children or {}}
    function n:IsA(k)return self.Class==k end
    function n:GetChildren()return self.Children end
    function n:FindFirstChild(k,recurse)
        for _,c in ipairs(self.Children)do if c.Name==k then return c end end
        if recurse then for _,c in ipairs(self.Children)do local x=c:FindFirstChild(k,true) if x then return x end end end
    end
    function n:FindFirstChildWhichIsA(k)for _,c in ipairs(self.Children)do if c:IsA(k) then return c end end end
    return n
end
local zones=node("Zones","Folder")
local h=node("Hotel","Model",{node("Doors","Folder")})
local inside=node("Interior","Folder",{h,zones})
local struct=node("Structure","Folder",{inside})
workspace=node("Workspace","Workspace",{struct})
assert(U.sceneFolder("Hotel")==h and U.sceneFolder("Zones")==zones)
local other=node("Zones","Folder")
inside.Children[#inside.Children+1]=other
assert(U.sceneFolder("Zones")==nil)
workspace.Children[#workspace.Children+1]=zones
assert(U.sceneFolder("Zones")==zones)
local hum={Health=80,MaxHealth=120,A={}}
function hum:GetAttribute(k)return self.A[k]end
function hum:SetAttribute(k,v)self.A[k]=v end
U.scaleNPCHealth(hum,.5) assert(hum.MaxHealth==60 and hum.Health==40)
U.scaleNPCHealth(hum,.5) assert(hum.MaxHealth==60 and hum.Health==40)
local fresh={Health=0,MaxHealth=100,A={},GetAttribute=hum.GetAttribute,SetAttribute=hum.SetAttribute}
U.scaleNPCHealth(fresh,.5) assert(fresh.Health==0 and fresh.MaxHealth==50)
print("PASS: real consolidated map folder discovery, direct precedence, ambiguous rejection and idempotent NPC health scaling")
''')
load(r'''
-- Test actual server charge validation and health-confirmed feedback.
math.clamp=function(x,a,b)return math.max(a,math.min(b,x))end
local now=10
local oldClock=os.clock os.clock=function()return now end
workspace={GetServerTimeNow=function()return now end}
local function signal()
    local s={}
    function s:Connect(f) self.F=f return {Disconnect=function()self.F=nil end} end
    return s
end
local h={Health=100,Died=signal()}
local char={Root={}}
function char:FindFirstChildOfClass()return h end
function char:IsDescendantOf()return true end
local player={Character=char}
local tool={Parent=char,Unequipped=signal(),Attrs={}}
function tool:SetAttribute(k,v)self.Attrs[k]=v end
local e={Model=tool,Character=char,Id="ice",Next=0}
local U={part=function(c)return c.Root end,isDown=function()return false end}
game={GetService=function()return {}end}
Vector3={new=function()end}
script={Parent=setmetatable({},{__index=function(_,k)return k end})}
require=function(k)if k=="Util" then return U end return {} end
local G='''+module("MerchGear")+r'''
local events,shots={},{}
local ctx={config={Items={ice={GearKind="Magic"}},Projectiles={ChargeSeconds=1.4,MaxChargeHold=15}},
    send=function(_,p,kind,data)assert(p==player) events[#events+1]={kind,data}end}
local r={Player=player,Tools={ice=e}}
local g=setmetatable({ctx=ctx,players={[player]=r}},G)
function g:fireLaser(p,point,fraction)shots[#shots+1]=fraction return true end
assert(not g:staffCharge(player,{},"Start"))
assert(not g:staffCharge(player,tool,"Release",{}))
assert(g:staffCharge(player,tool,"Start") and tool.Attrs.WCE_ChargeAt==10)
assert(not g:staffCharge(player,tool,"Start"))
now=10.7
assert(g:staffCharge(player,tool,"Release",{}) and math.abs(shots[1]-.5)<.00001)
assert(not r.Charge and not tool.Attrs.WCE_ChargeAt and not tool.Unequipped.F)
assert(not g:staffCharge(player,tool,"Release",{}))
now=12 e.Next=13 assert(not g:staffCharge(player,tool,"Start"))
now=14 assert(g:staffCharge(player,tool,"Start"))
now=17 assert(g:staffCharge(player,tool,"Release",{}) and shots[2]==1)
assert(g:staffCharge(player,tool,"Start")) tool.Unequipped.F()
assert(not r.Charge and not g:staffCharge(player,tool,"Release",{}))
assert(g:staffCharge(player,tool,"Start")) now=33
assert(not g:staffCharge(player,tool,"Release",{}) and #shots==2)
assert(g:staffCharge(player,tool,"Start")) h.Died.F()
assert(not r.Charge)
local victim={Health=50}
function victim:TakeDamage(d) if not self.Protected then self.Health=math.max(0,self.Health-d) end end
victim.Protected=true assert(not g:damage({},victim,10,player,char) and #events==0)
victim.Protected=false assert(g:damage({},victim,10,player,char) and #events==1 and events[1][1]=="CombatHit" and not events[1][2].Defeated)
assert(g:damage({},victim,10,player,char) and #events==1)
now=now+1 assert(g:damage({},victim,999,player,char) and #events==2 and events[2][2].Defeated)
player.Character={} assert(not g:damage({},victim,1,player,char) and #events==2)
os.clock=oldClock
print("PASS: actual server staff charge start/release, tap/half/full, duplicate/cooldown/wrong-tool rejection, expiry, death/unequip cancellation, real damage-only hit confirmations and AOE coalescing")
''')
load(r'''
math.clamp=function(x,a,b)return math.max(a,math.min(b,x))end
table.clone=function(t)local c={} for k,v in pairs(t)do c[k]=v end return c end
local v,mt
mt={__add=function(a,b)return v(a.X+b.X,a.Y+b.Y,a.Z+b.Z)end,
    __sub=function(a,b)return v(a.X-b.X,a.Y-b.Y,a.Z-b.Z)end,
    __mul=function(a,b)return v(a.X*b,a.Y*b,a.Z*b)end,
    __index=function(a,k)
        local n=math.sqrt(a.X*a.X+a.Y*a.Y+a.Z*a.Z)
        if k=="Magnitude" then return n elseif k=="Unit" then return v(a.X/n,a.Y/n,a.Z/n)end
    end}
v=function(x,y,z)return setmetatable({X=x,Y=y,Z=z},mt)end
Vector3={new=v}
CFrame={new=function(p)return {P=p}end,Angles=function()return {}end}
local fmt={__mul=function(a,b)return a end}
CFrame.new=function(p)return setmetatable({P=p},fmt)end
CFrame.lookAt=function(a,b)return CFrame.new(a)end
Enum={PartType={Block=1},Material={Ice=1},MeshType={Wedge=1}}
Instance={new=function()return {}end}
workspace={Gravity=196.2}
game={GetService=function()return {}end}
script={Parent={Util="Util",EventAudio="Audio"}} require=function()return {}end
local P='''+module("CombatProjectiles")+r'''
local base=P.spec("Ice",{MagicRange=425},8)
local c=P.chargedSpec(base,{ChargedDamage=1.8,ChargedSize=1.7},1)
assert(c.Damage==18 and math.abs(c.Size/base.Size-1.7)<1e-6 and base.Damage==10 and c.Range==425)
local wind=P.chargedSpec(P.Spells.Wind,{},1)
assert(wind.Push==117 and P.Spells.Wind.Push==90)
local part={Parent=workspace,GetChildren=function()return {}end,Destroy=function(self)self.Parent=nil end}
local rec={Kind="Ice",Part=part,Spec=c,Position=v(0,5,0),Velocity=v(0,30,0),Distance=0,Gravity=0,Expires=10}
local ceiling={Instance={IsA=function(_,k)return k=="BasePart"end,Anchored=true,CanCollide=true},Normal=v(0,-1,0),Position=v(0,6,0)}
assert(P.isCeiling(rec,ceiling,nil) and not P.isCeiling(rec,ceiling,{}))
local p=setmetatable({records={[rec]=true},count=1,cfg={IcicleDelay=.55},groves={}},P)
local impacts=0
function p:hit(r,target,pos)impacts=impacts+1 assert(r.Kind=="Icicle" and target=="attendee" and r.Spec.Damage==18)end
function p:trace(r,d)
    if r.Kind=="Ice" then return ceiling end
    if d.Y<0 then return {Position=r.Position+d,Normal=v(0,1,0)},"attendee" end
end
p:tick(.04,1) assert(p.count==1 and rec.Kind=="Icicle" and impacts==0 and rec.WaitUntil==1.55)
p:tick(.05,1.3) assert(p.count==1 and impacts==0)
p:tick(.05,1.6) assert(p.count==0 and impacts==1 and not part.Parent)
assert(c.Range==425 and base.Range==425)
print("PASS: real charged spell scaling, stronger wind, upward ceiling-only icicle transition, bounded same-record delay/fall/impact, no shared spec mutation")
''')
# Structural checks for the authored UI and the live server cash transition.
hud=ET.parse(ROOT/"src/ui/WCE_CombatHUD.rbxmx").getroot()
names={p.text for p in hud.findall(".//string[@name='Name']")}
assert {"WCE_CombatHUD","Reticle","Cross","Hit","NW","NE","SW","SE","ChargeButton","Charge","Fill"}<=names
assert paths["StarterGui/WCE_CombatHUD"]==ROOT/"src/ui/WCE_CombatHUD.rbxmx"
input_source=(ROOT/"src/client/WCE_Extinguisher.client.lua").read_text()
assert all(x in input_source for x in ('"StaffCharge",tool,"Start"','"StaffCharge",current,"Release"','"StaffCharge",current,"Cancel"','PreferredInput','button.InputBegan','UIS.InputEnded'))
cash_source=(ROOT/"src/server/Commerce.lua").read_text()
collect=cash_source[cash_source.index("function Commerce:collect(player"):cash_source.index("function Commerce:batchQuantity")]
assert collect.index("drops[id] = nil")<collect.index("data.Money += drop.Value")<collect.index('"MoneyCollected"')
assert '"MoneyCollected"' not in cash_source[:cash_source.index("function Commerce:collect(player")]
assert 'elseif kind=="MoneyCollected" then view.CashFeel:collect(data)' in (ROOT/"src/client/WCE_Client.client.lua").read_text()
print("PASS: authored crosshair/hitmarker/touch hold UI, paired charge input/cancellation, and successful-only floor collection feedback routing")
# v1.1.40: real machine rules and guarded economy (no Roblox physics emulator).
load(r'''
math.clamp=function(x,a,b)return math.max(a,math.min(b,x))end
local U={}
function U.str(v)return type(v)=="string" and #v>0 and #v<=80 end
function U.integer(v,a,b)return type(v)=="number" and v==v and v>=a and v<=b and v%1==0 end
function U.canInteract()return true end
function U.warn()end
local t=100
workspace={GetServerTimeNow=function()return t end}
local guid=0
game={GetService=function(_,k)
    return k=="HttpService" and {GenerateGUID=function()guid=guid+1 return tostring(guid)end} or {}
end}
script={Parent=setmetatable({},{__index=function(_,k)return k end})}
require=function(k)if k=="Util" then return U end return {} end
local D='''+module("MachineData")+r'''
local M='''+module("MachineMechanics")+r'''
local function vec(x,y,z)
    local v={X=x,Y=y,Z=z}
    function v:Lerp(b,f)return vec(x+(b.X-x)*f,y+(b.Y-y)*f,z+(b.Z-z)*f)end
    return v
end
Vector2={new=function(x,y)return {Magnitude=math.sqrt(x*x+y*y)}end}
assert(M.crossesChute(vec(.4,3,.1),vec(.4,-4,.1),vec(2,.2,2)))
assert(not M.crossesChute(vec(2,3,0),vec(2,-4,0),vec(2,.2,2)))
assert(not M.crossesChute(vec(0,-1,0),vec(0,1,0),vec(2,.2,2)))
assert(not M.crossesChute(vec(0,1,0),vec(0,.5,0),vec(2,.2,2)))
local x,z=M.nudge(0,0,1,0,vec(5,1,7))
assert(math.abs(x-.088)<1e-9 and z==0)
for i=1,100 do x,z=M.nudge(x,z,1,1,vec(5,1,7)) end
assert(x==.88 and z==.88)
local u={Art={Parent=true},Center=vec(0,1,0),Size=vec(.6,1,.6),Id="duck"}
assert(M.nearest({u},vec(.1,5,.1))==u)
assert(M.nearest({u},vec(.8,5,0))==nil)
u.Art.Parent=nil assert(M.nearest({u},vec(0,5,0))==nil) u.Art.Parent=true

local c={MaxItemCount=100,MaxMoney=10000,Items={duck={Name="Duck",Template="Duck",ShopPrice=20},
    forbidden={Template="Reward",ShopPrice=20,EarlyReward=true},replica={Template="UGC",ShopPrice=10,AvatarReplica=true}},
    Machines={MaxPrice=500,MaxStock=60,MaxOwned=4,MaxListings=8,ClawCooldown=2,
    Types={Vending={Brand="a",Capacity=24,Listings=5},Claw={Brand="a",Capacity=16,Listings=4}},
    Products={},Brands={a="Test"},Palettes={cherry={}},Logos={none={}},BrandMaxBytes=32}}
local rec=D.make(c,"Claw")
assert(D.product(c,rec,"duck").Suggested==20 and D.product(c,rec,"duck").Wholesale==nil)
assert(not D.product(c,rec,"forbidden") and not D.product(c,rec,"replica"))
assert(D.room(c,rec,"duck",16) and not D.room(c,rec,"duck",17))
local buyer,seller={Character={}},{Character={}}
local dB={Money=100,Inventory={}}
local dS={Money=100,Inventory={duck=4},Machines={a=rec}}
local profiles={data={[buyer]=dB,[seller]=dS}}
function profiles:get(p)return self.data[p]end
function profiles:peerAllowed(scope)return scope=="Machine" end
local function copy(x)
    if type(x)~="table" then return x end
    local y={} for k,v in pairs(x)do y[k]=copy(v)end return y
end
function profiles:clean(x)return copy(x)end
function profiles:transaction(a,b,aa,bb,scope)
    assert(scope=="Machine")
    self.data[a]=aa self.data[b]=bb
    return true
end
local notices,receipts=0,0
local Native={Items={},stockedCode=function(m,id)
    for code,key in pairs(m.Native.Slots)do if key==id then return code end end
end,approach=function(m)return m.Goal end,reset=function()end,selectNPC=function()end}
local queue={}
task={spawn=function(fn)queue[#queue+1]=fn end,wait=function()end}
require=function(k)
    if k=="Util" then return U elseif k=="MachineData" then return D elseif k=="MachineMechanics" then return M
    elseif k=="AchievementData" then return {add=function()end}
    elseif k=="TransactionFeel" then return {receipt=function()receipts=receipts+1 end}
    elseif k=="NativeVending" then return Native end return {}
end
local Machines='''+module("Machines")+r'''
local ctx={config=c,profiles=profiles,permits={canSell=function(_,_,id)return id=="duck" end},
    state=function()end,notice=function()notices=notices+1 end}
local obj=setmetatable({ctx=ctx,cfg=c.Machines,attempts={},sessions={},clawAt={}},Machines)
function obj:productReady(_,id)return id=="duck"end
function obj:visual()end
function obj:saleVisual()end
function obj:clawStatus()end
function obj:show()end
local site={Generation=1,Part={Parent=true}}
local mach={Site=site,Owner=seller,Id="a",Rig={Bay={Size=vec(5,1,5)}}}
site.Current=mach
assert(obj:stock(seller,mach,"duck",4,"Inventory"))
assert(dS.Inventory.duck==nil and rec.Listings.duck.Stock==4)
assert(not obj:stock(seller,mach,"duck",1,"Inventory"))
assert(not obj:stock(buyer,mach,"duck",1,"Withdraw"))
assert(obj:stock(seller,mach,"duck",1,"Withdraw") and dS.Inventory.duck==1 and rec.Listings.duck.Stock==3)
local a={Player=buyer,Machine=mach,Id="a1",Phase="Aim",X=0,Z=0,LastMove=0,Character=buyer.Character}
obj.attempts[buyer]=a mach.Attempt=a
obj:moveClaw(buyer,mach,{Attempt="bad",X=1,Z=0}) assert(a.X==0)
obj:moveClaw(buyer,mach,{Attempt="a1",X=1,Z=1}) assert(a.X==0)
obj:moveClaw(buyer,mach,{Attempt="a1",X=1,Z=0}) assert(a.X>0)
local old=a.X obj:moveClaw(buyer,mach,{Attempt="a1",X=1,Z=0}) assert(a.X==old)
assert(obj:dropClaw(buyer,mach,{Attempt="a1"}) and a.Phase=="Grab")
assert(not obj:dropClaw(buyer,mach,{Attempt="a1"}))
obj:cancel(buyer) assert(not mach.Attempt and not obj.attempts[buyer] and dB.Money==100 and rec.Listings.duck.Stock==3)
-- Price and stock are checked from the actual saved record, not an advertised client value.
assert(not obj:pay(buyer,mach,"duck",1))
assert(obj:pay(buyer,mach,"duck",20))
assert(profiles:get(buyer).Money==80 and profiles:get(buyer).Inventory.duck==1)
assert(profiles:get(seller).Money==120 and profiles:get(seller).Machines.a.Listings.duck.Stock==2)
assert(profiles:get(seller).Machines.a.Revenue==20 and receipts==1)
-- Public vending cash goes to the convention, and one unit is delivered per request.
local publicRecord=D.make(c,"Vending") publicRecord.Listings.duck={Stock=1,Price=10}
local s2={} local pub={Site=s2,Record=publicRecord} s2.Current=pub
assert(obj:pay(buyer,pub,"duck",10))
assert(not obj:pay(buyer,pub,"duck",10))
assert(profiles:get(buyer).Money==70 and profiles:get(buyer).Inventory.duck==2 and publicRecord.Listings.duck.Stock==0)
print("PASS: actual claw spatial targeting, swept chute entry, bounded nudges, stock conservation, cancel/duplicate drop/price guards and durable owned/public machine checkout")
-- Paid native checkout debits once, leaves a recoverable pending unit,
-- and only grants on physical collection (or saved recovery).
local saved=profiles:get(buyer)
publicRecord.Listings.duck.Stock=2
assert(obj:pay(buyer,pub,"duck",10,"native-one"))
assert(saved.Money==60 and saved.Inventory.duck==2 and saved.PendingVending.Item=="duck")
assert(publicRecord.Listings.duck.Stock==1)
assert(not obj:pay(buyer,pub,"duck",10,"native-repeat") and saved.Money==60)
assert(D.claim(c,saved,"wrong")==nil)
assert(D.cleanPending(saved.PendingVending).Token=="native-one")
assert(D.claim(c,saved,"native-one")=="duck" and saved.Inventory.duck==3 and not saved.PendingVending)
assert(D.claim(c,saved,"native-one")==nil)
assert(obj:pay(buyer,mach,"duck",20,"native-owned"))
saved=profiles:get(buyer)
assert(saved.PendingVending.Token=="native-owned" and saved.Inventory.duck==3 and saved.Money==40)
assert(profiles:get(seller).Money==140 and profiles:get(seller).Machines.a.Listings.duck.Stock==1)
saved.Inventory.duck=100
assert(D.claim(c,saved,"native-owned")==nil and saved.PendingVending)
saved.Inventory.duck=99
assert(D.claim(c,saved,"native-owned")=="duck" and saved.Inventory.duck==100)
assert(D.cleanPending({Token="",Item="duck"})==nil)
print("PASS: native physical delivery debit and owned revenue, pending recovery, duplicate/foreign-token protection and full inventory preservation")
-- v1.1.43 owner checkout: no peer transaction, no cash/revenue/badge
-- farming, one physical reservation, no bypass of inventory/stock limits.
local owner=profiles:get(seller)
local vending=D.make(c,"Vending")
vending.Listings.duck={Stock=2,Price=20}
owner.Machines.v=vending owner.Money=0
local vm={Owner=seller,Id="v",Site={},Native={Slots={["1A"]="duck"}}}
vm.Site.Current=vm
local previousReceipts=receipts
assert(not obj:pay(seller,vm,"duck",20))
assert(not obj:pay(seller,vm,"duck",19,"wrong-price"))
assert(obj:pay(seller,vm,"duck",20,"own-one"))
assert(owner.Money==0 and vending.Sold==0 and vending.Revenue==0 and receipts==previousReceipts)
assert(vending.Listings.duck.Stock==1 and owner.PendingVending.Item=="duck")
assert(not obj:pay(seller,vm,"duck",20,"duplicate"))
assert(D.claim(c,owner,"own-one")=="duck")
assert(D.claim(c,owner,"own-one")==nil)
owner.Inventory.duck=100
assert(not obj:pay(seller,vm,"duck",20,"full") and vending.Listings.duck.Stock==1)
print("PASS: own physical checkout at zero cash; stock conserved, no peer payment or fake revenue, price/duplicate/full-inventory guards")

-- Bulk restock fills a real nine-lane machine, uses wholesale or declared
-- custom inventory supply, retains selling prices and revalidates quotes.
c.Machines.Types.Vending.Listings=9
local snackIds={}
for i=1,9 do
    local id="snack"..i
    snackIds[i]=id
    c.Items[id]={Name=id,Template=id,ShopPrice=8}
    c.Machines.Products[id]={Vending=true,Wholesale=4,Suggested=8,Demand=11}
end
Native.Items=snackIds
local empty=D.make(c,"Vending")
local fresh={Money=100,Inventory={},Machines={v=empty}}
profiles.data[seller]=fresh
vm.Native.Slots={}
function obj:productReady(_,id)return c.Items[id]~=nil and id~="forbidden"end
ctx.permits.canSell=function()return true end
local plan=obj:restockPlan(vm,empty,fresh)
assert(plan.Quantity==24 and plan.Cost==96 and #plan.Lines==9 and plan.FromInventory==0)
for i,line in ipairs(plan.Lines)do assert(line.Quantity==(i<=6 and 3 or 2))end
assert(not obj:restockAll(buyer,vm,plan.Signature))
assert(not obj:restockAll(seller,vm,"stale"))
fresh.Money=95
assert(not obj:restockAll(seller,vm,plan.Signature) and D.stock(empty)==0 and fresh.Money==95)
fresh.Money=100
assert(obj:restockAll(seller,vm,plan.Signature))
assert(D.stock(empty)==24 and fresh.Money==4 and D.count(empty.Listings)==9)
assert(not obj:restockAll(seller,vm,plan.Signature))
local custom=D.make(c,"Vending")
custom.Listings.duck={Stock=0,Price=27}
custom.Listings.snack1={Stock=3,Price=10}
fresh.Machines.v=custom fresh.Inventory.duck=2 fresh.Money=100
vm.Native.Slots={["1A"]="duck",["1B"]="snack1"}
local q=obj:restockPlan(vm,custom,fresh)
assert(q.Quantity==21 and q.Cost==76 and q.FromInventory==2)
-- Inventory/stock changes between showing the menu and clicking never
-- silently replace a quote or consume more than the owner approved.
fresh.Inventory.duck=1
assert(not obj:restockAll(seller,vm,q.Signature))
assert(D.stock(custom)==3 and fresh.Money==100)
fresh.Inventory.duck=2
assert(obj:restockAll(seller,vm,q.Signature))
assert(D.stock(custom)==24 and D.count(custom.Listings)==2 and fresh.Money==24 and not fresh.Inventory.duck)
assert(custom.Listings.duck.Price==27 and custom.Listings.snack1.Price==10)
print("PASS: nine-variety $96 fill, balanced capacity, exact quote, no partial debit, custom prices and inventory-only units preserved")

-- Native walking customer: only settle after physical mechanism reports
-- arrival; never simulate invisible sales or grant revenue on cancellation.
local vrec=D.make(c,"Vending")
vrec.Listings.snack1={Stock=3,Price=8}
fresh.Machines.v=vrec fresh.Money=100
vm.Native.Slots={["1A"]="snack1"}
vm.NextNPC=0 vm.Art={Parent=true}
vm.Site.Part={Parent=true,IsDescendantOf=function()return true end}
local vpos={X=0,Y=0,Z=0}
setmetatable(vpos,{__sub=function()return {Magnitude=0}end})
Vector3={new=function()return vpos end}
vm.Goal=vpos vm.Site.Part.Position=vpos
U.isClear=function()return true end U.isDown=function()return false end
c.Machines.NPCMinSeconds=40 c.Machines.NPCMaxSeconds=75 c.Machines.NPCShopRadius=75
obj.rng={NextInteger=function()return 1 end,NextNumber=function(_,a)return a end}
obj.sites={vm.Site}
local npc={Root={Position=vpos},Model={},Budget=50}
ctx.npcs={nav={allows=function()return true end},alive=function(_,r)return not r.Dead end,
    machineAfford=function(_,r,_,price)return r.Budget>=price end,
    purchase=function(_,r,id,price)r.Budget=r.Budget-price r.Received=id return true end,
    releaseShop=function(_,r)r.Machine=nil end}
assert(not obj:npcBuy(vm,nil))
assert(obj:findFor(npc)==vm and vm.NPCVisitor==npc)
npc.Machine=vm
assert(obj:findFor({Root={Position=vpos}})==nil)
local sold,status=obj:npcBuy(vm,npc)
assert(sold and status=="Dispensing" and vm.Vend.NPC==npc)
assert(not obj:settleNPCVend(vm.Vend) and fresh.Money==100 and vrec.Listings.snack1.Stock==3)
assert(not obj:npcBuy(vm,npc))
local attempt=vm.Vend
Native.vend=function(_,_,a,alive,landed)
    assert(alive()) landed({}) return true
end
table.remove(queue,1)()
assert(not vm.Vend and not vm.NPCVisitor and npc.Machine==nil)
assert(fresh.Money==108 and vrec.Listings.snack1.Stock==2 and npc.Budget==42 and npc.Received=="snack1")
assert(vrec.Sold==1 and vrec.Revenue==8 and vm.NextNPC==140)
assert(not obj:settleNPCVend(attempt) and fresh.Money==108)
-- A jam or an interrupted visitor has no financial consequences.
t=141 npc.Machine=obj:findFor(npc) assert(npc.Machine==vm)
assert(obj:npcBuy(vm,npc))
Native.vend=function()return false end
table.remove(queue,1)()
assert(not vm.Vend and fresh.Money==108 and vrec.Listings.snack1.Stock==2 and npc.Budget==42)
t=152 npc.Machine=obj:findFor(npc) assert(npc.Machine==vm)
assert(obj:npcBuy(vm,npc))
obj:releaseNPC(vm,npc)
table.remove(queue,1)()
assert(not vm.Vend and not vm.NPCVisitor and fresh.Money==108 and vrec.Sold==1)
print("PASS: exclusively reserved walking NPC; one physical delivery settlement, real NPC inventory, no simulated native sales, jam/cancel no revenue")


''')
machine_src=(ROOT/"src/server/Machines.lua").read_text()
mechanics_src=(ROOT/"src/server/MachineMechanics.lua").read_text()
machine_ui=(ROOT/"src/client/WCE_Client.client.lua").read_text()
assert 'a.Phase="Checkout"' in machine_src and 'self:pay(p,m,u.Id,a.Price)' in machine_src
assert mechanics_src.index("M.crossesChute(prev,p,chute.Size)") < mechanics_src.index("if alive() then finish(u) end")
assert 'root.Anchored=false' in mechanics_src and 'root.SetNetworkOwner,root,nil' in mechanics_src
assert 'if req.Action=="MoveClaw" then' in machine_src and 's.Used=true' in machine_src
assert '"DropClaw"' in machine_ui and '"WCE_ClawBack"' in machine_ui and 'view.ClawHold' in machine_ui
assert all(k in (ROOT/"src/server/WorldSetup.lua").read_text() for k in ('W.adoptMachine','W.machineSpot','W.machineClawDemo'))
print("PASS: real delivery path, bounded physical assembly, Edit-mode authoring hooks, touch/keyboard/controller controls and server session guards")
# v1.1.41: actual placement validation functions with a deterministic floor,
# continuous wall, doorway and obstruction fixture (not Studio geometry).
load(r'''
local vm={}
local function v(x,y,z)return setmetatable({X=x,Y=y,Z=z},vm)end
vm.__add=function(a,b)return v(a.X+b.X,a.Y+b.Y,a.Z+b.Z)end
vm.__sub=function(a,b)return v(a.X-b.X,a.Y-b.Y,a.Z-b.Z)end
vm.__unm=function(a)return v(-a.X,-a.Y,-a.Z)end
vm.__mul=function(a,b) if type(a)=="number" then a,b=b,a end return v(a.X*b,a.Y*b,a.Z*b)end
vm.__div=function(a,b)return a*(1/b)end
vm.__index=function(a,k)
    if k=="Magnitude" then return math.sqrt(a.X*a.X+a.Y*a.Y+a.Z*a.Z) end
    if k=="Unit" then return a/a.Magnitude end
    if k=="Dot" then return function(a,b)return a.X*b.X+a.Y*b.Y+a.Z*b.Z end end
end
Vector3={new=v}
local fm={}
local function frame(p,r,f)return setmetatable({Position=p,RightVector=r or v(1,0,0),UpVector=v(0,1,0),LookVector=f or v(0,0,-1)},fm)end
fm.__index={
    VectorToWorldSpace=function(a,b)return a.RightVector*b.X+a.UpVector*b.Y-a.LookVector*b.Z end,
    PointToWorldSpace=function(a,b)return a.Position+a:VectorToWorldSpace(b)end,
    PointToObjectSpace=function(a,b)local q=b-a.Position return v(q:Dot(a.RightVector),q.Y,-q:Dot(a.LookVector))end
}
fm.__mul=function(a,b)return frame(a:PointToWorldSpace(b.Position),a:VectorToWorldSpace(b.RightVector),a:VectorToWorldSpace(b.LookVector))end
CFrame={new=function(x,y,z)return frame(type(x)=="table" and x or v(x or 0,y or 0,z or 0))end,
    lookAt=function(p,t)local f=(t-p).Unit return frame(p,v(-f.Z,0,f.X),f)end}
RaycastParams={new=function()return {} end}
OverlapParams={new=function()return {} end}
Enum={RaycastFilterType={Exclude=1}}
local wall={Name="Wall",Anchored=true}
local door={Name="Sliding Door",Anchored=true}
local floor={Name="Lobby Floor",Anchored=true}
local edge={Name="Wall2",Anchored=true}
local missing=false
local doorAt=nil
local split=false
local noFloor=false
local obstruct=false
local queries=0
workspace={}
function workspace:Raycast(origin,direction,params)
    queries=queries+1
    if direction.Y<0 then
        if noFloor then return nil end
        return {Position=v(origin.X,0,origin.Z),Normal=v(0,1,0),Instance=floor}
    end
    if direction.Z>0 and origin.Z<=10 and origin.Z+direction.Z>=10 then
        if missing and math.abs(origin.X)<1 then return nil end
        return {Position=v(origin.X,origin.Y,10),Normal=v(0,0,-1),
            Instance=doorAt and math.abs(origin.X-doorAt)<1.1 and door or split and origin.X>0 and edge or wall}
    end
end
function workspace:GetPartBoundsInBox(cf,size,params)
    if obstruct and cf.Position.Z<4.5 then return {door} end
    return {}
end
local P='''+module("ArcadePlacement")+r'''
local room={CFrame=CFrame.new(0,4,0),Size=v(20,8,20),FloorY=0}
local at=CFrame.new(0,0,8.12)
local size=v(3,7,3)
assert(P.doorName("Hotel Entrance") and P.doorName("ElevatorFloor") and P.doorName("L-Staircase") and P.doorName("Exit"))
assert(not P.doorName("Outdoor bench") and not P.doorName("Lobby Wall"))
assert(P.validate(room,at,size))
missing=true assert(not P.validate(room,at,size)) missing=false
doorAt=0 assert(not P.validate(room,at,size)) doorAt=nil
split=true assert(not P.validate(room,at,size)) split=false
obstruct=true assert(not P.validate(room,at,size)) obstruct=false
noFloor=true assert(not P.validate(room,at,size)) noFloor=false
assert(not P.validate(room,CFrame.new(8.8,0,8.12),size))
assert(not P.validate(room,at,size,{P.reserve(at,size)}))
assert(P.validate(room,CFrame.new(5,0,8.12),size,{P.reserve(at,size)}))
local found=P.find(room,size,nil,nil,v(0,0,8))
assert(found and P.validate(room,found,size))
doorAt=0
found=P.find(room,size,nil,nil,v(0,0,8))
assert(found and math.abs(found.Position.X)>3 and P.validate(room,found,size))
doorAt=nil
assert(queries<2000)
-- OBB projection must account for rotations rather than ignore cabinet depth.
local rot=CFrame.lookAt(v(0,0,0),v(1,0,0))
assert(P.boxesOverlap(CFrame.new(),rot,v(2,3,8),CFrame.new(3,0,0),v(1,1,1)))
assert(not P.boxesOverlap(CFrame.new(),rot,v(2,3,8),CFrame.new(0,0,3),v(1,1,1)))
print("PASS: measured lobby cabinet clearance, continuous wall checks, doors and gaps, blocked aisles, missing floors, rotated and reserved footprints; wall-side search")
''')
arcade=(ROOT/"src/server/LobbyArcadeSetup.lua").read_text()
assert "HQ1's claw machines" in arcade
assert 'prepare(probe,kind,at,size)' in arcade and arcade.index('prepare(probe,kind,at,size)')<arcade.index('prepare(art,kind,plan.At,plan.Size)')
assert 'KeepParent=true' in arcade and '"ArcadeOriginals"' in arcade and 'P.find(room' in arcade
assert 'GetObjects' not in arcade and 'LoadAsset' not in arcade and 'S.demo' not in arcade
assert 'Tags:GetTagged("WCE_PublicMachine")' in machine_src
deploy=machine_src[machine_src.index('function Machines:deploy'):machine_src.index('function Machines:pack')]
assert deploy.index('Placement.validate')<deploy.index('d.Money-=expected')
assert 'art:Destroy()' in deploy and 'No money spent.' in deploy
assert 'function W.hotelArcade()' in (ROOT/"src/server/WorldSetup.lua").read_text()
assert 'LobbyArcadeSetup' not in (ROOT/"src/server/Main.server.lua").read_text()
print("PASS: exact path, detached preflight, original template backup, preserved hierarchy, tag discovery, and validated pre-debit installation; no startup relocation")

# Folder-only organization: preserve the model instance and disabled scripts;
# do not relocate art that still has active legacy logic or external joints.
load(r'''
local function object(name,class,parent)
    local o={Name=name,ClassName=class,Parent=parent,children={},attrs={}}
    if parent then table.insert(parent.children,o) end
    function o:IsA(c) return self.ClassName==c or c=="BaseScript" and self.ClassName=="Script" end
    function o:FindFirstChild(n) for _,x in ipairs(self.children) do if x.Parent==self and x.Name==n then return x end end end
    function o:GetChildren() return self.children end
    function o:GetDescendants()
        local t={}
        local function walk(a)
            for _,x in ipairs(a.children) do if x.Parent==a then table.insert(t,x) walk(x) end end
        end
        walk(self)
        return t
    end
    function o:IsDescendantOf(a)
        local p=self.Parent
        while p do if p==a then return true end p=p.Parent end
        return false
    end
    function o:GetAttribute(n) return self.attrs[n] end
    function o:GetFullName() return self.Name end
    function o:GetConnectedParts() return self.connections or {} end
    return o
end
workspace=object("Workspace","Workspace")
local map=object("WCEMap","Folder",workspace)
local canonical=object("Machines","Folder",map)
local outside=object("HQ1's claw machines","Folder",workspace)
local function cabinet(name,parent)
    local m=object(name,"Model",parent)
    m.attrs.Preset="Prizes"
    object("Interaction","BasePart",m)
    return m
end
local first=cabinet("Claw",outside)
local second=cabinet("Claw",outside)
local legacy=cabinet("Legacy",outside)
local active=object("Script","Script",legacy) active.Enabled=true
local attached=cabinet("Attached",outside)
attached:FindFirstChild("Interaction").connections={object("Wall","BasePart",workspace)}
local existing=cabinet("Already there",canonical)
local unknown=object("Unregistered", "Model",outside)
local tagged={first,first,second,legacy,attached,existing,unknown}
local svc={
    RunService={IsStudio=function()return true end,IsRunning=function()return false end},
    ServerStorage={},
    CollectionService={GetTagged=function()return tagged end,AddTag=function()end},
    ChangeHistoryService={SetWaypoint=function()end}
}
game={GetService=function(_,k)return svc[k]end}
script={Parent=setmetatable({},{__index=function(_,k)return k end})}
require=function(k) if k=="Util" then return {sceneFolder=function() return outside end} end return {} end
warn=function()end
local A=''' + module("LobbyArcadeSetup") + r'''
assert(A.organize()==2)
assert(first.Parent==canonical and second.Parent==canonical)
assert(legacy.Parent==outside and active.Enabled)
assert(attached.Parent==outside and unknown.Parent==outside)
assert(existing.Parent==canonical and A.organize()==0)
print("PASS: cabinet folder organization is idempotent; duplicate names preserved; connected/unreviewed mechanisms and unregistered art left alone")
''')

# Native export was binary-inspected: only the Disabled property of the
# original 19 Script/LocalScript instances changed. Pin the audited artifact.
import hashlib
assert hashlib.sha256((ROOT/"assets/OriginalVendingMachine.rbxm").read_bytes()).hexdigest()=="53a52fba31415dbfc93e0549a39790262c05bf922e05fa1b984f7e42e7c4e55d"
load(r"""
game={GetService=function() return {} end}
script={Parent=setmetatable({}, {__index=function(_,key)return key end})}
require=function()return {}end
"""+"local N="+module("NativeVending")+r"""
local slots=N.assign({}, {a={},b={},c={}}, {"c","a","b"})
assert(slots["1A"]=="c" and slots["1B"]=="a" and slots["1C"]=="b")
slots=N.assign(slots,{a={Stock=0},b={},d={}})
assert(slots["1A"]=="d" and slots["1B"]=="a" and slots["1C"]=="b")
assert(N.code("1","")=="1" and N.code("A","1")=="1A")
assert(N.code("B","1A")==nil and N.code("A","")==nil and N.code("2","1A")=="2")
local all={} for i=1,12 do all[tostring(i)]={} end
local assigned=N.assign({},all)
local count=0 for k,v in pairs(assigned) do count=count+1 end
assert(count==9)
print("PASS: nine actual keypad lanes, stable codes through sellout/restocking, bounded slot allocation and row-letter input")
""")
native=(ROOT/"src/server/NativeVending.lua").read_text()
setup=(ROOT/"src/server/NativeVendingSetup.lua").read_text()
assert 'lane.Rest*CFrame.Angles(0,0,alpha*2*math.pi)' in native
assert 'lane.Shelf.CFrame.LookVector*(travel*alpha)' in native
assert 'root.Anchored=false' in native and 'root.SetNetworkOwner,root,nil' in native
assert 'n.Bottom.AssemblyLinearVelocity=n.Bottom.CFrame.LookVector*10' in native
assert 'stock:ClearAllChildren()' in setup and 'stock["Chips"..j].CFrame' in setup
assert 'm.Native then' in machine_src and 'Use the physical keypad to buy.' in machine_src
assert 'MachineData.cleanPending(value.PendingVending)' in (ROOT/"src/server/Profiles.lua").read_text()
assert 'WorldSetup.nativeVending' in machine_src
print("PASS: audited source checksum, original spring/conveyor path, empty native template, buyer GUI blocked, pending profile migration")
assert 'player==m.Owner' not in native
assert 'or m.Owner==p or n.Slots' not in machine_src
assert 'm.Owner and not m.Native and self.cfg.NPCMode=="Simulated"' in machine_src
assert 'session.RestockQuote=plan.Signature' in machine_src and 'self:restockAll(p,m,s.RestockQuote)' in machine_src
assert 'button(content,title,function() send("RestockAll") end' in machine_ui
npc_src=(ROOT/"src/server/NPCs.lua").read_text()
assert 'm.Vend.NPC==r' in npc_src and 'ctx.machines:releaseNPC(r.Machine,r)' in npc_src
print("PASS: physical keypad owner exclusion removed, native NPC visit cleanup, one-click restock action and server quote/session wiring")
lib.lua_close(st)
