"""blender -b --factory-startup --python tools/blender/arena.py -- <папка> [bg ground front] [--px=1.0] [--samples=48]
Сумеречная поляна с избушкой. 1 единица = 20 единиц поля, трава на Z = 0, середина поля X = 0, ширина кадра 128.
bg: всё за полем боя, без того, что движется. life: движущиеся части фона (part), каждая отдельной картинкой, и размеры в json. ground: пласт земли с костями великана и кристаллами. front: трава перед ногами бойцов."""
import json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit
from kit import *  # noqa

W, D, UP = 128, 210, 12
VIEW = {"bg": (-2, 46, 16), "life": (-2, 46, 16), "ground": (-19, 1.6, 20), "front": (-1.4, 2.6, 20)}  # низ, верх, точек на единицу


def camera(sc, low, high, dof):
    cd = bpy.data.cameras.new("c")
    cd.sensor_width, cd.lens, cd.clip_end = 36, 36 * D / W, 2000
    cd.shift_y = ((low + high) / 2 - UP) / W
    if dof:
        cd.dof.use_dof, cd.dof.focus_distance, cd.dof.aperture_fstop = True, D + 30, 0.034
    co = bpy.data.objects.new("c", cd)
    co.location, co.rotation_euler = (0, -D, UP), (math.radians(90), 0, 0)
    bpy.context.collection.objects.link(co)
    sc.camera = co


def sun(az, el, k, col):
    ld = bpy.data.lights.new("s", "SUN")
    ld.energy, ld.color, ld.angle = k, col, math.radians(3)
    o = bpy.data.objects.new("s", ld)
    d = Vector((math.cos(math.radians(el)) * math.sin(math.radians(az)), math.cos(math.radians(el)) * math.cos(math.radians(az)), math.sin(math.radians(el))))
    o.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
    bpy.context.collection.objects.link(o)


MOON = (-13, 27)  # где луна в кадре поля боя


PARTS, SPOTS = {}, {}  # что в игре движется само: { имя: (предметы, ось) }, и места огней


class part:
    """Всё, что создано внутри with, снимается отдельно от фона и движется в игре. pivot: вокруг чего крутится."""
    def __init__(self, name, pivot):
        self.name, self.pivot = name, Vector(pivot)

    def __enter__(self):
        self.had = set(bpy.data.objects)

    def __exit__(self, *_):
        PARTS[self.name] = ([o for o in bpy.data.objects if o not in self.had and o.type != "LIGHT"], self.pivot)


def spot(name, *points):
    SPOTS.setdefault(name, []).extend(Vector(p) for p in points)


def screen(p, y=None):
    """Точка сцены -> место в единицах поля."""
    k = D / (D + p[1])
    return round(960 + p[0] * k * 20, 1), round((UP + (p[2] - UP) * k) * 20, 1)


def shoot_life(sc, low, high, out, only=""):
    """Каждая часть своим снимком: свет и туман сцены остаются, сама сцена камере не видна."""
    from bpy_extras.object_utils import world_to_camera_view
    r, info = sc.render, {"parts": {}, "spots": {k: [screen(p) for p in v] for k, v in SPOTS.items()}}
    r.film_transparent, r.image_settings.color_mode = True, "RGBA"
    sc.camera.data.dof.aperture_fstop *= 2.5  # края частей резче: размытый край в прозрачной картинке шумит
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    mine = {o.name for q in PARTS.values() for o in q[0]}
    for o in bpy.data.objects:
        if o.name not in mine and o.type != "LIGHT":
            o.visible_camera = False
    for name, (objs, pivot) in PARTS.items():
        px = [world_to_camera_view(sc, sc.camera, o.evaluated_get(dg).matrix_world @ Vector(c)) for o in objs for c in o.evaluated_get(dg).bound_box]
        x0, x1, y0, y1 = min(p.x for p in px) - 0.006, max(p.x for p in px) + 0.006, min(p.y for p in px) - 0.012, max(p.y for p in px) + 0.012
        x0, x1, y0, y1 = max(0, x0), min(1, x1), max(0, y0), min(1, y1)
        info["parts"][name] = {"box": [x0, y0, x1, y1], "pivot": screen(pivot)}
        if only and name not in only.split("+"):
            continue
        for q in PARTS.values():
            for o in q[0]:
                o.hide_render = q[0] is not objs
        r.use_border = r.use_crop_to_border = True
        r.border_min_x, r.border_max_x, r.border_min_y, r.border_max_y = x0, x1, y0, y1
        shoot(sc, "%s_%s.png" % (out, name))
        print("PART", name)
    r.use_border = r.use_crop_to_border = False
    json.dump(info, open(out + ".json", "w"))


