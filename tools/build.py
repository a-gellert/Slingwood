#!/usr/bin/env python3
"""Сборка для браузера.
  python tools/build.py              отладочная, для проверок      -> dist/debug
  python tools/build.py --release    для игроков                   -> dist/web
  python tools/build.py --release --bench   движок для игроков, но с командами проверок -> dist/bench
  python tools/build.py --release --zip     ещё и архив для загрузки на площадку, index.html в корне
Арены и музыка лежат рядом со страницей (webres/web), игра докачивает их сама."""
import glob, os, re, shutil, subprocess, sys, time, zipfile
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
for home in filter(None, [os.environ.get("DEFOLD_HOME"), "D:/Programs/Defold", "C:/Program Files (x86)/Defold", "C:/Program Files/Defold", os.path.join(os.environ.get("LOCALAPPDATA", ""), "Defold")]):
    java, jar = glob.glob(home + "/packages/jdk-*/bin/java.exe"), glob.glob(home + "/packages/defold-*.jar")
    if java and jar:
        break
else:
    sys.exit("Defold не найден: укажите папку в DEFOLD_HOME")
RELEASE, BENCH = "--release" in sys.argv, "--bench" in sys.argv
t, out = time.time(), os.path.join(ROOT, "dist", "bundle")
extra = []
if BENCH:
    os.makedirs(os.path.join(ROOT, "build"), exist_ok=True)
    open(os.path.join(ROOT, "build", "bench.ini"), "w").write("[game]\nbench = 1\n")
    extra = ["--settings", os.path.join(ROOT, "build", "bench.ini")]
shutil.rmtree(out, ignore_errors=True)
r = subprocess.run([java[0], "-cp", jar[0], "com.dynamo.bob.Bob", "--root", ROOT, "--platform", "wasm-web", "--architectures", "wasm-web", "--archive", "--texture-compression", "true",
                    "--variant", "release" if RELEASE else "debug", *extra, "--bundle-output", out, *([] if glob.glob(ROOT + "/.internal/lib/*.zip") else ["resolve"]), "build", "bundle"], cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace")
if r.returncode:
    sys.exit((r.stdout + r.stderr)[-4000:])
html = open(glob.glob(out + "/*/index.html")[0], encoding="utf-8").read()
for text in ("playgama-bridge.js", "dmloader.js", "slingReady"):
    if text not in html:
        sys.exit("В index.html нет «%s»" % text)
dest = os.path.join(ROOT, "dist", "bench" if BENCH else "web" if RELEASE else "debug")
# игра может быть открыта в браузере: старое убирается по файлам, папка остаётся
src = os.path.dirname(glob.glob(out + "/*/index.html")[0])
for name in ("engine_template.html", ".gitattributes"):
    if os.path.exists(os.path.join(src, name)):
        os.remove(os.path.join(src, name))
shutil.copytree(src, dest, dirs_exist_ok=True)
for base, _, fs in os.walk(dest):
    for f in fs:
        if not os.path.exists(os.path.join(src, os.path.relpath(os.path.join(base, f), dest))):
            os.remove(os.path.join(base, f))
files = [os.path.join(base, f) for base, _, fs in os.walk(dest) for f in fs]
size = lambda l: sum(map(os.path.getsize, l)) / 1048576
late = [f for f in files if re.search(r"[\\/](arenas|music)[\\/]", f)]
print("%s: %.1f МБ, до первого боя %.1f МБ, %.0f с" % (dest, size(files), size(files) - size(late), time.time() - t))
if "--zip" in sys.argv:
    path = os.path.join(ROOT, "slingwood_yandex.zip")
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for f in sorted(files):
            z.write(f, os.path.relpath(f, dest).replace("\\", "/"))
    print("%s: %.1f МБ" % (path, os.path.getsize(path) / 1048576))
