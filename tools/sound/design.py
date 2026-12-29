"""Builds the game's sound effects from the team's SFX library (E:/SFXs) and tuned synthesis.

Run: python tools/sound/design.py [name ...]   (no names: build all). Writes OGG files into the project.
Every tonal sound is in C major, the key of the piano loop, so effects sit inside the music.
Levels: the loudest 100 ms of each file is set to a target in dBFS; the voice clips sit near -13.
"""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sfx import *  # noqa: F401,F403

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
UP = '250811上官/'
SRC = {
    'pop1': UP + 'Deb Sound/Pops-UI（界面）/Pop_Mouth_Human_Drop_Droplet_01.wav',
    'pop9': UP + 'Deb Sound/Pops-UI（界面）/Pop_Mouth_Human_Drop_Droplet_09.wav',
    'pop14': UP + 'Deb Sound/Pops-UI（界面）/Pop_Mouth_Human_Drop_Droplet_14.wav',
    'pop6': UP + 'Deb Sound/Pops-UI（界面）/Pop_Mouth_Human_Drop_Droplet_06.wav',
    'air1': UP + 'Cinetools/CT012 Overtonics（动作恐怖科幻冒险）/Whooshes/OT_Whoosh_SoftAirMovement_v1_CT.wav',
    'air2': UP + 'Cinetools/CT012 Overtonics（动作恐怖科幻冒险）/Whooshes/OT_Whoosh_SoftAirMovement_v2_CT.wav',
    'air3': UP + 'Cinetools/CT012 Overtonics（动作恐怖科幻冒险）/Whooshes/OT_Whoosh_SoftAirMovement_v3_CT.wav',
    'wood': UP + 'Blue box/comic_effects - 漫画效果/percussion/wood_mix.wav',
    'crystal': UP + 'Carma Studio/CAFOFO/Interface（UI）/crystal_reward_tick.wav',
    'gem_g': UP + 'Cinetools/ST069 Treasure Chest（宝箱）/TCH_Gems_Green_1_ST.wav',
    'bells': UP + 'CB_Sounddesign/Dreamcatcher（悠扬梦幻氛围）/01_Accents/Bells_shaking_01.wav',
    'windbells': UP + 'CB_Sounddesign/Dreamcatcher（悠扬梦幻氛围）/01_Accents/Windbells_1.wav',
    'guitar_c': UP + 'CB_Sounddesign/Dreamcatcher（悠扬梦幻氛围）/01_Accents/Guitar_Dreamchord_C_Major.wav',
    'harp_e': UP + 'CB_Sounddesign/Dreamcatcher（悠扬梦幻氛围）/01_Accents/Harp_Glissando_13b.wav',
    'pickup1': UP + 'Cinetools/ST025 Books & Magazines（书籍杂志）/Books & Magazines/BM_Bookshelf_PickUp_1_ST.wav',
    'pickup3': UP + 'Cinetools/ST025 Books & Magazines（书籍杂志）/Books & Magazines/BM_Bookshelf_PickUp_3_ST.wav',
    'pickup4': UP + 'Cinetools/ST025 Books & Magazines（书籍杂志）/Books & Magazines/BM_Bookshelf_PickUp_4_ST.wav',
    'place1': UP + 'Cinetools/ST025 Books & Magazines（书籍杂志）/Books & Magazines/BM_Bookshelf_Placement_1_ST.wav',
    'place2': UP + 'Cinetools/ST025 Books & Magazines（书籍杂志）/Books & Magazines/BM_Bookshelf_Placement_2_ST.wav',
    'place3': UP + 'Cinetools/ST025 Books & Magazines（书籍杂志）/Books & Magazines/BM_Bookshelf_Placement_3_ST.wav',
    'place4': UP + 'Cinetools/ST025 Books & Magazines（书籍杂志）/Books & Magazines/BM_Bookshelf_Placement_4_ST.wav',
    'place6': UP + 'Cinetools/ST025 Books & Magazines（书籍杂志）/Books & Magazines/BM_Bookshelf_Placement_6_ST.wav',
    'slide1': UP + 'Cinetools/ST025 Books & Magazines（书籍杂志）/Books & Magazines/BM_Bookshelf_Slide_1_ST.wav',
    'slide2': UP + 'Cinetools/ST025 Books & Magazines（书籍杂志）/Books & Magazines/BM_Bookshelf_Slide_2_ST.wav',
    'die_wood1': UP + 'Articulated Sound/Dice 各种硬币 赌具 骰子/DICE on Hard Wood, Drop, Standard, 1 One Die, v1.wav',
    'die_wood2': UP + 'Articulated Sound/Dice 各种硬币 赌具 骰子/DICE on Hard Wood, Drop, Standard, 1 One Die, v2.wav',
    'die_tray1': UP + 'Articulated Sound/Dice 各种硬币 赌具 骰子/DICE on Wooden Tray, Drop, Standard, 1 One Die, v1.wav',
    'die_tray2': UP + 'Articulated Sound/Dice 各种硬币 赌具 骰子/DICE on Wooden Tray, Drop, Standard, 1 One Die, v2.wav',
    'wings_by': UP + 'aXLsound/Big Room Sound/Birds and Nature 大自然和鸟类音效/Bird,Wing Flaps,Glvs1,By 1.wav',
    'wings_away': UP + 'aXLsound/Big Room Sound/Birds and Nature 大自然和鸟类音效/Bird,WingFlaps,Glvs,Up,Awy1.wav',
    'blanket': UP + 'Cinetools/CT003 Climax（转场过场）/Raw Sources & Field Recordings/CL_Whoosh_Cotton_Blanket_CT.wav',
    'lid': UP + 'Articulated Sound/Essential Kitchen 必备厨房/Articulated--Essential_Kitchen--Sounds/KITCHEN pan lid opening closing.wav',
    'earthen': UP + 'Articulated Sound/Essential Kitchen 必备厨房/Articulated--Essential_Kitchen--Sounds/KITCHEN earthenware manipulating.wav',
    'gears_click': 'FreeSounds/GDCSonniss/2024/Sonniss.com-GDC2024-GameAudioBundle1of9/BluezoneCorp - Tiny Gears - Small Mechanism/Bluezone_BC0301_tiny_gears_small_mechanism_click_complex_011.wav',
    'gears_tick': 'FreeSounds/GDCSonniss/2024/Sonniss.com-GDC2024-GameAudioBundle1of9/BluezoneCorp - Tiny Gears - Small Mechanism/Bluezone_BC0301_tiny_gears_small_mechanism_click_003.wav',
    'plastic_gear': UP + 'Cinetools/ST022 Clinks and Clanks（金属碰撞的叮当声）/Clinks & Clanks/CC_ClinkClank_PlasticGear_ST.wav',
    'bubbles': 'FreeSounds/FilmCowSFX/FilmCow Recorded SFX/blowing bubbles 1.wav',
    'swish51': UP + 'Accusonus SFX Cellar/Whoosh/SFX Cellar - Whoosh 51.wav',
    'swish78': UP + 'Accusonus SFX Cellar/Whoosh/SFX Cellar - Whoosh 78.wav',
    'swish86': UP + 'Accusonus SFX Cellar/Whoosh/SFX Cellar - Whoosh 86.wav',
    'soft72': UP + 'Accusonus SFX Cellar/Whoosh/SFX Cellar - Whoosh 72.wav',
    'soft77': UP + 'Accusonus SFX Cellar/Whoosh/SFX Cellar - Whoosh 77.wav',
    'thumb': UP + 'aXLsound/Big Room Sound/User Interface Sounds 用户界面音效/Data,Beep,Notifier,Thumb Pluck.wav',
    'glassy': UP + 'aXLsound/Big Room Sound/User Interface Sounds 用户界面音效/Data,Beep,Glassy Pluck,High 2.wav',
    'soft54': UP + 'Accusonus SFX Cellar/Whoosh/SFX Cellar - Whoosh 54.wav',
    'burst1': UP + 'aXLsound/Big Room Sound/User Interface Sounds 用户界面音效/Comedy,Blip,Bubble Burst,Small 1.wav',
    'burst2': UP + 'aXLsound/Big Room Sound/User Interface Sounds 用户界面音效/Comedy,Blip,Bubble Burst,Small 2.wav',
    'strings_c': UP + 'CB_Sounddesign/Dreamcatcher（悠扬梦幻氛围）/04_Pads/Deep_Strings_Pad_2.wav',
    'enchant_c': UP + 'CB_Sounddesign/Dreamcatcher（悠扬梦幻氛围）/03_Melodic Drones/Enchanting_Bells_10.wav',
}


