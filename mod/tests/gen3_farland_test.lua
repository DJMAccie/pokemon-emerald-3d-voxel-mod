-- The far body of a map: open sea stays open, a wood is no flat slab, rock keeps the colour of rock, every corner is a number.
local modules={BuildBudget={tick=function()end,check=function()end},Gen3Elevation={},Mat4={},Voxel3D={},
 TerrainLevels={key=function(x,y)return x..':'..y end}}
local V={require=function(name)return assert(modules[name],name)end}
local F=assert(loadfile('lib/Gen3FarLand.lua'))(V)
local w,h=6,4
local field={width=w,height=h,cells={}}
for y=0,h-1 do for x=0,w-1 do
 field.cells[x..':'..y]=x<2 and {kind='water',height=0} or x<4 and {kind='tree',height=16} or {kind='cliff',cls='MASS',height=48}
end end
local top,ground,style,sea=F.grid(field,{midAt=function(_,x)return x end})
assert(sea==0 and top[1]==false and top[3]==16+F.UP.tree and top[5]==48 and ground[3]==16)
assert(style.trees[3] and not style.trees[5] and style.leaf and style.face)
local v,idx=F.geometry(top,ground,style,w,h,sea)
local high,low={},1e9
for _,p in ipairs(v)do
 for k=1,6 do assert(p[k]==p[k] and p[k])end
 assert(p[1]>=32 and p[1]<=w*16 and p[3]>=0 and p[3]<=h*16,'a side over open sea')
 assert(p[4]>=0 and p[4]<=1 and p[5]>=0 and p[5]<=1)
 low=math.min(low,p[2]);if p[1]<64 and p[2]>top[3] then high[p[2]]=true end
end
assert(low==0 and next(high),'no crowns on the wood')
for _,k in ipairs(idx)do assert(v[k])end
print('PASS far land: open sea, crowns, sides and corners')
