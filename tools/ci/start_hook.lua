
-- CI start test. tools/ci/build_start_test.sh puts this at the end of main.lua in a test copy; it is never in a release.
-- The launcher must come up without a ROM: a window, the ROM rows drawn, no Lua error.
-- Writes <E3D_OUT>/start.log (last line "[start] PASS ..." or "[start] FAIL ...") and <E3D_OUT>/launcher.png.
do
  local out = os.getenv("E3D_OUT") or "."
  local log = assert(io.open(out .. "/start.log", "w"))
  local function say(...)
    local t = {}
    for i = 1, select("#", ...) do t[i] = tostring((select(i, ...))) end
    local line = table.concat(t, " ")
    print(line); log:write(line, "\n"); log:flush()
  end
  local function stop(code, why)
    say(code == 0 and "[start] PASS" or "[start] FAIL", why); log:close(); os.exit(code)
  end
  love.errorhandler = function(msg) stop(1, "Lua error: " .. tostring(msg)) end
  local update, t0, step = love.update, nil, 0
  love.update = function(dt)
    update(dt)
    t0 = t0 or love.timer.getTime()
    local I = Importer
    if step == 0 and love.timer.getTime() - t0 > 5 then
      step = 1
      say("[start] renderer", love.graphics.getRendererInfo())
      say("[start] title", love.window.getTitle(), "window", love.graphics.getDimensions())
      local boxes = I and I.screen and I.screen.boxes
      say("[start] ready", I and I.ready, "rows", boxes and #boxes or "none")
      love.graphics.captureScreenshot(function(img)
        local seen, n = {}, 0
        local w, h = img:getDimensions()
        for y = 0, h - 1, 4 do
          for x = 0, w - 1, 4 do
            local r, g, b = img:getPixel(x, y)
            local k = math.floor(r * 31) * 1024 + math.floor(g * 31) * 32 + math.floor(b * 31)
            if not seen[k] then seen[k] = true; n = n + 1 end
          end
        end
        local f = assert(io.open(out .. "/launcher.png", "wb"))
        f:write(img:encode("png"):getString()); f:close()
        say("[start] picture", w, h, "colours", n)
        if not (boxes and #boxes >= 3) then stop(1, "the launcher drew no ROM rows")
        elseif I.ready then stop(1, "the launcher says Ready without a ROM")
        elseif n < 8 then stop(1, "the picture is blank")
        else stop(0, "the launcher is up without a ROM") end
      end)
    elseif step == 1 and love.timer.getTime() - t0 > 30 then
      stop(1, "no picture after 30 s")
    end
  end
end