def src(key, start=0.0, end=None):
    return load(SRC[key], start, end)


def out(rel):
    return os.path.join(ROOT, rel)


def sparkle(seconds=0.5, seed=0, hp_hz=5000):
    """A short glitter of tiny bells: a slice of shaken bells, high-passed and faded."""
    rng = np.random.default_rng(seed)
    start = 1.4 + rng.uniform(0, 5.0)
    s = src('bells', start, start + seconds)
    s = hp(s, hp_hz)
    return fade(s, 0.02, seconds * 0.8)


# ---- feedback (modules/feedback/sounds) -------------------------------------------------------

def good():
    """A right answer: two bright mallet notes rising a fourth, a pop under the first, a glitter on top."""
    variants = [('G5', 'C6'), ('E5', 'A5'), ('C5', 'G5')]
    for i, (a, b) in enumerate(variants):
        n1 = mix((celesta(a, 0.9, seed=i), 0, 0), (marimba(a, 0.5, seed=i), 0, -9))
        n2 = mix((celesta(b, 1.2, seed=i + 7), 0, 0), (marimba(b, 0.6, seed=i + 7), 0, -9))
        body = mix((n1, 0.0, -2.0), (n2, 0.085, 0.0),
                   (hp(src('pop14'), 600), 0.0, -14.0),
                   (sparkle(0.55, seed=i), 0.07, -17.0))
        body = eq(body, low=(250, -4), peaks=((3200, -2.0, 1.0),))
        y = verb(body, size=0.35, wet=0.16, damp=0.6, ring=0.4)
        y = length(trim(y, -60), 1.1, fout=0.4)
        export(level(y, -19.0), out(f'modules/feedback/sounds/good_{i + 1}.ogg'), channels=1)


def bad():
    """Not right, said kindly: a soft low wooden 'oh-oh', a falling minor third, no buzz or harshness."""
    variants = [('D4', 'B3'), ('E4', 'C4')]
    for i, (a, b) in enumerate(variants):
        n1 = marimba(a, 0.45, seed=i)
        n2 = marimba(b, 0.7, seed=i + 3)
        tok = cut(src('wood'), *WOOD_HITS[i % len(WOOD_HITS)])
        tok = lp(speed(tok, -7), 1800)
        body = mix((n1, 0.0, -1.0), (n2, 0.16, 0.0), (tok, 0.0, -16.0), (tok, 0.16, -19.0))
        body = lp(body, 2600)
        y = verb(body, size=0.25, wet=0.1, damp=0.7, ring=0.25)
        y = length(trim(y, -60), 0.95, fout=0.3)
        export(level(y, -23.0), out(f'modules/feedback/sounds/bad_{i + 1}.ogg'), channels=1)


def hint():
    """Look here: a soft glassy ping with a quick grace note and a faint glitter."""
    for i, (grace, note) in enumerate([('E6', 'A5'), ('G6', 'C6')]):
        g = glass(grace, 0.5, seed=i)
        n = mix((glass(note, 1.4, seed=i + 1), 0, 0), (celesta(note, 1.0, seed=i + 2), 0, -8))
        body = mix((g, 0.0, -10.0), (n, 0.045, 0.0), (sparkle(0.6, seed=10 + i), 0.05, -21.0))
        y = verb(body, size=0.45, wet=0.2, damp=0.5, ring=0.5)
        y = length(trim(y, -60), 1.3, fout=0.5)
        export(level(y, -22.0), out(f'modules/feedback/sounds/hint_{i + 1}.ogg'), channels=1)


def win():
    """A level won, timed to the trophy clip (modules/magic, 36 frames in 1.5 s): a pop as the cup appears
    (0.04 s), a quick C-major run and glitter as the confetti bursts (0.13-0.21 s), a warm chord and wind bells
    while it falls, fading with the clip at 1.25-1.5 s."""
    run = mix(*[(celesta(n, 1.2, seed=k), 0.035 * k, -2.0 + (1.5 if n == 'C6' else 0))
                for k, n in enumerate(['C5', 'E5', 'G5', 'C6', 'E6'])])
    chord = fade(src('guitar_c', 0.0, 2.0), 0.0, 1.0)
    glitter = hp(fade(src('windbells', 0.2, 1.8), 0.02, 0.9), 3500)
    low = lp(marimba('C3', 1.6, seed=4), 900)
    y = mix((hp(src('pop6'), 250), 0.0, -6.0), (plucks(['C5'], 0), 0.0, -4.0), (run, 0.06, -3.0),
            (sparkle(0.5, seed=21), 0.13, -12.0), (chord, 0.15, -6.0), (low, 0.15, -12.0), (glitter, 0.18, -15.0))
    y = eq(y, low=(180, -3))
    y = verb(y, size=0.5, wet=0.18, damp=0.45, ring=0.6)
    y = length(trim(y, -60), 2.0, fout=0.75)
    export(level(y, -16.0), out('modules/feedback/sounds/win.ogg'), channels=2)


# Single wood-block hits inside wood_mix.wav (start, end seconds).
WOOD_HITS = [(0.368, 0.56), (0.806, 1.0), (1.243, 1.43), (1.734, 1.93), (2.171, 2.36), (2.64, 2.83), (2.971, 3.16)]


