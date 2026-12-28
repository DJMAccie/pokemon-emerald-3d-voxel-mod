#!/bin/sh
# Builds src/lua51.wasm. $1 = folder of the wasi-sdk (24 was used), $2 = folder of lua-5.1.5/src (sha256 of the tar: 2640fc56...)
set -e
here=$(cd "$(dirname "$0")" && pwd); SDK=$1; LUA=$2
files=""
for f in lapi lcode ldebug ldo ldump lfunc lgc llex lmem lobject lopcodes lparser lstate lstring ltable ltm lundump lvm lzio lauxlib lbaselib ldblib lmathlib lstrlib ltablib; do files="$files $LUA/$f.c"; done
"$SDK/bin/clang" --target=wasm32-wasip1 -mexec-model=reactor ${OPT:--O3} -DNDEBUG -mbulk-memory -mnontrapping-fptoint -msign-ext \
  -mllvm -wasm-enable-sjlj -I"$LUA" $files "$here/glue.c" -lsetjmp \
  -Wl,--strip-all -Wl,-z,stack-size=1048576 -Wl,--initial-memory=4194304 -Wl,--max-memory=115343360 \
  -o "$here/../src/lua51.wasm"
ls -l "$here/../src/lua51.wasm"
