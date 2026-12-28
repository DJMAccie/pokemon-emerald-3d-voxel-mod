-- From the project root, luajit app/tests/nearby_door_test.lua. The router door against a fake router on this computer: SSDP, HTTP and NAT-PMP.
package.path = 'app/?.lua;gen1recomp/?.lua;' .. package.path
local ok, socket = pcall(require, 'socket')
if not ok then print('nearby door tests: no luasocket, skipped') return end
local Door = require('src.nearby.Door')
Door.SEARCH, Door.REPLY, Door.PMP = .35, .35, .05               -- the tests need not wait as long as a real router may need
local clock = 0                                                 -- extra seconds: an hour goes by at once
local function now() return socket.gettime() + clock end

-- A router. how: ip = its address on the internet, taken = {ports}, only0 = no lease, delay = seconds per answer, silent, raw = text in place of every HTTP answer
local function router(how)
  local r = {how = how, open = {}, orders = {}, clients = {}}
  r.ssdp, r.web, r.pmp = socket.udp4(), socket.tcp4(), socket.udp4()
  r.ssdp:settimeout(0); r.pmp:settimeout(0); r.web:settimeout(0)
  assert(r.ssdp:setsockname('127.0.0.1', 0)); assert(r.pmp:setsockname('127.0.0.1', 0)); assert(r.web:bind('127.0.0.1', 0)); r.web:listen(8)
  local _, sp = r.ssdp:getsockname(); local _, wp = r.web:getsockname(); local _, pp = r.pmp:getsockname()
  sp, wp, pp = tonumber(sp), tonumber(wp), tonumber(pp)
  local function soap(name, text) return '200 OK', '<s:Envelope><s:Body><u:' .. name .. 'Response>' .. (text or '') .. '</u:' .. name .. 'Response></s:Body></s:Envelope>' end
  local function no(n) return '500 Internal Server Error', '<s:Fault><detail><UPnPError><errorCode>' .. n .. '</errorCode></UPnPError></detail></s:Fault>' end
  local function web(q)
    if q:match('^GET /root.xml') then
      return '200 OK', '<root><service><serviceType>urn:schemas-upnp-org:service:Layer3Forwarding:1</serviceType><controlURL>/l3</controlURL></service>'
        .. '<service><serviceType>urn:schemas-upnp-org:service:WANPPPConnection:1</serviceType><controlURL>/dead</controlURL></service>'
        .. '<service>\n<serviceType>urn:schemas-upnp-org:service:WANIPConnection:1</serviceType>\n<controlURL>' .. (how.control or '/ctl/IPConn') .. '</controlURL></service></root>'
    end
    local path, name = q:match('^POST (%S+)'), q:match('SOAPAction: "[^#]+#(%w+)"')
    r.orders[#r.orders + 1] = name
    if path == '/dead' then return soap(name, '<NewExternalIPAddress></NewExternalIPAddress>') end
    if path ~= '/ctl/IPConn' then return '404 Not Found', '' end
    if name == 'GetExternalIPAddress' then return soap(name, '<NewExternalIPAddress>' .. how.ip .. '</NewExternalIPAddress>') end
    local port = tonumber(q:match('<NewExternalPort>(%d+)<'))
    if name == 'DeletePortMapping' then r.open[port] = nil; return soap(name) end
    local lease = tonumber(q:match('<NewLeaseDuration>(%d+)<'))
    if how.never then return no(how.never) end
    if how.taken and how.taken[port] then return no(718) end
    if how.only0 and lease ~= 0 then return no(725) end
    r.open[port] = {inside = tonumber(q:match('<NewInternalPort>(%d+)<')), ip = q:match('<NewInternalClient>([%d%.]+)<'), lease = lease}
    return soap(name)
  end
  function r.step()
    local text, ip, port = r.ssdp:receivefrom()
    if text and how.upnp ~= false and text:find('M-SEARCH', 1, true) == 1 then
      r.ssdp:sendto(how.reply or ('HTTP/1.1 200 OK\r\nST: x\r\nLocation: http://127.0.0.1:' .. wp .. '/root.xml\r\nUSN: y\r\n\r\n'), ip, port)
    end
    text, ip, port = r.pmp:receivefrom()
    if text and how.pmp then
      local function n(i) return text:byte(i) * 256 + text:byte(i + 1) end
      local function two(v) return string.char(math.floor(v / 256), v % 256) end
      local a, b, c, d = how.ip:match('(%d+)%.(%d+)%.(%d+)%.(%d+)')
      if text == '\0\0' then r.pmp:sendto(how.bad or '\0\128\0\0\0\0\0\9' .. string.char(a, b, c, d), ip, port)
      elseif #text == 12 then
        local want = how.gives or n(7)
        if how.refuse then r.pmp:sendto('\0\130\0\2\0\0\0\9' .. two(n(5)) .. two(0) .. '\0\0\0\0', ip, port)
        else
          r.open = {}
          if n(11) > 0 then r.open[want] = {inside = n(5), lease = n(11)} end
          r.pmp:sendto('\0\130\0\0\0\0\0\9' .. two(n(5)) .. two(want) .. text:sub(9), ip, port)
        end
      end
    end
    local s = r.web:accept()
    if s then s:settimeout(0); r.clients[#r.clients + 1] = {s = s, q = '', at = now()} end
    for i = #r.clients, 1, -1 do
      local c = r.clients[i]
      local data, err, part = c.s:receive(4096); c.q = c.q .. (data or part or '')
      local head, body = c.q:match('^(.-\r\n\r\n)(.*)$')
      if err == 'closed' then c.s:close(); table.remove(r.clients, i)
      elseif head and #body >= tonumber(head:match('Content%-Length: (%d+)') or 0) and not how.silent and now() - c.at >= (how.delay or 0) then
        local code, answer = web(c.q)
        if how.chunked then
          local out = ''
          for k = 1, #answer, 37 do local p = answer:sub(k, k + 36); out = out .. ('%x\r\n%s\r\n'):format(#p, p) end
          c.s:send('HTTP/1.1 ' .. code .. '\r\nTransfer-Encoding: chunked\r\n\r\n' .. out .. '0\r\n\r\n')
        else c.s:send(how.raw or 'HTTP/1.1 ' .. code .. '\r\nCONTENT-LENGTH: ' .. #answer .. '\r\n\r\n' .. answer) end
        c.s:close(); table.remove(r.clients, i)
      end
    end
  end
  function r.close() r.ssdp:close(); r.web:close(); r.pmp:close() for _, c in ipairs(r.clients) do c.s:close() end end
  r.ports = {ssdp = sp, pmp = pp}
  return r
end

local slowest = 0
local function step(d, r) local t = socket.gettime(); d:step(); slowest = math.max(slowest, socket.gettime() - t); r.step(); socket.sleep(0.001) end
local function run(how, port)
  local r = router(how)
  local d = Door.open {port = port or 7894, now = now, nets = {}, gateways = {'127.0.0.1'}, ssdp = r.ports.ssdp, pmp = r.ports.pmp}
  local over = socket.gettime() + 12
  while d.state == 'opening' and socket.gettime() < over do step(d, r) end
  return d, r
end
local function shut(d, r)
  d:close(); local over = socket.gettime() + 6
  while coroutine.status(d.run) ~= 'dead' and socket.gettime() < over do step(d, r) end
  assert(coroutine.status(d.run) == 'dead' and not next(d.sockets)); r.close()
end
local IP = '84.12.3.4'

local d, r = run {ip = IP}                                       -- UPnP, the plain way
assert(d.state == 'open' and d.ip == IP and d.port == 7894, d.text)
assert(r.open[7894].inside == 7894 and r.open[7894].ip == '127.0.0.1' and r.open[7894].lease == 3600)
r.open = {}; clock = clock + 901; r.how.ip = '84.12.3.5'         -- the router forgot everything and got a new address: a quarter of an hour later it is right again
for _ = 1, 300 do step(d, r) end
assert(d.state == 'open' and r.open[7894] and d.ip == '84.12.3.5')
shut(d, r); assert(d.state == 'closed' and not next(r.open))
d, r = run({ip = IP, taken = {[7894] = true, [7895] = true}, only0 = true, chunked = true}); assert(d.state == 'open' and d.port == 7896 and r.open[7896].inside == 7894 and r.open[7896].lease == 0); shut(d, r); assert(not next(r.open))
d, r = run({ip = IP, taken = {[7909] = true}}, 7909); assert(d.state == 'open' and d.port == 7894 and r.open[7894].inside == 7909); shut(d, r)   -- goes round
d, r = run {ip = IP, delay = .25}; assert(d.state == 'open' and d.port == 7894); shut(d, r)      -- slow
for _, ip in ipairs {'100.72.1.1', '192.168.178.20', '10.0.0.4'} do
  d, r = run {ip = ip}; assert(d.state == 'failed' and d.text:find('provider') and not next(r.open)); shut(d, r)
end
d, r = run {ip = IP, never = 606}; assert(d.state == 'failed' and d.text:find('said no')); shut(d, r)
d, r = run {ip = IP, never = 501}; assert(d.state == 'failed' and d.text:find('said no') and #r.orders < 8); shut(d, r)
d, r = run {ip = IP, upnp = false}; assert(d.state == 'failed' and d.text:find('UPnP')); shut(d, r)      -- nobody answers
d, r = run {ip = IP, silent = true}; assert(d.state == 'failed'); shut(d, r)                    -- it takes the call and says nothing
for _, raw in ipairs {'', 'HTTP/1.1 200 OK\r\n\r\n', '\r\n\r\n', ('x'):rep(200000), 'HTTP/1.1 200 OK\r\nContent-Length: 99999999\r\n\r\nx', '\0\255\r\n\r\n<service><serviceType>'} do
  d, r = run {ip = IP, raw = raw}; assert(d.state == 'failed', #raw); shut(d, r)
end
for _, reply in ipairs {'', '\n', 'x\nLOCATION: http://8.8.8.8/x\r\n', 'x\nLOCATION: https://127.0.0.1/x\r\n', 'x\nLOCATION: http://router.example/x\r\n', ('\nLOCATION: '):rep(300), 'x\nLOCATION: http://127.0.0.1:99999999/\r\n'} do
  d, r = run {ip = IP, reply = reply}; assert(d.state == 'failed' and d.text:find('UPnP')); shut(d, r)
end
d, r = run {ip = IP, control = 'http://10.9.9.9:80/ctl/IPConn'}; assert(d.state == 'failed'); shut(d, r)   -- it sends us to another device
local plain = run; d, r = plain {ip = IP, control = 'ctl/IPConn'}; assert(d.state == 'open'); shut(d, r)

d, r = run {ip = IP, upnp = false, pmp = true}; assert(d.state == 'open' and d.ip == IP and d.port == 7894 and r.open[7894].inside == 7894); shut(d, r); assert(not next(r.open))
d, r = run {ip = IP, upnp = false, pmp = true, gives = 7900}; assert(d.state == 'open' and d.port == 7900); shut(d, r)
d, r = run {ip = IP, upnp = false, pmp = true, gives = 40000}; assert(d.state == 'failed' and not next(r.open)); shut(d, r)    -- does not fit in a code
d, r = run {ip = IP, upnp = false, pmp = true, refuse = true}; assert(d.state == 'failed' and d.text:find('said no')); shut(d, r)
d, r = run {ip = '100.64.0.9', upnp = false, pmp = true}; assert(d.state == 'failed' and d.text:find('provider')); shut(d, r)
for _, bad in ipairs {'\0\128', ('\0'):rep(12), '\0\128\0\3\0\0\0\0\1\2\3\4', ('\255'):rep(300)} do d, r = run {ip = IP, upnp = false, pmp = true, bad = bad}; assert(d.state == 'failed'); shut(d, r) end

r = router {ip = IP}                                             -- the app stops while the door opens, and while it is open
d = Door.open {port = 7894, now = now, nets = {}, gateways = {'127.0.0.1'}, ssdp = r.ports.ssdp, pmp = r.ports.pmp}; step(d, r)
local t = socket.gettime(); d:close(.3); assert(socket.gettime() - t < .5 and not next(d.sockets)); r.close()
assert(slowest < .1, slowest)
print(('nearby door tests passed (slowest step %.1f ms)'):format(slowest * 1000))
