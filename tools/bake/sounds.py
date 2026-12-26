"""Makes code-made sounds, slices and loops recorded samples, and measures every file."""
from pathlib import Path
import argparse
import shutil
import subprocess
import wave
import zlib

import numpy as np

RATE = 32000
SEED = 20261226
ROOT = Path(__file__).resolve().parents[2]
PACK = ROOT / "client/content/sounds"
REPORT = ROOT / "output/sound/levels.txt"
MADE = "made"
# Every file is brought to one loudness, so a volume in sounds.json means the same for all:
# the A-weighted level of the loudest WINDOW seconds, in dB below full scale.
LOUDNESS = -23.0
LOOP_LOUDNESS = -26.0
CEILING = -1.5
WINDOW = 0.05
EDGE = -50.0
LEAD = 0.001
TAIL = 0.006
FULL_SCALE = 32767
ROW = ("%-50s %5.0f ms  peak %6.1f  rms %6.1f  loud %6.1f"
       "  lead %4.1f ms  tail %4.1f ms  clipped %d")
IMPORT = """[remap]

importer="wav"
type="AudioStreamWAV"

[params]

force/8_bit=false
force/mono=false
force/max_rate=false
force/max_rate_hz=44100
edit/trim=false
edit/normalize=false
edit/loop_mode=%d
edit/loop_begin=0
edit/loop_end=-1
compress/mode=2
"""
# Pack folder: [the unzipped pack's folder that holds the audio, the names taken from it].
SAMPLES = {
    "kenney_interface_sounds": ["interface-sounds/Audio", [
        "click_002", "select_001", "select_002", "select_006", "switch_002", "tick_002",
        "tick_004", "toggle_001", "error_006", "error_007", "question_004", "bong_001",
        "confirmation_001", "maximize_006", "maximize_008", "maximize_009", "minimize_006",
        "minimize_008", "minimize_009", "back_002", "open_001", "close_001", "drop_002",
        "drop_003", "drop_004", "glass_006", "pluck_001"]],
    "kenney_impact_sounds": ["impact-sounds/Audio", [
        "footstep_snow_000", "footstep_snow_001", "footstep_snow_002", "footstep_snow_003",
        "footstep_snow_004", "footstep_carpet_000", "footstep_carpet_001",
        "footstep_carpet_003", "impactSoft_heavy_000", "impactSoft_heavy_001",
        "impactSoft_heavy_002"]],
    "kenney_rpg_audio": ["rpg-audio/Audio", ["cloth1", "cloth2", "metalClick"]],
    "kenney_digital_audio": ["digital-audio/Audio", ["phaseJump1", "phaserUp2"]],
}
LICENCE = "License.txt"
# Sliced water and block recordings: (out_name, source_relpath, start_s, end_s, lo_hz, hi_hz, fade).
WIKIMEDIA_SLICES = [
    ("enter_1", "wikimedia/Bathtub_water_splashes.ogg", 6.58, 7.58, 65, 9500, (0.008, 0.14)),
    ("enter_2", "wikimedia/Bathtub_water_splashes.ogg", 16.92, 17.88, 65, 9500, (0.008, 0.14)),
    ("enter_3", "wikimedia/Bathtub_water_splashes.ogg", 20.76, 21.78, 65, 9500, (0.008, 0.14)),
    ("enter_4", "wikimedia/Bathtub_water_splashes.ogg", 24.92, 25.98, 65, 9500, (0.008, 0.16)),
    ("enter_5", "wikimedia/Bathtub_water_splashes.ogg", 37.46, 38.52, 65, 9500, (0.008, 0.16)),
    ("exit_1", "wikimedia/Bathtub_water_splashes.ogg", 12.24, 13.28, 95, 7800, (0.035, 0.18)),
    ("exit_2", "wikimedia/Bathtub_water_splashes.ogg", 30.22, 31.22, 95, 7800, (0.035, 0.18)),
    ("exit_3", "wikimedia/Bathtub_water_splashes.ogg", 42.02, 43.02, 95, 7800, (0.035, 0.18)),
    ("exit_4", "wikimedia/Bathtub_water_splashes.ogg", 25.30, 26.26, 110, 7800, (0.045, 0.18)),
]
AGFX_SLICES = [
    ("stroke_1", "minetest_game/sounds/default_water_footstep.1.ogg",
     0.32, 1.12, 95, 3400, (0.055, 0.20)),
    ("stroke_2", "minetest_game/sounds/default_water_footstep.1.ogg",
     1.08, 1.88, 95, 3400, (0.055, 0.20)),
    ("stroke_3", "minetest_game/sounds/default_water_footstep.2.ogg",
     0.28, 1.04, 95, 3400, (0.055, 0.20)),
    ("stroke_4", "minetest_game/sounds/default_water_footstep.2.ogg",
     0.96, 1.74, 95, 3400, (0.055, 0.20)),
    ("stroke_5", "minetest_game/sounds/default_water_footstep.3.ogg",
     0.46, 1.22, 95, 3400, (0.055, 0.20)),
    ("stroke_6", "minetest_game/sounds/default_water_footstep.3.ogg",
     1.18, 1.94, 95, 3400, (0.055, 0.20)),
]
MITO_SLICES = [
    ("place_1", "minetest_game/sounds/default_place_node_hard.1.ogg",
     0.0, 0.45, 60, 10000, (0.002, 0.03)),
    ("place_2", "minetest_game/sounds/default_place_node_hard.2.ogg",
     0.0, 0.45, 60, 10000, (0.002, 0.03)),
    ("place_3", "minetest_game/sounds/default_place_node.2.ogg",
     0.0, 0.45, 60, 10000, (0.002, 0.03)),
    ("remove_1", "minetest_game/sounds/default_dug_node.1.ogg",
     0.0, 0.55, 60, 9000, (0.003, 0.05)),
    ("remove_2", "minetest_game/sounds/default_dug_node.2.ogg",
     0.0, 0.55, 60, 9000, (0.003, 0.05)),
]
WIKIMEDIA_LICENCE = """Public Domain water recordings from Wikimedia Commons

- File:Bathtub water splashes.ogg by gradha (PDSounds record 775)
  https://commons.wikimedia.org/wiki/File:Bathtub_water_splashes.ogg
  Licence: Public domain
- File:Flowing-water-100019.ogg by Fg2
  https://commons.wikimedia.org/wiki/File:Flowing-water-100019.ogg
  Licence: Public domain
- File:Water bubbles chortling.ogg by stephan (PDSounds)
  https://commons.wikimedia.org/wiki/File:Water_bubbles_chortling.ogg
  Licence: Public domain

Converted to mono 32 kHz WAV, filtered, sliced or seamlessly looped, and loudness-matched
by tools/bake/sounds.py.
"""
AGFX_LICENCE = """Water wading sounds by AGFX (via Luanti / Minetest Game default mod)

Source:  https://www.freesound.org/people/AGFX/packs/1253/
         https://github.com/luanti-org/minetest_game/blob/master/mods/default/README.md
Files:   default_water_footstep.1.ogg, .2.ogg, .3.ogg
Licence: Creative Commons Attribution 3.0 Unported (CC BY 3.0)
         https://creativecommons.org/licenses/by/3.0/

Sliced into smooth swimming strokes, filtered, converted to mono 32 kHz WAV and
loudness-matched by tools/bake/sounds.py.
"""
MITO_LICENCE = """Block placement and removal sounds by Mito551 (via Luanti / Minetest Game)

Source:  https://github.com/luanti-org/minetest_game/blob/master/mods/default/README.md
Files:   default_place_node_hard.1..2.ogg, default_place_node.2.ogg, default_dug_node.1..2.ogg
Licence: Creative Commons Attribution-ShareAlike 3.0 Unported (CC BY-SA 3.0)
         https://creativecommons.org/licenses/by-sa/3.0/

Converted to mono 32 kHz WAV, trimmed and loudness-matched by tools/bake/sounds.py.
"""


