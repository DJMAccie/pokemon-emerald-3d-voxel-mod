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
local function mesh()
 local lid,foot={},{}
 B.append(c,cells,function(p,t)
  for i,v in ipairs(p)do
   assert(t[i][1]>=0 and t[i][1]<=1 and t[i][2]>=0 and t[i][2]<=1,'UV escaped tile')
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
