// Emerald 3D, meeting place: the door (Worker) and one object for the whole world (Durable Object) that runs our own Lua. It sleeps when nobody is
// connected. It keeps no names of players and no addresses, only the Pokemon that wait for a random swap and the numbers of trades. GPL-3.0.
import { DurableObject } from "cloudflare:workers";
import wasm from "./lua51.wasm";
import ready from "./ready.bin";
import { Lua } from "./lua.js";

const RULES = "1";                                             // the same number as Relay.RULES in the app
const say = (status, text, more) => new Response(text + "\n", { status, headers: { "x-e3d": RULES, ...more } });

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (env.DEBUG && url.pathname.startsWith("/debug/")) return env.WORLD.getByName("world").fetch(request);
    if (url.pathname !== "/play") return url.pathname === "/" ? say(200, "Emerald 3D meeting place") : say(404, "nothing here");
    if (request.headers.get("Upgrade")?.toLowerCase() !== "websocket") return say(400, "only for the app");
    if (request.headers.get("x-e3d") !== RULES) return say(426, "please update the app");
    try {
      return await env.WORLD.getByName("world").fetch(request);
    } catch (e) {                                              // the free amount of today is used up (it starts again at 00:00 UTC), or the object is being moved
      console.log("door: " + e);
      return /limit|exceed/i.test(String(e)) ? say(503, "full for today") : say(502, "try again");
    }
  },
};

const BUSY = 250, QUIET = 1000;                                // ms between two ticks
const SPARE = 20000, EACH = 4;                                 // messages that one address may use: so many at once, then so many per second
const read = new TextDecoder("latin1"), write = new TextEncoder();