def seconds(duration):
    return np.arange(int(duration * RATE)) / RATE


def band(y, lo, hi, exponent=4):
    f = np.fft.rfftfreq(len(y), 1 / RATE)
    shape = ((1 + (lo / np.maximum(f, .001)) ** exponent) * (1 + (f / hi) ** exponent)) ** -.5
    spectrum = np.fft.rfft(y)
    spectrum[0] = 0
    return np.fft.irfft(spectrum * shape, len(y))


def noise(rng, n, lo, hi, exponent=4):
    f = np.fft.rfftfreq(n, 1 / RATE)
    shape = ((1 + (lo / np.maximum(f, .001)) ** exponent) * (1 + (f / hi) ** exponent)) ** -.5
    spectrum = rng.standard_normal(len(f)) + 1j * rng.standard_normal(len(f))
    spectrum[0] = 0
    y = np.fft.irfft(spectrum * shape, n)
    return y / max(y.std(), 1e-9)


def hump(t, attack, decay):
    t = np.maximum(t, 0)
    return (1 - np.exp(-t / attack)) * np.exp(-t / decay)


def glide(t, start, end, time):
    """The phase of a tone that slides from start to end Hz, most of the way in time seconds."""
    return 2 * np.pi * np.cumsum(end + (start - end) * np.exp(-t / time)) / RATE


