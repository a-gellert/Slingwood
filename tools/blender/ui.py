"""blender -b --factory-startup --python tools/blender/ui.py -- <папка> [имя ...] [--samples=32] [--k=1]
Картинки меню: сундуки, монеты, кубок, рамы, кнопки. Снимок сразу обрезан: <папка>/<имя>.png. В игру их кладёт pack_ui.py."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit
from kit import *  # noqa
from forest import *  # noqa
from cards import cone  # noqa

RUBY, PAPER = "b00a34", "d8c49a"


def coin():
    g = mat("e0a22c", "metal", scale=0.6)
    lathe((0, 0, 0), [(3.0, -0.4), (3.35, -0.3), (3.35, 0.3), (3.0, 0.42), (2.75, 0.22), (0.1, 0.22)], g, rot=(82, 0, 14), n=48)
    q = new(lambda: rune((-0.15, -0.62, 0), 1.7, mat("fff0c0", "metal")))
    turn(q, (0, 0, 0), 8, "X")


def shard(p, d, r, h, m):
    """Огранённый кристалл: шестигранник с остриём."""
    vs = [(r * (0.72 if k == 0 else 1) * math.cos(a), r * (0.72 if k == 0 else 1) * math.sin(a), z) for k, z in enumerate((0, h * 0.68)) for a in [math.pi / 3 * i for i in range(6)]] + [(0, 0, h)]
    fs = [tuple(range(6))[::-1]] + [(i, (i + 1) % 6, 6 + (i + 1) % 6, 6 + i) for i in range(6)] + [(6 + i, 6 + (i + 1) % 6, 12) for i in range(6)]
    o = mesh(vs, fs, m, p, smooth=False)
    o.rotation_euler = Vector(d).to_track_quat("Z", "Y").to_euler()
    return o


def ruby():
    m = mat(RUBY, "crystal")
    shard((0, 0, -3.2), (0.05, -0.15, 1), 1.55, 6.6, m)
    shard((-0.9, -0.5, -3.0), (-0.55, -0.3, 1), 1.0, 4.4, m)
    shard((1.0, -0.5, -3.0), (0.6, -0.3, 1), 1.1, 4.7, m)
    shard((0.3, -1.3, -3.0), (0.12, -0.7, 1), 0.7, 2.9, m)
    fuse([ball((q, -0.4, -3.1), 1.1, mat("5a5560", "stone"), (1, 0.8, 0.55)) for q in (-1.6, 0, 1.6)], mat("5a5560", "stone"), 0.16, 3, 0.4)


def cup():
    g = mat("d89a2e", "metal", scale=0.6)
    lathe((0, 0, 0), [(1.9, -3.4), (1.9, -3.0), (0.9, -2.6), (0.5, -1.9), (0.75, -1.5), (0.5, -1.1), (1.5, -0.3), (2.3, 1.0), (2.6, 2.7), (2.75, 3.0), (2.45, 3.0), (2.2, 1.6), (0.1, 0.9)], g)
    for s in (-1, 1):
        tube([(s * 2.2, 0, 0.6), (s * 3.5, 0, 1.0), (s * 3.9, 0, 2.4), (s * 3.4, 0, 3.9)], [0.45, 0.42, 0.3, 0.06], mat(BONE, "bone"))
    rune((0, -2.32, 1.2), 0.95, mat("fff0b0", "glow", glow=4), y=None)
    ring((0, 0, 2.72), 2.62, 0.16, mat("8a5a1c", "metal"))


CHEST = {1: ("7a5636", "4e4a4c", None, None), 2: ("5e6a78", "aeb6c2", "bfe4ff", None), 3: ("6e2f22", "e0a22c", "ffd870", "e02a5e"), 4: ("2c2440", "8a6ad8", "b070ff", "b070ff")}


def chest(n, open_):
    wood, iron, glow, stone = CHEST[n]
    W, D = mat(wood, "wood" if n != 4 else "stone", vc=True), mat(iron, "metal")
    B = Bricks(n)
    for i in range(3):
        B.add((0, -2.0, -2.6 + i * 1.05), X, Y, Z, (7.0, 0.6, 1.0))
        for s in (-1, 1):
            B.add((s * 3.5, 0, -2.6 + i * 1.05), Y, X, Z, (4.2, 0.6, 1.0))
    B.build(W, 0.1, 0.1)
    box((0, 0.3, -1.6), (6.6, 3.8, 3.0), mat(INK), 0.1)
    for x in (-2.9, 0, 2.9):
        box((x, -2.35, -1.55), (0.75, 0.25, 3.2), D, 0.07)
        for z in (-2.7, -0.4):
            ball((x, -2.5, z), 0.2, D, seg=10)
    box((0, -2.35, -0.05), (7.4, 0.35, 0.5), D, 0.08)

    def lid():
        q = Bricks(n + 9)
        for i in range(6):
            a = math.radians(12 + i * 31)
            q.add((0, -math.cos(a) * 2.15, 0.25 + math.sin(a) * 1.75), X, Vector((0, math.sin(a), math.cos(a))), Vector((0, -math.cos(a), math.sin(a))), (7.0, 1.15, 0.5))
        q.build(W, 0.1, 0.1)
        for x in (-2.9, 0, 2.9):
            tube([(x, -2.5, 0.2), (x, -2.35, 1.4), (x, -0.9, 2.3), (x, 0.9, 2.3), (x, 2.4, 0.4)], 0.42, D, res=2)
        box((0, -2.45, 0.35), (7.4, 0.3, 0.5), D, 0.08)
        for s in (-1, 1):
            lathe((s * 3.35, 0, 0.2), [(0.1, -0.1), (2.0, -0.1), (2.0, 0.1), (0.1, 0.1)], mat(wood, "wood"), rot=(0, 90, 0), n=32)
    o = new(lid)
    if open_:
        turn(o, (0, 2.1, 0.2), -74, "X")
        ball((0, 0, 0.1), 1.0, mat(glow or "ffd27a", "glow", glow=5), (3.1, 1.7, 0.5))
        for i in range(26):
            a = random.Random(i + n)
            cyl((a.uniform(-2.8, 2.8), a.uniform(-1.6, 1.3), 0.25 + a.uniform(0, 0.6)), 0.55, 0.16, mat("e0a22c", "metal"), 0.03, rot=(a.uniform(-50, 50), a.uniform(-50, 50), 0), n=18)
        if n > 1:
            for i in range(n):
                shard((-1.8 + i * 1.4, -0.9, 0.2), (-0.4 + i * 0.3, -0.4, 1), 0.5, 1.8, mat(RUBY if n != 4 else "8a4ff0", "crystal"))
    else:
        box((0, -2.75, -0.1), (1.5, 0.45, 1.7), D, 0.15)
        if stone:
            q = ball((0, -3.0, 0.0), 0.62, mat(stone, "crystal"), (1, 0.6, 1.15), seg=10)
            for p in q.data.polygons:
                p.use_smooth = False
        else:
            cyl((0, -3.0, 0.05), 0.24, 0.12, mat(INK), 0, rot=(90, 0, 0))
        if n == 2 or n == 4:
            for x in (-1.5, 1.5):
                rune((x, -2.42, -1.55), 0.72, mat(glow, "glow", glow=3))
    if n == 1:
        fungus((-3.3, -2.2, -2.2), 0.6)


def panelcard(rar):
    """Рама карты по редкости: доски с железом, синяя с серебром, чёрная с золотом."""
    w, h = 15.8, 18.6
    side, iron, deep = {1: ("6a4e36", "6a6668", "2b2733"), 2: ("35506e", "a8b4c4", "1e2a3c"), 3: ("3a2450", "e0a22c", "2a1838")}[rar]
    box((0, 1.2, 0), (w - 1, 1, h - 1), mat(deep, "stone", scale=0.5), 0.2)
    B = Bricks(5)
    for s in (-1, 1):
        B.add((s * (w / 2 - 0.75), 0, 0), X, Y, Z, (1.5, 1.6, h - 0.2))
        B.add((0, -0.15, s * (h / 2 - 0.75)), Z, Y, X, (1.5, 1.6, w - 0.4))
    B.build(mat(side, "wood", vc=True), 0.18, 0.2, 0.7, 2)
    m = mat(iron, "metal")
    for a in (-1, 1):
        for b in (-1, 1):
            box((a * (w / 2 - 1.3), -1.05, b * (h / 2 - 0.75)), (2.8, 0.35, 1.75), m, 0.12)
            box((a * (w / 2 - 0.75), -0.95, b * (h / 2 - 2.2)), (1.75, 0.35, 1.5), m, 0.12)
            for q in ((0.75, 0.75), (2.1, 0.75), (0.75, 2.1)):
                ball((a * (w / 2 - q[0]), -1.3, b * (h / 2 - q[1])), 0.27, m, seg=12)
    if rar > 1:
        for s in (-1, 1):
            shard((s * (w / 2 - 0.75), -1.0, 0), (0, -0.6, 1), 0.5, 1.4, mat("5ab8f0" if rar == 2 else "b070ff", "crystal"))


def minicard(c, a, x, glyph, y=0.0):
    def f():
        box((x, y, 0), (4.4, 0.4, 5.8), mat("6a4e36", "wood"), 0.3)
        box((x, y - 0.22, 0), (3.5, 0.2, 4.9), mat(c, "stone"), 0.2)
        rune((x, y - 0.42, 0.1), 1.3, mat(glyph, "glow", glow=3))
    turn(new(f), (x, y, -3), a)


def cards_():
    minicard("35506e", -20, -1.1, "8ad8ff", 1.0)
    minicard("5a2a24", 12, 1.0, "ffc060", -0.6)


def wild(c, g):
    minicard(c, 0, 0, g)
    for q in ((-1.6, 2.3), (1.6, 2.3), (-1.6, -2.3), (1.6, -2.3)):
        ball((q[0], -0.45, q[1]), 0.3, mat(g, "glow", glow=2), seg=12)


def sack():
    c = mat("7a5a3a", "cloth")
    lathe((0, 0, 0), [(1.6, -3.3), (2.9, -2.9), (3.3, -1.4), (2.8, 0.4), (1.5, 1.7), (1.1, 2.1), (1.7, 3.0), (2.0, 3.5), (1.5, 3.3), (0.3, 2.4)], c, wob=0.05, seed=3)
    ring((0, 0, 2.05), 1.25, 0.26, mat("c8a86a", "cloth"))
    rune((0, -3.35, -1.2), 1.0, mat("ffd27a", "glow", glow=2.5))
    for i in range(5):
        cyl((-3.0 + i * 1.1, -2.6 - (i % 2) * 0.5, -3.1), 0.8, 0.28, mat("e0a22c", "metal"), 0.05, rot=(12 * (i % 3 - 1), 14 * (i % 2), 0), n=22)


def scroll():
    p = mat(PAPER, "cloth", scale=0.6)
    box((0, 0, 0), (5.2, 0.3, 6.0), p, 0.1)
    for z in (-3.2, 3.2):
        cyl((0, -0.1, z), 0.62, 5.6, p, 0.1, rot=(0, 90, 0))
        for s in (-1, 1):
            cyl((s * 3.2, -0.1, z), 0.42, 0.9, mat("6a4e36", "wood"), 0.12, rot=(0, 90, 0))
    for i in range(3):
        ball((-1.7, -0.3, 1.5 - i * 1.5), 0.34, mat("8e2a24", "cloth"), (1, 0.5, 1), seg=14)
        box((0.5, -0.25, 1.5 - i * 1.5), (3.0 - (i % 2) * 0.7, 0.12, 0.36), mat("4a3424", "cloth"), 0.05)


def gift():
    B = Bricks(3)
    for i in range(4):
        B.add((0, 0, -2.6 + i * 1.25), X, Y, Z, (6.0, 4.6, 1.2))
    B.build(mat("7a5636", "wood", vc=True), 0.12, 0.14)
    r = mat("a02a30", "cloth")
    box((0, 0, -0.7), (1.3, 4.9, 5.2), r, 0.1)
    box((0, 0, 2.0), (6.3, 1.3, 0.3), r, 0.1)
    for s in (-1, 1):
        tube([(0, -0.6, 2.2), (s * 1.4, -0.8, 3.7), (s * 2.7, -0.8, 3.3), (s * 1.9, -0.8, 2.2), (0, -0.6, 2.2)], 0.42, r)
    ball((0, -0.9, 2.4), 0.65, r)
    ball((0, -2.6, -0.7), 0.75, mat("e0a22c", "metal"), (1, 0.5, 1))


SHIELD = [("7a5636", "6a6668", "f0e0c0"), ("8a4a2a", "b8703a", "ffc890"), ("4a5a70", "b8c4d4", "d8f0ff"), ("6e2f22", "e0a22c", "ffe08a"), ("5e1428", "f0506a", "ffb0c0"), ("1e1830", "9a7af0", "d0b0ff")]


def shield(i):
    face, rim, g = SHIELD[i]
    pts = [(0, 3.6), (1.6, 3.3), (3.3, 3.5), (3.4, 0.6), (2.6, -1.7), (0, -4.0), (-2.6, -1.7), (-3.4, 0.6), (-3.3, 3.5), (-1.6, 3.3)]
    n = len(pts)
    vs = [(x, 0.5, z) for x, z in pts] + [(x, -0.2, z) for x, z in pts] + [(x * 0.5, -0.9, z * 0.5) for x, z in pts] + [(0, -1.05, 0)]
    fs = [tuple(range(n))] + [(j, (j + 1) % n, n + (j + 1) % n, n + j)[::-1] for j in range(n)] + [(n + j, n + (j + 1) % n, 2 * n + (j + 1) % n, 2 * n + j)[::-1] for j in range(n)] + [(2 * n + j, 2 * n + (j + 1) % n, 3 * n)[::-1] for j in range(n)]
    mesh(vs, fs, mat(face, "wood" if i < 2 else "stone"), smooth=True)
    tube([(x * 1.03, -0.2, z * 1.03) for x, z in pts + pts[:1]], 0.42, mat(rim, "metal"), res=3)
    for x, z in pts[::2]:
        ball((x * 0.99, -0.65, z * 0.99), 0.34, mat(rim, "metal"), seg=12)
    rune((-0.1, -1.25, 0), 1.7, mat(g, "glow", glow=2.6))
    if i >= 3:
        for s in (-1, 1):
            tube([(s * 3.1, 0, 3.0), (s * 4.4, 0, 3.6), (s * 4.7, 0, 5.0), (s * 4.2, 0, 6.0)], [0.6, 0.5, 0.34, 0.05], mat(BONE, "bone"))
    if i == 5:
        skull((-0.2, -0.6, 4.4), 1.2, 0)


def map_():
    p = mat(PAPER, "cloth", scale=0.5)
    vs = [(-4 + 8 * i / 12, 0.35 * math.sin(i * 1.55), z) for z in (-3, 3) for i in range(13)]
    o = mesh(vs, [(i, i + 1, 14 + i, 13 + i) for i in range(12)], p)
    q = o.modifiers.new("t", "SOLIDIFY")
    q.thickness = 0.25
    for i, (x, z) in enumerate([(-3.0, -1.8), (-2.0, -1.1), (-1.2, -0.2), (-0.1, 0.1), (0.9, -0.3), (1.8, 0.3)]):
        ball((x, -0.55, z), 0.3, mat("4a3424", "cloth"), (1.3, 0.5, 0.8), seg=12)
    for a in (45, -45):
        box((2.9, -0.6, 1.5), (0.5, 0.25, 2.2), mat("a02a30", "cloth"), 0.08, rot=(0, a, 0))
    o = new(lambda: skull((-2.6, -0.5, 1.6), 0.75, 0))


def gear():
    m = mat("8a8690", "metal")
    lathe((0, 0, 0), [(1.2, -0.6), (2.7, -0.6), (2.7, 0.6), (1.2, 0.6), (1.2, -0.6)], m, rot=(90, 0, 0), n=40)
    for i in range(8):
        a = math.pi / 4 * i
        box((math.cos(a) * 2.9, 0, math.sin(a) * 2.9), (1.25, 1.2, 1.35), m, 0.16, rot=(0, -math.degrees(a), 0))


def lock():
    m = mat("8a8690", "metal")
    box((0, 0, -1.2), (4.6, 1.8, 3.9), mat("6a6668", "metal"), 0.5)
    tube([(-1.5, 0, 0.4), (-1.5, 0, 2.2), (-1.0, 0, 3.4), (1.0, 0, 3.4), (1.5, 0, 2.2), (1.5, 0, 0.4)], 0.48, m)
    ball((0, -0.9, -0.8), 0.6, mat(INK), (1, 0.4, 1), seg=16)
    box((0, -0.95, -1.7), (0.5, 0.3, 1.4), mat(INK), 0.05)


def star(on):
    pts = [((3.6 if i % 2 == 0 else 1.65) * math.sin(math.pi / 5 * i), (3.6 if i % 2 == 0 else 1.65) * math.cos(math.pi / 5 * i)) for i in range(10)]
    vs = [(x, 0, z) for x, z in pts] + [(0, -1.1, 0), (0, 0.8, 0)]
    fs = [(i, (i + 1) % 10, 10) for i in range(10)] + [((i + 1) % 10, i, 11) for i in range(10)]
    m = mat("f0b02c", "metal", scale=0.5) if on else mat("3a3444", "stone")
    o = mesh(vs, fs, m, smooth=False)
    q = o.modifiers.new("b", "BEVEL")
    q.width, q.segments = 0.16, 2


def play():
    lathe((0, 0.4, 0), [(3.7, -0.3), (3.9, 0), (3.7, 0.4), (3.1, 0.5), (3.0, 0.2), (0.1, 0.2)], mat("4a4650", "metal"), rot=(90, 0, 0), n=48)
    vs = [(-1.3, y, z) for y in (-0.5, 0.4) for z in (-1.9, 1.9)] + [(2.1, -0.5, 0), (2.1, 0.4, 0)]
    o = mesh(vs, [(0, 1, 4), (3, 2, 5), (0, 2, 3, 1), (1, 3, 5, 4), (2, 0, 4, 5)], mat("7af0a0", "glow", glow=1.6), smooth=False)
    o.location = (0, -0.6, 0)
    q = o.modifiers.new("b", "BEVEL")
    q.width, q.segments = 0.25, 3


def clock_():
    w = mat("7a5636", "wood")
    for z in (-3.3, 3.3):
        cyl((0, 0, z), 2.5, 0.7, w, 0.2)
    for s in (-1, 1):
        tube([(s * 2.0, -0.2, -3.0), (s * 2.0, -0.2, 3.0)], 0.28, w)
    lathe((0, 0, 0), [(1.7, -2.9), (1.75, -2.0), (1.0, -0.8), (0.28, 0), (1.0, 0.8), (1.75, 2.0), (1.7, 2.9)], mat("a8d8f0", "crystal"))
    lathe((0, -0.3, 0), [(1.6, -2.85), (1.5, -1.9), (0.15, -1.0)], mat("ffc860", "glow", glow=1.5))


def swords():
    for s in (-1, 1):
        def f():
            m = mat("b8bec8", "metal")
            o = mesh([(-0.62, 0, -1.2), (0, -0.3, -1.2), (0.62, 0, -1.2), (0, 0.3, -1.2), (-0.5, 0, 3.6), (0, -0.25, 3.6), (0.5, 0, 3.6), (0, 0.25, 3.6), (0, 0, 4.8)], [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (4, 5, 8), (5, 6, 8), (6, 7, 8), (7, 4, 8)], m, smooth=False)
            box((0, 0, -1.4), (3.0, 0.7, 0.6), mat("c08a3a", "metal"), 0.18)
            cyl((0, 0, -2.6), 0.36, 2.0, mat("5a3024", "cloth"), 0.1)
            ball((0, 0, -3.8), 0.6, mat("c08a3a", "metal"))
        o = new(f)
        for q in o:
            q.location.y += 0.5 * s
        turn(o, (0, 0, 0), 38 * s)


def check():
    tube([(-2.6, 0, 0.1), (-0.9, 0, -1.9), (-0.8, 0, -1.9), (2.8, 0, 2.4)], 0.75, mat("4aa81e", "glow", glow=0.8), res=5)


def cross():
    for s in (-1, 1):
        tube([(-2.2, 0, -2.2 * s), (2.2, 0, 2.2 * s)], 0.75, mat("b8301e", "glow", glow=0.7), res=5)


def arrow():
    m = mat("f4ead6", "bone")
    tube([(1.4, 0, 2.7), (-1.7, 0, 0.05), (-1.7, 0, -0.05), (1.4, 0, -2.7)], 0.7, m, res=5)


def hand():
    """Костяная рука указывает вверх: обучение."""
    b = mat(BONE, "bone")
    fuse([ball((0, 0, -1.6), 1.6, b, (1.05, 0.55, 1.1)), tube([(0, 0, -4.8), (0, 0, -2.4)], 0.75, b)], b, 0.12, 4)
    for x, l, k in ((-1.15, 3.9, 0.5), (-0.35, 1.5, 0.5), (0.45, 1.35, 0.48), (1.15, 1.1, 0.42)):
        z = -0.4
        for i in range(3 if l > 2 else 2):
            q = l * (0.46, 0.32, 0.22)[i]
            tube([(x, -0.3 * i if l < 2 else 0, z), (x, -0.3 * i if l < 2 else 0, z + q * 0.9)], [k, k * 0.8], b)
            z += q
    tube([(1.3, -0.4, -2.1), (2.4, -0.7, -1.2), (2.6, -0.8, -0.3)], [0.6, 0.5, 0.35], b)
    for z in (-3.6, -4.2):
        ring((0, 0, z), 0.95, 0.2, mat("c08a3a", "metal"))


def boss():
    skull((-0.4, 0, 0), 2.7, 0)
    for s in (-1, 1):
        tube([(s * 1.8 - 0.3, 0.3, 1.6), (s * 3.6, 0.2, 2.2), (s * 4.3, 0, 3.8), (s * 3.7, -0.2, 5.0)], [0.85, 0.7, 0.42, 0.05], mat("4a4048", "bone"))
    for x in (0.55, 2.0):
        ball((x, -2.6 + (x - 0.55) * 0.5, -0.1), 0.3, mat("ff5a2e", "glow", glow=6), seg=12)


# --------------------------------------------------- рамы: углы не тянутся, середина тянется
def panel():
    w = 32
    box((0, 1.4, 0), (w - 1, 1, w - 1), mat("2c2430", "stone", scale=0.35), 0.2)
    B = Bricks(7)
    for s in (-1, 1):
        B.add((s * (w / 2 - 0.9), 0, 0), X, Y, Z, (1.8, 1.8, w - 0.2), (0.95, 1.05))
        B.add((0, -0.15, s * (w / 2 - 0.9)), Z, Y, X, (1.8, 1.8, w - 0.4), (0.95, 1.05))
    B.build(mat("6a4e36", "wood", vc=True), 0.22, 0.12, 0.7, 2)
    m = mat(IRON, "metal")
    for a in (-1, 1):
        for b in (-1, 1):
            box((a * (w / 2 - 2.2), -1.15, b * (w / 2 - 0.9)), (4.6, 0.4, 2.1), m, 0.15)
            box((a * (w / 2 - 0.9), -1.05, b * (w / 2 - 3.2)), (2.1, 0.4, 2.8), m, 0.15)
            for q in ((0.9, 0.9), (3.5, 0.9), (0.9, 3.5)):
                ball((a * (w / 2 - q[0]), -1.45, b * (w / 2 - q[1])), 0.36, m, seg=14)


def paper():
    rnd = random.Random(4)
    pts = []
    for s in range(4):
        for i in range(14):
            t, e = -8 + 16 * i / 14, 8 + rnd.uniform(-0.18, 0.22)
            pts.append([(t, e), (e, -t), (-t, -e), (-e, t)][s])
    n = len(pts)
    vs = [(x, 0, z) for x, z in pts] + [(x * 0.93, -0.15, z * 0.93) for x, z in pts]
    fs = [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)] + [tuple(range(n, 2 * n))]
    o = mesh(vs, fs, mat(PAPER, "cloth", scale=0.3), smooth=False)
    o.modifiers.new("t", "SOLIDIFY").thickness = 0.3


def button(c, rim="3c3438", w=20.0, h=9.0):
    box((0, 0.6, 0), (w, 1.6, h), mat(rim, "metal", scale=0.4), 0.9)
    o = box((0, -0.5, 0.25), (w - 1.3, 1.4, h - 1.6), mat(c, "skin", scale=0.25), 0.85)
    o.modifiers["b"].segments = 6


def slot():
    w = 16
    box((0, 1.0, 0), (w, 0.8, w), mat("4a3a30", "wood", scale=0.4), 0.5)
    box((0, 0.4, 0), (w - 1.0, 0.9, w - 1.0), mat("1c1722", "stone", scale=0.4), 0.7)


def bar():
    box((0, 0.6, 0), (16, 1.6, 4.4), mat("4a4650", "metal", scale=0.4), 1.6)
    box((0, -0.3, 0), (15, 0.8, 3.4), mat("120e18", "plain"), 1.4)


def fill():
    o = box((0, 0, 0), (10, 2.4, 3.0), mat("e8e8e8", "plain"), 1.15)
    o.modifiers["b"].segments = 6


def ribbon():
    c = mat("7a2428", "cloth", scale=0.5)
    box((0, 0, 0), (30, 0.5, 5.4), c, 0.15)
    for s in (-1, 1):
        vs = [(s * 14, 0.6, -3.6), (s * 20, 0.8, -3.6), (s * 17.8, 0.8, -0.9), (s * 20, 0.8, 1.8), (s * 14, 0.6, 1.8)]
        o = mesh(vs, [(0, 1, 2, 3, 4) if s > 0 else (4, 3, 2, 1, 0)], mat("5a1a20", "cloth", scale=0.5), smooth=False)
        o.modifiers.new("t", "SOLIDIFY").thickness = 0.3
    for z in (-2.2, 2.2):
        box((0, -0.35, z), (30, 0.15, 0.36), mat("c08a3a", "metal"), 0.05)


# имя: (кто строит, ширина кадра, точек на единицу, центр по высоте, взгляд сверху)
S = {"i_coin": (coin, 9, 16, 0, 8), "i_ruby": (ruby, 11, 15, 0, 12), "i_cup": (cup, 11, 15, 0.3, 14), "i_cards": (cards_, 11, 15, 0, 4), "i_sack": (sack, 10, 15, 0, 12), "i_scroll": (scroll, 10, 15, 0, 4),
     "i_gift": (gift, 11, 14, 0.4, 20), "i_map": (map_, 11, 14, 0, 6), "i_gear": (gear, 9, 14, 0, 6), "i_lock": (lock, 9, 14, 0.4, 6), "i_star": (lambda: star(1), 9, 14, 0, 2), "i_star0": (lambda: star(0), 9, 14, 0, 2),
     "i_play": (play, 9, 14, 0, 2), "i_clock": (clock_, 9, 14, 0, 8), "i_swords": (swords, 12, 15, 0.4, 4), "i_check": (check, 8, 13, 0.2, 2), "i_cross": (cross, 8, 13, 0, 2), "i_arrow": (arrow, 8, 13, 0, 2),
     "i_hand": (hand, 12, 14, -0.8, 6), "i_boss": (boss, 13, 14, 0.8, 4), "i_wild1": (lambda: wild("4a4038", "ffe0a0"), 8, 15, 0, 3), "i_wild2": (lambda: wild("24405e", "8ad8ff"), 8, 15, 0, 3), "i_wild3": (lambda: wild("3a2050", "d0a0ff"), 8, 15, 0, 3),
     "f_panel": (panel, 34, 9, 0, 0.01), "f_paper": (paper, 18, 12, 0, 0.01), "f_green": (lambda: button("5c8a2a"), 22, 10, 0, 0.01), "f_gold": (lambda: button("d08a24"), 22, 10, 0, 0.01), "f_wood": (lambda: button("5c4434"), 22, 10, 0, 0.01),
     "f_red": (lambda: button("9a3024"), 22, 10, 0, 0.01), "f_slot": (slot, 18, 9, 0, 0.01), "f_bar": (bar, 18, 9, 0, 0.01), "f_fill": (fill, 12, 9, 0, 0.01), "f_ribbon": (ribbon, 42, 9, -0.4, 0.01)}
for i in range(1, 5):
    S["i_chest%d" % i] = (lambda i=i: chest(i, False), 13, 17, 0.2, 26)
    S["i_open%d" % i] = (lambda i=i: chest(i, True), 13, 17, 1.2, 26)
for i in range(6):
    S["i_lg%d" % (i + 1)] = (lambda i=i: shield(i), 13, 14, 0.8, 3)
for i in (1, 2, 3):
    S["card%d" % i] = (lambda i=i: panelcard(i), 20, 18, 0, 0.01)


def main():
    a = sys.argv[sys.argv.index("--") + 1:]
    opt = {q[2:].split("=")[0]: (q.split("=") + ["1"])[1] for q in a if q.startswith("--")}
    a = [q for q in a if not q.startswith("--")]
    k = float(opt.get("k", 1))
    for name in a[1:] or list(S):
        fn, span, px, cz, up = S[name]
        clear()
        kit.MATS.clear()
        sc = setup(int(span * px * k), int(span * px * k), int(opt.get("samples", 32)))
        studio()
        ortho(sc, span, (0, 0, cz), up)
        fn()
        shoot(sc, "%s/%s.png" % (a[0], name))
        print("DONE", name, flush=True)


if __name__ == "__main__":
    main()