CUES = 'modules/sound/cues/'


def cue(y, name, target, stereo=False):
    """Writes one cue file: mono for sounds placed in the room, stereo for sounds that are not."""
    return export(level(y, target), out(CUES + name + '.ogg'), channels=2 if stereo else 1)


def chatter(sources, count, gap, spread=0.35, decay=0.85, seed=0, semis=(0, 0)):
    """A rattle made of separate small hits in a quick, uneven run (a lid chattering on a pot).
    [sources]: list of (signal, start) hits to draw from; each grain is 0.12 s."""
    rng = np.random.default_rng(seed)
    layers = []
    t = 0.0
    g = 0.0
    for _ in range(count):
        y, s = sources[rng.integers(len(sources))]
        grain = fade(cut(y, s, s + 0.12), 0.0, 0.08)
        grain = speed(grain, rng.uniform(*semis))
        layers.append((grain, t, g + rng.uniform(-3, 0)))
        t += gap * rng.uniform(1 - spread, 1 + spread)
        g += 20 * np.log10(decay)
    return mix(*layers)


# ---- interface (2D unless said) ------------------------------------------------------------------

def ui():
    """Ray lands on a button: a tiny droplet. Pinch on a button: a soft rounded pop with a wooden tick."""
    hover = hp(speed(src('pop9'), 5), 900)
    cue(length(hover, 0.09, 0.05), 'ui_hover', -33.0)
    for i, (p, w) in enumerate([('pop1', 2), ('pop14', 4)]):
        tick = lp(speed(cut(src('wood'), *WOOD_HITS[w]), 7), 4000)
        y = mix((hp(src(p), 250), 0, 0), (tick, 0.0, -11.0))
        cue(length(trim(y, -50), 0.22, 0.08), f'ui_press_{i + 1}', -24.0)


def thumb(note):
    """The warm thumb-piano pluck the interface is built on."""
    return pitched(src('thumb'), 576.2, note)


def glassy(note):
    """A clean high glass pluck, layered quietly an octave above [thumb] for a crisp edge."""
    return pitched(src('glassy'), 1949.4, note)


def pitched(y, f0, note):
    """[y] trimmed and varispeeded so its pitch [f0] (Hz) lands on [note]."""
    return speed(trim(y, -50), 12 * np.log2(note_hz(note) / f0))


def plucks(notes, gap):
    """[notes] in a quick run, each a thumb pluck with its glass octave."""
    return mix(*[(mix((thumb(n), 0, 0), (glassy(n[:-1] + str(int(n[-1]) + 1)), 0, -12)), k * gap, -k * 0.7)
                 for k, n in enumerate(notes)])


def menu():
    """The panel shows and hides on the same frame, so both hit at once: a fifth rising to open, falling to close."""
    cue(length(verb(plucks(['C5', 'G5'], 0.055), 0.25, 0.1, ring=0.3), 0.32, 0.18), 'menu_open', -26.0, stereo=True)
    cue(length(verb(plucks(['G5', 'C5'], 0.055), 0.25, 0.1, ring=0.3), 0.3, 0.17), 'menu_close', -28.0, stereo=True)


def transition():
    """A scene changes behind a 0.18 s fade: a short soft puff of air that peaks in the dark, a low pluck under it."""
    air = fade(hp(src('air3', 1.6, 2.0), 300), 0.06, 0.3)
    y = mix((air, 0, -4), (lp(thumb('C4'), 2500), 0.0, -6), (glassy('G5'), 0.0, -20))
    cue(length(y, 0.5, 0.3), 'transition', -30.0, stereo=True)


# ---- handling things (placed where it happens) ----------------------------------------------------

def handling():
    """Pick up, set down, slide back home, and small toys dropping onto the bench."""
    for i, (k, s) in enumerate([('pickup3', 0.10), ('pickup3', 0.75), ('pickup4', 0.73)]):
        y = hp(cut(src(k), s, s + 0.3), 180)
        y = mix((y, 0, 0), (hp(speed(src('blanket', 0.1, 0.35), 6), 1500), 0.0, -18))
        cue(fade(y, 0.004, 0.15), f'grab_{i + 1}', -27.0)
    for i, (k, s) in enumerate([('place3', 0.043), ('place6', 0.107), ('place2', 0.949), ('place4', 0.672)]):
        y = cut(src(k), s - 0.005, s + 0.32)
        y = eq(hp(y, 90), low=(200, 2), peaks=((2500, -3, 1.0),))
        cue(fade(y, 0.002, 0.15), f'place_{i + 1}', -21.0)
    for i, (k, s, e) in enumerate([('slide1', 0.12, 0.62), ('slide2', 0.02, 0.5)]):
        y = speed(hp(cut(src(k), s, e), 200), 2)
        cue(fade(y, 0.06, 0.2), f'slide_{i + 1}', -28.0)
    for i, k in enumerate(['die_wood1', 'die_wood2', 'die_tray1', 'die_tray2']):
        y = speed(trim(src(k), -45), -4)          # a 6 cm toy, a little heavier than a die
        y = eq(y, low=(300, 2), high=(6000, -4))
        cue(fade(y, 0.0, 0.1), f'drop_{i + 1}', -27.0)


def butterflies():
    """Net swing swish, a catch (the net's mesh brushing softly), and released butterflies."""
    for i, k in enumerate(['swish51', 'swish78', 'swish86']):
        y = hp(src(k), 350)
        y = mix((y, 0, 0), (hp(speed(src('blanket'), 3), 600), 0.0, -12))
        cue(fade(trim(y, -45), 0.01, 0.15), f'swish_{i + 1}', -27.0)
    for i, s in enumerate([0.1, 0.35]):     # a catch: just the soft brush of the net's mesh
        y = lp(hp(speed(src('blanket', s, s + 0.3), 5), 900), 5000)
        cue(fade(y, 0.01, 0.15), f'catch_{i + 1}', -36.0)
    away = speed(hp(src('wings_away', 4.6, 6.9), 500), 10)
    cue(fade(away, 0.15, 0.6), 'flutter_away', -31.0)


def sweep():
    """A sweeping hand in the motion game: a soft low breath of air."""
    for i, k in enumerate(['soft72', 'soft77', 'soft54']):
        y = lp(hp(src(k), 150), 6000)
        cue(fade(trim(y, -45), 0.05, 0.3), f'sweep_{i + 1}', -30.0)


