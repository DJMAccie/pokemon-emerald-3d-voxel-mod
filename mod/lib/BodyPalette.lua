-- The colours of a Pokemon as the game itself draws it: the few colours of its battle picture in the player's own ROM.
-- Gen3FieldPixels gives every texel of a 3D body one of these, so a body has the flat colours of the sprites round it.
local V=...
local Tries=V.require('Tries')
local M={MOST=15,LEAST=.004,DIM=.92,LIFT=1.3} -- colours at most; the part of the picture a colour must have to count
local known={} -- [dex number, below 0 = shiny]
-- RGBA picture -> list of {r,g,b,cost}, 0..1, the most used first; cost: a rare colour (a tongue, a claw) only wins when it
-- is really close.
function M.fromPicture(rgba)
 if type(rgba)~='string'then return end
 local count,all={},0
 for p=1,#rgba-3,4 do
  local r,g,b,a=rgba:byte(p,p+3)
  if a>127 then local key=r*65536+g*256+b;count[key]=(count[key]or 0)+1;all=all+1 end
 end
 local list={}
 for key,n in pairs(count)do if n>=all*M.LEAST then
  list[#list+1]={math.floor(key/65536)/255,math.floor(key/256)%256/255,key%256/255,.006*math.max(0,math.log(.06*all/n)),n=n,key=key}
 end end
 table.sort(list,function(a,b)if a.n~=b.n then return a.n>b.n end return a.key<b.key end)
 -- light: a fifth of the picture without its dark lines is lighter
 local by,seen={},0
 for _,c in ipairs(list)do local l=.299*c[1]+.587*c[2]+.114*c[3];if l>.12 then by[#by+1]={l,c.n};seen=seen+c.n end end
 table.sort(by,function(a,b)return a[1]>b[1]end)
 local sum=0
 for _,l in ipairs(by)do sum=sum+l[2];if sum>=seen*.2 then list.light=l[1];break end end
 while #list>M.MOST do list[#list]=nil end
 return #list>1 and list or nil
end
-- How much lighter the picture is than the model (bright: Gen3FieldBake.bright).
function M.gain(palette,bright)
 if not(palette and palette.light and bright)then return 1 end
 return math.max(M.DIM,math.min(M.LIFT,palette.light/math.max(.05,bright)))
end
-- National Dex number; nil when the ROM has no such picture (then the body keeps its own colours).
function M.of(nat,shiny)
 local key=shiny and -nat or nat
 if not known[key]and Tries.may(key)then
  known[key]=M.fromPicture(require('mods.emerald_3d_voxel_mod.models.lib.shiny').picture(nat,shiny and'front_shiny'or'front'))
  if not known[key]then Tries.failed(key)end
 end
 return known[key]
end
-- For a body of the large renderer: its palette and its gain.
local bright=setmetatable({},{__mode='k'})
function M.body(instance,nat,shiny)
 local palette=M.of(nat,shiny)
 if palette and bright[instance]==nil then
  local ok,b=pcall(function()return require('mods.emerald_3d_voxel_mod.models.lib.skin').bright(instance:renderer())end)
  bright[instance]=ok and b or false
 end
 return palette,M.gain(palette,bright[instance])
end
return M
