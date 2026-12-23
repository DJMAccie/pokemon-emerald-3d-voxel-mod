-- What every mesh of a map is made of: a quad, the place of a tile in its sheet, a flat tile, a flight of steps over the ground.
local V=...
local Budget=V.require('BuildBudget')
local M={}
-- probeBox {x0,x1,z0,z1} prints which cell draws a quad there; probeY counts the quads per cell from that height up.
local function quad(v,i,p,uv,shade,anchor)
 Budget.tick()
 if M.probeBox and M.cell then
  M.probeCell=M.cell
  local B=M.probeBox
  for _,a in ipairs(p)do if a[1]>B[1] and a[1]<B[2] and a[3]>B[3] and a[3]<B[4] then
   local k=M.probeCell.cx..','..M.probeCell.cy..' y'..math.floor(p[1][2])..'..'..math.floor(p[3][2])..' sh'..tostring(shade)
   M.probeSeen=M.probeSeen or {}
   if not M.probeSeen[k] then M.probeSeen[k]=true;print('[EM box]',k,string.format('%03X',M.probeCell.mid or 0),M.probeCell.shape and M.probeCell.shape.kind,'base',M.probeCell.base) end
   break end end
 end
 if M.probeY and p[1][2]>=M.probeY then
  local k=math.floor(p[1][1]/16)..','..math.floor(p[1][3]/16)
  M.probeHits=M.probeHits or {};M.probeHits[k]=(M.probeHits[k] or 0)+1
 end
 local base=#v
 local s=shade or 1
 for k=1,#p do
  local a,t=p[k],uv[k]
  local vertex={a[1],a[2],a[3],t[1],t[2],s}
  if anchor then vertex[7],vertex[8],vertex[9]=anchor[1],anchor[2],anchor[3]end
  v[base+k]=vertex
 end
 local n=#i
 i[n+1],i[n+2],i[n+3],i[n+4],i[n+5],i[n+6]=base+1,base+2,base+3,base+1,base+3,base+4
end
local uvMemo=setmetatable({},{__mode='k'})
local function uvFor(ts,mid)
 if mid==nil or ts==nil then return end
 local memo=uvMemo[ts];if not memo then memo={};uvMemo[ts]=memo end
 local hit=memo[mid];if hit~=nil then return hit or nil end
 local slot=ts.midToSlot[mid];if not slot then memo[mid]=false;return end
 local x,y=slot%ts.cols,math.floor(slot/ts.cols)
 local l,r=(x+.005)/ts.cols,(x+.995)/ts.cols
 local t,b=(y+.005)/ts.rows,(y+.995)/ts.rows
 hit={{l,t},{r,t},{r,b},{l,b}};memo[mid]=hit
 return hit
end
local function plane(v,i,x,z,uv,h)
 quad(v,i,{{x,h or 0,z},{x+16,h or 0,z},{x+16,h or 0,z+16},{x,h or 0,z+16}},uv)
end
local FLIGHT_TREADS={general__mauville={[0x2D4]=8},general__mossdeep={[0xAF]=2,[0xCF]=2},general__lilycove={[0xAF]=2,[0xCF]=2},general__sootopolis={[0x244]=2,[0x245]=2}}
local FLIGHT_TREADS_DEFAULT=4
local function stoneStair(c)
 return c.primary=='general' and (c.mid==0xAF or c.mid==0xCF) and c.floor and c.floor.stairUp
end
-- The gold plank stairs of Jagged Pass and Mt. Chimney.
local function plankStair(c)
 return c.pair=='general__lavaridge' and (c.mid==0x2AF or c.mid==0x217)
