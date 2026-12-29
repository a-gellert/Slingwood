"""Набор для сказочных моделей: формы, материалы и съёмка в Cycles без окна.
Ось X вправо (боец смотрит вправо), Z вверх, Y от зрителя. У бойцов единица = 10 единиц поля, начало координат в середине круга из физики."""
import math, os, random
import bpy
from mathutils import Matrix, Vector

THREADS = int(os.environ.get("BL_THREADS", "11"))
MATS = {}
FOG = None  # (цвет, где начинается, где полный, сила): воздух между камерой и дальними предметами


def rgb(h):
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in c)


# шероховатость, металл, лак, просвет, самый тёмный тон узора, рельеф, масштаб узора, потёртость кромок
KINDS = {
    "wood": (0.72, 0, 0, 0, 0.42, 0.55, (2.2, 2.2, 0.28), 0.55), "bark": (0.9, 0, 0, 0, 0.35, 1.0, (1.8, 1.8, 0.45), 0.3), "stone": (0.88, 0, 0, 0, 0.55, 0.75, (0.8, 0.8, 0.8), 0.4),
    "cloth": (0.95, 0, 0, 0, 0.7, 0.4, (1.2, 1.2, 0.6), 0.15), "skin": (0.6, 0, 0, 0.25, 0.7, 0.25, (1.6, 1.6, 1.6), 0), "slime": (0.4, 0, 0.22, 0.3, 0.22, 0.3, (0.7, 0.7, 0.35), 0),
    "cap": (0.5, 0, 0.15, 0.3, 0.5, 0.2, (0.9, 0.9, 0.9), 0), "stem": (0.75, 0, 0, 0.3, 0.6, 0.35, (2.6, 2.6, 0.3), 0), "metal": (0.48, 0.85, 0, 0, 0.45, 0.35, (1.6, 1.6, 1.6), 0.8),
    "bone": (0.65, 0, 0, 0.2, 0.62, 0.3, (1.4, 1.4, 0.7), 0.2), "plain": (0.6, 0, 0, 0, 1, 0, (1, 1, 1), 0), "leaf": (0.7, 0, 0, 0.15, 1, 0, (1, 1, 1), 0), "dirt": (1.0, 0, 0, 0, 0.45, 1.0, (0.6, 0.6, 0.6), 0),
    "glow": (0.5, 0, 0, 0, 1, 0, (1, 1, 1), 0), "crystal": (0.12, 0, 0.8, 0.2, 0.35, 0.1, (0.5, 0.5, 0.5), 0.6),
}