def scene_bg(sc, low, high, build, out, what):
    """what: bg, life или оба через запятую; life:hut+legl снимает только названное."""
    PARTS.clear()
    SPOTS.clear()
    build()
    if "bg" in what:
        for q in PARTS.values():
            for o in q[0]:
                o.hide_render = True
        shoot(sc, out + "bg.png")
    if "life" in what:
        shoot_life(sc, low, high, out + "life", what["life"])


def far(x, z, y):
    """Точка кадра (x, z) на плоскости Y = 0 -> место на глубине y, которое видно там же."""
    k = (D + y) / D
    return x * k, UP + (z - UP) * k


def sky(ramp=("f2e2a8", "b9cfa4", "76a898", "44787a", "20404c"), moon=("fff0c0", "e8d49c", 27)):
    """Небо: от зарева у луны к холодной темноте по краям."""
    m = bpy.data.materials.new("sky")
    m.use_nodes = True
    N, K = m.node_tree.nodes, m.node_tree.links.new
    N.remove(N["Principled BSDF"])
    mx, mz = far(MOON[0], MOON[1], 620)
    ge, vm, rp, em, nz, ad, ml = (N.new("ShaderNode" + q) for q in ("NewGeometry", "VectorMath", "ValToRGB", "Emission", "TexNoise", "Math", "Math"))
    vm.operation, vm.inputs[1].default_value = "DISTANCE", (mx, 620, mz)
    K(ge.outputs["Position"], vm.inputs[0])
    nz.inputs["Scale"].default_value, nz.inputs["Detail"].default_value = 0.012, 6
    K(ge.outputs["Position"], nz.inputs["Vector"])
    ml.operation, ml.inputs[1].default_value = "MULTIPLY_ADD", 1 / 330
    K(vm.outputs["Value"], ml.inputs[0])
    ml.inputs[2].default_value = -0.2
    ad.operation = "MULTIPLY_ADD"
    ad.inputs[1].default_value = 0.4
    K(nz.outputs[0], ad.inputs[0])
    K(ml.outputs[0], ad.inputs[2])
    K(ad.outputs[0], rp.inputs[0])
    K(rp.outputs[0], em.inputs[0])
    K(em.outputs[0], N["Material Output"].inputs[0])
    e = rp.color_ramp.elements
    e[0].position, e[0].color = 0.04, (*rgb(ramp[0]), 1)
    e[1].position, e[1].color = 1.0, (*rgb(ramp[4]), 1)
    for p, c in ((0.16, ramp[1]), (0.34, ramp[2]), (0.6, ramp[3])):
        e.new(p).color = (*rgb(c), 1)
    mesh([(-420, 620, -60), (420, 620, -60), (420, 620, 300), (-420, 620, 300)], [(0, 1, 2, 3)], m, smooth=False)
    x, z = far(MOON[0], MOON[1], 600)
    if not moon:
        return
    r = moon[2]
    ball((x, 600, z), r, mat(moon[0], "glow", glow=1.9))
    for dx, dz, q in ((-9, 8, 6), (8, -4, 8), (-4, -13, 5), (13, 11, 4), (-16, -4, 3.4)):
        dx, dz, q = dx * r / 27, dz * r / 27, q * r / 27
        ball((x + dx, 600 - math.sqrt(r * r - dx * dx - dz * dz) + q * 0.3, z + dz), q, mat(moon[1], "glow", glow=1.4), (1, 0.4, 1))


