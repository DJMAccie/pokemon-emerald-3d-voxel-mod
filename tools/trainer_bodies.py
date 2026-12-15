#!/usr/bin/env python3
"""Draw the lower body of May and Brendan (own pixel art; the ROM has no back view below the waist).

  tools/trainer_bodies.py                 write mod/data/trainer_bodies.lua
  tools/trainer_bodies.py --sheet OUT.png  also draw them under the player's own imported back pictures

Every part is a list of (row, left, right) keys; rows count from the first row under the 64-pixel back picture.
"""
import os, sys, zlib
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
W, H = 64, 41
PAL = {'a': '000000', 'b': '293a42', 'c': '4a313a', 'd': '7b5a52', 'e': '636373', 'f': 'c54242', 'g': '639c5a', 'i': 'ff635a',
       'j': 'ce8473', 'k': '8cde73', 'l': 'dea594', 'm': 'cecede', 'n': 'ffdece', 'o': 'ffffff',
       'N': '192952', 'P': '4a5a84', 'H': '637b9c', 'G': '426b42'}


class Grid:
    def __init__(s): s.p = [['.'] * W for _ in range(H)]

    def part(s, keys, ramp, edge, close=True, open_top=False):
        """Fill between the keys. ramp 'jlln' = colours from left to right; edge = outline; close = outline the last row."""
        y0, y1 = keys[0][0], keys[-1][0]
        for y in range(y0, y1 + 1):
            for (ya, la, ra), (yb, lb, rb) in zip(keys, keys[1:]):
                if ya <= y <= yb: break
            t = (y - ya) / max(1, yb - ya)
            l, r = round(la + (lb - la) * t), round(ra + (rb - ra) * t)
            for x in range(l, r + 1):
                rim = x in (l, r) or (close and y == y1) or (open_top and y == y0)
                c = edge if rim else ramp[min(len(ramp) - 1, int((x - l - 1) / max(1, r - l - 1) * len(ramp)))]
                if 0 <= x < W and 0 <= y < H: s.p[y][x] = c

    def put(s, y, x, text):
        for i, c in enumerate(text):
            if c != ' ' and 0 <= x + i < W and 0 <= y < H: s.p[y][x + i] = c


def may_legs(g, c):
    for side in (-1, 1):
        def x(l, r): return (c + l, c + r) if side > 0 else (c - r, c - l)
        k = lambda y, l, r: (y,) + x(l, r)
        g.part([k(17, 1, 8), k(22, 2, 8), k(26, 3, 9), k(30, 4, 9)], 'jlllnn', 'd', close=False)  # bare leg
        g.part([k(8, 0, 9), k(13, 1, 9), k(18, 1, 9)], 'bbbebb', 'a')  # shorts
        g.part([k(28, 3, 10), k(30, 4, 10), k(34, 4, 9), k(36, 4, 9)], 'bbeeb', 'a')  # sock
        g.part([k(34, 3, 10), k(36, 3, 11), k(39, 3, 11)], 'ffiif' if side > 0 else 'fiiff', 'a')  # shoe
        l, _ = x(3, 11)
        g.put(35, l + 3, 'gkg'); g.put(36, l + 3, 'gkg'); g.put(38, l + 1, 'mmoooom')
    g.part([(0, c - 7, c + 7), (4, c - 9, c + 9), (9, c - 10, c + 10)], 'ffffiiffff', 'c')  # hem of the top
    g.put(8, c - 9, 'mmoooooooooooooomm' + 'm')
    g.part([(0, c - 7, c + 7), (2, c - 8, c + 8), (4, c - 8, c + 8), (6, c - 6, c + 6)], 'kkggggggG', 'b')  # pouch
    g.put(2, c - 7, 'G' * 15); g.put(3, c - 1, 'mom')


