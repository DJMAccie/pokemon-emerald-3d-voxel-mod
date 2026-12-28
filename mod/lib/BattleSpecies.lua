-- Species name and shininess of a battler, for the Stadium models
local V=...
local M={}
local NAMES=V.data('battle_species_dex_386')
local known={}
-- Battler species as a national-dex name ("TREECKO"), or the raw value when unknown. Asked several times per frame.
function M.speciesFor(battler)
 local species=battler and battler.mon and battler.mon.species
 if battler and battler.expTransform and battler.id then -- TRANSFORM: until its picture changes it is still itself
  local p=require('src.core.game3.battle.anim').present(battler.id)
  if p and p.pendingTransform then species=battler.species end
 end
 if known[species or 0] then return known[species] end
 local raw,sure=species,type(species)=='string'
 if type(species)=='number' then
  local ok,P=pcall(require,'src.core.game3.pokemon')
  if ok and type(P)=='table' and type(P.national)=='function' then
   local okN,n=pcall(P.national,species);if okN and tonumber(n) then species,sure=tonumber(n),true end
  end
 end
 local n=type(species)=='number' and species or type(species)=='string' and tonumber(species:match('^#?0*(%d+)$'))
 if n and n%1==0 and NAMES[n] then if sure then known[raw]=NAMES[n] end;return NAMES[n] end
 return species
end
function M.isShiny(battler)
 local mon=battler and (battler.mon or battler)
 if mon and (mon.personality~=nil or mon.isShiny~=nil) then
  return require('src.core.game3.summary_data').isShiny(mon)
 end
 return false
end
return M