def tree(x, y, h, r, seed, bark="5a4a3c", side=0, moss=60, leafy=0, strands=5):
    """Корявое старое дерево: перекрученный ствол, голые сучья, бороды мха. side: куда тянутся ветки."""
    rnd = random.Random(seed)
    b = mat(bark, "bark", moss="54702e", scale=0.4)
    ph, sw = rnd.uniform(0, 6.28), rnd.uniform(0.05, 0.09) * h
    P = lambda t: Vector((x + sw * (math.sin(t * 5 + ph) - math.sin(ph)), y + sw * 0.4 * math.sin(t * 4 + ph), h * t))
    ts = (-0.02, 0.05, 0.14, 0.26, 0.4, 0.56, 0.74, 0.95)
    gnarl([tuple(P(t)) for t in ts], [r * q for q in (1.7, 1.25, 1.0, 0.9, 0.8, 0.66, 0.45, 0.14)], b, strands, rnd.choice((-1, 1)) * rnd.uniform(4, 7), seed, 6)
    for i in range(8):
        a = math.radians(-175 + 24 * i + rnd.uniform(-8, 8))
        L = rnd.uniform(2.2, 3.6)
        c, s = math.cos(a), math.sin(a)
        tube([(x + c * r * 0.5, y + s * r * 0.5, r * 1.9), (x + c * r * 1.4, y + s * r * 1.3, r * 0.75), (x + c * r * L * 0.75, y + s * r * 2, r * 0.36), (x + c * r * L, y + s * r * 2.3, -r * 0.2)], [r * 0.5, r * 0.42, r * 0.28, r * 0.05], b)
    tips = []

    def limb(p, d, L, rr, deep):
        q = [Vector(p)]
        for i in range(4):
            d = (d + Vector((rnd.uniform(-.45, .45), rnd.uniform(-.3, .3), rnd.uniform(-.3, .42)))).normalized()
            q.append(q[-1] + d * L / 4)
        tube([tuple(v) for v in q], [rr, rr * 0.8, rr * 0.6, rr * 0.4, rr * 0.08], b, res=4)
        tips.extend(q[2:])
        if deep:
            for i in (1, 2, 3):
                limb(q[i], (d + Vector((rnd.uniform(-1, 1), rnd.uniform(-.5, .5), rnd.uniform(-.2, .9)))).normalized(), L * rnd.uniform(0.45, 0.65), rr * (0.75 - i * 0.13), deep - 1)
    for i in range(7):
        t = 0.36 + 0.09 * i
        s = side if side and rnd.random() < 0.75 else (-1 if i % 2 else 1)
        limb(P(t), Vector((s, rnd.uniform(-.3, .2), rnd.uniform(0.1, 0.6))).normalized(), h * rnd.uniform(0.26, 0.4), r * (0.55 - 0.045 * i), 2)
    # бороды мха с веток
    V, F, C = [], [], []
    for _ in range(moss * 9):
        p = rnd.choice(tips) + Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), 0)) * r * 0.25
        L, w, j, k = h * rnd.uniform(0.02, 0.085), h * 0.0022, len(V), rnd.uniform(0.6, 1.2)
        V += [(p.x - w, p.y, p.z), (p.x + w, p.y, p.z), (p.x + rnd.uniform(-w, w) * 2, p.y, p.z - L)]
        F.append((j, j + 1, j + 2))
        C += [(k, k, k * 0.8)] * 2 + [(k * 0.6, k * 0.7, k * 0.6)]
    mesh(V, F, mat("6f8450", "leaf"), cols=C, smooth=False)
    if leafy:
        leaves([(p.x, p.y, p.z, h * rnd.uniform(0.03, 0.065)) for p in rnd.sample(tips, min(len(tips), 70))], leafy, h * 0.011, mat("4a6e38", "leaf"), seed, tone=(0.4, 1.2))


def fungus(x, y, z, r, c, n=4):
    for i in range(n):
        k = 1 - i * 0.2
        ball((x + (i % 2) * r * 0.5, y, z + i * r * 0.9), r * k, mat(c, "glow", glow=0.8), (1, 0.8, 0.22), rot=(9, 0, 0), seg=16)


def stone(x, y, h, w, seed, a=0, glow="4fe0c0"):
    """Стоячий камень с рунами."""
    rnd = random.Random(seed)
    m = mat("7c7a88", "stone", moss="5d7a34", scale=0.7)
    o = [fuse([box((x, y, h * 0.42), (w, w * 0.6, h), m, 0.5), box((x + w * 0.12, y, h * 0.75), (w * 0.72, w * 0.5, h * 0.6), m, 0.5)], m, w * 0.07, 3, w * 0.28, w * 0.5)]
    g = mat(glow, "glow", glow=2.2)
    for i in range(3):
        z, s, yy = h * (0.3 + i * 0.22), w * 0.17, y - w * 0.42
        for p, q in (((0, -1), (0, 1)), ((0, rnd.uniform(0.2, 1)), (rnd.choice((-1, 1)) * 0.7, rnd.uniform(-0.4, 0.6))), ((0, rnd.uniform(-1, 0)), (rnd.choice((-1, 1)) * 0.7, rnd.uniform(-0.6, 0.4)))):
            o.append(tube([(x + p[0] * s, yy, z + p[1] * s), (x + (p[0] + q[0]) * s / 2, yy, z + (p[1] + q[1]) * s / 2), (x + q[0] * s, yy, z + q[1] * s)], w * 0.028, g, res=2))
    turn(o, (x, y, 0), a)


def bush(x, y, r, c, seed, n=900):
    rnd = random.Random(seed)
    leaves([(x + rnd.uniform(-1, 1) * r, y + rnd.uniform(-0.4, 0.4) * r, r * rnd.uniform(0.1, 0.5), r * rnd.uniform(0.4, 0.75)) for _ in range(5)], n, 0.5, mat(c, "leaf"), seed, tone=(0.35, 1.15))


