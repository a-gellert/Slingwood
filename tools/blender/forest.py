"""blender -b --factory-startup --python tools/blender/forest.py -- <папка> [имя[:команда] ...] [--whole] [--samples=48] [--k=1]
Тёмный сказочный лес: бойцы, башня, рогатка, метла. Каждая часть снимается отдельно: <папка>/<имя>_<часть>_<a|b>.png,
рядом <имя>_<a|b>.json: где у части сустав. a — синие, b — красные. --whole снимает целиком для просмотра."""
import json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit
from kit import *  # noqa

INK, WOOD, DARKWOOD, MOSS, IRON, GOLD, BONE = "0e0a14", "8a6844", "553b28", "5d7a34", "6a6668", "c08a3a", "d8caa6"
TEAM = {"a": {"cloth": "2a5f92", "deep": "1c405f", "tile": "41698c", "glow": "4fc4ff", "slime": "14608c"},
        "b": {"cloth": "8e2a24", "deep": "5e1c1e", "tile": "8c4634", "glow": "ff6a2e", "slime": "a02c18"}}
X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))


def new(fn):
    """Всё, что появилось за время вызова."""
    was = set(bpy.data.objects)
    fn()
    return [o for o in bpy.data.objects if o not in was]


def rune(p, s, m, n=0, y=None):
    """Знак из светящихся чёрточек, плоскость к зрителю."""
    x, y, z = p
    for a, b in (((0, -1), (0, 1)), ((0, 0.9), (0.6, 0.35)), ((0, 0.25), (0.6, -0.3)), ((0, -0.4), (-0.6, 0.1)))[:4 - n]:
        tube([(x + a[0] * s, y, z + a[1] * s), (x + (a[0] + b[0]) * s / 2, y, z + (a[1] + b[1]) * s / 2), (x + b[0] * s, y, z + b[1] * s)], s * 0.12, m, res=2)


def fungus(p, r, c="c89a5a", n=3, glow=None):
    """Трутовики лесенкой."""
    x, y, z = p
    for i in range(n):
        k = 1 - i * 0.22
        ball((x + (i % 2) * r * 0.3, y, z + i * r * 0.75), r * k, mat(glow, "glow", glow=0.9) if glow else mat(c, "cap"), (1, 0.9, 0.26), rot=(8, 0, 0), seg=18)


def bones(p, L, a, r=0.26, m=None):
    m = m or mat(BONE, "bone")
    d = Vector((math.cos(math.radians(a)), 0, math.sin(math.radians(a)))) * L / 2
    p = Vector(p)
    tube([tuple(p - d), tuple(p - d * 0.4), tuple(p + d * 0.4), tuple(p + d)], [r * 1.1, r * 0.75, r * 0.75, r * 1.1], m)
    for s in (-1, 1):
        for k in (-1, 1):
            ball(tuple(p + d * s + Vector((-d.z, 0, d.x)).normalized() * r * 0.75 * k), r * 0.95, m, seg=12)


def skull(p, s, a=0):
    x, y, z = p

    def f():
        b = mat(BONE, "bone")
        fuse([ball((x, y, z), s, b, (1.12, 1, 0.95)), ball((x + s * 0.72, y - s * 0.12, z - s * 0.52), s * 0.6, b, (1.15, 0.9, 0.75)), ball((x + s * 0.5, y - s * 0.5, z + s * 0.1), s * 0.45, b)], b, s * 0.07, 4)
        for dx, dy in ((0.42, -0.86), (1.02, -0.58)):
            ball((x + dx * s, y + dy * s, z - 0.05 * s), s * 0.25, mat(INK), (1, 0.8, 1.1), seg=14)
        for i in range(4):
            box((x + (0.55 + i * 0.2) * s, y - (0.72 - i * 0.12) * s, z - 0.98 * s), (0.15 * s, 0.14 * s, 0.24 * s), b, 0.03 * s)
    o = new(f)
    turn(o, p, a)
    return o


