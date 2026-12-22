#!/usr/bin/env python3
"""Emerald server: ONE invisible game that stays on; every agent sends its code and a list of places.

  tools/em_server.py start [n]     start the game (default 1); it stays on until `stop`
  tools/em_server.py stop [k]      stop all workers (or worker k)
  tools/em_server.py status        one line per worker, and who waits
  tools/em_server.py job --agent A --tree before|after|<abs src folder> [--mark PATTERN]   (jobs on stdin)

Job lines (stdin), one per picture or cell dump:
  shot MAP x y level yaw hour <abs png>
  range MAP x y level yaw x0,y0,x1,y1
  play <abs lua file> <abs out folder> [args]   a script that plays: Surf, Fly, a walk; for anything a still cannot show
     the file returns function(game, env); env: U (tests/drivers/util.lua: wait, hold, tap), args, camera, lib (= V.require),
     exports, say(fmt, ...), shot(name), build(map), step(n) = n frames with drawing (U.wait does not draw). Afterwards the game gets a fresh Lua state. At most 10 minutes.
     Examples: tools/drivers/play_surf.lua, tools/drivers/play_fly.lua
Answer: one line per job, in the same order: `<png> <seconds>s fallback=<n>` or the [OBJ]/[RMP] rows, or `error ...`.

Trees: before = the installed mod (QA profile), after = mod/ of the work tree, a folder = the installed mod with the files
of that folder on top (lib/, data/, wilds/, models/).

How it works: a worker is a game of tools/qa_power.sh with its own profile. A job locks a free worker, copies the files
that differ into that profile and sends {restart=...}: a fresh Lua state in the SAME process and window (4 s), so the app is
never launched again. ({swap=...} in the driver takes 0.4 s but big trees keep a wrong picture after it: not used.) While the server is on, tools/qa_*tryp.sh and qa_live.sh refuse
to start a second game (QA_OWN_GAME=1 overrules that). The same code at the same place gives the stored picture, without a game.
"""
import fcntl, hashlib, json, os, re, shutil, subprocess, sys, time

E = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
S = os.path.join(E, 'scratch', 'server')
AS = os.path.expanduser('~/Library/Application Support')
MAIN = os.path.join(AS, 'pokemon-love2d-rseqa', 'mods', 'emerald_3d_voxel_mod')
POWER = os.path.join(E, 'tools', 'qa_power.sh')
PARTS = ('lib', 'data', 'wilds', 'models')
FIRST_SLOT = 10          # profile pokemon-love2d-rseqa-p10, p11, ...
LEASE, LEASE_MAX = 4, 60  # a worker waits 4 s for the next job of the same agent, at most 60 s when others wait
CHUNK = 12               # pictures per turn
MAX_RSS = 3000           # MB: a game that grew past this gets a fresh Lua state (same process)
CACHE_MAX = 3000
WARM = "{map='EM_LITTLEROOT_TOWN',x=10,y=10,level=7,yaw=0,wait=150}"  # the fade of the new game ends here


def say(*a):
    print(*a, file=sys.stderr, flush=True)


def wdir(k):
    return os.path.join(S, 'w%d' % k)


def read(p, d=''):
    try:
        with open(p) as f:
            return f.read()
    except OSError:
        return d


def write(p, t):
    tmp = '%s.%d.tmp' % (p, os.getpid())
    with open(tmp, 'w') as f:
        f.write(t)
    os.replace(tmp, p)


def jload(p, d):
    try:
        return json.loads(read(p) or 'x')
    except ValueError:
        return d


def alive(pid):
    try:
        os.kill(int(pid), 0)
        return True
    except (OSError, ValueError):
        return False


def workers():
    return [k for k in range(1, 9) if os.path.exists(os.path.join(wdir(k), 'worker'))]


def running(k):
    return alive(read(os.path.join(wdir(k), 'live.pid')).strip()) and os.path.exists(os.path.join(wdir(k), 'ready'))


def profile(k):
    return os.path.join(AS, 'pokemon-love2d-rseqa-p%d' % (FIRST_SLOT + k - 1), 'mods', 'emerald_3d_voxel_mod')


