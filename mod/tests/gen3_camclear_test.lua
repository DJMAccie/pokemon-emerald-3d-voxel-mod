-- Gen3CamClear: the orbit arm stops short of solid tops (run from the mod root: luajit tests/gen3_camclear_test.lua).
local V
V={require=function(name) return assert(loadfile('lib/'..name..'.lua'))(V) end}
local C=V.require('Gen3CamClear')
local function eq(a,b,msg)assert(a==b,(msg or '')..': '..tostring(a)..' vs '..tostring(b))end

-- empty field: the arm is whole
local g=C.new()
eq(C.arm(g,100,100,0,1,48,75),75,'nothing solid')
-- a quad list the way Gen3Scene builds it: one 16x16 floor quad at y=48 over x 160..176, z 0..16, plus a riser
local v,i={},{}
local function quad(p)local b=#v;for k=1,4 do v[b+k]={p[k][1],p[k][2],p[k][3],0,0,1}end;local n=#i;i[n+1],i[n+2],i[n+3],i[n+4],i[n+5],i[n+6]=b+1,b+2,b+3,b+1,b+3,b+4 end
quad({{160,48,0},{176,48,0},{176,48,16},{160,48,16}})
quad({{160,0,16},{176,0,16},{176,48,16},{160,48,16}})   -- upright: no extent over the ground in z
quad({{0,2,0},{16,2,0},{16,2,16},{0,2,16}})             -- ground-level top: left out
quad({{64,0,0},{72,0,0},{72,40,8},{64,40,8}})            -- a ramp whose far corner is at 40: its fourth vertex counts
C.addQuads(g,v,i)
eq(g.n,5,'a 16x16 top covers four 8-unit cells, the ramp one (the riser and the ground quad add none)')
eq(C.topAt(g,68,4),20,'the ramp reads its mean height')
eq(C.topAt(g,168,8),48,'top over the plate');eq(C.topAt(g,8,8),0,'level ground reads 0');eq(C.topAt(g,200,8),0,'beside the plate')
-- an eye at 48 walking north->south: arm along +z from z=100 back (dz=-1 puts the eye at z+?) ; here the eye goes -x from x=260 towards the plate
local arm=C.arm(g,260,8,-1,0,48,120)   -- eye x = 260 - dx*t = 260+t: away from the plate
eq(arm,120,'arm away from the plate is clear')
arm=C.arm(g,260,8,1,0,48,120)          -- eye x = 260 - t: reaches x=176 at t=84 (the plate edge)
assert(arm<84 and arm>=84-C.BACK-C.STEP,'the arm stops before the plate: '..arm)
-- an eye high over the plate is clear
eq(C.arm(g,260,8,1,0,96,120),120,'eye over the plate')
-- a plate the player already stands on (the start cell) with the eye 48 over it is clear
eq(C.arm(g,168,8,1,0,48+48,75),75,'standing on the plate')
-- a building model: top faces only
local g2=C.new()
C.addModel(g2,{3,0,32,40,40,-32,0,1,1,100, 1,0,32,0,40,0,0,1,1,90},100,0,200)   -- a top at height 40 over x 100..132, z 168..200; a south wall
eq(C.topAt(g2,116,184),40,'model top');eq(C.topAt(g2,116,150),0,'outside');eq(g2.n,20,'5x4 cells')
-- deck vertex ranges are left out
local g3=C.new();C.addQuads(g3,v,i,{{0,0,1,4}});eq(C.topAt(g3,168,8),0,'a skipped range adds nothing')
-- ease: shorter at once, longer slowly, a new key resets
local st={}
eq(C.ease(st,75,.016,90,'a'),75,'first value')
eq(C.ease(st,20,.016,90,'a'),20,'shorter at once')
assert(math.abs(C.ease(st,75,.1,90,'a')-29)<1e-9,'grows 9 units in .1 s')
eq(C.ease(st,60,.016,90,'b'),60,'a new scene starts at the wanted arm')
-- rise: a 40-high roof between the eye and the player lifts the eye until the line clears it
local g4=C.new();C.mark(g4,0,16,40,48,10)   -- a low fence at z 40..48, under the target point
eq(C.rise(g4,8,100,8,16,0,48,150),48,'a low fence: the normal eye')
local g4b=C.new();C.mark(g4b,0,16,8,16,25)   -- a 13-high stone rail right beside the player (target point 12+4)
eq(C.rise(g4b,8,100,8,16,0,48,150),48,'a rail under the head: the normal eye')
local g4c=C.new();C.mark(g4c,0,16,8,16,28)   -- one course (16) over the feet: the head still shows over it
eq(C.rise(g4c,8,100,8,16,0,48,150),48,'a ledge of one course: the normal eye')
local g4d=C.new();C.mark(g4d,0,16,8,16,44)   -- two courses hide the head too
assert(C.rise(g4d,8,100,8,16,0,48,150)>48,'a wall of two courses lifts the eye')
eq(C.rise(C.new(),8,100,8,16,0,48,150),48,'an empty grid keeps the eye')
local g5=C.new();C.mark(g5,0,16,56,64,40)
y=C.rise(g5,8,100,8,16,0,48,150)   -- first roof sample at z=58 (u=.58): 16+(40+SLACK-16)/.58
assert(math.abs(y-(16+(40+C.SLACK-16)/.58))<1e-6,'eye rises to see over the roof: '..y)
eq(C.rise(g5,8,100,8,16,0,48,60),60,'the cap holds')
-- a round rock: only the head has to show, and the eye goes at most ROUND_RISE up
local g6=C.new();C.mark(g6,0,16,56,64,40,'round')
eq(C.topAt(g6,8,58),0,'a round rock is not a solid top')
y=C.rise(g6,8,100,8,16,0,48,150)   -- first sample at z=58 (u=.58): 16+HEAD+(40-16-HEAD)/.58
assert(math.abs(y-math.max(48,16+C.HEAD+(40-16-C.HEAD)/.58))<1e-6,'over a round rock only the head shows: '..y)
local g7=C.new();C.mark(g7,0,16,8,16,80,'round')   -- a tall rock right behind the player
eq(C.rise(g7,8,100,8,16,0,48,200),48+C.ROUND_RISE,'a tall round rock close by: the rise stops at ROUND_RISE')
local g8=C.new();C.mark(g8,0,16,96,104,90,'round')
eq(C.rise(g8,8,100,8,16,0,48,200),90+C.CLEAR,'the eye never sits inside a round rock')
-- addQuads: a round vertex range goes to the round grid, not to the solid tops
local g9=C.new();C.addQuads(g9,v,i,nil,nil,{{0,0,1,4}});eq(C.topAt(g9,168,8),0,'a round range is no solid top')
-- a canopy (a roof on posts): the line passes under a gate roof, the lens stays out of the roof itself
local function roof(x0,x1,z0,z1,under,top)
 local cv,ci={},{}
 local function q(y)local b=#cv;local p={{x0,y,z0},{x1,y,z0},{x1,y,z1},{x0,y,z1}}
  for k=1,4 do cv[b+k]={p[k][1],p[k][2],p[k][3],0,0,1}end;local n=#ci;ci[n+1],ci[n+2],ci[n+3],ci[n+4],ci[n+5],ci[n+6]=b+1,b+2,b+3,b+1,b+3,b+4 end
 q(top);q(under)
 local gc=C.new();C.addQuads(gc,cv,ci,nil,nil,nil,{{0,0,1,8}});return gc
