"""blender -b --factory-startup --python tools/blender/pack.py -- <снимки forest.py> <снимки cards.py> <снимки arenas.py>
Обрезает снимки и рисует мягкие картинки для эффектов: art/forest/*.png, атласы forest и cards, app/forest_parts.lua (размеры в единицах поля).
Арены кладёт отдельными картинками в assets/arenas: игра держит в памяти только ту, где идёт бой."""
import glob, json, os, struct, sys, zlib
import bpy
import numpy as np
RAW, CARDS, ARENAS = sys.argv[sys.argv.index("--") + 1:][:3]
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT, FIELD = os.path.join(ROOT, "art", "forest"), os.path.join(ROOT, "assets", "arenas")
for d in (OUT, FIELD):
    os.makedirs(d, exist_ok=True)
    for f in glob.glob(d + "/*.png") + glob.glob(d + "/*.jpg"):
        os.remove(f)


def load(path):
    im = bpy.data.images.load(path)
    im.colorspace_settings.name, im.alpha_mode = "Non-Color", "CHANNEL_PACKED"
    w, h = im.size
    a = np.empty(w * h * 4, np.float32)
    im.pixels.foreach_get(a)
    bpy.data.images.remove(im)
    return a.reshape(h, w, 4)  # строка 0 внизу


