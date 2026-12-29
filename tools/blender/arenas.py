"""blender -b --factory-startup --python tools/blender/arenas.py -- <папка> [арена[:bg|ground|front] ...] [--px=1.0] [--samples=30]
Ещё пять арен в том же сумраке: grotto грибной грот, pass ледяной перевал, mire топь, mill старая мельница, barrow курган.
Мерки как в arena.py: 1 единица = 20 единиц поля, середина поля X = 0. Высота земли повторяет src/data/arenas_db.lua."""
import json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit, arena
from arena import *  # noqa

GROUND = {"mire": ((-48, 0), (-16, 0), (-10, -3.5), (10, -3.5), (16, 0), (48, 0)), "barrow": ((-48, 0), (-17, 0), (0, 6), (17, 0), (48, 0))}


def height(key):
    """Высота земли в точке x, изломы слегка скруглены."""
    g = GROUND.get(key, ((-48, 0), (48, 0)))

    def raw(x):
        for (a, b), (c, d) in zip(g, g[1:]):
            if x <= c:
                return b if x < a else b + (d - b) * (x - a) / (c - a)
        return g[-1][1]
    return lambda x: sum(raw(x + q) for q in (-0.8, -0.4, 0, 0.4, 0.8)) / 5


def point(p, k, col, r=2):
    ld = bpy.data.lights.new("p", "POINT")
    ld.energy, ld.color, ld.shadow_soft_size = k, col, r
    o = bpy.data.objects.new("p", ld)
    o.location = p
    bpy.context.collection.objects.link(o)


def crag(p, r, s, m, seed, rough=0.5):
    """Скала: шар, изломанный шумом."""
    q = ball(p, r, m, s, rot=(seed * 31 % 30, seed * 17 % 24, seed * 53 % 180), seg=32)
    d = q.modifiers.new("d", "DISPLACE")
    t = bpy.data.textures.new("n", "VORONOI")
    t.noise_scale = r * 0.55
    d.texture, d.strength, d.texture_coords = t, r * rough, "GLOBAL"
    return q


def land(col, y0=5, z=0.7, k=0.3):
    n, m = 60, 40
    vs = [(-300 + 600 * i / n, y0 + 380 * (j / m) ** 2, z * math.sin(i * 0.7) * math.cos(j * 0.9) * min(1, j / 6)) for j in range(m + 1) for i in range(n + 1)]
    mesh(vs, [(j * (n + 1) + i, j * (n + 1) + i + 1, (j + 1) * (n + 1) + i + 1, (j + 1) * (n + 1) + i) for j in range(m) for i in range(n)], mat(col, "dirt", scale=k))


def lights_in_grass(n, cols, seed, x=66, y=(8, 34), z=(1.0, 2.0)):
    rnd = random.Random(seed)
    for _ in range(n):
        ball((rnd.uniform(-x, x), rnd.uniform(*y), rnd.uniform(*z)), rnd.uniform(0.14, 0.26), mat(rnd.choice(cols), "glow", glow=2.4), seg=10)


def soil(key, dirt, stones, turf, hang, grassy, seed=9, crust=None):
    """Пласт земли в разрезе. turf — верх, hang — цвет свисающей кромки, crust — снег или мох валиком."""
    h, rnd = height(key), random.Random(seed)
    n, m, vs = 260, 40, []
    for j in range(m + 1):
        for i in range(n + 1):
            x, d = -67 + 134 * i / n, j / m
            z = h(x) * (1 - d) - 20 * d
            vs.append((x, -3.4 + 0.6 * math.sin(x * 0.9 + z * 0.5) * math.sin(z * 0.8 + x * 0.3) + rnd.uniform(-0.16, 0.16), z))
    mesh(vs, [(j * (n + 1) + i, (j + 1) * (n + 1) + i, (j + 1) * (n + 1) + i + 1, j * (n + 1) + i + 1) for j in range(m) for i in range(n)], mat(dirt, "dirt", scale=0.7))
    st = [mat(c, "stone", scale=0.8) for c in stones]
    for i in range(120):
        x, r = rnd.uniform(-66, 66), rnd.uniform(0.3, 1.5)
        z = min(h(x) - 2.2 - r, -rnd.uniform(2.2, 19))
        crag((x, -3.2, z), r, (rnd.uniform(1, 1.7), 0.7, rnd.uniform(0.6, 0.95)), rnd.choice(st), i, 0.4)
    top = [(-67 + 134 * i / n, y, h(-67 + 134 * i / n)) for y in (-4.0, 8) for i in range(n + 1)]
    mesh(top, [(i, i + 1, n + 2 + i, n + 1 + i) for i in range(n)], mat(turf, "dirt", scale=0.4))
    V, F, C = [], [], []
    for i in range(6500):
        x = rnd.uniform(-67, 67)
        L = max(0.3, rnd.uniform(0.5, 1.5) * (0.95 + 0.6 * math.sin(x * 0.55) + 0.4 * math.sin(x * 1.7 + 1)))
        j, y, k, z = len(V), -4.0 - rnd.uniform(0, 0.5), rnd.uniform(0.7, 1.25), h(x)
        V += [(x - 0.13, y, z + 0.12), (x + 0.13, y, z + 0.12), (x + rnd.uniform(-.35, .35), y - 0.15, z - L)]
        F.append((j, j + 1, j + 2))
        C += [(k, k, 0.8 * k)] * 2 + [(0.4 * k, 0.5 * k, 0.5 * k)]
    mesh(V, F, mat(hang, "leaf"), cols=C, smooth=False)
    if crust:
        q = [ball((x, -4.1, h(x) - 0.1 - rnd.uniform(0, 0.3)), rnd.uniform(0.5, 0.95), mat(crust, "stem"), (1.6, 0.9, rnd.uniform(0.6, 1.0)), seg=12) for x in (-66.5 + i * 0.9 for i in range(149))]
        fuse(q, mat(crust, "stem"), 0.22, 4, 0.15, 0.8)
    if grassy:
        grass(-67, 67, -3.6, 1.0, 10000, 1.15, mat(grassy, "leaf"), 7, z=lambda x, y: h(x), w=0.09, lean=0.8)
    return h, rnd


def roots(h, rnd, n, col="5a4230"):
    b = mat(col, "bark")
    for i in range(n):
        x, L, s = rnd.uniform(-65, 65), rnd.uniform(3, 12), rnd.choice((-1, 1))
        k, z = 1 + (L > 8) * 0.9, h(x)
        tube([(x, -3.8, z + 0.2), (x + s, -4.2, z - L * 0.3), (x + s * 2.4, -4.1, z - L * 0.65), (x + s * rnd.uniform(1, 6), -3.7, z - L)], [0.42 * k, 0.32 * k, 0.2 * k, 0.03], b)


def crystals(x, z, col, s=1.0, y=-4.8, light=None):
    cr = mat(col, "crystal")
    for dx, h, r, a in ((-2.6, 6.0, 0.95, -18), (0, 8.4, 1.3, 2), (2.7, 5.6, 1.0, 20), (-4.6, 3.6, 0.65, -36), (4.8, 3.4, 0.65, 38), (1.2, 3.6, 0.55, 9)):
        q = [cyl((x + dx * s, y, z + h * s * 0.4), r * s * 0.8, h * s, cr, 0.05, n=6, r2=r * s), cyl((x + dx * s, y, z + h * s * 0.9 + r * s * 0.7), r * s, r * s * 1.5, cr, 0.03, r2=0.02, n=6)]
        for o in q:
            for p in o.data.polygons:
                p.use_smooth = False
        turn(q, (x + dx * s, y, z), a)
    if light:
        point((x, y - 4, z + 4 * s), light[0], light[1], 1.5)


def edge(key, col, n=5600, h0=1.05, dots=None, seed=11):
    """Трава перед ногами бойцов."""
    h, rnd = height(key), random.Random(seed)
    grass(-67, 67, -4.3, -3.5, n, h0, mat(col, "leaf"), seed, z=lambda x, y: h(x) - 0.35 + 0.22 * math.sin(x * 0.8) + 0.15 * math.sin(x * 2.1), w=0.095, lean=0.9)
    for i in range(16 if dots else 0):
        x = rnd.uniform(-64, 64)
        tube([(x, -4.2, h(x) - 0.4), (x + 0.1, -4.2, h(x) + 1.0)], 0.045, mat("4a6a30"))
        ball((x + 0.1, -4.3, h(x) + 1.15), 0.2, mat(rnd.choice(dots), "glow", glow=2.2), (1, 1, 0.75), seg=12)


