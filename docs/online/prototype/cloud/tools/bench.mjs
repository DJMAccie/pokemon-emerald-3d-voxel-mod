// CPU per message, without network: node tools/bench.mjs <folder with recordings> <players> [rounds]
import { readFileSync } from "node:fs";
import { Lua } from "../src/lua.js";
import { Bot, records } from "./bots.mjs";
const [dir, n, rounds] = [process.argv[2], Number(process.argv[3]), Number(process.argv[4] || 3)];
const file = readFileSync(new URL("../src/ready.bin", import.meta.url));
const mod = new WebAssembly.Module(readFileSync(new URL("../src/lua51.wasm", import.meta.url)));
const inbox = [], times = {}, bots = [];
let saves = 0, outBytes = 0, outLines = 0;
const lua = new Lua(mod, file.buffer.slice(file.byteOffset, file.byteOffset + file.length), { send: (c, l) => { outLines++; outBytes += l.length; inbox.push([c, l]); }, drop: (c, w) => console.log("drop", c, w), log: (t) => console.log("log", t), save: () => { saves++; return true; } });
lua.start(JSON.stringify({ instance: "00c10d00", engineVersion: "0.4.20", maxPlayers: 1000, limits: { LINES_BURST: 1e9, BYTES_BURST: 1e12, COMMITS_BURST: 1e9 } }));
const rec = records(dir);
const time = (kind, f) => { const t = performance.now(); f(); (times[kind] ??= []).push(performance.now() - t); };
const say = (i) => (m) => { const line = JSON.stringify(m); time(m.type === "room_msg" ? "room_msg " + m.msg.type : m.type, () => lua.line(i, line)); };
const deliver = () => { while (inbox.length) { const list = inbox.splice(0); for (const [c, l] of list) bots[c - 1].hear(l); } };
for (let i = 1; i <= n; i++) { lua.open(i, "1.1.1." + i); const b = new Bot(i, say(i), rec); bots.push(b); b.hello(); deliver(); }
for (const b of bots) { b.join(); deliver(); }
const all0 = Object.values(times).flat().reduce((a, b) => a + b, 0);
console.log(n, "players in, plaza of", bots[0].plaza, "- all of it", all0.toFixed(0), "ms");
for (let r = 0; r < rounds; r++) for (const kind of ["battle", "trade"]) {
  for (const b of bots) { b.find(kind); deliver(); }
  let busy = true;
  while (busy) { busy = false; for (const b of bots) { if (b.step()) busy = true; } deliver(); time("tick", () => lua.tick()); deliver(); }
  for (const b of bots) { b.leave(); deliver(); }
  time("tick", () => lua.tick()); deliver();
}
const rows = Object.entries(times).map(([k, t]) => { t.sort((a, b) => a - b); return { what: k, n: t.length, avg_us: Math.round(1000 * t.reduce((a, b) => a + b, 0) / t.length), median_us: Math.round(1000 * t[t.length >> 1]), p99_us: Math.round(1000 * t[Math.floor(t.length * 0.99)]), max_ms: +t.at(-1).toFixed(2) }; });
console.table(rows.sort((a, b) => b.n * b.avg_us - a.n * a.avg_us).slice(0, 22));
const msgs = Object.entries(times).filter(([k]) => k !== "tick").flatMap(([, t]) => t);
console.log("messages", msgs.length, "average", (1000 * msgs.reduce((a, b) => a + b, 0) / msgs.length).toFixed(0), "us;", "matches", bots.reduce((a, b) => a + b.matches, 0), "commits", bots.reduce((a, b) => a + b.commits, 0), "saves", saves, "lines out", outLines, "MB out", (outBytes / 1e6).toFixed(1), JSON.stringify(lua.heap()));