def sweep(rng, t, centres, width=1.6):
    """Noise whose pitch moves through centres (Hz) over the length of t."""
    place = np.linspace(0, len(centres) - 1, len(t))
    y = np.zeros(len(t))
    for i, centre in enumerate(centres):
        weight = np.clip(1 - np.abs(place - i), 0, 1)
        y += weight * noise(rng, len(t), centre / width, centre * width, 6)
    return y


def slosh(rng, n, lo, hi, depth):
    """A slow irregular swell around 1, for sounds that should not hiss evenly."""
    return 1 - depth + depth * np.tanh(noise(rng, n, lo, hi))


def scatter(rng, n, count, start, spread, pitches):
    """Small bubbles and drops: decaying chirps of varied size, thinning out after start."""
    y = np.zeros(n)
    for _ in range(count):
        at = start + rng.exponential(spread)
        size = rng.uniform(.14, 1.) ** 1.75
        decay = .008 * rng.uniform(.7, 1.4) * (size + .4)
        t = np.arange(int(8 * decay * RATE)) / RATE
        f = rng.uniform(*pitches) / (size + .75)
        chirp = np.sin(2 * np.pi * f * t * (1 + rng.uniform(1.5, 6.0) * t))
        pulse = size * chirp * np.exp(-t / decay) * (1 - np.exp(-t * 4500)) * np.exp(-at / .3)
        k = int(at * RATE)
        if k + len(pulse) < n:
            y[k:k + len(pulse)] += pulse
    return y


def soft_hop(rng):
    """A countryball hopping onto soft ground: warm cushioned thump and subtle matte pat."""
    t = seconds(.17)
    pitch = rng.uniform(.93, 1.07)
    body = np.tanh(1.25 * np.sin(glide(t, 168 * pitch, 76 * pitch, .022)))
    body *= hump(t, .0025, .032)
    pat = noise(rng, len(t), 220, 1050, 4) * hump(t, .002, .016)
    warm = noise(rng, len(t), 80, 320, 4) * hump(t, .004, .028)
    return body + .28 * pat + .22 * warm


def cushion_land(rng):
    """A soft weighted landing: deep rounded bounce thump with a gentle cushioned settle."""
    t = seconds(.30)
    pitch = rng.uniform(.93, 1.06)
    body = np.tanh(1.4 * np.sin(glide(t, 148 * pitch, 56 * pitch, .036)))
    body *= hump(t, .003, .062)
    puff = noise(rng, len(t), 160, 780, 4) * hump(t, .004, .048)
    settle = np.sin(glide(t - .042, 195 * pitch, 115 * pitch, .02)) * hump(t - .042, .005, .032)
    return body + .34 * puff + .22 * settle


def clay(rng, mass):
    """Soft clay meeting the ground: a warm dull body and a gentle cushioned squash."""
    t = seconds(.2 * mass)
    pitch = rng.uniform(.93, 1.07) / mass ** .55
    body = np.tanh(1.35 * np.sin(glide(t, 185 * pitch, 86 * pitch, .028 * mass)))
    body *= hump(t, .003, .04 * mass)
    high = rng.uniform(760, 980) * pitch
    squash = sweep(rng, t, [high, high * .64, high * .42])
    squash *= hump(t - .005, .012 * mass, .042 * mass) * slosh(rng, len(t), 18, 65, .35)
    return body + .38 * mass ** .45 * squash


