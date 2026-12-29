#!/usr/bin/env python3
"""Сборка для браузера. Нужны Defold и ffmpeg.
  python tools/build.py              отладочная, для проверок      -> dist/debug
  python tools/build.py --release    для игроков                   -> dist/web
  python tools/build.py --release --bench   движок для игроков, но с командами проверок -> dist/bench
  python tools/build.py --release --zip     ещё и архив для загрузки на площадку, index.html в корне

В архиве движка только код, шрифт и расположение картинок в атласах. Остальное кладётся рядом со страницей:
  atlas/, arenas/   картинки в WebP, их раскрывает браузер (slingArt в webres/web/engine_template.html);
  sounds/, music/   звук, приходит после первого кадра (app/audio.script).
Готовые WebP хранятся в build/web и пересчитываются, только когда меняется исходник."""
import concurrent.futures as cf, glob, hashlib, json, os, re, shutil, struct, subprocess, sys, time, zipfile
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
CACHE = os.path.join(ROOT, "build", "web")
ATLAS = {"ui": ("art/ui", "ui", 16, 86), "forest": ("art/forest", "forest", 32, 80), "cards": ("art/forest", "cards", 64, 80)}  # папка, атлас, до скольки точек ужать в архиве (у каждого своё), качество
ARENA_Q, FIRST = 82, ("forest_", "mist")  # качество арен; что нужно до первого кадра
for home in filter(None, [os.environ.get("DEFOLD_HOME"), "D:/Programs/Defold", "C:/Program Files (x86)/Defold", "C:/Program Files/Defold", os.path.join(os.environ.get("LOCALAPPDATA", ""), "Defold")]):
    java, jar = glob.glob(home + "/packages/jdk-*/bin/java.exe"), glob.glob(home + "/packages/defold-*.jar")
    if java and jar:
        break
else:
    sys.exit("Defold не найден: укажите папку в DEFOLD_HOME")
if not shutil.which("ffmpeg"):
    sys.exit("ffmpeg не найден: он переводит картинки в WebP")
RELEASE, BENCH = "--release" in sys.argv, "--bench" in sys.argv
t, out = time.time(), os.path.join(ROOT, "dist", "bundle")
os.makedirs(CACHE, exist_ok=True)


def text(path, s):
    with open(path, "w", encoding="utf-8", newline="\n") as h:
        h.write(s)
    return path


