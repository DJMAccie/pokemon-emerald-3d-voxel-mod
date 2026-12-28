
-- tools/ci/nearby_e2e.sh puts this at the end of main.lua in a test copy of the app; it is never in a release. It uses the launcher as a player does: it types a name and presses Online.
-- There is no ROM, so it says that Emerald is there. <E3D_OUT>/<E3D_WHO>.txt = what the page Online shows now; the file <E3D_WHO>.shot = make a picture, <E3D_WHO>.quit = close the window.
do
  local base = os.getenv("E3D_OUT") .. "/" .. os.getenv("E3D_WHO")
  local update, began, step, last, slow = love.update, love.timer.getTime(), 0, 0, 0
  love.errorhandler = function(msg) local f = io.open(base .. ".error", "w"); f:write(tostring(msg), "\n", debug.traceback()); f:close(); os.exit(1) end
  local function asked(what) local f = io.open(base .. what); if f then f:close(); os.remove(base .. what); return true end end
  love.update = function(dt)
    local I, t = Importer, love.timer.getTime()
    if step == 0 and t - began > .5 then
      step = 1; I.have.emerald = true
      I:press("online"); I:press("name"); for _ = 1, 16 do I:press("del") end
      for c in os.getenv("E3D_WHO"):gmatch(".") do I:press("key:" .. c) end
      I:press("ok")
    end
    update(dt)
    if step == 1 then slow = math.max(slow, dt) end
    if t - last > .1 then
      last = t
      local s, here = require("src.nearby.Nearby").state(), {}
      for _, row in ipairs(I.page == "online" and require("src.launcher.Pages").online(I).rows or {}) do if row.status == "Here" then here[#here + 1] = row.name end end
      table.sort(here)
      local f = io.open(base .. ".new", "w")
      f:write(I.page, " ", s.phase, " ", s.hosting and "host" or "guest", " ", ("%.3f"):format(slow), " here:", table.concat(here, ","), ".\n", tostring(s.text)); f:close(); os.rename(base .. ".new", base .. ".txt")
    end
    if asked(".shot") then love.graphics.captureScreenshot(function(img) local f = io.open(base .. ".png", "wb"); f:write(img:encode("png"):getString()); f:close() end) end
    if asked(".quit") then love.event.quit() end
  end
end