# ================================================================= ГРИБНОЙ ГРОТ
def grotto_bg():
    """Пещера: в проломе свода луна, грибы выше башен, сталактиты, на полке спит каменный лик."""
    sky(("c8f0e0", "7ac0b8", "3a7480", "234858", "142a38"), ("d8fff0", "a8d8cc", 17))
    kit.MATS.clear()
    kit.FOG = ("3c6a78", D + 12, D + 300, 0.92)
    rnd = random.Random(4)
    dark = mat("4a4a60", "stone", moss="3e6a4a", scale=0.2)
    for i in range(30):  # свод с проломом над серединой
        a = math.radians(-8 + i * 6.8)
        if 84 < math.degrees(a) < 116:
            continue
        crag((math.cos(a) * 98 - 4, 120 + rnd.uniform(-14, 14), 8 + math.sin(a) * 58), rnd.uniform(15, 21), (1.1, 0.8, 1), dark, i, 0.45)
    for i in range(24):
        x = -74 + i * 6.6 + rnd.uniform(-2, 2)
        if -22 < x < 6:
            continue
        L = rnd.uniform(7, 19)
        q = cyl((x, 74 + rnd.uniform(-10, 14), 55 - L / 2), 0.1, L + 6, dark, 0, r2=rnd.uniform(1.6, 3.2), n=11)
        q.modifiers.new("s", "SUBSURF").render_levels = 1
    for i, (x, y, r, h, c, t) in enumerate(((-58, 60, 13, 38, "3a6ab0", 7), (-37, 92, 10, 27, "7a4ab8", -5), (62, 62, 14, 34, "7a4ab8", -7), (41, 88, 9, 25, "2fa89a", 5), (22, 118, 8, 19, "3a6ab0", 4), (-14, 122, 7, 15, "2fa89a", -5))):
        with part("cap%d" % (i + 1), (x, y, 0)):
            shroom((x, y, 0), r, h, c, stem="8a8aa0", dots="c8fff0", tilt=t, seed=int(abs(x)), n=11, lean=t * 0.012, glow=False)
        point((x, y - r * 0.6, h - r * 0.35), 9000 * r / 10, tuple(rgb(c)), 3)
    m = mat("5c5c72", "stone", moss="4a7a4a", scale=0.35)  # каменный лик
    with part("face", (9, 92, 0)):
        fuse([ball((9, 96, 13), 11, m, (0.95, 0.6, 1.2)), ball((9, 88, 11), 3.2, m, (0.8, 1, 1.7)), box((9, 90, 18), (15, 4, 3), m, 0.8), ball((9, 90, 4), 6, m, (1.1, 0.7, 0.6))], m, 0.5, 4, 1.4, 3)
        for s in (-1, 1):
            ball((9 + s * 4.2, 88.3, 14.6), 1.7, mat("0c0a14"), (1.2, 0.5, 0.62), seg=18)
    spot("eye", (4.8, 87.3, 14.5), (13.2, 87.3, 14.5))
    with part("snail", (-10, 66, 0)):  # улитка со светящимся домиком
        b, x, y = mat("8a9a8a", "slime"), -10, 66
        fuse([ball((x, y, 0.9), 1.5, b, (3.0, 0.8, 0.6)), ball((x + 4.6, y, 2.3), 1.25, b, (0.9, 0.8, 1.5)), ball((x + 5.1, y, 3.9), 1.1, b, (1.1, 0.8, 0.9)), ball((x - 4.4, y, 0.5), 0.8, b, (2.4, 0.7, 0.5))], b, 0.18, 6)
        for s in (-1, 1):
            tube([(x + 5.3, y + s * 0.4, 4.4), (x + 5.9, y + s * 0.6, 5.8), (x + 6.4, y + s * 0.7, 6.7)], [0.2, 0.15, 0.12], b)
            ball((x + 6.45, y + s * 0.7, 6.9), 0.34, mat("7affd8", "glow", glow=3.5), seg=12)
        sh = mat("5a4a78", "stone", scale=1.2)
        ball((x - 0.6, y, 4.4), 3.6, sh, (1, 0.62, 1))
        tube([(x - 0.6 + math.cos(a * 0.6) * (3.3 - a * 0.19), y - 2.0 - a * 0.045, 4.4 + math.sin(a * 0.6) * (3.3 - a * 0.19)) for a in range(17)], [0.3 - i * 0.012 for i in range(17)], mat("7affd8", "glow", glow=1.8))
    with part("jelly", (-24, 60, 26)):  # воздушная медуза
        x, y, z = -24, 60, 26
        lathe((x, y, z), [(0.6, -0.1), (2.2, -0.3), (2.7, 0.1), (2.5, 1.1), (1.7, 2.1), (0.4, 2.6)], mat("6ad8ff", "slime"), wob=0.05, seed=3)
        ball((x, y, z + 0.7), 1.3, mat("a8f0ff", "glow", glow=1.6), (1.1, 1, 0.7))
        for i in range(9):
            a, L = i * 0.7, 4 + (i * 37 % 5)
            q = (x + math.cos(a) * 1.6, y + math.sin(a) * 1.2)
            tube([(*q, z), (q[0] + 0.5 * math.sin(i), q[1], z - L * 0.35), (q[0] - 0.6 * math.sin(i * 2), q[1], z - L * 0.7), (q[0] + 0.4 * math.cos(i), q[1], z - L)], [0.17, 0.13, 0.09, 0.02], mat("8adcff", "glow", glow=0.9), res=2)
    land("2c4440")
    for i in range(18):
        x, r = rnd.uniform(-66, 66), rnd.uniform(0.8, 2.6)
        shroom((x, rnd.uniform(12, 44), 0), r, r * rnd.uniform(1.6, 2.8), rnd.choice(("49c8c0", "8a6ae8", "3f8ad8")), stem="8a9a98", dots="e8fff0", tilt=rnd.uniform(-12, 12), seed=i, n=6, glow=True)
    for i in range(20):
        crag((rnd.uniform(-70, 70), rnd.uniform(16, 50), 0.4), rnd.uniform(1.2, 3.4), (1.4, 1, 0.8), dark, 60 + i)
    grass(-74, 74, 5, 40, 12000, 1.3, mat("3f7a6a", "leaf"), 5, w=0.12, lean=0.8)
    for i in range(20):
        fern(rnd.uniform(-68, 68), rnd.uniform(9, 26), rnd.uniform(1.6, 3.0), 120 + i, "3f8a78")
    lights_in_grass(60, ("7affd8", "a8a0ff", "7fc8ff"), 3)


def grotto_ground():
    h, rnd = soil("grotto", "3e3848", ("5c5870", "6c6880", "4c4a62"), "2c4440", "3f7a6a", "3f8a78")
    roots(h, rnd, 14, "4a4458")
    m = mat("7a3aa0", "slime")  # студень посередине: 790-1130 единиц поля
    q = [ball((x, -3.6, -0.55 + 0.12 * math.sin(x * 2)), 1.25, m, (1.3, 1, 0.75), seg=16) for x in (-8.4 + i * 1.05 for i in range(17))]
    q += [tube([(x, -4.4, -0.8), (x + 0.1, -4.7, -0.8 - L * 0.5), (x, -4.6, -0.8 - L)], [0.6, 0.4, 0.55], m) for x, L in ((-7.2, 3.4), (-4.6, 5.2), (-1.2, 2.6), (1.6, 4.4), (4.4, 6.0), (7.0, 3.0))]
    fuse(q, m, 0.2, 5, 0.18, 1.0)
    for i in range(16):
        ball((rnd.uniform(-8, 8), -4.7, rnd.uniform(-1.3, 0)), rnd.uniform(0.12, 0.3), mat("e0a0ff", "glow", glow=2), seg=10)
    point((0, -10, -2), 1300, (0.75, 0.35, 1))
    crystals(-46, -15, "8a5ae8", 1.0, light=(1300, (0.6, 0.4, 1)))
    crystals(44, -13.5, "38b8c8", 0.9, light=(1200, (0.3, 0.95, 1)))
    crystals(20, -17, "8a5ae8", 0.5)
    for x, z, r, c in ((-24, -4.6, 0.9, "49c8c0"), (-22.4, -5.2, 0.6, "49c8c0"), (31, -5.0, 0.8, "8a6ae8"), (-61, -5.5, 0.8, "49c8c0"), (58, -6, 0.9, "49c8c0")):
        shroom((x, -4.4, z), r, r * 1.5, c, stem="8a9a98", dots="e8fff0", tilt=8, seed=int(x) + 90, n=4, glow=True)


