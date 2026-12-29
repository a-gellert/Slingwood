#!/usr/bin/env python3
"""Собирает звук игры из скачанных записей CC0.

    python -I -B tools/build_audio.py <папка с записями>[;<ещё папка>] [имя ...]

Пишет: art/audio/<имя>.ogg и <имя>.sound, art/audio/CREDITS.md, app/audio.go, src/data/gen/sounds.lua.
Музыка кладётся в webres/web/music: игра докачивает её отдельно от главного архива.

В папке с записями — по каталогу на запись (имя = slug на OpenGameArt или fs_<номер> на freesound).
Внутри каталога — скачанные файлы (zip распакованы в x/) и _meta.json: {"url", "author", "lic", "title"}.
Нужны только Python и ffmpeg. Содержимое записей только читается.
"""
import array, concurrent.futures as cf, json, math, os, re, subprocess, sys, tempfile, wave

GAME = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
OUT, MUS = os.path.join(GAME, "art", "audio"), os.path.join(GAME, "webres", "web", "music")
SRC = [os.path.abspath(q) for q in sys.argv[1].split(";")] if len(sys.argv) > 1 else []
SR = 32000          # звуки и атмосфера: моно 32 кГц
MSR = 44100         # музыка: стерео 44.1 кГц
PEAK_SFX, PEAK_MUS, PEAK_AMB = -1.5, -2.0, -3.0
MUSIC_LUFS, AMB_LUFS = -15.0, -21.0
MUSIC_RATE = "72k"


def src(f):
    """Запись из первой папки, где она есть."""
    return next((p for p in (os.path.join(d, f) for d in SRC) if os.path.exists(p)), None) or sys.exit("нет записи " + f)


# ---------- короткие имена файлов ----------
def B(n): return "100-cc0-sfx/x/%s.ogg" % n
def B2(n): return "100-cc0-sfx-2/x/sfx100v2_%s.ogg" % n
def MW(n): return "100-cc0-metal-and-wood-sfx/x/%s.ogg" % n
def WAT(n): return "40-cc0-water-splash-slime-sfx/x/%s.ogg" % n
def HIT(n): return "75-cc0-breaking-falling-hit-sfx/x/bfh1_%s.ogg" % n
def DIG(n): return "63-digital-sound-effects-lasers-phasers-space-etc/x/%s.mp3" % n
def BANG(n): return "25-cc0-bang-firework-sfx/x/%s.ogg" % n
def MUD(n): return "25-cc0-mud-sfx/x/mud_%s.ogg" % n
def LP(n): return "30-cc0-sfx-loops/x/%s.ogg" % n
def UI(n): return "ui-sound-effects-button-clicks-user-feedback-notifications/x/ui_wav/%s.wav" % n
def KI(n): return "interface-sounds/x/Audio/%s.ogg" % n
def JG(k, n): return "85-short-music-jingles/x/OGG/jingles_%s/jingles_%s%02d.ogg" % (k, k, n)
def FS(i): return "fs_%d/a.mp3" % i
def MAG(n): return "magic-spell-sfx/%s.ogg" % n
def RPG(n): return "rpg-sound-pack/x/RPG Sound Pack/%s.wav" % n
def MECH(n): return "mechanical-sounds/%s.wav" % n
def SW(n): return "swishes-sound-pack/x/swishes/swish-%d.wav" % n
def ICE(n): return "ice-breakingshattering/x/IceShatters/LedasLuzta%s.ogg" % n
def CR(n): return "80-cc0-creature-sfx/x/%s.ogg" % n
def RP(n): return "80-cc0-rpg-sfx/x/%s.ogg" % n


DING, CHIMES = UI("Ding"), UI("chimes")
SPARK = "electricity-sound-effects-0/continuousspark.wav"
ZAP = "electricity-sound-effects-0/spark.wav"
BOING, BOING2 = "boings/bung_01.mp3", "boings/bing_02.mp3"
BUBBLE = "bubble-sound-effects/bubbles-single2.wav"
BUBBLES = "bubble-sound-effects/bubbles-loop1-amp.wav"
WHISTLE = FS(497093)
FLAME = FS(813328)
WIND = "wind-whoosh-loop/wind woosh loop.ogg"
BOW = FS(384918)
CROW, CROW2 = "crow/crow_0.ogg", "crow-caw/crow_caw.wav"
CREAK = "tree-creaking/tree_creak_0.ogg"
HORN, HORN3 = "their-coming-generic-horn-sound/theircoming_0.ogg", "their-coming-generic-horn-sound/theircoming3_0.ogg"
DRUMS = "horde-war-drums-loop/horde_war_drums_by_william_hector.wav"
CACKLE = "witch-cackle/witch_cackle-1_0.ogg"


def L(f, speed=1.0, vol=1.0, at=0, flt="", ss=None, dur=None, fade=None):
    """Слой: файл, скорость, громкость (после выравнивания пика), задержка мс, фильтр, начало и длина в источнике."""
    return dict(f=f, speed=speed, vol=vol, at=at, flt=flt, ss=ss, dur=dur, fade=fade)