# ===================================================================== БОЙЦЫ
def robot(t):
    """Древний деревянный страж: клёпаный короб, в щелях огонь, на голове рога-ветки, рука-таран."""
    c, P = TEAM[t], {}
    dw, iron, bark, fire = mat(DARKWOOD, "wood"), mat(IRON, "metal"), mat("6a5038", "bark", moss=MOSS), mat(c["glow"], "glow", glow=2.0)

    def torso():
        ball((0, 0, 0.4), 2.7, mat(c["glow"], "glow", glow=1.1), (0.95, 0.85, 1.12))
        B = Bricks(3)
        for i in range(13):
            a = 2 * math.pi * i / 13
            for z0, z1, r0, r1, w in ((-3.1, 0.3, 2.35, 3.0, 1.22), (0.1, 3.5, 3.05, 3.3, 1.42)):
                p0, p1 = Vector((math.cos(a) * r0 * 1.06, math.sin(a) * r0 * 0.9, z0)), Vector((math.cos(a) * r1 * 1.06, math.sin(a) * r1 * 0.9, z1 + B.rnd.uniform(-0.35, 0.35)))
                d = (p1 - p0).normalized()
                t0 = Vector((-math.sin(a), math.cos(a), 0))
                B.add((p0 + p1) / 2, t0, d.cross(t0), d, (w * B.rnd.uniform(0.92, 1.06), 0.55, (p1 - p0).length), (0.7, 1.25), 1.06)
        B.build(mat(WOOD, "wood", moss=MOSS, vc=True), 0.12, 0.18, 0.7)
        for z, r in ((-2.0, 2.98), (1.9, 3.62)):
            q = ring((0, 0, z), r, 0.26, iron)
            q.scale = (1.06, 0.92, 1.5)
            for i in range(11):
                a = 2 * math.pi * i / 11
                ball((math.cos(a) * (r + 0.24) * 1.06, math.sin(a) * (r + 0.24) * 0.92, z), 0.24, iron, seg=10)
        # железная бляха с руной
        cyl((3.05, 0, 0.1), 1.55, 0.6, iron, 0.14, rot=(0, 90, 0), n=8)
        cyl((3.36, 0, 0.1), 1.2, 0.2, mat("1c1a22", "metal"), 0.05, rot=(0, 90, 0))
        for a, b in (((0, -0.85), (0, 0.85)), ((0, 0.7), (0.55, 0.2)), ((0, 0.1), (0.55, -0.4)), ((0, -0.35), (-0.5, 0.15))):
            tube([(3.52, a[0], 0.1 + a[1]), (3.54, (a[0] + b[0]) / 2, 0.1 + (a[1] + b[1]) / 2), (3.52, b[0], 0.1 + b[1])], 0.13, fire, res=2)
        # голова-личина низко между плеч
        hx, hz = 2.5, 4.3
        box((hx - 0.2, 0, hz), (1.9, 3.0, 2.0), mat(INK), 0.1)
        H = Bricks(8)
        H.add((hx, 0, hz + 1.25), X, Y, Z, (2.9, 3.3, 0.95), taper=0.8)
        H.add((hx + 0.95, 0, hz + 0.62), X, Y, Z, (1.5, 3.5, 0.6), (0.6, 0.8))
        H.add((hx + 0.75, 0, hz - 0.5), X, Y, Z, (1.7, 0.7, 1.9), taper=0.75)
        for y in (-1.3, 1.3):
            H.add((hx + 0.35, y, hz - 0.45), X, Y, Z, (2.1, 0.75, 1.9))
        H.add((hx + 0.1, 0, hz - 1.6), X, Y, Z, (2.7, 3.0, 0.9), (0.6, 0.9), 0.95)
        H.build(mat("7a5a3c", "wood", vc=True), 0.14, 0.12, 0.6)
        for y in (-0.78, 0.78):
            ball((hx + 0.95, y, hz + 0.1), 0.46, mat(c["glow"], "glow", glow=4), (0.6, 1, 0.5), seg=14, rot=(y * 16, 0, 0))
        for s in (-1, 1):
            q = [(hx - 0.3, s * 1.2, hz + 1.4), (hx - 1.0, s * 2.1, hz + 2.7), (hx - 0.7, s * 2.8, hz + 4.0), (hx - 1.7, s * 3.0, hz + 5.6)]
            tube(q, [0.5, 0.42, 0.3, 0.06], bark)
            tube([q[1], (hx + 0.1, s * 2.7, hz + 3.4), (hx + 0.7, s * 2.9, hz + 4.6)], [0.32, 0.24, 0.05], bark)
            tube([q[2], (hx - 1.9, s * 3.2, hz + 4.4), (hx - 2.7, s * 3.3, hz + 4.8)], [0.26, 0.18, 0.04], bark)
        leaves([(hx - 1.7, -2.9, hz + 5.2, 0.5), (hx - 2.5, 3.0, hz + 4.8, 0.5)], 26, 0.42, mat("8a8a3a", "leaf"), 4)
        # плечи-пни, мох, трутовики
        for s in (-1, 1):
            cyl((-0.3, s * 3.2, 3.0), 1.65, 2.3, bark, 0.3, rot=(s * -24, 0, 0), n=11)
            cyl((-0.3, s * 3.7, 4.0), 1.25, 0.3, mat("a8845a", "wood"), 0.05, rot=(s * -24, 0, 0), n=11)
        for i in range(5):
            a = math.radians(120 + 30 * i)
            tube([(math.cos(a) * 2.8, math.sin(a) * 2.4, 2.8), (math.cos(a) * 3.9, math.sin(a) * 3.2, 4.4), (math.cos(a) * 4.1 - 0.6, math.sin(a) * 3.2, 5.8 + (i % 2))], [0.42, 0.28, 0.05], bark)
        fungus((-2.7, -2.0, -0.6), 0.85)
        leaves([(-1.4, -3.4, 4.2, 0.8), (-2.8, -1.4, 3.6, 0.7)], 260, 0.34, mat("6f8f3a", "leaf"), 9)
        for y in (-2.6, -1.2, 0.4):
            tube([(2.0, y - 0.9, -2.7), (2.2, y - 0.9, -3.4), (2.1, y - 1.0, -4.0)], [0.12, 0.09, 0.03], mat(MOSS, "bark"))
    body = new(torso)
    turn(body, (0, 0, 0), -50, "Z")
    turn(body, (0, 0, -3), 5)
    P["body"] = (body, (0, -3.0))
    for n, y, x in (("legf", -1.6, 0.9), ("legb", 1.5, -1.0)):
        def leg():
            gnarl([(x - 0.2, y, -1.6), (x, y, -2.8), (x + 0.2, y, -4.0)], [1.15, 0.95, 1.15], bark, 4, 2, 2)
            B = Bricks(5)
            for i in range(3):
                B.add((x + 0.75, y - 0.72 + i * 0.72, -3.98), X, Y, Z, (3.0 + (i == 1) * 0.4, 0.68, 0.9))
            B.build(mat(WOOD, "wood", vc=True), 0.14, 0.12)
            ring((x + 0.05, y, -3.1), 1.12, 0.2, iron)
        P[n] = (new(leg), (x, -1.9, y))
    sh = (-1.7, -3.9, 2.4)

    def arm():
        ball(sh, 1.15, iron)
        gnarl([sh, (-1.6, -4.7, 0.2), (0.6, -5.0, -1.5), (3.2, -4.9, -1.5)], [0.95, 0.75, 0.72, 0.95], bark, 4, 6, 6)
        cyl((4.6, -4.9, -1.6), 1.85, 4.6, mat("7a5c3e", "bark"), 0.35, n=12)
        for s in (-1, 1):
            cyl((4.6, -4.9, -1.6 + s * 2.3), 1.5, 0.25, mat("b08c60", "wood"), 0.05, n=12)
        for z in (-3.0, -0.3):
            q = ring((4.6, -4.9, z), 1.86, 0.27, iron)
            q.scale = (1, 1, 1.5)
        for a, z in ((0, -1.6), (-40, -2.3), (-40, -0.9), (-85, -1.6), (30, -2.4)):
            q = math.radians(a)
            d = Vector((math.cos(q), math.sin(q), 0))
            e = cyl(tuple(Vector((4.6, -4.9, z)) + d * 2.35), 0.42, 1.3, iron, 0, r2=0.02, n=8)
            e.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
    P["arm"] = (new(arm), (sh[0], sh[2], sh[1]))
    return P


