"""blender -b --factory-startup --python tools/blender/fx.py -- <папка> [имя ...] [--samples=32]
Мелочь для эффектов: обломки башни и пучки травы каждой арены. Снимок <папка>/<имя>.png и <имя>.json с размером."""
import json, math, os, random, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit
from kit import *  # noqa
from forest import TEAM, MOSS, X, Y, Z


def brick(seed, size):
    B = Bricks(seed)
    a = Vector((1, 0.25, 0.2)).normalized()
    b = a.cross(Vector((0, 0.3, 1))).normalized()
    B.add((0, 0, 0), a, b, a.cross(b), size, (0.8, 1.15), 0.86)
    B.build(mat("8a8692", "stone", moss=MOSS, vc=True), 0.2, 0.42, 0.7, 2)


def tile(t):
    B = Bricks(4)
    B.add((0, 0, 0), X, Vector((0, 0.9, 0.4)).normalized(), Vector((0, -0.4, 0.9)).normalized(), (2.3, 0.34, 2.9), (0.9, 1.2), 0.84)
    B.add((0.7, 0.3, 0.9), Vector((0.96, 0, 0.26)), Y, Vector((-0.26, 0, 0.96)), (1.9, 0.3, 2.3), (0.6, 0.9), 0.84)
    B.build(mat(TEAM[t]["tile"], "stone", moss="56702e", vc=True, scale=1.4), 0.07, 0.08)


def plank():
    B = Bricks(7)
    B.add((0, 0, 0), X, Y, Z, (4.6, 0.6, 1.0), (0.9, 1.1), 0.8)
    B.build(mat("8a6844", "wood", vc=True), 0.08, 0.22, 0.6, 2)
    for i in range(5):  # щепа на сломе
        z = -0.4 + i * 0.2
        tube([(2.1, -0.1, z), (2.7, -0.1, z * 1.1), (3.0 + (i % 3) * 0.4, -0.1, z * 1.3)], [0.16, 0.11, 0.02], mat("b08a5c", "wood"))


def clod(col, seed):
    rnd = random.Random(seed)
    fuse([ball((rnd.uniform(-.8, .8), 0, rnd.uniform(-.5, .5)), rnd.uniform(0.7, 1.2), mat(col, "dirt"), seg=14) for _ in range(5)], mat(col, "dirt"), 0.16, 1, 0.8, 1.4)
    for i in range(7):
        a = rnd.uniform(0.6, 2.5)
        tube([(math.cos(a) * 0.9, -0.3, math.sin(a) * 0.8), (math.cos(a) * 1.6, -0.3, math.sin(a) * 1.7)], [0.1, 0.02], mat("6f8f3a", "leaf"), res=1)


def tuft(col, n, h, seed, w=0.16, lean=0.8, r=1.5):
    grass(-r, r, -0.7, 0.7, n, h, mat(col, "leaf"), seed, w=w, lean=lean)


def t_forest(k):
    tuft("6b9240", 54, 3.6, 3 + k)
    if k == 2:
        for x, z in ((-0.9, 3.4), (0.3, 4.1), (1.1, 3.0)):
            tube([(x * 0.6, -0.8, 0), (x, -0.8, z)], [0.08, 0.05], mat("4a6a30"))
            ball((x, -0.9, z), 0.34, mat("bfa8ff", "glow", glow=1.2), (1, 1, 0.8), seg=12)


def t_grotto(k):
    tuft("46907c", 34, 2.9, 13 + k)
    for x, z, r in (((-0.7, 0, 0.75), (0.9, 0, 0.5)) if k == 1 else ((0.3, 0, 0.9), (-1.1, 0, 0.45), (1.4, 0, 0.4))):
        shroom((x, -0.9, z), r, r * 3.0, "8a7ae0", stem="b8b4d8", dots="d8ccff", tilt=x * 7, seed=3 + k, n=5, glow=True)


def t_pass(k):
    tuft("b4c8dc", 26, 3.2, 23 + k, 0.13, 1.0)
    if k == 2:
        for x, h, a in ((-0.8, 2.4, 14), (0.2, 3.4, -4), (1.1, 2.0, -20)):
            q = cyl((x, -0.6, h / 2), 0.42, h, mat("bfe8ff", "crystal"), 0, r2=0.02, n=6)
            turn([q], (x, 0, 0), a)