# ================================================================ ЛЕДЯНОЙ ПЕРЕВАЛ
def pine(x, y, h, seed):
    rnd = random.Random(seed)
    cyl((x, y, h * 0.45), h * 0.03, h * 0.95, mat("3e342e", "bark"), 0, r2=h * 0.008, n=9)
    sn, gr = mat("a8bcd0", "stem"), mat("2c4448", "leaf")
    for i in range(9):
        t = i / 9
        z, r = h * (0.16 + 0.8 * t), h * 0.21 * (1 - t) + h * 0.02
        V, F, C = [], [], []
        for k in range(90):
            a, L, j, e = rnd.uniform(0, 6.283), r * rnd.uniform(0.7, 1.15), len(V), rnd.uniform(0.6, 1.2)
            d, w = Vector((math.cos(a), math.sin(a), 0)), Vector((-math.sin(a), math.cos(a), 0)) * r * 0.1
            p = Vector((x, y, z))
            V += [tuple(p - w), tuple(p + w), tuple(p + d * L - Vector((0, 0, L * 0.55)))]
            F.append((j, j + 1, j + 2))
            C += [(e, e, e)] * 3
        mesh(V, F, gr, cols=C, smooth=False)
        cloak((x, y, z + h * 0.012), [(r * 0.1, 0.02 * h), (r * 0.5, -r * 0.14), (r * 0.82, -r * 0.36)], sn, 6, 0.12, r * 0.12, seed + i)


def pass_bg():
    """Перевал: острые пики, замёрзшая голова дракона, ели в снегу, полуразрушенная застава."""
    sky(("e8f4ff", "a8c8e0", "5e8cb0", "3a5e88", "1c3052"), ("f0f8ff", "c0d4e8", 20))
    kit.MATS.clear()
    kit.FOG = ("6c8cae", D + 30, D + 520, 0.88)
    rnd = random.Random(8)
    rk, sn = mat("2e384c", "stone", scale=0.1), mat("a8c0d8", "stem")
    for x, y, h, r, sd in ((-120, 250, 92, 46, 1), (-70, 290, 118, 52, 2), (-14, 330, 74, 46, 3), (44, 300, 104, 50, 4), (98, 260, 124, 54, 5), (150, 250, 84, 44, 6), (-160, 240, 70, 40, 7)):
        n, m, V = 96, 40, []
        r2 = random.Random(sd)
        ph = [r2.uniform(0, 6.28) for _ in range(6)]
        for j in range(m + 1):
            t = j / m
            for i in range(n):
                a = 6.283 * i / n
                k = r * (1 - t) ** 1.25 * (1 + 0.34 * math.sin(3 * a + ph[0] + t * 3) + 0.24 * abs(math.sin(5 * a + ph[1] - t * 4)) + 0.14 * math.sin(13 * a + ph[2] + t * 9) + 0.1 * math.sin(t * 26 + ph[5]))
                V.append((x + math.cos(a) * k + math.sin(t * 5 + ph[3]) * 4, y + math.sin(a) * k * 0.7, h * t + 2.2 * math.sin(9 * a + ph[4]) * math.sin(t * 9) * (1 - t)))
        o = mesh(V, [(j * n + i, j * n + (i + 1) % n, (j + 1) * n + (i + 1) % n, (j + 1) * n + i) for j in range(m) for i in range(n)], rk, smooth=False)
        o.data.materials.append(sn)
        for p in o.data.polygons:  # снег на пологом и выше середины
            if p.normal.z > 0.3 + 0.3 * r2.random() and p.center.z > h * 0.18 or p.center.z > h * (0.74 + 0.12 * r2.random()):
                p.material_index = 1
    ice, bone = mat("7ab8d8", "crystal"), mat("9aa8b0", "bone")  # череп дракона во льду
    with part("jaw", (30, 90, 4)):  # нижняя челюсть остаётся в снегу
        fuse([ball((10, 88, 0.6), 5, bone, (2.6, 0.8, 0.42)), ball((23, 90, 3.0), 5, bone, (1.5, 0.75, 0.8))], bone, 0.5, 5, 0.8, 2.5)
        for i in range(8):
            cyl((0 + i * 2.7, 84.6, 3.2), 0.7, 3.0, bone, 0, r2=0.05, n=9)
    with part("skull", (31, 90, 5)):
        g = [ball((24, 92, 11), 9, bone, (1.25, 0.8, 0.85)), ball((9, 88, 6.4), 6.4, bone, (1.7, 0.75, 0.6), rot=(0, -12, 0)), ball((0, 86, 5.6), 3.4, bone, (1.3, 0.9, 0.8))]
        fuse(g, bone, 0.5, 5, 1.0, 2.5)
        for y, k in ((84, 1), (97, 0.9)):
            tube([(29, y, 16), (38, y + 1, 22), (48, y + 2, 23), (56, y + 2, 29)], [3.0 * k, 2.5 * k, 1.5 * k, 0.2], bone)
            tube([(24, y, 18), (30, y, 26), (38, y, 31)], [1.8 * k, 1.2 * k, 0.15], bone)
        ball((19.5, 84.6, 13), 2.5, mat("0a1420"), (1.2, 0.5, 0.8), seg=18)
        for i in range(9):
            cyl((-2 + i * 2.7, 83.5, 2.6), 0.05, 4.0 - 0.2 * i, bone, 0, r2=0.8, n=9)
    spot("eye", (19.5, 83.4, 12.9))
    spot("mouth", (-2, 84, 3))
    fur, x, y = mat("5a4438", "cloth", scale=0.4), -8, 150  # мамонт бредёт вдалеке
    with part("mamb", (x - 1, y, 9)):
        fuse([ball((x - 4, y, 11), 6.2, fur, (1.25, 0.8, 1.0)), ball((x + 3, y, 14), 5.0, fur, (1.1, 0.8, 1.1)), ball((x + 8.4, y, 14.6), 3.9, fur, (0.95, 0.85, 1.25)), ball((x - 9, y, 9), 4, fur, (1, 0.8, 1.2))], fur, 0.4, 5, 0.9, 1.6)
        tube([(x + 11, y - 1, 14), (x + 13.2, y - 1, 9), (x + 12.6, y - 1, 4.6), (x + 14.6, y - 1, 3.6)], [1.5, 1.1, 0.8, 0.4], fur)
        for s in (-1, 1):
            tube([(x + 10.4, y + s * 2, 12.4), (x + 13.4, y + s * 2.8, 8.2), (x + 17.6, y + s * 2.6, 7.6), (x + 19.6, y + s * 1.6, 11)], [0.75, 0.7, 0.5, 0.06], bone)
        leaves([(x - 4, y, 7.4, 5.4), (x + 3, y, 8.6, 4.4), (x + 8, y, 11, 3)], 1500, 1.6, mat("5e4638", "leaf"), 4, tone=(0.5, 1.0))
    with part("mamf", (x + 3.4, y - 2, 8)):
        cyl((x + 3.4, y - 2, 4.2), 1.7, 8.6, fur, 0.4, r2=2.1)
    with part("mamr", (x - 7.6, y - 2, 8)):
        cyl((x - 7.6, y - 2, 4.2), 1.7, 8.6, fur, 0.4, r2=2.2)
    for x, y, h, r, a in ((40, 80, 11, 2.0, 18), (45, 82, 8, 1.6, 32), (33, 78, 7, 1.5, -12), (-24, 74, 9, 1.7, -14), (-28, 76, 13, 2.2, 6), (-32, 73, 7, 1.4, 24)):
        q = [cyl((x, y, h * 0.4), r * 0.8, h, ice, 0.1, n=6, r2=r), cyl((x, y, h * 0.9 + r * 0.7), r, r * 1.6, ice, 0.05, r2=0.02, n=6)]
        turn(q, (x, y, 0), a)
    B = Bricks(3)  # остатки заставы
    for j in range(17):
        for i in range(16):
            a = 6.283 * (i + 0.5 * (j % 2)) / 16
            if j > 10 + 4 * math.sin(a * 1.5 + 1) or math.sin(a) > 0.5:
                continue
            d = Vector((math.cos(a), math.sin(a), 0))
            B.add(Vector((-50, 96, j * 1.9 + 0.9)) + d * 8.4, Vector((-d.y, d.x, 0)), d, Vector((0, 0, 1)), (3.1, 1.8, 1.75), (0.6, 1.2))
    B.build(mat("6a7488", "stone", moss="b8c8d8", vc=True, scale=0.5), 0.2, 0.25, 0.8)
    box((-50, 87.6, 15), (2.6, 1, 5), mat("ffa040", "glow", glow=2), 0.3)
    spot("window", (-50, 87, 15))
    for i, x in enumerate((-72, -62, -40, -30, 50, 60, 68, 76, -78)):
        pine(x + rnd.uniform(-2, 2), rnd.uniform(52, 92), rnd.uniform(24, 44), 30 + i)
    land("9ab0c8", z=1.4)
    for i in range(26):
        q = crag((rnd.uniform(-72, 72), rnd.uniform(14, 52), 0.2), rnd.uniform(1.4, 4.0), (1.7, 1, 0.55), sn if i % 3 else rk, i, 0.3)
    grass(-74, 74, 6, 40, 1800, 1.8, mat("7a8a8c", "leaf"), 5, w=0.1, lean=0.8)
    lights_in_grass(26, ("bfeeff", "ffffff"), 3)