def witch(t):
    """Ведьма: горб, рваный плащ, лицо в тени шляпы, посох с пойманным огнём, на плече ворона."""
    c, P = TEAM[t], {}
    cl, dark, hat, skin = mat(c["cloth"], "cloth"), mat("3b3242", "cloth"), mat(c["deep"], "cloth"), mat("8f9a78", "skin")
    bend = lambda z: 0.055 * max(0, z + 2.7) ** 1.7 - 0.3

    def f():
        cloak((0, 0, 0), [(0.7, 3.4), (1.15, 2.4), (1.35, 0.8), (1.8, -0.8), (2.35, -2.5)], dark, 8, 0.13, 0.35, 3, bend=bend)
        cloak((0, 0, 0), [(0.75, 3.7), (1.5, 2.9), (1.95, 1.5), (2.3, -0.1), (2.8, -1.9)], cl, 7, 0.17, 0.9, 5, a0=38, a1=322, bend=bend)
        cloak((0, 0, 0), [(0.8, 3.9), (1.5, 3.3), (2.05, 2.2)], mat("544636", "cloth"), 11, 0.14, 0.5, 9, bend=bend)
        ball((-0.35, 0, 2.7), 1.5, mat("544636", "cloth"), (1, 1, 0.8))
        # пояс с костями и склянкой
        ring((bend(0.2) , 0, 0.2), 1.6, 0.16, mat("6a4a2c", "cloth"))
        ball((bend(0) + 1.75, -0.35, -0.5), 0.4, mat("9adf5a", "glow", glow=1.4), seg=16)
        cyl((bend(0) + 1.75, -0.35, -0.05), 0.16, 0.4, mat(WOOD, "wood"), 0.03)
        bones((bend(0) + 0.2, -2.0, -0.7), 1.1, 72, 0.13)
        hx, hz = 1.5, 3.9
        ball((hx, 0, hz), 1.3, skin, (1, 0.92, 1.08))
        fuse([ball((hx + 0.75, 0, hz - 0.75), 0.55, skin), ball((hx + 1.05, 0, hz - 0.98), 0.32, skin)], skin, 0.08, 4)
        tube([(hx + 0.85, 0, hz + 0.15), (hx + 1.6, 0, hz + 0.12), (hx + 2.15, 0, hz - 0.28), (hx + 2.25, 0, hz - 0.72)], [0.36, 0.33, 0.22, 0.05], skin)
        for y in (-0.48, 0.48):
            ball((hx + 1.1, y, hz + 0.26), 0.27, mat("ffc84a", "glow", glow=4), (0.7, 1, 0.8), seg=14)
        rnd = random.Random(5)
        for i in range(60):
            a = math.radians(rnd.uniform(74, 286))
            x, y, dn = math.cos(a) * 1.25, math.sin(a) * 1.2, rnd.uniform(1.4, 3.8)
            k = rnd.uniform(1.1, 1.5)
            tube([(hx + x * 0.6, y * 0.6, hz + 0.8), (hx + x * 1.05, y * 1.08, hz + 0.2), (hx + x * k - 0.1, y * k, hz - dn * 0.5), (hx + x * k * 1.05 - rnd.uniform(0, .8), y * k + rnd.uniform(-.3, .3), hz - dn)], [0.12, 0.15, 0.1, 0.02], mat(rnd.choice(("a8a08e", "8a8272", "c4bca6")), "cloth"), res=2)

        def h():
            cloak((0, 0, 0), [(1.0, 0.3), (1.8, 0.2), (2.55, 0.02)], hat, 5, 0.08, 0.16, 7)
            tube([(0, 0, 0.0), (0.0, 0, 0.9), (-0.3, 0, 1.8), (-0.2, 0, 2.6), (-1.0, 0, 3.5), (-2.2, 0, 3.6), (-2.9, 0, 3.0)], [1.28, 1.2, 0.95, 0.72, 0.5, 0.28, 0.04], hat, res=9)
            for z, r, x in ((1.35, 1.08, -0.12), (2.1, 0.86, -0.25), (2.75, 0.68, -0.3)):
                ring((x, 0, z), r, 0.11, hat, rot=(4, -10, 0))
            lathe((0, 0, 0.2), [(1.3, 0), (1.33, 0.1), (1.27, 0.5), (1.2, 0.56)], mat("6a4a2c", "cloth"))
            box((1.28, 0, 0.5), (0.2, 0.7, 0.66), mat(GOLD, "metal"), 0.08)
            for i, a in enumerate((-20, -5, 12)):  # перья за лентой
                q = ball((-0.5 - i * 0.24, -1.25, 1.5 + i * 0.1), 1.05, mat(("1c1a26", "2c2a3a", c["cloth"])[i], "cloth"), (0.17, 0.06, 1), rot=(0, -28 + a, 0), seg=14)
            bones((0.2, -1.36, 0.45), 0.9, 12, 0.09)
        o = new(h)
        turn(o, (0, 0, 0), -7)
        for q in o:
            q.matrix_world = Matrix.Translation((hx - 0.2, 0, hz + 0.86)) @ q.matrix_world

        def crow():
            k = mat("20202c", "cloth")
            fuse([ball((0, 0, 0), 0.75, k, (1.25, 0.8, 0.85), rot=(0, -28, 0)), ball((0.72, 0, 0.75), 0.46, k)], k, 0.08, 4, 0.06, 0.3)
            cyl((1.32, 0, 0.7), 0.17, 0.75, mat("4a4440", "plain"), 0, rot=(0, 98, 0), r2=0.01, n=10)
            ball((0.9, -0.36, 0.86), 0.1, mat(c["glow"], "glow", glow=5), seg=10)
            ball((-1.15, 0, -0.45), 0.8, k, (1, 0.35, 0.16), rot=(0, -30, 0))
            ball((-0.2, -0.55, 0.0), 0.72, mat("14141e", "cloth"), (1.2, 0.2, 0.6), rot=(0, -30, 0))
        o = new(crow)
        for q in o:
            q.matrix_world = Matrix.Translation((-1.15, -1.15, 3.95)) @ q.matrix_world
    body = new(f)
    turn(body, (0, 0, 0), -44, "Z")
    P["body"] = (body, (0, -2.7))
    sh = (0.95, -1.7, 1.9)

    def arm():
        o = cloak((0, 0, 0), [(0.45, 0), (0.7, -1.2), (1.05, -2.3)], cl, 5, 0.16, 0.5, 4)
        o.rotation_euler = (0, math.radians(-62), 0)
        o.location = sh
        bpy.context.view_layer.update()
        hx, hy, hz = 3.35, -1.9, 0.75
        fuse([tube([(sh[0] + 1.2, -1.75, 1.3), (hx - 0.3, hy, hz + 0.1)], [0.3, 0.24], skin), ball((hx, hy, hz), 0.42, skin)], skin, 0.07, 3)
        for i in range(4):
            tube([(hx - 0.1, hy - 0.3, hz + 0.34 - i * 0.22), (hx + 0.35, hy - 0.42, hz + 0.32 - i * 0.22), (hx + 0.4, hy - 0.1, hz + 0.26 - i * 0.22)], [0.13, 0.12, 0.05], skin)
        b = mat("5c452f", "bark")
        gnarl([(3.2, -1.9, -2.7), (3.4, -1.9, -0.6), (3.15, -1.9, 1.8), (3.45, -1.9, 3.8)], [0.2, 0.24, 0.25, 0.36], b, 3, 9, 3, 3)
        for a in ((-0.75, 0.5), (0.8, 0.35), (0.15, -0.8), (0.0, 0.85)):
            tube([(3.45, -1.9, 3.7), (3.45 + a[0], -1.9 + a[1] * 0.8, 4.3), (3.45 + a[0] * 1.15, -1.9 + a[1], 5.2), (3.45 + a[0] * 0.35, -1.9 + a[1] * 0.3, 6.1)], [0.22, 0.17, 0.12, 0.03], b)
        ball((3.45, -1.9, 4.75), 0.56, mat(c["glow"], "glow", glow=3.2), (0.9, 0.9, 1.15))
        tube([(3.2, -2.1, 3.3), (2.8, -2.2, 2.8), (2.75, -2.2, 2.2)], 0.05, mat("6a4a2c"))
        bones((2.75, -2.2, 1.9), 0.8, 80, 0.1)
        ball((2.55, -2.25, 2.35), 0.62, mat("1c1a26", "cloth"), (0.16, 0.06, 1), rot=(0, 14, 0), seg=12)
    P["arm"] = (new(arm), (sh[0], sh[2], sh[1]))
    P["_tip"] = (3.45, 4.75, -1.9)
    return P


