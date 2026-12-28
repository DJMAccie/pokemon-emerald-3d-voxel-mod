-- Emerald 3D: ask the router to let a friend from far away in: UPnP (most home routers) and NAT-PMP (Apple and others). GPL-3.0.
-- Never waits: call step() often. .state = "opening" | "open" | "failed" | "closed"; open: .ip and .port on the internet; failed: .text for the player.
local socket = require("socket")
local Nets = require("src.nearby.Nets")
local Door = { LEASE = 3600, RENEW = 900, FIRST = 7894, LAST = 7909, SEARCH = 4, REPLY = 4, PMP = 0.3 }
Door.__index = Door
local SHARED = "Your internet provider shares your address with other homes, so a friend cannot reach you. Let your friend get a code instead."
local CLOSED = "Your router does not let apps open it. Turn on UPnP in the settings of the router, or let your friend get a code instead."
local FULL = "Your router said no. Let your friend get a code instead."
local WAN = "urn:schemas%-upnp%-org:service:WAN%u+Connection:%d"
local wait = coroutine.yield

-- opts: port = our door on this device, now() seconds; for tests: nets, gateways, ssdp and pmp (the two port numbers)
function Door.open(opts)
  local self = setmetatable({ inside = opts.port, now = opts.now, state = "opening", ssdp = opts.ssdp or 1900, pmp = opts.pmp or 5351, sockets = {} }, Door)
  self.nets = opts.nets or Nets.list()
  self.gateways = opts.gateways or {}
  if not opts.gateways then
    for _, net in ipairs(self.nets) do                          -- a router is nearly always the first or the last address
      table.insert(self.gateways, Nets.text(net.first)); table.insert(self.gateways, Nets.text(net.last))
    end
  end
  self.run = coroutine.create(self.work)
  return self
end

function Door:step()
  if coroutine.status(self.run) == "dead" then return end
  local ok, err = coroutine.resume(self.run, self)
  if not ok then self.state, self.text = "failed", CLOSED; print("[door] " .. tostring(err)) end
  if coroutine.status(self.run) == "dead" then for s in pairs(self.sockets) do s:close() end self.sockets = {} end
end

-- Take the hole in the router away again. It ends by itself after an hour, so there is no need to wait longer than `seconds`.
function Door:close(seconds)
  self.closing = true
  local over = self.now() + (seconds or 0)
  repeat self:step(); if seconds then socket.sleep(0.01) end until self.now() > over or coroutine.status(self.run) == "dead"
  if seconds then for s in pairs(self.sockets) do s:close() end self.sockets = {} end
end

function Door:keep(s) s:settimeout(0); self.sockets[s] = true; return s end
function Door:drop(s) self.sockets[s] = nil; s:close() end

-- ------------------------------------------------------------------ HTTP and SOAP, just enough for a router

