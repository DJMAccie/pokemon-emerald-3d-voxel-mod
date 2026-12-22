-- The player's back picture ends at the waist. Draws it on the 3D picture (not cut at the old 240 pixels) with the
-- lower body of data/trainer_bodies.lua under it; a back picture without one rests on the screen edge.
local V=...
local M={}
local art,images=V.data('trainer_bodies'),{}
local W=art.w
local GROUND=105 -- the feet, in pixels under the top of the old back picture
local SHADE={{0,0,0,.28},rx=25,ry=3.5}

-- One picture per gender: the frames under each other.
local function body(gender)
 local frames=art[gender]
 if not frames or images[gender] then return images[gender] end
 local H=frames.h
 local data=love.image.newImageData(W,H*(#frames+1))
 local rgb={}
 for k,hex in pairs(art.pal) do local n=tonumber(hex,16);rgb[k]={math.floor(n/65536)/255,math.floor(n/256)%256/255,n%256/255} end
 for f=0,#frames do for y,row in ipairs(frames[f]) do for x=1,#row do
  local c=rgb[row:sub(x,x)]
  if c then data:setPixel(x-1,f*H+y-1,c[1],c[2],c[3],1) end
 end end end
 local image=love.graphics.newImage(data);image:setFilter('nearest','nearest')
 images[gender]={image=image,quads={}}
 for f=0,#frames do images[gender].quads[f]=love.graphics.newQuad(0,f*H,W,H,W,H*(#frames+1)) end
 return images[gender]
end

-- Run the 2D battle drawing; its back pictures go to `canvas`, which shows vw x vh of the same pixels.
function M.draw(player,canvas,vw,vh,original,...)
 if not (player and player.visible and canvas) or player.fronts then return pcall(original,...) end
 local G,Pic=love.graphics,require('src.core.game3.trainer_pic')
 local draw,k=G.draw,canvas:getWidth()/vw
 local mx,my=(vw-240)/2,(vh-160)/2
 G.draw=function(image,quad,x,y,...)
  local gender
  for g,e in pairs(Pic._back or {}) do if e.image==image then gender=g end end
  if not gender then return draw(image,quad,x,y,...) end
  local under,ox=body(gender),player.ox or 0
  -- walk in from and out past the real screen edge
  x=x+ox*(ox<0 and math.max(1,(112+mx)/120) or math.max(1,(192+mx)/240))-ox
  G.push('all');G.origin();G.setScissor();G.setCanvas(canvas);G.scale(k);G.translate(mx,my)
  if under then
   y=y+GROUND-64-art[gender].h
   local _,fy=quad:getViewport();local f=fy/64
   G.setColor(SHADE[1]);G.ellipse('fill',x+(art[gender].feet[f] or 32),y+62+art[gender].h,SHADE.rx,SHADE.ry);G.setColor(1,1,1,1)
   if under.quads[f] then draw(under.image,under.quads[f],x,y+64) end
  else y=160+my-64 end
  draw(image,quad,x,y)
  G.pop()
 end
 local ok,err=pcall(original,...)
 G.draw=draw
 return ok,err
end
-- The black bars that open at the start of a battle, over the full width and height of the world picture.
-- rows = the engine's two window rows (0-160); returns the two edges in world units
function M.bars(vh,rows)
 local s=vh/160
 return math.max(0,rows[1]*s),math.min(vh,rows[2]*s)
end
-- The same edges in the rows of the 240 x 160 picture in the middle.
function M.inner(vh,rows)
 local top,bottom=M.bars(vh,rows)
 local my=(vh-160)/2
 return {math.max(0,top-my),math.min(160,bottom-my)}
end
function M.drawBars(canvas,vw,vh,rows)
 if not (rows and canvas) then return end
 local G=love.graphics
 local top,bottom=M.bars(vh,rows)
 G.push('all');G.origin();G.setScissor();G.setShader();G.setBlendMode('alpha');G.setCanvas(canvas);G.scale(canvas:getWidth()/vw)
 G.setColor(0,0,0,1);G.rectangle('fill',0,0,vw,top);G.rectangle('fill',0,bottom,vw,vh-bottom)
 G.pop()
end
return M