def fern(x, y, s, seed, c="5f8a3c"):
    rnd = random.Random(seed)
    V, F, C = [], [], []
    for i in range(9):
        a, L = rnd.uniform(-3.0, 0.2) if i % 3 else rnd.uniform(0, 3.1), s * rnd.uniform(0.7, 1.2)
        d = Vector((math.cos(a), math.sin(a) * 0.6, 0))
        for k in range(14):
            t = (k + 1) / 15
            p = Vector((x, y, 0)) + d * L * t + Vector((0, 0, L * (1.5 * t - 1.35 * t * t)))
            w, side = L * 0.24 * math.sin(math.pi * min(1, t * 0.9 + 0.12)), Vector((-d.y, d.x, 0))
            for q in (-1, 1):
                j, e = len(V), rnd.uniform(0.7, 1.2) * (0.6 + 0.6 * t)
                V += [tuple(p), tuple(p + d * L * 0.06), tuple(p + side * q * w + d * L * 0.05 - Vector((0, 0, w * 0.3)))]
                F.append((j, j + 1, j + 2))
                C += [(e * 0.7, e * 0.7, e * 0.7), (e * 0.7, e * 0.7, e * 0.7), (e, e, e * 0.8)]
    mesh(V, F, mat(c, "leaf"), cols=C, smooth=False)


def hut(x, y, s):
    """Избушка на курьих ножках: чёрные брёвна, мшистая крыша, череп под коньком."""
    n = set(bpy.data.objects)
    w, dw = mat("6a5140", "wood"), mat("4a3628", "wood")
    for i in range(6):
        for yy in (-4.6, 4.6):
            cyl(((i % 2) * 0.3, yy, 9.6 + i * 1.32), 0.74, 12.6 + (i % 3) * 0.5, w, 0.1, rot=(0, 90, 0), n=18)
        for xx in (-5.2, 5.2):
            cyl((xx, 0, 10.1 + i * 1.32), 0.74, 11.4, w, 0.1, rot=(90, 0, 0), n=18)
    box((0, 0, 13), (10.4, 9, 7.4), dw, 0)
    box((0, 0, 8.5), (13.8, 12, 0.9), dw, 0.2)
    top = 25.5
    T = Bricks(7)
    for sgn in (-1, 1):
        sl = Vector((sgn * 0.62, 0, -0.785)).normalized()
        nr = Vector((sgn * 0.785, 0, 0.62)).normalized()
        q = box((sgn * 3.7, 0, 20.9), (11.6, 13.6, 0.7), dw, 0.1)
        q.rotation_euler = (0, sgn * math.radians(51.7), 0)
        for row in range(9):
            for i in range(17):
                if T.rnd.random() < 0.04:
                    continue
                p = Vector((0, -7.0 + i * 0.87 + T.rnd.uniform(-.1, .1), top - 0.2)) + sl * (0.5 + row * 1.32) + nr * (0.75 - 0.02 * row)
                e = (sl + nr * 0.1 + Vector((0, T.rnd.uniform(-.08, .08), 0))).normalized()
                T.add(p, Y_, e.cross(Y_), e, (0.8, 0.22, 1.9), (0.55, 1.3), 0.85)
        for yy in (-7.2, 7.2):  # резные причелины, скрещены над коньком
            q = box((sgn * 3.3, yy, top - 4.4), (0.5, 0.5, 14.2), w, 0.1)
            q.rotation_euler = (0, -sgn * math.radians(38.3), 0)
    T.build(mat("6a6a58", "wood", moss="5d7a34", vc=True), 0.05, 0.08)
    mesh([(-6.6, -5.0, 17), (6.6, -5.0, 17), (0, -5.0, 25)], [(0, 1, 2)], dw, smooth=False)
    fire = mat("ff9a2a", "glow", glow=3)
    box((0, -5.45, 13.1), (4.4, 0.7, 4.6), dw, 0.15)
    box((0, -5.7, 13.1), (3.5, 0.5, 3.7), fire, 0)
    for a in ((3.6, 0.3), (0.3, 3.8)):
        box((0, -6.0, 13.1), (a[0], 0.3, a[1]), dw, 0.04)
    for sgn in (-1, 1):
        box((sgn * 3.6, -5.9, 13.0), (1.9, 0.35, 4.5), mat("5a4a3a", "wood"), 0.1, rot=(0, sgn * 3, sgn * 24))
    box((0, -5.3, 19.6), (1.5, 0.5, 1.7), fire, 0.1, rot=(0, 45, 0))
    ball((0, -7.6, 23.6), 0.95, mat("d8caa6", "bone"), (0.9, 1, 1))
    tube([(4.6, 1, 19), (5.2, 1, 24), (4.5, 1, 28)], [1.2, 1.05, 1.25], mat("6c6874", "stone", moss="5d7a34"))
    leg = mat("8a6a3c", "bark")
    body, legs = [q for q in bpy.data.objects if q not in n], []
    for sgn in (-1, 1):
        lx, was = sgn * 3.2, set(bpy.data.objects)
        leaves([(lx, 0, 7.4, 1.9)], 260, 0.8, mat("5a4030", "leaf"), 4)
        gnarl([(lx, 0, 7), (lx + 1.3 * sgn, -0.4, 4.6), (lx + 0.6 * sgn, -0.4, 3.0), (lx - 0.1 * sgn, -0.4, 0.9)], [1.0, 0.75, 0.62, 0.75], leg, 3, 5, 2)
        for a in (-155, -92, -28, 85):
            q = math.radians(a)
            tube([(lx, -0.4, 0.9), (lx + math.cos(q) * 1.7, -0.4 + math.sin(q) * 1.7, 0.95), (lx + math.cos(q) * 3.3, -0.4 + math.sin(q) * 3.3, 0.25), (lx + math.cos(q) * 4.2, -0.4 + math.sin(q) * 4.2, -0.1)], [0.62, 0.5, 0.34, 0.03], leg)
        legs.append([q for q in bpy.data.objects if q not in was])
    o = [q for q in bpy.data.objects if q not in n]
    M_ = Matrix.Translation((x, y, 0)) @ Matrix.Rotation(math.radians(-20), 4, "Z") @ Matrix.Rotation(math.radians(4), 4, "Y") @ Matrix.Scale(s, 4)
    bpy.context.view_layer.update()
    for q in o:
        q.matrix_world = M_ @ q.matrix_world
    PARTS["hutb"], PARTS["hut"], PARTS["hutf"] = (legs[1], M_ @ Vector((3.2, 0, 7.6))), (body, M_ @ Vector((0, 0, 7.6))), (legs[0], M_ @ Vector((-3.2, 0, 7.6)))
    spot("window", M_ @ Vector((0, -6, 13.1)), M_ @ Vector((0, -6, 19.6)))
    spot("chimney", M_ @ Vector((4.5, 1, 28)))
    ld = bpy.data.lights.new("fire", "POINT")
    ld.energy, ld.color, ld.shadow_soft_size = 26000, (1, 0.55, 0.2), 2
    lo = bpy.data.objects.new("fire", ld)
    lo.location = (x - 3, y - 14 * s, 11 * s)
    bpy.context.collection.objects.link(lo)


