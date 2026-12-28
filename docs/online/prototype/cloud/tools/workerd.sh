#!/bin/bash
# the bare runtime, without wrangler: tools/workerd.sh <port> <state folder>; prints the process number
cd "$(dirname "$0")/.."; PORT=$1; STATE=$2; mkdir -p "$STATE"
cat > tools/bare-$PORT.capnp <<END
using Workerd = import "/workerd/workerd.capnp";
const config :Workerd.Config = (
  services = [ (name = "main", worker = .world), (name = "disk", disk = (path = "$STATE", writable = true)) ],
  sockets = [ (name = "http", address = "127.0.0.1:$PORT", http = (), service = "main") ],
);
const world :Workerd.Worker = (
  modules = [
    (name = "worker.js", esModule = embed "../src/worker.js"), (name = "lua.js", esModule = embed "../src/lua.js"),
    (name = "ready.bin", data = embed "../src/ready.bin"), (name = "lua51.wasm", wasm = embed "../src/lua51.wasm")${EXTRA_MODULES:-}
  ],
  compatibilityDate = "2026-12-01",
  bindings = [ (name = "WORLD", durableObjectNamespace = "World"), (name = "ENGINE", text = "0.4.20"), (name = "PLAYERS", text = "200"),
    (name = "PER_IP", text = "1000"), (name = "LIMITS", text = "$(echo "${LIMITS:-{\}}" | sed 's/"/\\"/g')"), (name = "DEBUG", text = "1") ],
  durableObjectNamespaces = [ (className = "World", uniqueKey = "world", enableSql = true) ],
  durableObjectStorage = (localDisk = "disk"),
);
END
BIN=$(ls WORK/world/cloud/cf/node_modules/@cloudflare/workerd-linux-64/bin/workerd)
echo $$ > "$STATE/../pid-$PORT"; exec $BIN serve tools/bare-$PORT.capnp