def T(f0, f1, dur, vol=1.0, at=0):
    """Низкий удар, синтезируется здесь же: синус с падающей частотой."""
    return dict(f=None, thump=(f0, f1, dur), vol=vol, at=at)


# имя: (длина, с; слои)
S = {
    # ---------- рогатка и удары ----------
    "pull": (0.42, [L(MW("wood_squeak_01"), 0.75, 1.0, dur=0.38), L(CREAK, 1.5, 0.6, ss=1.0, dur=0.38, fade=0.15)]),
    "fling": (0.42, [L(KI("pluck_001"), 0.42, 1.0, dur=0.3), L(SW(9), 1.1, 0.9), L(MW("wood_hit_04"), 1.0, 0.8, dur=0.14), L(SW(3), 0.8, 0.4)]),
    "hit": (0.26, [L(HIT("hit_02"), 1.0, 1.0, flt="lowpass=f=4500"), L(MW("wood_hit_02"), 1.0, 0.55), T(180, 75, 0.12, 0.55)]),
    "hit_big": (0.65, [L(B("slam_04"), 0.82, 1.0), L(MW("wood_cracking_01"), 0.95, 0.65, dur=0.3), T(125, 38, 0.45, 1.0), L(HIT("hit_05"), 0.72, 0.8)]),
    "stone": (0.5, [L(HIT("rock_hit_01"), 0.8, 1.0, flt="lowpass=f=5000"), L(RP("stones_02"), 0.9, 0.7, dur=0.4), T(120, 45, 0.25, 0.9)]),
    "peck": (0.16, [L(MW("wood_hit_03"), 1.7, 0.9, dur=0.12), L(KI("tick_001"), 0.8, 0.6), T(260, 140, 0.05, 0.3)]),
    "slash": (0.34, [L(SW(7), 1.2, 1.0), L(RP("blade_02"), 1.0, 0.7, dur=0.3)]),
    "tower": (0.55, [L(HIT("rock_breaking_03"), 0.95, 0.9, flt="lowpass=f=5000", dur=0.45), L(MW("wood_slam_02"), 0.8, 0.8), T(110, 40, 0.35, 1.0)]),
    "floor": (2.2, [T(110, 28, 1.3, 1.0), L(B("slam_04"), 0.55, 0.9, flt="aecho=0.8:0.7:90|170|290:0.45|0.3|0.2"), L(HIT("rock_breaking_01"), 0.75, 0.9, 40, flt="lowpass=f=4000"),
                    L(HIT("rock_falling_03"), 0.8, 0.8, 220), L(MW("wood_falling_03"), 0.8, 0.8, 160), L(HIT("wood_breaking_02"), 0.8, 0.8, 30), L(HIT("rock_falling_06"), 0.9, 0.6, 700)]),
    "bump": (0.32, [L(HIT("hit_05"), 1.15, 1.0, flt="lowpass=f=4500"), T(170, 70, 0.14, 0.7), L(B("plop_01"), 0.8, 0.25)]),
    "tap": (0.16, [L(MW("wood_hit_07"), 1.4, 1.0, dur=0.12), L(RP("stones_01"), 1.5, 0.3, dur=0.12)]),
    "land": (0.3, [T(120, 55, 0.18, 0.9), L(B2("hit_01"), 0.75, 1.0, flt="lowpass=f=1800"), L(RPG("inventory/cloth-heavy"), 1.0, 0.35, dur=0.28)]),
    "land_big": (0.6, [T(95, 34, 0.45, 1.0), L(B("slam_02"), 0.7, 0.8, flt="lowpass=f=2200"), L(RP("stones_03"), 0.8, 0.5, 40, dur=0.4)]),
    # ---------- голоса ----------
    "caw": (0.34, [L(CROW, 1.0, 1.0, dur=0.32, fade=0.08)]),
    "caws": (0.85, [L(CROW, 1.12, 1.0, dur=0.3, fade=0.08), L(CROW2, 1.25, 0.6, 180), L(CROW, 0.92, 0.8, 330, dur=0.34, fade=0.08), L(CROW, 1.25, 0.6, 520, dur=0.28, fade=0.08)]),
    "croak": (0.6, [L("ribbit-frog-sounds/ribbit_02.mp3", 0.7, 1.0, flt="volume=12dB"), L(CR("burble_01"), 0.8, 0.5, dur=0.5, fade=0.2)]),
    "cackle": (1.15, [L(CACKLE, 0.95, 1.0, flt="aecho=0.8:0.5:60|130:0.25|0.15")]),
    "growl": (0.75, [L(CR("troll_02"), 0.85, 1.0), L(CR("grunt_01"), 0.7, 0.5, dur=0.6, fade=0.2)]),
    "rumble": (0.9, [L(CR("roar_02"), 0.6, 0.7, flt="lowpass=f=1800"), L(RP("stones_04"), 0.7, 0.9, dur=0.8, fade=0.3), T(80, 40, 0.6, 0.6)]),
    "creak": (0.7, [L(CREAK, 1.1, 1.0, ss=2.2, dur=0.65, fade=0.25), L(MW("wood_squeak_02"), 0.8, 0.6, 60, dur=0.4)]),
    "slime": (0.5, [L(WAT("slime_05"), 0.9, 1.0), L(MUD("04"), 1.0, 0.6), L(WAT("slime_02"), 0.8, 0.5, 60)]),
    "mimic": (0.55, [L(B("wooded_box_open"), 1.2, 0.8, dur=0.3), L(CR("eat_01"), 0.85, 0.9, 120), L(MW("lock_open_01"), 1.0, 0.4, dur=0.2)]),
    "bat": (0.45, [L(CR("bug_02"), 1.3, 0.5, dur=0.35), L(SW(3), 0.9, 0.9), L(SW(7), 0.9, 0.7, 130)]),
    # ---------- умения ----------
    "spell": (0.5, [L(RP("spell_fire_03"), 1.1, 0.9, dur=0.45, fade=0.2), L(MAG("magical_3"), 1.5, 0.45, dur=0.4, fade=0.2), L(SW(7), 1.3, 0.4)]),
    "boom": (1.1, [L(BANG("bang_03"), 0.8, 1.0, flt="lowpass=f=3500"), L(B("slam_02"), 0.7, 0.65), T(100, 36, 0.7, 0.8), L(FLAME, 1.2, 0.6, 30, flt="lowpass=f=4000,afade=t=in:d=0.05", ss=4.0, dur=0.9, fade=0.5)]),
    "brew": (1.4, [L(BANG("cannon_02"), 0.75, 0.9, flt="lowpass=f=2500"), T(95, 32, 0.9, 1.0), L(WAT("splash_07"), 0.75, 0.9, 40), L(BUBBLES, 0.9, 0.6, 200, ss=0.3, dur=1.0, fade=0.5), L(B("pot_01"), 0.7, 0.6)]),
    "drip": (0.24, [L(B("pot_02"), 1.1, 0.8, dur=0.2), L(BUBBLE, 1.3, 0.8, dur=0.2), L(KI("tick_002"), 0.8, 0.4)]),
    "freeze": (0.95, [L("freeze-spell-0/freeze.wav", 1.4, 0.8, dur=0.9, fade=0.35), L(ICE("4"), 1.1, 0.7, 60), L(KI("glass_005"), 1.2, 0.35, 200)]),
    "snap": (0.5, [L(CR("eat_03"), 0.8, 1.0), L(SW(7), 0.9, 0.7), L(MW("wood_cracking_02"), 1.1, 0.7, 60, dur=0.2), T(150, 60, 0.15, 0.6, 50)]),
    "boing": (0.45, [L(BOING, 0.85, 1.0), L(WAT("slime_02"), 0.9, 0.5), L(B("plop_02"), 0.7, 0.5)]),
    "jelly": (0.45, [L(BOING2, 0.7, 0.8, flt="vibrato=f=9:d=0.5"), L(WAT("slime_02"), 0.9, 0.7), L(MUD("09"), 1.0, 0.4)]),
    "splash": (0.6, [L(WAT("splash_05"), 0.95, 1.0, dur=0.55, fade=0.25)]),
    "splat": (0.6, [L(MUD("12"), 0.85, 1.0), L(WAT("slime_08"), 0.8, 0.7), L(MUD("18"), 0.9, 0.6, 120)]),
    "mana": (0.4, [L(DING, 1.26, 0.8), L(RP("item_gem_02"), 1.1, 0.7), L(MAG("magical_6_0"), 1.8, 0.3, dur=0.35, fade=0.2)]),
    "hum": (0.8, [L(MAG("magical_1_0"), 0.6, 1.0, flt="lowpass=f=1500", dur=0.78, fade=0.3), T(70, 60, 0.7, 0.4)]),
    # ---------- арены ----------
    "sweep": (1.5, [L(SW(9), 0.32, 1.0), L(WIND, 1.4, 0.7, flt="highpass=f=300,afade=t=in:d=0.2", ss=2.5, dur=1.3, fade=0.6), L(B("paper_03"), 0.6, 0.5, 100, dur=0.9, fade=0.4), L(SW(9), 0.42, 0.7, 420)]),
    "gust": (2.4, [L(WIND, 1.1, 1.0, flt="lowpass=f=3500,afade=t=in:d=0.5", ss=1.0, dur=2.35, fade=1.0), L(CR("howl"), 0.5, 0.25, 300, flt="lowpass=f=1500,aecho=0.8:0.6:200|400:0.4|0.3")]),
    "bubbles": (1.6, [L(BUBBLES, 0.8, 1.0, ss=0.2, dur=1.5, fade=0.6), L("swamp-environment-audio/x/bubbling_2.ogg", 1.0, 0.8, 100, dur=1.3, fade=0.4)]),
    "gears": (1.1, [L(CREAK, 0.8, 0.8, ss=0.3, dur=1.0, fade=0.3), L(MW("tools_03"), 0.7, 0.8, dur=0.5), L(MECH("lightclunk1"), 0.7, 0.9, 80), L(MECH("lightclunk2"), 0.65, 0.9, 420), L(MECH("lightclunk1"), 0.7, 0.8, 760)]),
    "light": (1.7, [L(MAG("magical_1_0"), 0.75, 1.0, dur=1.6, fade=0.7), L(SW(9), 0.3, 0.5, flt="areverse"), L(CHIMES, 0.7, 0.35, 200, dur=1.3, fade=0.6)]),
    "horn": (2.0, [L(HORN3, 1.0, 1.0, dur=1.95, fade=0.7), L(DRUMS, 1.0, 0.55, 0, dur=1.6, fade=0.5)]),
    "drum": (0.55, [T(95, 48, 0.45, 1.0), L(MW("wood_slam_03"), 0.6, 0.6, flt="lowpass=f=1500")]),
    "alarm": (1.3, [L(HORN, 1.3, 1.0, dur=1.25, fade=0.4), T(90, 45, 0.5, 0.6)]),
    # ---------- гибель ----------
    "die_wood": (0.8, [L(HIT("wood_breaking_02"), 0.9, 1.0), L(MW("wood_falling_02"), 1.0, 0.7, 100, dur=0.6), T(120, 50, 0.25, 0.6)]),
    "die_stone": (0.9, [L(HIT("rock_breaking_02"), 0.85, 1.0, flt="lowpass=f=5000"), L(HIT("rock_falling_04"), 0.9, 0.8, 120, dur=0.7, fade=0.3), T(100, 40, 0.35, 0.7)]),
    "die_goo": (0.6, [L(MUD("16"), 0.9, 1.0), L(WAT("splash_10"), 1.1, 0.6), L(B("plop_02"), 0.7, 0.6, 60)]),
    "die_bird": (0.45, [L(CROW2, 1.15, 0.8), L(SW(3), 0.8, 0.9), L(RPG("inventory/cloth"), 1.0, 0.5, dur=0.35)]),
    "die_leaf": (0.6, [L(MW("wood_cracking_04"), 1.0, 0.8, dur=0.3), L(B("paper_04"), 0.8, 0.9, dur=0.45), L(MUD("07"), 0.9, 0.5)]),
    "die_smoke": (0.9, [L(CR("scream_01"), 1.0, 0.6, flt="lowpass=f=4000,aecho=0.8:0.6:90|180:0.4|0.25"), L(SW(9), 0.5, 0.9), L(FLAME, 1.6, 0.4, ss=8.0, dur=0.6, fade=0.4)]),
    # ---------- меню ----------
    "click": (0.12, [L(MW("wood_hit_03"), 1.15, 1.0, dur=0.1), L(KI("click_001"), 0.8, 0.5)]),
    "back": (0.16, [L(MW("wood_hit_07"), 0.85, 1.0, dur=0.14)]),
    "deny": (0.34, [L(MW("wood_hit_01"), 0.6, 0.9, dur=0.14), L(MW("wood_hit_01"), 0.5, 0.9, 120, dur=0.18)]),
    "page": (0.4, [L(RP("book_02"), 1.1, 1.0, dur=0.38, fade=0.15)]),
    "card": (0.26, [L(B("paper_02"), 1.3, 0.6, flt="highpass=f=300", dur=0.2), L(MW("wood_hit_03"), 1.4, 0.7, 40, dur=0.1)]),
    "take": (0.55, [L(RP("item_misc_02"), 1.0, 0.7, dur=0.4), L(DING, 0.75, 0.7, 40), L(DING, 1.0, 0.8, 130)]),
    "tick": (0.07, [L(KI("tick_002"), 0.8, 1.0)]),
    "coins": (0.9, [L(RP("item_coins_01"), 1.0, 1.0), L(RP("item_coins_03"), 1.1, 0.8, 180), L(RPG("inventory/coin3"), 1.0, 0.7, 380), L(RP("item_coins_04"), 1.2, 0.6, 480)]),
    "gems": (0.85, [L(RP("item_gem_01"), 1.0, 1.0), L(RP("item_gem_03"), 1.1, 0.9, 130), L(RP("item_gem_04"), 1.25, 0.8, 280), L(MAG("magical_5"), 1.5, 0.35, 60, dur=0.7, fade=0.4)]),
    "chest": (1.3, [L(RP("lock_02"), 1.0, 0.9, dur=0.3), L(B("wooded_box_open"), 0.75, 1.0, 160, dur=0.8), L(CREAK, 1.3, 0.5, 170, ss=2.0, dur=0.5), L(MAG("magical_3"), 0.9, 0.7, 420, dur=0.85, fade=0.45), T(90, 45, 0.4, 0.6, 400)]),
    "card1": (0.3, [L(SW(3), 1.0, 1.0), L(B("paper_02"), 1.1, 0.6, flt="highpass=f=400", dur=0.2)]),
    "card2": (0.6, [L(SW(3), 0.9, 1.0), L(DING, 0.75, 0.6, 70), L(DING, 1.125, 0.6, 150), L(B("paper_02"), 1.1, 0.4, dur=0.2)]),
    "card3": (1.4, [L(SW(9), 0.6, 0.9), T(95, 42, 0.5, 0.7, 90), L(MAG("magical_3"), 0.9, 0.8, 100), L(CHIMES, 0.85, 0.5, 150, dur=1.1, fade=0.5), L(DING, 0.75, 0.6, 100), L(DING, 0.945, 0.6, 190), L(DING, 1.125, 0.7, 280)]),
    "new_card": (2.2, [L(HORN3, 1.12, 0.8, dur=1.9, fade=0.8), T(95, 42, 0.5, 0.8), L(CHIMES, 0.9, 0.45, 250, dur=1.5, fade=0.7), L(MAG("magical_5"), 0.9, 0.5, 200), L(DING, 1.125, 0.5, 500)]),
    "upgrade": (1.0, [L(MW("hammer_02"), 0.9, 1.0, dur=0.2), L(MW("hammer_02"), 1.0, 1.0, 200, dur=0.2), L(DING, 0.75, 0.6, 380), L(DING, 1.125, 0.7, 460), L(MAG("magical_5"), 1.1, 0.6, 380, dur=0.6, fade=0.3)]),
    "buy": (0.7, [L(RP("item_coins_02"), 1.0, 1.0), L(RPG("inventory/coin2"), 1.0, 0.8, 160), L(MW("wood_hit_05"), 1.0, 0.6, 300, dur=0.15)]),
    "star": (0.6, [L(HIT("metal_hit_02"), 0.9, 0.7, dur=0.2), L(DING, 1.0, 0.8), L(DING, 1.5, 0.7, 70), T(140, 60, 0.15, 0.6)]),
    "win": (3.6, [L(HORN3, 1.0, 1.0, dur=3.0, fade=1.2), L(HORN3, 1.26, 0.6, 500, dur=2.6, fade=1.2), L(DRUMS, 1.0, 0.8, 0, dur=3.3, fade=1.0), L(CHIMES, 0.8, 0.35, 900, dur=2.2, fade=1.0), L(DING, 0.75, 0.4, 900), L(DING, 1.125, 0.4, 1150), L(DING, 1.5, 0.4, 1400)]),
    "lose": (3.0, [L(HORN, 0.72, 0.9, dur=2.6, fade=1.2), L(B("gong_02"), 0.6, 0.6, 0, dur=2.6, fade=1.4), L(CREAK, 0.7, 0.4, 700, ss=1.5, dur=1.4, fade=0.6), L(CROW, 0.85, 0.5, 1900, dur=0.4, fade=0.1)]),
}