end
local g10=roof(0,80,40,78,58,66)
eq(C.topAt(g10,40,60),0,'a canopy is no solid top');eq(C.arm(g10,40,59,0,-1,48,75),75,'the arm passes under a canopy')
eq(C.rise(g10,40,134,40,4,59,48,200),48,'the player under a gate roof: the line passes below it')
eq(C.rise(g10,40,20,40,4,95,48,200),48,'the gate between the lens and the player: still below it')
eq(C.rise(g10,40,70,40,4,45,60,200),66+C.CLEAR,'a lens raised into the roof goes over it')
local g11=roof(0,16,20,60,28,32)
local low=C.rise(g11,8,83,8,4,8,48,200)
assert(low>48 and low<=48+C.ROUND_RISE,'a low awning right in front: the eye rises, at most ROUND_RISE ('..low..')')
eq(C.rise(roof(0,16,60,70,28,32),8,83,8,4,8,48,200),48,'a low awning near the lens: the head shows over it')
-- tilt: a wall south of the player makes the fixed camera look down more steeply
local wall=C.new();C.mark(wall,0,16,32,48,48)
eq(C.tilt(C.new(),8,8,0,1.3,.4,200),1.3,'nothing in the way')
eq(C.tilt(wall,8,60,0,1.3,.4,200),1.3,'a wall to the north does not count')
local tilted=C.tilt(wall,8,8,0,1.3,.1,200)
assert(math.abs(tilted-math.atan(26/50))<.06,'looks over the wall ('..tilted..')')
eq(C.tilt(wall,8,8,0,1.3,.8,200),.8,'never steeper than the limit')
-- glide: soft start, no overshoot, ends on the wanted value, a new key sets it at once
local gs={}
eq(C.glide(gs,0,1/60,1),0,'first value')
local last,first=0,nil
for _=1,150 do
 local y=C.glide(gs,100,1/60,1)
 first=first or y
 assert(y>=last and y<=100,'no overshoot, no step back: '..y);last=y