# ---- trees: rel -> (absolute file, hash) ----
class Hashes:
    def __init__(self):
        self.path = os.path.join(S, 'sha.json')
        self.d = jload(self.path, {})
        self.new = False

    def of(self, p):
        st = os.stat(p)
        key = '%d:%d:%d' % (st.st_mtime_ns, st.st_size, st.st_ino)
        hit = self.d.get(p)
        if hit and hit[0] == key:
            return hit[1]
        with open(p, 'rb') as f:
            h = hashlib.sha1(f.read()).hexdigest()
        self.d[p] = [key, h]
        self.new = True
        return h

    def save(self):
        if self.new:
            write(self.path, json.dumps(self.d))
            self.new = False


def files_of(root):
    for part in PARTS:
        for d, dirs, names in os.walk(os.path.join(root, part)):
            dirs[:] = [x for x in dirs if x not in ('tests', 'tools', '__pycache__')]
            for n in names:
                if n.endswith('.lua'):
                    p = os.path.join(d, n)
                    yield os.path.relpath(p, root), p


def tree(spec, H):
    out = {}
    for rel, p in files_of(os.path.join(E, 'mod') if spec == 'after' else MAIN):
        out[rel] = (p, H.of(p))
    if spec not in ('before', 'after'):
        if not os.path.isdir(spec):
            raise SystemExit('error no such source folder: ' + spec)
        for rel, p in files_of(spec):
            out[rel] = (p, H.of(p))
    H.save()
    return out


def digest(t):
    return hashlib.sha1('\n'.join('%s %s' % (r, t[r][1]) for r in sorted(t)).encode()).hexdigest()[:16]


# ---- one worker ----
def lua(s):
    return "'" + str(s).replace('\\', '\\\\').replace("'", "\\'") + "'"


def send(k, body, timeout=240):
    o = wdir(k)
    seq = int(read(os.path.join(o, 'cmd.seq'), '0').strip() or 0) + 1
    write(os.path.join(o, 'cmd.seq'), str(seq))
    name = '%04d' % seq
    done = os.path.join(o, 'done', name + '.txt')
    if os.path.exists(done):
        os.remove(done)
    write(os.path.join(o, 'cmd', name + '.lua'), 'return ' + body + '\n')
    pid = read(os.path.join(o, 'live.pid')).strip()
    t0 = time.time()
    while not os.path.exists(done):
        if not alive(pid):
            raise RuntimeError('the worker stopped (%s)' % (read(os.path.join(o, 'exit_reason')).strip() or 'crash'))
        if time.time() - t0 > timeout:
            raise RuntimeError('no answer in %d s' % timeout)
        time.sleep(0.02)
    r = read(done).split('\n')
    os.remove(done)
    return [x for x in r if x]