def pass_ground():
    h, rnd = soil("pass", "4a4c60", ("6a7088", "7c829a", "5a6078"), "a8bcd0", "b4c8dc", None, crust="b8ccde")
    ice = mat("5aa8d0", "crystal")  # лёд: 420-1500 единиц поля
    o = box((0, -3.4, -1.0), (54, 1.9, 2.1), ice, 0.5)
    for i in range(46):
        x, L = -26.4 + i * 1.17 + rnd.uniform(-.4, .4), rnd.uniform(1.4, 6.0)
        cyl((x, -4.35, -1.7 - L / 2), 0.03, L, ice, 0, r2=rnd.uniform(0.25, 0.7), n=7)
    for i in range(18):
        x = rnd.uniform(-25, 25)
        tube([(x, -4.45, -0.2), (x + rnd.uniform(-1, 1), -4.46, -1.0), (x + rnd.uniform(-2, 2), -4.45, -1.9)], 0.05, mat("e8fbff", "glow", glow=1.2), res=2)
    bone = mat("a8a890", "bone")  # вмёрзший мамонт
    for i in range(6):
        x, k = 34 + i * 3.0, (6.0, 7.2, 7.6, 7.2, 6.0, 4.4)[i]
        tube([(x, -4.0, -15.6), (x - 1.6, -5.0, -15.0 + k * 0.4), (x - 1.1, -5.0, -15.2 + k * 0.85), (x + 1.4, -4.6, -15.0 + k)], [0.6, 0.55, 0.46, 0.1], bone)
    fuse([ball((56.5, -4.3, -12.6), 3.2, bone, (0.9, 0.7, 1.15)), ball((58.2, -4.8, -14.8), 1.7, bone, (0.9, 0.7, 1.1))], bone, 0.22, 4, 0.2, 0.7)
    ball((57.3, -6.3, -12.6), 0.8, mat("0a0810"), (1, 0.6, 1.1), seg=16)
    for y, k in ((-5.6, 1), (-4.2, 0.85)):
        tube([(58.4, y, -15.4), (62.5, y - 0.4, -17.4), (65.6, y - 0.3, -14.6), (65.0, y, -11.2)], [0.75 * k, 0.65 * k, 0.45 * k, 0.05], bone)
    crystals(-47, -15.5, "5ab8e8", 1.0, light=(1200, (0.45, 0.8, 1)))
    crystals(-20, -17, "5ab8e8", 0.45)
    o = [box((14, -4.5, -11), (0.9, 0.22, 7.0), mat("7a828c", "metal"), 0.08), box((14, -4.5, -7.4), (3.0, 0.5, 0.5), mat("8a6a3a", "metal"), 0.1), cyl((14, -4.5, -6.4), 0.26, 1.8, mat("553b28", "wood"), 0.03)]
    turn(o, (14, -4.5, -11), -28)


