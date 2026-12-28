/* Emerald 3D, meeting place: PUC Lua 5.1.5 as one small WebAssembly module, with only what the relay needs.
   No files, no os, no io, no loading of machine code. JavaScript gives: send, drop, now, wall, random, save, log. GPL-3.0. */
#include <stdlib.h>
#include <string.h>
#include "lua.h"
#include "lauxlib.h"
#include "lualib.h"

#define HOST(name) __attribute__((import_module("host"), import_name(name)))
#define OUT(name) __attribute__((export_name(name)))

HOST("send") void host_send(int conn, const char *text, int len);
HOST("drop") void host_drop(int conn, const char *why, int len);
HOST("log") void host_log(const char *text, int len);
HOST("now") double host_now(void);                 /* seconds, only forward */
HOST("wall") double host_wall(void);               /* unix ms */
HOST("random") double host_random(void);           /* 32 random bits */
HOST("save") int host_save(const char *text, int len);   /* 1 = written */
HOST("find") int host_find(const char *name, int len);   /* the text is put in the box; its length, or -1 */

static lua_State *L;
static char *box; static int boxSize;
static int handlerRef;                              /* debug.traceback */
static size_t used, peak, limit = 96u << 20;

static void *take(void *ud, void *ptr, size_t osize, size_t nsize) {
  (void)ud;
  if (nsize == 0) { free(ptr); used -= osize; return NULL; }
  if (nsize > osize && used + (nsize - osize) > limit) return NULL;    /* Lua answers "not enough memory", the object lives on */
  void *p = realloc(ptr, nsize);
  if (p) { used += nsize - osize; if (used > peak) peak = used; }
  return p;
}

static int l_send(lua_State *l) { size_t n; int c = luaL_checkint(l, 1); const char *s = luaL_checklstring(l, 2, &n); host_send(c, s, (int)n); return 0; }
static int l_drop(lua_State *l) { size_t n; int c = luaL_checkint(l, 1); const char *s = luaL_optlstring(l, 2, "", &n); host_drop(c, s, (int)n); return 0; }
static int l_log(lua_State *l) { size_t n; const char *s = luaL_checklstring(l, 1, &n); host_log(s, (int)n); return 0; }
static int l_now(lua_State *l) { lua_pushnumber(l, host_now()); return 1; }
static int l_wall(lua_State *l) { lua_pushnumber(l, host_wall()); return 1; }
static int l_save(lua_State *l) { size_t n; const char *s = luaL_checklstring(l, 1, &n); lua_pushboolean(l, host_save(s, (int)n)); return 1; }
static int l_find(lua_State *l) { size_t n; const char *s = luaL_checklstring(l, 1, &n); int got = host_find(s, (int)n); if (got < 0) lua_pushnil(l); else lua_pushlstring(l, box ? box : "", got); return 1; }
static int l_random(lua_State *l) {                 /* 0..n-1, every number equally likely */
  double n = luaL_checknumber(l, 1), top, r;
  luaL_argcheck(l, n >= 1 && n <= 4294967296.0, 1, "1..2^32");
  top = 4294967296.0 - (double)((unsigned long long)4294967296.0 % (unsigned long long)n);
  do r = host_random(); while (r >= top);
  lua_pushnumber(l, (double)((unsigned long long)r % (unsigned long long)n));
  return 1;
}
static const luaL_Reg HOSTLIB[] = { {"send", l_send}, {"drop", l_drop}, {"log", l_log}, {"now", l_now}, {"wall", l_wall}, {"save", l_save}, {"find", l_find}, {"random", l_random}, {NULL, NULL} };

static const luaL_Reg LIBS[] = { {"", luaopen_base}, {LUA_TABLIBNAME, luaopen_table}, {LUA_STRLIBNAME, luaopen_string}, {LUA_MATHLIBNAME, luaopen_math}, {LUA_DBLIBNAME, luaopen_debug}, {NULL, NULL} };

