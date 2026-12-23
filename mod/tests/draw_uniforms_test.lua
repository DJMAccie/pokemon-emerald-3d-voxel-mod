local U=dofile('lib/DrawUniforms.lua')
local sent,asked,broken={},0,false
local function shader()
 return{send=function(_,name,v)
  sent[#sent+1]=name..'='..(type(v)=='table'and table.concat(v,',')or tostring(v))
  if broken or name=='absent' then error('no')end
 end,hasUniform=function(_,name)asked=asked+1;return name~='absent'end}
end
local function got(want)assert(table.concat(sent,' ')==want,table.concat(sent,' ')..' instead of '..want);sent={}end
local a,b=shader(),shader()
U.put(a,'x',0);U.put(a,'x',0);U.put(a,'x',1);got('x=0 x=1')
U.put(b,'x',1);U.put(a,'x',1);got('x=1')
U.put(a,'v',1,2,3);U.put(a,'v',1,2,3);U.list(a,'v',{1,2,3});U.list(a,'v',{1,2,4});got('v=1,2,3 v=1,2,4')
U.put(a,'w',1,2);U.put(a,'w',1,2);got('w=1,2')
-- a failed send is not remembered: neither a number nor a vector
broken=true;U.put(a,'x',5);U.put(a,'v',5,6,7);broken=false;got('x=5 v=5,6,7')
U.put(a,'x',5);U.put(a,'v',5,6,7);U.put(a,'x',5);U.put(a,'v',5,6,7);got('x=5 v=5,6,7')
-- a uniform the shader lacks costs one send and one question
asked=0;for i=1,3 do U.put(a,'absent',i);assert(U.give(a,'absent',i))end;got('absent=1');assert(asked==1)
-- give always sends
U.give(a,'m','row',1);U.give(a,'m','row',1);got('m=row m=row')
assert(U.of(a).x==5 and U.of(b).x==1)
print('PASS a uniform goes out once per value and shader; a failed send goes out again; an absent one is asked for once')
