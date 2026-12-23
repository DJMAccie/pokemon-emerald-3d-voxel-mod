-- Sends a uniform only when it changed: a shader keeps its values from draw to draw and from scene to scene.
-- So every number a shader gets goes through here, else the notes below are wrong.
local M={}
local told,lacks=setmetatable({},{__mode='k'}),setmetatable({},{__mode='k'})
-- What a shader got last, by name; for a hot loop that compares by itself and only then calls `put`.
function M.of(sh)
 local has=told[sh]
 if not has then has={};told[sh]=has end
 return has
end
-- Always sends: a matrix or a texture. True when the shader has it now, or has no such uniform (asked once: the error text costs
-- more than a send).
function M.give(sh,name,...)
 local l=lacks[sh]
 if l and l[name] or pcall(sh.send,sh,name,...) then return true end
 if sh.hasUniform and not sh:hasUniform(name) then
  if not l then l={};lacks[sh]=l end
  l[name]=true
  return true
 end
 return false
end
-- One number, or a vector of two to four.
function M.put(sh,name,a,b,c,d)
 local has=told[sh] or M.of(sh)
 local v=has[name]
 if b==nil then
  if v~=a and M.give(sh,name,a) then has[name]=a end
  return
 end
 if not v then v={};has[name]=v
 elseif v[1]==a and v[2]==b and v[3]==c and v[4]==d then return end
 v[1],v[2],v[3],v[4]=a,b,c,d
 if not M.give(sh,name,v) then v[1]=nil end
end
function M.list(sh,name,t)if t then return M.put(sh,name,t[1],t[2],t[3],t[4])end end
return M