def slime(t):
    """Болотная слизь: внутри кости и коряги, глаза горят, пасть рваная. Позы: спокойна, моргнула, кусает."""
    c, P = TEAM[t], {}
    jelly = mat(c["slime"], "slime")

    def make(pose):
        rnd = random.Random(11)
        q = [ball((-0.3, 0, -1.4), 4.3, jelly, (1.12, 1, 0.74)), ball((-1.5, 0, 0.5), 2.6, jelly, (1.05, 1, 1)), ball((1.9, -0.3, 0.2), 2.45, jelly), ball((-2.7, 0, 2.5), 1.05, jelly), ball((-3.1, 0, 3.6), 0.5, jelly), ball((1.2, 0.4, 2.5), 0.8, jelly)]
        for i in range(15):
            a = 2 * math.pi * i / 15 + rnd.uniform(-.2, .2)
            r, k = rnd.uniform(0.5, 1.35), rnd.uniform(0.95, 1.3)
            q.append(ball((math.cos(a) * 4.0 * k, math.sin(a) * 3.3, -4.35 + r * 0.4), r, jelly, (1.35, 1, 0.6)))
        for x, z, h in ((-3.3, 1.4, 2.6), (-0.4, 3.2, 1.2), (3.4, 0.8, 2.0)):  # потёки
            q.append(tube([(x * 0.8, -1.6, z), (x, -2.9, z - h * 0.4), (x * 1.05, -3.2, z - h)], [0.6, 0.42, 0.55], jelly))
        body = fuse(q, jelly, 0.15, 9, 0.3, 1.3)
        # торчит из слизи: череп, кости, коряга, камни
        skull((-2.7, -3.7, -0.7), 1.05, 16)
        bones((0.2, -3.7, -3.0), 2.2, 22, 0.2)
        bones((-1.0, -1.4, 4.0), 2.6, 64, 0.2)
        b = mat("5c452f", "bark", moss=MOSS)
        tube([(1.2, -0.4, 1.8), (1.7, -0.5, 3.4), (1.3, -0.4, 4.7), (2.1, -0.4, 5.8)], [0.36, 0.3, 0.2, 0.04], b)
        tube([(1.5, -0.5, 3.5), (2.5, -0.6, 4.1), (3.0, -0.6, 5.0)], [0.2, 0.15, 0.03], b)
        leaves([(2.0, -0.4, 5.4, 0.45), (2.9, -0.6, 4.8, 0.35)], 24, 0.4, mat("7d8a3a", "leaf"), 6)
        for x, y, z, r in ((-4.0, -2.0, -2.8, 0.5), (3.0, -3.2, -3.4, 0.55), (-0.9, -4.0, -3.6, 0.36)):
            ball((x, y, z), r, mat("7a7684", "stone", moss=MOSS), (1.2, 1, 0.8), seg=14)
        for i in range(9):
            a = rnd.uniform(-2.7, -0.5)
            ball((math.cos(a) * 3.6, math.sin(a) * 3.3, rnd.uniform(-3, 1.4)), rnd.uniform(0.12, 0.26), mat(c["glow"], "glow", glow=1.6), seg=10)
        # глаза разного размера под тяжёлыми веками
        for x, y, z, r in ((0.7, -2.7, 0.95, 0.62), (2.75, -2.4, 1.0, 0.52), (1.75, -2.3, 2.1, 0.3)):
            if pose == "blink":
                tube([(x - r, y - 0.35, z), (x, y - 0.62, z - r * 0.3), (x + r, y - 0.35, z)], 0.13, mat(INK), res=2)
            else:
                ball((x, y, z), r, mat("ffc23a", "glow", glow=1.5), (1, 0.75, 0.72))
                ball((x + r * 0.22, y - r * 0.62, z), r * 0.5, mat(INK), (0.34, 0.4, 1.3))
            fuse([tube([(x - r * 1.25, y - 0.1, z + r * 0.35), (x, y - r * 0.6, z + r * 0.72), (x + r * 1.25, y - 0.1, z + r * (0.0 if x < 1.5 else 0.6))], [r * 0.35, r * 0.5, r * 0.35], jelly)], jelly, 0.08, 3)
        open_ = pose == "bite"
        mz, mh = (-1.3, 1.3) if open_ else (-0.95, 0.62)
        ball((1.75, -3.0, mz), 1.75, mat("160612"), (1.05, 0.45, mh / 1.75), rot=(0, 6, 14))
        if open_:
            ball((1.8, -3.4, mz - 0.55), 0.95, mat("7a2438", "skin"), (1.1, 0.5, 0.5), rot=(0, 0, 14))
        for i in range(7):
            x = 0.35 + i * 0.47
            y = -3.72 + abs(x - 1.5) * 0.18 + max(0, x - 1.8) * 0.22
            for s in (1, -1):
                if (i + (s > 0)) % 2 == 0 or open_:
                    e = mh * math.sqrt(max(0.05, 1 - ((x - 1.75) / 1.9) ** 2))
                    cyl((x, y, mz + s * (e - 0.14)), 0.2 if s > 0 else 0.01, rnd.uniform(0.45, 0.8), mat(BONE, "bone"), 0, r2=0.01 if s > 0 else 0.2, n=8, rot=(180 if s > 0 else 180, rnd.uniform(-12, 12), 0))
    for pose in ("body", "blink", "bite"):
        P[pose] = (new(lambda: make(pose)), (0, -4.4))
    return P


