function love.conf(t) t.modules.audio = false; t.modules.sound = false; t.window.width = 200; t.window.height = 200 end
function love.errorhandler(m) print(m) return function() return 1 end end