def t_mire(k):
    tuft("74903c", 34, 4.0, 33 + k, 0.17, 0.6)
    for x, h in (((-0.6, 5.6), (0.7, 4.8)) if k == 1 else ((0.0, 6.0), (-1.1, 4.6), (1.0, 5.2))):
        tube([(x * 0.6, -0.8, 0), (x * 0.8, -0.8, h * 0.6), (x, -0.8, h)], [0.1, 0.08, 0.05], mat("6a7c3c"))
        ball((x * 0.97, -0.85, h - 0.5), 0.34, mat("5a3a22", "cloth"), (0.9, 0.9, 2.4), seg=14)


def t_mill(k):
    rnd = random.Random(k)
    tuft("a08c40", 26, 3.4, 43 + k, 0.14, 0.7)
    for i in range(7 if k == 1 else 10):
        x, h = rnd.uniform(-1.3, 1.3), rnd.uniform(3.8, 5.2)
        d = x * 0.5 + rnd.uniform(-.3, .3)
        tube([(x * 0.6, -0.8, 0), (x * 0.8, -0.8, h * 0.6), (x + d * 0.4, -0.8, h)], [0.07, 0.06, 0.04], mat("b89a48"))
        for j in range(5):
            for s in (-1, 1):
                ball((x + d * 0.4 + s * 0.13 + d * j * 0.05, -0.9, h - 0.2 + j * 0.24), 0.17, mat("d8b050", "cap"), (0.8, 0.8, 1.5), rot=(0, s * 24, 0), seg=8)


def t_barrow(k):
    tuft("8c7a42", 30, 3.0, 53 + k, 0.14, 1.1)
    for x, h, s in (((-0.4, 4.2, 1), (0.8, 3.2, -1)) if k == 1 else ((0.2, 4.6, -1),)):
        q = [(x * 0.5, -0.8, 0), (x, -0.8, h * 0.5), (x + s * 0.5, -0.8, h)]
        tube(q, [0.13, 0.1, 0.03], mat("4a3a34", "bark"))
        tube([q[1], (x - s * 0.8, -0.8, h * 0.72)], [0.08, 0.02], mat("4a3a34", "bark"))
    if k == 2:
        from forest import skull
        skull((-0.7, -1.4, 0.7), 0.8, 8)


# имя: (кто строит, ширина кадра, точек на единицу, низ кадра: у травы корни на нуле)
SHOTS = {"brick1": (lambda: brick(3, (3.2, 2.2, 1.9)), 6, 12, None), "brick2": (lambda: brick(9, (2.1, 1.8, 1.7)), 5, 12, None), "brick3": (lambda: brick(12, (4.2, 2.2, 2.3)), 7, 12, None),
         "tile_a": (lambda: tile("a"), 6, 12, None), "tile_b": (lambda: tile("b"), 6, 12, None), "plank": (plank, 8, 12, None), "clod1": (lambda: clod("5a4232", 1), 6, 10, None), "clod2": (lambda: clod("4e3a2e", 5), 6, 10, None)}
for key, fn in (("forest", t_forest), ("grotto", t_grotto), ("pass", t_pass), ("mire", t_mire), ("mill", t_mill), ("barrow", t_barrow)):
    for k in (1, 2):
        SHOTS["tuft_%s%d" % (key, k)] = ((lambda f, i: lambda: f(i))(fn, k), 9, 16, 1)


def main():
    a = sys.argv[sys.argv.index("--") + 1:]
    opt = {q[2:].split("=")[0]: q.split("=")[1] for q in a if q.startswith("--")}
    a = [q for q in a if not q.startswith("--")]
    for name in a[1:] or list(SHOTS):
        fn, span, px, low = SHOTS[name]
        clear()
        kit.MATS.clear()
        sc = setup(int(span * px), int(span * px), int(opt.get("samples", 32)))
        studio(1.0 if not low else 0.8)
        cz = span / 2 - 0.8 if low else 0
        ortho(sc, span, (0, 0, cz), 16 if not low else 8)
        fn()
        shoot(sc, "%s/%s.png" % (a[0], name))
        json.dump({"px": px, "cz": cz}, open("%s/%s.json" % (a[0], name), "w"))
        print("DONE", name)


main()
