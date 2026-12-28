-- Emerald 3D: the IPv4 networks this device is on: { { ip = "192.168.1.7", first = <number>, last = <number>, name = "en0" }, ... }
-- An address is a number here: Nets.text(number) = "a.b.c.d". Call list() in a thread: without getifaddrs it may ask for a name. GPL-3.0.
local Nets = {}

function Nets.text(n) return ("%d.%d.%d.%d"):format(math.floor(n / 16777216), math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256) end

-- The number of an address and its first part, or nil when it is not an address.
function Nets.number(ip)
  if type(ip) ~= "string" then return end
  local a, b, c, d = ip:match("^(%d%d?%d?)%.(%d%d?%d?)%.(%d%d?%d?)%.(%d%d?%d?)$")
  a, b, c, d = tonumber(a), tonumber(b), tonumber(c), tonumber(d)
  if a and a < 256 and b < 256 and c < 256 and d < 256 then return ((a * 256 + b) * 256 + c) * 256 + d, a end
end

-- Not on the internet: a home network, a device without a router, this device itself.
function Nets.private(ip)
  local n, a = Nets.number(ip)
  if not n then return false end
  local b = math.floor(n / 65536) % 256
  return a == 10 or a == 127 or (a == 172 and b >= 16 and b <= 31) or (a == 192 and b == 168) or (a == 169 and b == 254)
end

-- Can a friend far away reach this address? 100.64/10 is what a provider gives to homes that share one real address.
function Nets.public(ip)
  local n, a = Nets.number(ip)
  if not n then return false end
  local b = math.floor(n / 65536) % 256
  return a > 0 and a < 224 and not Nets.private(ip) and not (a == 100 and b >= 64 and b <= 127) and not (a == 192 and b == 0) and not (a == 198 and (b == 18 or b == 19))
end

-- The part of the net that is worth asking: at most the 254 places around `ip`, less when the mask is smaller.
function Nets.net(ip, mask, name)
  local n, a = Nets.number(ip)
  if not n or a == 127 or a == 0 or a >= 224 then return end
  local m, size = Nets.number(mask), 256
  if m and m > 0 then size = math.min(256, 4294967296 - m) end
  if size < 4 then return end                                  -- a VPN or the mobile network: one other end only
  local base = n - n % size
  return { ip = ip, first = base + 1, last = base + size - 2, name = name }
end

-- Is this address in one of these nets?
function Nets.has(list, ip)
  local n = Nets.number(ip)
  for _, net in ipairs(n and list or {}) do if n >= net.first and n <= net.last then return true end end
  return false
end

local function four(p) return ("%d.%d.%d.%d"):format(p[0], p[1], p[2], p[3]) end

-- Mac, iPhone, Linux, Android 7 and later. This also sees the hotspot of a phone, which a question for "my address" does not.
local function byInterface(ffi)
  pcall(ffi.cdef, [[
    struct e3d_ifaddrs { struct e3d_ifaddrs *next; char *name; unsigned int flags; uint8_t *addr; uint8_t *mask; uint8_t *broad; void *data; };
    int getifaddrs(struct e3d_ifaddrs **p); void freeifaddrs(struct e3d_ifaddrs *p); ]])
  local head = ffi.new("struct e3d_ifaddrs *[1]")
  if ffi.C.getifaddrs(head) ~= 0 then return {} end
  local out, p = {}, head[0]
  while p ~= nil do
    local a, flags = p.addr, p.flags
    if a ~= nil and flags % 2 == 1 and math.floor(flags / 8) % 4 == 0 then   -- up, not this device itself, not a tunnel
      local family = ffi.os == "OSX" and a[1] or a[0]                          -- LuaJIT calls an iPhone "OSX" too
      if family == 2 then out[#out + 1] = Nets.net(four(a + 4), p.mask ~= nil and four(p.mask + 4) or nil, ffi.string(p.name)) end
    end
    p = p.next
  end
  ffi.C.freeifaddrs(head[0])
  return out
end

-- Windows: a table of rows of 24 bytes: address, number of the interface, mask, ...
local function byTable(ffi)
  pcall(ffi.cdef, "unsigned long __stdcall GetIpAddrTable(void *table, unsigned long *size, int sorted);")
  local size = ffi.new("unsigned long[1]", 16384)
  local t = ffi.new("uint8_t[16384]")
  if ffi.load("iphlpapi").GetIpAddrTable(t, size, 0) ~= 0 then return {} end
  local out = {}
  for i = 0, math.min(ffi.cast("uint32_t *", t)[0], 600) - 1 do
    local row = t + 4 + i * 24
    out[#out + 1] = Nets.net(four(row), four(row + 8))
  end
  return out
end

-- What the system would send from, and what it knows about its own name.
local function bySocket()
  local socket = require("socket")
  local out = {}
  local u = socket.udp4()
  if u:setpeername("192.0.2.1", 9) then out[1] = Nets.net((u:getsockname())) end   -- a test address: nothing is sent
  u:close()
  local _, all = socket.dns.toip(socket.dns.gethostname())
  for _, ip in ipairs(type(all) == "table" and all.ip or {}) do out[#out + 1] = Nets.net(ip) end
  return out
end

function Nets.list()
  local ok, list = pcall(function()
    local ffi = require("ffi")
    return ffi.os == "Windows" and byTable(ffi) or ffi.os ~= "Windows" and byInterface(ffi) or {}
  end)
  if not ok or #list == 0 then ok, list = pcall(bySocket) end
  local out, seen = {}, {}
  for _, net in ipairs(ok and list or {}) do                    -- cable and Wi-Fi in the same net: once is enough
    if not seen[net.first] and #out < 6 then seen[net.first] = true; out[#out + 1] = net end
  end
  return out
end

return Nets
