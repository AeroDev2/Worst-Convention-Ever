-- Server-only single-account owner authorization. Group ranks, staff game
-- passes, friends, join data, chat names and Studio mode grant no privileges.
local O={}
function O.allowed(player)
    return player~=nil and game.CreatorType==Enum.CreatorType.User
        and game.CreatorId>0 and player.UserId==game.CreatorId
end
return O