end
local function flightAxis(c,cells)
 local f=c.floor
 if not(f and f.step) or c.base==nil then return nil end
 if c.shape.kind~='flat' and not (c.shape.kind=='steps' and stoneStair(c)) then return nil end
 local B=c.base
 for _,ax in ipairs({{{0,-1},{0,1}},{{-1,0},{1,0}}})do
  local a=cells[(c.cx+ax[1][1])..':'..(c.cy+ax[1][2])]
  local b=cells[(c.cx+ax[2][1])..':'..(c.cy+ax[2][2])] or ax[2][2]==1 and {base=B} -- a flight may start at the room's front edge
  if a and b then
   local da,db=(a.base or 0)-B,(b.base or 0)-B
   if da>.5 and db<-.5 then return {up=ax[1],down=ax[2],rise=da,dhi=a,dlo=b} end
   if db>.5 and da<-.5 then return {up=ax[2],down=ax[1],rise=db,dhi=b,dlo=a} end
   local open=ax[1][1]==0 and (plankStair(c) or a.collision~=7 and b.collision~=7 and not (a.shape and (a.shape.kind=='cliff' or a.shape.kind=='rock'))
    and not (b.shape and (b.shape.kind=='cliff' or b.shape.kind=='rock')))
   if open and da-db>.5 and da>-.5 and db<.5 then return {up=ax[1],down=ax[2],rise=da-db,dhi=a,dlo=b} end
   if open and db-da>.5 and db>-.5 and da<.5 then return {up=ax[2],down=ax[1],rise=db-da,dhi=b,dlo=a} end
  end
 end
 return nil
end
local function flightTreads(c,fl,cells,b,uv)
 local sm=c.floor and c.floor.stepMid
 if sm then uv=uvFor(c.ts,sm) or uv end
 local T=(FLIGHT_TREADS[c.pair] and FLIGHT_TREADS[c.pair][sm or c.mid]) or FLIGHT_TREADS_DEFAULT
 -- The common stone stair has two painted bands. Match the physical tread count on every drawn flight.
 local stone=stoneStair(c)
 if stone then T=c.floor.treads end
 local striped=plankStair(c)
 local B,R=c.base,fl.rise
 if fl.dlo and fl.dhi and fl.dlo.base and fl.dhi.base and fl.dlo.base<B-.5 and not (fl.dlo.floor and fl.dlo.floor.step) and not (fl.dhi.floor and fl.dhi.floor.step) then
  B=fl.dlo.base;R=fl.dhi.base-B
 end
 local x0,z0=c.cx*16,c.cy*16
 local across=fl.up[1]~=0 -- flight runs east-west: width is z
 local function P(t,w,h)
  local d=t
  if fl.up[1]>0 or fl.up[2]>0 then d=t else d=16-t end
  if across then return x0+d,h,z0+w end
  return x0+w,h,z0+d
 end
 local function vt(f) return uv[1][2]+(uv[3][2]-uv[1][2])*f end
 local function ut(f) return uv[1][1]+(uv[2][1]-uv[1][1])*f end
 local function Q(p,uvs,shade)quad(b.v,b.i,p,uvs,shade)end
 -- Keep the back of the steps solid when the camera cuts away the road.
 if c.mid==0x2D4 and fl.dhi and fl.dhi.shape and fl.dhi.shape.cyclingRoad=='deck' then
  local u,v=ut(.5/16),vt(.5/T)
  local ax,ay,az=P(15.99,0,0);local bx,by,bz=P(15.99,16,0)
  Q({{bx,B+R,bz},{ax,B+R,az},{ax,ay,az},{bx,by,bz}},{{u,v},{u,v},{u,v},{u,v}},.65)
 end
 local dlo=fl.dlo
 if dlo and dlo.base and dlo.base<B-.5 then
  plane(b.v,b.i,x0,z0,uvFor(dlo.ts,dlo.mid) or uv,dlo.base)
  local rv0=vt(1-.5/T)
  local dx,dy,dz=P(0,0,dlo.base);local ex,ey,ez=P(0,16,dlo.base);local fx,fy,fz=P(0,16,B);local gx,gy,gz=P(0,0,B)
  Q({{dx,dy,dz},{ex,ey,ez},{fx,fy,fz},{gx,gy,gz}},{{ut(0),rv0},{ut(1),rv0},{ut(1),rv0},{ut(0),rv0}},.78)
 end
 for k=0,T-1 do
  local t0,t1=16*k/T,16*(k+1)/T
  local H=B+(k+1)*R/T
  local v0,v1=vt(1-t0/16),vt(1-t1/16)
  -- Repeat one gold plank per tread and its navy outline on every riser.
  if striped then v0,v1=vt(6/16),vt(2/16) elseif stone then v0,v1=vt(5/16),vt(1/16) end
  local ax,ay,az=P(t0,0,H);local bx,by,bz=P(t0,16,H);local cx_,cy,cz=P(t1,16,H);local dx,dy,dz=P(t1,0,H)
  Q({{ax,ay,az},{bx,by,bz},{cx_,cy,cz},{dx,dy,dz}},{{ut(0),v0},{ut(1),v0},{ut(1),v1},{ut(0),v1}},1)
  local lo=B+k*R/T
  local rv=vt(striped and 1.5/16 or stone and 6.5/16 or 1-(k+.5)/T+.5/16) -- the middle of a pixel row: on the border two rows flicker
  local lip=striped and vt(2.3/16) or stone and vt(4.5/16) or rv
  local rx,ry,rz=P(t0,0,lo);local sx,sy,sz=P(t0,16,lo)
  Q({{rx,ry,rz},{sx,sy,sz},{sx,H,sz},{rx,H,rz}},{{ut(0),rv},{ut(1),rv},{ut(1),lip},{ut(0),lip}},.78)
  for _,side in ipairs({{0,ut(.5/16)},{16,ut(15.5/16)}})do
   local sw=side[1]
   local n=across and cells[(c.cx)..':'..(c.cy+(sw==0 and -1 or 1))] or cells[(c.cx+(sw==0 and -1 or 1))..':'..c.cy]
   local nb=n and n.base or 0
   local shoulder=n and n.shape and n.shape.cyclingRoad
   if shoulder then nb=0 end -- close the exposed side down to the bank
   local isCliff=n and n.shape and (n.shape.kind=='cliff' or n.shape.kind=='caveWall') -- its rounded edge stands back from the flight
   if n and (nb<H-.5 or isCliff) then
    local low=isCliff and math.min(B,nb) or nb
    if low<H then
     local px0,py0,pz0=P(t0,sw,low);local px1,py1,pz1=P(t1,sw,low)
     local px2,py2,pz2=P(t1,sw,H);local px3,py3,pz3=P(t0,sw,H)
     local va,vb=(striped or shoulder) and rv or v0,(striped or shoulder) and rv or v1
     Q({{px0,py0,pz0},{px1,py1,pz1},{px2,py2,pz2},{px3,py3,pz3}},{{side[2],va},{side[2],vb},{side[2],vb},{side[2],va}},.7)
    end
   end
  end
 end