# перегруз с мягким ограничением: делает плотнее звуки из одного резкого щелчка
DRIVE = {"hit": 1.7, "hit_big": 2.0, "stone": 1.6, "tower": 1.7, "floor": 1.6, "boom": 1.9, "brew": 1.7, "land": 1.4, "land_big": 1.6, "bump": 1.6, "drum": 1.5, "die_stone": 1.5, "die_wood": 1.4}

# атмосфера: файл, начало, длина петли, перехлёст, фильтр, выравнивание громкости (0..1)
AMB = {
    "amb_forest": ("crickets-ambient-noise-loopable/crickets_1.mp3", 0.2, 9.5, 1.0, "highpass=f=200,lowpass=f=7000", 0.0),
    "amb_cave": ("dripping-water-loop/atmosbasement.mp3_.flac", 0.5, 14.0, 1.5, "highpass=f=60", 0.1),
    "amb_wind": (FS(841982), 2.0, 11.0, 1.5, "highpass=f=80,lowpass=f=4000", 0.3),
    "amb_swamp": ("swamp-environment-audio/swamp.ogg", 4.0, 14.0, 1.5, "highpass=f=80", 0.1),
    "amb_fire": (FLAME, 3.0, 10.0, 1.0, "highpass=f=60,lowpass=f=7000", 0.2),
    "amb_tomb": ("loopable-dungeon-ambience/dungeon_ambient_1_0.ogg", 20.0, 16.0, 2.0, "highpass=f=40", 0.2),
}

