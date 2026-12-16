local rock={FACE_TILE={},tileArt=function()return {} end}
local B=assert(loadfile('lib/Gen3Blocks.lua'))({require=function(n)
 if n=='Gen3Rock' then return rock end
 if n=='Gen3Parapet' then return {is=function()return false end} end
 return {}
end})
local uv={{0,0},{1,0},{1,1},{0,1}}
local cells={}
for x=-1,1 do for y=-1,1 do
 cells[x..':'..y]={cx=x,cy=y,base=0,shape={kind='water'}}
end end
local c={cx=0,cy=0,mid=0x071,base=16,primary='general',blocks=true,shape={kind='cliff'},ts={midToSlot={[0x170]=1}}}
cells['0:0']=c
local function mesh(sample)
 local lid,foot={},{}
 B.append(c,cells,function(p,t)
  for i,v in ipairs(p)do
   assert(t[i][1]>=0 and t[i][1]<=1 and t[i][2]>=0 and t[i][2]<=1,'UV escaped tile')
   if sample then sample(v) end
   local k=string.format('%.3f %.3f',v[1],v[3])
   if v[2]==16 then lid[k]=true end
   if v[2]<0 then foot[k]=true end
  end
 end,function()return uv end)
 return lid,foot
end
local _,foot=mesh()
local count=0
for _ in pairs(foot)do count=count+1 end
assert(count==20 and not foot['0.000 0.000'],'expected four quarter circles at water level')
for i=1,4 do assert(c.roundSea[i]==0) end
cells['-1:0'].base=16
mesh()
assert(not c.roundSea[1] and not c.roundSea[4] and c.roundSea[2] and c.roundSea[3])
c.doorArch=true
mesh()
assert(not c.roundSea and c.base==16,'door or terrain height changed')
-- At a half-height landing the two walls meet at one point, then open into a shared arc.
c.doorArch=nil
cells['-1:0'].base=0
for _,step in ipairs({'-1:0','1:0','0:-1','0:1'})do
 local n=cells[step]
 n.base=8;n.blocks=true;n.shape={kind='cliff'}
 local rings={[8]={},[12]={}}
 mesh(function(v)
  local x,z=v[1],v[3]
  if n.cx==1 then x=16-x end
  if n.cy==1 then z=16-z end
  if x<8 and z<8 then
   assert(v[2]~=7.75,'short wall extends through the landing')
   if rings[v[2]] then rings[v[2]][string.format('%.4f:%.4f',x,z)]=true end
  end
 end)
 for y,ring in pairs(rings)do
  local size=0
  for _ in pairs(ring)do size=size+1 end
  assert(size==(y==8 and 1 or 5),'split corner at '..step..' height '..y)
 end
 n.base=0;n.blocks=nil;n.shape={kind='water'}
end
cells['1:0'].behavior=0x69
cells['1:0'].base=8
mesh(function(v)
 if v[1]>8 and v[2]==12 and v[3]<8 then
  assert(v[1]>15 and v[3]<1,'rounded the doorway jamb')
 end
end)
