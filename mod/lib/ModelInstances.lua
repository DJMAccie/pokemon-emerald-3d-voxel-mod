-- Reuse one immutable model on the GPU
local V=...
local M={}
function M.available()
 if not (love and love.graphics and type(love.graphics.drawInstanced)=='function')then return false end
 local supported=love.graphics.getSupported and love.graphics.getSupported()
 return not supported or supported.instancing~=false
end
function M.new(mesh,positions)
 local P=M.probe
 if P then for _,q in ipairs(positions)do if q[1]>=P[1] and q[1]<=P[2] and q[3]>=P[3] and q[3]<=P[4] then
  print('[EM probe inst]',q[1],q[2],q[3],'verts',mesh and mesh.getVertexCount and mesh:getVertexCount())
 end end end
 if not M.available() or not mesh or not mesh.attachAttribute or not mesh.detachAttribute or #positions==0 then return end
 local ok,offsets=pcall(love.graphics.newMesh,{{'VertexInstanceOffset','float',3}},positions,'points','static')
 if not ok then return end
 ok=pcall(mesh.attachAttribute,mesh,'VertexInstanceOffset',offsets,'perinstance')
 if not ok then offsets:release();return end
 mesh:detachAttribute('VertexInstanceOffset')
 local batch={instanceMesh=mesh,offsets=offsets,count=#positions}
 function batch:release()self.offsets:release()end
 return batch
end
-- Trees of one scene, in squares of CELL pixels: only the squares inside the view (or inside the sun's map) are drawn.
-- fields: every batch of a scene shares one field, so a square is tested once per picture, whatever the number of models.
-- The caller promises that these batches are drawn without a model matrix.
M.CELL=128
function M.field()return {cells={},list={},views={}}end
function M.newCulled(mesh,positions,field,radius,height)
 local batch=M.new(mesh,positions)
 if not batch then return end
 local C,floor=M.CELL,math.floor
 local mine={}
 for _,p in ipairs(positions)do
  local cx,cz=floor(p[1]/C),floor(p[3]/C)
  local key=cz*65536+cx
  local x0,x1,y0,y1,z0,z1=p[1]-radius,p[1]+radius,p[2]-2,p[2]+height,p[3]-radius,p[3]+radius
  local c=field.cells[key]
  if not c then c={cx=cx,cz=cz,x0=x0,x1=x1,y0=y0,y1=y1,z0=z0,z1=z1};field.cells[key]=c;field.list[#field.list+1]=c end
  if x0<c.x0 then c.x0=x0 end;if x1>c.x1 then c.x1=x1 end
  if y0<c.y0 then c.y0=y0 end;if y1>c.y1 then c.y1=y1 end
  if z0<c.z0 then c.z0=z0 end;if z1>c.z1 then c.z1=z1 end
  local L=mine[c];if not L then L={};mine[c]=L end
  L[#L+1]=p
 end
 -- South before north: the camera looks north, so near crowns hide the far ones before their pixels are worked out.
 -- The order is fixed: an order that follows the eye would make touching crowns change places while walking.
 for _,L in pairs(mine)do table.sort(L,function(a,b)if a[3]~=b[3] then return a[3]>b[3] end;return a[1]<b[1] end)end
 table.sort(field.list,function(a,b)if a.cz~=b.cz then return a.cz>b.cz end;return a.cx<b.cx end)
 batch.field,batch.cells,batch.lists=field,mine,{}
 function batch:release()
  self.offsets:release()
  for _,l in pairs(self.lists)do l.offsets:release()end
  self.lists={}
 end
 return batch
end
-- which squares can this matrix see? The answer has a stamp that only changes when the set changes.
local function look(field,name,vp)
 local view=field.views[name]
 if not view then view={vp={},stamp=0,count=0};field.views[name]=view end
 local old,same=view.vp,view.cells==#field.list
 for k=1,16 do local n=vp[k];if old[k]~=n then old[k]=n;same=false end end
 if same then return view end
 view.cells=#field.list
 local m1,m2,m3,m4,m5,m6,m7,m8=vp[1],vp[2],vp[3],vp[4],vp[5],vp[6],vp[7],vp[8]
 local w1,w2,w3,w4=vp[13],vp[14],vp[15],vp[16]
 local planes={w1+m1,w2+m2,w3+m3,w4+m4, w1-m1,w2-m2,w3-m3,w4-m4, w1+m5,w2+m6,w3+m7,w4+m8, w1-m5,w2-m6,w3-m7,w4-m8, w1,w2,w3,w4}
 local changed,count=false,0
 for _,c in ipairs(field.list)do
  local seen=true
  for k=1,17,4 do
   local a,b,d=planes[k],planes[k+1],planes[k+2]
   if a*(a>0 and c.x1 or c.x0)+b*(b>0 and c.y1 or c.y0)+d*(d>0 and c.z1 or c.z0)+planes[k+3]<0 then seen=false;break end
  end
  if seen then count=count+1 end
  if c[name]~=seen then c[name]=seen;changed=true end
 end
 view.count=count
 if changed then view.stamp=view.stamp+1 end
 return view
end
-- One shader knows the sun's map (lightVP), the other the picture (vp); any other shader gets every tree.
local kinds=setmetatable({},{__mode='k'})
local function viewOf(shader)
 if not (V and shader.hasUniform) then return end
 local kind=kinds[shader]
 if kind==nil then kind=shader:hasUniform('lightVP') and 'sun' or shader:hasUniform('vp') and 'eye' or false;kinds[shader]=kind end
 if kind=='sun' then return kind,V.require('ShadowMap').clipVP end
 if kind=='eye' then return kind,V.require('Voxel3D').vp end
end
-- the buffer with the visible places of this batch and their number; it is only refilled when the visible set changes
local function visible(batch,shader)
 local name,vp=viewOf(shader)
 if not (name and vp) then return batch.offsets,batch.count end
 local view=look(batch.field,name,vp)
 local l=batch.lists[name]
 if not l then
  local ok,buffer=pcall(love.graphics.newMesh,{{'VertexInstanceOffset','float',3}},batch.count,'points','dynamic')
  if not ok then batch.field=nil;return batch.offsets,batch.count end
  l={offsets=buffer,count=0};batch.lists[name]=l
 end
 if l.stamp~=view.stamp then
  local out,n={},0
  for _,c in ipairs(batch.field.list)do
   local L=c[name] and batch.cells[c]
   if L then for k=1,#L do n=n+1;out[n]=L[k] end end
  end
  if n>0 then l.offsets:setVertices(out)end
  l.count,l.stamp=n,view.stamp
 end
 return l.offsets,l.count
end
M.visible=visible
function M.mesh(batch)
 return type(batch)=='table' and batch.instanceMesh or batch
end
function M.draw(batch,shader)
 if type(batch)~='table' or not batch.instanceMesh then love.graphics.draw(batch);return end
 local mesh=batch.instanceMesh
 local offsets,count=batch.offsets,batch.count
 if batch.field then offsets,count=visible(batch,shader)end
 if count==0 then return end
 mesh:attachAttribute('VertexInstanceOffset',offsets,'perinstance')
 shader:send('sceneryInstances',1)
 local ok,err=pcall(love.graphics.drawInstanced,mesh,count)
 shader:send('sceneryInstances',0)
 mesh:detachAttribute('VertexInstanceOffset')
 if not ok then error(err,0)end
end
return M