# музыка: файл, начало (с), длина петли (с; None — файл целиком, он уже петля; "end" — до тишины в конце)
MUSIC = {
    "music_menu": ("dark-forest-theme/GameMusic_ForestTheme_24_0.mp3", 0, "end"),
    "music_battle": ("medieval-battle/battle_8.mp3", 0, "end"),
    "music_dark": ("orcs-victorious/orcs_victorious_2024.ogg", 0, "end"),
}
TITLES = {}


def run(args):
    r = subprocess.run(args, capture_output=True)
    if r.returncode:
        raise SystemExit(" ".join(args) + "\n" + r.stderr.decode("utf-8", "replace"))
    return r


def decode(path, sr, ch, filters="", ss=None, dur=None):
    a = ["ffmpeg", "-v", "error"] + (["-ss", str(ss)] if ss is not None else []) + (["-t", str(dur)] if dur else [])
    a += ["-i", path, "-vn"] + (["-af", filters] if filters else []) + ["-ac", str(ch), "-ar", str(sr), "-f", "f32le", "-"]
    x = array.array("f")
    x.frombytes(run(a).stdout)
    return x


def top(x):
    return max(max(x), -min(x)) or 1e-9


def trim(x, db=-34):
    """Срезает тишину в начале."""
    t = top(x) * 10 ** (db / 20)
    i = next((i for i, v in enumerate(x) if abs(v) > t), 0)
    return x[max(0, i - 16):]