export class World extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    this.sockets = new Map();                                  // number -> { ws, who }
    this.perIp = new Map();                                    // address -> { n: connections, left: messages, at }
    this.next = 1;
    this.count = { in: 0, out: 0, bytesIn: 0, bytesOut: 0, ticks: 0, starts: 0, errors: 0 };
  }

  start() {                                                    // only when somebody comes: it costs a few ms
    if (this.lua) return;
    const sql = this.ctx.storage.sql;
    sql.exec("CREATE TABLE IF NOT EXISTS kept (name TEXT PRIMARY KEY, text BLOB NOT NULL, at INTEGER NOT NULL) WITHOUT ROWID");
    const find = (name) => { const row = sql.exec("SELECT text FROM kept WHERE name = ?", name).toArray()[0]; return row && new Uint8Array(row.text); };
    const put = (name, text) => sql.exec("INSERT OR REPLACE INTO kept (name, text, at) VALUES (?, ?, ?)", name, text, Date.now());
    const number = (name) => {
      const old = find(name);
      if (old) return read.decode(old);
      const made = [...crypto.getRandomValues(new Uint8Array(4))].map((b) => b.toString(16).padStart(2, "0")).join("");
      put(name, write.encode(made));
      return made;
    };
    sql.exec("DELETE FROM kept WHERE name >= 'l:' AND name < 'l;' AND at < ?", Date.now() - 90 * 86400000);
    const set = { instance: number("instance"), poolInstance: number("poolInstance"), last: sql.exec("SELECT max(name) AS name FROM kept WHERE name >= 'l:' AND name < 'l;'").toArray()[0].name || undefined,
      players: Number(this.env.PLAYERS || 200), limits: JSON.parse(this.env.LIMITS || "{}") };
    this.salt = set.poolInstance + set.instance;
    this.lua = new Lua(wasm, ready, {
      send: (id, bytes) => { this.count.out++; this.count.bytesOut += bytes.length; try { this.sockets.get(id)?.ws.send(bytes); } catch { /* it is closing; the close event follows */ } },
      drop: (id, why) => this.end(id, 1000, why),
      log: (text) => { if (text === "\u0001empty") this.empty = true; else { this.count.errors++; console.log(text); } },
      find: (name) => {
        if (!name.endsWith("*")) return find(name);
        const parts = [], p = name.slice(0, -1);
        for (const row of sql.exec("SELECT name, text FROM kept WHERE name >= ? AND name < ?", p, p + "\uffff")) parts.push(write.encode(`${row.name} ${row.text.byteLength}\n`), new Uint8Array(row.text));
        const all = new Uint8Array(parts.reduce((n, b) => n + b.length, 0));
        let at = 0;
        for (const b of parts) { all.set(b, at); at += b.length; }
        return all;
      },
      // everything of one call or nothing. Cloudflare holds back every message that we send after it until it is safe on disk
      save: (bytes) => {
        this.ctx.storage.transactionSync(() => {
          for (let at = 0; at < bytes.length;) {
            const nl = bytes.indexOf(10, at), [what, name, n] = read.decode(bytes.subarray(at, nl)).split(" ");
            at = nl + 1;
            if (what === "P") { put(name, bytes.slice(at, at + Number(n))); at += Number(n); } else sql.exec("DELETE FROM kept WHERE name = ?", name);
          }
        });
        return true;
      },
    });
    this.lua.start(JSON.stringify(set));
    this.count.starts++;
  }

  end(id, code, why) {
    const s = this.sockets.get(id);
    if (!s) return;
    this.sockets.delete(id);
    s.who.n--;
    try { s.ws.close(code, String(why || "").slice(0, 60)); } catch { /* already closed */ }
  }

  pay(who, cost) {
    const now = Date.now();
    who.left = Math.min(SPARE, who.left + ((now - who.at) / 1000) * EACH) - cost;
    who.at = now;
    return who.left > 0;
  }

  tick = () => {
    this.timer = undefined;
    this.count.ticks++;
    this.empty = false;
    this.lua.tick();
    if (this.empty) this.perIp.clear(); else this.wake();       // nobody left: no timer, so the object can sleep
  };
  wake() { this.timer ??= setTimeout(this.tick, Date.now() - this.heard < 2000 ? BUSY : QUIET); }

  async fetch(request) {
    const url = new URL(request.url);
    if (this.env.DEBUG && url.pathname.startsWith("/debug/")) return this.debug(url);
    const ip = request.headers.get("CF-Connecting-IP") || "?", code = url.searchParams.get("room") || undefined, secret = request.headers.get("x-e3d-who") || "";
    if (code && !/^[A-Z]{6}$/.test(code)) return say(404, "no such code");
    const who = this.perIp.get(ip) || { n: 0, left: SPARE, at: Date.now() };
    if (who.n >= Number(this.env.PER_IP || 16) || !this.pay(who, 20)) return say(503, "too many connections");
    this.start();
    let id8;                                                   // the same app has the same 8 signs every day (a block keeps working); nobody can turn it round
    if (/^[0-9a-f]{32}$/.test(secret)) id8 = [...new Uint8Array(await crypto.subtle.digest("SHA-256", write.encode(this.salt + secret)))].slice(0, 4).map((b) => b.toString(16).padStart(2, "0")).join("");
    const { 0: client, 1: ws } = new WebSocketPair();
    ws.binaryType = "arraybuffer";
    ws.accept();
    const id = this.next++;
    this.sockets.set(id, { ws, who });
    this.perIp.set(ip, who);
    who.n++;
    ws.addEventListener("message", (event) => {
      this.heard = Date.now();
      if (typeof event.data === "string") return this.gone(id, 1003, "binary only");
      if (!this.pay(who, 1)) return this.gone(id, 1008, "too much");
      this.count.in++; this.count.bytesIn += event.data.byteLength;
      this.lua.data(id, new Uint8Array(event.data));
      this.wake();
    });
    ws.addEventListener("close", (event) => this.gone(id, 1000, "", event.code === 1000 ? "bye" : ""));
    ws.addEventListener("error", () => this.gone(id, 1011, ""));
    this.heard = Date.now();
    this.lua.open(id, JSON.stringify({ ip, code, who: id8 }));
    this.wake();
    return new Response(null, { status: 101, webSocket: client, headers: { "x-e3d": RULES } });
  }

  gone(id, code, why, how) {
    if (!this.sockets.has(id)) return;
    this.end(id, code, why);
    this.lua.closed(id, how);
    this.wake();
  }

  debug(url) {
    const sql = this.ctx.storage.sql;
    if (url.pathname === "/debug/stats") return Response.json({ ...this.count, sockets: this.sockets.size, awake: this.timer !== undefined, heap: this.lua?.heap(), pool: this.lua && sql.exec("SELECT count(*) AS n FROM kept WHERE name >= 'm:' AND name < 'm;'").one().n, swaps: this.lua && sql.exec("SELECT count(*) AS n FROM kept WHERE name >= 'l:' AND name < 'l;'").one().n });
    if (url.pathname === "/debug/rows") { this.start(); return Response.json(sql.exec("SELECT name, text FROM kept").toArray().map((r) => [r.name, read.decode(r.text)])); }
    if (url.pathname === "/debug/cut") { for (const [, s] of this.sockets) s.ws.close(1012, "test"); return new Response("ok"); }
    return new Response("?", { status: 404 });
  }
}
