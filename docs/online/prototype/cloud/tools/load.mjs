// many players over real WebSockets: node tools/load.mjs <port> <folder with recordings> <players> <seconds> <messages per minute per player> <pid of workerd>
import { readFileSync } from "node:fs";
import { Bot, records } from "./bots.mjs";
const [port, dir, n, seconds, pace, pid] = process.argv.slice(2).map((v, i) => (i === 1 ? v : Number(v)));
const rec = records(dir), bots = [], delays = [];
const cpu = () => { const f = readFileSync(`/proc/${pid}/stat`, "utf8").split(") ")[1].split(" "); return (Number(f[11]) + Number(f[12])) * 10; };      // ms
const mem = () => Number(readFileSync(`/proc/${pid}/status`, "utf8").match(/VmRSS:\s+(\d+)/)[1]) / 1024;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const stats = async () => (await fetch(`http://127.0.0.1:${port}/debug/stats`)).json();
let sent = 0, closed = 0, opened = 0;
const c0 = cpu(), t0 = performance.now(), m0 = mem();
await Promise.all([...Array(n)].map(async (_, i) => {
  await sleep(i * 5);
  const ws = new WebSocket(`ws://127.0.0.1:${port}/play`);
  const bot = new Bot(i + 1, (m) => { sent++; ws.send(JSON.stringify(m)); }, rec);
  bot.onDelay = (us) => delays.push(us / 1000);
  bots.push(bot); bot.ws = ws;
  await new Promise((ok, bad) => { ws.onopen = ok; ws.onerror = () => bad(new Error("no connection")); ws.onclose = (e) => { closed++; if (closed < 5) console.log("closed", e.code, e.reason); }; });
  opened++;
  ws.onmessage = (e) => { for (const l of e.data.split("\n")) bot.hear(l); };
  bot.hello(); bot.join();
}));
await sleep(1500);
const c1 = cpu(), t1 = performance.now(), s1 = await stats();
console.log(`${opened} players in after ${((t1 - t0) / 1000).toFixed(1)} s: ${c1 - c0} ms CPU = ${((c1 - c0) / n).toFixed(2)} ms per player; memory ${m0.toFixed(0)} -> ${mem().toFixed(0)} MB, Lua ${(s1.heap.used / 1e6).toFixed(2)} MB; plaza of the last one: ${Math.max(...bots.map((b) => b.plaza))}`);
if (pace > 0) {
  const gap = 60000 / pace;
  bots.forEach((b, i) => {
    let kind = i % 4 < 3 ? "battle" : "trade", waits = 0;
    b.find(kind);
    b.timer = setInterval(() => {
      if (b.room) { waits = 0; if (!b.step()) { b.leave(); kind = kind === "battle" ? "trade" : "battle"; b.find(kind); } } else if (++waits > 100) { waits = 0; b.find(kind); }
    }, gap * (0.9 + Math.random() * 0.2));
  });
}
sent = 0; delays.length = 0;
const c2 = cpu(), s2 = await stats(), t2 = performance.now();
await sleep(seconds * 1000);
const c3 = cpu(), s3 = await stats(), t3 = performance.now();
for (const b of bots) clearInterval(b.timer);
delays.sort((a, b) => a - b);
const secs = (t3 - t2) / 1000, msgs = s3.in - s2.in;
console.log(`${secs.toFixed(0)} s of play: ${msgs} messages in (${(msgs / secs).toFixed(0)}/s, ${(msgs / n / secs * 60).toFixed(1)} per player per minute), ${s3.out - s2.out} lines out in ${s3.frames - s2.frames} frames, ${((s3.bytesOut - s2.bytesOut) / 1e6).toFixed(2)} MB; CPU ${c3 - c2} ms = ${((c3 - c2) / secs / 10).toFixed(2)} % of one core${msgs ? ", " + ((c3 - c2) * 1000 / msgs).toFixed(0) + " us per message, everything included" : ""}; matches ${bots.reduce((a, b) => a + b.matches, 0)}, commits ${bots.reduce((a, b) => a + b.commits, 0) / 2}; delay ms median ${delays[delays.length >> 1]?.toFixed(1)} p99 ${delays[Math.floor(delays.length * 0.99)]?.toFixed(1)} max ${delays.at(-1)?.toFixed(1)}; closed ${closed}; memory ${mem().toFixed(0)} MB, Lua ${(s3.heap.used / 1e6).toFixed(2)} (peak ${(s3.heap.peak / 1e6).toFixed(2)}, wasm ${(s3.heap.wasm / 1e6).toFixed(1)}) MB`);
for (const b of bots) b.ws.close(1000);
await sleep(1500);
console.log("after everybody left:", JSON.stringify(await stats()));
process.exit(0);