def mat(color, kind="plain", moss=None, glow=3.0, scale=1.0, vc=False):
    """Краска двух масштабов, грязь в щелях, потёртые кромки. moss: мох на всём, что смотрит вверх. vc: умножить на цвет вершин."""
    key = (color, kind, moss, glow, scale, vc)
    if key in MATS:
        return MATS[key]
    rough, metal, coat, sss, dark, bumpk, sc, wear = KINDS[kind]
    m = bpy.data.materials.new("%s_%s" % (color, kind))
    m.use_nodes = True
    nt = m.node_tree
    N, K = nt.nodes, nt.links.new
    b = N["Principled BSDF"]
    c = rgb(color)

    def node(t, **kw):
        n = N.new("ShaderNode" + t)
        for k, v in kw.items():
            setattr(n, k, v)
        return n

    def rng(src, a, z, lo=0.0, hi=1.0):
        n = node("MapRange")
        n.inputs[1].default_value, n.inputs[2].default_value, n.inputs[3].default_value, n.inputs[4].default_value = a, z, lo, hi
        K(src, n.inputs[0])
        return n.outputs[0]

    def mix(f, x, y, how="MIX"):
        n = node("Mix", data_type="RGBA", blend_type=how)
        for i, q in ((0, f), (6, x), (7, y)):
            if isinstance(q, (int, float)):
                n.inputs[i].default_value = q
            elif isinstance(q, tuple):
                n.inputs[i].default_value = (*q[:3], 1)
            else:
                K(q, n.inputs[i])
        return n.outputs[2]

    b.inputs["Base Color"].default_value = (*c, 1)
    b.inputs["Roughness"].default_value, b.inputs["Metallic"].default_value, b.inputs["Coat Weight"].default_value = rough, metal, coat
    b.inputs["Coat Roughness"].default_value = 0.18
    if sss:
        b.inputs["Subsurface Weight"].default_value = sss
        b.inputs["Subsurface Radius"].default_value = tuple(0.3 + 0.9 * q for q in c)
        b.inputs["Subsurface Scale"].default_value = 0.5
    if kind == "glow":
        b.inputs["Emission Color"].default_value, b.inputs["Emission Strength"].default_value = (*c, 1), glow
    else:
        col = c
        if dark < 1:
            co, mp, t1, t2, ob = node("TexCoord"), node("Mapping"), node("TexNoise"), node("TexNoise"), node("ObjectInfo")
            mp.inputs["Scale"].default_value = tuple(q * scale for q in sc)
            sh = node("VectorMath", operation="SCALE")
            sh.inputs[0].default_value = (37, 61, 17)
            K(ob.outputs["Random"], sh.inputs["Scale"])
            K(sh.outputs[0], mp.inputs["Location"])
            K(co.outputs["Object"], mp.inputs[0])
            for t, k, d in ((t1, 1.3, 4), (t2, 6.5, 6)):
                t.inputs["Scale"].default_value, t.inputs["Detail"].default_value, t.inputs["Distortion"].default_value = k, d, 0.7 if kind in ("wood", "bark") else 0.15
                K(mp.outputs[0], t.inputs["Vector"])
            ad = node("Math", operation="ADD")
            K(rng(t1.outputs[0], 0.3, 0.7, 0, 0.5), ad.inputs[0])
            K(rng(t2.outputs[0], 0.32, 0.68, 0, 0.5), ad.inputs[1])
            col = mix(ad.outputs[0], (c[0] * dark, c[1] * dark * 0.97, min(1, c[2] * dark * 1.12)), tuple(min(1, q * 1.22) for q in c))
            col = mix(1, col, mix(ob.outputs["Random"], (0.8, 0.8, 0.84), (1.14, 1.12, 1.06)), "MULTIPLY")
            if bumpk:
                bp = node("Bump")
                bp.inputs["Strength"].default_value, bp.inputs["Distance"].default_value = bumpk, 0.25
                K(ad.outputs[0], bp.inputs["Height"])
                K(bp.outputs[0], b.inputs["Normal"])
        geo = node("NewGeometry")
        if vc or kind == "leaf":
            col = mix(1, col, node("VertexColor", layer_name="Col").outputs[0], "MULTIPLY")
        if wear:
            col = mix(rng(geo.outputs["Pointiness"], 0.51, 0.62, 0, wear), col, tuple(min(1, q * 1.9 + 0.04) for q in c))
        if moss:
            sx, tn, ad = node("SeparateXYZ"), node("TexNoise"), node("Math", operation="ADD")
            tn.inputs["Scale"].default_value, tn.inputs["Detail"].default_value = 0.8, 5
            K(geo.outputs["Normal"], sx.inputs[0])
            K(sx.outputs[2], ad.inputs[0])
            K(tn.outputs[0], ad.inputs[1])
            col = mix(rng(ad.outputs[0], 0.95, 1.2), col, mix(tn.outputs[0], tuple(q * 0.45 for q in rgb(moss)), tuple(q * 1.3 for q in rgb(moss))))
        if kind not in ("leaf", "slime"):
            ao = node("AmbientOcclusion", samples=6)
            ao.inputs["Distance"].default_value = 1.4
            K(ao.outputs["AO"], (q := node("Math", operation="POWER")).inputs[0])
            q.inputs[1].default_value = 1.6
            col = mix(1, col, mix(q.outputs[0], (0.16, 0.13, 0.2), (1, 1, 1)), "MULTIPLY")
        if kind == "slime":  # тёмная в глубине, край просвечивает
            lw = node("LayerWeight")
            lw.inputs[0].default_value = 0.35
            K(mix(rng(lw.outputs["Facing"], 0.25, 0.95), tuple(q * 0.1 for q in c), tuple(min(1, q * 1.6 + 0.02) for q in c)), b.inputs["Emission Color"])
            b.inputs["Emission Strength"].default_value = 0.5
        if kind == "crystal":
            b.inputs["Emission Color"].default_value, b.inputs["Emission Strength"].default_value = (*c, 1), 0.55
        if not isinstance(col, tuple):
            K(col, b.inputs["Base Color"])
    if FOG:
        fc, near, far, top = FOG
        em, mx = node("Emission"), node("MixShader")
        q = node("MapRange", interpolation_type="SMOOTHSTEP")
        q.inputs[1].default_value, q.inputs[2].default_value, q.inputs[4].default_value = near, far, top
        K(node("CameraData").outputs[1], q.inputs[0])
        em.inputs[0].default_value = (*rgb(fc), 1)
        K(q.outputs[0], mx.inputs[0])
        K(b.outputs[0], mx.inputs[1])
        K(em.outputs[0], mx.inputs[2])
        K(mx.outputs[0], N["Material Output"].inputs[0])
    MATS[key] = m
    return m