# ====================================================================== БАШНЯ
def lantern(p, s=1.0):
    x, y, z = p
    k = mat("3a3436", "metal")
    ball((x, y, z), 0.5 * s, mat("ffb03a", "glow", glow=5), (0.85, 0.85, 1.2))
    for q in (-1, 1):
        cyl((x, y, z + q * 0.82 * s), 0.62 * s, 0.22 * s, k, 0.05, n=6)
    cyl((x, y, z + 1.2 * s), 0.62 * s, 0.6 * s, k, 0.03, r2=0.05, n=6)
    for a in range(6):
        q = a * math.pi / 3
        cyl((x + math.cos(q) * 0.52 * s, y + math.sin(q) * 0.52 * s, z), 0.06 * s, 1.6 * s, k, 0, n=6)


def arch(x, z, w, h, y=-7.0, door=False):
    """Проём с каменной аркой: окно с переплётом или дверь."""
    B = Bricks(int(x * 10 + z))
    for s in (-1, 1):
        for i in range(max(2, int(h / 0.95))):
            B.add((x + s * (w / 2 + 0.42), y, z + 0.5 + i * 0.95), X, Y, Z, (0.95 + (i % 2) * 0.35, 1.4, 0.88))
    n = 7
    for i in range(n):
        a = math.pi * (i + 0.5) / n
        d = Vector((math.cos(a), 0, math.sin(a)))
        B.add(Vector((x, y, z + h)) + d * (w / 2 + 0.42), d.cross(Y), Y, d, (math.pi * (w / 2 + 0.1) / n, 1.5, 0.95), taper=1.25)
    B.build(mat("8c8890", "stone", vc=True), 0.12, 0.14, 0.5)
    pts = [(x - w / 2, y - 0.1, z), (x + w / 2, y - 0.1, z)] + [(x + math.cos(math.pi * i / 14) * w / 2, y - 0.1, z + h + math.sin(math.pi * i / 14) * w / 2) for i in range(15)]
    if door:
        mesh(pts, [tuple(range(len(pts)))], mat(INK), smooth=False)
        D = Bricks(4)
        for i in range(5):
            px = x - w / 2 + (i + 0.5) * w / 5
            top = h + math.sqrt(max(0, (w / 2) ** 2 - (px - x) ** 2))
            D.add((px, y - 0.35, z + top / 2), X, Y, Z, (w / 5 * 0.94, 0.4, top))
        D.build(mat("6a4a30", "wood", vc=True), 0.07, 0.06)
        iron = mat("4c4848", "metal")
        for q in (0.22, 0.72):
            box((x, y - 0.65, z + h * q + 0.4), (w * 0.94, 0.18, 0.42), iron, 0.05)
            for i in range(5):
                ball((x - w / 2 + (i + 0.5) * w / 5, y - 0.78, z + h * q + 0.4), 0.13, iron, seg=8)
        ring((x + w * 0.24, y - 0.85, z + h * 0.52), 0.36, 0.09, iron, rot=(90, 0, 0))
    else:
        mesh(pts, [tuple(range(len(pts)))], mat("ff9c30", "glow", glow=1.7), smooth=False)
        iron = mat("241c20", "metal")
        for i in (-1, 0, 1):
            cyl((x + i * w * 0.27, y - 0.3, z + h / 2 + w * 0.2), 0.09, h + w * (0.45 if i else 0.52), iron, 0, n=6)
        for q in (0.3, 0.75):
            cyl((x, y - 0.3, z + h * q), 0.09, w, iron, 0, rot=(0, 90, 0), n=6)
        box((x, y - 0.6, z - 0.2), (w + 1.8, 1.5, 0.5), mat("8c8890", "stone", moss=MOSS), 0.12)