def thump(f0, f1, dur):
    n, ph, x = int(dur * SR), 0.0, array.array("f")
    for i in range(n):
        t = i / n
        ph += 2 * math.pi * f0 * (f1 / f0) ** t / SR
        x.append(math.sin(ph) * min(1.0, i / (0.003 * SR)) * (1 - t) ** 2)
    return x


def layer(l):
    if l["f"] is None:
        x = thump(*l["thump"])
    else:
        f = []
        if l["speed"] != 1.0:
            f += ["aresample=%d" % SR, "asetrate=%d" % round(SR * l["speed"]), "aresample=%d" % SR]
        if l["flt"]:
            f.append(l["flt"])
        x = trim(decode(src(l["f"]), SR, 1, ",".join(f), l["ss"]))
        if l["dur"]:
            x = x[:int(l["dur"] * SR)]
            n = min(len(x), int(SR * (l["fade"] or min(0.08, l["dur"] * 0.3))))
            for i in range(n):
                x[len(x) - n + i] *= 1 - (i + 1) / n
    g = l["vol"] / top(x)
    return array.array("f", (v * g for v in x))


def mix(layers, n):
    out = array.array("f", bytes(4 * n))
    for l in layers:
        x, o = layer(l), int(l["at"] * SR / 1000)
        for i in range(min(len(x), n - o)):
            out[o + i] += x[i]
    return out