end
local function swatch(ts,u,v)
 u=(math.floor(u*ts.cols*16)+.5)/(ts.cols*16)
 v=(math.floor(v*ts.rows*16)+.5)/(ts.rows*16)
 return {{u,v},{u,v},{u,v},{u,v}}
end
local wallColumns=setmetatable({},{__mode='k'})
-- The calmest pixel column of a wall tile: its colour runs on over the side of the wall.
local function wallColumn(ts,mid,fallback)
 if not ts.imageData then return fallback end
 local cache=wallColumns[ts];if not cache then cache={};wallColumns[ts]=cache end
 if cache[mid]~=nil then return cache[mid] or fallback end
 local slot=ts.midToSlot[mid];if not slot then cache[mid]=false;return fallback end
 local ox,oy=slot%ts.cols*16,math.floor(slot/ts.cols)*16
 local best,score
 local stat,means={},{}
 for x=1,14 do
  local sum,sq,n=0,0,0
  for y=0,15 do
   local ok,r,g,b,a=pcall(ts.imageData.getPixel,ts.imageData,ox+x,oy+y)
   if ok and (a or 0)>.5 then local l=.3*r+.59*g+.11*b;sum=sum+l;sq=sq+l*l;n=n+1 end
  end
  if n>=12 then local mean=sum/n;stat[x]={mean,sq/n-mean*mean};means[#means+1]=mean end
 end
 table.sort(means)
 local med=means[math.ceil(#means/2)]
 for x=1,14 do local st=stat[x]
  if st then
   local s=st[2]*4+(st[1]<.3 and 1 or 0)+2*math.abs(st[1]-med)+math.abs(x-7.5)*.002
   if not score or s<score then best,score=x+.5,s end
  end
 end
 cache[mid]=best or false
 return best or fallback
end
M.quad,M.uvFor,M.plane,M.swatch,M.wallColumn,M.flightAxis,M.flightTreads=quad,uvFor,plane,swatch,wallColumn,flightAxis,flightTreads
return M
