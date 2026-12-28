// how long does the first player wait? node tools/cold.mjs <port> <times>
import { spawn } from "node:child_process";
import { readFileSync, rmSync } from "node:fs";
const port = process.argv[2], times = Number(process.argv[3]);
const state = new URL("../../run/cold", import.meta.url).pathname;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const hello = JSON.stringify({ type: "lobby_hello", protocol: 3, name: "COLD", engineVersion: "0.4.20", profiles: [] });
const enter = () => new Promise((ok, bad) => { const t = performance.now(), ws = new WebSocket(`ws://127.0.0.1:${port}/play`); ws.onopen = () => ws.send(hello); ws.onerror = bad; ws.onmessage = () => { const d = performance.now() - t; ws.close(1000); ok(d); }; });
rmSync(state, { recursive: true, force: true });
const rows = [];
for (let i = 0; i < times; i++) {
  const p = spawn("tools/workerd.sh", [port, state], { cwd: new URL("..", import.meta.url).pathname, stdio: ["ignore", "ignore", "pipe"] });
  await new Promise((r) => p.stderr.once("data", r)); await sleep(300);
  const cpu = () => { const f = readFileSync(`/proc/${p.pid}/schedstat`, "utf8").split(" "); return 0; };
  const all = () => { let n = 0; for (const f of [readFileSync(`/proc/${p.pid}/stat`, "utf8")]) { const s = f.split(") ")[1].split(" "); n = (Number(s[11]) + Number(s[12])) * 10; } return n; };
  const c0 = all(), t0 = performance.now();
  await (await fetch(`http://127.0.0.1:${port}/`)).text();
  const door = performance.now() - t0, c1 = all();
  const first = await enter(), c2 = all();
  await sleep(100);
  const second = await enter();
  await fetch(`http://127.0.0.1:${port}/debug/evict`).catch(() => {});
  await sleep(50);
  const again = await enter();
  rows.push({ door_ms: +door.toFixed(1), first_player_ms: +first.toFixed(1), cpu_ms: c2 - c1, second_player_ms: +second.toFixed(1), new_object_warm_isolate_ms: +again.toFixed(1) });
  process.kill(p.pid, "SIGKILL"); await sleep(100);
}
console.table(rows);