def highpass(x, hz=35):
    k = math.exp(-2 * math.pi * hz / SR)
    y, prev, acc = array.array("f", x), 0.0, 0.0
    for i, v in enumerate(x):
        acc = k * (acc + v - prev)
        prev = v
        y[i] = acc
    return y


def one_shot(name):
    length, layers = S[name]
    x = highpass(mix(layers, int(length * SR)))
    if name in DRIVE:
        g = DRIVE[name] / top(x)
        x = array.array("f", (math.tanh(v * g) for v in x))
    x = trim(x, -30)
    n = len(x)
    fin = min(n, int(0.0015 * SR))
    fout = min(n, int(SR * min(length * 0.4, 0.5 if length > 1.4 else 0.3)))
    for i in range(fin):
        x[i] *= i / fin
    for i in range(fout):
        x[n - 1 - i] *= (i / fout) ** 1.5
    return x


def level(x, amount, win=int(0.4 * SR)):
    """Выравнивает громкость петли, чтобы повтор не «дышал»."""
    rms = [math.sqrt(sum(v * v for v in x[i:i + win]) / len(x[i:i + win])) + 1e-6 for i in range(0, len(x), win)]
    mean = sum(rms) / len(rms)
    g = [min(3.0, (mean / r) ** amount) for r in rms]
    out = array.array("f", x)
    for i in range(len(x)):
        p = max(0.0, i / win - 0.5)
        k = min(int(p), len(g) - 1)
        nxt = g[min(k + 1, len(g) - 1)]
        out[i] *= g[k] + (nxt - g[k]) * (p - int(p))
    return out


def make_loop(x, length, over, search):
    """Возвращает петлю: длина подбирается по совпадению волны, хвост перехлёстывается с началом."""
    n, m = int(length * SR), int(over * SR)
    a = x[:m]
    ea = math.sqrt(sum(v * v for v in a)) or 1

    def corr(L_, step):
        b = x[L_:L_ + m]
        eb = math.sqrt(sum(b[i] ** 2 for i in range(0, len(b), step))) or 1
        return sum(a[i] * b[i] for i in range(0, len(b), step)) / (eb * ea / math.sqrt(step))

    lo, hi = max(m, n - int(search * SR)), min(len(x) - m, n + int(search * SR))
    best = max(range(lo, hi, 5), key=lambda k: corr(k, 16))
    best = max(range(best - 5, best + 6), key=lambda k: corr(k, 2))
    c = max(0.0, min(1.0, corr(best, 1)))
    out = x[:best]
    for i in range(m):
        t = (i + 0.5) / m
        # похожие куски складываем линейно, шум — по равной мощности
        fi = c * t + (1 - c) * math.sin(t * math.pi / 2)
        fo = c * (1 - t) + (1 - c) * math.cos(t * math.pi / 2)
        out[i] = x[i] * fi + x[best + i] * fo
    return out


