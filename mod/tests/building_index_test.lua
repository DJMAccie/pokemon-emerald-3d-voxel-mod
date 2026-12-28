-- data/buildings/index.lua says of every model what BuildingVoxels asks before it stands on a map. A stale index hides a building.
local seen,opened,n={},{},0
local V,mods={},{BuildBudget={tick=function()end,check=function()end},BoundaryScenery={owner=function()end},Gen3Fence={like=function()end},FlatMesh={}}
function V.require(name)if not mods[name]then mods[name]=assert(loadfile('lib/'..name..'.lua'))(V)end return mods[name]end
function V.data(name)opened[name]=true;return assert(loadfile('data/'..name..'.lua'))(V)end
local Bld=assert(loadfile('lib/BuildingVoxels.lua'))(V)
for _,h in ipairs(Bld.MODELS)do seen[h[1]]=true end
for f in io.popen('ls data/buildings'):lines()do f=f:match('^(.*)%.lua$')
 if f~='index' then n=n+1;assert(seen[f],f..' is not in the index: luajit ../tools/buildings/index.lua') end end
assert(n==#Bld.MODELS and n>100,'a name in the index without a file')
local function claim(cells,b)b.claimed={};for y=b.cy,b.cy+b.depth-1 do for x=b.cx,b.cx+b.width-1 do local c=cells[x..':'..y];c.bldModel=b;b.claimed[#b.claimed+1]=c end end return b end
for _,h in ipairs(Bld.MODELS)do
 local m=dofile('data/buildings/'..h[1]..'.lua');opened={}
 assert(h.map==m.map and h.pair==m.pair and h.indoor==m.indoor and #h.anchor==#(m.anchor or{}),h[1]..': the index is old: luajit ../tools/buildings/index.lua')
 local cells={}
 for y=m.y0-9,m.y1+9 do for x=m.x0-9,m.x1+9 do cells[x..':'..y]={cx=x,cy=y,mid=1,pair=m.pair or'general__petalburg',shape={kind='flat'}}end end
 for i,t in ipairs(m.anchor or{})do local a=h.anchor[i];assert(a[1]==t[1]and a[2]==t[2]and a[3]==t[3],h[1]..': anchor');cells[t[1]..':'..t[2]].mid=t[3]end
 local out,found=Bld.prepare(cells,{id=m.map,mapType=m.indoor and 8 or 2},claim),false
 for _,b in ipairs(out)do if b.cx==m.x0 and b.cy<=m.y0 or b.name==h[1] then found=true end end
 local files=0;for _ in pairs(opened)do files=files+1 end
 assert(found or not m.map,h[1]..' does not stand on its own map');assert(files<=4,h[1]..': '..files..' files for one building')
end
print(n..' models: index right, each stands on its map, only its own files are read')
