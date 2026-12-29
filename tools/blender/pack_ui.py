"""blender -b --factory-startup --python tools/blender/pack_ui.py -- <снимки ui.py>
Обрезает картинки меню, уменьшает до нужного размера и пишет art/ui/*.png, атлас и app/ui_parts.lua (размеры и поля рамок)."""
import glob, os, struct, sys, zlib
import bpy
import numpy as np
RAW = sys.argv[sys.argv.index("--") + 1]
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "art", "ui")
KEEP = ("white", "round", "ring", "soft")
# рамки тянутся: (высота картинки, поле слева и справа, поле сверху и снизу)
FRAME = {"f_panel": (300, 46, 46), "f_paper": (240, 44, 44), "f_slot": (200, 34, 34), "f_green": (120, 44, 40), "f_gold": (120, 44, 40), "f_wood": (120, 44, 40), "f_red": (120, 44, 40),
         "f_bar": (56, 22, 20), "f_fill": (44, 18, 14), "f_ribbon": (64, 62, 0)}
SIZE = {"card": 224, "i_chest": 190, "i_open": 210, "i_lg": 180, "i_hand": 170, "i_wild": 180, "i_boss": 130, "i_map": 120, "i_cup": 110, "i_gift": 130}


def load(path):
    im = bpy.data.images.load(path)
    im.colorspace_settings.name, im.alpha_mode = "Non-Color", "CHANNEL_PACKED"
    w, h = im.size
    a = np.empty(w * h * 4, np.float32)
    im.pixels.foreach_get(a)
    bpy.data.images.remove(im)
    return a.reshape(h, w, 4)


def png(path, a):
    q = (np.clip(a[::-1], 0, 1) * 255 + 0.5).astype(np.uint8)
    q[q[..., 3] == 0] = 0
    h, w = q.shape[:2]
    up = q.copy()
    up[1:] = q[1:] - q[:-1]
    raw = np.concatenate([np.full((h, 1), 2, np.uint8), up.reshape(h, w * 4)], 1).tobytes()
    chunk = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    open(path, "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


def shrink(a, w, h):
    """Среднее по площади, цвет с учётом прозрачности."""
    def axis(m, n):
        L = m.shape[0]
        c = np.concatenate([np.zeros((1,) + m.shape[1:]), np.cumsum(m, 0, dtype=np.float64)])
        e = np.linspace(0, L, n + 1)
        i = np.minimum(e.astype(int), L - 1)
        v = c[i] + (e - i).reshape((-1,) + (1,) * (m.ndim - 1)) * m[i]
        return (v[1:] - v[:-1]) / (L / n)
    p = a.copy()
    p[..., :3] *= p[..., 3:]
    p = axis(p, h)
    p = axis(p.transpose(1, 0, 2), w).transpose(1, 0, 2)
    p[..., :3] /= np.maximum(p[..., 3:], 1e-5)
    return p


for f in glob.glob(OUT + "/*.png"):
    if os.path.basename(f)[:-4] not in KEEP:
        os.remove(f)
rows, names = [], []
for f in sorted(glob.glob(RAW + "/*.png")):
    n = os.path.basename(f)[:-4]
    a = load(f)
    ys, xs = np.where(a[..., 3] > 0.03)
    a = a[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    H, W = a.shape[:2]
    fr = FRAME.get(n)
    h = fr[0] if fr else next((v for k, v in SIZE.items() if n.startswith(k)), 96)
    if h > H:
        h = H
    if not fr and W > H and not n.startswith("i_open"):
        h = h * H / W
    w, h = max(2, round(W * h / H)), max(2, round(h))
    a = shrink(a, w, h)
    if n == "f_fill":  # светлая заготовка: цвет даёт игра
        a[..., :3] = np.clip(a[..., :3] * 1.25, 0, 1)
    png(os.path.join(OUT, n + ".png"), a)
    names.append(n)
    rows.append("\t%s = { w = %d, h = %d%s }," % (n, w, h, ", sx = %d, sy = %d" % fr[1:] if fr else ""))
open(OUT + "/ui.atlas", "w", newline="\n").write("".join('images {\n  image: "/art/ui/%s.png"\n}\n' % n for n in list(KEEP) + names) + "margin: 2\nextrude_borders: 2\n")
open(os.path.join(ROOT, "app", "ui_parts.lua"), "w", encoding="utf-8", newline="\n").write("-- Пишет tools/blender/pack_ui.py, руками не править. Размеры картинок меню; sx, sy: поля рамки, которые не тянутся.\nreturn {\n%s\n}\n" % "\n".join(rows))
print("PACKED", len(names), sum(os.path.getsize(OUT + "/" + p) for p in os.listdir(OUT)) // 1024, "KB")
