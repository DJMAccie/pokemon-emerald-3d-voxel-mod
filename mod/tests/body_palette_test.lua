-- BodyPalette: the colours of a battle picture, the most used first, and how much lighter the picture is than the model.
local P=dofile('tests/modload.lua').load('BodyPalette',{})
local function px(n,r,g,b,a)return string.char(r,g,b,a or 255):rep(n)end
local pic=px(500,0,0,0,0)..px(60,240,240,240)..px(30,200,60,60)..px(8,16,16,16)..px(1,1,2,3)
local list=P.fromPicture(pic..px(300,240,240,240))
assert(#list==3,'the clear part and a stray pixel are no colours')
assert(list[1].n==360 and list[2].n==30 and list[3].n==8,'the most used first')
assert(list[1][4]==0 and list[3][4]>list[2][4],'a rare colour costs more')
assert(math.abs(list.light-240/255)<1e-6)
assert(P.gain(list,.8)>1.1 and P.gain(list,.3)==P.LIFT and P.gain({light=.2},.9)==P.DIM and P.gain(nil,.5)==1)
local many={};for i=1,40 do many[i]=px(20,i*5,0,0)end
assert(#P.fromPicture(table.concat(many))==P.MOST and P.fromPicture('')==nil and P.fromPicture(nil)==nil)
print('ok')