def ball():
    """The motion game's ball and wall: the hum the ball waits with (a loop, so found by ear), "now throw", a crack."""
    seconds, t = 4.0, np.arange(int(4.0 * SR)) / SR                # every part repeats a whole number of times
    tone = sum(amp * np.sin(2 * np.pi * hz * t + i) for i, (hz, amp) in
               enumerate([(261.75, 1.0), (392.0, 0.55), (523.5, 0.4), (784.0, 0.22), (1046.5, 0.16), (1568.0, 0.08)]))
    spectrum = np.fft.rfft(np.random.default_rng(4).standard_normal(len(t)))
    hz = np.fft.rfftfreq(len(t), 1 / SR)
    air = np.fft.irfft(spectrum * np.exp(-((np.log2(np.maximum(hz, 1) / 3200)) / 0.55) ** 2), len(t))   # tells the ear where
    swell = 0.3 + 0.7 * (0.5 - 0.5 * np.cos(2 * np.pi * 3 / seconds * t)) ** 1.5
    y = (tone / np.abs(tone).max() + 0.22 * air / np.abs(air).max()) * swell
    export(level(np.stack([y, y], 1), -31.0), out('trials/motion/sounds/ball_hum.ogg'), channels=1, fade_end=0)
    y = mix((marimba('C6', 0.5), 0, -3), (glass('C6', 0.9, 1), 0.0, -2), (glass('E6', 0.8, 2), 0.09, -3))
    cue(length(verb(y, 0.3, 0.12, ring=0.3), 0.7, 0.35), 'ready', -22.0)
    snap = load(out('trials/motion/sounds/wall_shatter_left.ogg'), 0.0, 0.34)
    y = mix((speed(snap, -3), 0, 0), (lp(marimba('C3', 0.4), 500), 0.0, -4))
    export(level(length(y, 0.42, 0.25), -21.0), out('trials/motion/sounds/wall_crack.ogg'), channels=1)


# ---- rewards and magic ---------------------------------------------------------------------------

def rewards():
    """The finished sandwich: a crystal tick and a gem clink with a high note."""
    tick = trim(src('crystal'), -50)
    gem = trim(src('gem_g'), -50)
    y = mix((tick, 0, 0), (fade(gem, 0, 0.3), 0.03, -6), (celesta('E6', 0.9), 0.0, -10), (sparkle(0.4, 3), 0.05, -16))
    cue(length(verb(y, 0.3, 0.14, ring=0.3), 1.0, 0.35), 'stone', -21.0)


def magic():
    """Something appears; a pet hops; Onion's little mark pops up."""
    y = mix((hp(src('pop6'), 300), 0, -2), (glass('G5', 1.0), 0.01, -8), (glass('C6', 1.0, 1), 0.05, -12),
            (sparkle(0.5, 5), 0.03, -14))
    cue(length(verb(y, 0.35, 0.15, ring=0.4), 1.0, 0.4), 'appear', -25.0)
    y = mix((hp(speed(src('blanket'), 7), 500), 0, 0), (speed(src('pop9'), -3), 0.1, -6))
    cue(fade(trim(y, -45), 0.005, 0.1), 'hop', -31.0)
    y = mix((speed(src('pop14'), 4), 0, 0), (glass('E6', 0.5), 0.0, -10))
    cue(length(y, 0.35, 0.15), 'mark', -29.0)
    rise = fade(glass('C6', 0.6), 0.0, 0.0)[::-1]                # a note breathed in backwards
    y = mix((fade(rise, 0.2, 0.01), 0, -6), (sparkle(0.45, 9)[::-1], 0.1, -14), (speed(src('pop6'), -5), 0.58, 0))
    cue(fade(y, 0.05, 0.25), 'vanish', -25.0)


def voice(seconds, pitch, formants, level_, flutter=(0, 0), breath=0.02, seed=0):
    """A small animal's call, made from a throat (a buzz whose harmonics fade as they rise) and a mouth (formants).
    pitch, level_: [(at, value)...] with [at] from 0 to 1. formants: [(hz points, width, gain)]. flutter: (Hz, depth)."""
    rng = np.random.default_rng(seed)
    n = int(seconds * SR)
    t = np.linspace(0, 1, n)
    curve = lambda points: np.interp(t, *zip(*points))
    wander = np.interp(t, np.linspace(0, 1, 12), rng.normal(0, 0.012, 12))
    f0 = curve(pitch) * (1 + wander)
    phase = 2 * np.pi * np.cumsum(f0) / SR
    mouth = lambda hz: sum(gain_ / (1 + ((hz - curve(at)) / width_) ** 2) for at, width_, gain_ in formants) + 0.01
    y = sum(np.sin(k * phase + rng.uniform(0, 6.3)) * mouth(k * f0) / k ** 0.8 * (k * f0 < 9000) for k in range(1, 26))
    air = lp(hp(np.repeat(rng.normal(0, 1, n)[:, None], 2, 1), 900), 5000).mean(1)
    rate, depth = flutter
    y = (y + air * breath * np.abs(y).max()) * (1 - depth * (0.5 + 0.5 * np.sin(2 * np.pi * rate * t * seconds)))
    y = y * curve(level_)
    return np.repeat((y / np.abs(y).max())[:, None], 2, 1)


def pets():
    """The pets' own voices (no words): a call that rises like a question, and a happy one. Soft, near C, E and G."""
    def pet(y, name):
        cue(length(verb(lp(hp(y, 180), 7000), 0.2, 0.08, ring=0.15), 0.8, 0.12), name, -20.0)
    hush = [(0, 0), (0.12, 0.8), (0.5, 1), (0.8, 0.6), (1, 0)]
    # Cat: "mrr-ow?", the mouth opening and closing; a rolled "prrp!" and a short purr.
    meow = voice(0.5, [(0, 560), (0.4, 784), (0.75, 700), (1, 800)],
                 [([(0, 450), (0.45, 1100), (1, 650)], 260, 1.0), ([(0, 1100), (0.45, 2100), (1, 1300)], 380, 0.6),
                  ([(0, 3300), (1, 3300)], 500, 0.2)], hush, seed=1)
    roll = voice(0.16, [(0, 392), (1, 520)], [([(0, 500), (1, 600)], 300, 1.0), ([(0, 1300), (1, 1500)], 400, 0.3)],
                 [(0, 0), (0.3, 1), (1, 0.7)], flutter=(26, 0.85), seed=2)
    pet(mix((roll, 0, -5), (meow, 0.13, 0)), 'pet_cat_ask')
    prrp = voice(0.3, [(0, 440), (0.6, 659), (1, 880)],
                 [([(0, 500), (1, 1000)], 300, 1.0), ([(0, 1400), (1, 2200)], 420, 0.45)],
                 [(0, 0), (0.2, 1), (0.8, 0.9), (1, 0)], flutter=(28, 0.8), seed=3)
    purr = voice(0.45, [(0, 130), (1, 118)], [([(0, 320), (1, 300)], 260, 1.0), ([(0, 900), (1, 850)], 400, 0.25)],
                 [(0, 0), (0.25, 1), (0.6, 0.8), (1, 0)], flutter=(25, 0.9), breath=0.25, seed=4)
    pet(mix((prrp, 0, 0), (purr, 0.27, -5)), 'pet_cat_glad')
    # Dog: a small closed-mouth whine going up; two soft yips.
    whine = voice(0.5, [(0, 523), (0.3, 659), (0.55, 600), (1, 988)],
                  [([(0, 600), (1, 950)], 260, 1.0), ([(0, 1700), (1, 2000)], 350, 0.25)], hush, breath=0.05, seed=5)
    pet(whine, 'pet_dog_ask')
    def yip(top, seed):
        return voice(0.13, [(0, top * 0.7), (0.25, top), (1, top * 0.5)],
                     [([(0, 700), (0.3, 1100), (1, 600)], 320, 1.0), ([(0, 1500), (0.3, 2000), (1, 1300)], 450, 0.6)],
                     [(0, 0), (0.08, 1), (0.45, 0.6), (1, 0)], breath=0.15, seed=seed)
    pet(mix((yip(523, 6), 0, -2), (yip(659, 7), 0.22, 0)), 'pet_dog_glad')
    # Panda: they bleat like a lamb; asking goes up, happy is three quick small ones.
    nose = [([(0, 650), (0.5, 850), (1, 750)], 280, 1.0), ([(0, 1500), (1, 1700)], 350, 0.55), ([(0, 2700), (1, 2700)], 450, 0.2)]
    pet(voice(0.55, [(0, 330), (0.5, 392), (1, 494)], nose, hush, flutter=(11, 0.5), breath=0.05, seed=8), 'pet_panda_ask')
    small = [voice(0.15, [(0, f * 0.9), (0.5, f), (1, f * 0.92)], nose, [(0, 0), (0.2, 1), (0.6, 0.8), (1, 0)],
                   flutter=(14, 0.35), breath=0.05, seed=9 + i) for i, f in enumerate([392, 494, 587])]
    pet(mix(*[(y, 0.19 * i, i - 2) for i, y in enumerate(small)]), 'pet_panda_glad')


