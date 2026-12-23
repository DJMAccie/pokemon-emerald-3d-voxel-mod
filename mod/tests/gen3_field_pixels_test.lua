-- Gen3FieldPixels.tile: covers the area of a body, fits on the sheet, keeps to the middle of the body.
local P=dofile('tests/modload.lua').load('Gen3FieldPixels',{Voxel3D={},PixelCanvas={}})
for _,c in ipairs({{{100,50,40,60},120.3,81.7,4},{{0,0,2560,1440},900.2,700.9,30},{{0,0,2560,1440},900,700,1},{{10,10,3,3},11,11,.2}})do
 local a,x,y,unit=unpack(c);local t=P.tile(a,x,y,unit)
 assert(t.cols*t.n<=P.SHEET and t.rows*t.n<=P.SHEET,'the tile fits on the sheet')
 assert(t.x<=a[1]-t.step*.99 and t.y<=a[2]-t.step*.99,'one texel of room for the line at the left and the top')
 assert(t.x+t.cols*t.step>=a[1]+a[3]+t.step*.99 and t.y+t.rows*t.step>=a[2]+a[4]+t.step*.99,'and at the right and the bottom')
 local k=(x-t.x)/t.step;assert(math.abs(k-math.floor(k+.5))<1e-6,'the middle of the body lies between two texels')
end
local t=P.tile({100,50,40,60},120,80,8,.5);assert(t.step==4 and t.n==2,'half a world unit per texel, two samples along a side')
assert(math.abs(P.tile({100,50,40,60},120,80,9).step-9*P.UNIT)<1e-6,'the texels of the world without another size')
print('ok')
