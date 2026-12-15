#!/usr/bin/env python3
"""The size of every Pokemon in the overworld -> mod/wilds/lib/gen3/sheet_sizes.lua

  1. measure:   EM_DRIVER=tools/drivers/em_sheet_sizes_driver.lua tools/qa_tryp.sh "" /tmp/sizes "-" 7 0 60
  2. generate:  python3 tools/sheet_sizes.py /tmp/sizes/run.log
  3. look:      python3 tools/sheet_sizes.py /tmp/sizes/run.log --report     (writes nothing)

Another size? Then also another VERSION in mod/wilds/lib/gen3/sheets.lua, or players keep the old sprites.
The models have no common scale and the Pokedex gives the length of a snake, not its height. So the size of a
shape is the middle between its filled area and the box around it, and the square root keeps a Wailord on screen.
"""
import math, os, re, statistics, sys

BASE, POWER = 15, .5        # size = BASE * length ** POWER, in world units (the player is 21 high)
DEX = .6                    # how much the Pokedex counts against the size of the model itself
WIDE, HIGH = 62, 46         # no sprite is larger than this
MOST, LEAST = 27, 19        # no shape may fool the measure: height / sqrt(length in metres)
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '../mod/wilds/lib/gen3/sheet_sizes.lua')

rows, evolutions = {}, []
for line in open(sys.argv[1]):
    m = re.search(r'\[sil\] (\d+) (\d+) (\S+) (\S+) (\S+) (\S+) \d (\S+) (\S+) (\S+) \d', line)
    if m: rows[int(m[1])] = (m[3], int(m[2]) / 10, *[float(m[i]) for i in range(4, 10)])
    m = re.search(r'\[evo\] (\d+) (\d+)', line)
    if m: evolutions.append((int(m[1]), int(m[2])))
assert len(rows) == 386, len(rows)

def shape(i):
    _, _, fw, fh, fa, sw, sh, sa = rows[i]
    return math.sqrt(math.sqrt((fa + sa) / 2) * math.sqrt((fw * fh + sw * sh) / 2)) / 1.2

# the Stadium 2 models (1-251) and the Colosseum models (252-386) each have their own unit
median = [statistics.median(shape(i) / rows[i][1] for i in rows if (i > 251) == colosseum) for colosseum in (False, True)]
scale = {}
for i, (_, metres, fw, fh, _, sw, sh, _) in rows.items():
    q, w, h = shape(i), max(fw, sw), max(fh, sh)
    length = metres ** DEX * (q / median[i > 251]) ** (1 - DEX)
    k = BASE * length ** POWER / (q * max(1, max(w, h) / q / 2.2) ** .6)  # a long thin one counts for more
    tall = max(h, .6 * w) * k
    k *= min(1, MOST * math.sqrt(metres) / tall) * max(1, LEAST * math.sqrt(min(metres, 2.5)) / tall)
    scale[i] = k * min(1, WIDE / (w * k), HIGH / (h * k))

def size(i): return shape(i) * scale[i]
def box(i): return [round(v * scale[i]) for v in (max(rows[i][3], rows[i][6]), rows[i][2], rows[i][5])]

# an evolution is never smaller than the form before it (unless the Pokedex says so)
for _ in range(3):
    for a, b in evolutions:
        if rows[b][1] >= rows[a][1] and size(b) < size(a) * 1.04:
            print(f'{rows[a][0]} -> {rows[b][0]}: {size(a):.1f} -> {size(b):.1f}, made {size(a) * 1.04 / size(b):.2f} x larger')
            scale[b] *= size(a) * 1.04 / size(b)
for i in rows: # ... but still no larger than the largest
    high, *wide = [v * scale[i] for v in (max(rows[i][3], rows[i][6]), rows[i][2], rows[i][5])]
    scale[i] *= min(1, WIDE / max(wide), HIGH / high)

if '--report' in sys.argv:
    for i in sorted(rows, key=size): print(i, rows[i][0], rows[i][1], 'm  high, front, side:', *box(i))
else:
    out = ['-- Size of every Pokemon in the overworld: {world units per model unit, longest side in world units}, by National Dex number.',
           '-- Made by tools/sheet_sizes.py from the Pokedex length and the outline of each model. The player is 21 units high.', 'return {']
    cells = ['{%.3f,%d}' % (scale[i], max(box(i))) for i in range(1, 387)]
    out += [' ' + ','.join(cells[n:n + 12]) + ',' for n in range(0, 386, 12)] + ['}']
    open(OUT, 'w').write('\n'.join(out) + '\n')
    print('wrote', os.path.normpath(OUT))