def close_seam(x, ch, n=256):
    """Убирает ступеньку между последним и первым отсчётом петли."""
    for c in range(ch):
        d = x[c] - x[len(x) - ch + c]
        for i in range(n):
            x[len(x) - ch * (n - i) + c] += d * ((i + 1) / n) ** 2
    return x


def write_wav(path, x, sr, ch):
    pcm = array.array("h", (max(-32767, min(32767, round(v * 32767))) for v in x))
    with wave.open(path, "wb") as w:
        w.setnchannels(ch)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(pcm.tobytes())


def peak_db(path):
    r = run(["ffmpeg", "-i", path, "-af", "volumedetect", "-f", "null", "-"]).stderr.decode("utf-8", "replace")
    return float(re.search(r"max_volume: (-?[\d.]+) dB", r)[1])


def encode(x, sr, ch, name, rate, target, tmp, exact):
    """Пишет ogg и поджимает громкость, пока пик готового файла не встанет у цели.
    exact=False (музыка, атмосфера): пик только не должен превышать цель."""
    wav, ogg = os.path.join(tmp, name + ".wav"), os.path.join(MUS if name in MUSIC else OUT, name + ".ogg")
    g = 10 ** (target / 20) / top(x) if exact else 1.0
    for _ in range(8):
        write_wav(wav, [v * g for v in x], sr, ch)
        run(["ffmpeg", "-v", "error", "-y", "-i", wav, "-map_metadata", "-1", "-fflags", "+bitexact", "-flags:a", "+bitexact",
             "-c:a", "libvorbis", "-b:a", rate, "-ar", str(sr), "-ac", str(ch), ogg])
        d = target - peak_db(ogg)
        if -0.3 <= d <= 0.5 or (not exact and d > 0):
            break
        g *= 10 ** ((d - 0.05) / 20)


def normalise(body, sr, ch, lufs, peak, name, tmp):
    """Общая громкость и мягкий лимитер; обрабатываем три копии подряд и берём середину — стык не портится."""
    raw, three = os.path.join(tmp, name + ".raw"), os.path.join(tmp, name + "_3.raw")
    with open(raw, "wb") as h:
        h.write(body.tobytes())
    with open(three, "wb") as h:
        h.write(body.tobytes() * 3)
    fmt = ["-f", "f32le", "-ar", str(sr), "-ac", str(ch)]
    r = run(["ffmpeg", *fmt, "-i", raw, "-af", "ebur128", "-f", "null", "-"]).stderr.decode("utf-8", "replace")
    gain = lufs - float(re.findall(r"I:\s+(-?[\d.]+) LUFS", r)[-1])
    flt = "volume=%.2fdB,alimiter=limit=%.3f:attack=3:release=60:level=disabled" % (gain, 10 ** ((peak - 0.8) / 20))
    y = array.array("f")
    y.frombytes(run(["ffmpeg", "-v", "error", *fmt, "-i", three, "-af", flt, *fmt, "-"]).stdout)
    n = len(body)
    return close_seam(y[n:2 * n], ch)


def ambience(name, tmp):
    f, start, length, over, flt, amount = AMB[name]
    x = decode(src(f), SR, 1, flt, start, length + over + 0.6)
    assert len(x) >= (length + over) * SR, name
    x = make_loop(level(x, amount) if amount else x, length, over, 0.25)
    y = normalise(x, SR, 1, AMB_LUFS, PEAK_AMB, name, tmp)
    # Vorbis на низком битрейте искажает края файла. Петлю можно начать с любого места: пробуем несколько
    # начал и оставляем то, где в готовом файле ступенька на стыке меньше всего.
    ogg, best = os.path.join(OUT, name + ".ogg"), None
    for i in range(10):
        k = i * len(y) // 10
        encode(y[k:] + y[:k], SR, 1, name, "32k", PEAK_AMB, tmp, False)
        d = decode(ogg, SR, 1)
        jump = abs(d[0] - d[-1])
        if best is None or jump < best[0]:
            with open(ogg, "rb") as h:
                best = (jump, h.read())
    with open(ogg, "wb") as h:
        h.write(best[1])


