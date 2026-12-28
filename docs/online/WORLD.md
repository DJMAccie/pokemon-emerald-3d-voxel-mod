# WORLD: random trades and battles over the internet (frozen design, 28 Dec 2026)

Status: a design with a working prototype. Nothing of it is in the app and nothing is online: that waits for a Cloudflare account of the owner.
D = `prototype/` next to this file: the sources, kept for later. `D/meet` is `prototype/cloud`, `D/app/src/world` is `prototype/app/world`, `D/patch` and the three new relay files are in `prototype/app`,
the tests are in `prototype/tests` (they come from a work folder: PROTOTYPE and WORK in the scripts stand for that folder, so they need new paths). Left out: `lua51.wasm` (`prototype/cloud/c/build.sh` makes it
from Lua 5.1.5) and `ready.bin` (`tools/build.mjs`). `words.txt` is the word list "naughty-words", CC BY 4.0. Nearby play itself is described by the code in app/src/relay and app/src/nearby.
Words: RUN = I ran it. READ = only read. GUESS = neither. AGENT = another agent ran it, I did not.

## 1. What the player gets
| | What | Which games | Needs somebody online? | When |
|---|---|---|---|---|
| A | **WONDER TRADE**: give a POKéMON, get one of a random player somewhere in the world | all 11 | no, it always works | first |
| B | **The whole world**: random live trades and battles with whoever is there | desks with a random partner: Gen 3. Union Room: all 11 | yes | second |
| C | **A friend far away**: a private place with a code of 6 letters | all 11 | the friend | third, small |

The idea is confirmed: one small meeting place in a free cloud (Cloudflare Worker + ONE Durable Object) runs our own Lua relay. No PC, no server to look after,
nothing of the engine's makers. All three use the same line and the same object, so the owner puts it online once.
Smooth means here: one row, no menus, no error pages. If the cloud is away, full, or not there yet, WONDER TRADE uses the local trade that already exists,
and nearby play does not change at all.

## 2. Decisions
1. One row WONDER TRADE, not two. The local one (app/src/link3d/Wonder.lua, agent WONDER) keeps its screens and texts; the world sits underneath it.
   Answer in time: a POKéMON of a player. No answer within 6 s and nothing given yet: the app makes one, as today. RUN: with the cloud down that took under 2 s.
2. The world is a button and a question, never automatic. Nearby comes first: else two friends on one sofa miss each other, and strangers need one yes.
3. One object for the whole planet. The free plan pays for one that is awake all day (11,059 of 13,000 GB-s), not for two. READ
4. Server = the SAME relay files in PUC Lua 5.1.5 as WebAssembly + one Lua file for lines and rooms (Meet.lua) + a thin worker.js. No second relay in JavaScript.
5. A break of up to 20 s stays invisible (both sides number and keep messages: Steady.lua, the same file on both sides). RUN
6. Strangers: no chat, no notes, no record mixing, no nickname of a stranger ever, name filter, block. Near and friend rooms keep everything.
7. A swap writes to disk once, in one step: old one in, new one out, result row. Everything before that may be lost without harm. RUN with real kills.
8. The journal of a swap lives 30 days, only for swaps (`ttl` per entry). NOT for all trades as the RANDOM prototype did: that would lock a POKéMON of a dead
   nearby trade for 30 days. The server keeps results 90 days.
9. The house (a POKéMON made by the app) gives with chance 1/(n+1), n = real ones that this player can get, until the pool has 200. RUN, 600 swaps:
   2 players 51% real, 3 players 89%, 6 or more 94%. The old rule (up to 40 in the pool) made real ones rare exactly when few people play.
10. No engineVersion check in the world. The header `X-E3D: 1` is Relay.RULES; another number = "please update".

## 3. How it fits together
    WONDER TRADE (Wonder.lua) -> Swap.once -> Link.side() --+
    Nearby.world() -> engine Client.lua -> Link.connect() --+-> Link -> thread: Line + Ws + Steady ==internet==> worker.js -> Meet.lua -> Pool.lua (swaps)
    Outcome.lua (how did it end?) -> Link.side() -----------+                                                                         -> Relay.lua (world, one per code)