# ===================================================================== ФОРМЫ
def done(o, m, bevel=0, smooth=True, rot=None):
    o.data.materials.clear()
    o.data.materials.append(m)
    if rot:
        o.rotation_euler = [math.radians(a) for a in rot]
    if bevel:
        q = o.modifiers.new("b", "BEVEL")
        q.width, q.segments, q.limit_method = bevel, 3, "ANGLE"
    if smooth:
        for p in o.data.polygons:
            p.use_smooth = True
    return o


def ball(p, r, m, s=(1, 1, 1), rot=None, seg=32):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=seg // 2, radius=r, location=p)
    o = bpy.context.object
    o.scale = s
    return done(o, m, rot=rot)


def box(p, size, m, bevel=0.3, rot=None):
    bpy.ops.mesh.primitive_cube_add(size=1, location=p)
    o = bpy.context.object
    o.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return done(o, m, bevel, rot=rot)


def cyl(p, r, h, m, bevel=0.2, rot=None, r2=None, n=40):
    bpy.ops.mesh.primitive_cone_add(vertices=n, radius1=r, radius2=r if r2 is None else r2, depth=h, location=p)
    return done(bpy.context.object, m, bevel, rot=rot)


def ring(p, r, t, m, rot=None):
    bpy.ops.mesh.primitive_torus_add(major_radius=r, minor_radius=t, major_segments=48, minor_segments=14, location=p)
    return done(bpy.context.object, m, rot=rot)


def mesh(vs, fs, m, p=(0, 0, 0), cols=None, smooth=True):
    me = bpy.data.meshes.new("m")
    me.from_pydata(vs, [], fs)
    if cols:
        a = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
        a.data.foreach_set("color", [q for c in cols for q in (*c, 1)])
    o = bpy.data.objects.new("m", me)
    bpy.context.collection.objects.link(o)
    o.location = p
    return done(o, m, smooth=smooth)


def lathe(p, prof, m, rot=None, n=56, wob=0, seed=0):
    """Точёная форма: prof = [(радиус, высота)...]; wob — волны по краю."""
    vs, fs = [], []
    rnd = random.Random(seed)
    ph = [rnd.uniform(0, 6.28) for _ in range(4)]
    for r, z in prof:
        for i in range(n):
            a = 2 * math.pi * i / n
            k = 1 + wob * (math.sin(3 * a + ph[0]) + 0.6 * math.sin(5 * a + ph[1]) + 0.4 * math.sin(8 * a + ph[2]))
            vs.append((r * k * math.cos(a), r * k * math.sin(a), z + wob * r * 0.5 * math.sin(4 * a + ph[3])))
    for j in range(len(prof) - 1):
        for i in range(n):
            k = (i + 1) % n
            fs.append((j * n + i, j * n + k, (j + 1) * n + k, (j + 1) * n + i))
    fs.append(tuple(range(n))[::-1])
    fs.append(tuple((len(prof) - 1) * n + i for i in range(n)))
    o = mesh(vs, fs, m, p)
    if rot:
        o.rotation_euler = [math.radians(a) for a in rot]
    q = o.modifiers.new("s", "SUBSURF")
    q.levels = q.render_levels = 1
    return o


def tube(pts, r, m, close=False, res=5):
    """Ветка, корень, верёвка. r — число или список радиусов по точкам."""
    c = bpy.data.curves.new("t", "CURVE")
    c.dimensions, c.bevel_depth, c.bevel_resolution, c.use_fill_caps, c.resolution_u = "3D", 1, res, True, 10
    s = c.splines.new("NURBS")
    s.points.add(len(pts) - 1)
    for i, q in enumerate(pts):
        s.points[i].co, s.points[i].radius = (*q, 1), r[i] if isinstance(r, (list, tuple)) else r
    s.use_endpoint_u, s.order_u, s.use_cyclic_u, s.use_smooth = True, min(4, len(pts)), close, True
    o = bpy.data.objects.new("t", c)
    bpy.context.collection.objects.link(o)
    c.materials.append(m)
    return o


