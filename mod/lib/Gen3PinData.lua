-- Height pins for the current layout, including changes made by map scripts.
local V=...
local M={}
-- A map with a drawn height map: one pin per flat area, every floor cell set (cells), ramp arrows per cell (arrows).
local HM
local function heightmap(id)
 HM=HM or V.data('gen3_heightmaps')
 local src=HM[id];if not src then return nil end
 local W,hgt,order,arrows,falls,objects=src[1],{},{},{},{},{}
 local i=0
 for tok in src[3]:gmatch('%S+')do
  local k=(i%W)..':'..math.floor(i/W);i=i+1
  local object=tok:match('^o(%-?[%d.]+)$')
  local n=tonumber(object or tok)
  if object then objects[k]=true end
  if n then hgt[k]=n;order[#order+1]=k
  elseif tok~='.' then
   local tag,dir,kind,lo,hi=tok:match('^([sw]?)([NSEW][EW]?)([io]?)(%-?[%d.]+):(%-?[%d.]+)$')
   assert(dir,'Invalid height-map token in '..id..': '..tok)
   local a={dir=dir,inner=kind=='i',lo=tonumber(lo),hi=tonumber(hi),stairs=tag=='s'}
   assert(a.lo and a.hi and a.lo<=a.hi,'Invalid height-map edges in '..id..': '..tok)
   if tag=='w' then falls[k]=a;hgt[k]=a.hi;order[#order+1]=k else arrows[k]=a end
  end
 end
 assert(i==W*src[2],'Height-map size mismatch in '..id)
 -- A cell of a cliff above all the land round it is a lone pillar (a rock on its own is not): its top comes down to the highest neighbour.
 local peaks={}
 for k,a in pairs(arrows)do if #a.dir==1 and not a.stairs then
  local x,y=k:match('^(%d+):(%d+)$');local top,n,cliff=nil,0,0
  for dy=-1,1 do for dx=-1,1 do if dx~=0 or dy~=0 then
   local nk=(x+dx)..':'..(y+dy);local h=arrows[nk] and arrows[nk].hi or hgt[nk]
   if h then n=n+1;top=math.max(top or h,h) end
   if arrows[nk] and dx*dy==0 then cliff=cliff+1 end
  end end end
  if n>=5 and cliff>=2 and top<a.hi then peaks[a]=a.hi-top end
 end end
 for a,d in pairs(peaks)do a.lo,a.hi=a.lo-d,a.hi-d end
 local pins,cells={},{}
 for _,k in ipairs(order)do
  if not cells[k] then
   local h=hgt[k];local x,y=k:match('^(%d+):(%d+)$');x,y=tonumber(x),tonumber(y)
   pins[#pins+1]={x,y,h};local zi=#pins;cells[k]=zi
   local stack={{x,y}}
   while #stack>0 do
    local q=table.remove(stack)
    for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1}})do
     local nx,ny=q[1]+d[1],q[2]+d[2];local nk=nx..':'..ny
     if hgt[nk]==h and not cells[nk] then cells[nk]=zi;stack[#stack+1]={nx,ny} end
    end
   end
  end
 end
 pins.cells,pins.arrows,pins.waterfalls,pins.objects,pins.w,pins.h=cells,arrows,falls,objects,W,src[2]
 return pins
end
M.MAPS=setmetatable({},{__index=function(t,id)local p=heightmap(id);if p then rawset(t,id,p) end;return p end})
-- Map scripts replace the tiles in place. A landmark selects the drawing even if the map id stays the same.
local swaps={EM_ROUTE130={x=41,y=18,[0x204]='EM_ROUTE130_MIRAGE'}}
local function tide(room,x,y,dry)
 local low,high='EM_SHOAL_CAVE_LOW_TIDE_'..room,'EM_SHOAL_CAVE_HIGH_TIDE_'..room
 local t={x=x,y=y,[dry]=low,[0x170]=high}
 swaps[low],swaps[high]=t,t
end
tide('ENTRANCE_ROOM',12,8,0x211)
tide('INNER_ROOM',13,7,0x201)
function M.of(def,fallback)
 local id,l=def.id or fallback,def.midLayout
 local t=swaps[id]
 local c=t and l and l.cellAt and l:cellAt(t.x,t.y)
 return M.MAPS[c and t[c.mid] or id]
end
return M
