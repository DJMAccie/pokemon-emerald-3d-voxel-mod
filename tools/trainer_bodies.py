#!/usr/bin/env python3
"""Lower body of May, Brendan, Wally and Steven for the battle. One drawing per pose, tools/art/trainer_<name>_<1..4>.png:
64 pixels wide, row 0 = first row under the 64-pixel back picture. Pose = back picture frame + 1; 4 is standing.
May and Brendan: a pose without its own drawing is made from pose 4 (tools/art/trainer_<name>.png while there is no
_4 drawing). Wally and Steven: all four drawings, or the character is left out.

  tools/trainer_bodies.py                   write mod/data/trainer_bodies.lua
  tools/trainer_bodies.py --take "<folder>"  first copy the changed drawings of "Trainers tekenen" to tools/art/
                          [--delivered F]    hash list of the files as delivered (scratch/legs61/delivered.json)
  tools/trainer_bodies.py --sheet OUT.png   also draw all poses under the player's own imported back pictures
"""
import hashlib, json, os, string, sys, zlib
from PIL import Image
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
A = os.path.expanduser('~/Library/Application Support/pokemon-love2d-rseqa/emerald/data/generated/gba/trainers')
W = 64
FULL = (64, 118)  # a drawing of "Trainers tekenen": 64 rows of torso, 54 rows under it
NAME = {1: 'may', 0: 'brendan', 6: 'wally', 7: 'steven'}  # the game's back picture numbers
# Letters of the first drawings, so that their data stays the same. Every other colour gets the next free letter.
OLD = {'a': '000000', 'b': '293a42', 'c': '4a313a', 'd': '7b5a52', 'e': '636373', 'f': 'c54242', 'g': '639c5a', 'i': 'ff635a',
       'j': 'ce8473', 'k': '8cde73', 'l': 'dea594', 'm': 'cecede', 'n': 'ffdece', 'o': 'ffffff', 'G': '426b42',
       's': '313139', 'S': '737384', 'y': 'e6ad5a'}
COLOURS = 60
# Only May and Brendan: how poses 1-3 are made from pose 4.
HIPS = {1: (32, 26, 18, 32), 0: (36, 28, 18, 38)}  # middle of the waist per frame; frame 3 = the drawing
PLANT = .35  # how far the feet follow the waist
LEG = {1: (17, 38), 0: (8, 36)}  # rows over which the legs lean
# arms that the back picture cuts flat: left, right, colour, outline
CAPS = {1: [[(11, 16, 'l', 'c'), (48, 53, 'j', 'a')], [(31, 42, 'j', 'd'), (43, 54, 'b', 'a')], [(2, 8, 'j', 'a'), (7, 16, 'b', 'a')]],
        0: [[(10, 18, 'j', 'd')], [(33, 51, 'j', 'd')], [(0, 10, 'j', 'a')]]}


def path(g, n):
    return f'{R}/tools/art/trainer_{NAME[g]}_{n}.png'


def drawing(file):
    im = Image.open(file).convert('RGBA')
    if im.width != W: sys.exit(f'{file}: {im.width} pixels wide, must be {W}')
    return {(x, y): '%02x%02x%02x' % c[:3] for y in range(im.height) for x in range(W) for c in [im.getpixel((x, y))] if c[3]}


def body(p):
    """The largest piece: the drawing without its two hanging arms."""
    left, best = set(p), set()
    while left:
        todo = [left.pop()]; got = set(todo)
        while todo:
            x, y = todo.pop()
            for q in ((x + i, y + j) for i in (-1, 0, 1) for j in (-1, 0, 1)):
                if q in left: left.remove(q); got.add(q); todo.append(q)
        best = max(best, got, key=len)
    return {c: p[c] for c in best}


def middle(p):
    """Where the feet are: the middle of the eight lowest rows."""
    low = max(y for x, y in p)
    xs = [x for x, y in p if y > low - 8]
    return (min(xs) + max(xs)) // 2


def made(g, f, b):
    """Pose f+1 from the body of pose 4."""
    d, (y0, y1), q = HIPS[g][f] - HIPS[g][3], LEG[g], {}
    for (x, y), c in b.items():
        t = min(1, max(0, (y - y0) / (y1 - y0)))
        q[x + round(d * (1 - t * (1 - PLANT))), y] = c
    for l, r, fill, edge in CAPS[g][f]:
        for x in range(l + 1, r): q[x, 0] = OLD[edge if x in (l + 1, r - 1) else fill]
        for x in range(l + 2, r - 1): q[x, 1] = OLD[edge]
    return q, round(d * PLANT)


def frames(g):
    """(height, four poses as {(x,y): colour}, feet x per pose), or None."""
    own = {n: drawing(path(g, n)) for n in (1, 2, 3, 4) if os.path.exists(path(g, n))}
    own = {n: p for n, p in own.items() if p}
    if g not in HIPS:
        if len(own) < 4:
            if own: print(f'{NAME[g]}: left out, no drawing for pose', [n for n in (1, 2, 3, 4) if n not in own])
            return None
        out = [own[n] for n in (1, 2, 3, 4)]; feet = [middle(p) for p in out]
    else:
        stand = own.get(4) or drawing(f'{R}/tools/art/trainer_{NAME[g]}.png')
        foot = middle(stand) if 4 in own else HIPS[g][3]
        b, out, feet = body(stand), [], []
        for f in range(3):
            if f + 1 in own: q, x = own[f + 1], middle(own[f + 1])
            else: q, d = made(g, f, b); x = foot + d
            out.append(q); feet.append(x)
        out.append(stand); feet.append(foot)
    return max(y for p in out for x, y in p) + 1, out, feet