-- One question. Gives the number of the answer, its text and our own address, or nil.
function Door:http(ip, port, text)
  local s, over = self:keep(socket.tcp4()), self.now() + self.REPLY
  local function talk()
    local ok, err = s:connect(ip, port)
    while not ok and err ~= "already connected" do
      if self.now() > over or (err ~= "timeout" and err ~= "Operation already in progress") then return end
      wait()
      local _, ready = socket.select(nil, { s }, 0)
      if ready[1] then ok, err = s:connect(ip, port) end
    end
    local own = s:getsockname()
    local at = 1
    while at <= #text do
      local last, err2, part = s:send(text, at)
      at = (last or part or at - 1) + 1
      if err2 and err2 ~= "timeout" or self.now() > over then return end
      if err2 then wait() end
    end
    local got = ""
    while true do
      local data, err3, part = s:receive(8192)
      got = got .. (data or part or "")
      if #got > 65536 then return end
      local head, body = got:match("^(.-\r\n)\r\n(.*)$")
      if head then
        local chunked = head:lower():find("transfer%-encoding:%s*chunked")
        local size = tonumber(head:lower():match("content%-length:%s*(%d+)"))
        if err3 == "closed" or (size and #body >= size) or (chunked and body:find("\r\n0\r\n\r\n$")) then
          if chunked then body = ("\r\n" .. body):gsub("\r\n%x+[^\r\n]*\r\n", "") end
          return tonumber(head:match("^HTTP/%d%.%d (%d+)")), body, own
        end
      end
      if err3 == "closed" or (err3 and err3 ~= "timeout") or self.now() > over then return end
      if not data then wait() end
    end
  end
  local code, body, own = talk()
  self:drop(s)
  return code, body, own
end

-- One order to the router. Gives the text of the answer and our own address, or nil and the number of the error.
function Door:order(r, name, args)
  local body = ('<?xml version="1.0"?>\r\n<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">'
    .. '<s:Body><u:%s xmlns:u="%s">%s</u:%s></s:Body></s:Envelope>\r\n'):format(name, r.service, args or "", name)
  local code, text, own = self:http(r.ip, r.port, ('POST %s HTTP/1.1\r\nHost: %s:%d\r\nContent-Type: text/xml; charset="utf-8"\r\nSOAPAction: "%s#%s"\r\n'
    .. 'Content-Length: %d\r\nConnection: close\r\n\r\n%s'):format(r.path, r.ip, r.port, r.service, name, #body, body))
  if code == 200 then return text, own end
  return nil, code and tonumber(text:match("<errorCode>%s*(%d+)")) or 0
end

-- ------------------------------------------------------------------ UPnP

local function url(text)                                        -- only a plain address in a private net
  local ip, port, path = tostring(text):match("^http://([%d%.]+):?(%d*)(/?[^%s\"<>]*)$")
  if ip and Nets.private(ip) then return ip, tonumber(port ~= "" and port or 80), path ~= "" and path or "/" end
end

-- The doors that a router offers: { ip, port, path, service }
function Door:services(location)
  local ip, port, path = url(location)
  if not ip then return {} end
  local code, text = self:http(ip, port, ("GET %s HTTP/1.1\r\nHost: %s:%d\r\nConnection: close\r\n\r\n"):format(path, ip, port))
  local out = {}
  for block in (code == 200 and text or ""):gmatch("<service>(.-)</service>") do
    local service, control = block:match("<serviceType>%s*(" .. WAN .. ")%s*<"), block:match("<controlURL>%s*(.-)%s*<")
    if service and control and #out < 4 then
      local ip2, port2, path2 = url(control)
      if not ip2 then ip2, port2, path2 = ip, port, control:gsub("^/?", "/", 1) end
      if ip2 == ip and not path2:find("[%s%c]") then out[#out + 1] = { ip = ip, port = port2, path = path2, service = service, upnp = true } end
    end
  end
  return out
end

function Door:mapUpnp(r)
  local text, own = self:order(r, "GetExternalIPAddress")       -- own = the address of this device as the router sees it
  local ip = text and text:match("<NewExternalIPAddress>%s*([%d%.]+)")
  if not ip or ip == "0.0.0.0" then return end                  -- this line of the router is not in use
  if not Nets.public(ip) then return false, SHARED end
  local lease, port, last = self.LEASE, self.port or self.inside, nil
  for _ = 1, 8 do
    local ok, err = self:order(r, "AddPortMapping", ("<NewRemoteHost></NewRemoteHost><NewExternalPort>%d</NewExternalPort><NewProtocol>TCP</NewProtocol>"
      .. "<NewInternalPort>%d</NewInternalPort><NewInternalClient>%s</NewInternalClient><NewEnabled>1</NewEnabled>"
      .. "<NewPortMappingDescription>Emerald 3D</NewPortMappingDescription><NewLeaseDuration>%d</NewLeaseDuration>"):format(port, self.inside, own, lease))
    if ok then r.mapped = port; return ip, port end
    if err == 725 and lease > 0 then lease = 0                  -- it only knows doors that stay open: we close it ourselves
    elseif err == 0 or err == 401 or err == 606 or err == last then break   -- no answer, or never
    else                                                        -- this number is taken: the next one
      port = port < self.LAST and port + 1 or self.FIRST
      if err ~= 718 then last = err end
    end
  end
  return false, FULL
end

-- ------------------------------------------------------------------ NAT-PMP

local function two(n) return string.char(math.floor(n / 256), n % 256) end
local function number(s, i) return s:byte(i) * 256 + s:byte(i + 1) end

function Door:askPmp(r, text)                                   -- three times, a little longer each time
  local u = self:keep(socket.udp4())
  u:setpeername(r.ip, self.pmp)
  local answer
  for try = 1, 3 do
    u:send(text)
    local over = self.now() + self.PMP * 2 ^ try
    while not answer and self.now() < over do
      wait()
      local got = u:receive()
      if got and #got >= 8 and got:byte(1) == 0 and got:byte(2) == text:byte(2) + 128 then answer = got end
    end
    if answer then break end
  end
  self:drop(u)
  return answer
end

function Door:mapPmp(r)
  local a = self:askPmp(r, "\0\0")
  if not a or #a < 12 or number(a, 3) ~= 0 then return end
  local ip = ("%d.%d.%d.%d"):format(a:byte(9, 12))
  if ip == "0.0.0.0" then return end
  if not Nets.public(ip) then return false, SHARED end
  local want = self.port or self.inside
  for _ = 1, 4 do
    local m = self:askPmp(r, "\0\2\0\0" .. two(self.inside) .. two(want) .. two(0) .. two(self.LEASE))
    if not m or #m < 16 or number(m, 3) ~= 0 then break end
    r.mapped = number(m, 11)
    if r.mapped >= self.FIRST and r.mapped <= self.LAST then return ip, r.mapped end
    self:unmap(r)                                               -- a number that does not fit in a code
    want = want < self.LAST and want + 1 or self.FIRST
  end
  return false, FULL
end

-- ------------------------------------------------------------------ the work

function Door:map(r) if r.upnp then return self:mapUpnp(r) end return self:mapPmp(r) end

function Door:unmap(r)
  if r.upnp then self:order(r, "DeletePortMapping", ("<NewRemoteHost></NewRemoteHost><NewExternalPort>%d</NewExternalPort><NewProtocol>TCP</NewProtocol>"):format(r.mapped))
  else self:askPmp(r, "\0\2\0\0" .. two(self.inside) .. two(0) .. two(0) .. two(0)) end
  r.mapped = nil
end

-- Find a router that opens a port. Gives it, or nil and why not.
function Door:search()
  local ears, seen, todo, why = {}, {}, {}, nil
  for i = 1, math.max(1, #self.nets) do
    local u = self:keep(socket.udp4())
    local ip = self.nets[i] and self.nets[i].ip
    if not ip or not u:setsockname(ip, 0) then u:setsockname("*", 0) end
    if ip then pcall(u.setoption, u, "ip-multicast-if", ip) end
    ears[i] = u
  end
  local start, asked = self.now(), 0
  while not self.closing and (self.now() < start + self.SEARCH or todo[1]) do
    if asked < 3 and self.now() >= start + asked then
      asked = asked + 1
      for i, u in ipairs(ears) do
        for _, kind in ipairs { "device:InternetGatewayDevice:1", "service:WANIPConnection:1", "service:WANPPPConnection:1" } do
          local text = ('M-SEARCH * HTTP/1.1\r\nHOST: 239.255.255.250:1900\r\nMAN: "ssdp:discover"\r\nMX: 1\r\nST: urn:schemas-upnp-org:%s\r\n\r\n'):format(kind)
          if self.nets[i] then u:sendto(text, "239.255.255.250", self.ssdp) end
          for _, ip in ipairs(self.gateways) do u:sendto(text, ip, self.ssdp) end
        end
        for _, ip in ipairs(self.gateways) do u:sendto("\0\0", ip, self.pmp) end
      end
    end
    for _, u in ipairs(ears) do
      for _ = 1, 16 do
        local text, ip, port = u:receivefrom()
        if not text and ip == "timeout" then break end
        local key = text and (port == self.pmp and #text >= 12 and text:sub(1, 2) == "\0\128" and ip or text:match("\n[Ll][Oo][Cc][Aa][Tt][Ii][Oo][Nn]:%s*(%S+)"))
        if key and not seen[key] and #todo < 8 then
          seen[key] = true
          todo[#todo + 1] = key == ip and { ip = ip } or { location = key }
        end
      end
    end
    local r = table.remove(todo, 1)
    if r then
      for _, one in ipairs(r.location and self:services(r.location) or { r }) do
        local ip, port = self:map(one)
        if ip then self.ip, self.port = ip, port; return one end
        if ip == false then why = port end
      end
    else wait() end
  end
  return nil, why or CLOSED
end

function Door:work()
  local r, why = self:search()
  if r then self.state = "open" elseif not self.closing then self.state, self.text = "failed", why; return end
  local again, fails = self.now() + self.RENEW, 0
  while not self.closing do
    wait()
    if self.now() > again then
      local ip, port = self:map(r)
      if ip then self.ip, self.port, fails = ip, port, 0 else fails = fails + 1 end
      if fails > 3 then self.state, self.text = "failed", CLOSED; return end
      again = self.now() + (ip and self.RENEW or 20)
    end
  end
  if r and r.mapped then self:unmap(r) end
  self.state = "closed"
end

return Door
