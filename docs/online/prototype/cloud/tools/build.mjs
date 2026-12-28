// Emerald 3D, meeting place: loads the Lua files into a fresh Lua and keeps its memory in src/ready.bin. It follows require("...") from the first file, so nothing is forgotten.
// node tools/build.mjs <folder of the engine> <folder with our src/relay>   GPL-3.0.
import { readFileSync, writeFileSync, existsSync, readdirSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { Lua } from "../src/lua.js";
const here = dirname(dirname(fileURLToPath(import.meta.url)));
const [engine, ours] = process.argv.slice(2);
const files = { join: readFileSync(join(here, "lua/main.lua"), "utf8"), main: readFileSync(join(here, "lua/boot.lua"), "utf8") };
files.words = "return [==[" + readFileSync(join(ours, "src/world/words.txt"), "utf8") + "]==]";
const NOT = /^(Server|standalone)\.lua$/;                      // these need sockets
const lazy = new Set(["src.core.Logger", "src.core.Data"]);    // only used by the game, never by the relay
const todo = [...files.main.matchAll(/require\("([^"]+)"\)/g)].map((m) => m[1]);
for (const f of readdirSync(join(ours, "src/relay"))) if (f.endsWith(".lua") && !NOT.test(f)) todo.push("src.relay." + f.slice(0, -4));
while (todo.length) {
  const name = todo.pop();
  if (files[name] || lazy.has(name)) continue;
  const path = name.replaceAll(".", "/") + ".lua";
  const from = [ours, engine].map((d) => join(d, path)).find(existsSync);
  if (!from) throw new Error("not found: " + name);
  files[name] = readFileSync(from, "utf8");
  for (const m of files[name].matchAll(/require\(?\s*"([^"]+)"(?!\s*\.\.)/g)) todo.push(m[1]);
}
// things that PUC Lua 5.1 in the cloud does not have
for (const [name, text] of Object.entries(files)) {
  const code = text.replace(/--\[\[[\s\S]*?\]\]|--.*$/gm, "");
  for (const word of [/\bgoto\s+\w/, /::\w+::/, /\bbit\.\w/, /require\(?\s*"(bit|ffi|jit|socket)"/, /\bjit\./, /\bos\.\w/, /\bio\.\w/, /\btable\.(pack|unpack|new|clear|move)\b/, /\\x[0-9a-fA-F]{2}/, /\\z/, /\blove\./, /\d+(LL|ULL|i)\b/]) {
    const hit = code.match(word);
    if (hit) console.log(`note: ${name} uses ${hit[0]}`);
  }
}
const lua = new Lua(new WebAssembly.Module(readFileSync(join(here, "src/lua51.wasm"))), files, { log: (t) => console.log("lua:", t), send() {}, drop() {}, save: () => false, find: () => null });
const bytes = lua.freeze();
writeFileSync(join(here, "src/ready.bin"), bytes);
console.log(Object.keys(files).join(" "));
console.log(Object.values(files).reduce((n, t) => n + t.length, 0), "bytes of Lua ->", bytes.length, "bytes of memory;", JSON.stringify(lua.heap()));
