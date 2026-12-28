-- From the project root, luajit app/tests/nearby_code_test.lua. The code for a friend, and which networks are asked.
package.path = 'app/?.lua;gen1recomp/?.lua;' .. package.path
local Code, Nets = require('src.nearby.Code'), require('src.nearby.Nets')
math.randomseed(20261228)
local LETTERS = '0123456789ABCDEFGHJKMNPQRSTVWXYZ'
local function any()
  return {ip = Nets.text(math.random(0, 65535) * 65536 + math.random(0, 65535)), port = 7894 + math.random(0, 15), key = math.random(0, 65535)}
end
local function same(a, b) return b and a.ip == b.ip and a.port == b.port and a.key == b.key end
for _ = 1, 100000 do local t = any(); local c = Code.encode(t); assert(#c == 14 and same(t, Code.decode(c)), c) end
for _, t in ipairs {{ip = '0.0.0.0', port = 7894, key = 0}, {ip = '255.255.255.255', port = 7909, key = 65535}} do assert(same(t, Code.decode(Code.encode(t)))) end
for _ = 1, 300 do                                               -- every wrong character and every swap of neighbours is refused
  local c = Code.encode(any()):gsub('-', '')
  for i = 1, 12 do
    for n = 1, 32 do
      local l = LETTERS:sub(n, n)
      if l ~= c:sub(i, i) then assert(not Code.decode(c:sub(1, i - 1) .. l .. c:sub(i + 1)), c .. ' ' .. i .. l) end
    end
    local a, b = c:sub(i, i), c:sub(i + 1, i + 1)
    if b ~= '' and a ~= b then assert(not Code.decode(c:sub(1, i - 1) .. b .. a .. c:sub(i + 2)), c .. ' swap ' .. i) end
  end
end
local t = {ip = '203.0.113.7', port = 7895, key = 4242}; local c = Code.encode(t)
assert(same(t, Code.decode(' ' .. c:lower():gsub('-', ' - ') .. '\n')) and same(t, Code.decode((c:gsub('0', 'o'):gsub('1', 'L')))) and same(t, Code.decode((c:gsub('1', 'i')))))
for _, bad in ipairs {'', 'ABCD', c .. '0', ('0'):rep(12), ('U'):rep(12), ('\0'):rep(12), ('é'):rep(6), c:sub(1, 13) .. '!', ('A'):rep(1e6)} do
  local ok, why = Code.decode(bad); assert(ok == nil and type(why) == 'string', bad:sub(1, 20))
end
assert(Code.decode(nil) == nil and Code.decode({}) == nil)

local function range(ip, mask) local n = Nets.net(ip, mask); return n and Nets.text(n.first) .. ' ' .. Nets.text(n.last) end
assert(range('192.168.1.7', '255.255.255.0') == '192.168.1.1 192.168.1.254' and range('192.168.1.7') == '192.168.1.1 192.168.1.254')
assert(range('172.20.10.3', '255.255.255.240') == '172.20.10.1 172.20.10.14')           -- the hotspot of an iPhone
assert(range('10.1.2.3', '255.255.0.0') == '10.1.2.1 10.1.2.254' and range('10.1.2.3', '0.0.0.0') == '10.1.2.1 10.1.2.254')
assert(range('10.1.2.130', '255.255.255.128') == '10.1.2.129 10.1.2.254' and range('192.168.1.5', '255.255.255.252') == '192.168.1.5 192.168.1.6')
for _, m in ipairs {'255.255.255.255', '255.255.255.254'} do assert(not range('10.8.0.2', m)) end
for _, ip in ipairs {'127.0.0.1', '0.0.0.0', '239.1.1.1', '256.1.1.1', '1.2.3', '1.2.3.4.5', '', 'a.b.c.d', '1.2.3.4 '} do assert(not range(ip), ip) end
assert(not Nets.net(nil) and not Nets.number({}) and not Nets.private(nil))
for _, ip in ipairs {'10.0.0.1', '172.16.0.1', '172.31.9.9', '192.168.3.4', '169.254.1.1', '127.0.0.1'} do assert(Nets.private(ip) and not Nets.public(ip), ip) end
for _, ip in ipairs {'172.15.0.1', '172.32.0.1', '192.169.1.1', '100.64.0.1', '8.8.8.8', 'x'} do assert(not Nets.private(ip), ip) end
for _, ip in ipairs {'0.0.0.0', '100.64.0.1', '100.127.3.3', '192.0.0.4', '224.0.0.1', '255.255.255.255', '', '198.18.0.1'} do assert(not Nets.public(ip), ip) end
for _, ip in ipairs {'8.8.8.8', '100.63.0.1', '100.128.0.1', '84.12.3.4', '203.0.113.7'} do assert(Nets.public(ip), ip) end
for _, net in ipairs(Nets.list()) do                            -- the real networks of this computer
  local n = Nets.number(net.ip); assert(n >= net.first and n <= net.last and net.last - net.first < 254 and Nets.has({net}, net.ip))
end
assert(not Nets.has({Nets.net('192.168.1.7')}, '192.168.2.7') and not Nets.has({}, '1.1.1.1') and not Nets.has({Nets.net('192.168.1.7')}, 'x'))
print('nearby code tests passed')