# ========================================================================= ТОПЬ
def mire_bg():
    """Топь: мёртвые деревья в воде, затонувший храм, фонари на кривых шестах."""
    sky(("e8d890", "b0a868", "6e8260", "42604e", "1e3632"), ("f8e8a8", "d8c888", 23))
    kit.MATS.clear()
    kit.FOG = ("7c9070", D + 10, D + 260, 0.95)
    rnd = random.Random(6)
    for i, x in enumerate((-150, -116, -84, 82, 108, 140, 168)):
        tree(x + rnd.uniform(-6, 6), 160 + rnd.uniform(-20, 50), rnd.uniform(90, 140), rnd.uniform(4, 7), 20 + i, moss=40, strands=3)
    tree(-70, 58, 84, 6.6, 61, side=1, moss=170)
    tree(-44, 104, 78, 4.4, 62, side=-1, moss=120)
    tree(74, 56, 86, 7.0, 63, side=-1, moss=170)
    tree(50, 100, 72, 4.2, 65, side=1, moss=120)
    st = mat("6e7468", "stone", moss="5d7a34", scale=0.4)
    for i, (x, h, a) in enumerate(((2, 25, -5), (11, 29, 3), (20, 28, 2), (29, 19, 9))):  # храм
        q = [cyl((x, 92, h / 2), 2.1, h, st, 0.3, n=14, r2=1.8), box((x, 92, h + 0.8), (5.4, 5.4, 1.6), st, 0.3), box((x, 92, 0.8), (5.6, 5.6, 2), st, 0.3)]
        turn(q, (x, 92, 0), a)
    q = [box((15, 92, 31.5), (20, 6, 3.2), st, 0.4)]
    turn(q, (15, 92, 31), 4)
    o = mesh([(5, 90, 33), (26, 90, 33), (15.5, 90, 41), (5, 95, 33), (26, 95, 33), (15.5, 95, 41)], [(0, 1, 2), (3, 5, 4), (0, 2, 5, 3), (1, 4, 5, 2)], st, smooth=False)
    turn([o], (15, 92, 31), 4)
    ball((16, 89.6, 35.6), 1.5, mat("ffd25a", "glow", glow=2.2), (1, 0.3, 1))
    m = mat("626a5c", "stone", moss="5d7a34", scale=0.5)  # утонувший истукан
    with part("idol", (-19, 78, 0)):
        fuse([ball((-19, 80, 6), 6.4, m, (0.95, 0.8, 1.2)), box((-19, 75.4, 9.4), (9.6, 2.4, 1.8), m, 0.5), ball((-19, 74.6, 6), 1.5, m, (0.8, 1, 1.8)), ball((-19, 79, -4), 6.6, m, (1, 0.8, 1.2)), box((-19, 74.4, 1.2), (5.6, 2, 1.1), m, 0.4)], m, 0.35, 4, 0.8, 2)
        for s in (-1, 1):
            ball((-19 + s * 2.6, 74.8, 7.5), 0.9, mat("0a0c08"), (1.2, 0.5, 0.6), seg=16)
    spot("eye", (-21.6, 74, 7.5), (-16.4, 74, 7.5))
    with part("boat", (0, 64, 0)):  # паромщик с фонарём
        x, y, V, n, k = 0, 64, [], 24, 10
        for i in range(n + 1):
            t = i / n * 2 - 1
            for j in range(k + 1):
                a = math.pi * j / k
                V.append((x + t * 7.4, y - math.cos(a) * 1.8 * max(0.02, 1 - t * t) ** 0.6, (1.5 + 1.9 * abs(t) ** 2.6) - math.sin(a) * (1.9 + 0.5 * abs(t) ** 3 - 0.9 * abs(t) ** 2)))
        q = mesh(V, [(i * (k + 1) + j, (i + 1) * (k + 1) + j, (i + 1) * (k + 1) + j + 1, i * (k + 1) + j + 1) for i in range(n) for j in range(k)], mat("4e3c2e", "wood", scale=0.6))
        d = q.modifiers.new("t", "SOLIDIFY")
        d.thickness = 0.3
        c = mat("3a3e34", "cloth")
        cloak((x - 1.6, y, 0), [(0.3, 8.6), (1.0, 8.0), (1.3, 6.4), (1.5, 3.8), (1.9, 0.9)], c, seed=5, bend=lambda h: 0.05 * h)
        ball((x - 1.1, y, 8.7), 1.05, c, (1.05, 1, 1.15))
        ball((x - 0.55, y - 0.35, 8.55), 0.72, mat("08090a"), (0.9, 1, 1.1), seg=16)
        for s in (-1, 1):
            ball((x + 0.02, y - 0.75 + s * 0.2, 8.65), 0.1, mat("c8ff7a", "glow", glow=6), seg=8)
        tube([(x - 0.9, y - 1.0, 6.9), (x + 0.6, y - 1.6, 6.3), (x + 1.4, y - 1.6, 6.9)], [0.5, 0.42, 0.24], c)
        tube([(x + 2.6, y - 1.7, 12), (x + 0.8, y - 1.7, 5), (x - 0.9, y - 1.7, -1.4)], 0.15, mat("6a5a3c", "wood"))
        tube([(x + 6.8, y, 3.2), (x + 7.2, y, 5.6), (x + 8.4, y, 5.9)], 0.13, mat("3a3436", "metal"))
        ball((x + 8.4, y, 4.9), 0.62, mat("ffb84a", "glow", glow=5), (0.9, 0.9, 1.2))
    spot("boatlamp", (8.4, 64, 4.9))
    w = mat("5a4a38", "bark")
    for x, y, h, a in ((-31, 50, 13, -7), (37, 52, 15, 6), (57, 40, 11, -5), (-57, 40, 12, 5)):  # фонари
        q = [tube([(x, y, -1), (x + 0.5, y, h * 0.6), (x, y, h)], [0.5, 0.42, 0.36], w), tube([(x, y, h - 0.6), (x + 2.2, y, h + 0.7), (x + 3.4, y, h - 0.4)], [0.3, 0.26, 0.2], w)]
        turn(q, (x, y, 0), a)
        hook = Matrix.Rotation(math.radians(a), 4, "Y") @ Vector((3.4, 0, h - 0.5)) + Vector((x, y, 0))
        spot("hook", hook)
        if x == -31:
            with part("lamp", hook):
                x3, _, z3 = hook
                tube([(x3, y, z3), (x3, y, z3 - 0.7)], 0.08, mat("3a3436", "metal"), res=2)
                ball((x3, y, z3 - 2.1), 1.0, mat("ffb84a", "glow", glow=5), (0.9, 0.9, 1.2))
                cyl((x3, y, z3 - 0.7), 1.2, 0.8, mat("3a3436", "metal"), 0.05, r2=0.2, n=6)
                cyl((x3, y, z3 - 3.4), 1.1, 0.4, mat("3a3436", "metal"), 0.05, n=6)
        point((x + 3.4, y - 3, h - 2.6), 5200, (1, 0.62, 0.25), 1)
    wt = mat("2c4438", "crystal")
    n, k = 80, 40
    vs = [(-300 + 600 * i / n, 5 + 380 * (j / k) ** 2, -0.2 + 0.16 * math.sin(i * 2.1 + j) * math.sin(j * 1.7)) for j in range(k + 1) for i in range(n + 1)]
    mesh(vs, [(j * (n + 1) + i, j * (n + 1) + i + 1, (j + 1) * (n + 1) + i + 1, (j + 1) * (n + 1) + i) for j in range(k) for i in range(n)], wt)
    for i in range(24):
        x, y = rnd.uniform(-74, 74), rnd.uniform(8, 60)
        crag((x, y, -0.2), rnd.uniform(2.5, 6), (1.8, 1.0, 0.22), mat("46542e", "dirt", scale=0.4), i, 0.25)
        grass(x - 5, x + 5, y - 2, y + 2, 260, 2.6, mat("6a7c3c", "leaf"), 200 + i, w=0.14, lean=0.5)
    for i in range(60):  # рогоз
        x, y, h = rnd.uniform(-70, 70), rnd.uniform(7, 30), rnd.uniform(3, 6.5)
        tube([(x, y, -0.3), (x + 0.2, y, h)], 0.1, mat("5a6e34", "bark"), res=2)
        cyl((x + 0.2, y, h), 0.3, 1.4, mat("4e3422", "cloth"), 0.1, n=9)
    lights_in_grass(50, ("c8ff7a", "ffe08a", "8affc0"), 3, z=(0.6, 5.0))


def mire_ground():
    h, rnd = soil("mire", "4c4030", ("6a6a58", "5c6252", "747058"), "3c4a28", "5e7432", "64803a")
    roots(h, rnd, 34, "54442e")
    for x, z, a in ((-8, -5.2, 14), (3, -5.6, -8), (8.6, -5.0, 32)):  # на дне ямы
        o = [box((x, -4.4, z), (0.5, 0.3, 3.6), mat("7a6a5c", "metal"), 0.08), box((x, -4.4, z + 1.7), (1.7, 0.4, 0.4), mat("8a6a3a", "metal"), 0.08)]
        turn(o, (x, -4.4, z), a * 3)
    bone = mat("b0a47c", "bone")
    for sx, sz, k in ((-37, -12.5, 1.0), (-42.5, -14.5, 0.7), (-32, -15, 0.6)):
        fuse([ball((sx, -4.2, sz), 3.2 * k, bone, (1.1, 0.7, 0.95)), ball((sx + 2.2 * k, -4.6, sz - 1.7 * k), 1.9 * k, bone, (1.2, 0.7, 0.8))], bone, 0.2, 4, 0.2, 0.7)
        for dx, r in ((0.5, 0.9), (2.9, 0.68)):
            ball((sx + dx * k, -4.2 - 2.1 * k, sz - 0.3 * k), r * k, mat("0a0810"), (1, 0.7, 1.05), seg=16)
    B = Bricks(5)  # ступени утонувшего храма
    for j in range(6):
        for i in range(9 - j):
            B.add(Vector((36 + j * 1.3 + i * 2.7 + (j % 2) * 0.6, -3.9, -17.6 + j * 1.9)), Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1)), (2.6, 1.6, 1.8), (0.6, 1.2))
    B.build(mat("6e7468", "stone", moss="4a6a2c", vc=True, scale=0.6), 0.2, 0.25, 0.8)
    ball((50, -5.2, -10.4), 1.0, mat("ffd25a", "glow", glow=2), (1, 0.4, 1), seg=16)
    point((50, -9, -10), 700, (1, 0.8, 0.3))
    for x, z, r, c in ((-24, -4.4, 0.8, "8ad84a"), (-22.6, -4.9, 0.5, "8ad84a"), (28, -5.0, 0.7, "e8b04a"), (-62, -5.0, 0.8, "8ad84a"), (62, -5.4, 0.7, "8ad84a")):
        shroom((x, -4.4, z), r, r * 1.5, c, stem="a8a890", dots="f0ffd0", tilt=8, seed=int(x) + 90, n=4, glow=True)