Y_ = Vector((0, 1, 0))


def yaga(x, y, z):
    """Баба-яга в ступе с метлой, летит вправо."""
    with part("yaga", (x, y, z + 4)):
        n = set(bpy.data.objects)
        w, c, sk = mat("5a4434", "wood"), mat("4a3a5a", "cloth"), mat("8a8a68", "skin")
        lathe((0, 0, 0), [(1.4, 0), (1.9, 0.3), (1.8, 1.0), (2.2, 2.6), (2.7, 4.6), (2.35, 4.8)], w)
        for h, r in ((1.0, 1.95), (3.9, 2.62)):
            ring((0, 0, h), r, 0.16, mat("5e5856", "metal"))
        cloak((0.2, 0, 0), [(0.5, 9.0), (1.2, 8.2), (1.75, 6.6), (2.1, 4.6)], c, seed=3, bend=lambda h: 0.16 * (h - 4.6))
        ball((1.5, 0, 9.5), 1.15, sk, (1, 0.9, 1.05))
        ball((1.15, 0.1, 9.85), 1.32, mat("8a3a3a", "cloth"), (1, 1, 1))
        cyl((2.95, 0, 9.35), 0.34, 1.7, sk, 0.05, rot=(0, 98, 0), r2=0.06, n=14)
        for i in range(7):
            tube([(0.6, -0.5 + i * 0.16, 9.3), (-0.6, -0.5 + i * 0.16, 8.8 - i * 0.12), (-2.0 - i * 0.12, -0.5 + i * 0.16, 9.0 - i * 0.3)], [0.13, 0.1, 0.02], mat("b8b8b0", "leaf"), res=2)
        tube([(0.6, -1.5, 7.6), (1.6, -2.3, 6.3), (0.4, -2.6, 5.4)], [0.55, 0.45, 0.3], c)
        tube([(4.4, -2.7, 8.4), (0, -2.7, 5.1), (-4.0, -2.7, 2.1)], 0.2, w)
        for i in range(40):
            a, b = random.Random(i).uniform(-1, 1), random.Random(i + 99).uniform(-1, 1)
            tube([(-3.6, -2.7, 2.4), (-5.2 + a * 0.4, -2.7 + b * 0.5, 1.2 - a * 0.5), (-7.4 + a, -2.7 + b, -0.3 - a * 1.4)], [0.12, 0.1, 0.03], mat("7a6238", "leaf"), res=2)
        T = Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(9), 4, "Y")
        bpy.context.view_layer.update()
        for o in [q for q in bpy.data.objects if q not in n]:
            o.matrix_world = T @ o.matrix_world


