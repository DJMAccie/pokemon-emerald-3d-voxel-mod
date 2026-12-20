-- Navel Rock. Clearing the camera corridor must keep the stage floor and rear wall.
local clear=dofile('lib/Gen3BattleClear.lua')
local cam={battle=true,center={200,216},yaw=math.pi}
local cells={['12:13']={base=16}}
local floor=clear.ground(cam,cells)
assert(floor==16 and clear.ground({},cells)==nil)
local function block(x,y,kind,base)
 local c={cx=x,cy=y,blocks=true,shape={kind=kind},base=base,ramp={1,2,3,4}}
 c.stageHidden=clear.hits(cam,x*16,y*16,x*16+16,y*16+32)
 clear.lower(c,floor,cam)
 return c
end
for _,kind in ipairs({'cliff','caveWall','rock'})do
 local front=block(13,11,kind,64)
 assert(front.stageHidden and front.blocks and front.base==floor and not front.ramp)
 assert(block(13,11,kind,0).base==0)
 assert(block(13,15,kind,64).base==64)
 assert(block(4,11,kind,64).base==64)
end
assert(block(13,11,'tree',64).base==64)
cam.center={184,296}
for x=9,13 do
 local c=block(x,21,'caveWall',48)
 assert(c.stageHidden and c.base==48)
end
print('Battle floor, sightline and rear wall OK')