def spring(rng):
    """A jump: warm bouncy push-off with a soft rounded pitch lift."""
    t = seconds(.22)
    pitch = rng.uniform(.95, 1.05)
    phase = glide(t, 225 * pitch, 485 * pitch, .055)
    tone = (np.sin(phase) + .14 * np.sin(2 * phase)) * hump(t, .007, .062)
    push = np.sin(glide(t, 145 * pitch, 240 * pitch, .015)) * hump(t, .002, .018)
    air = noise(rng, len(t), 480, 1550, 4) * hump(t, .012, .038)
    return tone + .38 * push + .14 * air


def bubble(rng):
    """A speech bubble popping up: one round rising blip."""
    t = seconds(.12)
    phase = glide(t, 470 * rng.uniform(.97, 1.03), 1080, .017)
    return (np.sin(phase) + .12 * np.sin(2 * phase)) * hump(t, .0025, .026)


def splash(rng):
    """Falling into water: cavity thump, soft liquid swell and bubble clusters."""
    t = seconds(.62)
    n = len(t)
    hit = np.sin(glide(t, 185, 68, .03)) * hump(t, .003, .05)
    body = noise(rng, n, 240, 1650, 4) * hump(t, .014, .14) * slosh(rng, n, 5, 22, .35)
    spray = noise(rng, n, 1400, 5200, 4) * hump(t - .012, .024, .085)
    drops = scatter(rng, n, 28, .035, .15, (650, 2400))
    return .75 * hit + body + .42 * spray + .65 * drops


def surfacing(rng):
    """Climbing out of water: gentle rising rush and clear drips."""
    t = seconds(.46)
    n = len(t)
    rush = sweep(rng, t, [380, 820, 1650]) * hump(t, .04, .10) * slosh(rng, n, 6, 24, .35)
    drips = scatter(rng, n, 14, .05, .13, (850, 2800))
    return rush + .65 * drips


def stroke(rng):
    """One swimming stroke: soft liquid push with subtle low bubbles."""
    t = seconds(.44)
    n = len(t)
    push = sweep(rng, t, [280, 680, 1050, 520]) * hump(t, .07, .13) * slosh(rng, n, 4, 18, .35)
    low = noise(rng, n, 110, 320, 4) * hump(t, .06, .12)
    bubbles = scatter(rng, n, 6, .06, .12, (520, 1550))
    return push + .5 * low + .4 * bubbles


def whisk(rng):
    """Being carried somewhere else: silky airy swell with a warm fifth shimmer."""
    t = seconds(.42)
    swell = np.sin(np.pi * np.minimum(t / .42, 1) ** .75) ** 2
    air = sweep(rng, t, [260, 520, 980, 1450])
    low = np.sin(glide(t, 330, 660, .18))
    fifth = np.sin(glide(t, 495, 990, .18))
    return (.32 * air + .42 * low + .26 * fifth) * swell


def build_place(rng):
    """Placing a block: crisp warm wooden tap with a subtle rising snap."""
    t = seconds(.16)
    pitch = rng.uniform(.95, 1.05)
    wood_a = np.sin(2 * np.pi * 340 * pitch * t) * hump(t, .0012, .026)
    wood_b = np.sin(2 * np.pi * 790 * pitch * t) * hump(t, .001, .014)
    click = noise(rng, len(t), 1100, 3200, 4) * hump(t, .0008, .005)
    snap = np.sin(glide(t, 420 * pitch, 560 * pitch, .016)) * hump(t, .002, .024)
    return wood_a + .45 * wood_b + .28 * click + .25 * snap


def build_delete(rng):
    """Removing a block: gentle downward muted wood pop."""
    t = seconds(.18)
    pitch = rng.uniform(.95, 1.05)
    pop = np.sin(glide(t, 440 * pitch, 185 * pitch, .028)) * hump(t, .002, .036)
    body = np.sin(2 * np.pi * 240 * pitch * t) * hump(t, .002, .022)
    puff = noise(rng, len(t), 260, 1200, 4) * hump(t, .003, .028)
    return pop + .3 * body + .26 * puff


