// node tools/trade_then_ask.mjs <port> <folder with recordings> trade | ask <room>
import { Bot, records } from "./bots.mjs";
const [port, dir, what, room] = process.argv.slice(2);
const open = () => new Promise((ok) => { const ws = new WebSocket(`ws://127.0.0.1:${port}/play`); ws.onopen = () => ok(ws); });
if (what === "ask") {
  const ws = await open();
  ws.onmessage = (e) => { console.log(e.data); process.exit(0); };
  ws.send(JSON.stringify({ type: "e3d_outcome", room, digest: room.slice(1) }));
} else {
  const bots = await Promise.all([1, 2].map(async (i) => { const ws = await open(); const b = new Bot(i, (m) => ws.send(JSON.stringify(m)), records(dir)); ws.onmessage = (e) => e.data.split("\n").forEach((l) => b.hear(l)); b.hello(); b.find("trade"); return b; }));
  let id;
  setInterval(() => { for (const b of bots) { id ||= b.room; b.step(); } if (bots.every((b) => b.commits)) { console.log(id); process.exit(0); } }, 5);
}
