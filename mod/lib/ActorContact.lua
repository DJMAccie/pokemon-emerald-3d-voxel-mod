-- A small ground-contact shadow survives wide shadow-map texels and grazing sun angles
local V=...
local R,Shadows=V.require('Voxel3D'),V.require('Shadows')
local M={}
local mesh,image
local function ready()
 if not image then
  local data=love.image.newImageData(16,16)
  for y=0,15 do for x=0,15 do
   local d=((x-7.5)/8)^2+((y-7.5)/8)^2
   data:setPixel(x,y,.03,.035,.04,math.max(0,1-d)^2*.3)
  end end
  image=love.graphics.newImage(data);image:setFilter('linear','linear');data:release()
  mesh=R.newMesh({{-1,0,-1,0,0,1},{1,0,-1,1,0,1},{1,0,1,1,1,1},{-1,0,1,0,1,1}},{1,2,3,1,3,4})
 end
 return mesh
end
local function spot(x,z,ground,lift,width)
 lift=math.max(0,lift or 0);if lift>=16 then return end
 local radius=math.max(1.5,math.min(5,(width or 16)*.23))*(1-lift/24)
 love.graphics.setColor(1,1,1,1-lift/16)
 R.draw(mesh,image,{radius,0,0,x, 0,1,0,(ground or 0)+.08, 0,0,radius*.7,z, 0,0,0,1})
end
local x1,z1,ground1,lift1,width1
local function one()spot(x1,z1,ground1,lift1,width1)end
function M.draw(x,z,ground,lift,width)
 if (lift or 0)>=16 or not Shadows.enabled() or not ready() then return end
 x1,z1,ground1,lift1,width1=x,z,ground,lift,width
 R.withEffect('alpha',one)
end
-- Many at once: one change of shader and blend mode for them all. `paint` calls M.spot for each.
M.spot=spot
function M.many(paint)if Shadows.enabled() and ready() then R.withEffect('alpha',paint)end end
-- The same for a list of figures, see Gen3Figures.
local list,count
local function all()
 for i=1,count do local f=list[i];spot(f.x+8,f.contactZ,f.floor,f.rise,f.wide)end
end
function M.batch(figures,n)
 if n==0 then return end
 list,count=figures,n
 M.many(all)
end
return M