def floor(t, k):
    """Этаж башни: k = 1 дверь, 2 окно и знамя, 3 бойницы, труба, трутовики. Низ на Z = 0, высота 11,2."""
    c, rnd = TEAM[t], random.Random(k * 5)
    cyl((0, 0, 4.4), 6.4, 9.6, mat("3a363e", "stone"), 0)
    B = Bricks(k * 3)
    rows, holes = 6, {1: [(-0.4, 3.9, 0, 5)], 2: [(-2.7, 2.7, 1.9, 5.4)], 3: [(-0.2, 1.9, 2.4, 5.4)]}[k]
    for j in range(rows):
        z = 0.1 + j * 1.38
        r, n = 6.9 + 0.12 * math.sin(j * 1.3 + k) - 0.05 * j, 22
        for i in range(n):
            a = 2 * math.pi * (i + 0.5 * (j % 2)) / n
            if math.sin(a) > 0.35 or math.sin(a) < 0 and any(abs(math.cos(a) * r - hx) < hw / 2 + 0.5 and z0 - 1.2 < z < z1 for hx, hw, z0, z1 in holes):
                continue
            d = Vector((math.cos(a), math.sin(a), 0))
            B.add(d * (r + B.rnd.uniform(-0.12, 0.16)) + Z * (z + 0.62), Vector((-d.y, d.x, 0)), d, Z, (2 * math.pi * r / n * B.rnd.uniform(0.86, 0.97), 1.4, 1.26), (0.62, 1.2))
    B.build(mat("8a8692", "stone", moss=MOSS, vc=True), 0.16, 0.22, 0.6, 1)
    # балки под крышей
    W2 = Bricks(k + 30)
    for i in range(12):
        a = math.pi + math.pi * (i + 0.5) / 12
        d = Vector((math.cos(a), math.sin(a), 0))
        e = (d * 2.6 - Z * -0.2).normalized()
        W2.add(d * 8.0 + Z * 7.35, d.cross(Z), e.cross(d.cross(Z)), e, (0.55, 0.55, 3.4))
    W2.build(mat("5a4230", "wood", vc=True), 0.08, 0.08)
    ring((0, 0, 7.9), 7.15, 0.45, mat("5a4230", "wood"))
    # черепица рядами, кое-где выбита
    T = Bricks(k + 60)
    R = 6
    for j in range(R):
        f0 = j / R
        r, z, n = 9.95 - f0 * 3.3, 7.35 + f0 ** 1.25 * 4.6, 46
        for i in range(n):
            a = 2 * math.pi * (i + 0.5 * (j % 2) + T.rnd.uniform(-.12, .12)) / n
            if math.sin(a) > 0.4 or T.rnd.random() < 0.035:
                continue
            d = Vector((math.cos(a), math.sin(a), 0))
            down = (d * 0.62 - Z * (0.62 + 0.3 * f0)).normalized()
            down = (down + Vector((T.rnd.uniform(-.07, .07), T.rnd.uniform(-.07, .07), T.rnd.uniform(-.05, .05)))).normalized()
            side = Vector((-d.y, d.x, 0))
            T.add(d * r + Z * z, side, down.cross(side), down, (2 * math.pi * r / n * 1.02, 0.22, 1.75), (0.6, 1.3), 0.82)
    T.build(mat(c["tile"], "stone", moss="56702e", vc=True, scale=1.4), 0.06, 0.05)
    lathe((0, 0, 0), [(6.3, 7.6), (9.2, 7.3), (9.3, 7.5), (6.4, 11.6), (5.0, 11.7)], mat("2c2430", "wood"))
    ivy = mat("5c7a34", "leaf")
    if k == 1:
        arch(-0.4, 0.2, 3.9, 3.4, -7.2, True)
        for i in range(3):
            box((-0.4, -8.2 - i * 0.6, 0.25 - i * 0.32), (5.6 + i * 0.9, 1.4, 0.5), mat("8c8890", "stone", moss=MOSS), 0.14)
        tube([(3.9, -6.4, 5.9), (4.2, -8.0, 6.1), (4.3, -8.6, 5.7)], [0.2, 0.15, 0.1], mat("3a3436", "metal"))
        lantern((4.3, -8.6, 4.0), 1.05)
        fungus((-6.2, -4.8, 2.0), 1.1, n=3)
    elif k == 2:
        arch(-2.7, 1.9, 2.7, 2.5, -6.95)
        # знамя
        n, m, vs = 12, 12, []
        for j in range(m + 1):
            for i in range(n + 1):
                u, v = i / n, j / m
                dn = 6.6 * v * (1 if v < 1 else 1) - (abs(u - 0.5) * 2.2 if j == m else 0) + (rnd.uniform(-.25, .25) if j == m else 0)
                vs.append((1.55 + 3.5 * u, -7.75 - 0.22 * math.sin(u * 9 + v * 3) - 0.3 * v, 7.0 - dn))
        o = mesh(vs, [(j * (n + 1) + i, j * (n + 1) + i + 1, (j + 1) * (n + 1) + i + 1, (j + 1) * (n + 1) + i) for j in range(m) for i in range(n)], mat(c["cloth"], "cloth"))
        cyl((3.3, -7.9, 7.05), 0.18, 4.4, mat("5a4230", "wood"), 0.04, rot=(0, 90, 0))
        g = mat("d8b46a", "cloth")
        o = ring((3.3, -8.35, 4.4), 0.95, 0.17, g, rot=(90, 0, 0))
        rune((3.3, -8.4, 4.4), 0.75, g)
        leaves([(-6.0, -4.9, 1.0, 0.9), (-6.1, -4.6, 3.0, 0.8), (-5.8, -4.9, 5.0, 0.9)], 420, 0.42, ivy, 5)
    else:
        arch(-0.2, 2.4, 1.9, 2.4, -7.05)
        fungus((5.7, -4.4, 0.6), 1.15, n=4, glow="3fd8b0")
        tube([(-6.8, -0.5, 7.8), (-7.4, -0.5, 10.2), (-7.1, -0.5, 12.8)], [1.0, 0.95, 1.05], mat("7c7884", "stone", moss=MOSS))
        ring((-7.1, -0.5, 12.8), 0.95, 0.34, mat("6c6874", "stone"))
        leaves([(3.0, -6.6, 6.9, 0.8), (4.6, -6.0, 6.2, 0.9), (5.4, -5.2, 5.0, 0.8)], 420, 0.42, ivy, 6)
    for i in range(16):  # плети мха с карниза
        a = math.pi + math.pi * rnd.random()
        L, r = rnd.uniform(0.8, 2.4), 9.3
        tube([(math.cos(a) * r, math.sin(a) * r, 7.0), (math.cos(a) * r, math.sin(a) * r, 7.0 - L * 0.5), (math.cos(a) * r + 0.1, math.sin(a) * r, 7.0 - L)], [0.14, 0.11, 0.02], mat("66763a", "bark"), res=2)


