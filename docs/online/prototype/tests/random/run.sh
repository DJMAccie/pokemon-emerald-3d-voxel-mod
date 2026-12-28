#!/bin/bash
# usage: run.sh <test> args...   (cwd = a copy of the engine, only read)
W=PROTOTYPE/random; T=$1; shift
cd WORK/ti/engine && LUA_PATH="$W/test/?.lua;;" exec luajit $W/test/$T.lua "$@"
