-- Where a box in the world lands on the screen, so a pass can skip what the camera does not see
local M={}
local boxes=setmetatable({},{__mode='k'})

-- The box round a mesh, worked out once. Hand the vertex list over at build time, or it is read back from the mesh.
function M.of(mesh,verts)
 local b=boxes[mesh]
 if b~=nil then return b or nil end
 local x0,y0,z0,x1,y1,z1=1e9,1e9,1e9,-1e9,-1e9,-1e9
 local ok=pcall(function()
  for i=1,verts and #verts or mesh:getVertexCount()do
   local x,y,z
   if verts then local v=verts[i];x,y,z=v[1],v[2],v[3] else x,y,z=mesh:getVertex(i)end
   if x<x0 then x0=x end;if x>x1 then x1=x end
   if y<y0 then y0=y end;if y>y1 then y1=y end
   if z<z0 then z0=z end;if z>z1 then z1=z end
  end
 end)
 b=ok and x1>=x0 and {x0,y0,z0,x1,y1,z1}or false
 boxes[mesh]=b
 return b or nil
end

-- Nil when the box is outside the picture, else its rectangle in -1..1 (the whole picture when it reaches behind the lens)
function M.rect(m,x0,y0,z0,x1,y1,z1)
 local left,right,low,high,behind=0,0,0,0,0
 local ax,ay,bx,by=1,1,-1,-1
 for i=0,7 do
  local x=i%2==0 and x0 or x1
  local y=i%4<2 and y0 or y1
  local z=i<4 and z0 or z1
  local cx=m[1]*x+m[2]*y+m[3]*z+m[4]
  local cy=m[5]*x+m[6]*y+m[7]*z+m[8]
  local w=m[13]*x+m[14]*y+m[15]*z+m[16]
  if cx<-w then left=left+1 end
  if cx>w then right=right+1 end
  if cy<-w then low=low+1 end
  if cy>w then high=high+1 end
  if w<=1e-3 then behind=behind+1
  else
   local nx,ny=cx/w,cy/w
   if nx<ax then ax=nx end;if nx>bx then bx=nx end
   if ny<ay then ay=ny end;if ny>by then by=ny end
  end
 end
 if left==8 or right==8 or low==8 or high==8 or behind==8 then return nil end
 if behind>0 then return -1,-1,1,1 end
 return math.max(ax,-1),math.max(ay,-1),math.min(bx,1),math.min(by,1)
end
return M