def back():
    sky()  # небо и луна без тумана, он ложится только на лес
    kit.MATS.clear()
    kit.FOG = ("7fa89a", D + 12, D + 300, 0.95)
    rnd = random.Random(2)
    # даль: бледные стволы в тумане
    for i, x in enumerate((-176, -138, -104, -66, 88, 112, 144, 178)):
        tree(x + rnd.uniform(-6, 6), 170 + rnd.uniform(-20, 60), rnd.uniform(120, 160), rnd.uniform(5, 8), 20 + i, moss=20, strands=3)
    # великаны по краям обрамляют поле, ветви тянутся к середине
    tree(-74, 58, 92, 8.0, 41, side=1, moss=90, leafy=5200)
    tree(-50, 100, 104, 5.4, 44, side=-1, moss=60, leafy=2600)
    tree(80, 54, 90, 8.4, 47, side=-1, moss=90, leafy=5200)
    tree(58, 104, 108, 5.6, 43, side=1, moss=60, leafy=2600)
    for x, y, z, r, c in ((-66.5, 47.5, 17, 1.7, "3fd8b0"), (-69, 47, 29, 1.3, "3fd8b0"), (72.5, 43, 13, 1.8, "3fd8b0"), (70.5, 43, 25, 1.4, "3fd8b0"), (-46, 93, 20, 1.5, "3fd8b0")):
        fungus(x, y, z, r, c)
    hut(28, 84, 1.06)
    for x, y, h, w, sd, a in ((-20, 66, 15, 5.4, 1, -5), (-10, 74, 11, 4.4, 2, 6), (-29, 72, 10, 4.2, 3, -12), (47, 60, 9.5, 4.2, 5, 10)):
        stone(x, y, h, w, sd, a)
        spot("rune", (x, y - w * 0.4, h * 0.52))
    yaga(-6, 30, 26)
    for p, r, h, c in (((-46, 44, 0), 2.6, 7.6, "49c8c0"), ((-49.5, 42, 0), 1.8, 5.0, "49c8c0"), ((-43, 41, 0), 1.3, 3.4, "49c8c0"), ((3, 58, 0), 2.0, 5.2, "a878e8"), ((6.4, 56, 0), 1.4, 3.4, "a878e8"), ((55, 42, 0), 2.6, 7.0, "a878e8"), ((58.6, 40, 0), 1.7, 4.4, "a878e8"), ((51.6, 39, 0), 1.2, 3.0, "a878e8")):
        shroom(p, r, h, c, stem="a8a890", dots="e8fff0", tilt=rnd.uniform(-10, 10), seed=int(r * 10), n=8, lean=rnd.uniform(-.12, .12), glow=True)
    g = mat("3c5230", "dirt", scale=0.3)
    n, m = 60, 40
    vs = [(-300 + 600 * i / n, 5 + 380 * (j / m) ** 2, 0.7 * math.sin(i * 0.7) * math.cos(j * 0.9) * min(1, j / 6)) for j in range(m + 1) for i in range(n + 1)]
    mesh(vs, [(j * (n + 1) + i, j * (n + 1) + i + 1, (j + 1) * (n + 1) + i + 1, (j + 1) * (n + 1) + i) for j in range(m) for i in range(n)], g)
    grass(-74, 74, 5, 30, 14000, 1.7, mat("5a7c38", "leaf"), 5, w=0.13, lean=0.8)
    grass(-100, 100, 30, 100, 12000, 2.6, mat("56783c", "leaf"), 6, w=0.25, lean=0.8)
    for i in range(16):
        x = -68 + i * 9 + rnd.uniform(-2.5, 2.5)
        bush(x, rnd.uniform(24, 40), rnd.uniform(2.0, 4.0) * (0.7 if abs(x) < 26 else 1.3), rnd.choice(("3e5f34", "4a6a34", "35543a")), 80 + i)
    for i in range(26):
        fern(rnd.uniform(-68, 68), rnd.uniform(9, 26), rnd.uniform(1.8, 3.6), 120 + i)
    for i in range(46):  # светящиеся цветы в траве
        x, y = rnd.uniform(-66, 66), rnd.uniform(8, 34)
        ball((x, y, rnd.uniform(1.0, 2.0)), rnd.uniform(0.14, 0.26), mat(rnd.choice(("7fe8ff", "c8a0ff", "ffe08a")), "glow", glow=2.4), seg=10)