def letters(out):
    """colour -> letter for everything that is written."""
    used = sorted({c for h, fs, feet in out.values() for p in fs for c in p.values()})
    if len(used) > COLOURS: sys.exit(f'{len(used)} colours in the drawings, at most {COLOURS}: draw with fewer')
    known = {h: k for k, h in OLD.items()}
    free = iter(k for k in string.ascii_letters + string.digits if k not in OLD)
    return {h: known.get(h) or next(free) for h in used}


def write(out):
    key = letters(out)
    with open(R + '/mod/data/trainer_bodies.lua', 'w') as o:
        o.write('-- Lower bodies for the battle back pictures: own drawings (tools/art), written by tools/trainer_bodies.py. [gender][frame]=rows.\n')
        o.write('return {w=%d,pal={%s},\n' % (W, ','.join("%s='%s'" % (k, h) for k, h in sorted((k, h) for h, k in key.items()))))
        for g in sorted(out):
            h, fs, feet = out[g]
            rows = [[''.join(key[p[x, y]] if (x, y) in p else '.' for x in range(W)).rstrip('.') for y in range(h)] for p in fs]
            o.write('[%d]={h=%d,feet={[0]=%s},\n%s},\n' % (g, h, ','.join(map(str, feet)),
                    ',\n'.join(' [%d]={\n%s}' % (i, ',\n'.join("  '%s'" % r for r in f)) for i, f in enumerate(rows))))
        o.write('}\n')


def pixels(file):
    """A delivered or edited drawing as 64x118 with hard edges."""
    im = Image.open(file).convert('RGBA')
    if any(0 < a < 255 for a in im.getchannel('A').tobytes()): print(f'warning: {file}: soft edges, cut at half')
    im.putdata([(c[0], c[1], c[2], 255) if c[3] >= 128 else (0, 0, 0, 0) for c in (im.getpixel((x, y)) for y in range(im.height) for x in range(im.width))])
    if im.size != FULL:
        small = im.resize(FULL, Image.NEAREST); k = im.width // FULL[0]
        if k < 2 or im.size != (FULL[0] * k, FULL[1] * k) or small.resize(im.size, Image.NEAREST).tobytes() != im.tobytes():
            sys.exit(f'{file}: {im.width} x {im.height}, must be 64 x 118 (or an exact whole multiple of it)')
        print(f'{file}: scaled down {k} times'); im = small
    return im


def lower_hash(im):
    return hashlib.sha1(im.crop((0, 64, 64, 118)).tobytes()).hexdigest()


def take(folder, delivered):
    with open(delivered) as f: old = json.load(f)
    taken = []
    for g, name in NAME.items():
        d = os.path.join(folder, name.capitalize())
        for n in (1, 2, 3, 4):
            new = []
            for kind in ('benen', 'samen'):
                file = os.path.join(d, f'{name}_{n}_{kind}.png')
                if os.path.exists(file):
                    im = pixels(file)
                    if lower_hash(im) != old.get(f'{name}_{n}_{kind}'): new.append((os.path.getmtime(file), kind, im))
            if not new: continue
            new.sort(key=lambda t: t[0])
            _, kind, im = new[-1]
            if len(new) > 1: print(f'{name} {n}: _benen and _samen both changed, took the newest, _{kind}')
            torso = pixels(os.path.join(d, f'{name}_{n}_torso.png'))
            a, b = im.crop((0, 0, 64, 64)), torso.crop((0, 0, 64, 64))
            off = sum(1 for y in range(64) for x in range(64) for p, q in [(a.getpixel((x, y)), b.getpixel((x, y)))]
                      if p != q and (p[3] or kind == 'samen'))
            if off: print(f'warning: {name} {n} _{kind}: {off} pixels in rows 0-63 differ from the torso; the game keeps its own torso')
            low = im.crop((0, 64, 64, 118)); box = low.getbbox()
            if not box: print(f'warning: {name} {n} _{kind}: nothing under row 64, not taken'); continue
            low.crop((0, 0, 64, box[3])).save(path(g, n)); taken.append(f'{name} {n} (_{kind})')
    print('taken:', ', '.join(taken) or 'nothing changed')


def back(g):
    d = zlib.decompress(open(f'{A}/back_{g}.rgba', 'rb').read()); b = Image.frombytes('RGBA', (64, len(d) // 256), d)
    return [b.crop((0, f * 64, 64, f * 64 + 64)) for f in range(4)]


def sheet(out, file):
    s = Image.new('RGBA', (64 * 4, 128 * len(out)), (120, 180, 120, 255))
    for row, g in enumerate(sorted(out)):
        h, fs, feet = out[g]
        for f, c in enumerate(back(g)):
            s.paste(c, (f * 64, row * 128), c); p = fs[f]
            for (x, y), k in p.items():
                s.putpixel((f * 64 + x, row * 128 + 64 + y), tuple(bytes.fromhex(k)) + (255,))
            bare = [x for x in range(64) if c.getpixel((x, 63))[3] and (x, 0) not in p]
            loose = [x for x in range(64) if (x, 0) in p and not any(c.getpixel((v, 63))[3] for v in (x - 1, x, x + 1) if 0 <= v < 64)]
            print(NAME[g], f, 'feet', feet[f], '| nothing under column', bare, '| nothing above column', loose)
    s.resize((s.width * 5, s.height * 5), 0).save(file)


def option(name, default=None):
    return sys.argv[sys.argv.index(name) + 1] if name in sys.argv else default


if __name__ == '__main__':
    if '--take' in sys.argv: take(option('--take'), option('--delivered', R + '/scratch/legs61/delivered.json'))
    out = {g: frames(g) for g in (0, 1, 6, 7)}
    out = {g: v for g, v in out.items() if v}
    write(out)
    if '--sheet' in sys.argv: sheet(out, option('--sheet'))
