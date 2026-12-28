-- Gen3Friends
-- Friends who play near you and walk in your world (src/link3d/Friends.lua of the app; the engine alone has none). This gives them what only the
-- mod has: the Pokemon behind them, the Pokemon that carries them over the water, and in 3D the names, also of the others in a link room.
local V=...
local M={
 HEAD=26, -- world units from the feet to the name
 FAR=22*16, -- a name further away than this is not drawn
}
local R=V.require('Voxel3D')
local Figures=V.require('Gen3Figures')
local Objects=require('src.core.game3.objects')
local Player=require('src.core.game3.player')

-- Puts the friend of row r on his Pokemon (row p), like the player in Gen3SurfMount. False = the blob of the game: in 2D, or no picture yet.
local function mount(friend,r,p)
 local view=V.require('Gen3Integration')
 if not view.active then return false end
 local Surf=V.require('Gen3SurfMount')
 p.species,p.shiny,p.carries=friend.mon,friend.shiny==true,true
 local m=Surf.sprite(p);if not m then return false end
 local seat,pull,back=Surf.seat(m,p,view.worldDirection(r.facing,-(view.level>=6 and view.yaw or 0)),p.raiseY)
 local share=friend.hop and friend.len and friend.t/friend.len or 1
 p.graphicsId,p.scale,p.pull=m.gid,m.scale,pull
 r.raiseY,r.setBack=r.raiseY-seat*share,back and back*share
 return true
end

local tags,shown={},{}
-- The names, on the finished picture of the 3D world. vw, vh: the size of the 2D view, so they are as big as in 2D.
function M.names(canvas,vw,vh)
 local Tags=require('src.ui.game3.link_tags')
 local src=Tags.sources();if not src then return 0 end
 local width,height=R.size()
 local n=0
 for i=1,Figures.count()do
  local f=Figures.get(i);local id=f.eo and f.eo.virtualId
  local m=id and src.byVobj[id] and f.made and f.model
  if m and math.abs(f.x-(Player.px or 0))+math.abs(f.z-(Player.py or 0))<M.FAR then
   local h=M.HEAD
   local x,y=R.project(m[2]*h+m[4],m[6]*h+m[8],m[10]*h+m[12])
   if x and x>0 and y>0 and x<width and y<height+16 then
    n=n+1
    local a=tags[n];if not a then a={kind='npc'};tags[n]=a end
    a.eventObject,a.x,a.y=f.eo,x*vw/width-8,y*vh/height+16 -- the engine writes 16 above y when it does not know the sprite
    shown[n]=a
   end
  end
 end
 for i=#shown,n+1,-1 do shown[i]=nil end
 if n==0 then return 0 end
 love.graphics.push('all')
 love.graphics.setCanvas(canvas);love.graphics.origin();love.graphics.setShader();love.graphics.setScissor();love.graphics.setBlendMode('alpha')
 love.graphics.scale(canvas:getWidth()/vw,canvas:getHeight()/vh)
 pcall(Tags.draw,shown,nil,0,0,vw,vh)
 love.graphics.pop()
 return n
end

function M.install()
 local ok,Friends=pcall(require,'src.link3d.Friends')
 if not ok then return function()end end
 local ex=V.mod.exports
 Friends.sprite=function(species,shiny)return ex.resolveGen3Sprite and ex.resolveGen3Sprite(species,nil,shiny)end
 Friends.lead=function(game)return ex.getActiveFollowerMon and ex.getActiveFollowerMon(game)end
 Friends.mount=mount
 return function()Friends.sprite,Friends.lead,Friends.mount=nil,nil,nil end
end
return M
