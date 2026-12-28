-- Emerald 3D, meeting place: joins the relay (app/src/relay, unchanged) to the object in the cloud. JavaScript calls onEvent. GPL-3.0.
local SOURCES, loaded = SOURCES, {}
function require(name)
  local value = loaded[name]
  if value == nil then
    local open = SOURCES[name]
    if not open then error("no such file in the meeting place: " .. tostring(name), 2) end
    value = open(name)
    if value == nil then value = true end
    loaded[name], SOURCES[name] = value, nil
  end
  return value
end
function print(...)
  local out = {}
  for i = 1, select("#", ...) do out[i] = tostring((select(i, ...))) end
  host.log(table.concat(out, " "))
end