def boot(k, t):
    """(Re)start worker k with tree t."""
    o = wdir(k)
    src = os.path.join(o, 'src')
    subprocess.run([POWER, 'stop', o], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    H = Hashes()
    base = {rel: H.of(p) for rel, p in files_of(MAIN)}
    H.save()
    over = [r for r in t if base.get(r) != t[r][1]]
    shutil.rmtree(src, ignore_errors=True)
    for r in over:
        os.makedirs(os.path.dirname(os.path.join(src, r)), exist_ok=True)
        shutil.copy2(t[r][0], os.path.join(src, r))
    os.makedirs(src, exist_ok=True)
    env = dict(os.environ, QA_POWER_SLOT=str(FIRST_SLOT + k - 1), QA_SRC=src, EM_IDLE='0', QA_LIMIT='0', EM_TOUR='1',
               EM_NODARK='1', EM_SERVER='1')
    log = open(os.path.join(o, 'boot.log'), 'w')
    r = subprocess.run([POWER, 'start', o, ' '.join(over)], env=env, stdout=log, stderr=log, stdin=subprocess.DEVNULL,
                       start_new_session=True)
    log.close()
    if r.returncode != 0 or not running(k):
        raise RuntimeError('worker %d does not start: %s' % (k, read(os.path.join(o, 'boot.log'))[-600:]))
    send(k, WARM)
    write(os.path.join(o, 'tree.json'), json.dumps({r: t[r][1] for r in t}))
    pid = read(os.path.join(o, 'game.pid')).strip()
    if pid:
        subprocess.Popen(['caffeinate', '-dimsu', '-w', pid], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                         stdin=subprocess.DEVNULL, start_new_session=True)


def fresh(k, files=()):
    """All code of the profile fresh from disk in the SAME process and window: no launch."""
    o = wdir(k)
    root = os.path.dirname(os.path.dirname(profile(k)))
    rl = os.path.join(o, 'run.log')
    at = os.path.getsize(rl) if os.path.exists(rl) else 0
    r = send(k, '{restart={files={%s},profile=%s}}' % (','.join(lua(x) for x in files), lua(root)))
    if r[0] != 'ok':
        raise ValueError(r[0])
    t0 = time.time()
    time.sleep(0.3)
    while not running(k):
        if not alive(read(os.path.join(o, 'live.pid')).strip()):
            raise RuntimeError('the game stopped during a fresh start')
        if time.time() - t0 > 240:
            raise RuntimeError('no fresh start in 240 s')
        time.sleep(0.05)
    r = send(k, '{status=true}')
    send(k, WARM)
    with open(rl, errors='replace') as f:
        f.seek(at)
        new = f.readlines()
    bad = [l.strip() for l in new if 'scene fallback:' in l]
    if bad or 'modules_count=0' in r:  # the mod did not load: say why, and never give a flat picture
        raise ValueError('error the mod does not load: ' + ' | '.join(bad[:2] or [l.strip() for l in new if re.search('error|failed', l, re.I)][:4]))


def sync(k, t):
    """Make worker k run tree t. Returns a word for the log."""
    o = wdir(k)
    if not running(k):
        boot(k, t)
        return 'boot'
    have = jload(os.path.join(o, 'tree.json'), {})
    change = [r for r in t if have.get(r) != t[r][1]]
    gone = [r for r in have if r not in t]
    if not change and not gone:
        return 'same'
    prof = profile(k)
    # code that does not load, or a stop halfway: the next job copies these files again
    write(os.path.join(o, 'tree.json'), json.dumps(dict({r: h for r, h in have.items() if r not in change}, **{r: '-' for r in gone})))
    for r in change:
        p = os.path.join(prof, r)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        shutil.copyfile(t[r][0], p + '.new')
        os.replace(p + '.new', p)
    for r in gone:
        try:
            os.remove(os.path.join(prof, r))
        except OSError:
            pass
    fresh(k, change)
    write(os.path.join(o, 'tree.json'), json.dumps({r: t[r][1] for r in t}))
    return 'fresh state, %d files' % len(change + gone)


# ---- a fair turn on a worker ----
class Turn:
    def __init__(self, agent):
        self.agent = agent
        self.q = os.path.join(S, 'queue')
        os.makedirs(self.q, exist_ok=True)

    def take(self):
        ticket = os.path.join(self.q, '%d.%d.%s' % (time.time() * 1000, os.getpid(), self.agent))
        write(ticket, '')
        said = time.time()
        try:
            while True:
                waiting = []
                for n in sorted(os.listdir(self.q)):
                    if n.endswith('.tmp'):
                        continue
                    if alive(n.split('.')[1]):
                        waiting.append(n)
                    else:
                        try:
                            os.remove(os.path.join(self.q, n))
                        except OSError:
                            pass
                first = waiting and waiting[0] == os.path.basename(ticket)
                ks = workers()
                if not ks:
                    raise SystemExit('error the Emerald server is off: tools/em_server.py start')
                mine = [k for k in ks if self.lease(k).get('agent') == self.agent]
                for k in mine + ([x for x in ks if x not in mine] if first else []):
                    le = self.lease(k)
                    now = time.time()
                    held = le.get('until', 0) > now
                    if held and le.get('agent') != self.agent:
                        continue
                    if held and len(waiting) > 1 and not first and now - le.get('since', now) > LEASE_MAX:
                        continue  # long enough in a row: behind the others
                    f = open(os.path.join(wdir(k), 'lock'), 'w')
                    try:
                        fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)
                    except OSError:
                        f.close()
                        continue
                    self.k, self.f = k, f
                    self.since = le.get('since', now) if held and le.get('agent') == self.agent else now
                    return k
                if time.time() - said > 30:
                    said = time.time()
                    say('server: place %d of %d; this waits by itself' % (
                        waiting.index(os.path.basename(ticket)) + 1 if os.path.basename(ticket) in waiting else 0, len(waiting)))
                time.sleep(0.15)
        finally:
            try:
                os.remove(ticket)
            except OSError:
                pass

    def lease(self, k):
        return jload(os.path.join(wdir(k), 'lease.json'), {})

    def give(self):
        write(os.path.join(wdir(self.k), 'lease.json'),
              json.dumps({'agent': self.agent, 'since': self.since, 'until': time.time() + LEASE}))
        self.f.close()


