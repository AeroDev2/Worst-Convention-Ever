-- Standard body topology and fall thresholds | v0.10.0
local R={}
local pairsByName={}
local function link(a,b,angle,twist,root)
    local key=a<b and a..":"..b or b..":"..a
    pairsByName[key]={Angle=angle,Twist=twist,Root=root==true}
end
link("HumanoidRootPart","Torso",0,0,true)
link("HumanoidRootPart","LowerTorso",0,0,true)
link("Torso","Head",35,35)
link("UpperTorso","Head",35,35)
link("LowerTorso","UpperTorso",40,30)
link("Torso","Left Arm",85,55)
link("Torso","Right Arm",85,55)
link("Torso","Left Leg",60,35)
link("Torso","Right Leg",60,35)
for _,side in ipairs({"Left","Right"}) do
    link("UpperTorso",side.."UpperArm",85,55)
    link(side.."UpperArm",side.."LowerArm",65,20)
    link(side.."LowerArm",side.."Hand",35,25)
    link("LowerTorso",side.."UpperLeg",60,35)
    link(side.."UpperLeg",side.."LowerLeg",70,15)
    link(side.."LowerLeg",side.."Foot",30,20)
end
R.BodyNames={}
for key in pairs(pairsByName) do
    local a,b=key:match("^(.-):(.*)$")
    R.BodyNames[a]=true R.BodyNames[b]=true
end
function R.key(a,b) return a<b and a..":"..b or b..":"..a end
function R.pair(a,b)
    if type(a)~="string" or type(b)~="string" then return nil end
    return pairsByName[R.key(a,b)]
end
function R.reset(s)
    s.Peak=nil s.Start=nil s.LastY=nil s.LastDown=0 s.FastestDown=0 s.LastAt=nil
end
-- Latch the fastest downward speed throughout the fall. Physics may already
-- have zeroed the velocity in the landing frame, before FloorMaterial replicates.
function R.qualified(s,c,t,y,vy)
    return s.Peak~=nil and s.Start~=nil and t-s.Start>=c.MinAirSeconds
        and s.Peak-y>=c.FallDistance and math.min(s.FastestDown or 0,vy or 0)<=-c.FallSpeed
end
function R.sample(s,c,t,y,vy,grounded,excluded)
    if excluded then R.reset(s) return false end
    if s.LastAt then
        local dt=t-s.LastAt
        -- StateChanged and Heartbeat may both report the SAME simulation frame.
        -- Don't erase a real fall merely because their clock samples coincide.
        if dt<0 or dt>1 or math.abs(y-s.LastY)>math.max(12,math.abs(vy)*math.max(dt,0)+8,math.abs(s.LastDown)*math.max(dt,0)+8) then R.reset(s) end
    end
    local hit=false
    if grounded then
        hit=R.qualified(s,c,t,y,vy)
        s.Peak=nil s.Start=nil s.LastDown=0 s.FastestDown=0
    else
        if not s.Start then
            s.Start=t
            s.Peak=math.max(y,s.LastY or y)
        end
        s.Peak=math.max(s.Peak,y)
        s.LastDown=vy
        s.FastestDown=math.min(s.FastestDown or 0,vy)
        -- Qualifying in midair is NOT a knockdown. Wait for actual contact.
    end
    s.LastAt=t s.LastY=y
    if hit then R.reset(s) end
    return hit
end
return R