## 4. Files and owners
Copy from D/app/src; for files that exist, apply D/patch/{relay,nearby,link3d}.diff (RUN: they apply to the project of 08:50 UTC; if one no longer does, take the
meaning, not the lines).

| Owner | Files | What |
|---|---|---|
| CLOUD | new folder `cloud/` = D/meet: `src/{worker.js,lua.js,lua51.wasm,ready.bin}`, `lua/{main,boot}.lua`, `c/`, `tools/build.mjs`, `tools/workerd.sh`, `wrangler.jsonc`, `package.json` (wrangler pinned), `check.sh` (new); `app/src/relay/{Meet,Pool}.lua` | the meeting place |
| RELAY | `app/src/relay/{Relay,Direct}.lua` (28 diff lines), new `World.lua` | pool hook, `newId`, `world`/`tag`, parts loaded at the end, no HELLO time-out for a line that only swaps, block in SET PIN |
| LINE | new `app/src/world/{Line,Link,Steady,Ws,Thread}.lua` | the connection, in its own thread |
| SWAP | new `app/src/world/Swap.lua`; `Wonder.lua` (diff, together with WONDER); `Outcome.lua`; two lines in assemble.sh | WONDER TRADE over the world |
| NEARBY | `app/src/nearby/Nearby.lua` (diff, 69 lines), new `app/src/world/World.lua` | near <-> world <-> friend |
| LAUNCHER | `Pages.lua`, new `app/src/world/{Safe,Words}.lua`, `words.txt`, credits | Online page, warning, block list |
| INGAME | `Field3.lua` | the question when nobody is near |

`cloud/` must hold the built files (wasm and ready.bin, 1.2 MB): Cloudflare only packs them, it does not build them. **After every change in app/src/relay or
app/src/world/{Steady,Words}: `node cloud/tools/build.mjs gen1recomp app`.** Same input gives the same bytes (RUN), so a test can compare them. Make that test.

### Changes in the engine (assemble.sh; the build must stop when an anchor is gone)
- `src/online/union/TradeTxn.lua`: `(tonumber(e.at) or 0) > Txn.JOURNAL_TTL` -> `(tonumber(e.at) or 0) > (tonumber(e.ttl) or Txn.JOURNAL_TTL)`; and
  `digest = digest, at = now(),` -> `digest = digest, at = now(), ttl = self.prep and self.prep.ttl,`. RUN. `inOpenTrade` in Wonder.lua must use `e.ttl` too.
- `main.lua`, beside Nearby.update: `local w = package.loaded["src.world.Link"]; if w then pcall(w.pump) end`; Link.wake() in love.focus(true); Link.quit() in love.quit.
- START row for Gen 1/2 and the row in Field3: agent WONDER does that already. Nothing extra.

## 5. Interfaces
**Swap.lua** `job = Swap.once(game, { version, link, name, adapter = a fresh Txn.newAdapter, index = place in the party })`, then `job.step(dt)` every frame until it gives
- `"done", { sent, received, trainer, name, evolved }`: swapped and saved. Same table as Wonder.swap.
- `"home"`: nothing was given: do the local trade. - `"no", text`: nothing was traded, show the text. - `"later"`: said yes, the answer is still on its way.
`Swap.PATIENCE = 6` s before the yes (safe to give up: nothing is on disk), `Swap.LONG = 20` s after it. It uses the engine's own OpenTrade controller without its screen.

**Wonder.lua** needs one new thing per generation: `ui.wait(text, fn)`: shows the text without a button and calls fn(dt) every frame until it is true.
Gen 3: `stay(text)`, the coroutine's wait, `M.close()`. Gen 1/2: a TextBox with `auto = { delay = <long>, tick = ... }` that is popped by us. NOT RUN on a real screen.

**Link.lua** `Link.setup{ends, extra}`, `Link.connect()` (Net-like object for Client.configure), `Link.side()` -> `{send, poll, open, close}` for swaps and outcomes; it dials by itself.
**World.lua** `World.DOORS` (empty = not open yet), `there()`, `target(code)`, `dial`, `newCode`, `readCode`, `link(side)`, `name(adapter)`.
**Nearby.lua** `Nearby.world(code or nil)`, `Nearby.near()`; state() also gives `world`, `friend`, `note`.

