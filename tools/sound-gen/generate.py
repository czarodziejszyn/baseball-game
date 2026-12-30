"""Generates every sound in src/client/Sounds.luau as .ogg files in assets/sounds/.

    python3 generate.py                 # everything
    python3 generate.py CrackPerfect    # only the named sounds
    python3 generate.py --preview DIR   # also write spectrogram sheets (PNG) + WAVs to DIR

Output names match the LIBRARY keys, e.g. assets/sounds/CrackPerfect.ogg.
Everything is deterministic (seeded per sound name), so re-running gives the same files.
"""

import os
import re
import sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np

import dsp
from dsp import n_of
from music import MUSIC as AMBIENCE
from sfx import SFX
from songs import SONGS

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(ROOT, "assets", "sounds")
LUAU = os.path.join(ROOT, "src", "client", "Sounds.luau")

MUSIC_RMS_DB = -17.0  # all music tracks come out equally loud
AMBIENT_RMS_DB = -22.0


def library_names():
    text = open(LUAU, encoding="utf-8").read()
    return re.findall(r"^\t(\w+)\s*=\s*\{\s*Id\s*=", text, re.M)


def rms_db(x):
    return 20 * np.log10(np.sqrt(np.mean(x**2)) + 1e-12)


def limit(x, ceiling=0.89):
    """Gentle limiter: leaves quiet parts alone, rounds off peaks above the ceiling."""
    over = np.abs(x) > ceiling * 0.8
    if not over.any():
        return x
    knee = ceiling * 0.8
    y = x.copy()
    s = np.sign(x[over])
    a = np.abs(x[over]) - knee
    y[over] = s * (knee + (ceiling - knee) * np.tanh(a / (ceiling - knee)))
    return y


def build(name):
    rng = dsp.rng_for(name)
    if name in SFX:
        x = SFX[name](rng)
        looped = name == "BallFlame"
        if not looped:
            x = dsp.trim_silence(x, -55)
        x = dsp.normalize(x, -1.0)
        kind = "sfx"
    else:
        is_song = name in SONGS
        x = (SONGS if is_song else AMBIENCE)[name](rng)
        target = MUSIC_RMS_DB if is_song else AMBIENT_RMS_DB
        x = x * 10 ** ((target - rms_db(x)) / 20)
        x = limit(x)
        kind = "music" if is_song else "ambient"
    if not np.all(np.isfinite(x)):
        raise ValueError(f"{name}: produced NaN/inf")
    path = os.path.join(OUT, name + ".ogg")
    dsp.write_ogg(path, x, {"sfx": 6, "ambient": 5, "music": 4}[kind])
    return name, kind, x


def seam_jump(x):
    """Loop seam check: the step from the last sample back to the first, divided by the biggest
    step within 50 ms on either side of the seam. Below ~1 the seam can't be told apart from the audio."""
    chans = [x] if x.ndim == 1 else [x[:, 0], x[:, 1]]
    worst = 0.0
    for c in chans:
        around = np.concatenate([c[-n_of(0.05) :], c[: n_of(0.05)]])
        local = np.max(np.abs(np.diff(around))) + 1e-9
        worst = max(worst, abs(c[0] - c[-1]) / local)
    return worst


def spectrogram_sheet(items, path):
    import matplotlib

    matplotlib.use("Agg")
    import matplotlib.pyplot as plt

    cols = 4
    rows = (len(items) + cols - 1) // cols
    fig, axes = plt.subplots(rows, cols, figsize=(cols * 4.2, rows * 2.6))
    for ax in np.ravel(axes):
        ax.axis("off")
    for ax, (name, x) in zip(np.ravel(axes), items):
        mono = x if x.ndim == 1 else x.mean(axis=1)
        ax.axis("on")
        ax.specgram(mono + 1e-9, NFFT=1024, Fs=dsp.SR, noverlap=768, cmap="magma", vmin=-130)
        ax.set_ylim(0, 12000)
        ax.set_title(f"{name} ({len(mono) / dsp.SR:.2f}s)", fontsize=9)
        ax.tick_params(labelsize=6)
        env = np.abs(mono)
        step = max(1, len(env) // 400)
        env = env[: len(env) // step * step].reshape(-1, step).max(axis=1)
        t = np.arange(len(env)) * step / dsp.SR
        ax.plot(t, env * 11000, color="cyan", linewidth=0.6)
    fig.tight_layout()
    fig.savefig(path, dpi=80)
    plt.close(fig)


def main():
    args = sys.argv[1:]
    preview = None
    if "--preview" in args:
        i = args.index("--preview")
        preview = args[i + 1]
        del args[i : i + 2]
    os.makedirs(OUT, exist_ok=True)

    wanted = library_names()
    available = set(SFX) | set(AMBIENCE) | set(SONGS)
    missing = [n for n in wanted if n not in available]
    extra = [n for n in available if n not in wanted]
    if missing:
        print("WARNING: no generator for:", ", ".join(missing))
    if extra:
        print("WARNING: generated but not in Sounds.luau:", ", ".join(extra))
    names = [n for n in wanted if n in available and (not args or n in args)]

    results = {}
    with ProcessPoolExecutor() as pool:
        for name, kind, x in pool.map(build, names):
            results[name] = (kind, x)
            size = os.path.getsize(os.path.join(OUT, name + ".ogg"))
            mono = x if x.ndim == 1 else x.mean(axis=1)
            line = f"{name:16s} {kind:7s} {len(mono) / dsp.SR:6.2f}s  peak {20 * np.log10(np.max(np.abs(x)) + 1e-12):6.1f} dB  rms {rms_db(x):6.1f} dB  {size / 1024:7.1f} KB"
            if kind == "ambient" or name == "BallFlame":  # the loops
                line += f"  seam {seam_jump(x):5.1f}x"
            print(line)

    if preview:
        os.makedirs(preview, exist_ok=True)
        items = [(n, results[n][1]) for n in names]
        for start in range(0, len(items), 16):
            spectrogram_sheet(items[start : start + 16], os.path.join(preview, f"sheet_{start // 16 + 1}.png"))
        for n, (kind, x) in results.items():
            dsp.write_wav(os.path.join(preview, n + ".wav"), x)
        print("previews in", preview)


if __name__ == "__main__":
    main()