def brendan_legs(g, c):
    for side in (-1, 1):
        def x(l, r): return (c + l, c + r) if side > 0 else (c - r, c - l)
        k = lambda y, l, r: (y,) + x(l, r)
        g.part([k(26, 4, 10), k(33, 4, 10), k(36, 4, 10)], 'aabba', 'a')  # boot
        g.part([k(2, 0, 9), k(8, 0, 10), k(15, 1, 11), k(22, 1, 12), k(26, 2, 13), k(28, 3, 12)], 'NPPPHHP' if side > 0 else 'NPPHHPP', 'a')  # trouser
        g.part([k(33, 3, 11), k(36, 3, 12), k(39, 3, 12)], 'bbeeb', 'a')  # shoe
        l, _ = x(3, 12)
        g.put(34, l + 3, 'ggk'); g.put(35, l + 3, 'fii'); g.put(36, l + 3, 'fii'); g.put(38, l + 1, 'mmoooomm')
        for y, a, b in ((13, 3, 7), (20, 4, 9), (25, 4, 8)):  # folds
            a, b = x(a, b)
            for q in range(a, b + 1): g.put(y + (abs(q - a) // 2 if side > 0 else abs(b - q) // 2), q, 'N')
    g.part([(0, c - 8, c + 8), (3, c - 9, c + 9), (4, c - 9, c + 9)], 'PPPPHHPPP', 'a')  # shirt
    g.put(4, c - 8, 'N' * 17)


def may_hand(g, arm, side):
    """A hanging forearm from row 0: arm = (left, right) columns of the arm in the last row of the back picture."""
    l, r = arm
    g.part([(0, l, r), (4, l + (side < 0) * -1, r + (side > 0)), (8, l + (side < 0) * -1 + (side > 0), r - (side < 0) + (side > 0))], 'lllllnn' if side > 0 else 'jlllll', 'd' if side > 0 else 'c', close=False)
    q = l + (-2 if side < 0 else 1)
    g.part([(9, q, q + 7), (10, q, q + 7), (11, q, q + 7)], 'ggkkg', 'b')
    g.part([(12, q, q + 7), (14, q - (side < 0), q + 7 + (side > 0)), (17, q, q + 7), (18, q + 1, q + 6)], 'mmoooom', 'a')
    g.put(16, q + 1, 'eaeaea'); g.put(17, q + 1, 'bebebe')


def brendan_hand(g, arm, side):
    l, r = arm
    s = side > 0
    g.part([(0, l, r), (5, l - (not s), r + s), (7, l - (not s) + s, r + s)], 'jjjlll' if s else 'jjllj', 'a', close=False)
    q = l + (1 if s else -2)
    g.part([(8, q, q + 7), (9, q, q + 7), (10, q, q + 7)], 'ggkkg', 'N')
    g.part([(11, q, q + 7), (13, q - (not s), q + 7 + s), (15, q, q + 7)], 'ffiiif', 'a', close=False)
    g.part([(15, q, q + 7), (17, q + 1, q + 6), (18, q + 2, q + 5)], 'jllnl', 'd')


def cap(g, l, r, fill, edge):
    """Round off an arm that the back picture cuts flat."""
    g.put(0, l + 1, edge + fill * (r - l - 3) + edge); g.put(1, l + 2, edge * (r - l - 3))


CAPS = {1: [[(11, 16, 'l', 'c'), (48, 53, 'j', 'a')], [(31, 42, 'j', 'd'), (43, 54, 'b', 'a')], [(2, 8, 'j', 'a'), (7, 16, 'b', 'a')], []],
        0: [[(10, 18, 'j', 'd')], [(33, 51, 'j', 'd')], [(0, 10, 'j', 'a')], []]}


FEET = {1: (32, 26, 18, 32), 0: (36, 28, 18, 38)}  # middle between the feet, per frame


def frames():
    out = {1: [], 0: []}
    for f, c in enumerate(FEET[1]):
        g = Grid(); may_legs(g, c)
        for a in CAPS[1][f]: cap(g, *a)
        if f == 3: may_hand(g, (16, 22), -1); may_hand(g, (43, 50), 1)
        out[1].append(g)
    for f, c in enumerate(FEET[0]):
        g = Grid(); brendan_legs(g, c)
        for a in CAPS[0][f]: cap(g, *a)
        if f == 3: brendan_hand(g, (14, 21), -1); brendan_hand(g, (53, 60), 1)
        out[0].append(g)
    return out


def sheet(out, path):
    from PIL import Image
    A = os.path.expanduser('~/Library/Application Support/pokemon-love2d-rseqa/emerald/data/generated/gba/trainers')
    s = Image.new('RGBA', (64 * 4, (64 + H) * 2), (120, 180, 120, 255))
    for row, g in enumerate((1, 0)):
        d = zlib.decompress(open(f'{A}/back_{g}.rgba', 'rb').read()); b = Image.frombytes('RGBA', (64, len(d) // 256), d)
        for f in range(4):
            c = b.crop((0, f * 64, 64, f * 64 + 64)); s.paste(c, (f * 64, row * (64 + H)), c)
            for y, line in enumerate(out[g][f].p):
                for x, k in enumerate(line):
                    if k != '.':
                        h = PAL[k]; s.putpixel((f * 64 + x, row * (64 + H) + 64 + y), tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) + (255,))
    s.resize((s.width * 4, s.height * 4), 0).save(path)


if __name__ == '__main__':
    out = frames()
    used = sorted({c for g in out.values() for f in g for r in f.p for c in r} - {'.'})
    rows = lambda f: ',\n'.join("  '%s'" % ''.join(r).rstrip('.') for r in f.p)
    with open(R + '/mod/data/trainer_bodies.lua', 'w') as o:
        o.write('-- Lower bodies for the battle back pictures: own pixel art, written by tools/trainer_bodies.py. [gender][frame]=rows.\n')
        o.write('return {w=%d,h=%d,pal={%s},\n' % (W, H, ','.join("%s='%s'" % (c, PAL[c]) for c in used)))
        for g in (0, 1): o.write('[%d]={feet={[0]=%s},\n%s},\n' % (g, ','.join(map(str, FEET[g])), ',\n'.join(' [%d]={\n%s}' % (i, rows(f)) for i, f in enumerate(out[g]))))
        o.write('}\n')
    if '--sheet' in sys.argv: sheet(out, sys.argv[sys.argv.index('--sheet') + 1])
