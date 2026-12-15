#!/usr/bin/env python3
"""Read the logs of tools/review_sweep.sh: maps.tsv (one row per view) and faults.txt (worst first).

  python3 tools/review_report.py <outdir>               write both, print the summary
  python3 tools/review_report.py <outdir> --missing N   print up to N maps without a result, comma separated
"""
import glob, os, re, sys

out = sys.argv[1]
KV = re.compile(r'(\w+)=(\S+)')
names, rows, errors, seen, tried = set(), [], {}, set(), {}
for log in sorted(glob.glob(out + '/*/run.log'), key=os.path.getmtime):
    cur = None
    for line in open(log, errors='replace'):
        line = line.rstrip('\n')
        p = line.split()
        if line.startswith('[REV maps]'):
            total = int(p[-1])
        elif line.startswith('[REV begin]'):
            cur = p[-1]; tried[cur] = tried.get(cur, 0) + 1
        elif line.startswith('[REV end]'):
            seen.add(cur); cur = None
        elif line.startswith('[REV error]'):
            errors.setdefault(cur or p[2], []).append(line[12:])
        elif line.startswith('[REV] '):
            d = dict(KV.findall(line)); d.update(map=p[1], view=p[2], level=int(p[3]), x=p[4], y=p[5], dir=os.path.dirname(log)); rows.append(d)
        elif re.search(r'\[error\]|scene fallback|stage fallback|stack traceback|^Error', line) and 'Stadium 2 required ROM' not in line:
            errors.setdefault(cur or 'boot', []).append(line.strip())
listed = out + '/all_maps.txt'
if os.path.exists(listed):
    names = set(open(listed).read().split())
missing = sorted(names - seen, key=lambda m: -tried.get(m, 0))
if '--missing' in sys.argv:
    n = int(sys.argv[sys.argv.index('--missing') + 1]); print(','.join(m for m in missing if tried.get(m, 0) < 2)[:100000] if n >= len(missing) else ','.join([m for m in missing if tried.get(m, 0) < 2][:n])); sys.exit()
last = {(r['map'], r['view'], r['level']): r for r in rows}
rows = [last[k] for k in sorted(last)]
cols = ['map', 'view', 'level', 'x', 'y', 'active', 'native', 'ready', 'dt', 'draw', 'lua', 'tex', 'img', 'shot']
with open(out + '/maps.tsv', 'w') as f:
    f.write('\t'.join(cols) + '\n')
    for r in rows: f.write('\t'.join(str(r.get(c, '')) for c in cols) + '\n')
faults = []
for m in missing: faults.append((0, m, 'not run (tried %d times)' % tried.get(m, 0)))
for m, e in errors.items():
    for t in dict.fromkeys(e): faults.append((1, m, 'error: ' + t[:300]))
for r in rows:
    n = '%s %s %d' % (r['map'], r['view'], r['level'])
    if r['active'] != 'true' and r['view'] != 'dark': faults.append((2, n, '2D instead of 3D (native=%s, waited %s frames)' % (r['native'], r['ready'])))
    if r['shot'] != 'true': faults.append((2, n, 'no shot'))
    if int(r['ready']) > 60 and r['active'] == 'true': faults.append((3, n, '3D after %s frames' % r['ready']))
    if float(r['dt'].split('/')[0]) > 16.7: faults.append((4, n, 'frame %s ms (median/p95), scene CPU %s ms' % (r['dt'], r['draw'])))
faults.sort(key=lambda f: (f[0], f[1]))
with open(out + '/faults.txt', 'w') as f:
    for k, n, t in faults: f.write('%d\t%s\t%s\n' % (k, n, t))
ms = sorted(float(r['dt'].split('/')[0]) for r in rows) or [0]
print('maps %d of %d, views %d, faults %d; frame ms median %.1f, p95 %.1f, worst %.1f; lua MB max %s' % (
    len(seen), len(names), len(rows), len(faults), ms[len(ms)//2], ms[int(len(ms)*.95)], ms[-1], max([int(r['lua']) for r in rows] or [0])))
for k, n, t in faults[:60]: print(k, n, t)