def ground():
    rnd = random.Random(9)
    n, m, vs = 260, 40, []
    for j in range(m + 1):
        for i in range(n + 1):
            x, z = -67 + 134 * i / n, 0.0 - 20 * j / m
            vs.append((x, -3.4 + 0.6 * math.sin(x * 0.9 + z * 0.5) * math.sin(z * 0.8 + x * 0.3) + rnd.uniform(-0.16, 0.16), z))
    mesh(vs, [(j * (n + 1) + i, (j + 1) * (n + 1) + i, (j + 1) * (n + 1) + i + 1, j * (n + 1) + i + 1) for j in range(m) for i in range(n)], mat("5e4634", "dirt", scale=0.7))
    st = [mat(c, "stone", scale=0.8) for c in ("77706e", "625e6c", "857a6a")]
    for i in range(130):
        x, z = rnd.uniform(-66, 66), -rnd.uniform(2.2, 19)
        r = rnd.uniform(0.3, 0.95) * (1 + -z * 0.07)
        k = rnd.choice(st)
        q = ball((x, -3.2, z), r, k, (rnd.uniform(1, 1.7), 0.7, rnd.uniform(0.6, 0.95)), rot=(0, rnd.uniform(-35, 35), 0), seg=16)
        d = q.modifiers.new("d", "DISPLACE")
        t = bpy.data.textures.new("n", "VORONOI")
        t.noise_scale = 0.9 * r
        d.texture, d.strength, d.texture_coords = t, r * 0.5, "GLOBAL"
    mesh([(-67, -4.0, 0), (67, -4.0, 0), (67, 8, 0), (-67, 8, 0)], [(0, 1, 2, 3)], mat("3c5230", "dirt", scale=0.4), smooth=False)
    V, F, C = [], [], []
    for i in range(6500):  # свисающий дёрн
        x = rnd.uniform(-67, 67)
        L = max(0.3, rnd.uniform(0.5, 1.5) * (0.95 + 0.6 * math.sin(x * 0.55) + 0.4 * math.sin(x * 1.7 + 1)))
        j, y, k = len(V), -4.0 - rnd.uniform(0, 0.5), rnd.uniform(0.7, 1.25)
        V += [(x - 0.13, y, 0.12), (x + 0.13, y, 0.12), (x + rnd.uniform(-.35, .35), y - 0.15, -L)]
        F.append((j, j + 1, j + 2))
        C += [(k, k, 0.8 * k)] * 2 + [(0.4 * k, 0.5 * k, 0.5 * k)]
    mesh(V, F, mat("54763a", "leaf"), cols=C, smooth=False)
    b = mat("5a4230", "bark")
    for i in range(34):
        x, L, s = rnd.uniform(-65, 65), rnd.uniform(3, 13), rnd.choice((-1, 1))
        k = 1 + (L > 9) * 0.9
        q = [(x, -3.8, 0.2), (x + s * rnd.uniform(0, 1.5), -4.2, -L * 0.3), (x + s * rnd.uniform(0, 3.5), -4.1, -L * 0.65), (x + s * rnd.uniform(1, 7), -3.7, -L)]
        tube(q, [0.42 * k, 0.32 * k, 0.2 * k, 0.03], b)
        for _ in range(2):
            p = Vector(q[1]).lerp(Vector(q[2]), rnd.random())
            tube([tuple(p), (p.x + rnd.uniform(-1.5, 1.5), -4.0, p.z - 1), (p.x + rnd.uniform(-3, 3), -3.8, p.z - 2.4)], [0.17 * k, 0.1 * k, 0.02], b, res=3)
    # слева: рёбра и череп великана
    bone = mat("c4b690", "bone")
    for i in range(6):
        x, h = -57 + i * 3.7, (6.6, 8.0, 8.6, 8.2, 7.0, 5.4)[i]
        tube([(x, -4.0, -15.6), (x - 1.9, -5.0, -15.0 + h * 0.4), (x - 1.3, -5.0, -15.2 + h * 0.85), (x + 1.2, -4.6, -15.0 + h), (x + 2.6, -4.0, -15.4 + h * 0.94)], [0.62, 0.56, 0.5, 0.36, 0.1], bone)
    for i in range(12):
        fuse([ball((-59 + i * 2.05, -4.3, -15.8 + 0.12 * math.sin(i)), 1.0, bone, (0.9, 0.8, 0.95)), ball((-59 + i * 2.05, -4.5, -16.9), 0.5, bone, (0.7, 0.7, 1.4))], bone, 0.16, 2, 0.12, 0.4)
    sx, sz = -30.5, -13.6
    fuse([ball((sx, -4.2, sz), 3.5, bone, (1.1, 0.7, 0.95)), ball((sx + 2.4, -4.6, sz - 1.8), 2.0, bone, (1.2, 0.7, 0.8)), ball((sx + 0.6, -5.6, sz + 0.6), 1.7, bone, (1.3, 0.6, 0.6))], bone, 0.22, 4, 0.2, 0.7)
    for dx, dz, r in ((0.4, -0.35, 0.95), (3.1, -0.5, 0.72)):
        ball((sx + dx, -6.2 + (dx > 1) * 0.35, sz + dz), r, mat("0a0810"), (1, 0.7, 1.05))
        ball((sx + dx, -6.8 + (dx > 1) * 0.35, sz + dz), 0.17, mat("4fe0c0", "glow", glow=4), seg=10)
    ball((sx + 2.3, -6.0, sz - 1.7), 0.42, mat("0a0810"), (0.8, 0.6, 1.3))
    for i in range(6):
        box((sx + 0.7 + i * 0.62, -5.7 + i * 0.1, sz - 3.35 + 0.05 * i), (0.5, 0.5, 0.95), bone, 0.12, rot=(0, rnd.uniform(-8, 8), 0))
    # справа: кристаллы
    cr = mat("38b8c8", "crystal")
    for x, z, h, r, a in ((43, -15, 7.0, 1.0, -16), (45.6, -15, 9.4, 1.35, 3), (48.4, -15, 6.2, 1.05, 21), (40.6, -15.4, 4.2, 0.7, -36), (50.8, -15.4, 3.8, 0.7, 40), (44.6, -15.6, 4.0, 0.6, -6), (47.2, -15.6, 4.6, 0.7, 11), (57, -9, 2.6, 0.5, -20), (58.2, -9.2, 3.4, 0.6, 8)):
        q = [cyl((x, -4.8, z + h * 0.4), r * 0.8, h, cr, 0.05, n=6, r2=r), cyl((x, -4.8, z + h * 0.9 + r * 0.7), r, r * 1.5, cr, 0.03, r2=0.02, n=6)]
        for o in q:
            for p in o.data.polygons:
                p.use_smooth = False
        turn(q, (x, -4.8, z), a)
    ld = bpy.data.lights.new("c", "POINT")
    ld.energy, ld.color, ld.shadow_soft_size = 1500, (0.3, 0.95, 1), 1.5
    lo = bpy.data.objects.new("c", ld)
    lo.location = (46, -9, -10)
    bpy.context.collection.objects.link(lo)
    # ржавый меч в земле
    o = [box((17, -4.5, -8), (0.9, 0.22, 7.6), mat("7a6a5c", "metal"), 0.08), box((17, -4.5, -4.0), (3.0, 0.5, 0.5), mat("8a6a3a", "metal"), 0.1), cyl((17, -4.5, -2.9), 0.26, 1.9, mat("553b28", "wood"), 0.03), ball((17, -4.5, -1.8), 0.42, mat("8a6a3a", "metal"), seg=12)]
    turn(o, (17, -4.5, -8), 24)
    for x, z, r, c in ((-9, -4.4, 0.7, "49c8c0"), (-7.8, -4.8, 0.45, "49c8c0"), (30, -5.2, 0.7, "a878e8"), (31.2, -5.6, 0.45, "a878e8"), (-63, -4.6, 0.6, "a878e8")):
        shroom((x, -4.4, z), r, r * 1.5, c, stem="a8a890", dots="e8fff0", tilt=8, seed=int(x) + 90, n=4, glow=True)
    grass(-67, 67, -3.6, 1.0, 10000, 1.15, mat("5f8438", "leaf"), 7, w=0.09, lean=0.8)


