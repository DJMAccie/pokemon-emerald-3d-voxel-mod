-- Native nine-frame art and presentation variants. Variants are baked sheets,
-- so every renderer consuming OwSprites.getDraw sees the same fade and masks.
return function(mod,Actors,Sheets)
 local Pokemon=require('src.core.game3.pokemon')
 local Collision=require('src.core.game3.collision')
 local Dex=require('src.core.game3.dex')
 local cache,nextId={},Actors.base+10000
 local P={}
 P.sheets=Sheets
 local function imageAt(path)
  local bytes=mod:read(path);if not bytes then return end
  local ok,img=pcall(function()return love.graphics.newImage(love.filesystem.newFileData(bytes,path))end)
  if ok then img:setFilter('nearest','nearest');return img end
 end
 local function register(key,image,w,h,rows,anchorX,anchorY)
  if not image then return end
  local iw,ih=image:getDimensions()
  local outW,outH=w,h
  if anchorY then outH=math.max(h,math.ceil(h+16-anchorY));outW=math.max(w,math.ceil(2*math.max(anchorX,w-anchorX)))end
  local c=love.graphics.newCanvas(outW,outH*9)
  love.graphics.push('all');love.graphics.setCanvas(c);love.graphics.clear(0,0,0,0);love.graphics.setColor(1,1,1,1)
  for i,row in ipairs(rows)do
   love.graphics.setScissor(0,(i-1)*outH,outW,outH)
   love.graphics.draw(image,love.graphics.newQuad(0,row*h,w,h,iw,ih),anchorX and outW/2-anchorX or 0,(i-1)*outH+(anchorY and outH-anchorY or 0))
  end
  love.graphics.pop();c:setFilter('nearest','nearest');nextId=nextId+1;Actors.sprite(nextId,c,outW,outH,9,anchorY and 0 or nil);cache[key]=nextId;return nextId
 end
 -- A sheet made from the 3D model (sheets.lua): the world draws `hd`, with two pixels per unit; flat views draw the sprite itself.
 local function fromModel(nat,variant,sheet)
  local key='model:'..nat..':'..variant
  if not cache[key]then
   nextId=nextId+1;cache[key]=nextId
   local spr=Actors.sprite(nextId,sheet.image,sheet.side,sheet.side,9,Sheets.PAD)
   nextId=nextId+1;spr.hd=Actors.sprite(nextId,sheet.hd,sheet.side*2,sheet.side*2,9,Sheets.PAD*2)
  end
  return cache[key]
 end
 -- Nothing to see yet: the sheet is on its way.
 local function blank()
  if not cache.blank then
   nextId=nextId+1;cache.blank=nextId;Actors.sprite(nextId,love.graphics.newCanvas(16,16*9),16,16,9,0)
  end
  return cache.blank
 end
 function P.ready(gid)return gid~=nil and gid~=cache.blank end
 -- `flying`: the sprite for a bird in the sky (wings out, sheets.lua)
 function P.sprite(species,terrain,shiny,flying)
  species=tonumber(species);if not species then return end
  local style=mod.options:get('sprite_style')or'pokemmo'
  local variant=shiny and 'shiny'or'normal'
  local water=terrain=='water' and mod.options:get('water_spawns')=='swimming_sprites'
  local key=species..':'..style..':'..variant..':'..tostring(water)
  local nat=Pokemon.national and Pokemon.national(species)or species
  if style=='pokemmo' and not water then
   local sheet,busy=Sheets.get(nat,shiny,nil,flying)
   if sheet then return fromModel(nat,flying and variant..'-fly'or variant,sheet)elseif busy then return blank()end
  end
  if cache[key]then return cache[key]end
  if water then
   for _,kind in ipairs({'swimming','levitates'})do
    local img=imageAt(("wilds/assets/water_runtime/%s/%03d-%s.png"):format(kind,nat,variant))
    if img then return register(key,img,16,16,{0,1,2,3,3,4,4,5,5})end
   end
  end
  if style=='pokedex' then cache[key]=Actors.front(species);return cache[key]end
  if style=='pokemmo' then
   local img=imageAt(("wilds/assets/hgss/%d-%s-9.png"):format(nat,variant))or imageAt(("wilds/assets/hgss/%d-normal-9.png"):format(nat))
   if img then return register(key,img,32,32,{0,1,2,3,4,5,6,7,8})end
  end
  cache[key]=Actors.front(species);return cache[key]
 end
 local shader
 function P.apply(row,game)
  local gid=P.sprite(row.species,row.terrain,row.shiny);if not gid then return end
  local waterMode=mod.options:get('water_spawns')
  local hidden=row.behavior=='hidden' or row.terrain=='water' and waterMode=='hidden_silhouettes'
  local mask=mod.options:get('wild_silhouettes')
  local silhouette=not row.ambient and (mask=='all' or mask=='undiscovered'and not Dex.isCaught(game.session and game.session.dex,row.species))
  silhouette=silhouette or row.terrain=='water'and waterMode=='silhouettes'
  local alpha=not row.ambient and mod.options:get('sprite_fade')=='faded' and .55 or 1
  local cut=mod.options:get('pokemon_grass_render_mode')=='immersed' and Collision.isGrass and Collision.isGrass(row.cellX,row.cellY)and 5 or 0
  local key=gid..':'..tostring(hidden)..':'..tostring(silhouette)..':'..alpha..':'..cut
  if gid==cache.blank or not (hidden or silhouette)and alpha==1 and cut==0 and Actors.sprites[gid].frameCount==9 then cache[key]=gid end
  if not cache[key]then
   local source=Actors.sprites[gid]
   -- `unit` = pixels per unit of the world
   local function variant(spr,unit)
    local w,h=spr.width,spr.height
    local c=love.graphics.newCanvas(w,h*9)
    love.graphics.push('all')
    -- Front-pic sprites have one frame: repeat it for all nine; a draw error must not leak the push.
    local ok=pcall(function()
     love.graphics.setCanvas(c);love.graphics.clear(0,0,0,0)
     if hidden then
      love.graphics.setColor(.12,.18,.22,.7)
      for i=0,8 do love.graphics.ellipse('fill',w/2,i*h+h-4*unit,6*unit,2.5*unit)end
     else
      if silhouette then
       shader=shader or love.graphics.newShader('vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) { return vec4(color.rgb, Texel(tex, tc).a * color.a); }')
       love.graphics.setShader(shader);love.graphics.setColor(.12,.18,.22,alpha)
      else love.graphics.setColor(1,1,1,alpha)end
      -- the grass hides the feet, not the empty rows under them
      local under=source.hd and spr.groundPadding or 0
      for i=0,8 do
       love.graphics.setScissor(0,i*h,w,h-cut*unit-under)
       love.graphics.draw(spr.image,spr.quads[i]or spr.quads[0],0,i*h)
      end
     end
    end)
    love.graphics.pop()
    if not ok then return end
    c:setFilter('nearest','nearest');nextId=nextId+1
    return Actors.sprite(nextId,c,w,h,9,hidden and 0 or spr.groundPadding,not hidden and spr.frameCount==9 and spr.groundPaddingByFrame or nil),nextId
   end
   local made,id=variant(source,1)
   if made and source.hd then made.hd=variant(source.hd,2)end
   cache[key]=id or gid
  end
  row.graphicsId=cache[key]
 end
 return P
end