**On the wire** WebSocket, BINARY frames, path `/play` or `/play?room=BCDFGH`; headers `User-Agent: Emerald3D/<v>` (default agents can get error 1010, READ), `X-E3D: 1`,
`X-E3D-Who: <32 hex>` (made by chance once per install; the server only makes an 8-sign id of it). Every answer of ours has `x-e3d`; an answer without it is a Wi-Fi sign-in page.
426 = old app, 503 = full, 502 = again. Exception to add: 429 or a page with "error code: 1027" is Cloudflare's own "used up" -> `full`, not `portal`. READ, not built.
Swap messages (JSON lines): `e3d_swap_offer{n,gen,version,name,mon,plain,limit,fit}` -> `e3d_swap_deal{n,deal, mon+version+name | house}` -> `e3d_swap_take{deal,digest}`
-> `e3d_swap_done{deal,digest}`; also `e3d_swap_refuse{deal,why}`, `e3d_swap_no{why}`, `e3d_swap_stop`. After a crash: `e3d_outcome{room = deal, digest}` -> `commit | abort | unknown`.
A deal number is never used twice. Known number with ANOTHER digest = `abort` (I fixed this: it said "unknown", and that player waited for ever).

**Outcome.lua** order: own ledger, connected relay, nearby app with that instance, then the world. "unknown" from the world is not an answer. Swap numbers start with
the pool's own instance, so only the world is asked for those.

## 6. Limits
| Where | Limit |
|---|---|
| World | 200 players, 40 per Union Room; one friend room 8 players, 50 rooms, 20 new codes per address and hour |
| Swaps | 30 per player and hour, 120 per address and hour; a deal is held 60 s; at most 4 deals per offer; 3 players say "bad" = thrown away |
| Never your own back | whoever owns more than half of the pool (and 3 or more) gets one of the house; his oldest goes |
| Not accepted | eggs, held items and mail (as in the local trade), the last POKéMON that can battle, illegal moves, Mew/Deoxys without event mark. Before the National Dex: FR/LG No. 1-151, Emerald the Hoenn list |
| One address | 16 lines; 20,000 messages, then 4 per second |
| Silence | app speaks every 15 s in a game, 50 s when standing; server hangs up after 40 / 120 s, keeps the place 25 s |
| Settings in wrangler.jsonc | `LIMITS {"COMMITS_BURST":200}`, PLAYERS 200, PER_IP 16. Never set DEBUG there |

