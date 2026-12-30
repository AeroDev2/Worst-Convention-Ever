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
lib.lua_close(st)