def front():
    grass(-67, 67, -4.3, -3.5, 5600, 1.05, mat("6b9240", "leaf"), 11, z=lambda x, y: -0.35 + 0.22 * math.sin(x * 0.8) + 0.15 * math.sin(x * 2.1), w=0.095, lean=0.9)
    rnd = random.Random(12)
    for i in range(16):
        x = rnd.uniform(-64, 64)
        tube([(x, -4.2, -0.4), (x + 0.1, -4.2, 1.0)], 0.045, mat("4a6a30"))
        ball((x + 0.1, -4.3, 1.15), 0.2, mat(rnd.choice(("7fe8ff", "c8a0ff", "ffe08a")), "glow", glow=2.2), (1, 1, 0.75), seg=12)


def main():
    a = sys.argv[sys.argv.index("--") + 1:]
    opt = {q[2:].split("=")[0]: (q.split("=") + ["1"])[1] for q in a if q.startswith("--")}
    a = [q for q in a if not q.startswith("--")]
    k = float(opt.get("px", 1))
    for name in a[1:] or list(VIEW):
        low, high, px = VIEW[name.partition(":")[0]]
        clear()
        kit.MATS.clear()
        kit.FOG = None
        name, _, only = name.partition(":")
        sc = setup(int(W * px * k), int((high - low) * px * k), int(opt.get("samples", 48)), name not in ("bg", "life"))
        camera(sc, low, high, name in ("bg", "life"))
        if name in ("bg", "life"):
            world("5f8294", 0.8)
            sun(12, 30, 5.0, (1, 0.93, 0.68))
            sun(-150, 40, 1.3, (0.75, 0.88, 1))
        else:
            world("5a6c94", 0.75)
            sun(-150, 44, 2.6, (1, 0.92, 0.8))
            sun(18, 30, 3.0, (0.75, 0.95, 0.9))
        if name in ("bg", "life"):
            scene_bg(sc, low, high, back, "%s/" % a[0], {"bg": "", "life": ""} if name == "bg" else {"life": only})
        else:
            {"ground": ground, "front": front}[name]()
            shoot(sc, "%s/%s.png" % (a[0], name))
        print("DONE", name)


if __name__ == "__main__":
    main()
