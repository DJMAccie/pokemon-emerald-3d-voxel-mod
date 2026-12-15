#!/usr/bin/env python3
"""Lower body of May and Brendan for the battle: Petya's drawing, tools/art/trainer_*.png (row 0 = first row under the
64-pixel back picture, standing pose). The three throw poses are made from it.

  tools/trainer_bodies.py                 write mod/data/trainer_bodies.lua
  tools/trainer_bodies.py --sheet OUT.png  also draw all poses under the player's own imported back pictures
"""
import os, sys, zlib
from PIL import Image
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
A = os.path.expanduser('~/Library/Application Support/pokemon-love2d-rseqa/emerald/data/generated/gba/trainers')
W = 64
NAME = {1: 'may', 0: 'brendan'}
PAL = {'a': '000000', 'b': '293a42', 'c': '4a313a', 'd': '7b5a52', 'e': '636373', 'f': 'c54242', 'g': '639c5a', 'i': 'ff635a',
       'j': 'ce8473', 'k': '8cde73', 'l': 'dea594', 'm': 'cecede', 'n': 'ffdece', 'o': 'ffffff', 'G': '426b42',
       's': '313139', 'S': '737384', 'y': 'e6ad5a'}
RGB = {tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)): k for k, h in PAL.items()}
HIPS = {1: (32, 26, 18, 32), 0: (36, 28, 18, 38)}  # middle of the waist per frame; frame 3 = the drawing
PLANT = .35  # how far the feet follow the waist
LEG = {1: (17, 38), 0: (8, 36)}  # rows over which the legs lean
# arms that the back picture cuts flat: left, right, colour, outline
CAPS = {1: [[(11, 16, 'l', 'c'), (48, 53, 'j', 'a')], [(31, 42, 'j', 'd'), (43, 54, 'b', 'a')], [(2, 8, 'j', 'a'), (7, 16, 'b', 'a')], []],
        0: [[(10, 18, 'j', 'd')], [(33, 51, 'j', 'd')], [(0, 10, 'j', 'a')], []]}


def drawing(g):
    im = Image.open(f'{R}/tools/art/trainer_{NAME[g]}.png').convert('RGBA')
    return im.height, {(x, y): RGB[c[:3]] for y in range(im.height) for x in range(W) for c in [im.getpixel((x, y))] if c[3]}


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


def frames(g):
    h, p = drawing(g); b = body(p); out = []
    for f, hip in enumerate(HIPS[g][:3]):
        d, (y0, y1), q = hip - HIPS[g][3], LEG[g], {}
        for (x, y), c in b.items():
            t = min(1, max(0, (y - y0) / (y1 - y0)))
            q[x + round(d * (1 - t * (1 - PLANT))), y] = c
        for l, r, fill, edge in CAPS[g][f]:
            for x in range(l + 1, r): q[x, 0] = edge if x in (l + 1, r - 1) else fill
            for x in range(l + 2, r - 1): q[x, 1] = edge
        out.append(q)
    return h, [[''.join(q.get((x, y), '.') for x in range(W)) for y in range(h)] for q in out + [p]]


def back(g):
    d = zlib.decompress(open(f'{A}/back_{g}.rgba', 'rb').read()); b = Image.frombytes('RGBA', (64, len(d) // 256), d)
    return [b.crop((0, f * 64, 64, f * 64 + 64)) for f in range(4)]


def sheet(out, path):
    s = Image.new('RGBA', (64 * 4, 120 * 2), (120, 180, 120, 255))
    for row, g in enumerate((1, 0)):
        for f, c in enumerate(back(g)):
            s.paste(c, (f * 64, row * 120), c); rows = out[g][1][f]
            for y, line in enumerate(rows):
                for x, k in enumerate(line):
                    if k != '.': s.putpixel((f * 64 + x, row * 120 + 64 + y), tuple(int(PAL[k][i:i + 2], 16) for i in (0, 2, 4)) + (255,))
            bare = [x for x in range(64) if c.getpixel((x, 63))[3] and rows[0][x] == '.']
            loose = [x for x in range(64) if rows[0][x] != '.' and not any(c.getpixel((v, 63))[3] for v in (x - 1, x, x + 1) if 0 <= v < 64)]
            print(NAME[g], f, 'nothing under column', bare, '| nothing above column', loose)
    s.resize((s.width * 5, s.height * 5), 0).save(path)


if __name__ == '__main__':
    out = {g: frames(g) for g in (0, 1)}
    used = sorted({c for h, fs in out.values() for f in fs for r in f for c in r} - {'.'})
    with open(R + '/mod/data/trainer_bodies.lua', 'w') as o:
        o.write('-- Lower bodies for the battle back pictures: drawn by Petya, written by tools/trainer_bodies.py. [gender][frame]=rows.\n')
        o.write('return {w=%d,pal={%s},\n' % (W, ','.join("%s='%s'" % (c, PAL[c]) for c in used)))
        for g in (0, 1):
            h, fs = out[g]
            feet = [HIPS[g][3] + round((x - HIPS[g][3]) * PLANT) for x in HIPS[g]]
            o.write('[%d]={h=%d,feet={[0]=%s},\n%s},\n' % (g, h, ','.join(map(str, feet)),
                    ',\n'.join(' [%d]={\n%s}' % (i, ',\n'.join("  '%s'" % r.rstrip('.') for r in f)) for i, f in enumerate(fs))))
        o.write('}\n')
    if '--sheet' in sys.argv: sheet(out, sys.argv[sys.argv.index('--sheet') + 1])
