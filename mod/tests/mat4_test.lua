-- The matrices that are written out in one table are the same as the products they stand for.
local M=dofile('lib/Mat4.lua')
local function same(a,b,what)for i=1,16 do assert(math.abs(a[i]-b[i])<1e-9,what..' '..i)end end
local function all(first,...)for _,m in ipairs{...}do first=M.mul(first,m)end;return first end
for i=1,20 do
 local x,y,z,yaw,lean,tilt,k=i*3-20,i*.7,-i,i*.9,i*.31-2,1.4-i*.2,.2+i*.1
 same(M.place(x,y,z,yaw,tilt,k),all(M.translate(x,y,z),M.rotateY(yaw),M.rotateX(tilt),M.scale(k,k,k)),'place')
 same(M.body(x,y,z,yaw,lean,tilt,k,1.5,i,-2.5),
  all(M.translate(x,y,z),M.rotateY(yaw),M.rotateZ(lean),M.rotateX(tilt),M.scale(k,k,k),M.translate(-1.5,-i,2.5)),'body')
end
print('PASS a matrix in one table equals the product it stands for')