# =============================================================== СТАРАЯ МЕЛЬНИЦА
def mill_bg():
    """Мельница у обрыва: колесо, шестерни, рваные паруса, в окнах печной жар."""
    sky(("ffd898", "d89a68", "8a6468", "52465e", "261f38"), ("ffe8b8", "e0b888", 21))
    kit.MATS.clear()
    kit.FOG = ("8c6e6e", D + 14, D + 300, 0.92)
    rnd = random.Random(5)
    w, dw, iron = mat("6a5140", "wood", scale=0.5), mat("43332c", "wood", scale=0.5), mat("5e5856", "metal", scale=0.4)
    for i, x in enumerate((-150, -112, -80, 86, 118, 152)):
        tree(x, 170 + rnd.uniform(-20, 40), rnd.uniform(80, 130), rnd.uniform(4, 7), 20 + i, moss=10, strands=3)
    tree(-73, 58, 88, 7.4, 71, bark="4e4038", side=1, moss=30)
    tree(76, 56, 92, 7.6, 72, bark="4e4038", side=-1, moss=30)
    cx, cy = 27, 92  # башня мельницы
    B = Bricks(4)
    for j in range(16):
        r = 11.6 - j * 0.24
        for i in range(24):
            a = 6.283 * (i + 0.5 * (j % 2)) / 24
            if math.sin(a) > 0.4:
                continue
            d = Vector((math.cos(a), math.sin(a), 0))
            B.add(Vector((cx, cy, j * 1.8 + 0.9)) + d * r, Vector((-d.y, d.x, 0)), d, Vector((0, 0, 1)), (6.283 * r / 24 * 0.94, 1.8, 1.7), (0.55, 1.2))
    B.build(mat("7a6e70", "stone", moss="5a6a34", vc=True, scale=0.5), 0.2, 0.25, 0.8)
    T = Bricks(6)
    for j in range(9):
        r, z = 11.6 - j * 1.2, 28.5 + j * 1.75
        n = max(8, int(r * 3.4))
        for i in range(n):
            a = 6.283 * (i + 0.5 * (j % 2)) / n
            if math.sin(a) > 0.4 or T.rnd.random() < 0.05:
                continue
            d = Vector((math.cos(a), math.sin(a), 0))
            dn = (d * 0.6 - Vector((0, 0, 0.8))).normalized()
            sd = Vector((-d.y, d.x, 0))
            T.add(Vector((cx, cy, z)) + d * r, sd, dn.cross(sd), dn, (6.283 * r / n * 1.03, 0.3, 2.9), (0.55, 1.3), 0.84)
    T.build(mat("5a4650", "wood", moss="5a6a34", vc=True), 0.08, 0.1)
    fire = mat("ff8a2a", "glow", glow=2.6)
    for x, z, a, b in ((cx - 4, 9, 3.2, 5), (cx + 4.4, 18, 2.6, 4), (cx - 3.4, 23, 2.2, 3.2)):
        box((x, cy - 11.6, z), (a + 1.4, 1.2, b + 1.4), dw, 0.2)
        box((x, cy - 12.3, z), (a, 0.6, b), fire, 0)
        for q in ((a, 0.35), (0.35, b)):
            box((x, cy - 12.8, z), (q[0], 0.4, q[1]), dw, 0)
        spot("window", (x, cy - 12.5, z))
    point((cx - 4, cy - 22, 9), 24000, (1, 0.5, 0.18))
    hub = Vector((cx - 1, cy - 14, 29))  # крылья
    sails = part("sails", hub)
    sails.__enter__()
    for k in range(4):
        a = math.radians(24 + 90 * k)
        d, s = Vector((math.cos(a), 0, math.sin(a))), Vector((-math.sin(a), 0, math.cos(a)))
        o = box(tuple(hub + d * 12), (24, 0.7, 0.9), w, 0.1)
        o.rotation_euler = (0, -a, 0)
        for i in range(9):
            o = box(tuple(hub + d * (5 + i * 2.2) + s * 2.4), (0.35, 0.4, 5), w, 0.05)
            o.rotation_euler = (0, -a, 0)
        vs = [tuple(hub + d * (5 + 17.4 * i / 10) + s * (0.4 + 4.4 * j / 5 * (1 - 0.35 * rnd.random() * (j == 5))) + Vector((0, 0.3, 0))) for j in range(6) for i in range(11)]
        mesh(vs, [(j * 11 + i, j * 11 + i + 1, j * 11 + i + 12, j * 11 + i + 11) for j in range(5) for i in range(10) if rnd.random() > 0.12], mat("8a7660", "cloth"))
    ball(tuple(hub), 1.7, iron)
    sails.__exit__()

    def gear(x, y, z, r, n, a0=0):
        ring((x, y, z), r, r * 0.13, iron, rot=(90, 0, 0))
        cyl((x, y, z), r * 0.24, 2.4, iron, 0.2, rot=(90, 0, 0), n=20)
        for i in range(n):
            a = 6.283 * i / n + a0
            box((x + math.cos(a) * r * 1.14, y, z + math.sin(a) * r * 1.14), (r * 0.22, 1.8, r * 0.17), iron, 0.12, rot=(0, -math.degrees(a), 0))
        for i in range(5):
            box((x, y, z), (r * 1.95, 0.8, r * 0.13), w, 0.1, rot=(0, i * 36 + math.degrees(a0), 0))
    for i, q in enumerate(((-22, 84, 11, 8.6, 18), (-37.5, 86, 18.5, 6.6, 14, 0.2), (-9.5, 88, 5.5, 5.0, 11, 0.1))):
        with part("gear%d" % (i + 1), q[:3]):
            gear(*q)
    for x in (-37.5, -22):
        for s in (-1, 1):
            box((x + s * 3.2, 90, 9), (1.3, 1.3, 22), dw, 0.1, rot=(0, -s * 9, 0))
    for i in range(16):  # ограда
        x = -66 + i * 8.6 + rnd.uniform(-1, 1)
        if abs(x) > 22:
            box((x, 44, 2.5), (0.9, 0.7, 6), w, 0.1, rot=(0, rnd.uniform(-9, 9), 0))
            box((x + 4, 44, rnd.uniform(3, 4)), (9, 0.4, 0.7), w, 0.08, rot=(0, rnd.uniform(-7, 7), 0))
    for x, y in ((-50, 52), (-45, 48), (50, 50), (56, 46), (3, 60)):  # мешки и бочки
        if x % 2:
            lathe((x, y, 0), [(1.9, 0), (2.4, 1.6), (2.4, 3), (1.9, 4.6)], w)
            for z in (0.9, 3.6):
                ring((x, y, z), 2.25, 0.2, iron)
        else:
            fuse([ball((x, y, 1.8), 2.6, mat("8a7660", "cloth"), (1.1, 0.9, 0.8)), ball((x, y, 4), 0.9, mat("8a7660", "cloth"))], mat("8a7660", "cloth"), 0.25, 5, 0.4, 1.2)
    land("4e4a30")
    grass(-74, 74, 5, 34, 14000, 2.1, mat("8a7a3c", "leaf"), 5, w=0.13, lean=0.9)
    grass(-100, 100, 34, 100, 9000, 3.0, mat("7a6a3c", "leaf"), 6, w=0.25, lean=0.9)
    for i in range(12):
        bush(-68 + i * 12 + rnd.uniform(-2.5, 2.5), rnd.uniform(26, 40), rnd.uniform(2, 3.6), rnd.choice(("5a5a2c", "6a5a30", "4a4a2c")), 80 + i)
    lights_in_grass(40, ("ffb05a", "ffe08a"), 3, z=(1.0, 6.0))


def mill_ground():
    h, rnd = soil("mill", "54402f", ("77706e", "6c6060", "857a6a"), "4e4a30", "80703a", "8a7c3c")
    roots(h, rnd, 18)
    w, iron = mat("5e4632", "wood", scale=0.6), mat("5e5856", "metal", scale=0.5)
    # короб под катки: сами катки крутит игра, место 560-1360 единиц поля
    box((0, -4.6, -2.9), (42.5, 1.0, 1.1), w, 0.15)
    box((0, -3.5, -1.5), (41, 0.6, 2.6), mat("0e0a0c"), 0)
    for i in range(9):
        box((-20.6 + i * 5.15, -4.9, -3.4), (1.0, 1.0, 2.8), w, 0.12)
        for z in (-4.2, -2.7):
            ball((-20.6 + i * 5.15, -5.45, z), 0.2, iron, seg=8)
    for x, z, r, n in ((-12, -10.2, 4.6, 14), (-2.6, -13.6, 4.0, 12), (7.4, -9.8, 5.0, 15), (17.6, -13.2, 3.8, 12)):
        ring((x, -4.4, z), r, r * 0.13, iron, rot=(90, 0, 0))
        cyl((x, -4.6, z), r * 0.24, 1.6, iron, 0.2, rot=(90, 0, 0), n=20)
        for i in range(n):
            a = 6.283 * i / n
            box((x + math.cos(a) * r * 1.14, -4.4, z + math.sin(a) * r * 1.14), (r * 0.22, 1.2, r * 0.17), iron, 0.1, rot=(0, -math.degrees(a), 0))
        for i in range(3):
            box((x, -4.5, z), (r * 1.95, 0.6, r * 0.15), w, 0.08, rot=(0, i * 60 + x * 7, 0))
    for x in (-52, -47, 45, 51, 57):
        B = [cyl((x, -4.6, -14), 1.9, 4.2, w, 0.3, n=20, r2=1.9)]
        for z in (-15.3, -12.7):
            ring((x, -4.6, z), 1.95, 0.18, iron)
    skull_ = mat("c4b690", "bone")
    ball((-32, -4.8, -14), 2.2, skull_, (1.1, 0.8, 0.95))
    for dx in (0.3, 1.7):
        ball((-32 + dx, -6.4, -14.2), 0.55, mat("0a0810"), (1, 0.6, 1.1), seg=14)


