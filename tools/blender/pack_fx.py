"""blender -b --factory-startup --python tools/blender/pack_fx.py -- <снимки fx.py>
Картинки эффектов: снимки из fx.py и нарисованные кодом волны, трещины, подпалины. art/forest/fx/*.png, строки в атласе forest
и app/fx_parts.lua. Запускать после pack.py: тот собирает атлас заново."""
import glob, json, math, os, random, re, struct, sys, zlib
import bpy
import numpy as np
RAW = sys.argv[sys.argv.index("--") + 1]
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT, ATLAS = os.path.join(ROOT, "art", "forest", "fx"), os.path.join(ROOT, "art", "forest", "forest.atlas")
os.makedirs(OUT, exist_ok=True)
for f in glob.glob(OUT + "/*.png"):
    os.remove(f)


def load(path):
    im = bpy.data.images.load(path)
    im.colorspace_settings.name, im.alpha_mode = "Non-Color", "CHANNEL_PACKED"
    w, h = im.size
    a = np.empty(w * h * 4, np.float32)
    im.pixels.foreach_get(a)
    return a.reshape(h, w, 4)


def png(name, a):
    q = (np.clip(a[::-1], 0, 1) * 255 + 0.5).astype(np.uint8)
    q[q[..., 3] == 0] = 0
    h, w = q.shape[:2]
    up = q.copy()
    up[1:] = q[1:] - q[:-1]
    raw = np.concatenate([np.full((h, 1), 2, np.uint8), up.reshape(h, w * 4)], 1).tobytes()
    chunk = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    open(os.path.join(OUT, name + ".png"), "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


rows = []
def put(name, a, w, h, x=0.0, y=0.0):
    png(name, a)
    rows.append("\t%s = { w = %.1f, h = %.1f, x = %.1f, y = %.1f }," % (name, w, h, x, y))


for js in sorted(glob.glob(RAW + "/*.json")):
    name, q = os.path.basename(js)[:-5], json.load(open(js))
    a = load(js[:-5] + ".png")
    H, W = a.shape[:2]
    ys, xs = np.where(a[..., 3] > 0.03)
    x0, x1, y0, y1 = max(0, xs.min() - 1), min(W, xs.max() + 2), max(0, ys.min() - 1), min(H, ys.max() + 2)
    c, k = a[y0:y1, x0:x1], 10 / q["px"]
    if name.startswith("tuft"):  # к корням темнее: сидит в траве, а не стоит на ней
        c[..., :3] *= np.linspace(0.42, 1.05, c.shape[0])[:, None, None] ** 0.9
    put(name, c, (x1 - x0) * k, (y1 - y0) * k, ((x0 + x1) / 2 - W / 2) * k, ((y0 + y1) / 2 - H / 2) * k + q["cz"] * 10)


def grid(w, h):
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    return (x + 0.5) / w * 2 - 1, (y + 0.5) / h * 2 - 1


def tint(alpha, rgb=(1, 1, 1)):
    a = np.ones(alpha.shape + (4,), np.float32)
    for i in range(3):
        a[..., i] = rgb[i]
    a[..., 3] = np.clip(alpha, 0, 1)
    return a


def lines(w, h, segs):
    """Расстояние до ближайшей черты за вычетом её толщины, в точках. segs: x0, y0, x1, y1, толщина в начале и в конце."""
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    d = np.full((h, w), 1e3, np.float32)
    for x0, y0, x1, y1, r0, r1 in segs:
        dx, dy = x1 - x0, y1 - y0
        t = np.clip(((x - x0) * dx + (y - y0) * dy) / (dx * dx + dy * dy + 1e-6), 0, 1)
        d = np.minimum(d, np.hypot(x - x0 - dx * t, y - y0 - dy * t) - (r0 + (r1 - r0) * t))
    return d


# ударная волна: резкий внешний край, внутрь сходит на нет
X, Y = grid(192, 192)
R = np.hypot(X, Y)
put("wave", tint(np.clip((0.97 - R) * 34, 0, 1) * np.clip((R - 0.45) / 0.5, 0, 1) ** 3.2), 100, 100)
# след в воздухе: оба конца мягкие, чтобы полосы сливались в ленту
X, Y = grid(128, 32)
put("streak", tint(np.clip(1 - np.abs(Y), 0, 1) ** 1.4 * np.clip(1 - np.abs(X) ** 1.5, 0, 1)), 100, 25)
# взмах: серп
X, Y = grid(160, 160)
R, A = np.hypot(X, Y), np.arctan2(Y, X)
lim = np.clip(1 - np.abs(A) / 1.35, 0, 1)
put("slash", tint(np.clip((0.96 - R) * 26, 0, 1) * np.clip((R - (0.96 - 0.42 * lim ** 0.7)) * 9, 0, 1) * lim ** 0.45), 100, 100)
# язык пламени: белый, красится в игре
X, Y = grid(64, 96)
wide = 0.86 * np.clip(1 - ((Y + 0.36) / 1.36) ** 2, 0, 1) ** 0.5 * np.where(Y > -0.36, np.clip(1 - (Y + 0.36) / 1.4, 0, 1) ** 0.6, 1)
wide = np.where(Y < -0.36, 0.86 * np.sqrt(np.clip(1 - ((Y + 0.36) / 0.62) ** 2, 0, 1)), wide)
put("flame", tint(np.clip((wide - np.abs(X + 0.12 * np.sin(Y * 4))) * 3.2, 0, 1) ** 1.3), 40, 60)
# звезда над оглушённым
X, Y = grid(64, 64)
A, R = np.arctan2(X, Y), np.hypot(X, Y)
b = np.abs((A / (2 * math.pi) * 5 + 0.5) % 1 - 0.5) * 2 * math.pi / 5
edge = 0.9 * math.cos(math.pi / 5) * 0.52 / np.maximum(0.2, np.cos(b) * 0.52 * math.cos(math.pi / 5) + np.sin(b) * (1 - 0.52 * math.cos(math.pi / 5)) / math.sin(math.pi / 5) * math.cos(math.pi / 5))
face = np.clip((edge - R) * 14, 0, 1)
s = tint(np.clip((edge + 0.13 - R) * 14, 0, 1), (0.24, 0.12, 0.04))
lit = 0.82 + 0.3 * Y
for i, c in enumerate((1.0, 0.82, 0.36)):
    s[..., i] = s[..., i] * (1 - face) + np.clip(c * lit, 0, 1) * face
put("star", s, 24, 24)
# темнота по краям экрана: четверть, остальное отражается
X, Y = grid(96, 96)
put("vignette", tint(np.clip(np.hypot((X + 1) / 2, (Y + 1) / 2) - 0.55, 0, 1) ** 1.5 * 2.0), 100, 100)
# трещины: чёрная щель, снизу светлый скол
for name, seed, n, deep in (("crack1", 5, 3, 2), ("crack2", 11, 6, 3)):
    rnd, segs, W, H = random.Random(seed), [], 256, 176

    def walk(x, y, a, r, left, d):
        while left > 0 and 6 < x < W - 6 and 6 < y < H - 6:
            L = rnd.uniform(9, 19)
            a += rnd.uniform(-0.75, 0.75)
            x1, y1, r1 = x + math.cos(a) * L, y + math.sin(a) * L, max(0.2, r - L * 0.028)
            segs.append((x, y, x1, y1, r, r1))
            if d and rnd.random() < 0.42:
                walk(x1, y1, a + rnd.choice((-1, 1)) * rnd.uniform(0.6, 1.2), r1 * 0.75, left * 0.5, d - 1)
            x, y, r, left = x1, y1, r1, left - L
    for i in range(n):
        walk(W / 2 + rnd.uniform(-46, 46), H / 2 + rnd.uniform(-34, 34), 2 * math.pi * (i + rnd.uniform(0, 0.5)) / n, 3.4, 120, deep)
    d = lines(W, H, segs)
    light = np.clip(1.4 - np.roll(np.roll(d, -2, 0), 1, 1), 0, 1) * 0.5
    dark = np.clip(1.2 - d, 0, 1)
    c = tint(np.maximum(dark * 0.92, light), (0.8, 0.78, 0.84))
    c[..., :3] = c[..., :3] * (1 - dark[..., None]) + np.array([0.035, 0.025, 0.05]) * dark[..., None]
    put(name, c, 136, 94)
# следы на земле, видны сбоку: сплюснуты
def rough(w, h, seed, n=26):
    r, X, Y = random.Random(seed), *grid(w, h)
    A, k = np.arctan2(Y, X), np.zeros((h, w), np.float32)
    for i in range(3, n):
        k += math.sin(1) * np.sin(A * i + r.uniform(0, 6.28)) / i
    return X, Y, np.hypot(X, Y) * (1 + 0.42 * k)
X, Y, R = rough(192, 48, 4)
put("scorch", tint(np.clip(1.02 - R, 0, 1) ** 0.7 * 0.85, (0.05, 0.035, 0.05)), 190, 34)
X, Y, R = rough(160, 48, 9, 14)
g = tint(np.clip((0.84 - R) * 9, 0, 1), (0.62, 0.62, 0.62))
g[..., :3] += (np.clip((0.7 - R) * 3, 0, 1) * np.clip(Y + 0.2, 0, 1) * 0.8)[..., None]
put("puddle", g, 130, 26)
segs, rnd = [], random.Random(2)
for i in range(11):
    a = 2 * math.pi * (i + rnd.uniform(0, 0.6)) / 11
    x, y, L = 96, 24, rnd.uniform(40, 88)
    x1, y1 = x + math.cos(a) * L * 0.5 + rnd.uniform(-6, 6), y + math.sin(a) * L * 0.13
    segs += [(x, y, x1, y1, 2.6, 1.7), (x1, y1, x + math.cos(a + 0.12) * L, y + math.sin(a + 0.12) * L * 0.24, 1.7, 0.2)]
put("quake", tint(np.clip(1.1 - lines(192, 48, segs), 0, 1) * 0.85, (0.06, 0.04, 0.05)), 170, 34)
# столб света
X, Y = grid(64, 128)
put("beam", tint(np.clip(1 - np.abs(X), 0, 1) ** 1.8 * np.clip((1 - Y) / 2, 0, 1) ** 0.9 * np.clip((Y + 1) * 8, 0, 1)), 100, 200)

text = re.sub(r'images \{\s*image: "/art/forest/fx/[^"]*"\s*\}\n', "", open(ATLAS).read())
names = sorted(os.path.basename(p)[:-4] for p in glob.glob(OUT + "/*.png"))
head, tail = text[:text.index("margin:")], text[text.index("margin:"):]
open(ATLAS, "w", newline="\n").write(head + "".join('images {\n  image: "/art/forest/fx/%s.png"\n}\n' % n for n in names) + tail)
with open(os.path.join(ROOT, "app", "fx_parts.lua"), "w", encoding="utf-8", newline="\n") as o:
    o.write("-- Пишет tools/blender/pack_fx.py, руками не править. Размер картинки эффекта и где её середина, в единицах поля.\nreturn {\n%s\n}\n" % "\n".join(sorted(rows)))
print("PACKED", len(names), sum(os.path.getsize(p) for p in glob.glob(OUT + "/*.png")) // 1024, "KB")
