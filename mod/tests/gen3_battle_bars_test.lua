-- The black bars at the start of a battle cover the whole world picture, not the 240 x 160 middle
local V={data=function()return {w=64}end}
local M=assert(loadfile('lib/Gen3TrainerBody.lua'))(V)
local top,bottom=M.bars(180,{80,80})
assert(top==90 and bottom==90,'closed: the two bars meet in the middle')
top,bottom=M.bars(180,{0,161})
assert(top==0 and bottom==180,'open: no bar is left')
local inner=M.inner(180,{40,121})
top,bottom=M.bars(180,{40,121})
assert(inner[1]+10==top and inner[2]+10==bottom,'the middle picture has the same edges')
print('PASS gen3_battle_bars')
