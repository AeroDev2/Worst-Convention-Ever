-- v1.1.13 | Camera-driven pose math; no animation asset dependency.
local R={}
local rad=math.rad
function R.limits(cfg)
    return rad(math.clamp(cfg.HeadYaw or 70,1,80)),rad(math.clamp(cfg.BodyStart or 60,1,70)),
        rad(math.clamp(cfg.PitchLimit or 85,1,89)),rad(math.clamp(cfg.HipTilt or 15,0,15))
end
function R.pose(cfg,yaw,pitch)
    local limit,_,vertical,hip=R.limits(cfg)
    pitch=math.clamp(pitch,-vertical,vertical)
    local tilt=math.clamp(pitch*.18,-hip,hip)
    return math.clamp(yaw,-limit,limit),pitch-tilt,tilt
end
function R.turn(cfg,yaw,dt,attacking)
    if attacking then return yaw end
    local limit,start=R.limits(cfg)
    start=math.min(start,limit)
    if math.abs(yaw)<=start then return 0 end
    local target=yaw-(yaw<0 and -1 or 1)*math.max(0,start-rad(8))
    return target*(1-math.exp(-9*math.clamp(dt,0,.1)))
end
function R.travelTurn(cfg,yaw,moveYaw,magnitude,dt,holding)
    if magnitude>.1 then
        local relative=math.atan2(math.sin(moveYaw-yaw),math.cos(moveYaw-yaw))
        if math.abs(relative)<=rad(30) then
            -- Native forward intent: align the body toward travel while
            -- retaining the actual velocity. Back/strafe do not enter here.
            return moveYaw
        end
    end
    local limits=cfg
    if holding then
        limits={HeadYaw=cfg.HeadYaw,BodyStart=math.min(cfg.BodyStart or 60,28)}
    end
    return R.turn(limits,yaw,dt,false)
end
function R.valid(cfg,yaw,pitch,tilt)
    local limit,_,vertical,hip=R.limits(cfg)
    local function within(v,m) return type(v)=="number" and v==v and math.abs(v)<=m+.001 end
    return within(yaw,limit) and within(pitch,vertical) and within(tilt,hip) and within(pitch+tilt,vertical)
end
return R