def rss(k):
    pid = read(os.path.join(wdir(k), 'game.pid')).strip()
    r = subprocess.run(['ps', '-o', 'rss=', '-p', pid or '0'], capture_output=True, text=True).stdout.strip()
    return int(r) // 1024 if r else 0


def log(line):
    with open(os.path.join(S, 'server.log'), 'a') as f:
        f.write(time.strftime('%H:%M:%S ') + line + '\n')


def body(j):
    if j[0] == 'play':
        return '{play=%s,out=%s,args=%s}' % (lua(j[1]), lua(j[2]), lua(' '.join(j[3:])))
    m, x, y, level, yaw = j[1:6]
    b = 'map=%s,x=%d,y=%d,level=%d,yaw=%.5f' % (lua(m), int(x), int(y), int(level), float(yaw))
    if j[0] == 'shot':
        return '{%s,hour=%s,shot=%s}' % (b, float(j[6]), lua(j[7]))
    return '{%s,range=%s}' % (b, lua(j[6]))


def run_jobs(agent, spec, jobs, mark=None):
    H = Hashes()
    t = tree(spec, H)
    dg = digest(t)
    cache = os.path.join(S, 'cache')
    os.makedirs(cache, exist_ok=True)
    out = [None] * len(jobs)
    todo = []
    for i, j in enumerate(jobs):
        if j[0] == 'shot' and not mark:
            c = os.path.join(cache, dg + '_' + hashlib.sha1(' '.join(j[1:7]).encode()).hexdigest()[:16] + '.png')
            if os.path.exists(c):
                os.utime(c)
                os.makedirs(os.path.dirname(j[7]), exist_ok=True)
                shutil.copyfile(c, j[7])
                out[i] = '%s 0.00s fallback=0' % j[7]
                continue
        todo.append(i)
    turn = Turn(agent)
    tries = 0
    while todo:
        k = turn.take()
        part = todo[:CHUNK]
        t0 = time.time()
        try:
            how = sync(k, t)
            t1 = time.time()
            rl = os.path.join(wdir(k), 'run.log')
            for i in part:
                j = jobs[i]
                at = os.path.getsize(rl) if mark and os.path.exists(rl) else 0
                if j[0] == 'shot':
                    os.makedirs(os.path.dirname(j[7]), exist_ok=True)
                r = send(k, body(j), 600 if j[0] == 'play' else 240)
                if j[0] == 'play':  # it leaves the player, the party and the camera changed
                    out[i] = '\n'.join(x for x in r if x.startswith('[PLAY]') or x == r[0] != 'ok')
                    fresh(k)
                    continue
                sec = next((x[8:] for x in r if x.startswith('seconds=')), '?')
                fb = next((x[9:] for x in r if x.startswith('fallback=')), '0')
                if r[0] != 'ok':
                    out[i] = 'error ' + r[0][:400]
                elif j[0] == 'shot':
                    out[i] = '%s %ss fallback=%s' % (j[7], sec, fb)
                    if fb == '0' and os.path.exists(j[7]):
                        c = os.path.join(cache, dg + '_' + hashlib.sha1(' '.join(j[1:7]).encode()).hexdigest()[:16] + '.png')
                        shutil.copyfile(j[7], c + '.%d' % os.getpid())
                        os.replace(c + '.%d' % os.getpid(), c)
                else:
                    out[i] = '\n'.join(x for x in r if x.startswith('[')) + '\n# range %ss fallback=%s' % (sec, fb)
                if mark:
                    with open(rl, errors='replace') as f:
                        f.seek(at)
                        out[i] += ''.join('\nMARK %s %s' % (' '.join(j[1:4] + [j[5]]), l.rstrip('\n')) for l in f if mark in l)
            todo = todo[len(part):]
            log('w%d %s %s: %s %.1fs, %d jobs %.1fs' % (k, agent, os.path.basename(spec), how, t1 - t0, len(part), time.time() - t1))
            if rss(k) > MAX_RSS:
                mb = rss(k)
                fresh(k)
                log('w%d was large (%d MB): fresh state, now %d MB' % (k, mb, rss(k)))
        except ValueError as e:  # the code of the agent does not load
            log('w%d %s: %s' % (k, agent, str(e)[:200]))
            for i in todo:
                out[i] = 'error ' + str(e)[:1500]
            todo = []
        except RuntimeError as e:
            log('w%d %s: %s' % (k, agent, str(e)[:300]))
            subprocess.run([POWER, 'stop', wdir(k)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            tries += 1
            if tries > 2:
                for i in todo:
                    out[i] = 'error ' + str(e)[:800]
                todo = []
        finally:
            turn.give()
    return out


def trim():
    c = os.path.join(S, 'cache')
    f = sorted((os.path.join(c, n) for n in os.listdir(c)), key=os.path.getmtime) if os.path.isdir(c) else []
    for p in f[:-CACHE_MAX]:
        os.remove(p)


def main(a):
    os.makedirs(S, exist_ok=True)
    cmd = a[0] if a else ''
    if cmd == 'start':
        n = int(a[1]) if len(a) > 1 else 1
        t = tree('before', Hashes())
        for k in range(1, n + 1):
            os.makedirs(wdir(k), exist_ok=True)
            with open(os.path.join(wdir(k), 'lock'), 'w') as f:
                fcntl.flock(f, fcntl.LOCK_EX)
                if not running(k):
                    boot(k, t)
                write(os.path.join(wdir(k), 'worker'), '')
            print('worker %d on: %s' % (k, read(os.path.join(wdir(k), 'ready')).strip()), flush=True)
    elif cmd == 'stop':
        for k in ([int(a[1])] if len(a) > 1 else workers()):
            try:
                os.remove(os.path.join(wdir(k), 'worker'))
            except OSError:
                pass
            with open(os.path.join(wdir(k), 'lock'), 'w') as f:
                fcntl.flock(f, fcntl.LOCK_EX)  # the job that runs now ends first
                subprocess.run([POWER, 'stop', wdir(k)])
        trim()
    elif cmd == 'status':
        for k in workers():
            le = jload(os.path.join(wdir(k), 'lease.json'), {})
            print('worker %d: %s, %d MB, last agent %s %ds ago' % (
                k, 'on' if running(k) else 'OFF (starts at the next job)', rss(k), le.get('agent', '-'),
                time.time() - le.get('until', time.time()) + LEASE))
        q = os.path.join(S, 'queue')
        print('waiting:', ' '.join(n.split('.')[2] for n in sorted(os.listdir(q)) if alive(n.split('.')[1])) or 'nobody'
              if os.path.isdir(q) else 'nobody')
    elif cmd == 'job':
        o = dict(zip(a[1::2], a[2::2]))
        jobs = [l.split(None, 7) if l.startswith('shot') else l.split() for l in sys.stdin.read().split('\n') if l.strip()]
        for r in run_jobs(o['--agent'], o['--tree'], jobs, o.get('--mark')):
            print(r)
    else:
        print(__doc__)
        return 2


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
