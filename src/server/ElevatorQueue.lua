-- Small deterministic single-car request queue | v0.10.0
local Q={}
function Q.new() return {Order={},Set={}} end
function Q.add(q,id,active,max)
    if type(id)~="string" or #id==0 or id==active or q.Set[id] or #q.Order>=max then return false end
    q.Set[id]=true table.insert(q.Order,id) return true
end
function Q.pop(q)
    if #q.Order==0 then return nil end
    local id=table.remove(q.Order,1) q.Set[id]=nil return id
end
function Q.remove(q,id)
    if not q.Set[id] then return false end
    for i,v in ipairs(q.Order) do if v==id then table.remove(q.Order,i) break end end
    q.Set[id]=nil return true
end
function Q.clear(q) q.Order={} q.Set={} end
function Q.aligned(delta,speed,cfg) return math.abs(delta)<=cfg.LevelTolerance and math.abs(speed)<=cfg.StopSpeed end
function Q.doorAlpha(alpha,opening,dt,seconds)
    return math.clamp(alpha+(opening and 1 or -1)*dt/seconds,0,1)
end
function Q.timeout(distance,speed,cfg)
    return math.abs(distance)/speed*2+cfg.TravelGrace
end
return Q