# Name: [how it is made, its argument or None, how many variations].
RECIPES = {
    "soft_hop": [soft_hop, None, 5],
    "clay_step": [clay, 1.0, 5],
    "land": [cushion_land, None, 4],
    "clay_land": [clay, 1.6, 3],
    "jump": [spring, None, 3],
    "bubble_pop": [bubble, None, 1],
    "splash": [splash, None, 3],
    "surfacing": [surfacing, None, 2],
    "stroke": [stroke, None, 4],
    "whisk": [whisk, None, 1],
    "build_place": [build_place, None, 3],
    "build_delete": [build_delete, None, 3],
}


def a_weighted(y):
    f = np.fft.rfftfreq(len(y), 1 / RATE) ** 2
    gain = 12194. ** 2 * f ** 2 / ((f + 20.6 ** 2) * (f + 12194. ** 2)
                                   * np.sqrt((f + 107.7 ** 2) * (f + 737.9 ** 2)))
    return np.fft.irfft(np.fft.rfft(y) * gain * 10 ** (2 / 20), len(y))


def decibels(amplitude):
    return 20 * np.log10(max(amplitude, 1e-9))


def loudness(y):
    span = int(WINDOW * RATE)
    power = np.cumsum(np.concatenate([[0], a_weighted(np.pad(y, (0, span))) ** 2]))
    return decibels(np.sqrt((power[span:] - power[:-span]).max() / span))


def audible(y):
    """The first and last sample louder than EDGE below the peak."""
    loud = np.flatnonzero(np.abs(y) > np.abs(y).max() * 10 ** (EDGE / 20))
    return loud[0], loud[-1]


def normalize(y, target=LOUDNESS):
    gain = 10 ** ((target - loudness(y)) / 20)
    return y * min(gain, 10 ** (CEILING / 20) / max(np.abs(y).max(), 1e-9))


def finish(y):
    """Cuts a sound to its audible part, softens its ends and brings it to LOUDNESS."""
    y = y - y.mean()
    first, last = audible(y)
    y = y[max(first - int(LEAD * RATE), 0):last + int(TAIL * RATE)].copy()
    lead, tail = int(LEAD * RATE), int(TAIL * RATE)
    y[:lead] *= np.linspace(0, 1, lead)
    y[-tail:] *= np.linspace(1, 0, tail)
    return normalize(y)


