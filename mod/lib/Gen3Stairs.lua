-- Interior stairs: source-textured flights, back-wall doorways, steps and ladders
local V=...
local D=V.data('gen3_stairs')
local recipes=D.flights
local M={WALL=D.wall}
function M.prepare(cells)
 local count=0
 local ordered={}
 for _,c in pairs(cells)do ordered[#ordered+1]=c end
 table.sort(ordered,function(a,b)return a.cy==b.cy and a.cx<b.cx or a.cy<b.cy end)
 for _,c in ipairs(ordered)do
  if not c.stairs then for _,r in ipairs(recipes)do
   if c.pair==r.pair and c.mid==r.rows[1][1] then
    local width=#r.rows[1]
    local group={r=r,cx=c.cx,cy=c.cy,ts=c.ts,cells={},width=width}
    local match=true
    for z=0,#r.rows-1 do for x=0,width-1 do
     local q=cells[(c.cx+x)..':'..(c.cy+z)]
     if not q or q.pair~=c.pair or q.mid~=r.rows[z+1][x+1] or q.stairs or q.prop then match=false end
     group.cells[z*width+x+1]=q
    end end
    local landing=group.cells[r.landing[2]*width+r.landing[1]+1]
    if landing and landing.collision==7 then match=false end
    if match then
     group.landing=landing
     for _,q in ipairs(group.cells)do q.stairs=group end
     group.owner=c;count=count+1;break
    end
   end
  end end
 end
 return count
end
-- Brendan's/May's house 1F: the stair doorway sits in the wall's lowest row, but the wall itself stands one row back
-- (at the kitchen's wall face); the wall-base tiles beside the doorway would stand up as slabs or lie as pale mats, so they become floor
-- Their art is the wall one row lower: the tile above is the top half and the base tile the bottom half of the wall at the kitchen's face
-- a 3x2 metal door between rock: it stands before the rock as a portal
local DOOR={general__facility={{0x2C3,0x2C4,0x2C5},{0x2CB,0x2CC,0x2CD}}}
local function portal(cells,c)
 local art=DOOR[c.pair];if not art or c.mid~=art[2][2] then return end
 local group={}
 for r=0,1 do for d=-1,1 do
  local q=cells[(c.cx+d)..':'..(c.cy-1+r)]
  if not q or q.mid~=art[r+1][d+2] or q.prop then return end
  group[#group+1]={q,r,d}
 end end
 local w,e,s=cells[(c.cx-2)..':'..c.cy],cells[(c.cx+2)..':'..c.cy],cells[c.cx..':'..(c.cy+1)]
 if not (w and e and s and w.shape.kind=='cliff' and e.shape.kind=='cliff') then return end
 for _,g in ipairs(group)do local q,r,d=g[1],g[2],g[3]
  q.shape={kind='flat',groundMid=s.mid};q.column=nil
  q.wallArt={top=32-r*16,low=16-r*16,front=(c.cy+1)*16,back=(c.cy-1)*16,side=d}
 end
end
-- a stairwell in the floor going down east, with its banister one tile south
local WELL={general__inside_ship={[0x20B]={0x20A,0x213,0x202}}}
local function well(cells,c)
 local r=WELL[c.pair];r=r and r[c.mid];if not r then return end
 local w,s=cells[(c.cx-1)..':'..c.cy],cells[c.cx..':'..(c.cy+1)]
 if w and s and w.mid==r[1] and s.mid==r[2] then
  c.shape={kind='ladder',down=true,well=r[2]};s.shape={kind='flat',groundMid=r[3]}
 end
end
function M.flatten(cells)
 for _,c in pairs(cells)do portal(cells,c);well(cells,c) end
 for _,s in pairs(cells)do
  if s.pair=='building__brendans_mays_house' and M.wallKind(s)=='up' then
   local face=s.cy*16
   for dx=-2,2 do local n=cells[(s.cx+dx)..':'..s.cy]
    if n and n~=s and n.pair==s.pair and n.collision==7 and not n.prop and not M.wallKind(n) then
     local u0,u1=dx==1 and .25 or nil,dx==-1 and .75 or nil -- the tiles beside the doorway carry 4 px of its gold frame, which the flat frame replaces
     n.shape={kind='flat',groundMid=0x201};n.column=nil;n.wallArt={top=16,low=0,front=face,u0=u0,u1=u1}
     local t=cells[n.cx..':'..(n.cy-1)]
     if t and t.pair==n.pair and t.collision==7 and not t.prop and not M.wallKind(t) then t.shape={kind='flat',groundMid=0x201};t.column=nil;t.wallArt={top=32,low=16,front=face,u0=u0,u1=u1} end
    end
   end
  end
 end
end
-- the 2F doorway down is wall art: its tile is drawn in the wall like the tiles beside it
function M.artDown(c) return c.pair=='building__brendans_mays_house' and M.wallKind(c)=='down' end
local function builder(c,emit,uvFor)
 local ox,oz=c.cx*16,c.cy*16
 local function tex(mid,x,y)
  local t=assert(uvFor(c.ts,mid))
  local u=t[1][1]+(t[2][1]-t[1][1])*math.max(.03,math.min(.97,x/16))
  local v=t[1][2]+(t[3][2]-t[1][2])*math.max(.03,math.min(.97,y/16))
  return {u,v}
 end
 local function face(points,uv,shade)emit(points,uv,shade)end
 local function solid(mid,x,y)
  local u=tex(mid,x,y);return {u,u,u,u}
 end
 local function box(x0,y0,z0,x1,y1,z1,uv)
  local a,b,c,d=ox+x0,ox+x1,oz+z0,oz+z1
  face({{a,y1,c},{b,y1,c},{b,y1,d},{a,y1,d}},uv,1)
  face({{a,y0,d},{b,y0,d},{b,y1,d},{a,y1,d}},uv,.85)
  face({{b,y0,c},{a,y0,c},{a,y1,c},{b,y1,c}},uv,.7)
  face({{a,y0,c},{a,y0,d},{a,y1,d},{a,y1,c}},uv,.72)
  face({{b,y0,d},{b,y0,c},{b,y1,c},{b,y1,d}},uv,.8)
  if y0>0 then face({{a,y0,d},{b,y0,d},{b,y0,c},{a,y0,c}},uv,.6)end
 end
 return tex,solid,box,face,ox,oz
end
-- Cave floors: a round pit in the ground with a ladder going down into the dark.
-- Value = the pixel of the tile that shows the lit ladder wood.
M.PIT={[0x205]={8.5,5.5},[0x20D]={8.5,5.5},[0x23F]={4.5,8.5},[0x33D]={4.5,8.5}}
M.LEAN={[0x20C]=true,[0x216]=true,[0x217]=true,[0x341]=true,[0x366]=true,[0x37F]=true,[0x38B]=true}
function M.pit(c,tex,solid,box,face,ox,oz)
 local mid=c.mid
 local function open(x,y)return (x-7.5)^2+(y-7.5)^2<=52 end
 for y=0,15 do -- the floor around it keeps its own art
  local x=0
  while x<16 do
   if open(x,y) then x=x+1 else
    local a=x;while x<16 and not open(x,y)do x=x+1 end
    face({{ox+a,0,oz+y},{ox+x,0,oz+y},{ox+x,0,oz+y+1},{ox+a,0,oz+y+1}},{tex(mid,a,y),tex(mid,x,y),tex(mid,x,y+1),tex(mid,a,y+1)},1)
   end
  end
 end
 local bx,by,bl=1.5,8.5,9 -- the dark of the pit is the darkest pixel of its own drawing
 if c.ts and c.ts.imageData and c.ts.midToSlot[mid] then
  local slot=c.ts.midToSlot[mid];local gx,gy=slot%c.ts.cols*16,math.floor(slot/c.ts.cols)*16
  for y=3,12 do for x=2,13 do local r,g,b=c.ts.imageData:getPixel(gx+x,gy+y);if r+g+b<bl then bx,by,bl=x+.5,y+.5,r+g+b end end end
 end
 local rim,dark=solid(mid,.6,.6),solid(mid,bx,by)
 local bands={{0,-1,rim,.5},{-1,-24,dark,.9}} -- black from the edge, as drawn: a lit wall reads as a plate from afar
 local function wall(x0,z0,x1,z1,k)
  for _,b in ipairs(bands)do face({{ox+x0,b[1],oz+z0},{ox+x1,b[1],oz+z1},{ox+x1,b[2],oz+z1},{ox+x0,b[2],oz+z0}},b[3],b[4]*k)end
 end
 for y=0,15 do for x=0,15 do if open(x,y) then
  if not open(x,y-1) then wall(x,y,x+1,y,1)end
  if not open(x,y+1) then wall(x+1,y+1,x,y+1,.8)end
  if not open(x-1,y) then wall(x,y+1,x,y,.88)end
  if not open(x+1,y) then wall(x+1,y,x+1,y+1,.94)end
 end end end
 face({{ox,-24,oz},{ox+16,-24,oz},{ox+16,-24,oz+16},{ox,-24,oz+16}},dark,.8)
 local p=M.PIT[mid];local wood=solid(mid,p[1],p[2])
 -- its head stands two rungs out of the pit, so it reads as a ladder from every side
 box(4,-24,2.6,5.4,9,4,wood);box(10.6,-24,2.6,12,9,4,wood)
 for y=-22,6,4 do box(5.4,y,2.9,10.6,y+1.2,3.8,wood)end
end
function M.append(c,emit,uvFor)
 local tex,solid,box,face,ox,oz=builder(c,emit,uvFor)
 local g=c.stairs
 if g then
  if g.owner~=c then return end
  local r=g.r
  local depth=#r.rows*16
  local function source(x,y)
   local q=g.cells[math.floor(y/16)*2+math.floor(x/16)+1]
   return q.mid,x%16,y%16
  end
  local landing=g.landing.mid
  local floor=solid(landing,8,12)
  local x0=r.east and 8 or 0
  local x1=r.east and 32 or 24
  local function horizontal(a,b,z0,z1,h,uv)
   for x=a,b-1,8 do for z=z0,z1-1,8 do
    face({{ox+x,h,oz+z},{ox+math.min(b,x+8),h,oz+z},{ox+math.min(b,x+8),h,oz+math.min(z1,z+8)},{ox+x,h,oz+math.min(z1,z+8)}},uv,1)
   end end
  end
  horizontal(0,32,0,8,0,floor)
  horizontal(0,32,depth-8,depth,0,floor)
  if x0>0 then horizontal(0,x0,8,depth-8,0,floor)end
  if x1<32 then horizontal(x1,32,8,depth-8,0,floor)end
  for i=0,5 do
   local a=r.east and x0+i*4 or x1-(i+1)*4
   local h=(i+1)*20/6*(r.down and -1 or 1)
   local sx=r.east and 16+i*2.4 or 15-i*2.4
   local sy=r.down and 18+i*2 or 29-i*3
   local material=solid(source(sx,sy))
   if r.down then
    horizontal(a,a+4,8,depth-8,h,material)
    box(a,h,7,a+4,0,8,material);box(a,h,depth-8,a+4,0,depth-7,material)
    local edge=r.east and a or a+4
    face({{ox+edge,h,oz+8},{ox+edge,h,oz+depth-8},{ox+edge,h+20/6,oz+depth-8},{ox+edge,h+20/6,oz+8}},material,.8)
   else
    for z=8,depth-9,8 do box(a,0,z,a+4,h,z+8,material)end
   end
  end
  local rail=solid(source(r.east and 29 or 2,15))
  if not r.down then
   for i=0,5 do
    local a=r.east and x0+i*4 or x1-(i+1)*4;local h=(i+1)*20/6
    for _,z in ipairs({7,depth-8})do
     box(a,h,z,a+1,h+5,z+1,rail)
     box(a,h+4,z,a+4,h+5,z+1,rail)
    end
   end
  else
   local edge=r.east and x1 or x0
   face({{ox+edge,-20,oz+depth-8},{ox+edge,-20,oz+8},{ox+edge,0,oz+8},{ox+edge,0,oz+depth-8}},rail,.5)
  end
  return
 end
 local s=c.shape
 if s.kind=='steps' and s.exit then -- three drawn steps up into a dark exit between two walls
  local top,side=s.exit,s.wall -- the tile above, and the wall tile west of that
  local z1,h=16,0
  local function strip(row,n,p,shade)
   local mid=row<16 and top or c.mid;local y=row%16
   face(p,{tex(mid,0,y),tex(mid,16,y),tex(mid,16,y+n),tex(mid,0,y+n)},shade)
  end
  for n=0,2 do
   local r=24-8*n;local a,b,z=ox,ox+16,oz+z1
   strip(r+5,3,{{a,h+3,z},{b,h+3,z},{b,h,z},{a,h,z}},1)
   h=h+3
   strip(r,5,{{a,h,z-5},{b,h,z-5},{b,h,z},{a,h,z}},1)
   z1=z1-5
  end
  box(0,0,0,16,23,1,solid(top,8,2))
  for _,x in ipairs({-3,16})do box(x,0,1,x+3,23,11,solid(side,10,12));box(x,23,1,x+3,23.02,11,solid(side,10,6)) end
 elseif s.kind=='steps' then
  for n=0,3 do
   local rise=c.floor and c.floor.high and (c.floor.high-c.floor.low)or 6
   local z=n*4;local h=rise*(1-n/4)
   local uv={tex(c.mid,0,z),tex(c.mid,16,z),tex(c.mid,16,z+4),tex(c.mid,0,z+4)}
   for x=0,15,8 do box(x,0,z,x+8,h,z+4,solid(c.mid,x+4,z+2))end
   face({{ox,h,oz+z},{ox+16,h,oz+z},{ox+16,h,oz+z+4},{ox,h,oz+z+4}},uv,1)
  end
 elseif s.kind=='ladder' and s.hole then M.pit(c,tex,solid,box,face,ox,oz)
 elseif s.kind=='ladder' and s.well then
  local tread,riser,dark,rail,post=solid(c.mid,3.5,8.5),solid(c.mid,3.5,5),solid(c.mid,6,12.5),solid(c.mid,8,14),solid(s.well,1.5,1.5)
  local b,z0,z1=ox+15.9,oz+1,oz+14
  for i=0,3 do
   local a,h=ox+i*4,-2*(i+1)
   face({{a,h,z0},{a+4,h,z0},{a+4,h,z1},{a,h,z1}},tread,1-i*.1)
   face({{a,h+2,z0},{a,h+2,z1},{a,h,z1},{a,h,z0}},riser,.8-i*.1)
  end
  face({{ox,-8,z0},{b,-8,z0},{b,0,z0},{ox,0,z0}},dark,.9)
  face({{b,-8,z1},{ox,-8,z1},{ox,0,z1},{b,0,z1}},dark,.7)
  face({{b,-8,z0},{b,-8,z1},{b,0,z1},{b,0,z0}},dark,.8)
  box(0,0,0,16,.3,1,dark);box(0,0,14,16,.3,16,dark)
  box(0,8,14,16,10,16,rail)
  for x=1,11,5 do box(x,.3,14.5,x+2,8,15.5,post)end
 elseif s.kind=='ladder' and s.lean then
  -- its foot stands on the cave floor, its head rests against the rock behind it
  local rail,rung=solid(c.mid,4.5,4.5),solid(c.mid,6.5,1.5)
  local H,z0,z1=38,13,3
  local function beam(x0,x1)
   local a,b=ox+x0,ox+x1;local n,f,d=oz+z0,oz+z1,1.8
   face({{a,H,f+d},{b,H,f+d},{b,0,n+d},{a,0,n+d}},rail,1)
   face({{b,H,f},{a,H,f},{a,0,n},{b,0,n}},rail,.7)
   face({{a,H,f},{a,H,f+d},{a,0,n+d},{a,0,n}},rail,.75)
   face({{b,H,f+d},{b,H,f},{b,0,n},{b,0,n+d}},rail,.82)
   face({{a,H,f},{b,H,f},{b,H,f+d},{a,H,f+d}},rail,1)
  end
  beam(3.5,5.3);beam(10.7,12.5)
  for y=4,H-3,5 do
   local z=z0+(z1-z0)*y/H
   box(5.3,y,z+.3,10.7,y+1.3,z+1.5,rung)
  end
 elseif s.kind=='ladder' then
  local down=s.down
  local y0,y1=down and -16 or 0,down and 2 or 19
  local rail=solid(c.mid,7,9);local shade=solid(c.mid,8,3)
  if down then
   box(1,-16,1,3,0,15,shade);box(13,-16,1,15,0,15,shade)
   box(3,-16,1,13,0,3,shade);box(3,-16,13,13,0,15,shade)
   box(3,-17,3,13,-16,13,shade)
  end
  for _,x in ipairs({4,11})do box(x,y0,5,x+1.5,y1,7,rail)end
  for y=y0+2,y1-1,4 do box(5.5,y,5,11,y+1,7,rail)end
 end
end
-- a stair doorway in the back wall: 'up', 'down' or nil
function M.wallKind(c)
 if c.wallArt then return end
 local t=M.WALL[c.pair or '']
 local k=t and t[c.mid]
 if k and (c.collision or 0)~=7 and (c.collision or 0)~=0xFF then return k end
end
local function swatch(uv,x,y)
 local u=uv[1][1]+(uv[2][1]-uv[1][1])*(x+.5)/16
 local v=uv[1][2]+(uv[3][2]-uv[1][2])*(y+.5)/16
 return {{u,v},{u,v},{u,v},{u,v}}
end
function M.appendWall(c,quad,uvFor,frameMid)
 local k=M.wallKind(c);if not k then return false end
 local uv=uvFor(c.ts,c.mid);if not uv then return false end
 local fuv=frameMid and uvFor(c.ts,frameMid) or uv
 local x,z=c.cx*16,c.cy*16
 local tread=swatch(uv,8,12) -- the light step colour in the doorway art
 local riser=swatch(uv,8,9)
 local cheek=swatch(c.pair=='building__brendans_mays_house' and uv or fuv,c.pair=='building__brendans_mays_house' and 2 or 1,8) -- the gold frame
 local dark=swatch(uv,8,2)
 local x0,x1=x+2,x+14
 local function box(a,y0,c0,b,y1,c1,t,shade,noFront)
  quad({{a,y1,c0},{b,y1,c0},{b,y1,c1},{a,y1,c1}},t,1)
  if not noFront then quad({{a,y1,c1},{b,y1,c1},{b,y0,c1},{a,y0,c1}},t,(shade or 1)*.85)end
  quad({{a,y1,c0},{a,y1,c1},{a,y0,c1},{a,y0,c0}},t,(shade or 1)*.72)
  quad({{b,y1,c1},{b,y1,c0},{b,y0,c0},{b,y0,c1}},t,(shade or 1)*.72)
 end
 -- Brendan's/May's house: the doorway is drawn in the wall, so it goes flat on the wall face
 -- (the cell's north edge for 'up', its south edge for 'down'), not as slabs standing in front of it
 local doorway=c.pair=='building__brendans_mays_house'
 local function frame(zw,hgt)
  local post=swatch(uv,2,8)
  local function front(a,b,y0,y1,t,sh)quad({{a,y1,zw},{b,y1,zw},{b,y0,zw},{a,y0,zw}},t,sh)end
  front(x0,x1,0,hgt,riser,.55)
  front(x,x0,0,hgt+4,post,.9);front(x1,x+16,0,hgt+4,post,.9);front(x0,x1,hgt,hgt+4,post,.9)
 end
 if doorway and k=='down' then quad({{x,16,z+16},{x+16,16,z+16},{x+16,0,z+16},{x,0,z+16}},uv,1);return true end -- the wall art is this doorway
 if k=='up' then
  if doorway then frame(z+.03,30) end
  for i=0,3 do
   local h=(i+1)*4
   local zf=z+16-i*4
   box(x0,0,zf-4,x1,h,zf,tread,nil,true) -- no front face: the riser quad below is that face (two coplanar faces z-fought)
   quad({{x0,h,zf},{x1,h,zf},{x1,h-4,zf},{x0,h-4,zf}},riser,.8)
   if doorway then box(x0-1.5,0,zf-4,x0,h+2,zf,cheek,.9);box(x1,0,zf-4,x1+1.5,h+2,zf,cheek,.9) end
  end
  if not doorway then
   box(x,0,z,x0,18,z+16,cheek,.9)
   box(x1,0,z,x+16,18,z+16,cheek,.9)
  end
 else
  quad({{x0,-16,z},{x1,-16,z},{x1,-16,z+16},{x0,-16,z+16}},dark,.5)
  quad({{x0,0,z},{x0,0,z+16},{x0,-16,z+16},{x0,-16,z}},dark,.6)
  quad({{x1,0,z+16},{x1,0,z},{x1,-16,z},{x1,-16,z+16}},dark,.6)
  for i=0,3 do
   local h=-(i+1)*4
   local zf=z+16-i*4
   quad({{x0,h,zf-4},{x1,h,zf-4},{x1,h,zf},{x0,h,zf}},tread,.9-i*.08)
   quad({{x0,h+4,zf},{x1,h+4,zf},{x1,h,zf},{x0,h,zf}},riser,.7-i*.06)
  end
  quad({{x,0,z},{x0,0,z},{x0,0,z+16},{x,0,z+16}},cheek,1)
  quad({{x1,0,z},{x+16,0,z},{x+16,0,z+16},{x1,0,z+16}},cheek,1)
 end
 return true
end
return M
