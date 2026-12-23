-- The thread of Gen3FieldModels: reads the pack of one Pokemon and turns it into data for the graphics card.
require('love.filesystem')
require('love.image')
require('love.data')
require('love.timer')
local ffi=require('ffi')
local HOME='mods/emerald_3d_voxel_mod/'
local jobs,made=love.thread.getChannel('e3d_field_jobs'),love.thread.getChannel('e3d_field_made')
local Cache=require('mods.emerald_3d_voxel_mod.models.lib.cache')
local Bake=assert(love.filesystem.load(HOME..'lib/Gen3FieldBake.lua'))()

local function bytes(nat,variant,base)
 if nat>251 then
  local own=variant=='shiny'and love.filesystem.read(HOME..('colosseum/shiny/%03d.dsm'):format(nat))
  if own then return own,true end
  return (love.filesystem.read(HOME..('colosseum/normal/%03d.dsm'):format(nat)))
 end
 Cache.bind({game=true,storage={readBytes=function(_,_,key)return (love.filesystem.read(base..'/'..key..'.bin'))end}})
 return Cache.read(nat,variant),true
end
local function data(pointer,size)
 local out=love.data.newByteData(size);ffi.copy(out:getFFIPointer(),pointer,size);return out
end
local function picture(w,h,format,pointer,size)
 local out=love.image.newImageData(w,h,format);ffi.copy(out:getFFIPointer(),pointer,size);return out
end
while true do
 local job=jobs:demand()
 if not job then break end
 local ok,out=pcall(function()
  local pack,own=bytes(job.nat,job.variant,job.base)
  local b=Bake.bake(assert(pack,'no model'),job.clip,job.dive,not own and job.shiny or nil)
  local low,top,sum=math.huge,-math.huge,0
  local under,middle={},math.huge
  for i,y in ipairs(b.lows)do
   low=math.min(low,y);top=math.max(top,y);sum=sum+y
   under[i]=y-b.middles[i];middle=math.min(middle,b.middles[i])
  end
  table.sort(under)
  -- rest: the ground for a body whose tail or claw goes deeper for a moment
  local rest=math.max(low,middle+under[math.ceil(#under/2)])
  return {name=job.name,rows=b.rows,time=b.time,low=low,rest=rest,top=top,mean=sum/#b.lows,box=b.bounds,seat=b.seat,bright=b.bright,vertices=b.vertices,
   pose=picture(b.width,b.rows,'rgba32f',b.pose,b.width*b.rows*16),paint=picture(b.paintWidth,b.paintHeight,'rgba8',b.paint,b.paintWidth*b.paintHeight*4),
   mesh=data(b.mesh,b.vertices*20),index=data(b.index,b.indices*2),bytes=b.width*b.rows*16+b.paintWidth*b.paintHeight*4+b.vertices*20+b.indices*2}
 end)
 made:push(ok and out or {name=job.name,why=tostring(out)})
 out=nil;collectgarbage()
end
