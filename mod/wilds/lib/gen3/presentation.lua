-- Native nine-frame art and presentation variants. Variants are baked sheets,
-- so every renderer consuming OwSprites.getDraw sees the same fade and masks.
return function(mod,Actors,Sheets)
 local Pokemon=require('src.core.game3.pokemon')
 local Collision=require('src.core.game3.collision')
 local Map=require('src.core.game3.map')
 local Dex=require('src.core.game3.dex')
 local cache,nextId={},Actors.base+10000
 local P={}
 P.sheets=Sheets
 -- Who does not swim: it flies or floats over the water, or walks on it (Surskit). By National Dex number.
 local OVER_WATER={}
 for _,nat in ipairs({6,12,15,17,18,22,41,42,49,50,51,63,92,93,109,110,142,144,145,146,149,164,165,166,169,187,189,193,198,200,201,207,227,
  249,250,251,267,269,277,278,279,284,291,292,313,314,330,333,334,337,338,343,344,351,353,355,358,362,373,374,375,380,381,384,385})do OVER_WATER[nat]=5 end
 OVER_WATER[283]=0
 -- The part of a swimmer that is under the surface: less for who lies flat or keeps its head low.
 local SUNK={[79]=.1,[86]=.1,[87]=.1,[118]=.1,[129]=.1,[171]=.1,[382]=.15}
 -- A nine-row sprite (one pixel per unit of the world, for flat views) with the copy `hd` that the world draws: `n` pixels
 -- per unit, 2 unless it is an icon. `high` = the height of the body in units.
 local function pair(image,hd,pad,high,n)
  n=n or 2
  local function sprite(c,k)
   nextId=nextId+1;local w,h=c:getDimensions();return Actors.sprite(nextId,c,w,h/9,9,pad*k),nextId
  end
  local spr,id=sprite(image,1);spr.high=high
  spr.hd=sprite(hd,n);spr.hd.unit=1/n
  return id
 end
 -- Draw nine rows of w x h pixels with paint(row, its top); nil when it fails.
 local function nine(w,h,paint)
  local c=love.graphics.newCanvas(w,h*9);c:setFilter('nearest','nearest')
  love.graphics.push('all')
  local ok=pcall(function()
   love.graphics.reset();love.graphics.setCanvas(c);love.graphics.clear(0,0,0,0)
   for i=0,8 do love.graphics.setScissor(0,i*h,w,h);paint(i,i*h)end
  end)
  love.graphics.pop()
  return ok and c or nil
 end
 -- What the 3D world shows instead of a sprite (lib/Gen3FieldModels), by graphics id: see Sheets.model, and
 -- `sunk` = the part under the water, `raise` = units above it, `cut` = units that the grass hides, `hovers` = the
 -- wings stay above the ground.
 local bodies,blanks={},{}
 local function body(gid,from,more)
  if bodies[gid]or not from then return end
  local b={};for k,v in pairs(from)do b[k]=v end;for k,v in pairs(more or{})do b[k]=v end
  b.hovers=OVER_WATER[b.nat]~=nil
  bodies[gid]=b
 end
 -- The people and things of Emerald that are Pokemon: graphics id = National Dex number (Gen3Legends has the legends).
 local EVENTS={[95]=288,[96]=288,[98]=263,[203]=300,[208]=263,[209]=25,[210]=184,[211]=278,[214]=298,[220]=261,[225]=281,[226]=356,[228]=185}
 function P.model(gid)
  if EVENTS[gid]then body(gid,Sheets.model(EVENTS[gid]))end
  return bodies[gid]
 end
 -- The sprite of the mod made from the 3D model (sheets.lua); nil,true while it is on its way.
 local function fromModel(nat,shiny,flying)
  local sheet,busy=Sheets.get(nat,shiny,nil,flying);if not sheet then return nil,busy end
  cache[sheet]=cache[sheet]or pair(sheet.image,sheet.hd,Sheets.PAD,sheet.high)
  body(cache[sheet],Sheets.model(nat,shiny,flying))
  return cache[sheet]
 end
 -- No 3D model (no Stadium 2 or Colosseum): the icon of the Pokemon menu, as large as the Pokemon is.
 local FRAME={[0]=0,0,0,1,0,1,0,1,0}
 local function fromIcon(species,nat)
  local key='icon:'..species;if cache[key]~=nil then return cache[key]end
  cache[key]=false
  local icon=Pokemon.icon and Pokemon.icon(species);if not icon then return false end
  local w,h=icon.w,icon.h
  local function at(i)return icon.quads[FRAME[i]]or icon.quads[0]end
  local plain=nine(w,h,function(i,y)love.graphics.draw(icon.image,at(i),0,y)end);if not plain then return false end
  local data=plain:newImageData();plain:release()
  local l,r,top,feet=w,0,h,0
  for y=0,h*4-1 do for x=0,w-1 do
   local _,_,_,a=data:getPixel(x,y)
   if a>.5 then local row=y%h;l,r,top,feet=math.min(l,x),math.max(r,x+1),math.min(top,row),math.max(feet,row+1)end
  end end
  data:release();if r<=l then return false end
  -- The world draws the pixels of the icon themselves, larger or smaller, so that they stay square.
  local k=math.max(.45,Sheets.span(nat)/math.max(r-l,feet-top)) -- units per pixel of the icon
  local function bake(z)
   local side=math.ceil(w*z)
   return nine(side,side,function(i,y)love.graphics.draw(icon.image,at(i),math.floor((w-l-r)/2*z),y+side-feet*z,0,z,z)end)
  end
  local image,hd=bake(k),bake(1)
  if image and hd then cache[key]=pair(image,hd,0,(feet-top)*k,1/k)end
  return cache[key]
 end
 -- The same Pokemon in the water (the body sinks, with a light line where it meets the surface) or above it.
 local foam
 local function wet(nat,lift)return lift and{raise=lift}or{sunk=SUNK[nat]or .3}end
 local function overWater(nat,gid,lift)
  local key='water:'..gid;if cache[key]then return cache[key]end
  local land=Actors.sprites[gid];local pad=land.groundPadding
  local sink=lift and-lift or math.max(2,math.floor((land.high or 16)*(SUNK[nat]or .3)+.5))
  local n=1/land.hd.unit
  foam=foam or love.graphics.newShader('vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) { return vec4(color.rgb, step(.5, Texel(tex, tc).a)); }')
  local function bake(spr,unit)
   local line=math.max(1,math.floor(unit+.5)) -- pixels of the light line
   local down=math.floor((pad+sink)*unit+.5);local w,h=spr.width,spr.height+math.max(0,-down)
   return nine(w,h,function(i,y)
    local top=y+h-spr.height+down
    if lift then love.graphics.draw(spr.image,spr.quads[i],0,top);return end
    love.graphics.setScissor(0,y,w,h-line);love.graphics.draw(spr.image,spr.quads[i],0,top)
    love.graphics.setScissor(0,y+h-line,w,line);love.graphics.setShader(foam);love.graphics.setColor(.87,.95,1)
    for x=-line,line,line do love.graphics.draw(spr.image,spr.quads[i],x,top)end
    love.graphics.setShader();love.graphics.setColor(1,1,1)
   end)
  end
  local image,hd=bake(land,1),bake(land.hd,n)
  if not (image and hd)then return gid end
  cache[key]=pair(image,hd,0,nil,n);body(cache[key],bodies[gid],wet(nat,lift));return cache[key]
 end
 -- Nothing to see yet: the sheet is on its way. One id for every look, because the model can be ready before it.
 local function blank(key)
  key='blank:'..(key or'')
  if not cache[key]then
   nextId=nextId+1;cache[key]=nextId;blanks[nextId]=true;Actors.sprite(nextId,love.graphics.newCanvas(16,16*9),16,16,9,0)
  end
  return cache[key]
 end
 function P.ready(gid)return gid~=nil and not blanks[gid]end
 -- Does this Pokemon show the sheet with its wings out when it is over water?
 function P.flies(nat)return OVER_WATER[nat]~=nil end
 -- `flying`: the sprite for a bird in the sky (wings out, sheets.lua)
 function P.sprite(species,terrain,shiny,flying)
  species=tonumber(species);if not species then return end
  local def=Map.currentDef and Map.currentDef()
  local underwater=def~=nil and tonumber(def.mapType)==5
  local water=terrain=='water' and not underwater and mod.options:get('water_spawns')=='swimming_sprites'
  local nat=Pokemon.national and Pokemon.national(species)or species
  local lift=water and OVER_WATER[nat]
  local gid,busy=fromModel(nat,shiny,flying or lift)
  if not gid then
   if busy then
    local from=Sheets.model(nat,shiny,flying or lift);if not from then return blank()end
    gid=blank(from.name..(water and lift or water and'wet'or''));body(gid,from,water and wet(nat,lift));return gid
   end
   gid=fromIcon(species,nat)
  end
  if not gid then return Actors.front(species)end
  return water and overWater(nat,gid,lift)or gid
 end
 -- Where the player sits on a Pokemon in the water, measured in its sprite. `back`: the height of the middle of the body
 -- above the surface in the side view, without a fin or a spike that stands up from it. `deep`: how much higher that
 -- same place is in the view from the front or the back, where the sheet shows the length of the body as height
 -- (sheets.lua draws the model from 22 degrees above). `neck`: how far the head rises above the back.
 local seats={}
 local function seat(gid)
  if seats[gid]~=nil then return seats[gid]or nil end
  seats[gid]=false
  local spr=Actors.sprites[gid];local w,h=spr.width,spr.height
  local function tops(row)
   local ok,data=pcall(function()return spr.image:newImageData(1,1,0,row*h,w,h)end);if not ok or not data then return end
   local top,l,r={},w,0
   for x=0,w-1 do for y=0,h-1 do
    local _,_,_,a=data:getPixel(x,y)
    if a>.5 then top[x]=h-y;l,r=math.min(l,x),math.max(r,x+1);break end
   end end
   data:release();if r>l then return top,l,r end
  end
  local side,l,r=tops(2);if not side then return end
  local third=(r-l)/3
  local mid,head={},0
  for x=math.floor(l+third),math.ceil(r-third)-1 do mid[#mid+1]=side[x]or 0 end
  for x=l,math.ceil(l+third)-1 do head=math.max(head,side[x]or 0)end -- the side view looks to the left
  table.sort(mid);local back=mid[math.max(1,math.ceil(#mid*.35))]or 0
  local _,fl,fr=tops(0)
  local wide=fl and fr-fl or r-l
  seats[gid]={back=back,deep=math.max(0,math.min(14,(r-l-wide)/2*math.sin(math.rad(22)))),neck=math.max(0,head-back)}
  return seats[gid]
 end
 -- The Pokemon that carries the player over the water (lib/Gen3SurfMount): its sprite in the water whatever the option
 -- `water_spawns` says, where the player sits on it (see `seat`), and its longest side. nil,true while it is on its way.
 function P.mount(species,shiny)
  species=tonumber(species);if not species then return end
  local nat=Pokemon.national and Pokemon.national(species)or species
  local lift=OVER_WATER[nat]
  local gid,busy=fromModel(nat,shiny,lift)
  if not gid then
   if busy then return nil,true end
   gid=fromIcon(species,nat)
  end
  if not gid then return end
  local high=Actors.sprites[gid].high or 16
  local sink=lift and-lift or math.max(2,math.floor(high*(SUNK[nat]or .3)+.5))
  local wet=overWater(nat,gid,lift)
  return wet,seat(wet)or{back=math.max(0,high-sink)*.6,deep=0,neck=0},Sheets.span(nat)
 end
 local shader
 function P.apply(row,game,unique)
  row.legendDex=nil
  local gid=P.sprite(row.species,row.terrain,row.shiny);if not gid then return end
  local waterMode=mod.options:get('water_spawns')
  local hidden=row.behavior=='hidden' or row.terrain=='water' and waterMode=='hidden_silhouettes'
  local mask=mod.options:get('wild_silhouettes')
  local silhouette=not row.ambient and (mask=='all' or mask=='undiscovered'and not Dex.isCaught(game.session and game.session.dex,row.species))
  silhouette=silhouette or row.terrain=='water'and waterMode=='silhouettes'
  local alpha=not row.ambient and mod.options:get('sprite_fade')=='faded' and .55 or 1
  local cut=mod.options:get('pokemon_grass_render_mode')=='immersed' and Collision.isGrass and Collision.isGrass(row.cellX,row.cellY)and 5 or 0
  -- Keep the sprite for hidden or faded encounters and as a fallback while a model loads.
  if unique and row.visible and not (row.ambient or row.scenery or row.mon or row.trainer or hidden or silhouette) and alpha==1 then
   local nat=Pokemon.national and Pokemon.national(row.species)
   if nat and unique[nat] then row.legendDex=nat end
  end
  if blanks[gid]and(hidden or silhouette or alpha~=1)then gid=blank()end
  local key=gid..':'..tostring(hidden)..':'..tostring(silhouette)..':'..alpha..':'..cut
  if blanks[gid]or not (hidden or silhouette)and alpha==1 and cut==0 and Actors.sprites[gid].frameCount==9 then cache[key]=gid end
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
   if made and source.hd then
    made.hd=variant(source.hd,1/source.hd.unit)
    if made.hd then made.hd.unit=source.hd.unit end
   end
   cache[key]=id or gid
   if cut>0 and not (hidden or silhouette)and alpha==1 then body(cache[key],bodies[gid],{cut=cut})end
  end
  row.graphicsId=cache[key]
 end
 return P
end