def struck(freq, ratios, decay, seconds, click=0.3, click_hz=2500, seed=0):
    """A thing hit once: its own tones ([ratios] of freq, higher ones dying sooner) and the knock itself."""
    rng = np.random.default_rng(seed)
    t = np.arange(int(seconds * SR)) / SR
    y = sum(np.sin(2 * np.pi * freq * r * t + rng.uniform(0, 0.4)) * np.exp(-decay * (0.6 + 0.4 * r) * t) / (1 + 0.8 * i) for i, r in enumerate(ratios))
    knock = lp(np.repeat(rng.normal(0, 1, len(t))[:, None], 2, 1), click_hz).mean(1) * np.exp(-t * 260)
    y = y * np.minimum(1, t / 0.0015) + click * knock / np.abs(knock).max()
    return np.repeat((y / np.abs(y).max())[:, None], 2, 1)


def rustle(seconds, low, high, bursts, seed):
    """Air through something light: noise between low and high Hz in [bursts] uneven strokes."""
    rng = np.random.default_rng(seed)
    n = int(seconds * SR)
    t = np.arange(n) / SR
    y = lp(hp(np.repeat(rng.normal(0, 1, n)[:, None], 2, 1), low), high)
    env = sum(rng.uniform(0.4, 1) * np.exp(-((t - at) / rng.uniform(0.018, 0.05)) ** 2) for at in np.linspace(0.05, seconds - 0.1, bursts) + rng.uniform(-0.02, 0.02, bursts))
    y = y * env[:, None]
    return y / np.abs(y).max()


def presents():
    """What each of the pet's presents sounds like when it lands and when its bubble comes to the front: a child who
    cannot make out the picture knows it by ear. Synthesised, tones in C major."""
    def present(y, name):
        cue(length(verb(y, 0.2, 0.08, ring=0.2), 1.1, 0.2), f'present_{name}', -21.0)
    def bounce(i):
        t = np.arange(int(0.16 * SR)) / SR
        f = 92 + 14 * i + (150 + 10 * i) * np.exp(-t * 60)
        y = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.minimum(1, t / 0.002) * np.exp(-t * 26)
        return mix((np.repeat(y[:, None], 2, 1), 0, 0), (struck(520, [1, 2.3], 90, 0.08, 0.6, 1800, i), 0, -13))
    present(mix(*[(bounce(i), at, -4.0 * i) for i, at in enumerate([0, 0.3, 0.52, 0.68, 0.79, 0.86])]), 'toy_ball')
    rng = np.random.default_rng(5)
    food = [(struck(rng.uniform(1700, 3200), [1, 1.8], 130, 0.05, 0.8, 5000, 50 + i), 0.02 + 0.45 * (i / 22) ** 0.9, rng.uniform(-14, -5)) for i in range(22)]
    present(mix(*food, (glass('G5', 0.9, seed=1), 0.03, -9), (glass('C6', 0.8, seed=2), 0.5, -11)), 'bowl')
    present(mix((lp(rustle(0.5, 80, 900, 2, 3), 900), 0, 0), (struck(98, [1, 1.5], 22, 0.3, 0.1, 600, 4), 0.05, -5), (rustle(0.4, 1500, 5000, 3, 6), 0.06, -18)), 'bed')
    present(mix((rustle(0.75, 2600, 9000, 9, 7), 0, 0), (rustle(0.6, 900, 3000, 4, 8), 0.05, -8), (marimba('E4', 0.5, seed=3), 0.02, -14)), 'plant')
    click = struck(2100, [1, 1.7, 2.6], 160, 0.06, 1.0, 6000, 9)
    present(mix((click, 0, -3), (speed(click, -4), 0.07, -5), (fade(glass('C6', 0.9, seed=4), 0.12, 0.4), 0.08, -7), (fade(glass('E6', 0.9, seed=5), 0.16, 0.4), 0.1, -11)), 'lamp')
    wood = [1, 2.57, 4.9]
    present(mix(*[(struck(f, wood, 46, 0.2, 0.5, 3500, 20 + i), at, db) for i, (f, at, db) in enumerate([(523, 0, 0), (659, 0.17, -1), (784, 0.34, -1)])]), 'toy_block')
    skin = [1, 1.59, 2.14, 2.3, 2.65, 2.92]
    present(mix(*[(struck(f, skin, 13, 0.45, 0.5, 2200, 30 + i), at, db) for i, (f, at, db) in enumerate([(131, 0, 0), (131, 0.26, -3), (196, 0.39, -2), (131, 0.52, 0)])]), 'toy_drum')
    hollow = [1, 2.1, 3.4]
    present(mix(*[(struck(f, hollow, 34, 0.22, 0.6, 5000, 40 + i), at, db) for i, (f, at, db) in enumerate([(1047, 0, -3), (880, 0.15, -2), (784, 0.29, -1), (659, 0.42, 0)])]), 'toy_ring')
    creak = voice(0.34, [(0, 46), (0.6, 82), (1, 70)], [([(0, 700), (1, 1100)], 220, 1.0), ([(0, 1700), (1, 2100)], 300, 0.6)],
                  [(0, 0), (0.15, 0.7), (0.8, 1), (1, 0)], breath=0.03, seed=11)
    present(mix((lp(creak, 3200), 0, -7), (struck(165, wood, 28, 0.3, 0.5, 1500, 12), 0.36, -2),
                *[(celesta(n, 0.7, seed=60 + k), 0.4 + 0.055 * k, -8) for k, n in enumerate(['C6', 'E6', 'G6', 'C7'])]), 'toy_chest')