# ======================================================================== КУРГАН
def barrow_bg():
    """Курганы под красной луной: дольмены, покосившиеся кресты, виселица, стая воронья."""
    sky(("ffd0a0", "e08a68", "945060", "543a58", "241a34"), ("ffb888", "d88868", 30))
    kit.MATS.clear()
    kit.FOG = ("84566a", D + 16, D + 320, 0.93)
    rnd = random.Random(3)
    for x, y, r, k in ((-104, 210, 64, 0.42), (30, 260, 80, 0.4), (124, 200, 60, 0.46), (-34, 190, 44, 0.4)):
        ball((x, y, -4), r, mat("4a4a3a", "dirt", scale=0.1), (1.3, 0.8, k), seg=40)
    tree(-72, 58, 90, 7.8, 81, bark="463a3a", side=1, moss=24)
    tree(75, 60, 86, 7.2, 82, bark="463a3a", side=-1, moss=24)
    tree(44, 128, 70, 3.6, 83, bark="463a3a", side=1, moss=8)
    st = mat("726a78", "stone", moss="5a6434", scale=0.4)
    for x, y, s, a in ((-24, 92, 1.25, 0), (36, 98, 1.0, 5), (-50, 110, 0.9, -4)):  # дольмены
        q = []
        for dx in (-6, 6):
            q += [fuse([box((x + dx * s, y, 8 * s), (4.4 * s, 4 * s, 16.5 * s), st, 0.6)], st, 0.4, 3, 1.1 * s, 2.4)]
        q += [fuse([box((x, y, 18 * s), (20 * s, 6 * s, 4.2 * s), st, 0.6)], st, 0.4, 3, 1.2 * s, 2.4)]
        turn(q, (x, y, 0), a)
    g = mat("ff5a3a", "glow", glow=2.4)
    for z in (5, 10):
        for s in (-1, 1):
            tube([(-24 + s * 7.5, 88.6, z), (-24 + s * 7.5, 88.4, z + 3)], 0.2, g, res=2)
            tube([(-24 + s * 7.5, 88.5, z + 2.8), (-22.8 + s * 7.5, 88.4, z + 1.9)], 0.2, g, res=2)
    for i in range(16):
        x, L = -24 + rnd.uniform(-4.4, 4.4), rnd.uniform(4, 11)
        tube([(x, 95 + rnd.uniform(-1, 1), -0.5), (x * 0.5 - 12 + rnd.uniform(-.6, .6), 95, L * 0.5), (x * 0.3 - 16.8 + rnd.uniform(-1, 1), 95, L)], [1.3, 0.9, 0.04], mat(rnd.choice(("e8401a", "ff6a1a", "ff9a3a")), "glow", glow=1.5), res=3)
    point((-24, 82, 6), 15000, (1, 0.35, 0.2))
    w = mat("54443c", "wood", scale=0.6)
    for i in range(22):  # могилы
        x, y, k = rnd.uniform(-66, 66), rnd.uniform(22, 74), rnd.uniform(0.8, 1.4)
        if i % 3 == 0:
            q = [box((x, y, 3.4 * k), (0.9 * k, 0.8 * k, 8.4 * k), w, 0.1), box((x, y, 5.4 * k), (4.6 * k, 0.7 * k, 0.9 * k), w, 0.1)]
        else:
            q = [fuse([box((x, y, 1.9 * k), (3.6 * k, 1.1 * k, 4.6 * k), st, 0), cyl((x, y, 4.1 * k), 1.8 * k, 1.1 * k, st, 0, rot=(90, 0, 0), n=24)], st, 0.22 * k, 2, 0.45 * k, 1.2)]
        turn(q, (x, y, 0), rnd.uniform(-16, 16))
    for (x, y, h) in ((14, 84, 24),):  # виселица с клеткой
        box((x, y, h / 2), (1.6, 1.6, h), w, 0.15, rot=(0, 2, 0))
        box((x + 5, y, h - 0.6), (13, 1.3, 1.3), w, 0.15)
        box((x + 3, y, h - 3.6), (0.9, 0.9, 7.4), w, 0.1, rot=(0, 46, 0))
        with part("cage", (x + 10, y, h - 0.9)):
            cyl((x + 10, y, h - 3), 0.12, 4.6, mat("4c4848", "metal"), 0, n=6)
            for i in range(8):
                a = i * math.pi / 4
                cyl((x + 10 + math.cos(a) * 1.7, y + math.sin(a) * 1.7, h - 8.4), 0.15, 6.2, mat("4c4848", "metal"), 0, n=6)
            for z in (-5.3, -8.4, -11.5):
                ring((x + 10, y, h + z), 1.7, 0.2, mat("4c4848", "metal"))
            ball((x + 10, y - 0.4, h - 9.8), 1.1, mat("c4b690", "bone"), seg=16)
    spot("gate", (-24, 90, 0))
    with part("ghost", (-2, 50, 10)):  # неупокоенный дух, летит вправо
        x, y, c = -2, 50, mat("b8d0e8", "slime")
        cloak((x, y, 0), [(0.4, 12.6), (1.3, 12.0), (1.6, 10.4), (1.9, 8), (2.4, 4.6), (2.9, 0.6)], c, folds=7, deep=0.2, rag=2.2, seed=8, bend=lambda h: -0.034 * (12.6 - h) ** 2)
        ball((x + 0.2, y, 12.1), 1.5, c, (1, 0.95, 1.1))
        for s, z in ((-1, 12.3), (1, 12.4)):
            ball((x + 0.9 + s * 0.42, y - 1.15, z), 0.36, mat("0a0814"), (1, 0.6, 1.3), seg=14)
        ball((x + 0.9, y - 1.2, 11.2), 0.4, mat("0a0814"), (0.8, 0.6, 1.5), seg=14)
        for s in (-1, 1):
            tube([(x + 0.8, y + s * 1.2, 10.2), (x + 2.8, y + s * 1.5, 9.8), (x + 4.6, y + s * 1.4, 10.6), (x + 5.8, y + s * 1.4, 10.0)], [0.75, 0.6, 0.35, 0.05], c)
    with part("hand", (6, 46, 0)):  # костяная рука из могилы
        x, y, b = 6, 46, mat("c4b690", "bone")
        for s in (-0.35, 0.35):
            tube([(x + s, y, -1.5), (x + s * 0.8, y, 1.6), (x + s * 0.7 + 0.2, y, 4.6)], [0.34, 0.26, 0.32], b)
        fuse([ball((x + 0.2, y, 5.3), 0.95, b, (1.1, 0.5, 0.9))], b, 0.14, 2)
        for i, (dx, L) in enumerate(((-1.5, 2.0), (-0.75, 3.1), (0.0, 3.4), (0.75, 3.1), (1.6, 2.2))):
            p = (x + 0.2 + dx * 0.55, y, 5.8 - abs(dx) * 0.2)
            m1 = (x + 0.2 + dx * 0.95, y - 0.5, 5.8 + L * 0.55)
            m2 = (x + 0.5 + dx * 1.1, y - 1.3, 5.8 + L * 0.72)
            tube([p, tuple((Vector(p) + Vector(m1)) / 2 + Vector((0, 0, 0.1))), m1], [0.24, 0.17, 0.25], b, res=3)
            tube([m1, tuple((Vector(m1) + Vector(m2)) / 2 + Vector((0.1, 0, 0.35))), m2], [0.22, 0.15, 0.04], b, res=3)
    land("4a4430", z=1.2)
    grass(-74, 74, 5, 36, 15000, 1.9, mat("7c6e40", "leaf"), 5, w=0.12, lean=1.0)
    grass(-100, 100, 36, 110, 9000, 2.6, mat("6e6040", "leaf"), 6, w=0.24, lean=1.0)
    lights_in_grass(44, ("ff7a4a", "ffb05a"), 3, z=(0.8, 5.0))


