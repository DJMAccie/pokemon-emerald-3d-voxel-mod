// players for load tests: they speak like the real client (lines recorded from src/online/Client.lua during a battle or a trade)
import { readFileSync } from "node:fs";
const lines = (f) => readFileSync(f, "utf8").trim().split("\n").map((l) => JSON.parse(l)).filter((m) => m.type === "room_msg" && m.msg.type !== "game3_trade_confirm");
export function records(dir) { return { battle: [lines(dir + "/g3battle.host"), lines(dir + "/g3battle.guest")], trade: [lines(dir + "/g3trade.host"), lines(dir + "/g3trade.guest")] }; }
const P = (version) => ({ engine: 3, version, engineVersion: "0.4.20", apiVersion: 3, fingerprint: "abc", rulesetId: "g3_single", kind: "vanilla", rule: {} });
export class Bot {
  constructor(i, send, rec) { Object.assign(this, { i, send, rec, seq: 0, ack: 0, room: null, at: 0, inLines: 0, matches: 0, commits: 0, plaza: 0 }); }
  hello() {
    this.send({ type: "lobby_hello", protocol: 3, name: "BOT" + this.i, engineVersion: "0.4.20", platform: "linux", xgen: 1, profiles: [P("emerald")], presence: { where: "game", status: "idle", version: "emerald", engine: 3 } });
  }
  join() { this.send({ type: "plaza_join", kind: "union", profile: P("emerald"), avatar: this.avatar(), cap: 40, xgen: 1, caps: { battle: [3], trade: [3] } }); }
  avatar() { return { name: "BOT" + this.i, trainerId: this.i, gender: 0, version: "emerald", canLinkNationally: true }; }
  find(kind) { this.kind = kind; this.send({ type: "direct_queue", activity: kind === "battle" ? "battle_single" : "trade", ruleset: kind === "battle" ? "g3_single" : "g3_link", auto: true, profile: P("emerald"), avatar: this.avatar(), preview: [1] }); }
  hear(line) {
    this.inLines++;
    const m = JSON.parse(line);
    if (m.type === "ping") this.send({ type: "pong", t: m.t });
    else if (m.type === "match_start") { this.room = m.room; this.match = m.match; this.seat = m.seat; this.seq = this.ack = this.at = 0; this.matches++; this.play = this.rec[this.kind][m.seat]; this.confirmed = false; }
    else if (m.type === "room_msg" && this.room) { this.ack = m.seq; this.owes = true; if (m.msg.type === "game3_battle_hash") this.onDelay?.(performance.now() * 1000 - m.msg.turn); if (m.msg.type === "trade_commit") { this.commits++; } }
    else if (m.type === "room_closed") this.room = null;
    else if (m.type === "plaza_state") this.plaza = m.members.length;
  }
  step() {                                                     // one game message of the recording; false when it is over
    if (!this.room) return false;
    if (this.owes) { this.owes = false; this.send({ type: "room_ack", seq: this.ack }); }
    if (this.at < this.play.length) { const msg = this.play[this.at++].msg; if (this.onDelay && msg.type === "game3_battle_hash") msg.turn = Math.round(performance.now() * 1000); this.send({ type: "room_msg", seq: ++this.seq, msg }); return true; }
    if (this.kind === "trade" && !this.confirmed) { this.confirmed = true; this.send({ type: "room_msg", seq: ++this.seq, msg: { type: "game3_trade_confirm", digest: this.room.slice(1) } }); return true; }
    return false;
  }
  leave() { if (this.room) { this.room = null; this.send({ type: "room_leave" }); } }
}