def fuse(objs, m, voxel=0.14, smooth=8, rough=0, rs=1.0):
    """Сплавить части в одну мягкую форму, как глину; rough — неровности."""
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.convert(target="MESH")
    if len(objs) > 1:
        bpy.ops.object.join()
    o = bpy.context.object
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    q = o.modifiers.new("r", "REMESH")
    q.mode, q.voxel_size, q.use_smooth_shade = "VOXEL", voxel, True
    q = o.modifiers.new("s", "SMOOTH")
    q.factor, q.iterations = 0.5, smooth
    if rough:
        t = bpy.data.textures.new("n", "CLOUDS")
        t.noise_scale = rs
        q = o.modifiers.new("d", "DISPLACE")
        q.texture, q.strength, q.mid_level, q.texture_coords = t, rough, 0.5, "GLOBAL"
    return done(o, m)


def leaves(cl, n, size, m, seed=1, flat=0.0, tone=(0.55, 1.15)):
    """Листва: n листьев по поверхности шаров cl = [(x, y, z, r)]. Верх светлее, низ темнее."""
    rnd = random.Random(seed)
    vs, fs, cols = [], [], []
    tot = sum(c[3] ** 2 for c in cl)
    for x, y, z, r in cl:
        for _ in range(int(n * r * r / tot)):
            d = Vector((rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(0, 1))).normalized()
            if d.y > 0.5:
                continue
            p = Vector((x, y, z)) + d * r * rnd.uniform(0.86, 1.06)
            nrm = (d + Vector((rnd.uniform(-.7, .7), rnd.uniform(-.7, .7), rnd.uniform(-.7, .7)))).normalized()
            t = nrm.cross(Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), -1.2))).normalized()
            w = nrm.cross(t)
            s = size * rnd.uniform(0.7, 1.35)
            i = len(vs)
            vs += [tuple(p - t * s), tuple(p + w * s * 0.45 + nrm * s * 0.16), tuple(p + t * s), tuple(p - w * s * 0.45 + nrm * s * 0.16)]
            fs += [(i, i + 1, i + 2), (i, i + 2, i + 3)]
            k = tone[0] + (tone[1] - tone[0]) * (d.z * 0.5 + 0.5) * rnd.uniform(0.75, 1.2)
            q = (k * rnd.uniform(0.9, 1.15), k, k * rnd.uniform(0.75, 1.05))
            cols += [q] * 4
    return mesh(vs, fs, m, cols=cols, smooth=False)


def grass(x0, x1, y0, y1, n, h, m, seed=1, z=lambda x, y: 0, w=0.11, lean=0.5):
    rnd = random.Random(seed)
    vs, fs, cols = [], [], []
    for _ in range(n):
        x, y = rnd.uniform(x0, x1), rnd.uniform(y0, y1)
        hh, a, b = h * rnd.uniform(0.45, 1.25), rnd.uniform(-lean, lean) * h, rnd.uniform(-0.3, 0.3) * h
        q, i, ww = z(x, y), len(vs), w * rnd.uniform(0.7, 1.3)
        vs += [(x - ww, y, q - 0.1), (x + ww, y, q - 0.1), (x - ww * 0.7 + a * 0.35, y + b * 0.3, q + hh * 0.55), (x + ww * 0.7 + a * 0.35, y + b * 0.3, q + hh * 0.55), (x + a, y + b, q + hh)]
        fs += [(i, i + 1, i + 3, i + 2), (i + 2, i + 3, i + 4)]
        t = rnd.uniform(0.8, 1.2)
        cols += [(0.35 * t, 0.42 * t, 0.4 * t)] * 2 + [(0.8 * t, 0.85 * t, 0.7 * t)] * 2 + [(1.35 * t, 1.25 * t, 0.9 * t)]
    o = mesh(vs, fs, m, cols=cols, smooth=False)
    o.name = "grass"
    return o


