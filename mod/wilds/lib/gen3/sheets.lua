-- The overworld sprites: nine-row sheets made on this computer from the player's own 3D models.
-- The game renders the model here, one row per frame of the game; sheet_worker.lua (a thread) turns the
-- renders into small sprites and saves them in sprites/<version>/ of this mod's save folder.
return function(mod)
 local VERSION='v4' -- another look or another size? Then another version: the old sheets go away.
 local FOLDER='mods/emerald_3d_voxel_mod/sprites/'
 local Sizes=assert((loadstring or load)(assert(mod:read('wilds/lib/gen3/sheet_sizes.lua')),'@wilds/gen3/sheet_sizes'))()
 local SAMPLES=8 -- the same as in sheet_worker.lua
 local PITCH=math.rad(22)
 -- yaw, part of the idle clip, lean, hop: down, up, left standing; then two steps of each
 local TURN,BACK,LEFT=-.22,math.pi-.22,-math.pi/2
 local ROWS={{TURN,0},{BACK,0},{LEFT,0},{TURN,.25,.07,1},{TURN,.75,-.07,0},{BACK,.25,.07,1},{BACK,.75,-.07,0},{LEFT,.25,0,1},{LEFT,.75,0,0}}
 -- Birds that stand in their idle clip get a sheet of their own for the air: the clip to take instead, its
 -- frames with the wings out, up and down, and how far the body leans forward. The rows are the same, so the
 -- standing rows glide and the steps beat the wings. No clip = idle, which only needs the lean (Charizard,
 -- Dragonite, Flygon). Who is not here flies in the idle clip already.
 local FLIGHTS={
  [16]={5,60,52,62,.5},[17]={5,60,52,62,.5},[18]={4,10,12,6,.5},[21]={3,3,5,7,.5},[22]={1,20,16,22,.3},[83]={4,42,46,50,.5},
  [163]={4,34,28,42,.3},[164]={2,64,60,90,.4},[176]={3,72,82,76,.5},[198]={5,68,66,70,.6},[227]={3,6,4,10,.4},
  [276]={6,10,16,22,.6},[277]={7,122,120,124,.6},[178]={7,3,1,5,.6},[334]={5,66,70,56,.2},
  [6]={nil,0,.25,.75,.6},[149]={nil,0,.25,.75,.8},[330]={nil,0,.25,.75,.8},[249]={nil,0,.25,.75,.5},
 }
 -- Snorlax sleeps on its back in the idle clip: the clip and the frames in which it stands, first and second step
 local STANDS={[143]={5,73,61,77}}
 local M={PAD=2,made=0,FLIGHTS=FLIGHTS}
 local sheets={}  -- name -> {image,hd,side} | 'later' | 'busy' | time to ask again
 local missing={} -- names that had no model the last time -> seconds until it asks again; no reason to wait for them
 local queue={}   -- names to make, first one first
 local job        -- the model that is being rendered
 local away=0     -- models that the thread has not sent back yet
 local thread,shinyPacks,broken
 local canvases={}
 local function channel(name)return love.thread.getChannel('e3d_sheets_'..name)end
 local function able()return love and love.thread and love.graphics and love.graphics.newCanvas and mod.exports and mod.exports.models end
 local function half(data,x,w,h)
  local part=love.image.newImageData(w,h);part:paste(data,0,0,x,0,w,h)
  local image=love.graphics.newImage(part);image:setFilter('nearest','nearest');part:release();return image
 end
 local function keep(name,data)
  local side=data:getWidth()/3
  local high=0 -- of the body, in the three standing rows
  for row=0,2 do for y=0,side-high-1 do
   local full=false;for x=side*2,side*3-1 do local _,_,_,a=data:getPixel(x,row*side+y);if a>.5 then full=true;break end end
   if full then high=side-y;break end
  end end
  missing[name]=nil
  sheets[name]={hd=half(data,0,side*2,side*18),image=half(data,side*2,side,side*9),side=side,high=high-M.PAD}
  return sheets[name]
 end
 local function saved(name)
  local ok,bytes=pcall(mod.read,mod,'sprites/'..VERSION..'/'..name..'.png')
  if not ok or type(bytes)~='string' or bytes==''then return end
  local good,data=pcall(function()return love.image.newImageData(love.filesystem.newFileData(bytes,name..'.png'))end)
  if good and data:getWidth()%3==0 and data:getHeight()==data:getWidth()*6 then return keep(name,data)end
 end
 -- #252-386 have shiny models of their own only when the disc gave them
 local function hasShiny(nat)
  if nat<=251 then return true end
  if not shinyPacks then
   shinyPacks={}
   local ok,names=pcall(mod.list,mod,'colosseum/shiny')
   for _,name in ipairs(ok and type(names)=='table'and names or{})do shinyPacks[tonumber(tostring(name):match('^(%d+)'))or 0]=true end
  end
  return shinyPacks[nat]or false
 end
 -- The sheet of one Pokemon; or nil,true while it is being made; or nil when there is no model (yet): it asks again
 -- after 5 to 40 seconds, because the models can still be on their way.
 -- `flying`: the sheet for the air.
 M.soon={} -- whose models lib/Gen3FieldModels makes when it has nothing else to do
 function M.get(nat,shiny,later,flying)
  if not (Sizes[nat]and able())then return end
  if later then M.soon[#M.soon+1]={nat,shiny,flying}end
  local name=('%03d-%s%s'):format(nat,shiny and hasShiny(nat)and'shiny'or'normal',flying and FLIGHTS[nat]and'-fly'or'')
  local sheet=sheets[name]
  if type(sheet)=='table'then return sheet end
  if sheet=='busy'or sheet=='later'and later then return nil,not missing[name]end
  if sheet=='later'then for i,other in ipairs(queue)do if other==name then table.remove(queue,i);break end end
  elseif sheet and love.timer.getTime()<sheet then return end
  if later then sheets[name]='later';queue[#queue+1]=name;return nil,true end
  sheet=saved(name);if sheet then return sheet end
  if broken then sheets[name]=math.huge;return end
  sheets[name]='busy';table.insert(queue,missing[name]and #queue+1 or 1,name)
  return nil,not missing[name]
 end
 -- The same Pokemon as a moving model in the world (lib/Gen3FieldModels): its pack, size, clip and how far it leans forward.
 local models={}
 function M.model(nat,shiny,flying)
  if not Sizes[nat]then return end
  local flight,stand=flying and FLIGHTS[nat],STANDS[nat]
  local variant=shiny and hasShiny(nat)and'shiny'or'normal'
  local name=('%03d-%s%s'):format(nat,variant,flight and'-fly'or'')
  if not models[name]then
   local clip=flight and flight[1]and{anim=flight[1],beat={flight[3],flight[4]}}or not flight and stand and{anim=stand[1],beat={stand[2],stand[4]},least=2}or nil
   models[name]={name=name,nat=nat,variant=variant,scale=Sizes[nat][1],clip=clip,dive=flight and flight[5]}
  end
  return models[name]
 end
 -- The player is somewhere else now: what was asked for `later` is not needed any more.
 function M.forget()
  M.soon={}
  for i=#queue,1,-1 do if sheets[queue[i]]=='later'then sheets[queue[i]]=nil;table.remove(queue,i)end end
 end
 local told={}
 local function again(name,why)
  missing[name]=math.min(40,(missing[name]or 2.5)*2);sheets[name]=love.timer.getTime()+missing[name];shinyPacks=nil
  if why and not told[name]then told[name]=true;print('[sheets] '..name..': '..tostring(why))end
 end
 local function canvasFor(size)
  if canvases.size~=size then
   for _,key in ipairs({'colour','depth'})do if canvases[key]then canvases[key]:release()end end
   canvases={size=size,colour=love.graphics.newCanvas(size,size,{msaa=0}),depth=love.graphics.newCanvas(size,size,{format='depth24',readable=false})}
  end
  return canvases
 end
 local function begin(name)
  local nat,look=tonumber(name:sub(1,3)),name:match('^%d+%-(%a+)')
  local flight=name:sub(-4)=='-fly'and FLIGHTS[nat]
  local models=mod.exports.models
  local ok,inst,why=pcall(models.newInstance,nat,look,{textureFilter='nearest',anisotropy=4,flipY=false,anchorTravel=true})
  if not ok or not inst then again(name,why or inst or'no model');return end
  inst:playContext('idle',true);inst:seekFrame(0);inst:update(0)
  local model=inst:model();local at=models.contextSelector(model,'idle');local clip=at and model.anims[at+1]
  local scale,span=Sizes[nat][1],Sizes[nat][2]
  if flight then
   if flight[1]then inst:play(flight[1],true)
   else local n=clip and clip.frames or 1;flight={nil,0,math.floor(n*flight[3]),math.floor(n*flight[4]),flight[5]}end
   inst:seekFrame(flight[2]);inst:update(0)
   local b=inst:bounds();span=math.max(b.maxX-b.minX,b.maxY-b.minY,b.maxZ-b.minZ)*scale
   local window=math.max(32,math.min(160,math.ceil((span*1.3+12)/8)*8))
   job={name=name,inst=inst,flight=flight,scale=scale,window=window,x=(b.minX+b.maxX)/2,y=(b.minY+b.maxY)/2,z=(b.minZ+b.maxZ)/2,high=0,images={}}
   return
  end
  local stand=STANDS[nat]
  if stand then inst:play(stand[1],true);inst:seekFrame(stand[2]);inst:update(0)end
  local window=math.max(32,math.min(104,math.ceil((span*1.5+20)/8)*8))
  local b=inst:bounds();local x,y,z,high=(b.minX+b.maxX)/2,b.minY,(b.minZ+b.maxZ)/2,(b.maxY-b.minY)*scale
  job={name=name,inst=inst,frames=clip and clip.frames or 1,stand=stand,scale=scale,window=window,x=x,y=y,z=z,high=high,images={}}
 end
 local function render(row)
  local X=mod.exports.models.matrix;local c=canvasFor(job.window*SAMPLES);local h,k=job.window/2,job.scale
  local flight,lean,hop,dive=job.flight,row[3]or 0,row[4]or 0,0
  if flight then -- out, up (the steps with a hop), down
   job.inst:seekFrame(row[2]==0 and flight[2]or row[2]<.5 and flight[3]or flight[4]);lean,hop,dive=0,0,flight[5]
  elseif job.stand then job.inst:seekFrame(job.stand[row[2]==0 and 2 or row[2]<.5 and 3 or 4])
  else job.inst:seekFrame(math.floor(job.frames*row[2]))end
  job.inst:update(0)
  local view=X.lookAt(0,math.sin(PITCH)*100,math.cos(PITCH)*100,0,0,0)
  local model=X.compose(X.translation(0,hop-job.high/2,0),X.rotationZ(lean),X.rotationY(row[1]),X.rotationX(dive),X.scale(k,k,k),X.translation(-job.x,-job.y,-job.z))
  love.graphics.push('all');love.graphics.origin();love.graphics.setScissor()
  love.graphics.setCanvas({c.colour,depthstencil=c.depth});love.graphics.clear(0,0,0,0,true,true);love.graphics.setDepthMode('lequal',true)
  local ok,drawn,why=pcall(job.inst.draw,job.inst,{pass='all',modelMatrix=model,camera={view=view,viewProjection=X.multiply(X.orthographic(-h,h,h,-h,1,200),view)},
   light={direction={-.35,.75,.6},ambient={.62,.62,.62},diffuse={.55,.55,.55}},flipWinding=true,disableCulling=true})
  love.graphics.pop()
  return ok and drawn~=false,why or drawn
 end
 -- Stop the thread and wait for it. A thread that still runs blocks the return to the launcher.
 function M.stop()
  if not thread then return end
  channel('jobs'):clear();channel('jobs'):push(false);thread:wait();thread=nil
 end
 mod.events:on('session.ending',M.stop) -- engine 0.4.20 and later
 local function start()
  if thread then
   if thread:isRunning()then return true end
   broken=true;print('[sheets] the thread stopped: '..tostring(thread:getError()))
   for name,sheet in pairs(sheets)do if type(sheet)~='table'then sheets[name]=nil end end
   queue={};away=0;return false
  end
  thread=love.thread.newThread('mods/emerald_3d_voxel_mod/wilds/lib/gen3/sheet_worker.lua')
  channel('jobs'):clear();channel('made'):clear();thread:start(FOLDER,VERSION)
  -- a thread that still runs keeps the game from closing well
  require('src.core.SessionLifecycle').registerProcessShutdown(M.stop)
  return true
 end
 -- One small piece of work, so that the game stays smooth: call this once per frame.
 function M.step()
  if not able()then return end
  local done=thread and channel('made'):pop()
  if done then
   away=away-1
   if done.sheet then
    keep(done.name,done.sheet);done.sheet:release();M.made=M.made+1
    if M.report then M.report(done.name,done.need)end
   else again(done.name,done.why or'no sheet')end
   return
  end
  if not job then
   local name=queue[1];if not name then return end
   if sheets[name]=='later'then
    sheets[name]='busy';if saved(name)then table.remove(queue,1);return end
   end
   if away<3 and start()then begin(table.remove(queue,1))end
   return
  end
  -- read the row that was drawn in the frame before this one: the graphics card is ready with it by now
  if job.drawn then job.images[#job.images+1]=canvases.colour:newImageData();job.drawn=false end
  local row=ROWS[#job.images+1]
  if row then
   local ok,why=render(row);job.drawn=ok
   if not ok then job.inst:release();again(job.name,why);job=nil end
   return
  end
  job.inst:release();channel('jobs'):push({name=job.name,images=job.images});away=away+1;job=nil
 end
 -- The longest side of a Pokemon in the world, in units
 function M.span(nat)return Sizes[nat]and Sizes[nat][2]or 24 end
 function M.waiting()return #queue+(job and 1 or 0)+away end
 return M
end
