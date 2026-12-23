-- Reuse unchanged scalar draw state inside one scene pass
local M={}
function M.new()
 local shader,values=nil,{}
 return {
  reset=function()shader=nil;values={}end,
  send=function(sh,name,value)
   if shader~=sh then shader=sh;values={}end
   if values[name]==value then return end
   if pcall(sh.send,sh,name,value)then values[name]=value end
  end,
 }
end
-- What each shader got last in this scene, for callers that compare the value themselves (no call when it is the same).
local seen,lacks=setmetatable({},{__mode='k'}),setmetatable({},{__mode='k'})
function M.of(sh)
 local s=seen[sh]
 if not s then s={};seen[sh]=s end
 return s
end
function M.forget()
 for _,s in pairs(seen)do for k in pairs(s)do s[k]=nil end end
end
-- Send; a uniform this shader does not have is asked for once and then left alone (the error text costs more than the send).
function M.give(sh,name,...)
 local l=lacks[sh]
 if l and l[name] then return end
 if pcall(sh.send,sh,name,...) then return end
 if sh.hasUniform and not sh:hasUniform(name) then
  if not l then l={};lacks[sh]=l end
  l[name]=true
 end
end
return M