# ---- the opening (entry/assets/audio) ------------------------------------------------------------

def opening():
    """The cauldron, Onion and the gear: rattles built hit by hit, a muffled knock, a bubbly pop, the seat."""
    lid, earthen = src('lid'), src('earthen')
    lid_hits = [(lid, s) for s in (12.117, 32.363, 38.56, 45.387, 47.157, 52.373)]
    pot_hits = [(earthen, s) for s in (3.851, 5.739, 11.627, 12.736, 13.621, 14.603, 15.755)]
    pre = chatter(lid_hits + pot_hits, 18, 0.07, seed=1, decay=0.97, semis=(-1, 2))
    pre = fade(lp(pre, 5000), 0.5, 0.35)                      # trembles in, not a crash
    export(level(pre, -27.0), out('entry/assets/audio/pre_rattle.ogg'), channels=1)
    soft = chatter(lid_hits, 7, 0.08, seed=2, decay=0.9, semis=(0, 2))
    export(level(fade(lp(soft, 4000), 0.1, 0.25), -31.0), out('entry/assets/audio/rattle_soft.ogg'), channels=1)
    gear = chatter([(src('plastic_gear'), s) for s in (0.021, 0.128, 0.203, 0.597, 0.789, 0.896)], 10, 0.075,
                   seed=3, decay=0.95, semis=(-3, -1))
    heavy = chatter(pot_hits, 14, 0.065, seed=4, decay=0.96, semis=(-4, -2))
    y = mix((heavy, 0, 0), (gear, 0.1, -9), (lp(speed(src('place3', 0.04, 0.4), -8), 900), 0.0, -8))
    export(level(fade(lp(y, 6000), 0.15, 0.4), -24.0), out('entry/assets/audio/device_rattle.ogg'), channels=1)
    thump = trim(lp(speed(cut(src('place6'), 0.1, 0.37), -6), 1100), -12)
    clink = hp(cut(lid, 32.363, 32.6), 800)
    y = mix((thump, 0, 0), (fade(clink, 0, 0.15), 0.035, -14), (lp(marimba('G2', 0.5), 500), 0, -14))
    export(level(fade(y, 0.002, 0.2), -22.0), out('entry/assets/audio/knock.ogg'), channels=1)
    bub = hp(cut(src('bubbles'), 0.0, 0.45), 300)
    y = mix((hp(src('pop6'), 200), 0, 0), (bub, 0.0, -10), (glass('C6', 0.9), 0.02, -12), (sparkle(0.5, 7), 0.04, -16))
    export(level(length(verb(y, 0.3, 0.14, ring=0.3), 0.9, 0.35), -20.0), out('entry/assets/audio/pop.ogg'),
           channels=1)
    y = mix((src('gears_click'), 0, 0), (lp(fade(cut(src('place6'), 0.1, 0.37), 0, 0.1), 2500), 0.05, -6),
            (celesta('G5', 1.0), 0.07, -12), (celesta('C6', 1.2, 1), 0.15, -11), (sparkle(0.5, 8), 0.15, -18))
    export(level(length(verb(y, 0.3, 0.12, ring=0.4), 1.2, 0.45), -20.0), out('entry/assets/audio/seat.ogg'),
           channels=1)
    y = mix((src('gears_tick'), 0, 0), (cut(src('place3'), 0.04, 0.4), 0.0, -3))
    export(level(fade(eq(y, low=(200, 2)), 0.002, 0.15), -23.0), out('entry/assets/audio/gear_land.ogg'), channels=1)
    export(level(reveal(), -18.0), out('entry/assets/audio/reveal.ogg'), channels=1)
    export(level(power_up(), -20.0), out('entry/assets/audio/power_up.ogg'), channels=1)
    y = mix((celesta('C6', 0.9, seed=40), 0, 0), (glass('C7', 0.6, seed=41), 0.0, -14), (sparkle(0.35, seed=42), 0.01, -20))
    export(level(length(verb(y, 0.5, 0.2, ring=0.5), 1.0, 0.6), -31.0), out('entry/assets/audio/glint.ogg'), channels=1)


# The reveal's front of light: 5 s out from the socket on a sine ease (fast, then ever slower), then a 2 s
# afterglow round the gear (Entry.RIPPLE_SECONDS, HubGlow).
FRONT = 5.0


def reveal():
    """The light leaves the socket: a deep bloom, a harp sweeping up with it, strings and enchanted bells
    swelling into C major while it travels, glitter that thins as the front slows, wind bells as it settles."""
    bloom = mix((lp(marimba('C2', 3.0, seed=7), 380), 0, 0), (lp(marimba('G2', 2.6, seed=8), 600), 0.02, -6),
                (lp(speed(cut(src('place6'), 0.1, 0.37), -10), 300), 0.0, -8))
    harp = fade(speed(src('harp_e', 0.0, 3.2), -4), 0.02, 1.6)
    strings = fade(src('strings_c', 3.0, 10.0), 1.4, 3.0)
    enchant = hp(fade(src('enchant_c', 4.0, 11.0), 1.8, 3.0), 1200)
    chord = fade(src('guitar_c', 0.0, 4.0), 0.02, 2.2)
    air = fade(hp(src('air2', 0.4, 2.4), 200), 0.05, 1.2)
    rng = np.random.default_rng(5)
    glitter = []
    for k in range(14):                   # as many specks as the front covers: dense first, sparse later
        t = FRONT * (2 / np.pi) * np.arcsin(k / 14)
        glitter.append((pan(sparkle(0.35, seed=50 + k), rng.uniform(-0.6, 0.6)), t, -14 - 6 * k / 14))
    bells = hp(fade(src('windbells', 0.2, 3.0), 0.1, 1.8), 3000)
    lift = mix(*[(celesta(n, 1.6, seed=60 + k), 0.12 * k, -2) for k, n in enumerate(['C5', 'E5', 'G5', 'C6'])])
    y = mix((bloom, 0, -2), (air, 0, -10), (harp, 0.05, -4), (lift, 0.1, -9), (chord, 0.4, -9), (strings, 0.2, 0),
            (enchant, 0.6, -7), (lp(marimba('C3', 3.0, seed=9), 700), 0.4, -12), *glitter, (bells, FRONT - 0.3, -14))
    y = eq(y, low=(120, 1), peaks=((300, -2.0, 0.8),))
    y = verb(y, 0.75, 0.24, damp=0.45, ring=1.5)
    return length(y, FRONT + 3.0, 2.6)