def base(t):
    rnd = random.Random(3)
    for i in range(30):
        x, y = rnd.uniform(-9.4, 9.4), rnd.uniform(-7.5, 2)
        r = rnd.uniform(1.2, 2.4)
        q = fuse([ball((x, y, r * 0.4 + rnd.uniform(0, 1.2)), r, mat("74707c", "stone"), (1.25, 1, 0.8), rot=(rnd.uniform(0, 40), rnd.uniform(-30, 30), 0), seg=16)], mat("7c7884", "stone", moss=MOSS), 0.22, 0, 0.9, 1.6)
    cyl((0, 0, 2.2), 7.6, 3.6, mat("6c6874", "stone"), 0.5)
    b = mat("5a4430", "bark", moss=MOSS)
    for x, s in ((-7.0, -1), (6.8, 1), (-3.4, -1), (4.0, 1), (-8.4, -1)):
        tube([(x * 0.75, -5, 3.6), (x, -7.4, 2.2), (x + s * 1.8, -8.2, 0.7), (x + s * 3.6, -8.0, 0.2), (x + s * 5.0, -8, -0.4)], [1.0, 0.8, 0.6, 0.36, 0.06], b)
    skull((7.0, -8.6, 0.9), 0.85, 12)
    for x, z, r in ((-9.4, 0, 0.75), (-8.3, 0.2, 0.5), (9.9, 0, 0.6)):
        shroom((x, -8.4, z), r, r * 2.0, "3fd8b0", stem="b8c4a8", dots="b8fff0", tilt=8, seed=4, n=4, glow=True)


def sling(t):
    """Рогатка на макушке: развилка в 6,2 над верхним этажом."""
    c, b = TEAM[t], mat("6a5038", "bark", moss=MOSS)
    gnarl([(0, 0, -1.4), (0.2, 0, 0.6), (0, 0, 2.6)], [1.3, 0.95, 0.9], b, 4, 3, 2)
    for s in (-1, 1):
        gnarl([(0, 0, 2.2), (s * 1.1, -s * 0.8, 3.4), (s * 1.75, -s * 1.4, 4.9), (s * 1.35, -s * 1.6, 6.8)], [0.75, 0.62, 0.5, 0.34], b, 3, 5, 4 + s)
        tube([(s * 1.6, -s * 1.3, 4.4), (s * 2.5, -s * 1.3, 5.0), (s * 2.9, -s * 1.3, 5.9)], [0.3, 0.2, 0.04], b)
        for k in range(4):
            ring((s * 1.55, -s * 1.5, 5.5 + k * 0.26), 0.52, 0.14, mat("a08a5c", "cloth"), rot=(rnd_(k), 0, 0))
    for k in range(5):
        ring((0.1, 0, 0.6 + k * 0.3), 1.02, 0.17, mat("a08a5c", "cloth"), rot=(0, 5 * (-1) ** k, 0))
    cloak((0.3, -1.0, 2.0), [(0.3, 0), (0.5, -1.4), (0.75, -3.0)], mat(c["cloth"], "cloth"), 3, 0.2, 0.8, 6)


def rnd_(k):
    return (k * 37 % 11) - 5


def broom(t):
    """Огромная метла: раз в полминуты сама метёт поляну. Низ на Z = 0."""
    gnarl([(0.3, 0, 12), (-0.4, 0, 22), (1.2, 0, 31), (0.1, 0, 40), (1.0, 0, 50)], [1.35, 1.15, 1.1, 1.0, 0.7], mat("6a5038", "bark"), 4, 12, 3)
    rnd = random.Random(1)
    cols = [mat(q, "bark") for q in ("8a6a3c", "6e5230", "a08048", "5a4228")]
    for i in range(360):
        a, k = rnd.uniform(0, 6.283), math.sqrt(rnd.random())
        x, y = math.cos(a) * k, math.sin(a) * k
        tube([(x * 1.5, y * 1.3, 15.5), (x * 3.0, y * 2.2, 11), (x * 5.6 + rnd.uniform(-.6, .6), y * 3.4, 5), (x * 7.0 + rnd.uniform(-1.4, 1.4), y * 4, rnd.uniform(0, 2.4))], [0.2, 0.24, 0.17, 0.03], rnd.choice(cols), res=1)
    for z, r in ((14.6, 1.95), (13.9, 2.2), (13.2, 2.45), (12.5, 2.7)):
        ring((0, 0, z), r, 0.4, mat("a08a5c", "cloth"), rot=(rnd_(int(z * 7)), 0, 0))
    skull((0.6, -2.4, 16.2), 1.5, 8)
    for s in (-1, 1):
        rune((0.2 + s * 0.05, -1.3, 24 + s * 4.5), 1.0, mat("9adf5a", "glow", glow=3))