def taper(y, fade_in, fade_out):
    y = y.copy()
    n_in = min(int(fade_in * RATE), len(y) // 2)
    n_out = min(int(fade_out * RATE), len(y) // 2)
    if n_in > 0:
        y[:n_in] *= np.sin(np.linspace(0, np.pi / 2, n_in)) ** 2
    if n_out > 0:
        y[-n_out:] *= np.cos(np.linspace(0, np.pi / 2, n_out)) ** 2
    return y


def seamless_loop(y, duration, fade=1.0):
    """Folds a tail crossfade over the start so the loop wraps with no seam."""
    body = int(duration * RATE)
    xfade = int(fade * RATE)
    core = y[:body].copy()
    tail = y[body:body + xfade]
    angle = np.linspace(0, np.pi / 2, xfade)
    core[:xfade] = core[:xfade] * np.sin(angle) + tail * np.cos(angle)
    return core - core.mean()


def save(path, y, loop=False):
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(RATE)
        out.writeframes(np.round(y * FULL_SCALE).astype("<i2").tobytes())
    recipe = Path(str(path) + ".import")
    mode = 2 if loop else 1
    if not recipe.exists() or f"edit/loop_mode={mode}" not in recipe.read_text():
        recipe.write_text(IMPORT % mode)


def make():
    for key, (recipe, argument, count) in RECIPES.items():
        for i in range(count):
            rng = np.random.default_rng([SEED, zlib.crc32(key.encode()), i])
            y = recipe(rng) if argument is None else recipe(rng, argument)
            save(PACK / MADE / f"{key}_{i + 1}.wav", finish(y))


def decode(path):
    raw = subprocess.run(
        ["ffmpeg", "-v", "error", "-i", str(path), "-f", "f32le", "-ac", "1", "-ar", str(RATE),
         "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype="<f4").astype(np.float64)


def bake_slices(samples, folder, slices, licence_text):
    out_dir = PACK / folder
    out_dir.mkdir(parents=True, exist_ok=True)
    (out_dir / "licence.txt").write_text(licence_text)
    cache = {}
    for item in slices:
        src = samples / item[1]
        if not src.exists():
            continue
        if item[1] not in cache:
            cache[item[1]] = decode(src)
        seg = cache[item[1]][int(item[2] * RATE):int(item[3] * RATE)]
        seg = taper(band(seg - seg.mean(), item[4], item[5]), *item[6])
        save(out_dir / f"{item[0]}.wav", finish(seg))


def bake_water_loops(samples):
    flow_path = samples / "wikimedia/Flowing-water-100019.ogg"
    bub_path = samples / "wikimedia/Water_bubbles_chortling.ogg"
    if not flow_path.exists():
        return
    flow = decode(flow_path)
    swim = band(flow[int(1.5 * RATE):int(7.6 * RATE)], 130, 2300, 4)
    swim_loop = seamless_loop(swim, 5.0, 1.0)
    t = np.arange(len(swim_loop)) / RATE
    swim_loop *= 1.0 + 0.11 * np.sin(2 * np.pi * t / 5.0) + 0.06 * np.sin(4 * np.pi * t / 5.0)
    save(PACK / "wikimedia_water/swim_loop.wav", normalize(swim_loop, LOOP_LOUDNESS), loop=True)
    deep = band(flow[int(7.5 * RATE):int(14.6 * RATE)], 45, 310, 4)
    under = seamless_loop(deep, 6.0, 1.0)
    if bub_path.exists():
        bub = band(decode(bub_path)[int(2.0 * RATE):int(9.1 * RATE)], 180, 720, 4)
        under = under / max(under.std(), 1e-9) + 0.18 * seamless_loop(bub, 6.0, 1.0) / max(
            bub.std(), 1e-9)
    save(PACK / "wikimedia_water/underwater_loop.wav", normalize(under, LOOP_LOUDNESS), loop=True)


def convert(samples):
    for folder, (source, names) in SAMPLES.items():
        if not (samples / source).exists():
            continue
        (PACK / folder).mkdir(parents=True, exist_ok=True)
        licence = (samples / source).parent / LICENCE
        if licence.exists():
            shutil.copyfile(licence, PACK / folder / LICENCE)
        for name in names:
            save(PACK / folder / f"{name}.wav", finish(decode(samples / source / f"{name}.ogg")))
    bake_slices(samples, "wikimedia_water", WIKIMEDIA_SLICES, WIKIMEDIA_LICENCE)
    bake_water_loops(samples)
    bake_slices(samples, "agfx_water", AGFX_SLICES, AGFX_LICENCE)
    bake_slices(samples, "minetest_mito551", MITO_SLICES, MITO_LICENCE)


def read(path):
    if path.suffix != ".wav":
        return decode(path)
    with wave.open(str(path), "rb") as source:
        frames = np.frombuffer(source.readframes(source.getnframes()), dtype="<i2")
    return frames / FULL_SCALE


def measure(path):
    y = read(path)
    first, last = audible(y)
    return ROW % (
        path.relative_to(PACK), len(y) / RATE * 1000, decibels(np.abs(y).max()),
        decibels(np.sqrt(np.mean(y ** 2))), loudness(y), first / RATE * 1000,
        (len(y) - 1 - last) / RATE * 1000, int((np.abs(y) >= 1).sum()))


def report():
    files = sorted(PACK.rglob("*.wav")) + sorted(PACK.rglob("*.ogg"))
    lines = [measure(path) for path in files]
    REPORT.parent.mkdir(parents=True, exist_ok=True)
    REPORT.write_text("\n".join(lines) + "\n")
    print("\n".join(lines))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--samples", type=Path, metavar="FOLDER",
                        help="also convert the samples from the packs unzipped into FOLDER; "
                             "sounds.json lists where each pack comes from")
    arguments = parser.parse_args()
    make()
    if arguments.samples:
        convert(arguments.samples)
    report()


if __name__ == "__main__":
    main()