class Bricks:
    """Много брусков одной сеткой: у каждого свой тон, общая фаска и неровность."""
    def __init__(self, seed=1):
        self.v, self.f, self.c, self.rnd = [], [], [], random.Random(seed)

    def add(self, p, x, y, z, size, tone=(0.75, 1.2), taper=1.0):
        """x, y, z — оси, size — размеры вдоль них; taper сужает конец по z."""
        p, i, k = Vector(p), len(self.v), self.rnd.uniform(*tone)
        q = (k * self.rnd.uniform(0.94, 1.08), k, k * self.rnd.uniform(0.92, 1.1))
        for c in (-0.5, 0.5):
            t = 1 if c < 0 else taper
            for a, b in ((-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5)):
                self.v.append(tuple(p + x * a * size[0] * t + y * b * size[1] * t + z * c * size[2]))
                self.c.append(q)
        self.f += [(i, i + 3, i + 2, i + 1), (i + 4, i + 5, i + 6, i + 7)] + [(i + a, i + (a + 1) % 4, i + 4 + (a + 1) % 4, i + 4 + a) for a in range(4)]

    def build(self, m, bevel=0.12, rough=0.0, rs=0.8, cuts=0):
        o = mesh(self.v, self.f, m, cols=self.c, smooth=False)
        if bevel:
            q = o.modifiers.new("b", "BEVEL")
            q.width, q.segments, q.limit_method = bevel, 2, "ANGLE"
        if rough:
            if cuts:
                q = o.modifiers.new("u", "SUBSURF")
                q.subdivision_type, q.levels, q.render_levels = "SIMPLE", cuts, cuts
            t = bpy.data.textures.new("n", "CLOUDS")
            t.noise_scale = rs
            q = o.modifiers.new("d", "DISPLACE")
            q.texture, q.strength, q.mid_level, q.texture_coords = t, rough, 0.5, "GLOBAL"
        return o


def cloak(p, prof, m, folds=9, deep=0.12, rag=0.5, seed=1, a0=0, a1=360, bend=None):
    """Рваная ткань складками: prof сверху вниз; складки глубже книзу, край неровный."""
    rnd, n, vs, fs = random.Random(seed), 160, [], []
    ph = [rnd.uniform(0, 6.28) for _ in range(5)]
    rags = [rnd.uniform(-1, 1) for _ in range(40)]
    for j, (r, z) in enumerate(prof):
        t = j / (len(prof) - 1)
        for i in range(n + 1):
            a = math.radians(a0 + (a1 - a0) * i / n)
            k = 1 + deep * t * (math.sin(folds * a + ph[0]) + 0.5 * math.sin((folds * 2 + 1) * a + ph[1]) + 0.35 * math.sin(3 * a + ph[2]))
            q = i / n * 39
            e = rags[int(q)] * (1 - q % 1) + rags[min(39, int(q) + 1)] * (q % 1)
            zz = z + (e * rag if j == len(prof) - 1 else 0)
            x, y = r * k * math.cos(a), r * k * math.sin(a)
            if bend:
                x += bend(zz)
            vs.append((x, y, zz))
    w = n + 1
    for j in range(len(prof) - 1):
        for i in range(n):
            fs.append((j * w + i, (j + 1) * w + i, (j + 1) * w + i + 1, j * w + i + 1))
    o = mesh(vs, fs, m, p)
    q = o.modifiers.new("t", "SOLIDIFY")
    q.thickness = 0.12
    return o


def gnarl(pts, r, m, strands=4, twist=5.0, seed=1, res=5):
    """Перекрученный ствол: несколько жил вьются вокруг одной оси. r — радиусы по точкам."""
    rnd, out, n = random.Random(seed), [tube(pts, [q * 0.72 for q in r], m, res=res)], len(pts)
    P = [Vector(q) for q in pts]
    for s in range(strands):
        a0, line, rad = 6.283 * s / strands + rnd.uniform(-.4, .4), [], []
        for i in range(n * 4 - 3):
            k, f = i // 4, (i % 4) / 4
            c, rr = (P[k].lerp(P[k + 1], f), r[k] * (1 - f) + r[k + 1] * f) if k + 1 < n else (P[k], r[k])
            t = i / (n * 4 - 4)
            a = a0 + twist * t + 0.3 * math.sin(i * 1.3 + s)
            line.append(tuple(c + Vector((math.cos(a), math.sin(a), 0)) * rr * 0.62))
            rad.append(rr * rnd.uniform(0.4, 0.58))
        out.append(tube(line, rad, m, res=res))
    return out


def turn(objs, pivot, deg, axis="Y"):
    bpy.context.view_layer.update()
    T = Matrix.Translation(pivot) @ Matrix.Rotation(math.radians(deg), 4, axis) @ Matrix.Translation(-Vector(pivot))
    for o in objs:
        o.matrix_world = T @ o.matrix_world