def power_up():
    """The gear seated (after Seat's click): the mechanism engages with a weighty clunk, its little gear
    train ratchets faster and faster, and a warm hum swells up into a bright C-major arrival: it runs."""
    clunk = mix((lp(speed(cut(src('place6'), 0.1, 0.37), -7), 900), 0, 0), (hp(src('gears_click'), 300), 0.0, -6))
    gear = src('plastic_gear')
    hits = [0.021, 0.128, 0.203, 0.597, 0.789, 0.896]
    rng = np.random.default_rng(11)
    clicks, t, gap = [], 0.0, 0.12
    for k in range(16):                    # winding up: each click sooner and a touch higher
        s = hits[rng.integers(len(hits))]
        grain = fade(cut(gear, s, s + 0.08), 0.0, 0.05)
        clicks.append((speed(grain, -2 + k * 0.25), t, -10 + 6 * min(k, 8) / 8 - max(0, k - 10) * 1.5))
        t += gap
        gap = max(0.035, gap * 0.85)
    hum = fade(mix((glass('C3', 1.6), 0, 0), (glass('G3', 1.6, 1), 0, -4), (glass('C4', 1.4, 2), 0, -8)), 0.6, 0.6)
    rise = mix(*[(celesta(n, 1.2, seed=70 + k), 0.07 * k, -k * 0.5) for k, n in enumerate(['C5', 'E5', 'G5', 'C6'])])
    y = mix((clunk, 0.12, 0), (mix(*clicks), 0.2, -4), (hum, 0.25, -10), (rise, 0.85, -6),
            (sparkle(0.5, seed=12), 0.95, -16))
    y = verb(y, 0.4, 0.15, ring=0.6)
    return length(y, 2.0, 0.7)


# ---- the hub over the cauldron (entry/assets/audio, played by entry/sounds.gd) ---------------------------

# Seconds into brew_sink at which the bubbles meet the brew (Sounds.BREW_LAND).
BREW_LAND = 0.42


def hub_out(y, name, target):
    export(level(y, target), out(f'entry/assets/audio/{name}.ogg'), channels=1)


def signature(notes, under=None, gap=0.07, under_db=-8.0):
    """A bubble's own little motif: [notes] as thumb plucks with their glass octave, [under] (a foley hit) at
    the start, a short room."""
    y = plucks(notes, gap)
    if under is not None:
        y = mix((y, 0, 0), (under, 0.0, under_db))
    return length(verb(y, 0.3, 0.12, ring=0.35), 0.55, 0.3)


def hub():
    """The bubble menu: hover, the chosen bubble's pop and name, a new game, menus,
    and a short motif for every game and button bubble (each its own, Effects chat Nov 17)."""
    tink = mix((hp(glassy('E6'), 1200), 0, 0), (hp(thumb('E5'), 600), 0.0, -14))     # pitched per bubble along the arc
    hub_out(length(tink, 0.25, 0.18), 'hover_tink', -34.0)
    y = mix((hp(src('burst1'), 300), 0, 0), (hp(src('pop14'), 500), 0.0, -10), (glass('C7', 0.4), 0.01, -18),
            (sparkle(0.3, seed=31), 0.02, -22))
    hub_out(length(trim(y, -50), 0.45, 0.3), 'bubble_pop', -22.0)
    roll = mix(*[(celesta(n, 1.4, seed=k), 0.05 * k, -k * 1.0) for k, n in enumerate(['C6', 'E6', 'G6'])])
    y = mix((roll, 0, 0), (lp(marimba('C4', 1.0, seed=2), 1500), 0.0, -14),
            (hp(fade(src('windbells', 0.2, 1.2), 0.02, 0.7), 3500), 0.08, -18))
    hub_out(length(verb(y, 0.45, 0.18, ring=0.5), 1.3, 0.6), 'chosen_chime', -24.0)
    # A new game: a rising fifth and octave with a harp touch and glitter.
    harp = fade(speed(src('harp_e', 0.0, 0.9), -4), 0.01, 0.5)
    y = mix((plucks(['C5', 'G5', 'C6'], 0.06), 0, 0), (harp, 0.02, -12), (sparkle(0.6, seed=32), 0.1, -22))
    hub_out(length(verb(y, 0.4, 0.16, ring=0.45), 1.1, 0.55), 'unlock', -24.0)
    # The bubbles rise out of the brew (ImpressionRing.rise, eased out: most of the move at once): a bloop
    # leaving the surface, a lift of air, a quick C-E-G that settles as they do.
    bloop = lp(hp(cut(src('bubbles'), 0.29, 0.40), 250), 5000)
    lift = fade(hp(src('soft72', 0.25, 0.85), 400), 0.02, 0.35)
    y = mix((bloop, 0, 0), (fade(hp(speed(cut(src('bubbles'), 1.31, 1.42), 3), 400), 0, 0.05), 0.05, -6),
            (lift, 0.0, -10), (plucks(['C5', 'E5', 'G5'], 0.07), 0.06, -4))
    hub_out(length(verb(y, 0.3, 0.12, ring=0.4), 0.8, 0.4), 'brew_rise', -27.0)
    # They sink back in (ImpressionRing.sink, eased in: slow, then faster): air drawn in, a falling G-E-C, and
    # a soft low gulp as they enter the brew at BREW_LAND s (Sounds.BREW_LAND: the ring plays this so).
    drawn = fade(hp(src('soft72', 0.25, 0.85), 400)[::-1], 0.3, 0.02)
    gulp = mix((lp(speed(cut(src('bubbles'), 0.29, 0.40), -6), 1800), 0, 0), (lp(speed(src('pop9'), -7), 1500), 0.01, -4),
               (lp(marimba('C4', 0.5, seed=13), 1200), 0.0, -8))
    y = mix((drawn, 0, -12), (plucks(['G5', 'E5', 'C5'], 0.06), 0.1, -6), (gulp, BREW_LAND, 0))
    hub_out(length(verb(y, 0.3, 0.12, ring=0.4), 0.95, 0.35), 'brew_sink', -27.0)
    # The gear lifted off the table: a light pick-up with a tiny metal tick (the set-down is gear_land).
    y = mix((hp(cut(src('pickup4'), 0.73, 1.0), 200), 0, 0), (hp(src('gears_tick'), 1500), 0.02, -12))
    hub_out(fade(y, 0.003, 0.12), 'gear_lift', -26.0)
    wood = lp(cut(src('place6'), 0.1, 0.35), 2500)
    drops = mix((hp(src('pop1'), 400), 0, 0), (hp(speed(src('pop9'), 3), 600), 0.08, -3))
    tick = hp(src('gears_tick'), 800)
    wings = speed(hp(cut(src('wings_by'), 2.80, 3.10), 400), 9)
    signatures = {
        'shelf': signature(['C5', 'E5'], wood),                    # a book set on the shelf
        'dots': signature(['G5', 'C6'], drops, under_db=-6.0),     # little lights
        'turn_to_fit': signature(['E5', 'G5'], tick),              # the cup's click
        'butterflies': signature(['E6', 'G6'], wings, gap=0.05),
        'real_life': signature(['G4', 'C5'], wood),
        'odd_color': signature(['A5', 'E6'], drops),
        'stir': speed(signature(['E6', 'G6'], wings, gap=0.05), -5),   # the wings lower and slower: a breath of wind
        'resume': signature(['D5', 'A5']),
        'stop': signature(['G4', 'C4']),
    }
    for kind, y in signatures.items():
        hub_out(y, f'impression_{kind}', -25.0)


