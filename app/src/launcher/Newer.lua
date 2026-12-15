-- Emerald 3D: is there a newer version? Asks GitHub once per start, in a thread. Without internet nothing is shown.
-- It only tells the player; the new version is a new app that they download from PAGE. GPL-3.0.
local Fetch = require("src.net.Fetch")
local Semver = require("src.update.Semver")
local Newer = { PAGE = "https://github.com/DJMAccie/pokemon-emerald-3d-voxel-mod/releases" }
local LIST = "https://api.github.com/repos/DJMAccie/pokemon-emerald-3d-voxel-mod/releases?per_page=20"
local job

-- The highest version in GitHub's list, if it is higher than ours. A tag may have a tail: v0.3.0-alpha.
function Newer.pick(list, mine)
  local best
  for _, release in ipairs(type(list) == "table" and list or {}) do
    local version = type(release) == "table" and not release.draft and tostring(release.tag_name):match("^v?(%d+%.%d+%.%d+)")
    if version and Semver.compare(version, best or mine) > 0 then best = version end
  end
  return best
end

function Newer.ask()
  job = Fetch.get(LIST, { userAgent = "Emerald3D", accept = "application/vnd.github+json", maxSeconds = 8 })
end

-- The newer version, once the answer is there.
function Newer.version(mine)
  local answer = job and Fetch.poll(job)
  if not answer or answer.status == "pending" then return end
  Fetch.release(job)
  job = nil
  local ok, list = pcall(require("src.link.Json").decode, answer.body or "")
  local version = ok and Newer.pick(list, mine)
  print("[newer] " .. (version or answer.err and "no answer" or "none"))
  return version or nil
end

return Newer