def shroom(p, r, h, cap, stem="f4e3c4", dots="fff6e0", tilt=0, seed=0, n=9, lean=0.0, glow=False):
    """Гриб: ножка, шляпка с точками, пластинки снизу."""
    rnd = random.Random(seed)
    x, y, z = p
    top = (x + lean * h, y, z + h)
    o = [tube([(x, y, z - 0.1), (x + lean * h * 0.2, y, z + h * 0.35), (x + lean * h * 0.7, y, z + h * 0.7), top], [r * 0.36, r * 0.26, r * 0.22, r * 0.26], mat(stem, "stem"))]
    prof = [(r * 0.2, -r * 0.02), (r * 0.8, -r * 0.1), (r * 1.0, -r * 0.12), (r * 1.03, r * 0.02), (r * 0.94, r * 0.26), (r * 0.7, r * 0.5), (r * 0.4, r * 0.66), (r * 0.12, r * 0.72)]
    a = [lathe(top, prof, mat(cap, "glow", glow=1.6) if glow else mat(cap, "cap"), wob=0.018, seed=seed)]
    for i in range(n):
        an, t = -math.pi * (i + rnd.uniform(0.1, 0.9)) / n, rnd.uniform(0.15, 0.85)
        rr, zz = r * (0.98 - 0.62 * t ** 1.5), r * (0.08 + 0.55 * t)
        d = Vector((math.cos(an) * rr, math.sin(an) * rr, zz))
        q = ball(tuple(Vector(top) + d), r * rnd.uniform(0.09, 0.17), mat(dots, "stem"), (1, 1, 0.35), seg=16)
        q.rotation_euler = Vector((d.x, d.y, d.z * 1.3)).to_track_quat("Z", "Y").to_euler()
        a.append(q)
    if tilt:
        turn(a, top, tilt)
    return o + a


# ===================================================================== СЪЁМКА
def clear():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)


def area(loc, size, power, col, at=(0, 0, 0)):
    ld = bpy.data.lights.new("a", "AREA")
    ld.size, ld.energy, ld.color = size, power, col
    o = bpy.data.objects.new("a", ld)
    o.location, o.rotation_euler = loc, (Vector(at) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    bpy.context.collection.objects.link(o)
    return o


def setup(w, h, samples, alpha=True):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device, sc.cycles.samples, sc.cycles.use_denoising = "CPU", samples, True
    sc.cycles.max_bounces, sc.cycles.transparent_max_bounces = 6, 8
    sc.render.threads_mode, sc.render.threads = "FIXED", THREADS
    sc.render.resolution_x, sc.render.resolution_y, sc.render.resolution_percentage = w, h, 100
    sc.render.film_transparent = alpha
    sc.render.image_settings.file_format, sc.render.image_settings.color_mode = "PNG", "RGBA" if alpha else "RGB"
    try:
        sc.view_settings.view_transform = "AgX"
        sc.view_settings.look = "AgX - Medium High Contrast"
    except TypeError:
        sc.view_settings.view_transform = "Standard"
    wd = sc.world or bpy.data.worlds.new("w")
    sc.world = wd
    wd.use_nodes = True
    return sc


def world(col, k):
    n = bpy.context.scene.world.node_tree.nodes["Background"]
    n.inputs[0].default_value, n.inputs[1].default_value = (*rgb(col), 1), k


def ortho(sc, span, at=(0, 0, 0), up=16):
    cd = bpy.data.cameras.new("c")
    cd.type, cd.ortho_scale = "ORTHO", span
    co = bpy.data.objects.new("c", cd)
    co.location = (at[0], -100, at[2] + up)
    co.rotation_euler = (Vector(at) - co.location).to_track_quat("-Z", "Y").to_euler()
    bpy.context.collection.objects.link(co)
    sc.camera = co


def studio(k=1.0):
    """Сумерки: мягкий свет спереди слева, холодная луна сзади, тёплый отсвет фонарей снизу справа."""
    world("5a6c94", 0.75 * k)
    area((-34, -48, 44), 26, 52000 * k, (1, 0.92, 0.8))
    area((30, 44, 44), 20, 90000 * k, (0.66, 0.92, 1))
    area((-44, 34, 22), 20, 46000 * k, (0.6, 0.9, 1))
    area((40, -36, -6), 22, 12000 * k, (1, 0.66, 0.36))


def shoot(sc, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
