"""blender -b --factory-startup --python tools/blender/cards.py -- <папка> [имя[:команда] ...] [--whole] [--samples=48] [--k=1]
Остальные карты тёмного леса. Правила те же, что в forest.py: боец смотрит вправо, начало координат в середине круга из физики."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import forest
from forest import *  # noqa

NIGHTFUR, FEATHER, ROCK = "3a3240", "23232f", "7c7a88"


def cone(p, d, r, h, m, n=10):
    """Шип или зуб: основание в p, остриё вдоль d."""
    d = Vector(d).normalized()
    o = cyl(tuple(Vector(p) + d * h / 2), r, h, m, 0, r2=0.01, n=n)
    o.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
    return o


def eye(p, r, col, k=4):
    ball(p, r, mat(col, "glow", glow=k), (0.8, 0.8, 0.8), seg=14)


def feathers(root, a0, a1, n, L, m, w=0.3, y=0.0, tilt=0.12):
    """Веер перьев от плеча: углы от a0 до a1 в плоскости экрана."""
    for i in range(n):
        t = i / max(1, n - 1)
        a, q = math.radians(a0 + (a1 - a0) * t), L * (0.62 + 0.38 * math.sin(math.pi * (0.25 + 0.6 * t)))
        c = Vector(root) + Vector((math.cos(a), 0, math.sin(a))) * q * 0.55 + Vector((0, y - i * 0.03, 0))
        ball(tuple(c), q * 0.55, m, (1, tilt, w), rot=(0, -math.degrees(a), 0), seg=16)


def rock(p, r, s=(1, 1, 1), seed=1, m=None, rough=0.5):
    m = m or mat(ROCK, "stone", moss=MOSS)
    q = ball(p, r, m, s, rot=(seed * 31 % 40, seed * 17 % 30, seed * 53 % 90), seg=16)
    return fuse([q], m, r * 0.1, 1, r * rough, r * 0.9)


# ===================================================================== ПТИЦЫ
def bird(t, fly):
    c, P = TEAM[t], {}
    k, k2 = mat(FEATHER, "cloth"), mat("343446", "cloth")

    def f():
        if fly:
            fuse([ball((-0.2, 0, 0), 1.35, k, (1.7, 0.85, 0.8)), ball((2.1, 0, 0.35), 0.85, k), tube([(0.8, 0, 0.1), (2.0, 0, 0.3)], [0.95, 0.75], k)], k, 0.1, 4, 0.1, 0.35)
            hx, hz = 2.2, 0.35
        else:
            fuse([ball((-0.1, 0, -0.1), 1.3, k, (1.25, 0.9, 0.95), rot=(0, -26, 0)), ball((1.15, 0, 1.4), 0.85, k), tube([(0.4, 0, 0.4), (1.1, 0, 1.2)], [0.95, 0.75], k)], k, 0.1, 4, 0.1, 0.35)
            hx, hz = 1.25, 1.4
        b = mat("6a5c4c", "bone")
        cone((hx + 0.55, 0, hz + 0.05), (1, 0, -0.12), 0.36, 1.5, b)
        cone((hx + 0.5, 0, hz - 0.22), (1, 0, -0.2), 0.24, 1.0, b)
        for y in (-0.6, 0.6):
            eye((hx + 0.32, y, hz + 0.22), 0.24, c["glow"], 5)
        for i in range(5):  # хохол
            cone((hx - 0.3 - i * 0.12, -0.2 + i * 0.1, hz + 0.6 - i * 0.12), (-1, 0, 0.9 - i * 0.25), 0.16, 0.9, k2, 6)
        feathers((-1.2, 0, -0.3 if fly else -0.5), 172, 204 if fly else 222, 5, 2.6 if fly else 2.0, k2, 0.2)
        q = ring((hx - 0.55, 0, hz - 0.55), 0.78, 0.2, mat(c["cloth"], "cloth"), rot=(0, 52, 0))
        bones((hx - 0.15, -0.75, hz - 1.0), 0.7, 80, 0.09)
        if not fly:
            for y in (-0.45, 0.45):
                tube([(0.1, y, -0.9), (0.25, y, -1.35), (0.15, y, -1.75)], [0.16, 0.12, 0.12], b, res=3)
                for a in (-0.5, 0.05, 0.6):
                    tube([(0.15, y, -1.72), (0.75, y + a * 0.5, -1.78)], [0.1, 0.04], b, res=2)
    body = new(f)
    turn(body, (0, 0, 0), -24, "Z")
    P["body"] = (body, (0, -1.8 if not fly else 0))

    def wing():
        if fly:
            feathers((0.3, -0.8, 0.4), 78, 158, 9, 5.0, k2, 0.16)
            feathers((0.3, -1.0, 0.4), 72, 150, 7, 2.9, k, 0.22)
        else:
            feathers((0.5, -1.15, 0.45), 178, 212, 5, 2.9, k2, 0.2)
            feathers((0.6, -1.3, 0.5), 176, 214, 4, 1.8, k, 0.3)
    P["wing"] = (new(wing), (0.4, 0.4, -0.9))
    return P


def bat(t):
    """Нетопырь: рваные крылья, клыки, горящие глаза."""
    c, P = TEAM[t], {}
    fur, skin, memb = mat(NIGHTFUR, "cloth"), mat("6a4a56", "skin"), mat(c["deep"], "cloth")

    def f():
        fuse([ball((0, 0, -0.3), 1.9, fur, (0.95, 0.85, 1.15)), ball((0.7, 0, 1.6), 1.45, fur)], fur, 0.12, 4, 0.22, 0.4)
        fuse([ball((1.8, 0, 1.25), 0.72, skin, (1.1, 1, 0.85)), ball((2.3, 0, 1.5), 0.32, skin)], skin, 0.07, 3)
        for s in (-1, 1):
            cone((0.35, s * 0.75, 2.5), (-0.25, s * 0.45, 1), 0.72, 2.6, fur, 14)
            cone((0.55, s * 0.78 - 0.12, 2.55), (-0.2, s * 0.45, 1), 0.44, 2.0, skin, 12)
            eye((1.75, s * 0.62, 2.0), 0.36, c["glow"], 4.5)
            cone((2.15, s * 0.3, 0.95), (0.1, 0, -1), 0.14, 0.8, mat(BONE, "bone"), 8)
            tube([(0, s * 0.6, -2.0), (0.2, s * 0.6, -2.7), (0.7, s * 0.6, -3.0)], [0.22, 0.18, 0.05], skin)
        skull((0.9, -1.55, -0.5), 0.5, 0)
        ring((0.4, 0, 0.5), 1.42, 0.17, mat("6a4a2c", "cloth"), rot=(0, 18, 0))
    body = new(f)
    turn(body, (0, 0, 0), -38, "Z")
    P["body"] = (body, (0, -3.2))

    def wing(y, k):
        def g():
            r = Vector((-0.3, y, 0.7))
            tips = [r + Vector(q) * k for q in ((-1.0, 0, 5.4), (-4.6, 0, 4.9), (-6.6, 0, 2.2), (-6.0, 0, -0.9), (-2.6, 0, -2.2))]
            el = r + Vector((-0.7, 0, 3.0)) * k
            vs, fs = [tuple(el)], []
            pts = [r] + tips
            for i in range(len(pts)):
                a, b = pts[i], pts[(i + 1) % len(pts)]
                for j in range(6):
                    u = j / 6
                    p = a.lerp(b, u)
                    p = p.lerp(el, (0.26 if 0 < i < 5 else 0.05) * math.sin(math.pi * u))
                    vs.append(tuple(p))
            n = len(vs) - 1
            fs = [(0, i + 1, (i + 1) % n + 1) for i in range(n)]
            o = mesh(vs, fs, memb, smooth=False)
            q = o.modifiers.new("t", "SOLIDIFY")
            q.thickness = 0.1
            tube([tuple(r), tuple(el)], [0.34, 0.26], fur)
            for p in tips:
                tube([tuple(el), tuple(el.lerp(p, 0.5) + Vector((0, -0.1, 0.25))), tuple(p)], [0.22, 0.15, 0.04], skin, res=3)
            cone(tuple(el), (0.5, 0, 1), 0.16, 0.9, mat(BONE, "bone"), 8)
        return g
    P["wing"] = (new(wing(-1.5, 1.0)), (-0.3, 0.7, -1.5))
    P["wingb"] = (new(wing(1.6, 0.92)), (-0.3, 0.7, 1.6))
    return P


# ===================================================================== ЗВЕРИ И НЕЧИСТЬ
def toad(t):
    c, P = TEAM[t], {}
    sk, belly, wart = mat("4a5834", "skin", moss="5d7a34"), mat("8a7e58", "skin"), mat("6a7038", "skin")

    def f():
        rnd = random.Random(4)
        fuse([ball((-0.5, 0, -0.5), 2.75, sk, (1.15, 1.05, 0.92)), ball((1.7, 0, 0.9), 2.0, sk, (1.15, 1.15, 0.8)), ball((1.5, 0, -1.0), 2.0, sk, (1.1, 1.1, 0.95))], sk, 0.13, 6, 0.2, 0.8)
        ball((1.75, 0, -0.95), 2.02, belly, (1.08, 1.02, 0.86))
        for i in range(34):
            a, b = rnd.uniform(1.6, 4.7), rnd.uniform(0.1, 1.3)
            d = Vector((math.cos(a) * math.cos(b), math.sin(a) * math.cos(b), math.sin(b)))
            ball((-0.5 + d.x * 3.1, d.y * 2.85, -0.5 + d.z * 2.5), rnd.uniform(0.16, 0.42), wart, seg=12)
        for i, (x, y, z) in enumerate(((-1.6, -2.35, 0.6), (-2.6, -1.7, 0.0), (-0.6, -2.6, 0.5), (-2.0, -1.4, 1.5))):
            ball((x, y, z), 0.34, mat(c["glow"], "glow", glow=2.6), seg=12)
        for s in (-1, 1):
            fuse([ball((1.45, s * 1.25, 2.35), 0.88, sk), ball((1.35, s * 1.25, 2.75), 0.72, sk, (1.2, 1, 0.55))], sk, 0.09, 3)
            ball((1.85, s * 1.42, 2.45), 0.62, mat("ffb83a", "glow", glow=1.6), seg=20)
            ball((2.3, s * 1.62, 2.45), 0.32, mat(INK), (0.5, 1.4, 0.55), seg=14)
            fuse([tube([(1.2, s * 0.8, 2.95), (2.0, s * 1.35, 3.0), (2.1, s * 2.0, 2.6)], [0.3, 0.36, 0.22], sk)], sk, 0.08, 3)
        tube([(1.0, -2.45, 0.35), (2.9, -1.75, 0.15), (3.9, 0, 0.3), (2.9, 1.75, 0.15), (1.0, 2.45, 0.35)], 0.13, mat("2a2414"))
        for s in (-1, 1):  # передние лапы
            tube([(1.3, s * 1.8, -1.4), (2.0, s * 2.4, -2.2), (2.3, s * 2.3, -3.2)], [0.75, 0.5, 0.45], sk)
            for a in (-0.7, 0, 0.7):
                tube([(2.3, s * 2.3, -3.2), (3.5, s * 2.3 + a, -3.32)], [0.3, 0.16], sk, res=3)
        ring((0.4, 0, -0.2), 2.75, 0.2, mat("6a4a2c", "cloth"), rot=(0, 74, 0))
        for i in range(4):
            cone((3.6 - i * 0.7, -1.3 - i * 0.38, 0.2), (0.1, -0.1, 1), 0.16, 0.6, mat(BONE, "bone"), 7)
        cloak((0.5, 0, 0.2), [(2.6, 0.9), (2.9, -0.4), (3.0, -1.8)], mat(c["cloth"], "cloth"), 7, 0.08, 0.7, 4, a0=200, a1=265)
        cone((-0.3, -0.5, 2.3), (-0.4, 0, 1), 0.4, 1.4, mat(BONE, "bone"))
        shroom((-2.0, -0.6, 1.4), 0.7, 1.0, "8a4ab8", stem="b8a888", tilt=-14, seed=3, n=5)
    body = new(f)
    turn(body, (0, 0, 0), -40, "Z")
    P["body"] = (body, (0, -3.4))

    def leg():
        fuse([ball((-1.6, -2.6, -1.5), 1.5, sk, (1.35, 0.8, 1.05), rot=(0, 28, 0)), tube([(-2.6, -2.9, -1.6), (-0.6, -3.1, -2.7)], [0.75, 0.5], sk), tube([(-0.8, -3.1, -2.9), (1.2, -3.2, -3.2)], [0.45, 0.35], sk)], sk, 0.12, 4, 0.12, 0.6)
        for a in (-0.6, 0.1, 0.8):
            tube([(0.9, -3.2, -3.15), (2.1, -3.2 + a, -3.32)], [0.28, 0.14], sk, res=3)
    P["leg"] = (new(leg), (-2.2, -1.4, -2.7))
    return P


def golem(t):
    """Голем: валуны, сросшиеся рунами, мох и берёзка на плече."""
    c, P = TEAM[t], {}
    m, fire = mat(ROCK, "stone", moss=MOSS), mat(c["glow"], "glow", glow=2.4)

    def f():
        ball((0, 0, 0.6), 2.9, mat(c["glow"], "glow", glow=1.3))
        for i, (p, r, s) in enumerate((((0.2, 0, 2.6), 3.3, (1.25, 1.05, 0.85)), ((-0.2, 0, -0.9), 2.7, (1.05, 1, 0.75)), ((1.9, -1.3, 0.8), 1.5, (1, 1, 0.9)), ((-2.1, -1.0, 0.6), 1.5, (1, 1, 1)), ((-0.1, -2.1, 0.7), 1.25, (1.1, 0.8, 0.9)), ((0.2, 0, -2.5), 2.0, (1.2, 1, 0.5)))):
            rock(p, r, s, i + 3, m)
        rock((2.3, 0, 4.6), 1.75, (1.05, 1.0, 0.95), 4, m, 0.35)
        rock((2.9, 0, 5.35), 1.35, (1.15, 1.35, 0.4), 6, m, 0.3)
        rock((2.8, 0, 3.55), 1.3, (1.1, 1.1, 0.5), 8, m, 0.3)
        for y in (-0.72, 0.72):
            ball((3.75, y, 4.72), 0.42, mat(INK), seg=14)
            eye((3.98, y * 1.02, 4.72), 0.32, c["glow"], 5)
        for s in (-1, 1):
            rock((-0.4, s * 3.5, 3.7), 1.9, (1.05, 0.95, 0.9), 9 + s, m)
        rune((0.4, -3.85, 2.6), 0.95, fire)
        rune((2.9, -2.7, 1.1), 0.6, fire, 1)
        b = mat("c8c0b0", "bark")
        tube([(-1.2, 0.6, 4.8), (-1.5, 0.6, 6.4), (-1.1, 0.6, 8.0)], [0.28, 0.2, 0.05], b)
        tube([(-1.45, 0.6, 6.2), (-2.3, 0.5, 7.2)], [0.14, 0.03], b)
        leaves([(-1.1, 0.5, 7.7, 0.8), (-2.2, 0.4, 7.1, 0.6), (-0.6, 0.4, 7.0, 0.5)], 150, 0.36, mat("8a8a3a", "leaf"), 3)
        leaves([(-1.0, -3.6, 5.2, 0.9), (0.4, -1.6, 5.1, 0.8)], 260, 0.34, mat("6f8f3a", "leaf"), 8)
        for x, r in ((-2.2, 0.55), (-1.5, 0.38)):
            shroom((x, -3.3, 4.6), r, r * 1.6, "3fd8b0", stem="b8c4a8", dots="b8fff0", tilt=-10, seed=5, n=4, glow=True)
    body = new(f)
    turn(body, (0, 0, 0), -46, "Z")
    P["body"] = (body, (0, -2.6))
    for n, y, x in (("legf", -1.7, 1.0), ("legb", 1.6, -1.2)):
        def leg():
            rock((x, y, -3.0), 1.35, (1, 1, 1), 12, m)
            rock((x + 0.35, y, -4.3), 1.45, (1.35, 1.1, 0.55), 14, m, 0.35)
        P[n] = (new(leg), (x, -2.2, y))
    sh = (-1.6, -4.4, 3.2)

    def arm():
        rock(sh, 1.35, (1, 1, 1), 21, m)
        rock((-1.3, -4.9, 1.0), 1.25, (0.95, 0.95, 1.25), 22, m)
        rock((0.2, -5.1, -0.9), 1.3, (1.3, 0.95, 0.95), 23, m)
        rock((2.4, -5.1, -1.7), 2.1, (1.1, 1, 1), 24, m)
        for p in ((-1.5, -5.4, 2.2), (-0.6, -5.8, 0.0)):
            ball(p, 0.5, fire, seg=14)
        rune((2.5, -7.2, -1.7), 0.8, fire)
        ring((0.7, -5.1, -1.1), 1.3, 0.24, mat(IRON, "metal"), rot=(0, 72, 0))
    P["arm"] = (new(arm), (sh[0], sh[2], sh[1]))
    return P


def ogre(t):
    """Старый мухомор-великан: шляпа как крыша, борода из корней, дубина с камнем."""
    c, P = TEAM[t], {}
    st, bark = mat("b8a888", "stem"), mat("6a5038", "bark", moss=MOSS)

    def f():
        fuse([ball((0, 0, -0.8), 3.3, st, (1.05, 1, 1.15)), ball((0.3, 0, 2.6), 2.5, st, (1.05, 1, 1.1)), ball((0.5, 0, -2.4), 2.6, st, (1.1, 1, 0.8))], st, 0.15, 6, 0.3, 1.1)
        cap = "5c1a24" if t == "b" else "223c60"
        prof = [(1.2, -0.4), (4.6, -0.9), (5.9, -1.2), (6.2, -0.7), (5.7, 0.9), (4.3, 2.5), (2.4, 3.5), (0.7, 3.8)]
        o = [lathe((0.2, 0, 5.2), prof, mat(cap, "cap", moss="54702e"), wob=0.045, seed=4)]
        rnd = random.Random(6)
        for i in range(17):
            a, q = -math.pi * (i + rnd.uniform(0.1, 0.9)) / 17, rnd.uniform(0.1, 0.9)
            rr, zz = 6.05 - 3.9 * q ** 1.5, -0.3 + 3.4 * q
            d = Vector((math.cos(a) * rr, math.sin(a) * rr, zz))
            w = ball(tuple(Vector((0.2, 0, 5.2)) + d), rnd.uniform(0.35, 0.8), mat("a89a80", "stem"), (1, 1, 0.45), seg=14)
            w.rotation_euler = Vector((d.x, d.y, d.z * 1.5)).to_track_quat("Z", "Y").to_euler()
            o.append(w)
        for i in range(40):
            a = 2 * math.pi * i / 40
            q = box((0.2 + math.cos(a) * 3.8, math.sin(a) * 3.8, 4.35), (3.6, 0.09, 0.7), mat("8a7a62", "stem"), 0)
            q.rotation_euler = (0, 0.1, a)
        turn(o, (0.2, 0, 5.2), -7)
        for y in (-0.95, 0.95):
            ball((2.35, y, 3.0), 0.72, mat(INK), (0.7, 1, 0.75), seg=16)
            eye((2.75, y, 2.95), 0.34, c["glow"], 5)
            tube([(2.2, y - 0.75, 3.55), (2.95, y, 3.65 - 0.25 * (y > 0)), (2.3, y + 0.75, 3.5)], [0.25, 0.4, 0.25], st)
        fuse([ball((3.0, 0, 2.1), 0.75, st, (1.1, 0.9, 1)), ball((3.4, 0, 1.75), 0.55, st)], st, 0.08, 3)
        for i in range(26):  # борода
            y, L = rnd.uniform(-1.7, 1.7), rnd.uniform(1.6, 4.0)
            x = 2.6 - abs(y) * 0.45
            tube([(x, y, 1.5), (x + 0.6, y * 1.1, 1.5 - L * 0.5), (x + 0.4 + rnd.uniform(-.4, .4), y * 1.15, 1.5 - L)], [0.24, 0.19, 0.03], bark, res=3)
        ring((0.2, 0, -1.9), 3.35, 0.36, mat("6a4a2c", "cloth"))
        skull((2.9, -1.9, -1.9), 0.75, 0)
        cloak((0.2, 0, 0), [(3.4, -1.9), (3.6, -3.2), (3.7, -4.3)], mat(c["cloth"], "cloth"), 9, 0.09, 0.7, 4)
    body = new(f)
    turn(body, (0, 0, 0), -44, "Z")
    P["body"] = (body, (0, -3.4))
    for n, y, x in (("legf", -1.6, 0.9), ("legb", 1.6, -0.9)):
        def leg():
            gnarl([(x, y, -2.8), (x + 0.1, y, -4.0), (x + 0.3, y, -5.0)], [1.3, 1.1, 1.3], bark, 4, 2, 3)
            for a in (-0.8, 0, 0.8):
                tube([(x + 0.4, y, -4.9), (x + 1.6, y + a, -5.05), (x + 2.6, y + a * 1.4, -5.3)], [0.55, 0.38, 0.08], bark)
        P[n] = (new(leg), (x, -3.0, y))
    sh = (-0.6, -3.2, 1.6)

    def arm():
        fuse([ball(sh, 1.15, st), tube([sh, (-0.5, -4.4, -0.6), (1.6, -4.9, -1.6)], [1.1, 0.85, 0.75], st), ball((2.0, -4.9, -1.6), 1.05, st)], st, 0.13, 4, 0.2, 0.8)
        gnarl([(1.2, -5.0, -2.5), (2.2, -5.0, -1.7), (4.4, -5.0, -0.9), (7.2, -5.0, -0.4)], [0.5, 0.6, 0.75, 1.0], bark, 4, 6, 7)
        rock((8.3, -5.0, -0.2), 2.0, (1.05, 0.9, 1.0), 5)
        for a in (-70, -10, 50, 110):
            d = (math.cos(math.radians(a)), -0.25, math.sin(math.radians(a)))
            cone(tuple(Vector((8.3, -5.0, -0.2)) + Vector(d) * 1.6), d, 0.42, 1.5, mat(IRON, "metal"), 8)
        for x in (6.2, 6.7):
            ring((x, -5.0, -0.5), 1.1, 0.2, mat("a08a5c", "cloth"), rot=(0, 80, 0))
    P["arm"] = (new(arm), (sh[0], sh[2], sh[1]))
    return P


def mimic(t):
    """Сундук-мимик: под крышкой зубы и язык, ходит на коротких лапах."""
    c, P = TEAM[t], {}
    iron, gold = mat(IRON, "metal"), mat(GOLD, "metal")

    def planks(z0, z1, n, seed):
        B = Bricks(seed)
        h = (z1 - z0) / n
        for i in range(n):
            z = z0 + (i + 0.5) * h
            B.add((0, -2.0, z), X, Y, Z, (6.2, 0.6, h * 0.95))
            B.add((3.1, 0, z), Y, X, Z, (4.2, 0.6, h * 0.95))
            B.add((-3.1, 0, z), Y, X, Z, (4.2, 0.6, h * 0.95))
        B.build(mat("7a5636", "wood", vc=True), 0.1, 0.12)

    def f():
        box((0, 0.2, -1.0), (5.8, 3.6, 3.0), mat(INK), 0.1)
        planks(-2.7, 0.5, 3, 4)
        for x in (-2.6, 0, 2.6):
            box((x, -2.35, -1.1), (0.62, 0.25, 3.3), iron, 0.06)
            for z in (-2.3, -1.1, 0.1):
                ball((x, -2.5, z), 0.17, iron, seg=8)
        box((3.45, 0, -1.1), (0.25, 0.62, 3.3), iron, 0.06)
        for i in range(24):
            a = random.Random(i)
            cyl((a.uniform(-2.5, 2.5), a.uniform(-1.4, 1.4), 0.55 + a.uniform(0, 0.4)), 0.45, 0.14, gold, 0.03, rot=(a.uniform(-40, 40), a.uniform(-40, 40), 0), n=16)
        for i in range(8):
            cone((-2.7 + i * 0.77, -2.0, 0.45), (0, -0.1, 1), 0.26, 0.95 + (i % 3) * 0.2, mat(BONE, "bone"), 8)
        for i in range(4):
            cone((3.05, -1.4 + i * 0.9, 0.45), (0.1, 0, 1), 0.24, 0.9, mat(BONE, "bone"), 8)
        tg = mat("8a2a44", "skin")
        fuse([tube([(0.8, 0, 0.6), (1.9, -1.4, 1.0), (2.4, -2.7, 0.3), (2.7, -3.0, -1.1)], [0.7, 0.75, 0.65, 0.3], tg)], tg, 0.09, 4)
        for x, y in ((-2.0, -1.3), (2.0, -1.3), (-2.0, 1.2), (2.0, 1.2)):
            fuse([ball((x, y, -2.8), 0.7, mat("5a4a3a", "skin")), ball((x + 0.4, y - 0.1, -3.15), 0.55, mat("5a4a3a", "skin"), (1.4, 1, 0.5))], mat("5a4a3a", "skin"), 0.09, 2)
    P["body"] = (new(f), (0, -3.4))

    def lid():
        B = Bricks(9)
        for i in range(7):
            a = math.pi * (i + 0.5) / 7
            d = Vector((0, -math.cos(a), math.sin(a)))
            B.add(Vector((0, 0, 1.0)) + Vector((0, d.y * 2.2, d.z * 1.7)), X, d.cross(X), d, (6.8, 1.02, 0.5))
        B.build(mat("7a5636", "wood", vc=True), 0.1, 0.12)
        for x in (-3.1, 3.1):
            q = cyl((x, 0, 1.0), 2.0, 0.4, mat("5e4028", "wood"), 0.05, rot=(0, 90, 0))
            q.scale = (0.8, 1, 1)
        for x in (-2.6, 0, 2.6):
            for i in range(7):
                a = math.pi * (i + 0.5) / 7
                box((x, -math.cos(a) * 2.5, 1.0 + math.sin(a) * 2.0), (0.62, 1.06, 0.22), iron, 0.04, rot=(90 - math.degrees(a), 0, 0))
        for i in range(8):
            cone((-2.35 + i * 0.77, -2.05, 1.0), (0, -0.1, -1), 0.25, 0.85 + (i % 2) * 0.25, mat(BONE, "bone"), 8)
        for x in (-1.0, 1.1):
            ball((x, -2.6, 1.9), 0.52, mat(INK), (1.1, 0.6, 0.8), seg=14)
            eye((x + 0.08, -2.86, 1.9), 0.33, c["glow"], 5)
        box((0.05, -2.75, 1.1), (1.0, 0.3, 0.9), gold, 0.1)
        box((-2.0, -2.72, 2.0), (0.9, 0.12, 1.3), mat(c["cloth"], "cloth"), 0.05, rot=(-30, 0, 8))
    o = new(lid)
    turn(o, (-3.3, 0, 0.8), -16)
    P["lid"] = (o, (-3.3, 0.8))
    for k in ("body", "lid"):
        turn(P[k][0], (0, 0, 0), -26, "Z")
    return P


# ===================================================================== КАТЯЩЕЕСЯ
def boulder(t):
    c = TEAM[t]
    m = mat("6e6c7a", "stone", moss=MOSS)
    fuse([ball((0, 0, 0), 2.4, m, seg=24)], m, 0.14, 1, 0.55, 1.3)
    g = mat(c["glow"], "glow", glow=2.6)
    rnd = random.Random(3)
    for i in range(3):
        a = 2.1 * i + 0.4
        rune((math.cos(a) * 1.15, -2.25, math.sin(a) * 1.15), 0.62, g, i % 2)
    q = ring((0, -1.0, 0), 2.2, 0.17, mat(IRON, "metal"), rot=(90, 0, 0))
    for i in range(8):
        a = i * math.pi / 4
        cone((math.cos(a) * 2.2, -0.6, math.sin(a) * 2.2), (math.cos(a), 0, math.sin(a)), 0.32, 0.75, mat(IRON, "metal"), 8)


def mortar(t):
    """Ступа с пестом: летает по полю и раскидывает всех."""
    c = TEAM[t]
    w, iron = mat("6e4c32", "wood"), mat(IRON, "metal")
    lathe((0, 0, 0), [(1.3, -3.2), (2.1, -3.0), (1.7, -2.1), (1.9, -1.2), (2.7, 0.6), (3.0, 2.2), (2.75, 2.35), (2.5, 1.5), (0.5, 1.2)], w, wob=0.01)
    for z, r in ((-2.0, 1.8), (0.4, 2.72), (2.1, 3.05)):
        q = ring((0, 0, z), r, 0.2, iron)
        q.scale = (1, 1, 1.6)
    for i in range(12):
        a = -math.pi * i / 11
        ball((math.cos(a) * 2.95, math.sin(a) * 2.95, 0.4), 0.18, iron, seg=8)
    gnarl([(-0.5, 0, 0.8), (0.1, 0, 2.8), (0.9, 0, 4.6)], [0.55, 0.5, 0.55], mat("7a5c3e", "bark"), 3, 5, 3)
    fuse([ball((1.15, 0, 5.2), 1.05, w, (1, 1, 1.2))], w, 0.12, 3, 0.15, 0.6)
    ball((0, 0, 1.35), 2.3, mat("9adf5a", "glow", glow=1.3), (1, 1, 0.18))
    rune((0.1, -2.75, 1.25), 0.65, mat(c["glow"], "glow", glow=3))
    for i in range(7):
        a = math.radians(-160 + i * 24)
        q = box((math.cos(a) * 3.0, math.sin(a) * 3.0, -0.75), (0.85, 0.12, 1.9 + (i % 2) * 0.6), mat(c["cloth"], "cloth"), 0.04)
        q.rotation_euler = (0.2 * math.sin(a), 0, a + math.pi / 2)
    skull((-1.6, -2.3, 2.1), 0.55, 0)


def ram(t):
    """Осадная телега: ствол с черепом барана, щиты по бокам."""
    c, P = TEAM[t], {}
    w, iron, bark = mat("6a4e36", "wood"), mat(IRON, "metal"), mat("6a5038", "bark", moss=MOSS)

    def f():
        cyl((0.3, 0, 0.7), 1.65, 10.4, bark, 0.3, rot=(0, 90, 0), n=14)
        for x in (-3.2, 0, 2.8):
            q = ring((x, 0, 0.7), 1.74, 0.26, iron, rot=(0, 90, 0))
        box((-0.3, 0, -1.7), (8.4, 3.6, 0.8), w, 0.15)
        for x in (-3.2, 2.4):
            for s in (-1, 1):
                box((x, s * 1.6, 0.4), (0.8, 0.7, 4.4), w, 0.12, rot=(s * 12, 0, 0))
            box((x, 0, 2.5), (0.7, 3.4, 0.6), w, 0.1)
        b = mat(BONE, "bone")
        fuse([ball((5.6, 0, 1.0), 1.45, b, (1.2, 0.95, 1.05)), ball((7.1, 0, 0.0), 0.95, b, (1.3, 0.8, 0.8), rot=(0, 30, 0))], b, 0.12, 5, 0.12, 0.6)
        for s in (-1, 1):
            tube([(5.3, s * 0.9, 1.9), (4.4, s * 2.5, 2.9), (4.0, s * 3.5, 1.5), (4.9, s * 3.7, 0.0), (6.3, s * 3.4, 0.5), (6.6, s * 3.2, 1.4)], [0.75, 0.75, 0.62, 0.48, 0.3, 0.06], mat("8a785c", "bone"))
            ball((6.35, s * 0.95, 1.1), 0.45, mat(INK), seg=14)
            eye((6.55, s * 1.0, 1.1), 0.26, c["glow"], 5)
        cone((7.9, 0, -0.1), (1, 0, -0.1), 0.6, 1.5, iron)
        B = Bricks(6)
        for i in range(6):
            B.add((-3.6 + i * 1.15, -2.45, 0.2 + 0.2 * math.sin(i * 2)), X, Y, Z, (1.05, 0.4, 3.2), taper=0.85)
        B.build(mat("7a5a3c", "wood", vc=True), 0.08, 0.1)
        ring((-0.8, -2.8, 0.4), 0.95, 0.17, mat("d8b46a", "metal"), rot=(90, 0, 0))
        rune((-0.8, -2.85, 0.4), 0.72, mat(c["glow"], "glow", glow=3))
        tube([(-3.9, 0.3, 2.4), (-4.1, 0.3, 4.6), (-4.0, 0.3, 6.6)], 0.17, w)
        vs = [(-4.05 - 3.2 * i / 8, 0.25 - 0.3 * math.sin(i * 0.9), 6.4 - 2.6 * j / 4 + (0.35 * (i % 2) if j == 4 else 0) - 0.05 * i * (2 - j)) for j in range(5) for i in range(9)]
        mesh(vs, [(j * 9 + i, j * 9 + i + 1, j * 9 + i + 10, j * 9 + i + 9) for j in range(4) for i in range(8)], mat(c["cloth"], "cloth"))
    o = new(f)
    turn(o, (0, 0, 0), -20, "Z")
    P["body"] = (o, (0, -4.6))

    def wheel():
        cyl((0, -3.2, -2.9), 0.5, 1.2, iron, 0.1, rot=(90, 0, 0))
        q = ring((0, -3.2, -2.9), 1.5, 0.26, w, rot=(90, 0, 0))
        q.scale = (1, 1, 1.5)
        ring((0, -3.2, -2.9), 1.68, 0.12, iron, rot=(90, 0, 0))
        for i in range(4):
            box((0, -3.2, -2.9), (0.34, 0.4, 3.0), w, 0.05, rot=(0, i * 45, 0))
    P["wheel"] = (new(wheel), (0, -2.9, -3.2))
    return P


# ===================================================================== СТОЯТ НА МЕСТЕ
def hedge(t):
    """Частокол в терновнике."""
    c = TEAM[t]
    rnd = random.Random(8)
    w = mat("6e5238", "bark", moss=MOSS)
    for i in range(6):
        x, h = -4.3 + i * 1.72, rnd.uniform(9.5, 11.6)
        q = cyl((x, rnd.uniform(-.3, .3), -5.2 + h / 2), 0.95, h, w, 0.15, n=11, rot=(0, rnd.uniform(-4, 4), 0))
        cone((x, 0, -5.25 + h), (rnd.uniform(-.1, .1), 0, 1), 0.93, 2.1, mat("9a7a54", "wood"), 11)
    for z in (-2.6, 1.8):
        box((0, -1.1, z), (10.4, 0.6, 0.9), mat("5a4230", "wood"), 0.12, rot=(0, 2 if z > 0 else -2, 0))
        for i in range(6):
            q = ring((-4.3 + i * 1.72, -0.5, z), 1.12, 0.13, mat("a08a5c", "cloth"), rot=(14, 0, 0))
    b = mat("4a3a34", "bark")
    for k in range(5):
        pts = [(-5.8 + 2.3 * i, -1.7 + 0.5 * math.sin(i * 2 + k), -4.6 + k * 1.9 + 1.5 * math.sin(i * 1.5 + k * 2.1)) for i in range(6)]
        tube(pts, [0.12, 0.3, 0.34, 0.32, 0.26, 0.05], b)
        for i in range(13):
            f0 = rnd.uniform(0.3, 4.6)
            j = int(f0)
            p = Vector(pts[j]).lerp(Vector(pts[j + 1]), f0 - j)
            cone(tuple(p), (rnd.uniform(-1, 1), -0.7, rnd.uniform(-1, 1)), 0.16, 1.0, mat("a89478", "bone"), 6)
    skull((2.4, -1.9, 3.6), 1.15, 8)
    box((-2.6, -1.75, 1.3), (2.2, 0.16, 3.6), mat(c["cloth"], "cloth"), 0.05, rot=(0, 3, 0))
    rune((-2.6, -1.95, 1.6), 0.8, mat(c["glow"], "glow", glow=3))
    leaves([(-4.0, -1.6, -3.9, 1.0), (4.0, -1.6, -4.0, 1.1), (0.4, -1.6, -4.3, 0.8)], 420, 0.4, mat("5c7a34", "leaf"), 5)


def sundew(t):
    """Росянка: стебель, листья, пасть. body — закрыта, open — раскрыта."""
    c, P = TEAM[t], {}
    g, dg, red = mat("3e5230", "bark"), mat("33482a", "bark"), mat("8e2440", "skin")

    def make(open_):
        rnd = random.Random(5)
        for i in range(9):
            a = math.radians(-190 + i * 25)
            L = rnd.uniform(3.2, 4.6)
            q = ball((math.cos(a) * L * 0.55, math.sin(a) * L * 0.35, -3.1 + 0.4 * (i % 2)), L * 0.55, g if i % 2 else dg, (1, 0.3, 0.12), seg=16)
            q.rotation_euler = (0, -0.35 if math.cos(a) > 0 else 0.35, a * 0.4 if abs(math.cos(a)) > 0.3 else 1.2)
        fuse([ball((0, 0, -3.0), 1.5, mat("6a5038", "bark"), (1.3, 1, 0.7))], mat("6a5038", "bark"), 0.14, 2, 0.3, 0.7)
        tube([(0, 0, -3.0), (-1.7, 0, -1.2), (-1.7, 0, 1.0), (0.0, 0, 2.5)], [0.85, 0.7, 0.62, 0.8], g)
        for z, x in ((-1.6, -1.3), (-0.3, -1.85), (0.9, -1.7)):
            cone((x + 0.05, -0.3, z), (-1, -0.3, 0.5), 0.24, 1.3, mat(BONE, "bone"), 7)
        hd = Vector((0.4, 0, 3.0))
        for s in (1, -1):
            def jaw():
                q = ball((hd.x + 1.8, 0, hd.z + s * 0.12), 2.5, g, (1.15, 0.95, 0.62))
                bpy.context.view_layer.update()
                b = q.modifiers.new("b", "BOOLEAN")
                ct = box((hd.x + 1.8, 0, hd.z - s * 4.88), (12, 12, 10), g, 0)
                ct.hide_render, ct.display_type = True, "WIRE"
                b.object, b.operation, b.solver = ct, "DIFFERENCE", "EXACT"
                ball((hd.x + 1.9, 0, hd.z + s * 0.14), 2.2, red, (1.12, 0.93, 0.16))
                for i in range(13):
                    a = math.radians(-118 + i * 19.6)
                    cone((hd.x + 1.8 + math.cos(a) * 2.75, math.sin(a) * 2.25, hd.z + s * 0.1), (math.cos(a) * 0.35, math.sin(a) * 0.35, -s), 0.2, 1.05, mat(BONE, "bone"), 7)
                for i in range(6):
                    a = math.radians(-20 - i * 26)
                    cone((hd.x + 1.8 + math.cos(a) * 1.9, math.sin(a) * 1.5, hd.z + s * 1.0), (math.cos(a), math.sin(a), s * 0.9), 0.2, 0.9, mat("a89478", "bone"), 7)
                if s > 0:
                    for i in range(5):
                        ball((hd.x + 0.6 + i * 0.7, -1.3 - 0.3 * math.sin(i), hd.z + 1.0 + 0.25 * math.sin(i * 1.4)), 0.24, mat(c["glow"], "glow", glow=3), seg=10)
            o = new(jaw)
            turn([q for q in o if not q.hide_render], tuple(hd), (-34 if s > 0 else 26) if open_ else (-7 if s > 0 else 5))
            for q in o:
                if q.hide_render:
                    turn([q], tuple(hd), (-34 if s > 0 else 26) if open_ else (-7 if s > 0 else 5))
                    q["cut"] = 1
    for k in ("body", "open"):
        o = new(lambda: make(k == "open"))
        turn(o, (0, 0, 0), -26, "Z")
        for q in o:  # режущие кубы нужны только как формы
            if q.get("cut"):
                for d in o:
                    for md in d.modifiers:
                        if md.type == "BOOLEAN" and md.object == q:
                            bpy.context.view_layer.objects.active = d
                            bpy.context.view_layer.update()
                            bpy.ops.object.modifier_apply(modifier=md.name)
        for q in [q for q in o if q.get("cut")]:
            o.remove(q)
            bpy.data.objects.remove(q, do_unlink=True)
        P[k] = (o, (0, -3.8))
    return P


def bog(t):
    """Топь: плоская лужа с пузырями и костями, шириной 26."""
    c = TEAM[t]
    m = mat("3c4a24", "slime")
    rnd = random.Random(7)
    q = [ball((0, 0, -2.6), 6.5, m, (1.9, 0.62, 0.07))]
    for i in range(18):
        a = 2 * math.pi * i / 18
        q.append(ball((math.cos(a) * 11.6, math.sin(a) * 3.4, -2.6), rnd.uniform(0.8, 1.7), m, (1.5, 0.8, 0.3)))
    fuse(q, m, 0.2, 5, 0.18, 1.2)
    for i in range(16):
        x, y = rnd.uniform(-10.5, 10.5), rnd.uniform(-3.2, 1.0)
        ball((x, y, -2.2), rnd.uniform(0.25, 0.75), mat(rnd.choice((c["slime"], "56682e")), "slime"), (1, 1, 0.8), seg=16)
    for x, a in ((-6.5, 78), (-5.6, 95), (-7.3, 64)):
        bones((x, -1.6, -1.2), 2.6, a, 0.15)
    skull((5.6, -2.2, -1.75), 0.85, 14)
    for x, h in ((9.6, 3.4), (10.2, 2.6), (-10.4, 3.0), (-9.9, 2.2)):
        tube([(x, 0.5, -2.6), (x + 0.1, 0.5, -2.6 + h)], 0.1, mat("5f8a3c", "bark"), res=2)
        cyl((x + 0.1, 0.5, -2.6 + h), 0.26, 1.1, mat("5a3a24", "cloth"), 0.1, n=10)
    for i in range(7):
        ball((rnd.uniform(-9, 9), rnd.uniform(-3, 0), -2.05), 0.16, mat(c["glow"], "glow", glow=3), seg=8)


def puffcap(t):
    """Пружинистая поганка: рваная упругая шляпа, под ней голодная пасть."""
    c = TEAM[t]
    st, bark = mat("8c8068", "stem"), mat("4e3c30", "bark", moss=MOSS)
    fuse([ball((0, 0, -3.3), 2.5, st, (1.15, 1, 0.72)), tube([(0, 0, -4.4), (0, 0, -1.0)], [2.3, 1.8], st)], st, 0.14, 3, 0.45, 0.8)
    fuse([lathe((0, 0, -0.9), [(1.6, -0.2), (4.7, -0.9), (5.4, -0.8), (5.4, 0.0), (4.6, 1.1), (3.2, 1.7), (1.6, 2.3), (0.5, 2.5)], mat("4c2c5c" if t == "a" else "6e2e22", "bark"), wob=0.05, seed=2)], mat("4c2c5c" if t == "a" else "6e2e22", "bark", moss=MOSS), 0.16, 2, 0.5, 0.9)
    cloak((0, 0, 0), [(5.0, -1.4), (5.1, -2.0), (5.0, -2.7)], mat("a89478", "cloth"), 13, 0.06, 0.8, 5)
    rnd = random.Random(2)
    for i in range(11):
        a, q = -math.pi * (i + 0.5) / 11, rnd.uniform(0.05, 0.75)
        rr, zz = 5.3 - 3.2 * q ** 1.4, -0.4 + 1.7 * q
        ball((math.cos(a) * rr, math.sin(a) * rr, zz), rnd.uniform(0.22, 0.5), mat(c["glow"], "glow", glow=1.9), (1, 1, 0.7), seg=14)
    ball((0.2, -2.1, -3.3), 1.35, mat(INK), (1.25, 0.6, 0.62), seg=20)
    for i in range(8):
        x = -1.2 + i * 0.4
        for k in (1, -1):
            cone((x + 0.1 * k, -2.75 + abs(x) * 0.16, -3.3 + k * 0.8 * math.sqrt(max(0.1, 1 - (x / 1.75) ** 2))), (0, -0.1, -k), 0.16, rnd.uniform(0.45, 0.8), mat(BONE, "bone"), 7)
    for i in range(9):
        a = math.radians(-190 + i * 25)
        tube([(math.cos(a) * 1.9, math.sin(a) * 1.7, -3.7), (math.cos(a) * 3.2, math.sin(a) * 2.6, -4.2), (math.cos(a) * 4.6, math.sin(a) * 3.2, -4.65)], [0.5, 0.36, 0.05], bark)
    ring((0, 0, -1.9), 2.0, 0.24, mat(c["cloth"], "cloth"))


def idol(t):
    """Чёрный идол: втягивает врагов глазами-углями."""
    c = TEAM[t]
    m, g = mat("4c4856", "stone", moss=MOSS), mat("a860ff", "glow", glow=3)
    fuse([box((0, 0, -0.4), (4.2, 3.6, 6.4), m, 0.6), box((0, 0, 3.2), (5.0, 4.0, 2.6), m, 0.6), box((0, 0, -3.0), (5.4, 4.4, 1.2), m, 0.4)], m, 0.14, 3, 0.35, 0.9)
    for s in (-1, 1):
        fuse([box((s * 1.1, -2.1, 4.1), (1.8, 0.8, 0.6), m, 0.2, rot=(0, s * 14, 0))], m, 0.1, 2)
        ball((s * 1.05, -2.0, 3.3), 0.62, mat(INK), (1.1, 0.6, 0.8), seg=16)
        eye((s * 1.05, -2.35, 3.3), 0.42, "a860ff", 5)
        tube([(s * 2.0, 0, 4.4), (s * 3.2, 0, 5.4), (s * 3.0, 0, 7.0)], [0.6, 0.45, 0.06], mat(BONE, "bone"))
        tube([(s * 2.2, -1.2, 1.4), (s * 2.7, -2.0, -0.4), (s * 1.0, -2.5, -0.9)], [0.6, 0.55, 0.5], m)
    fuse([box((0, -2.3, 2.6), (0.8, 0.9, 1.6), m, 0.2)], m, 0.1, 2)
    ball((0, -1.9, 1.35), 1.0, mat(INK), (1.25, 0.5, 0.55), seg=18)
    for i in range(4):
        cone((-0.75 + i * 0.5, -2.3, 1.75), (0, 0, -1), 0.17, 0.6, mat(BONE, "bone"), 6)
    ball((0, -2.75, -0.7), 0.85, mat("a860ff", "crystal"), seg=12)
    ring((0, -2.7, -0.7), 1.05, 0.16, mat(IRON, "metal"), rot=(90, 0, 0))
    rune((0, -2.35, -2.5), 0.5, mat(c["glow"], "glow", glow=3))
    box((0, -2.35, 5.1), (4.9, 0.14, 0.7), mat(c["cloth"], "cloth"), 0.04)


def horn(t):
    """Рог бури на козлах: дует врагам навстречу."""
    c = TEAM[t]
    b, w = mat("a8946c", "bone"), mat("6a4e36", "wood", moss=MOSS)
    P0 = [(-4.6, 0, 4.2), (-4.4, 0, 1.4), (-2.4, 0, 0.0), (0.4, 0, 0.6), (3.2, 0, 2.0), (4.4, 0, 2.7)]
    tube(P0, [0.35, 0.7, 1.1, 1.6, 2.2, 2.75], b, res=12)
    d = Vector((0.86, 0, 0.5)).normalized()
    a = math.degrees(math.atan2(d.x, d.z))
    e = Vector((4.45, 0, 2.72))
    q = ring(tuple(e), 2.7, 0.36, mat(GOLD, "metal"), rot=(0, a, 0))
    cyl(tuple(e + d * 0.05), 2.5, 0.2, mat(INK), 0, rot=(0, a, 0))
    cyl(tuple(e + d * 0.14), 1.7, 0.1, mat(c["glow"], "glow", glow=1.4), 0, rot=(0, a, 0))
    for p, r, aa in (((-3.4, 0, 0.55), 1.0, 130), ((-0.9, 0, 0.2), 1.45, 92), ((1.6, 0, 1.2), 1.95, 66)):
        ring(p, r, 0.24, mat(IRON, "metal"), rot=(0, aa, 0))
    for x in (-1.9, 1.7):
        for s in (-1, 1):
            gnarl([(x - s * 0.3, s * -1.3, -4.0), (x, 0, -1.6), (x + s * 0.4, s * 1.1, 0.4)], [0.55, 0.45, 0.35], w, 3, 3, 4 + s)
    box((0, 0, -2.6), (5.4, 0.7, 0.6), w, 0.1)
    for i in range(3):
        rune((-1.0 + i * 1.5, -1.7 - i * 0.28, 0.3 + i * 0.55), 0.48, mat(c["glow"], "glow", glow=3), i % 2)
    box((-0.2, -1.0, -1.7), (1.8, 0.14, 2.6), mat(c["cloth"], "cloth"), 0.04, rot=(0, 4, 0))
    for i, x in enumerate((-3.0, -2.5, -2.0)):
        ball((x, -1.3, -1.5 - i * 0.2), 1.0, mat(FEATHER, "cloth"), (0.2, 0.08, 1), rot=(0, 8 - i * 9, 0), seg=12)
    skull((3.0, -1.6, -3.3), 0.8, 0)


# ===================================================================== СНАРЯДЫ
def sickle(t):
    c = TEAM[t]
    vs, fs, n = [], [], 26
    for i in range(n + 1):
        q = i / n
        a, r = math.radians(-60 + 235 * q), 2.7
        w = 0.95 * math.sin(math.pi * min(1, 0.12 + q * 0.88)) ** 0.7 + 0.03
        d = Vector((math.cos(a), 0, math.sin(a)))
        for k, y in ((r - w * 0.4, 0), (r + w * 0.1, -0.22), (r + w * 0.6, 0), (r + w * 0.1, 0.22)):
            vs.append((d.x * k, y, d.z * k + 0.4))
    for i in range(n):
        for k in range(4):
            fs.append((i * 4 + k, i * 4 + (k + 1) % 4, i * 4 + 4 + (k + 1) % 4, i * 4 + 4 + k))
    mesh(vs, fs, mat("a0a4b0", "metal"), smooth=False)
    gnarl([(1.2, 0, -1.9), (0.2, 0, -2.7), (-1.0, 0, -3.8)], [0.42, 0.4, 0.5], mat("5a4230", "bark"), 3, 6, 2)
    for i in range(4):
        ring((0.9 - i * 0.35, 0, -2.1 - i * 0.3), 0.48, 0.12, mat(c["cloth"], "cloth"), rot=(0, 48, 0))
    for i in range(3):
        a = math.radians(20 + i * 45)
        rune((math.cos(a) * 2.72, -0.3, 0.4 + math.sin(a) * 2.72), 0.32, mat(c["glow"], "glow", glow=4), 1)
    tube([(-1.0, -0.1, -3.7), (-2.0, -0.1, -3.4), (-2.9, -0.1, -4.1)], [0.22, 0.3, 0.05], mat(c["cloth"], "cloth"))


def fireskull(t):
    c = TEAM[t]
    skull((0.3, 0, 0), 2.0, -8)
    for x, y in ((1.2, -1.75), (2.35, -1.2)):
        eye((x, y - 0.1, -0.1), 0.46, "ffb02a", 6)
    rnd = random.Random(9)
    for i in range(26):
        a = rnd.uniform(1.4, 4.9)
        d = Vector((math.cos(a), 0, math.sin(a)))
        p = Vector((0.2, rnd.uniform(-0.6, 1.4), 0.2)) + d * rnd.uniform(1.2, 1.9)
        L = rnd.uniform(1.6, 4.4) * (0.5 + 0.5 * max(0, -d.x))
        e = p + Vector((-L, 0, d.z * L * 0.35))
        col, k = rnd.choice((("e03a08", 1.0), ("ff5a08", 1.1), ("ff8a10", 1.3), (c["glow"], 1.2)))
        tube([tuple(p), tuple(p.lerp(e, 0.5) + Vector((0, 0, rnd.uniform(-.5, .5)))), tuple(e)], [0.62, 0.42, 0.03], mat(col, "glow", glow=k), res=3)
    ring((0.1, 0, 0.9), 2.0, 0.2, mat(IRON, "metal"), rot=(0, -10, 0))


def frostvial(t):
    c = TEAM[t]
    ice = mat("7ad8f0", "crystal")
    lathe((0, 0, -0.3), [(0.8, -2.3), (2.1, -1.9), (2.5, -0.5), (2.1, 0.9), (0.95, 1.7), (0.75, 2.9), (1.05, 3.1), (0.9, 3.3)], ice)
    ball((0, 0, -0.9), 1.9, mat("d0fbff", "glow", glow=1.1), (1, 1, 0.8))
    cyl((0, 0, 3.5), 0.72, 1.1, mat("8a6844", "wood"), 0.15, r2=0.85)
    ring((0, 0, 1.6), 0.98, 0.18, mat("a08a5c", "cloth"))
    box((0.1, -2.4, -0.6), (1.7, 0.12, 1.6), mat("d8caa6", "cloth"), 0.05, rot=(-4, 5, 0))
    rune((0.1, -2.55, -0.6), 0.52, mat(c["cloth"], "cloth"))
    rnd = random.Random(2)
    for i in range(13):
        a, z = rnd.uniform(-3.1, 0.1), rnd.uniform(-2.2, 0.4)
        d = (math.cos(a), math.sin(a) * 0.5, 0.35 + z * 0.3)
        if abs(math.cos(a)) > 0.35:
            cone((math.cos(a) * 2.0, math.sin(a) * 2.0, z), d, 0.36, rnd.uniform(1.0, 2.2), mat("bfeeff", "crystal"), 6)
    tube([(0.7, -0.6, 1.5), (1.4, -0.7, 0.7), (1.6, -0.7, -0.3)], [0.14, 0.18, 0.04], mat(c["cloth"], "cloth"))


def thorn(t):
    c = TEAM[t]
    m = mat("5a4434", "bark")
    fuse([ball((0, 0, 0), 0.85, m)], m, 0.08, 1, 0.2, 0.4)
    rnd = random.Random(3)
    for i in range(20):
        d = Vector((rnd.gauss(0, 1), rnd.gauss(-0.3, 1), rnd.gauss(0, 1))).normalized()
        cone(tuple(d * 0.7), d, 0.2, rnd.uniform(0.7, 1.05), mat("c0a884", "bone"), 7)
    for a in (-0.4, 0.45):
        ball((a, -0.86, 0.1 + a * 0.4), 0.22, mat(c["glow"], "glow", glow=4), seg=10)


def cauldron(t):
    """Котёл: ничей, кипит и через 9 секунд взрывается. Зелёное варево льётся через край."""
    k, br = mat("34323c", "metal"), mat("5cb82a", "glow", glow=1.1)
    lathe((0, 0, 0), [(1.4, -3.5), (3.0, -2.9), (3.95, -1.0), (3.9, 0.9), (3.1, 2.3), (3.0, 2.7), (3.7, 3.0), (3.6, 3.4), (2.9, 3.3), (2.7, 2.6), (0.5, 2.5)], k)
    ring((0, 0, 3.2), 3.45, 0.32, k)
    ball((0, 0, 2.9), 2.85, br, (1, 1, 0.22))
    rnd = random.Random(4)
    for i in range(12):
        a, r = rnd.uniform(0, 6.28), rnd.uniform(0, 2.2)
        ball((math.cos(a) * r, math.sin(a) * r, 3.35), rnd.uniform(0.3, 0.8), br, seg=14)
    for x, L in ((-1.9, 2.6), (0.3, 3.6), (2.3, 1.9)):
        y = -math.sqrt(max(0.1, 3.75 ** 2 - x * x))
        fuse([tube([(x, y + 0.2, 3.4), (x * 1.05, y - 0.35, 3.0), (x * 1.12, y - 0.42, 3.0 - L * 0.6), (x * 1.12, y - 0.3, 3.0 - L)], [0.5, 0.4, 0.28, 0.34], br), ball((x * 1.12, y - 0.3, 3.0 - L), 0.52, br, (1, 0.8, 1.25))], br, 0.09, 3)
    for s in (-1, 1):
        ring((s * 4.0, -0.6, 1.2), 0.9, 0.2, k, rot=(90, 0, s * 40))
        tube([(s * 2.0, -1.4, -3.0), (s * 2.6, -1.8, -4.0)], [0.55, 0.35], k)
    skull((-1.3, -3.7, -0.9), 0.95, 0)
    for i in range(10):
        a = math.radians(-172 + i * 18)
        ball((math.cos(a) * 3.15, math.sin(a) * 3.15, 2.2), 0.2, k, seg=8)
    bones((1.7, -2.2, 4.4), 3.4, 62, 0.22)
    gnarl([(-1.0, 0, 2.6), (-1.6, 0, 4.6), (-2.5, 0, 6.2)], [0.26, 0.24, 0.3], mat("8a6844", "wood"), 3, 4, 2)


def roller(t):
    """Каток старой мельницы: торец бревна с железными зубьями. Крутится под ногами."""
    iron = mat(IRON, "metal")
    cyl((0, 0, 0), 2.25, 2.4, mat("6a4e36", "bark"), 0.15, rot=(90, 0, 0), n=26)
    cyl((0, -1.25, 0), 2.0, 0.2, mat("9a7a54", "wood"), 0.05, rot=(90, 0, 0), n=26)
    for r in (0.7, 1.25, 1.7):
        ring((0, -1.36, 0), r, 0.05, mat("6a4e36", "wood"), rot=(90, 0, 0))
    ring((0, -1.0, 0), 2.28, 0.2, iron, rot=(90, 0, 0))
    cyl((0, -1.5, 0), 0.5, 0.6, iron, 0.08, rot=(90, 0, 0), n=6)
    for i in range(8):
        a = i * math.pi / 4
        cone((math.cos(a) * 2.2, -0.7, math.sin(a) * 2.2), (math.cos(a), 0, math.sin(a)), 0.3, 0.62, iron, 8)


forest.SHOTS = {
    "roller": (roller, 7, 24, 0, "a"),
    "crow": (lambda t: bird(t, False), 9, 26, 0.6, "ab"), "raven": (lambda t: bird(t, True), 14, 24, 1.6, "ab"), "bat": (bat, 19, 22, 1.6, "ab"), "toad": (toad, 13, 24, 0.2, "ab"),
    "golem": (golem, 21, 22, 2.0, "ab"), "ogre": (ogre, 24, 22, 2.4, "ab"), "mimic": (mimic, 14, 24, 0.6, "ab"), "boulder": (boulder, 8, 24, 0, "ab"), "mortar": (mortar, 13, 24, 1.2, "ab"),
    "ram": (ram, 23, 20, 1.2, "ab"), "hedge": (hedge, 18, 22, 1.4, "ab"), "sundew": (sundew, 16, 22, 1.0, "ab"), "bog": (bog, 29, 16, -0.8, "ab"), "puffcap": (puffcap, 14, 22, -1.6, "ab"),
    "idol": (idol, 14, 22, 1.8, "ab"), "horn": (horn, 17, 22, 0.8, "ab"), "sickle": (sickle, 11, 22, -0.4, "ab"), "fireskull": (fireskull, 13, 22, 0, "ab"), "frostvial": (frostvial, 10, 24, 0.6, "ab"),
    "thorn": (thorn, 5, 24, 0, "ab"), "cauldron": (cauldron, 14, 22, 1.2, "a"),
}
if __name__ == "__main__":
    forest.main()