# ---- Play Ball (trials/ball) ----------------------------------------------------------------------

def play_ball():
    """A hollow plastic ball with steel beads in it, as blind cricketers use: how it rolls (a loop, louder as it goes
    faster), bounces and lands in a hand. The seven stones are a stone marimba, Sa Re Ga Ma Pa Dha Ni on C.
    All synthesised."""
    shell = [(1, 1.0), (1.72, 0.7), (2.45, 0.5), (3.6, 0.35), (5.1, 0.2)]

    def bead(seed, hard=1.0):
        """One steel bead against the shell."""
        rng = np.random.default_rng(seed)
        t = np.arange(int(0.03 * SR)) / SR
        f = rng.uniform(900, 1350)
        y = sum(a * np.sin(2 * np.pi * f * r * rng.uniform(0.97, 1.03) * t) * np.exp(-t * (190 + 90 * r)) for r, a in shell)
        y += 0.5 * rng.standard_normal(len(t)) * np.exp(-t * 900)
        return y * np.minimum(1, t / 0.0004) * hard

    def beads(seconds, rate, seed, dying=0.0, loop=False):
        """Many beads, [rate] hits a second at first."""
        rng = np.random.default_rng(seed)
        n = int(seconds * SR)
        y, t, i = np.zeros(n + SR), 0.0, 0
        while t < seconds:
            hit = bead(seed * 1000 + i, rng.uniform(0.15, 1.0) ** 1.6 * np.exp(-dying * t))
            a = int(t * SR)
            y[a:a + len(hit)] += hit
            t += rng.exponential(1.0 / rate) * (1 + 0.5 * dying * t)
            i += 1
        if loop:
            y[:SR] += y[n:n + SR]
        y = y[:n]
        return np.repeat((y / np.abs(y).max())[:, None], 2, 1)

    seconds = 3.0
    t = np.arange(int(seconds * SR)) / SR
    surge = 0.72 + 0.28 * np.sin(2 * np.pi * 3 / seconds * t) * np.sin(2 * np.pi * 8 / seconds * t + 1.0)   # the beads slosh round
    roll = lp(beads(seconds, 85, 3, loop=True), 7000) * surge[:, None]
    export(level(roll, -27.0), out('trials/ball/sounds/rattle.ogg'), channels=1, fade_end=0)

    for i in range(3):
        t = np.arange(int(0.18 * SR)) / SR
        f = 150 + 10 * i + 170 * np.exp(-t * 70)
        body = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.minimum(1, t / 0.0015) * np.exp(-t * 32)
        y = mix((np.repeat(body[:, None], 2, 1), 0, 0), (struck(640 + 25 * i, [1, 1.72, 2.45], 60, 0.1, 0.7, 2600, 70 + i), 0, -7),
                (beads(0.16, 90, 20 + i, dying=9), 0.004, -8))
        cue(length(verb(y, 0.2, 0.07, ring=0.15), 0.34, 0.12), f'ball_bounce_{i + 1}', -21.0)
    for i in range(2):
        t = np.arange(int(0.16 * SR)) / SR
        f = 105 + 8 * i + 90 * np.exp(-t * 90)
        palm = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.minimum(1, t / 0.003) * np.exp(-t * 30)
        y = mix((np.repeat(palm[:, None], 2, 1), 0, 0), (lp(rustle(0.12, 200, 1800, 1, 80 + i), 1800), 0, -8),
                (lp(beads(0.22, 70, 30 + i, dying=8), 5000), 0.012, -9))
        cue(length(verb(y, 0.2, 0.06, ring=0.15), 0.4, 0.15), f'ball_catch_{i + 1}', -21.0)

    for i, note in enumerate(['C5', 'D5', 'E5', 'F5', 'G5', 'A5', 'B5']):
        f = note_hz(note)
        bar = struck(f, [1, 2.74, 5.38, 8.8], 7.0, 1.1, 0.55, 5200, 90 + i)
        under = lp(marimba(f / 2, 0.8, seed=i), 1200)
        y = mix((bar, 0, 0), (under, 0, -9), (struck(f * 4.07, [1, 1.3], 150, 0.05, 0.9, 7000, 97 + i), 0, -13))
        y = length(trim(verb(y, 0.35, 0.14, damp=0.6, ring=0.4), -60), 1.2, fout=0.45)
        export(level(y, -20.0), out(f'trials/ball/sounds/stone_{i + 1}.ogg'), channels=1)
    # All seven stand again: Sa, Pa and the high Sa ring together.
    y = mix((celesta('C5', 1.4, seed=1), 0, 0), (celesta('G5', 1.4, seed=2), 0.06, -1), (celesta('C6', 1.6, seed=3), 0.12, 0),
            (glass('E6', 1.4, seed=4), 0.18, -12), (lp(marimba('C4', 1.0, seed=5), 1200), 0, -8))
    y = length(trim(verb(y, 0.45, 0.18, ring=0.6), -60), 1.8, fout=0.7)
    export(level(y, -21.0), out('trials/ball/sounds/tower_up.ogg'), channels=1)
    # Its bubble in the workshop: tok, tok, and two stones.
    tok = struck(640, [1, 1.72, 2.45], 60, 0.1, 0.7, 2600, 71)
    y = mix((tok, 0, -5), (tok, 0.12, -8), (struck(note_hz('G5'), [1, 2.74, 5.38], 9, 0.5, 0.4, 5200, 91), 0.2, -2),
            (struck(note_hz('C6'), [1, 2.74, 5.38], 9, 0.5, 0.4, 5200, 92), 0.28, 0))
    hub_out(length(verb(y, 0.3, 0.12, ring=0.35), 0.75, 0.35), 'impression_play_ball', -25.0)


RECIPES = {f.__name__: f for f in [good, bad, hint, win, ui, menu, transition, handling, butterflies, sweep, ball,
                                    rewards, magic, pets, presents, opening, hub, play_ball]}

if __name__ == '__main__':
    names = sys.argv[1:] or list(RECIPES)
    for name in names:
        RECIPES[name]()
        print('built', name)
