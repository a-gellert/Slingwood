"""blender -b --factory-startup --python tools/blender/pack_life.py -- <снимки arena.py и arenas.py, вид bg>
Фон без движущихся частей и сами части: лес в assets/arenas (есть в игре сразу), остальные арены в webres/web/arenas (качаются по ходу).
Пишет app/life_parts.lua: место каждой части, её ось и точки огней в единицах поля. Запускать после pack.py."""
import glob, json, os, struct, sys, zlib
import bpy
import numpy as np
RAW = sys.argv[sys.argv.index("--") + 1]
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))


def load(path):
    im = bpy.data.images.load(path)
    im.colorspace_settings.name, im.alpha_mode = "Non-Color", "CHANNEL_PACKED"
    w, h = im.size
    a = np.empty(w * h * 4, np.float32)
    im.pixels.foreach_get(a)
    bpy.data.images.remove(im)
    return a.reshape(h, w, 4)  # строка 0 внизу


def png(path, a, bits=0xFC):
    q = (np.clip(a[::-1], 0, 1) * 255 + 0.5).astype(np.uint8)
    q[..., :3] = q[..., :3] & bits | (256 - bits) >> 1  # младшие биты: один шум, без них файл на треть легче
    if bits < 0xFC:
        q[..., 3] = np.where(q[..., 3] > 250, 255, q[..., 3] & bits)
    q[..., 3][q[..., 3] < 6] = 0
    q[q[..., 3] == 0] = 0
    h, w = q.shape[:2]
    best = None
    for f in (0, 1, 2):
        d = q.copy()
        if f == 2:
            d[1:] = q[1:] - q[:-1]
        elif f == 1:
            d[:, 1:] = q[:, 1:] - q[:, :-1]
        z = zlib.compress(np.concatenate([np.full((h, 1), f, np.uint8), d.reshape(h, w * 4)], 1).tobytes(), 9)
        best = z if best is None or len(z) < len(best) else best
    chunk = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    open(path, "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)) + chunk(b"IDAT", best) + chunk(b"IEND", b""))


def shade(a, x0, y0, x1, y1):
    """Те же тёмные края, что у фона: доли кадра от 0 до 1."""
    h, w = a.shape[:2]
    X = (x0 + (x1 - x0) * (np.arange(w) + 0.5) / w) * 2 - 1
    Y = ((y0 + (y1 - y0) * (np.arange(h) + 0.5) / h) * 2 - 1)[:, None]
    a[..., :3] *= (1 - 0.34 * np.clip(np.abs(X) - 0.45, 0, 1) ** 1.4 - 0.12 * np.clip(Y - 0.3, 0, 1))[..., None]
    return a


out, total = [], 0
for key in ("forest", "grotto", "pass", "mire", "mill", "barrow"):
    pre = RAW + "/" + ("" if key == "forest" else key + "_")
    dst = os.path.join(ROOT, *(("assets",) if key == "forest" else ("webres", "web")), "arenas")
    a = shade(load(pre + "bg.png"), 0, 0, 1, 1)
    h, w = a.shape[:2]
    a[..., 3] = 1
    im = bpy.data.images.new(key, w, h, alpha=False)
    im.colorspace_settings.name = "Non-Color"
    im.pixels.foreach_set(np.clip(a, 0, 1).astype(np.float32).ravel())
    im.filepath_raw, im.file_format = "%s/%s_bg.jpg" % (dst, key), "JPEG"
    im.save(quality=88)
    q = json.load(open(pre + "life.json"))
    for f in glob.glob("%s/%s_*.png" % (dst, key)):
        if f[:-4].rsplit("_", 1)[1] not in ("turf", "front"):
            os.remove(f)
    for name in ("turf", "front"):  # трава мелкая и пёстрая: пяти бит на цвет ей хватает, файл вдвое легче
        f = "%s/%s_%s.png" % (dst, key, name)
        png(f, load(f), 0xF8)
    rows, size = [], 0
    for name, p in q["parts"].items():
        x0, y0, x1, y1 = p["box"]
        c = shade(load("%slife_%s.png" % (pre, name)), x0, y0, x1, y1)
        h, w = c.shape[:2]
        ys, xs = np.where(c[..., 3] > 0.03)
        i0, i1, j0, j1 = max(0, xs.min() - 1), min(w, xs.max() + 2), max(0, ys.min() - 1), min(h, ys.max() + 2)
        ux, uy = (x1 - x0) / w, (y1 - y0) / h
        fx0, fx1, fy0, fy1 = (x0 + i0 * ux) * 2560 - 320, (x0 + i1 * ux) * 2560 - 320, (y0 + j0 * uy) * 960 - 40, (y0 + j1 * uy) * 960 - 40
        path = "%s/%s_%s.png" % (dst, key, name)
        png(path, c[j0:j1, i0:i1])
        size += os.path.getsize(path)
        rows.append("\t\t%s = { x = %.1f, y = %.1f, w = %.1f, h = %.1f, px = %.1f, py = %.1f }," % (name, (fx0 + fx1) / 2, (fy0 + fy1) / 2, fx1 - fx0, fy1 - fy0, *p["pivot"]))
    sp = ", ".join("%s = { %s }" % (k, ", ".join("{ %.1f, %.1f }" % tuple(z) for z in v)) for k, v in q["spots"].items())
    out.append("\t%s = {\n%s\n\t\tspots = { %s },\n\t}," % (key, "\n".join(rows), sp))
    print("LIFE", key, len(rows), "parts", size // 1024, "KB, bg", os.path.getsize("%s/%s_bg.jpg" % (dst, key)) // 1024, "KB")
with open(os.path.join(ROOT, "app", "life_parts.lua"), "w", encoding="utf-8", newline="\n") as o:
    o.write("-- Пишет tools/blender/pack_life.py, руками не править. x, y, w, h: место картинки, px, py: ось, spots: точки огней и глаз. Единицы поля.\nreturn {\n%s\n}\n" % "\n".join(out))