# ===================================================================== ИНТЕРФЕЙС
def card(t):
    """Рама карты: старые доски, кованые углы, тёмное нутро. 15,8 x 18,6."""
    w, h = 15.8, 18.6
    box((0, 1.2, 0), (w - 1, 1, h - 1), mat("2b2733", "stone", scale=0.5), 0.2)
    B = Bricks(5)
    for s in (-1, 1):
        B.add((s * (w / 2 - 0.75), 0, 0), X, Y, Z, (1.5, 1.6, h - 0.2))
        B.add((0, -0.15, s * (h / 2 - 0.75)), Z, Y, X, (1.5, 1.6, w - 0.4))
    B.build(mat("6a4e36", "wood", vc=True), 0.18, 0.2, 0.7, 2)
    iron = mat("6a6668", "metal")
    for a in (-1, 1):
        for b in (-1, 1):
            box((a * (w / 2 - 1.3), -1.05, b * (h / 2 - 0.75)), (2.8, 0.35, 1.75), iron, 0.12)
            box((a * (w / 2 - 0.75), -0.95, b * (h / 2 - 2.2)), (1.75, 0.35, 1.5), iron, 0.12)
            for q in ((0.75, 0.75), (2.1, 0.75), (0.75, 2.1)):
                ball((a * (w / 2 - q[0]), -1.3, b * (h / 2 - q[1])), 0.27, iron, seg=12)


def gem(t):
    """Самоцвет в железе: цена карты и запас маны. a — горит, b — пустой."""
    ring((0, 0, 0), 2.0, 0.42, mat("6a6668", "metal"), rot=(90, 0, 0))
    q = ball((0, -0.2, 0), 1.9, mat("8a4ff0" if t == "a" else "2c2838", "crystal" if t == "a" else "stone"), (1, 0.55, 1), seg=10)
    for p in q.data.polygons:
        p.use_smooth = False


def plaque(t):
    """Доска под счёт и время. 44 x 9,6."""
    B = Bricks(2)
    for i in range(3):
        B.add((B.rnd.uniform(-.4, .4), 0, -3.1 + i * 3.1), Z, Y, X, (3.0, 1.3, 43 - (i % 2) * 1.6))
    B.build(mat("5e4632", "wood", vc=True), 0.2, 0.22, 0.8, 2)
    iron = mat("6a6668", "metal")
    for x in (-18.4, 18.4):
        box((x, -0.85, 0), (1.7, 0.4, 9.6), iron, 0.14)
        for z in (-3.1, 0, 3.1):
            ball((x, -1.15, z), 0.36, iron, seg=12)
    skull((-0.2, -1.2, 5.0), 1.5, 0)


# ====================================================================== СЪЁМКА
# имя: (кто строит, ширина кадра в единицах модели, точек на единицу, центр кадра по высоте, команды)
SHOTS = {"robot": (robot, 21, 22, 2.4, "ab"), "witch": (witch, 17, 24, 2.8, "ab"), "slime": (slime, 15, 24, 0.4, "ab"),
         "floor1": (lambda t: floor(t, 1), 26, 20, 6, "ab"), "floor2": (lambda t: floor(t, 2), 26, 20, 6, "ab"), "floor3": (lambda t: floor(t, 3), 26, 20, 6, "ab"),
         "base": (base, 30, 18, 2, "a"), "sling": (sling, 13, 22, 3, "ab"), "broom": (broom, 54, 9, 25, "a"),
         "card": (card, 20, 18, 0, "a"), "gem": (gem, 6, 22, 0, "ab"), "plaque": (plaque, 48, 12, 1, "a")}
FLAT = ("card", "gem", "plaque")


def main():
    a = sys.argv[sys.argv.index("--") + 1:]
    opt = {q[2:].split("=")[0]: (q.split("=") + ["1"])[1] for q in a if q.startswith("--")}
    a = [q for q in a if not q.startswith("--")]
    out, names, k = a[0], a[1:] or list(SHOTS), float(opt.get("k", 1))
    for full in names:
        name, _, only = full.partition(":")
        fn, span, px, cz, teams = SHOTS[name]
        for t in only or teams:
            clear()
            kit.MATS.clear()
            sc = setup(int(span * px * k), int(span * px * k), int(opt.get("samples", 48)))
            studio()
            up = 0.01 if name in FLAT else 16
            ortho(sc, span, (0, 0, cz), up)
            ca, sa = 100 / math.hypot(100, up), up / math.hypot(100, up)
            proj = lambda q: (q[0], q[1] * ca + (q[2] if len(q) > 2 else 0) * sa)  # место на снимке от начала координат
            lights = set(bpy.data.objects)
            P = fn(t) or {}
            if "whole" in opt:
                for q in ("blink", "bite", "open"):
                    for o in P.get(q, ((),))[0]:
                        o.hide_render = True
                shoot(sc, "%s/%s_%s.png" % (out, name, t))
                continue
            parts = {q: v for q, v in P.items() if q[0] != "_"} or {"x": ([o for o in bpy.data.objects if o not in lights], (0, 0))}
            for q, (objs, _) in parts.items():
                mine = set(objs)
                for o in bpy.data.objects:
                    if o not in lights:
                        o.hide_render = o not in mine
                shoot(sc, "%s/%s_%s_%s.png" % (out, name, q, t))
            json.dump({"span": span, "px": px * k, "cz": cz * ca, "joints": {q: proj(v[1]) for q, v in parts.items()}, "tip": P.get("_tip") and proj(P["_tip"])}, open("%s/%s_%s.json" % (out, name, t), "w"))
        print("DONE", full)


if __name__ == "__main__":
    main()