static int panic(lua_State *l) { const char *s = lua_tostring(l, -1); host_log(s ? s : "panic", s ? (int)strlen(s) : 5); return 0; }

static int run(int nargs, int nres) {               /* 0 = good; the text of a mistake goes to the log */
  int base = lua_gettop(L) - nargs, bad;
  lua_rawgeti(L, LUA_REGISTRYINDEX, handlerRef);
  lua_insert(L, base);
  bad = lua_pcall(L, nargs, nres, base);
  lua_remove(L, base);
  if (bad) { size_t n; const char *s = lua_tolstring(L, -1, &n); if (s) host_log(s, (int)n); lua_pop(L, 1); }
  return bad;
}

OUT("boot") int boot(void) {
  const luaL_Reg *lib;
  if (L) { lua_close(L); used = 0; }
  L = lua_newstate(take, NULL);
  if (!L) return 1;
  lua_atpanic(L, panic);
  lua_gc(L, LUA_GCSTOP, 0);
  for (lib = LIBS; lib->func; lib++) { lua_pushcfunction(L, lib->func); lua_pushstring(L, lib->name); lua_call(L, 1, 0); }
  luaL_register(L, "host", HOSTLIB); lua_pop(L, 1);
  lua_getglobal(L, "debug"); lua_getfield(L, -1, "traceback"); handlerRef = luaL_ref(L, LUA_REGISTRYINDEX); lua_pop(L, 1);
  lua_newtable(L); lua_setglobal(L, "SOURCES");
  lua_gc(L, LUA_GCRESTART, 0);
  return 0;
}

OUT("room") char *room(int n) {                     /* where JavaScript may write n bytes */
  if (n > boxSize) { free(box); boxSize = n < 65536 ? 65536 : n + n / 4; box = malloc(boxSize); if (!box) boxSize = 0; }
  return box;
}

OUT("source") int source(int nameLen, int len) {    /* the box holds the name and then the text: SOURCES[name] = compiled function */
  int bad;
  lua_getglobal(L, "SOURCES");
  lua_pushlstring(L, box, nameLen);
  lua_pushfstring(L, "@%s", lua_tostring(L, -1));
  bad = luaL_loadbuffer(L, box + nameLen, len, lua_tostring(L, -1));
  lua_remove(L, -2);
  if (bad) { host_log(lua_tostring(L, -1), (int)strlen(lua_tostring(L, -1))); lua_settop(L, 0); return bad; }
  lua_settable(L, -3); lua_pop(L, 1);
  return 0;
}

OUT("ready") int ready(void) {                      /* runs SOURCES.main(): it loads all files and gives back the function that starts the relay */
  int bad;
  lua_getglobal(L, "SOURCES"); lua_getfield(L, -1, "main"); lua_remove(L, -2);
  bad = run(0, 1);
  if (bad) return bad;
  lua_setglobal(L, "begin");
  lua_pushnil(L); lua_setglobal(L, "SOURCES");
  lua_gc(L, LUA_GCCOLLECT, 0); lua_gc(L, LUA_GCCOLLECT, 0);
  free(box); box = NULL; boxSize = 0; peak = used;
  return 0;
}

OUT("start") int start(int len) {                   /* begin(text of the box) */
  lua_getglobal(L, "begin");
  lua_pushlstring(L, box, len);
  return run(1, 0);
}

/* onEvent(what, conn, text); what: 1 open, 2 line, 3 closed, 4 tick, 5 stop, 6 stats */
OUT("event") int event(int what, int conn, int len) {
  lua_getglobal(L, "onEvent");
  lua_pushinteger(L, what); lua_pushinteger(L, conn); lua_pushlstring(L, box ? box : "", len);
  return run(3, 0);
}

OUT("heap") double heap(int which) { return which ? (double)peak : (double)used; }
OUT("cap") void cap(double bytes) { limit = (size_t)bytes; }
