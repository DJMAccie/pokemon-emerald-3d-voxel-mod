-- Makes mod/assets/worldfill: what lies between and around the outdoor maps (Fly, and the view past a map's edge).
-- Computed from the player-visible maps only: every empty cell takes the kind (forest, rock, sea) of the nearest map edge.
--   EM_DRIVER=$PWD/tools/drivers/em_worldfill_driver.lua tools/qa_tryp.sh "Gen3FlyGround.lua" <abs out> "-" 4 0 0
-- Writes fill.bin and placements.lua to <out>, and kinds.png (dark = map, green = forest, brown = rock, blue = sea).
return function(game)
 local U=dofile('tests/drivers/util.lua');local dir=assert(os.getenv('SHOT_DIR'))
 assert(love.filesystem.getIdentity():match('^pokemon%-love2d%-rseqa'),'refusing a non-QA identity')
 game:_handleBootAction({action='new_game',name='MAY',gender=1,start={map='EM_LITTLEROOT_TOWN',x=10,y=10,facing='down'}});U.wait(90)
 local V=assert((game.mods and game.mods.exports or {}).emerald_3d_voxel_mod,'mod not loaded').lib
 local Map=require('src.core.game3.map');local Coll=require('src.core.game3.collision')
 local Shapes,Pairs=V.require('Gen3TileShape'),V.require('Gen3Tilesets');local TP=require('src.import.gba.versions').TILESET_PAIRS
 local beh=require('src.core.game3.scripting.interaction_scripts').behaviors
 local floor,min,max=math.floor,math.min,math.max
 local LAND,MARGIN=26,34                                  -- cells of land around the outermost maps; room around it for the sea
 local TREE={0x1D4,0x1D5,0x1DC,0x1DD};local ROCK=0x71      -- the two-by-two tree and the rock top of the shared outdoor tileset
 local all=game.data.maps;local list,at={},{}
 local function put(id,ox,oy,overlay)
  local def=all[id];local L=def and Map.ensureMidLayout(game,id,def);if not L then print('[fill] no layout',id);return end
  local m={id=id,def=def,L=L,ox=ox,oy=oy,w=L.width,h=L.height,overlay=overlay};list[#list+1]=m;at[id]=m
 end
 put('EM_LITTLEROOT_TOWN',0,0)
 for _,e in ipairs(Map.computeWorld(all,'EM_LITTLEROOT_TOWN',99,nil,nil,function(id,def)Map.ensureMidLayout(game,id,def)end))do put(e.id,e.ox,e.oy) end
 -- maps that no connection reaches: Sootopolis in the crater of Route 126, the tower north of its route, the Frontier in the open sea
 local placed={}
 local function place(id,ox,oy,overlay)put(id,ox,oy,overlay);placed[#placed+1]=at[id] end
 local r126,r131,soo,sky=at.EM_ROUTE126,at.EM_ROUTE131,all.EM_SOOTOPOLIS_CITY,all.EM_SKY_PILLAR_OUTSIDE
 local sl,kl=Map.ensureMidLayout(game,'EM_SOOTOPOLIS_CITY',soo),Map.ensureMidLayout(game,'EM_SKY_PILLAR_OUTSIDE',sky)
 place('EM_SOOTOPOLIS_CITY',r126.ox+floor((r126.w-sl.width)/2),r126.oy+floor((r126.h-sl.height)/2),true)
 place('EM_SKY_PILLAR_OUTSIDE',r131.ox+floor((r131.w-kl.width)/2),r131.oy-kl.height)
 local west=Map.ensureMidLayout(game,'EM_BATTLE_FRONTIER_OUTSIDE_WEST',all.EM_BATTLE_FRONTIER_OUTSIDE_WEST)
 local fx,fy=r131.ox+r131.w,r131.oy+r131.h+40
 place('EM_BATTLE_FRONTIER_OUTSIDE_WEST',fx,fy);place('EM_BATTLE_FRONTIER_OUTSIDE_EAST',fx+west.width,fy)
 local x0,y0,x1,y1=1e9,1e9,-1e9,-1e9
 for _,m in ipairs(list)do print(('[fill map] %s %d %d %dx%d %s'):format(m.id,m.ox,m.oy,m.w,m.h,tostring(m.L.pair)))
  x0,y0,x1,y1=min(x0,m.ox),min(y0,m.oy),max(x1,m.ox+m.w),max(y1,m.oy+m.h) end
 x0,y0,x1,y1=x0-MARGIN,y0-MARGIN,x1+MARGIN,y1+MARGIN;local W,H=x1-x0,y1-y0
 local function shape(pair,mid)
  local ok,k=pcall(function()local s=Pairs.resolve(pair,TP);return Shapes.of(s.primary,s.secondary,mid,(beh[pair] or {})[mid]).kind end)
  return mid>=0x68 and mid<=0x80 and 'cliff' or ok and k or nil   -- 0x68-0x80: the mountain of the shared outdoor tileset
 end
 local function border(m)                                   -- what the game itself repeats around this map
  local n={forest=0,rock=0,sea=0}
  for _,mid in ipairs(m.L.borderMids or {})do local k=shape(m.L.pair,mid)
   if k=='tree' then n.forest=n.forest+1 elseif k=='cliff' then n.rock=n.rock+1 elseif k=='water' then n.sea=n.sea+1 end end
  local wood=0;for _,mid in ipairs(m.L.borderMids or {})do if mid==198 or mid==199 then wood=wood+1 end end -- closed wood
  if (n.forest==4 or wood==4) and m.L.borderWidth==2 and m.L.borderHeight==2 then m.tree=m.L.borderMids end   -- the tree of this region
  return n.sea>0 and 'sea' or n.rock>n.forest and 'rock' or 'forest'
 end
 local D,S,map={},{},{};for i=1,W*H do D[i]=1e9 end
 local seeds={}
 for _,m in ipairs(list)do if not m.overlay then local other=border(m);m.border=other
  for y=0,m.h-1 do for x=0,m.w-1 do local i=(y+m.oy-y0)*W+x+m.ox-x0+1;map[i]=true
   if x==0 or y==0 or x==m.w-1 or y==m.h-1 then
    local k=shape(m.L.pair,m.L:midAt(x,y));local kind=other
    if Coll.isSurfable(Coll.behaviorOn(m.def,x,y)) or k=='water' then kind='sea' elseif k=='tree' then kind='forest' elseif k=='cliff' then kind='rock' end
    seeds[#seeds+1]={kind=kind,m=m};S[i]=#seeds;D[i]=0
   end end end
 end end
 local function relax(i,j,c)if D[j]+c<D[i] then D[i]=D[j]+c;S[i]=S[j] end end
 for _=1,2 do
  for y=0,H-1 do for x=0,W-1 do local i=y*W+x+1
   if x>0 then relax(i,i-1,1) end;if y>0 then relax(i,i-W,1);if x>0 then relax(i,i-W-1,1.41) end;if x<W-1 then relax(i,i-W+1,1.41) end end end end
  for y=H-1,0,-1 do for x=W-1,0,-1 do local i=y*W+x+1
   if x<W-1 then relax(i,i+1,1) end;if y<H-1 then relax(i,i+W,1);if x>0 then relax(i,i+W-1,1.41) end;if x<W-1 then relax(i,i+W+1,1.41) end end end end
 end
 -- per cell the kind that most of its neighbourhood has: no one-cell bays or lone trees far from a map
 local CODE,NAME={sea=1,forest=2,rock=3},{'sea','forest','rock'};local K={}
 for i=1,W*H do local s=seeds[S[i]];K[i]=D[i]>LAND and 1 or CODE[s.kind] end
 for pass=1,3 do local N={};local r=4
  for y=0,H-1 do for x=0,W-1 do local i=y*W+x+1;local n={0,0,0}
   if map[i] or D[i]<=1.5 and K[i]==1 then N[i]=K[i] else
    for v=max(0,y-r),min(H-1,y+r)do for u=max(0,x-r),min(W-1,x+r)do local k=K[v*W+u+1];n[k]=n[k]+1 end end
    N[i]=D[i]>1.5 and n[1]>=n[2]+n[3] and 1 or (n[2]>=n[3] and 2 or 3)
   end end end;K=N end
 -- water that the open sea does not reach is land, unless it is as large as a bay
 local seen={}
 for start=1,W*H do if K[start]==1 and not map[start] and not seen[start] then
  local q,n,open={start},1,false;seen[start]=true;local a=1
  while q[a] do local i=q[a];a=a+1;local x,y=(i-1)%W,floor((i-1)/W);if x==0 or y==0 or x==W-1 or y==H-1 then open=true end
   for _,j in ipairs({x>0 and i-1 or 0,x<W-1 and i+1 or 0,y>0 and i-W or 0,y<H-1 and i+W or 0})do
    if j>0 and K[j]==1 and not map[j] and not seen[j] then seen[j]=true;q[#q+1]=j end end end
  if not open and #q<900 then for _,i in ipairs(q)do local k=CODE[seeds[S[i]].kind];K[i]=k==1 and 2 or k end end
 end end
 -- a small wood in the rock, or a small rock in the wood, becomes like its surroundings
 seen={}
 for start=1,W*H do local kind=K[start];if kind>1 and not map[start] and not seen[start] then
  local q,other={start},false;seen[start]=true;local a=1
  while q[a] do local i=q[a];a=a+1;local x,y=(i-1)%W,floor((i-1)/W)
   for _,j in ipairs({x>0 and i-1 or 0,x<W-1 and i+1 or 0,y>0 and i-W or 0,y<H-1 and i+W or 0})do if j>0 and not map[j] then
    if K[j]==5-kind then other=true elseif K[j]==kind and not seen[j] then seen[j]=true;q[#q+1]=j end end end end
  if other and #q<80 then for _,i in ipairs(q)do K[i]=5-kind end end
 end end
 local names,index,cells,count={},{},{},{0,0,0}
 local img=love.image.newImageData(W,H);local COL={{.16,.4,.75},{.13,.5,.22},{.55,.42,.28}}
 for y=0,H-1 do for x=0,W-1 do local i=y*W+x+1;local c=0
  if not map[i] then local k=K[i];count[k]=count[k]+1
   img:setPixel(x,y,COL[k][1],COL[k][2],COL[k][3],1)
   if k>1 then local pair=seeds[S[i]].m.L.pair;if not tostring(pair):match('^general__') then pair='general__petalburg' end
    if not index[pair] then names[#names+1]=pair;index[pair]=#names end
    local m=seeds[S[i]].m;local wx,wy=x+x0-m.ox,y+y0-m.oy
    c=index[pair]*1024+(k==3 and ROCK or (pair==m.L.pair and m.tree or TREE)[(wy%2)*2+wx%2+1])
   end
  else img:setPixel(x,y,.08,.08,.1,1) end
  cells[i]=string.char(c%256,floor(c/256)) end end
 local head={love.data.pack('string','<HhhHHH',1,x0,y0,W,H,#names)};for _,n in ipairs(names)do head[#head+1]=string.char(#n)..n end
 local bin='WFIL'..table.concat(head)..love.data.compress('string','zlib',table.concat(cells),9)
 local function save(name,s)local f=assert(io.open(dir..'/'..name,'wb'));f:write(s);f:close() end
 save('fill.bin',bin);save('kinds.png',img:encode('png'):getString())
 local out={'-- maps no connection reaches, where the flight shows them (cells, Littleroot frame); overlay = laid only when flown to.',
  '-- Made by tools/drivers/em_worldfill_driver.lua.','return {'}
 for _,m in ipairs(placed)do out[#out+1]=(' %s={ox=%d,oy=%d,w=%d,h=%d%s},'):format(m.id,m.ox,m.oy,m.w,m.h,m.overlay and ',overlay=true' or '') end
 out[#out+1]='}';save('placements.lua',table.concat(out,'\n')..'\n')
 print(('[fill] %dx%d at (%d,%d), %d pairs, sea %d forest %d rock %d, %d bytes'):format(W,H,x0,y0,#names,count[1],count[2],count[3],#bin))
 print('[EM QA] done');love.event.quit()
end
