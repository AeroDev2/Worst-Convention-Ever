-- Globally unique, bounded launch registration | v0.10.0
local U=require(script.Parent.Util)
local R={}
R.__index=R
function R.validConfig(c)
    return type(c)=="table" and U.str(c.StoreName) and U.str(c.Key)
        and U.integer(c.FirstLimit,1,4999) and U.integer(c.TotalLimit,c.FirstLimit+1,5000)
end
function R.index(value,c)
    if type(value)~="table" or value.Version~=1 or value.FirstLimit~=c.FirstLimit or value.TotalLimit~=c.TotalLimit
        or type(value.Users)~="table" or #value.Users>c.TotalLimit then return nil end
    local map={}
    local n=0
    for i,id in pairs(value.Users) do
        local number=type(id)=="string" and tonumber(id)
        if not U.integer(i,1,#value.Users) or not U.integer(number,1,9007199254740991)
            or tostring(number)~=id or map[id] then return nil end
        n+=1 map[id]=i
    end
    if n~=#value.Users then return nil end
    return map,n
end
function R.reserve(old,c,userId)
    if not R.validConfig(c) or not U.integer(userId,1,9007199254740991) then return nil end
    if old==nil then old={Version=1,FirstLimit=c.FirstLimit,TotalLimit=c.TotalLimit,Users={}} end
    local map,n=R.index(old,c)
    if not map then return nil end -- never replace a malformed or mismatched existing ledger
    local key=tostring(userId)
    if not map[key] and n<c.TotalLimit then table.insert(old.Users,key) end
    return old
end
function R.new(c,store)
    assert(R.validConfig(c),"Invalid launch roster configuration")
    return setmetatable({cfg=c,store=store,closed=nil},R)
end
function R:register(userId)
    if not U.integer(userId,1,9007199254740991) then return nil,"Invalid user ID" end
    local key=tostring(userId)
    if self.closed then return self.closed[key] or 0 end
    local ok,result=pcall(function()
        return self.store:UpdateAsync(self.cfg.Key,function(old)
            return R.reserve(old,self.cfg,userId)
        end)
    end)
    if not ok then return nil,"Roster request failed; retry safely" end
    -- Use only the returned committed value. A callback can run more than once.
    local map,n=R.index(result,self.cfg)
    if not map then return nil,"Roster unavailable or incompatible; never reset it automatically" end
    if n==self.cfg.TotalLimit then self.closed=map end
    if map[key] then return map[key] end
    if self.closed then return 0 end
    return nil,"Registration not confirmed"
end
return R
