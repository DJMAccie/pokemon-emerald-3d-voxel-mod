-- Tries: a feature that failed gets a new try on another map, and stays off after three failures.
local T=dofile('lib/Tries.lua')
T.at('A');assert(T.may('x'))
local real,said=print,{};print=function(s)said[#said+1]=s end
T.failed('x','out of memory');T.failed('y')
print=real
assert(#said==1 and said[1]:find('x %(1 of 3%): out of memory'),'an error without a reason is silent, one with a reason is told once')
assert(not T.may('x')and T.may('z'));T.at('A');assert(not T.may('x'),'a try in every frame')
for n=2,3 do T.at('map '..n);assert(T.may('x')and T.may('y'));T.failed('x')end
T.at('B');assert(not T.may('x')and T.may('y'),'three failures: off for good')
print('PASS what failed is tried again on another map, three times at most')
