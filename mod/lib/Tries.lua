-- What failed is left alone until the player is on another map; after three failures it stays off. One error in a driver
-- or a full memory then costs a feature for a while, and a machine that cannot do it is not asked again in every frame.
local M={MOST=3}
local count,off,here={},{},nil
function M.may(name)return not off[name]end
function M.failed(name,why)
 count[name]=(count[name]or 0)+1;off[name]=true
 if why then print(('[emerald-3d] %s (%d of %d): %s'):format(name,count[name],M.MOST,tostring(why)))end
end
-- In every frame, with the map the player is on.
function M.at(map)
 if map==here then return end
 here=map
 for name in pairs(off)do if count[name]<M.MOST then off[name]=nil end end
end
return M