end
assert(first<5,'starts softly: '..first)
eq(last,100,'ends on the wanted value')
-- to and fro: a short drop of the wanted value does not move the camera
for _=1,6 do
 for _=1,16 do eq(C.glide(gs,0,1/60,1),100,'held')end
 for _=1,16 do eq(C.glide(gs,100,1/60,1),100,'held')end
end
for _=1,58 do C.glide(gs,0,1/60,1)end
eq(gs.y,100,'still up just before HOLD ends')
for _=1,240 do
 local y=C.glide(gs,0,1/60,1)
 assert(y>=0 and y<=last,'comes down without overshoot: '..y);last=y
end
eq(last,0,'down at last')
eq(C.glide(gs,30,1/60,2),30,'a new key sets the pose at once')
-- cut: walking keeps the number; a warp, a new map, a new level or a jump of the yaw changes it
local cs={}
local n=C.cut(cs,'A',7,0,0,0)
eq(C.cut(cs,'A',7,2,0,.1),n,'walking and turning')
assert(C.cut(cs,'A',7,100,0,.1)~=n,'warp');n=cs.n
assert(C.cut(cs,'B',7,100,0,.1)~=n,'new map');n=cs.n
assert(C.cut(cs,'B',4,100,0,.1)~=n,'new level');n=cs.n
assert(C.cut(cs,'B',4,100,0,2)~=n,'yaw jump')
-- limit: the look turns at most PITCH_STEP per frame of 1/60 s
local ms={}
local function pitch(r,a)return math.atan((40+r)/(70+a))end
local r,a=C.limit(ms,0,75,1/60,1,pitch);eq(r,0,'first');eq(a,75,'first arm')
local p=pitch(r,a)
for _=1,200 do
 r,a=C.limit(ms,150,10,1/60,1,pitch)
 assert(pitch(r,a)-p<=C.PITCH_STEP+1e-9,'step too big');p=pitch(r,a)
end
assert(math.abs(r-150)<.1 and math.abs(a-10)<.1,'gets there: '..r..' '..a)
r=C.limit(ms,0,75,1/60,2,pitch);eq(r,0,'a new key sets the pose at once')
-- What hides the player: a wall right in front does, one behind or a low ledge does not.
local h=C.new()
C.mark(h,0,16,8,16,64)
assert(C.hidden(h,8,48,75,8,0,0),'wall in front')
assert(not C.hidden(h,8,48,-75,8,0,0),'wall behind')
local low=C.new();C.mark(low,0,16,8,16,8)
assert(not C.hidden(low,8,48,75,8,0,0),'low ledge')
print('gen3_camclear_test ok')