def png(path, a):
    """Плотно сжатый PNG: строки сверху вниз, фильтр по соседу сверху."""
    q = (np.clip(a[::-1], 0, 1) * 255 + 0.5).astype(np.uint8)
    q[q[..., 3] == 0] = 0
    h, w = q.shape[:2]
    up = q.copy()
    up[1:] = q[1:] - q[:-1]
    raw = np.concatenate([np.full((h, 1), 2, np.uint8), up.reshape(h, w * 4)], 1).tobytes()
    chunk = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    open(path, "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


def save(name, a):
    png(os.path.join(OUT, name + ".png"), a)


def jpg(name, a, quality=88):
    h, w = a.shape[:2]
    a = a.copy()
    a[..., 3] = 1
    im = bpy.data.images.new(name, w, h, alpha=False)
    im.colorspace_settings.name = "Non-Color"
    im.pixels.foreach_set(np.clip(a, 0, 1).astype(np.float32).ravel())
    im.filepath_raw, im.file_format = os.path.join(FIELD, name + ".jpg"), "JPEG"
    im.save(quality=quality)
    bpy.data.images.remove(im)


rows, joints, tips, second = [], {}, {}, []
for js in sorted(glob.glob(RAW + "/*.json")) + sorted(glob.glob(CARDS + "/*.json")):
    base, src = os.path.basename(js)[:-5], os.path.dirname(js)
    name, team = base.rsplit("_", 1)
    q = json.load(open(js))
    for part, (jx, jy) in q["joints"].items():
        a = load("%s/%s_%s_%s.png" % (src, name, part, team))
        H, W = a.shape[:2]
        ys, xs = np.where(a[..., 3] > 0.03)
        x0, x1, y0, y1 = max(0, xs.min() - 2), min(W, xs.max() + 3), max(0, ys.min() - 2), min(H, ys.max() + 3)
        c = a[y0:y1, x0:x1]
        lum = c[..., :3] @ np.array([0.3, 0.59, 0.11], np.float32)
        c[..., :3] = np.clip(lum[..., None] + (c[..., :3] - lum[..., None]) * 1.06, 0, 1)
        out = "%s_%s_%s" % (name, part, team) if part != "x" else "%s_%s" % (name, team)
        save(out, c)
        if src != RAW:
            second.append(out)
        k = 10 / q["px"]
        rows.append('\t%s = { w = %.1f, h = %.1f, x = %.1f, y = %.1f%s },' % (out, (x1 - x0) * k, (y1 - y0) * k, ((x0 + x1) / 2 - W / 2) * k, ((y0 + y1) / 2 - H / 2) * k + q["cz"] * 10, ', t = "cards"' if src != RAW else ""))
        if part != "x":
            joints.setdefault(name, {})[part] = (jx * 10, jy * 10)
    if q["tip"]:
        tips[name] = (q["tip"][0] * 10, q["tip"][1] * 10)

# ----------------------------------------------------------------- мягкие картинки
def grid(w, h):
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    return (x + 0.5) / w * 2 - 1, (y + 0.5) / h * 2 - 1


def white(alpha, rgb=1.0):
    a = np.ones(alpha.shape + (4,), np.float32)
    a[..., :3] = rgb if np.isscalar(rgb) else rgb[..., None]
    a[..., 3] = np.clip(alpha, 0, 1)
    return a


def noise(w, h, cells, seed):
    """Плавный шум, по ширине замкнут."""
    r, out, amp = np.random.RandomState(seed), np.zeros((h, w), np.float32), 1.0
    for o in range(4):
        cx, cy = cells[0] * 2 ** o, cells[1] * 2 ** o
        g = r.rand(cy + 2, cx)
        fx, fy = np.arange(w) / w * cx, np.arange(h) / h * cy
        ix, iy = fx.astype(int), fy.astype(int)
        tx, ty = fx - ix, (fy - iy)[:, None]
        tx, ty = tx * tx * (3 - 2 * tx), ty * ty * (3 - 2 * ty)
        a, b = g[iy][:, ix % cx], g[iy][:, (ix + 1) % cx]
        c, d = g[iy + 1][:, ix % cx], g[iy + 1][:, (ix + 1) % cx]
        out += amp * ((a * (1 - tx) + b * tx) * (1 - ty) + (c * (1 - tx) + d * tx) * ty)
        amp *= 0.5
    return (out - out.min()) / (out.max() - out.min())


X, Y = grid(128, 128)
R = np.hypot(X, Y)
save("glow", white(np.clip(1 - R, 0, 1) ** 2.2))
save("shadow", white(np.clip(1 - np.hypot(*grid(96, 32)), 0, 1) ** 0.8 * 0.75, 0.0))
n = noise(128, 128, (4, 4), 3)
save("puff", white(np.clip((1.05 - R) * 1.5, 0, 1) * np.clip(n * 1.9 - 0.35, 0, 1), 0.75 + 0.25 * np.clip(Y + n * 0.5, 0, 1)))
sx, sy = grid(64, 64)
save("spark", white(np.clip(1 - (np.abs(sx) ** 0.5 + np.abs(sy) ** 0.5), 0, 1) * 2.4 + np.clip(1 - np.hypot(sx, sy) * 2.6, 0, 1)))
lx, ly = grid(48, 24)
save("leaf", white(((np.abs(ly) < 0.85 * (1 - lx ** 2)) * 1.0), 0.72 + 0.28 * (ly > 0.04)))
save("chip", white(((np.abs(ly) < 0.7 - 0.45 * np.abs(lx + 0.15 * np.sin(ly * 9))) & (np.abs(lx) < 0.92)) * 1.0, 0.6 + 0.4 * (ly > -0.1)))
dx, dy = grid(40, 40)
save("drop", white(np.clip((0.86 - np.hypot(dx, dy)) * 12, 0, 1), 0.7 + 0.3 * (np.hypot(dx + 0.25, dy - 0.3) < 0.3)))
bx, by = grid(128, 128)
br = np.hypot(bx, by)
save("bubble", white(np.clip((0.96 - br) * 30, 0, 1) * (0.1 + 0.75 * np.clip(br, 0, 1) ** 5 + 0.8 * (np.hypot(bx + 0.42, by - 0.45) < 0.14))))
mx, my = grid(1024, 160)
MIST = white(np.clip(noise(1024, 160, (6, 2), 5) * 1.7 - 0.5, 0, 1) * np.clip(1 - np.abs(my) ** 1.6, 0, 1) * np.clip((1 - np.abs(mx)) * 5, 0, 1))
rx, ry = grid(128, 256)
save("ray", white(np.clip(1 - np.abs(rx), 0, 1) ** 1.5 * np.clip((ry + 1) / 2, 0, 1) ** 0.8 * np.clip((1 - ry) * 4, 0, 1)))

# ------------------------------------------------------------------- арены
places = []
for key in ("forest", "grotto", "pass", "mire", "mill", "barrow"):
    f = (lambda n: "%s/%s.png" % (RAW, n)) if key == "forest" else (lambda n: "%s/%s_%s.png" % (ARENAS, key, n))
    span = {"ground": (-19, 1.6), "front": (-1.4, 2.6)} if key == "forest" else {n: json.load(open("%s/%s_%s.json" % (ARENAS, key, n))) for n in ("ground", "front")}
    a = load(f("bg"))
    H, W = a.shape[:2]
    X, Y = grid(W, H)
    a[..., :3] *= (1 - 0.34 * np.clip(np.abs(X) - 0.45, 0, 1) ** 1.4 - 0.12 * np.clip(Y - 0.3, 0, 1))[..., None]
    jpg(key + "_bg", a)
    top = a[-1, :, :3].mean(0)
    g = load(f("ground"))
    H, W = g.shape[:2]
    X, Y = grid(W, H)
    lo, hi = span["ground"]
    Z = lo + (Y + 1) / 2 * (hi - lo)
    low = g[2:12, :, :3].mean((0, 1)) * 0.4
    g[..., :3] *= (1 - 0.55 * np.clip((-Z - 5.6) / 17 , 0, 1) ** 1.3 - 0.25 * np.clip(np.abs(X) - 0.5, 0, 1))[..., None]
    cut = {"mire": -8.0}.get(key, -3.6)  # ниже этой высоты земля сплошная и хранится в JPEG
    row = int(round((cut - lo) / (hi - lo) * H))
    assert g[:row + 3, :, 3].min() > 0.98, key + ": в сплошной части земли дыра"
    jpg(key + "_ground", g[:row + 3])
    png("%s/%s_turf.png" % (FIELD, key), g[row:])
    fr = load(f("front"))
    png("%s/%s_front.png" % (FIELD, key), fr)
    u = (hi - lo) * 20 / H
    places.append("\t\t%s = { top = { %.3f, %.3f, %.3f }, low = { %.3f, %.3f, %.3f }, ground = { %.1f, %.1f }, turf = { %.1f, %.1f }, front = { %.1f, %.1f } }," % (
        key, *top, *low, lo * 20, lo * 20 + (row + 3) * u, lo * 20 + row * u, hi * 20, span["front"][0] * 20, span["front"][1] * 20))
png(FIELD + "/mist.png", MIST)

atlas = lambda names, m: "".join('images {\n  image: "/art/forest/%s.png"\n}\n' % n for n in names) + "margin: %d\nextrude_borders: 1\n" % m
names = sorted(os.path.basename(p)[:-4] for p in glob.glob(OUT + "/*.png"))
open(OUT + "/cards.atlas", "w", newline="\n").write(atlas(sorted(second), 2))
open(OUT + "/forest.atlas", "w", newline="\n").write(atlas([n for n in names if n not in second], 2))
if os.path.exists(OUT + "/arena.atlas"):
    os.remove(OUT + "/arena.atlas")
with open(os.path.join(ROOT, "app", "forest_parts.lua"), "w", encoding="utf-8", newline="\n") as o:
    o.write("-- Пишет tools/blender/pack.py, руками не править. Размер картинки и где её середина относительно середины бойца, в единицах поля.\n-- arenas: цвет за краями снимка и низ с верхом каждой картинки.\nreturn {\n%s\n" % "\n".join(sorted(rows)))
    o.write("\tjoints = {\n%s\t},\n" % "".join("\t\t%s = { %s },\n" % (n, ", ".join("%s = { %.1f, %.1f }" % (p, *q) for p, q in v.items())) for n, v in sorted(joints.items())))
    o.write("\ttips = { %s },\n" % ", ".join("%s = { %.1f, %.1f }" % (n, *q) for n, q in tips.items()))
    o.write("\tarenas = {\n%s\n\t},\n}\n" % "\n".join(places))
kb = lambda d: sum(os.path.getsize(os.path.join(d, p)) for p in os.listdir(d)) // 1024
print("PACKED", len(names), kb(OUT), "KB; arenas", kb(FIELD), "KB")