def music(name, tmp):
    f, start, length = MUSIC[name]
    x = decode(src(f), MSR, 2, "highpass=f=30")
    frames = len(x) // 2
    if length is None:
        body = x
    elif length == "end":  # до последнего громкого места и короткий хвост: дальше мелодия начинается снова
        lim = top(x) * 10 ** (-38 / 20)
        last = next(i for i in range(len(x) - 1, 0, -64) if abs(x[i]) > lim) // 2
        n = min(frames, last + int(0.4 * MSR))
        body, m = x[:2 * n], int(1.2 * MSR)
        for i in range(m):
            for c in (0, 1):
                body[2 * (n - m + i) + c] *= 1 - (i + 1) / m
    else:
        s, n, m = int(start * MSR), int(length * MSR), int(0.06 * MSR)
        assert s + n + m <= frames, name
        # подстройка на ±60 мс: ищем шаг, при котором волна после конца совпадает с началом
        a = [x[2 * (s + i)] for i in range(0, int(0.5 * MSR), 7)]
        k = max(range(-2646, 2647, 9), key=lambda d: sum(p * x[2 * (s + n + d + i * 7)] for i, p in enumerate(a)))
        n += k
        body = x[2 * s:2 * (s + n)]
        for i in range(m):
            t = (i + 0.5) / m
            for c in (0, 1):
                body[2 * i + c] = x[2 * (s + i) + c] * t + x[2 * (s + n + i) + c] * (1 - t)
    encode(normalise(body, MSR, 2, MUSIC_LUFS, PEAK_MUS, name, tmp), MSR, 2, name, MUSIC_RATE, PEAK_MUS, tmp, False)


def build(name, tmp):
    if name in MUSIC:
        music(name, tmp)
    elif name in AMB:
        ambience(name, tmp)
    else:
        encode(one_shot(name), SR, 1, name, "64k", PEAK_SFX, tmp, True)
    return name


def text_file(path, text):
    with open(path, "w", encoding="utf-8", newline="\n") as h:
        h.write(text)


def game_files():
    names = sorted([*S, *AMB])
    for n in names + ["music_a", "music_b", "music_c"]:
        tune = n[:6] == "music_"  # записи приходят отдельно от движка (app/audio.script), до них в каждом проигрывателе самый короткий звук
        text_file(os.path.join(OUT, n + ".sound"), 'sound: "/art/audio/%s.ogg"\nlooping: %d\ngroup: "%s"\ngain: 1.0\n' % ("tick", tune or n in AMB, "music" if tune else "master"))
    text_file(os.path.join(GAME, "app", "audio.go"), 'components {\n  id: "audio"\n  component: "/app/audio.script"\n}\n' + "".join('components {\n  id: "%s"\n  component: "/art/audio/%s.sound"\n}\n' % (n, n) for n in names + ["music_a", "music_b", "music_c"]))
    text_file(os.path.join(GAME, "src", "data", "gen", "sounds.lua"), "-- Пишет tools/build_audio.py, руками не править.\nreturn {\n%s}\n" % "".join("\t%s = true,\n" % n for n in names + sorted(MUSIC)))


def credits():
    used = {}
    for n, (_, layers) in S.items():
        for l in layers:
            if l["f"]:
                used.setdefault(l["f"].split("/")[0], []).append(n)
    for table in (AMB, MUSIC):
        for n, v in table.items():
            used.setdefault(v[0].split("/")[0], []).append(n)
    rows = []
    for d, names in used.items():
        with open(src(d + "/_meta.json"), encoding="utf-8") as h:
            m = json.load(h)
        title = (TITLES.get(d) or m.get("title", d)).replace("|", "/")
        rows.append((not names[0].startswith("music_"), title.lower(), "| %s | %s | %s | %s | %s |" % (
            title, m["url"], m["author"], m["lic"], ", ".join(dict.fromkeys(names)))))
    text_file(os.path.join(OUT, "CREDITS.md"), """# Звук и музыка: источники

Все записи — CC0 1.0 (общественное достояние), указание автора не обязательно. Лицензия проверена на странице каждой записи.
С freesound взяты MP3-превью (hq), отдаваемые без входа в аккаунт; лицензия у них та же, что у записи.
Файлы обрезаны, смешаны и пережаты скриптом `tools/build_audio.py`. Низкие удары в тяжёлых звуках синтезированы им же.

| Запись | Страница | Автор | Лицензия | Где используется |
|---|---|---|---|---|
""" + "\n".join(r[2] for r in sorted(rows)) + "\n")


if __name__ == "__main__":
    if not SRC:
        raise SystemExit(__doc__)
    only = sys.argv[2:]
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(MUS, exist_ok=True)
    names = [n for n in [*MUSIC, *AMB, *S] if not only or n in only]
    with tempfile.TemporaryDirectory() as tmp, cf.ProcessPoolExecutor(6) as ex:
        for j in cf.as_completed([ex.submit(build, n, tmp) for n in names]):
            j.result()
    game_files()
    credits()
    size = lambda d: sum(os.path.getsize(os.path.join(d, f)) for f in os.listdir(d) if f.endswith(".ogg")) // 1024
    print("собрано", len(names), "звуки", size(OUT), "КБ, музыка", size(MUS), "КБ")
