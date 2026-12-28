// Emerald 3D, meeting place: one Lua state in WebAssembly. No Cloudflare things here, so that node can run it too. GPL-3.0.
// The memory of a state in which all files are loaded is made once, by tools/build.mjs (src/ready.bin); a start only copies it.
const read = new TextDecoder(), write = new TextEncoder();

export class Lua {
  // module: WebAssembly.Module; ready: ArrayBuffer of ready.bin or { name: text }; host: { send(conn, line), drop(conn, why), log(text), save(text) -> bool }
  constructor(module, ready, host) {
    this.last = 0;
    this.pool = new Uint32Array(256);
    this.used = 256;
    const bytes = (at, len) => new Uint8Array(this.x.memory.buffer, at, len).slice(), text = (at, len) => read.decode(bytes(at, len));
    const env = {
      send: (conn, at, len) => host.send(conn, bytes(at, len)),
      drop: (conn, at, len) => host.drop(conn, text(at, len)),
      log: (at, len) => host.log(text(at, len)),
      now: () => (this.last = Math.max(this.last, Date.now() / 1000)),
      wall: () => Date.now(),
      random: () => {
        if (this.used === 256) { crypto.getRandomValues(this.pool); this.used = 0; }
        return this.pool[this.used++];
      },
      save: (at, len) => { try { return host.save(bytes(at, len)) ? 1 : 0; } catch (e) { host.log("save: " + e); return 0; } },
    };
    env.find = (at, len) => { const b = host.find(text(at, len)); return b ? this.put(b) : -1; };
    const imports = { host: env };
    for (const i of WebAssembly.Module.imports(module)) if (i.module !== "host") (imports[i.module] ??= {})[i.name] = () => 8;      // files: there are none
    this.x = new WebAssembly.Instance(module, imports).exports;
    if (ready instanceof ArrayBuffer) this.thaw(ready); else this.load(ready);
  }

  load(files) {
    this.x._initialize();
    if (this.x.boot()) throw new Error("no Lua");
    for (const [name, body] of Object.entries(files)) {
      const n = write.encode(name), b = write.encode(body);
      const at = this.x.room(n.length + b.length);
      const box = new Uint8Array(this.x.memory.buffer, at);
      box.set(n); box.set(b, n.length);
      if (this.x.source(n.length, b.length)) throw new Error("mistake in " + name);
    }
    if (this.x.ready()) throw new Error("the files do not load");
  }

  // memory <-> bytes: [size in 64 KiB pages, number of parts, (address, length)..., the parts]
  freeze() {
    const all = new Uint8Array(this.x.memory.buffer), parts = [], step = 1024;
    for (let at = 0; at < all.length; at += step) {
      if (all.subarray(at, at + step).every((b) => b === 0)) continue;
      const last = parts.at(-1);
      if (last && last[0] + last[1] === at) last[1] += step; else parts.push([at, step]);
    }
    const head = new Uint32Array([all.length / 65536, parts.length, ...parts.flat()]);
    const out = new Uint8Array(head.byteLength + parts.reduce((n, p) => n + p[1], 0));
    out.set(new Uint8Array(head.buffer));
    let to = head.byteLength;
    for (const [at, len] of parts) { out.set(all.subarray(at, at + len), to); to += len; }
    return out;
  }
  thaw(buffer) {
    const n = new Uint32Array(buffer, 4, 1)[0], head = new Uint32Array(buffer, 0, 2 + n * 2);
    const more = head[0] - this.x.memory.buffer.byteLength / 65536;
    if (more > 0) this.x.memory.grow(more);
    const all = new Uint8Array(this.x.memory.buffer);
    let from = head.byteLength;
    for (let i = 0; i < n; i++) { all.set(new Uint8Array(buffer, from, head[3 + i * 2]), head[2 + i * 2]); from += head[3 + i * 2]; }
  }

  put(text) {
    if (typeof text !== "string") { new Uint8Array(this.x.memory.buffer, this.x.room(text.length + 1), text.length).set(text); return text.length; }                                                  // text into the box; UTF-8 needs at most 3 bytes per sign
    const at = this.x.room(text.length * 3 + 1);
    return write.encodeInto(text, new Uint8Array(this.x.memory.buffer, at, text.length * 3)).written;
  }

  start(text) { if (this.x.start(this.put(text))) throw new Error("the relay did not start"); }
  open(conn, ip) { return this.x.event(1, conn, this.put(ip)); }
  data(conn, bytes) { return this.x.event(2, conn, this.put(bytes)); }
  closed(conn, how = "") { return this.x.event(3, conn, this.put(how)); }
  tick() { return this.x.event(4, 0, 0); }
  stop(why) { return this.x.event(5, 0, this.put(why)); }
  heap() { return { used: this.x.heap(0), peak: this.x.heap(1), wasm: this.x.memory.buffer.byteLength }; }
}