**How many players does free carry?** Cloudflare: 100,000 requests a day; the rule "20 messages = 1" is documented for the BILL only, not for the free limit (READ). So count 1:1:
- a swap = 1 connection + 2 to 3 messages (RUN: 43 messages for 18 visits): more than 20,000 swaps a day. Swaps will never be the problem.
- standing in the world = 72 messages per hour (RUN), a battle about 30 (scripted, RUN) to 65 (AGENT's estimate): about 500 player-hours a day = 20 people all day long,
  or 80 in 6 busy hours. If 20:1 does count, it is 20 times more.
- Used up: until 00:00 UTC (01:00 in the Dutch winter) the world says "full", WONDER TRADE is local, nearby works. No bill can come on the free plan (READ). Way out later: $5 a month.

## 7. Texts (exact)
WONDER TRADE, first visit when the world exists (without a world the old text stays):
> Give one of your POKéMON away and get a random one back! / With internet it comes from another player, somewhere in the world. Without internet the game makes one. /
> That player sees your TRAINER name and this POKéMON. Nothing else. / Your game is saved at once: there is no way back.

Waiting: `Looking for a POKéMON of another player...`   Later: `The answer is still on its way. / Your new POKéMON comes by itself, as soon as there is internet.`
Not traded: `The swap didn't happen. Your POKéMON is still here.` | `That was a lot of swaps. Please wait a little.` | `This POKéMON can't be swapped.` | `The game couldn't be saved, so nothing was swapped.`

START > ONLINE > TRADE / BATTLE / UNION ROOM, nobody near after 6 s: `Nobody is near you. Look in the whole world?` YES/NO (NO first; only when the world exists).
At a desk in the world, 20 s alone: `Nobody is here right now. WONDER TRADE works also when you are alone.`

Online page: `The whole world` / `Trade and battle with trainers you do not know.` [Go]; before it is online: `Not open yet. Near you works now.` without a button.
`A friend far away` / `With a short code.` [Code]. In the world: `You are in the world.` / `Nobody else is here right now.` | `One other trainer is here. Press Play, then meet in the game.` | `%d other trainers are here. ...` [Go back]
Code page: `Make a code` / `Then say it to your friend.` [Make]; `I have a code` / `Type the 6 letters of your friend.` [Type]; `Waiting for your friend.`; `Your friend is here.`
Once, before the first time in the world: `In the world you meet strangers.` / `They see your trainer name, your game and your Pokemon. Nothing else.` / `There is no chat. A trade is for ever.` /
`Never use your real name in a name.` / `Is somebody not nice? Go to Trainers you met and press Block.` [Back] [I understand]
Problems: the table Link.TEXT and World.NOT_YET, as they are. Moving during a battle: `Finish your battle or trade first.`
Leave out "you hear it when somebody comes" (PATH's text): there is no such sound.

Privacy text (README and one tap away on the Online page): `Online in the world we send: your trainer name, your game, your team, and a random number of this app. No account, no ads, no tracking. A POKéMON that you give away stays
in the pool until somebody gets it. Results of trades are deleted after about 90 days. Cloudflare carries the messages and sees your internet address; other players never see it.` Not legal advice.

## 8. What the owner does, once
Steps 2-6 READ in Cloudflare's own documentation; the names of buttons can differ a little. Do this only after `cloud/` is on GitHub in `main`.
1. Go to dash.cloudflare.com/sign-up. E-mail and password. Open the mail and confirm. Never choose a paid plan; the documentation asks for no card.
2. **Workers & Pages**. At "Your subdomain" press **Change** and choose a neutral name, for example the name of the app. Everybody can see it, so not your own name.
3. **Create application** > **GitHub**. Log in at GitHub, choose **Only select repositories** and this one repository.
4. Pick the repository. Name: `emerald3d-world` (must be exactly this). Root directory: `cloud`. Leave the rest. **Save and Deploy**. Wait for the green tick.
5. **Settings** > **Build** > **Build watch paths**: change `*` into `cloud/*`. Without this every change in the project throws all players out for a moment.
6. Open the address that it shows, `https://emerald3d-world.<your name>.workers.dev`. You see "Emerald 3D meeting place". Send us that address.
Then we: run `cloud/check.sh <address>`, put the address in `World.DOORS`, make new apps. Players do nothing. Afterwards nothing has to stay on and nothing has to be renewed.

## 9. Before that is done
`World.DOORS` is empty: WONDER TRADE works in all 11 games (made by the game), nearby play works completely, the button says "Not open yet". So everything can be built,
merged and released now. The code for a friend through the router (12 signs, the design of nearby play) stays as long as there is no world and disappears from the page when there is one.

## 10. Tests without any account
Cloudflare's real runtime `workerd` (npm, own folder) runs our worker locally with real storage: `cloud/tools/workerd.sh <port> <folder>`. Tools to take over from D:
| Test | Command in D | My result |
|---|---|---|
| WONDER TRADE through the real line; server killed with kill -9, app crashes, cut lines; count every POKéMON | random/run.sh once `<gen> <seed> <s> <port>` (also `real`) | see below: 0 lost, 0 double |
| The row itself: no world, world, world down | random/run.sh talk `<gen> <port>` | ok, Gen 1/2/3 |
| 8 battles and trades on 5 bad roads | path/poc/roads.sh | 40 of 40; again after the merge with today's relay: 16 of 16 (cuts, silent holes) |
| Server killed around a live trade | cloud/peers/restart.lua | 16 of 16 "commit", 11 of 11 "abort"; back in 1.7 s |
| near, world, friend code, cloud down/full/old/portal | path/test/places_real.lua | all ok |
| Line, rules for strangers, AUTO pairs | path/test/{line,rules}_test.lua, random/test/auto.lua | ok; ok; 60 pairs, 0 wrong |
| Project's own relay, nearby and field tests with the changes in | app/tests | all 12 pass |
| Packing by Cloudflare's tool | wrangler deploy --dry-run | ok, 392 KB packed |
Swap runs with real kills (21 runs of 70-90 s): 16,909 swaps, 676 server kills, 2,170 app crashes, 946 cut lines: nothing lost, nothing double. Six short runs after the last changes: the same.
The same counting without a real line (random/run.sh soak) can see mistakes: without the journal, without taking the given one out, or with a late write it reports losses and copies. One mistake it did
NOT catch in my run: leaving out the save before the offer. So that save must never be removed; random/run.sh cases tests it directly (18, 19 and 22 checks passed for Gen 1, 2, 3).
**Still to write:** a swap while the same app stands in the world (one line, two users); real screens under xvfb; Safe/Words in the app; `check.sh`; "ready.bin is up to date".

`cloud/check.sh <address>` (after the deploy, no account): 1. `curl -A Emerald3D/1 http://<address>/` = 200, no redirect, has `x-e3d`. 2. The upgrade gives 101 on 443, 80 and 8080.
3. Two made-up players do one swap and one trade through the real internet. 4. The next day: compare the dashboard's number of requests with ours; that settles 20:1.

## 11. NOT PROVEN, most important first
1. **Plain ws:// at *.workers.dev.** Windows, Mac and iPhone have no TLS in our app, Android has (`love.system.tlsOpen`, READ). Cloudflare documents port 80 and 8080 for sites in general,
   says nothing about workers.dev; two known projects say it works (READ by FACTS). Doors in this order: 443 with TLS where it exists, 80, 8080.
   If it is refused: TLS per device behind the same six `gen1tls_*` functions: Windows = the engine's own native/tls_dial built on a GitHub Windows machine, Mac and iPhone = one small
   native file in build_mac/build_ios. GUESS, 1 to 2 days, nothing tried. Until then those devices have the local WONDER TRADE. So: **deploy early and run check.sh before building stage B.**
2. How the free limit counts messages (section 6). 3. Processor time on the free plan: 30 s or 10 ms per message, the pages differ (READ); ours take 0.3 ms, rarely 10-22 ms (AGENT).
4. Real phones: sleep, Wi-Fi to mobile, networks with only IPv6. Real ROMs and real screens. Gen 3 swaps ran with Emerald data only.
5. Whether anybody is there. An empty world is the biggest risk for B; A does not have it.

## 12. Known weak spots that stay
- Without TLS the traffic can be read on the way. Never send anything secret; we do not.
- Who puts back an old save file has a copy. Hacked POKéMON that look legal pass. Both only end with accounts.
- Somebody hostile can use up the day. It costs nothing and nearby play goes on.
- A new version of `cloud/` cuts everybody for some seconds: running battles end, trades and the pool are safe. After an update of the engine run the swap test again (it uses OpenTrade and TradeTxn).
- When the answer comes "later", the POKéMON changes at a next start with internet; training of the old one in between is lost.
- The word filter is a list: "FVCK" passes. A blocked player who installs again is new.
- If the wasm stops with an error the object must reset itself (`ctx.abort()`). Not built yet; do it in worker.js.
- Credits to add: Lua (MIT), wasi-libc, word list "naughty-words" (CC BY 4.0).

## 13. Left out, and why
Hole punching (about 70%, shows addresses to strangers). A virtual trainer that trades with the normal messages (needs game data on the server; refused by the engine without a ROM). Swaps between generations
(later: the receiver's app would convert). Accounts, friends list, ranking, reports (nobody reads them). Chat with strangers. A second object, hibernation, an own domain. A choice of what you want back: then
it is a market, not a surprise. Held items in a swap: they go along on the server already, but the local trade can't give them back, and one rule is easier.

## 14. Order
1. CLOUD, RELAY, LINE, SWAP: stage A with `DOORS` empty. 2. Owner does section 8. 3. check.sh, then the address in the app: WONDER TRADE is worldwide.
4. NEARBY, LAUNCHER, INGAME: stage B and C (the server side is already there). Every stage can be released alone.