def bob(settings, *args):
    r = subprocess.run([java[0], "-cp", jar[0], "com.dynamo.bob.Bob", "--root", ROOT, "--platform", "wasm-web", "--architectures", "wasm-web", "--archive", "--texture-compression", "true",
                        "--variant", "release" if RELEASE else "debug", "--settings", settings, *([] if glob.glob(ROOT + "/.internal/lib/*.zip") else ["resolve"]), *args], cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace")
    if r.returncode:
        sys.exit((r.stdout + r.stderr)[-4000:])


def profiles(name, sizes):
    """Настройки картинок только для этой сборки: без сжатия, атласы ужаты до sizes."""
    one = 'profiles {\n  name: "%s"\n  platforms {\n    os: OS_ID_GENERIC\n    formats { format: TEXTURE_FORMAT_RGBA compressor: "Uncompressed" compressor_preset: "UNCOMPRESSED" }\n    mipmaps: false\n    max_texture_size: %d\n  }\n}\n'
    paths = "".join('path_settings { path: "/%s/%s.atlas" profile: "%s" }\n' % (ATLAS[n][0], ATLAS[n][1], n) for n in sizes) + 'path_settings { path: "**" profile: "plain" }\n'
    text(os.path.join(ROOT, "build", "web", name + ".texture_profiles"), paths + "".join(one % (n, k) for n, k in sizes.items()) + one % ("plain", 0))
    return "[graphics]\ntexture_profiles = /build/web/%s.texture_profiles\n" % name


def ffmpeg(args, data, dst):
    r = subprocess.run(["ffmpeg", "-v", "error", "-y", *args, "-c:v", "libwebp", "-compression_level", "6", dst + ".tmp.webp"], input=data, capture_output=True)
    if r.returncode:
        sys.exit("ffmpeg: " + r.stderr.decode("utf-8", "replace")[-600:])
    os.replace(dst + ".tmp.webp", dst)


def texture(path):
    """Ширина, высота и точки из собранной движком картинки."""
    d = open(path, "rb").read()
    n = struct.unpack("<I", d[:4])[0]
    q, at, v = [], 6, 0
    while len(q) < 2:  # заголовок начинается с ширины и высоты
        at, v, shift = at + 1, 0, 0
        while True:
            v |= (d[at] & 127) << shift
            at, shift = at + 1, shift + 7
            if not d[at - 1] & 128:
                break
        q.append(v)
    return q[0], q[1], d[4 + n:]


def atlases():
    """Полные атласы: расположение картинок считает движок, поэтому точки берутся из его же сборки."""
    h = hashlib.sha1((repr(ATLAS) + jar[0]).encode())
    for p in sorted(glob.glob(ROOT + "/art/ui/**", recursive=True) + glob.glob(ROOT + "/art/forest/**", recursive=True)):
        if os.path.isfile(p):
            h.update(os.path.relpath(p, ROOT).encode() + open(p, "rb").read())
    d = os.path.join(CACHE, "atlas_" + h.hexdigest()[:12])
    if not os.path.exists(d + "/ok"):
        for old in glob.glob(CACHE + "/atlas_*"):
            shutil.rmtree(old)
        os.makedirs(d)
        bob(text(CACHE + "/full.ini", profiles("full", {})), "build")
        def one(n):
            w, hh, px = texture(os.path.join(ROOT, "build", "default", ATLAS[n][0], ATLAS[n][1] + ".texturec"))
            if len(px) != w * hh * 4:
                sys.exit("атлас %s: %d байт вместо %d" % (n, len(px), w * hh * 4))
            ffmpeg(["-f", "rawvideo", "-pix_fmt", "rgba", "-s", "%dx%d" % (w, hh), "-i", "-", "-vf", "format=gbrap,unpremultiply=inplace=1,format=bgra", "-quality", str(ATLAS[n][3]), "-preset", "drawing"], px, "%s/%s.webp" % (d, n))
        with cf.ThreadPoolExecutor(3) as ex:
            list(ex.map(one, ATLAS))
        text(d + "/ok", "")
    return {"atlas/%s.webp" % n: "%s/%s.webp" % (d, n) for n in ATLAS}


def arenas():
    """Арены вверх ногами: видеокарта считает строки снизу, а движок такие картинки не переворачивает."""
    os.makedirs(CACHE + "/arenas", exist_ok=True)
    def one(p):
        name, alpha = os.path.splitext(os.path.basename(p))[0], p.endswith(".png")
        dst = "%s/arenas/%s.%s.webp" % (CACHE, name, hashlib.sha1(open(p, "rb").read() + b"flip%d" % ARENA_Q).hexdigest()[:10])
        if not os.path.exists(dst):
            for old in glob.glob("%s/arenas/%s.*" % (CACHE, name)):
                os.remove(old)
            ffmpeg(["-i", p, "-vf", "vflip,format=" + ("bgra" if alpha else "yuv420p"), "-quality", str(ARENA_Q)], None, dst)
        return "arenas/%s.webp" % name, dst
    with cf.ThreadPoolExecutor(6) as ex:
        return dict(ex.map(one, sorted(glob.glob(ROOT + "/art/arenas/*.*g"))))


def sounds():
    """Короткие звуки одной пачкой, голоса арен по одному."""
    q, head, body = {}, [], b""
    for p in sorted(glob.glob(ROOT + "/art/audio/*.ogg")):
        name = os.path.splitext(os.path.basename(p))[0]
        if name.startswith("amb_"):
            q["sounds/%s.ogg" % name] = p
        else:
            data = open(p, "rb").read()
            head.append("%s:%d" % (name, len(data)))
            body += data
    with open(CACHE + "/pack.bin", "wb") as h:
        h.write(",".join(head).encode() + b"\n" + body)
    return {**q, "sounds/pack.bin": CACHE + "/pack.bin"}


near = {**atlases(), **arenas(), **sounds()}
shutil.rmtree(out, ignore_errors=True)
bob(text(CACHE + "/web.ini", profiles("tiny", {n: v[2] for n, v in ATLAS.items()}) + "[project]\ncustom_resources = \n" + ("[game]\nbench = 1\n" if BENCH else "")), "--bundle-output", out, "build", "bundle")
src = os.path.dirname(glob.glob(out + "/*/index.html")[0])
for name in ("engine_template.html", ".gitattributes"):
    if os.path.exists(os.path.join(src, name)):
        os.remove(os.path.join(src, name))
for name, p in near.items():
    os.makedirs(os.path.dirname(os.path.join(src, name)), exist_ok=True)
    shutil.copyfile(p, os.path.join(src, name))
# страница узнаёт из сборки, что качать сразу и какие заготовки атласов чем заменить
html = open(src + "/index.html", encoding="utf-8").read()
for mark in ("playgama-bridge.js", "dmloader.js", "slingReady", "{/*files*/}", "{/*atlases*/}", "[/*pieces*/]", "'/*archive*/'"):
    if mark not in html:
        sys.exit("В index.html нет «%s»" % mark)
first = {n: os.path.getsize(p) for n, p in near.items() if n.startswith("atlas/") or n.startswith("arenas/") and os.path.basename(n).startswith(FIRST)}
keys = {}
for n in ATLAS:
    w, h, px = texture(os.path.join(ROOT, "build", "default", ATLAS[n][0], ATLAS[n][1] + ".texturec"))
    keys["%dx%d" % (w, h)] = "atlas/%s.webp" % n
if len(keys) != len(ATLAS) or max(int(k.split("x")[0]) for k in keys) > 64:
    sys.exit("Заготовки атласов не различить по размеру: %s" % keys)
archive = open(src + "/archive/archive_files.json", encoding="utf-8").read()
html = html.replace("{/*files*/}", json.dumps(first, separators=(",", ":"))).replace("{/*atlases*/}", json.dumps(keys, separators=(",", ":"))).replace("'/*archive*/'", json.dumps(archive))
html = html.replace("[/*pieces*/]", json.dumps(["archive/" + p["name"] for f in json.loads(archive)["content"] for p in f["pieces"]], separators=(",", ":")))
text(src + "/index.html", html)
# игра может быть открыта в браузере: старое убирается по файлам, папка остаётся
dest = os.path.join(ROOT, "dist", "bench" if BENCH else "web" if RELEASE else "debug")
shutil.copytree(src, dest, dirs_exist_ok=True)
for base, _, fs in os.walk(dest):
    for f in fs:
        if not os.path.exists(os.path.join(src, os.path.relpath(os.path.join(base, f), dest))):
            os.remove(os.path.join(base, f))
files = {os.path.relpath(os.path.join(base, f), dest).replace("\\", "/"): os.path.join(base, f) for base, _, fs in os.walk(dest) for f in fs}
size = lambda l: sum(map(os.path.getsize, l)) / 1048576
late = [p for n, p in files.items() if re.match("(arenas|music|sounds)/", n) and n not in first]
print("%s: %.1f МБ, до первого кадра %.1f МБ, %.0f с" % (dest, size(files.values()), size(files.values()) - size(late), time.time() - t))
if "--zip" in sys.argv:
    path = os.path.join(ROOT, "slingwood_yandex.zip")
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for n in sorted(files):
            z.write(files[n], n)
    print("%s: %.1f МБ" % (path, os.path.getsize(path) / 1048576))