def barrow_ground():
    h, rnd = soil("barrow", "50392f", ("6e6470", "7a7078", "5c5464"), "4a4430", "74683a", "80723e")
    roots(h, rnd, 20)
    B, st = Bricks(4), mat("726a78", "stone", vc=True, scale=0.7)  # гробница внутри кургана
    for s in (-1, 1):
        for j in range(6):
            B.add(Vector((s * (6.4 + (j % 2) * 0.35), -4.0, -9.4 + j * 1.75)), Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1)), (2.6, 1.6, 1.65), (0.6, 1.2))
    for i in range(7):
        a = math.pi * (i + 0.5) / 7
        d = Vector((math.cos(a), 0, math.sin(a)))
        B.add(Vector((0, -4.0, 0.6)) + Vector((d.x * 6.3, 0, d.z * 3.0)), d.cross(Vector((0, 1, 0))), Vector((0, 1, 0)), d, (2.6, 1.7, 1.9), (0.6, 1.2), 1.2)
    B.add(Vector((0, -4.0, -10.7)), Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1)), (17, 1.8, 1.4))
    B.build(st, 0.2, 0.25, 0.8, 1)
    box((0, -3.0, -4.6), (11, 0.5, 11), mat("0e0a10"), 0)
    ball((0, -3.0, 0.4), 5.4, mat("0e0a10"), (1, 0.06, 0.5))
    bone, iron = mat("c4b690", "bone"), mat("7a6a5c", "metal")  # король на троне
    box((0, -3.9, -6.2), (5.2, 1.0, 7.4), mat("5a4a50", "stone", scale=0.6), 0.3)
    fuse([ball((0, -5.0, -1.9), 1.35, bone, (0.95, 0.9, 1.05)), ball((0, -5.4, -3.1), 0.8, bone, (1, 0.8, 0.8))], bone, 0.1, 4)
    for s in (-1, 1):
        ball((s * 0.52, -6.05, -1.9), 0.4, mat("0a0810"), seg=12)
        ball((s * 0.52, -6.35, -1.9), 0.16, mat("ff5a3a", "glow", glow=6), seg=10)
        tube([(s * 1.0, -4.9, -4.0), (s * 2.1, -5.2, -5.6), (s * 1.3, -5.8, -7.0)], [0.32, 0.28, 0.24], bone)
        tube([(s * 0.8, -5.2, -7.6), (s * 1.3, -5.8, -8.6), (s * 1.2, -5.6, -10.0)], [0.38, 0.32, 0.26], bone)
    for i in range(5):
        tube([(-1.5, -4.7, -4.2 - i * 0.65), (0, -5.5, -4.4 - i * 0.65), (1.5, -4.7, -4.2 - i * 0.65)], 0.18, bone, res=3)
    ring((0, -5.0, -1.0), 1.25, 0.2, mat("c08a3a", "metal"))
    for i in range(7):
        a = 6.283 * i / 7
        cyl((math.cos(a) * 1.25, -5.0 + math.sin(a) * 1.25, -0.5), 0.2, 1.0, mat("c08a3a", "metal"), 0, r2=0.02, n=6)
    box((0, -6.0, -8.0), (0.7, 0.25, 6.4), iron, 0.08)
    box((0, -6.0, -5.2), (2.8, 0.4, 0.5), mat("c08a3a", "metal"), 0.08)
    for s in (-1, 1):
        ball((s * 4.3, -4.8, -4.6), 0.5, mat("ff8a3a", "glow", glow=5), (0.8, 0.8, 1.4), seg=12)
        point((s * 4.3, -7, -4.2), 260, (1, 0.5, 0.2), 0.6)
    for x, a in ((-40, 0), (-52, 8), (42, -6), (55, 5)):  # гробы
        q = [box((x, -4.4, -12), (9.4, 1.2, 3.6), mat("54443c", "wood", scale=0.7), 0.2)]
        for dx in (-3.4, 0, 3.4):
            q.append(box((x + dx, -5.1, -12), (0.6, 0.25, 3.7), mat("5e5856", "metal"), 0.05))
        turn(q, (x, -4.4, -12), a)
    for x, z in ((-27, -13), (28, -10), (24.5, -15)):
        ball((x, -4.6, z), 1.5, bone, (1.1, 0.8, 0.95), seg=20)
        for dx in (0.1, 1.0):
            ball((x + dx, -5.8, z - 0.1), 0.38, mat("0a0810"), seg=12)


THEMES = {  # воздух, солнца фона, свет переднего плана, трава у ног
    "grotto": (grotto_bg, grotto_ground, ("466a88", 0.7), ((10, 34, 3.0, (0.7, 1, 0.92)), (-150, 40, 0.9, (0.6, 0.75, 1))), ("46608c", 0.8), ("46907c", 4600, 0.95, ("7affd8", "a8a0ff", "7fc8ff"))),
    "pass": (pass_bg, pass_ground, ("7c9cc4", 0.8), ((14, 30, 4.0, (0.92, 0.96, 1)), (-150, 40, 1.6, (0.75, 0.86, 1))), ("6a86b4", 0.85), ("b4c8dc", 1500, 0.7, None)),
    "mire": (mire_bg, mire_ground, ("6e8468", 0.8), ((12, 28, 4.4, (1, 0.9, 0.55)), (-150, 40, 1.2, (0.8, 0.95, 0.8))), ("5c6e64", 0.8), ("74903c", 5600, 1.25, ("c8ff7a", "ffe08a"))),
    "mill": (mill_bg, mill_ground, ("84667c", 0.8), ((12, 24, 4.6, (1, 0.72, 0.42)), (-150, 40, 1.3, (0.8, 0.8, 1))), ("6a5c80", 0.8), ("a08c40", 5600, 1.15, ("ffb05a", "ffe08a"))),
    "barrow": (barrow_bg, barrow_ground, ("7c5a7c", 0.8), ((12, 24, 4.6, (1, 0.6, 0.42)), (-150, 40, 1.4, (0.75, 0.75, 1))), ("6a547c", 0.8), ("8c7a42", 5600, 1.1, ("ff7a4a", "ffb05a"))),
}


def main():
    a = sys.argv[sys.argv.index("--") + 1:]
    opt = {q[2:].split("=")[0]: (q.split("=") + ["1"])[1] for q in a if q.startswith("--")}
    a = [q for q in a if not q.startswith("--")]
    k, views = float(opt.get("px", 1)), {}
    for full in a[1:] or list(THEMES):
        key, _, only = full.partition(":")
        bg, ground_, air, suns, near, turf = THEMES[key]
        for name in (only,) if only else ("bg", "ground", "front"):
            low, high, px = VIEW[name.partition(":")[0]]
            if key == "barrow" and name != "bg":
                high += 6.4
            if key == "mire" and name == "front":
                low -= 3.6
            clear()
            kit.MATS.clear()
            kit.FOG = None
            name, _, some = name.partition(":")
            sc = setup(int(W * px * k), int((high - low) * px * k), int(opt.get("samples", 30)), name not in ("bg", "life"))
            camera(sc, low, high, name in ("bg", "life"))
            if name in ("bg", "life"):
                world(*air)
                for q in suns:
                    sun(*q)
                scene_bg(sc, low, high, bg, "%s/%s_" % (a[0], key), {"bg": "", "life": ""} if name == "bg" else {"life": some})
                print("DONE", key, name)
                continue
            else:
                world(*near)
                sun(-150, 44, 2.6, (1, 0.92, 0.8))
                sun(18, 30, 3.0, suns[0][3])
                ground_() if name == "ground" else edge(key, *turf)
            shoot(sc, "%s/%s_%s.png" % (a[0], key, name))
            json.dump([low, high], open("%s/%s_%s.json" % (a[0], key, name), "w"))
            print("DONE", key, name)


if __name__ == "__main__":
    main()
