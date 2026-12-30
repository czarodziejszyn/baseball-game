"""Sound effects. Every function returns a mono float array (or stereo (n, 2) for crowds)
and is registered under the same name as its entry in src/client/Sounds.luau (LIBRARY)."""

import numpy as np
from scipy import signal

from dsp import (
    adsr,
    bandpass,
    env_exp,
    fm_bell,
    highpass,
    hz,
    lowpass,
    mix_into,
    modes,
    n_of,
    noise,
    pan,
    phase_of,
    reverb,
    reverb_stereo,
    saw_bl,
    soft_clip,
    square_bl,
    triangle_bl,
    sweep_filter,
    time,
)

SFX = {}


def sfx(fn):
    SFX[fn.__name__] = fn
    return fn


# ====================================================================== shared pieces


def click_transient(rng, length=0.004, hp=2000.0):
    x = noise(length, rng) * np.linspace(1, 0, n_of(length)) ** 2
    return highpass(x, hp)


def thump(f_start, f_end, seconds, decay):
    t = time(seconds)
    f = f_end + (f_start - f_end) * np.exp(-t / (decay * 0.4))
    return np.sin(phase_of(f, len(t))) * np.exp(-t / decay)


def bell(freq, seconds, decay, rng=None, bright=1.0):
    """Metallic bell / chime: inharmonic partials."""
    ratios = [1.0, 2.76, 5.40, 8.93, 13.34]
    amps = [1.0, 0.55 * bright, 0.3 * bright, 0.15 * bright, 0.07 * bright]
    decays = [decay, decay * 0.6, decay * 0.4, decay * 0.25, decay * 0.15]
    return modes(seconds, [freq * r for r in ratios], decays, amps, rng, 0.002)


def chime(freq, seconds, decay=0.8):
    """Softer, musical bell (FM) for UI jingles."""
    return fm_bell(freq, seconds, ratio=3.5, index=2.0, decay=decay) + 0.3 * fm_bell(
        freq * 2, seconds, ratio=1.0, index=1.0, decay=decay * 0.5
    )


def whoosh(seconds, f_from, f_peak, f_to, rng, width=0.8, peak_at=0.5):
    t = time(seconds)
    n = noise(seconds, rng)
    freqs = np.interp(t, [0, seconds * peak_at, seconds], [f_from, f_peak, f_to])
    x = sweep_filter(n, freqs, "bandpass", width)
    env = np.interp(t, [0, seconds * peak_at, seconds], [0, 1, 0]) ** 1.5
    return x * env


def sparkle(seconds, rng, count=30, lo=2500, hi=9000, rising=True, decay=0.15):
    out = np.zeros(n_of(seconds + 0.5))
    for i in range(count):
        at = rng.uniform(0, seconds)
        f = lo + (hi - lo) * ((at / seconds) if rising else rng.uniform(0, 1))
        f *= rng.uniform(0.9, 1.1)
        ping = modes(0.4, [f, f * 2.01], [decay, decay * 0.5], [1, 0.3], rng)
        mix_into(out, ping, at, rng.uniform(0.2, 0.6))
    return out


def clap(rng, bright=1.0):
    """One hand clap: a few micro-bursts and a short tail. Every clap gets its own random spacing and
    colour - identical claps repeated in a crowd add up to a steady ~100 Hz buzz."""
    out = np.zeros(n_of(0.15))
    at = 0.0
    for _ in range(rng.integers(2, 5)):
        hi = 2400 + 2200 * bright * rng.uniform(0.7, 1.1)
        burst = bandpass(noise(0.1, rng), rng.uniform(700, 1100), hi) * env_exp(0.1, rng.uniform(0.006, 0.012), 0.0005)
        mix_into(out, burst, at, rng.uniform(0.6, 1.0))
        at += rng.uniform(0.004, 0.014)
    tail = bandpass(noise(0.1, rng), 900, 3500) * env_exp(0.1, rng.uniform(0.02, 0.04), 0.0005)
    mix_into(out, tail, at)
    return out


def firework_crackle(rng, seconds, count, hp=3000):
    out = np.zeros(n_of(seconds + 0.1))
    for _ in range(count):
        at = seconds * rng.uniform(0, 1) ** 0.7
        c = highpass(noise(0.006, rng), hp) * np.linspace(1, 0, n_of(0.006))
        mix_into(out, c, at, rng.uniform(0.2, 1.0))
    return out


# ====================================================================== batting


@sfx
def Pitch(rng):
    """Ball machine shoots the ball: pneumatic pop + air."""
    d = 0.6
    out = np.zeros(n_of(d))
    mix_into(out, thump(180, 60, 0.25, 0.06), 0.0, 0.9)
    air = bandpass(noise(0.4, rng), 700, 4000) * env_exp(0.4, 0.09, 0.003)
    mix_into(out, air, 0.0, 0.6)
    mix_into(out, whoosh(0.35, 600, 1800, 900, rng, 0.6, 0.3), 0.03, 0.5)
    mix_into(out, click_transient(rng, 0.003, 1200), 0.0, 0.5)
    return reverb(out, 0.5, 0.15, rng)


def crack(rng, quality):
    """Wooden bat crack. quality: 0 weak .. 3 perfect."""
    q = quality
    d = 1.0
    out = np.zeros(n_of(d))
    # sharp transient
    mix_into(out, click_transient(rng, 0.003, 1500), 0.0, 1.0 + 0.3 * q)
    # wood body modes: a harder hit = brighter and rings a bit longer
    base = [520, 1180, 1760, 2480, 3350, 4500]
    decays = [0.05, 0.035, 0.028, 0.02, 0.015, 0.01]
    amps = [1.0, 0.8, 0.65, 0.5, 0.35 * (q / 3 + 0.3), 0.25 * (q / 3)]
    stretch = 1 + 0.25 * (q / 3)
    wood = modes(0.4, base, [x * stretch for x in decays], amps, rng, 0.04)
    mix_into(out, wood, 0.0, 0.8)
    # snap noise
    snap = bandpass(noise(0.12, rng), 1500, 7000) * env_exp(0.12, 0.012 + 0.01 * q / 3, 0.0003)
    mix_into(out, snap, 0.0, 0.9 + 0.3 * q)
    # low body
    mix_into(out, thump(220, 110, 0.2, 0.04 + 0.015 * q), 0.0, 0.5 + 0.2 * q)
    if q >= 3:
        # PERFECT: thicker double layer + a punchy low end
        mix_into(out, wood * 0.6, 0.004, 1.0)
        mix_into(out, thump(140, 50, 0.4, 0.08), 0.0, 0.9)
    if q == 0:
        # off the end of the bat: dull + a buzzing sting
        out = lowpass(out, 1600)
        t = time(0.35)
        buzz = np.sign(np.sin(2 * np.pi * 95 * t)) * np.exp(-t / 0.07)
        mix_into(out, lowpass(buzz, 900), 0.0, 0.35)
    out = soft_clip(out * (1.0 + 0.4 * q), 1.2)
    rev_time = [0.4, 0.6, 0.9, 1.4][q]
    rev_mix = [0.12, 0.18, 0.25, 0.32][q]
    return reverb(out, rev_time, rev_mix, rng)


@sfx
def CrackPerfect(rng):
    return crack(rng, 3)


@sfx
def CrackGreat(rng):
    return crack(rng, 2)


@sfx
def CrackGood(rng):
    return crack(rng, 1)


@sfx
def CrackWeak(rng):
    return crack(rng, 0)


@sfx
def SlowMo(rng):
    """PERFECT freeze: a deep time-stop 'bwoom' with a sucked-in swell."""
    d = 1.8
    out = np.zeros(n_of(d))
    t = time(1.6)
    f = 95 * np.exp(-t * 1.3) + 32
    boom = np.sin(phase_of(f, len(t))) * np.exp(-t / 0.7) * np.clip(t / 0.02, 0, 1)
    mix_into(out, boom + 0.35 * np.sin(2 * phase_of(f, len(t))) * np.exp(-t / 0.4), 0.0, 1.0)
    # reverse swell leading into the hit
    swell = lowpass(noise(0.35, rng), 1800) * np.linspace(0, 1, n_of(0.35)) ** 3
    mix_into(out, swell, 0.0, 0.4)
    # low whoosh pitching down
    mix_into(out, whoosh(1.2, 1200, 700, 150, rng, 0.7, 0.15), 0.02, 0.5)
    return reverb(out, 1.8, 0.35, rng, 3000)


@sfx
def BallWhoosh(rng):
    out = whoosh(0.55, 500, 2600, 900, rng, 0.7, 0.25)
    return reverb(out, 0.4, 0.1, rng)


def loop_crossfade(x, loop_seconds, xfade_seconds):
    """Seamless loop: the extra material after the loop is crossfaded into its start (equal power)."""
    n, xf = n_of(loop_seconds), n_of(xfade_seconds)
    out = x[:n].copy()
    a = np.linspace(0, np.pi / 2, xf)
    out[:xf] = out[:xf] * np.sin(a) + x[n : n + xf] * np.cos(a)
    return out


@sfx
def BallFlame(rng):
    """Loop: roaring fire that flies with blazing balls."""
    loop, xf = 4.0, 0.8
    d = loop + xf
    t = time(d)
    body = lowpass(noise(d, rng), 500, 2)
    wobble = 0.7 + 0.3 * np.interp(t, np.linspace(0, d, 40), rng.uniform(0, 1, 40))
    roar = body * wobble
    mid = bandpass(noise(d, rng), 900, 3000) * (0.5 + 0.5 * np.interp(t, np.linspace(0, d, 70), rng.uniform(0, 1, 70)))
    out = roar * 1.0 + mid * 0.25
    crackles = np.zeros(n_of(d))
    for _ in range(90):
        c = bandpass(noise(0.01, rng), 1500, 6000) * np.linspace(1, 0, n_of(0.01))
        mix_into(crackles, c, rng.uniform(0, d - 0.02), rng.uniform(0.3, 1.0))
    out = out / np.max(np.abs(out)) + crackles * 0.35
    return loop_crossfade(out, loop, xf)


@sfx
def Land(rng):
    """Ball thuds into the grass."""
    out = np.zeros(n_of(0.6))
    mix_into(out, thump(110, 48, 0.35, 0.07), 0.0, 1.0)
    dirt = lowpass(noise(0.25, rng), 1800) * env_exp(0.25, 0.05, 0.001)
    mix_into(out, dirt, 0.0, 0.6)
    grass = highpass(noise(0.3, rng), 3000) * env_exp(0.3, 0.06, 0.01)
    mix_into(out, grass, 0.01, 0.15)
    return reverb(out, 0.5, 0.12, rng)


@sfx
def MeteorImpact(rng):
    """PERFECT landing: huge boom, rumble, falling debris."""
    d = 3.5
    out = np.zeros(n_of(d))
    mix_into(out, click_transient(rng, 0.006, 800), 0.0, 1.2)
    t = time(2.5)
    f = 70 * np.exp(-t * 2) + 26
    mix_into(out, np.sin(phase_of(f, len(t))) * np.exp(-t / 0.8), 0.0, 1.2)
    blast_n = noise(2.5, rng)
    cutoff = 4000 * np.exp(-t * 3) + 150
    blast = sweep_filter(blast_n, cutoff, "lowpass") * np.exp(-t / 0.7) * np.clip(t / 0.003, 0, 1)
    mix_into(out, blast, 0.0, 1.4)
    rumble = lowpass(noise(3.0, rng), 120) * env_exp(3.0, 1.0, 0.05)
    mix_into(out, rumble, 0.05, 2.0)
    for _ in range(45):  # debris raining down
        at = rng.uniform(0.25, 2.2)
        k = modes(0.08, [rng.uniform(600, 2500), rng.uniform(2000, 5000)], [0.02, 0.01], [1, 0.5], rng)
        mix_into(out, k, at, rng.uniform(0.05, 0.25) * (1.2 - at / 2.2))
    out = soft_clip(out, 1.5)
    return reverb(out, 2.2, 0.3, rng, 3500)


# ---------------------------------------------------------------------- PERFECT explosions (per bat Fx.Kind)


@sfx
def ExplodeSparks(rng):
    """Firework pop followed by a crackling shower."""
    d = 2.0
    out = np.zeros(n_of(d))
    mix_into(out, thump(160, 60, 0.3, 0.06), 0.0, 0.8)
    mix_into(out, bandpass(noise(0.08, rng), 500, 5000) * env_exp(0.08, 0.015, 0.0005), 0.0, 1.0)
    mix_into(out, firework_crackle(rng, 1.4, 160), 0.12, 0.7)
    mix_into(out, whoosh(0.8, 3000, 6000, 2500, rng, 0.5, 0.1) * 0.3, 0.05)
    return reverb(out, 1.2, 0.3, rng)


@sfx
def ExplodeFire(rng):
    """Fireball 'fwoomp'."""
    d = 2.0
    t = time(d)
    n = noise(d, rng)
    cutoff = np.interp(t, [0, 0.08, 0.6, d], [300, 3500, 700, 200])
    body = sweep_filter(n, cutoff, "lowpass") * np.interp(t, [0, 0.03, 0.3, d], [0, 1, 0.5, 0])
    out = body * 1.4
    mix_into(out, thump(120, 40, 0.8, 0.2), 0.0, 1.0)
    crackle = np.zeros(n_of(d))
    for _ in range(50):
        c = bandpass(noise(0.012, rng), 1200, 5000) * np.linspace(1, 0, n_of(0.012))
        mix_into(crackle, c, rng.uniform(0.1, 1.4), rng.uniform(0.2, 0.7) * 0.6)
    out = soft_clip(out + crackle * 0.5, 1.3)
    return reverb(out, 1.2, 0.25, rng, 4000)


@sfx
def ExplodeGold(rng):
    """Shimmering burst of coins and chimes."""
    d = 2.2
    out = np.zeros(n_of(d))
    mix_into(out, thump(200, 90, 0.3, 0.06), 0.0, 0.6)
    scale = ["C6", "D6", "E6", "G6", "A6", "C7", "D7", "E7"]
    for i in range(26):
        f = hz(scale[rng.integers(len(scale))]) * rng.uniform(0.995, 1.005)
        at = rng.uniform(0, 0.55) ** 1.3
        mix_into(out, bell(f, 1.4, rng.uniform(0.3, 0.9), rng, 0.6), at, rng.uniform(0.15, 0.35))
    shimmer = highpass(noise(1.5, rng), 6000) * env_exp(1.5, 0.4, 0.05)
    mix_into(out, shimmer, 0.0, 0.12)
    return reverb(out, 1.6, 0.3, rng, 9000)


@sfx
def ExplodeElectric(rng):
    """Electric zap and a thunder clap."""
    d = 3.0
    out = np.zeros(n_of(d))
    # zap: buzzing saw with random jumps, gated
    zap_len = 0.45
    t = time(zap_len)
    f = np.repeat(rng.uniform(60, 220, 30), int(np.ceil(len(t) / 30)))[: len(t)]
    buzz = signal.sawtooth(phase_of(f, len(t))) * np.exp(-t / 0.18)
    gate = np.repeat(rng.uniform(0, 1, 60) > 0.3, int(np.ceil(len(t) / 60)))[: len(t)]
    sizzle = highpass(noise(zap_len, rng), 3000) * gate * np.exp(-t / 0.15)
    mix_into(out, lowpass(buzz, 5000) * 0.6 + sizzle * 0.6, 0.0)
    # thunder: sharp crack then rolling rumble
    mix_into(out, bandpass(noise(0.05, rng), 1500, 9000) * env_exp(0.05, 0.01, 0.0003), 0.0, 1.2)
    t2 = time(2.6)
    rumble = lowpass(noise(2.6, rng), 400) * np.exp(-t2 / 0.9)
    rolls = 0.6 + 0.4 * np.interp(t2, np.linspace(0, 2.6, 14), rng.uniform(0, 1, 14))
    mix_into(out, rumble * rolls, 0.03, 2.2)
    mix_into(out, thump(90, 35, 0.8, 0.25), 0.0, 0.8)
    out = soft_clip(out, 1.4)
    return reverb(out, 1.8, 0.3, rng, 4000)


@sfx
def ExplodeCrystal(rng):
    """Glass / crystal shatter."""
    d = 1.8
    out = np.zeros(n_of(d))
    ping = modes(1.0, [2300, 3900, 5600, 7300], [0.4, 0.25, 0.18, 0.1], [1, 0.7, 0.5, 0.3], rng, 0.01)
    mix_into(out, ping, 0.0, 0.5)
    crunch = highpass(noise(0.15, rng), 2500) * env_exp(0.15, 0.03, 0.0005)
    mix_into(out, crunch, 0.0, 0.9)
    for _ in range(80):
        at = 0.9 * rng.uniform(0, 1) ** 1.8
        f = rng.uniform(3000, 10000)
        shard = modes(0.35, [f, f * 1.53, f * 2.1], [rng.uniform(0.03, 0.2), 0.04, 0.02], [1, 0.5, 0.3], rng)
        mix_into(out, shard, at, rng.uniform(0.1, 0.4) * (1.1 - at))
    return reverb(out, 1.3, 0.28, rng, 10000)


@sfx
def ExplodePlasma(rng):
    """Sci-fi energy blast."""
    d = 2.0
    out = np.zeros(n_of(d))
    t = time(0.6)
    f = 2400 * np.exp(-t * 7) + 90
    laser = np.sin(phase_of(f, len(t)) + 2.5 * np.sin(phase_of(f * 0.5, len(t)))) * np.exp(-t / 0.25)
    mix_into(out, laser, 0.0, 0.8)
    t2 = time(1.4)
    sweep = sweep_filter(noise(1.4, rng), 5000 * np.exp(-t2 * 3) + 200, "bandpass", 0.6) * np.exp(-t2 / 0.4)
    mix_into(out, sweep, 0.0, 1.3)
    mix_into(out, thump(110, 35, 1.0, 0.3), 0.0, 1.0)
    wobble = np.sin(phase_of(300 + 120 * np.sin(2 * np.pi * 18 * time(1.0)), n_of(1.0))) * env_exp(1.0, 0.25, 0.02)
    mix_into(out, wobble, 0.05, 0.3)
    out = soft_clip(out, 1.3)
    return reverb(out, 1.5, 0.3, rng, 7000)


@sfx
def ExplodeCosmic(rng):
    """Deep space boom with a shimmering star chord."""
    d = 4.0
    out = np.zeros(n_of(d))
    t = time(3.0)
    f = 55 * np.exp(-t * 1.2) + 24
    mix_into(out, np.sin(phase_of(f, len(t))) * np.exp(-t / 1.0) * np.clip(t / 0.01, 0, 1), 0.0, 1.3)
    mix_into(out, lowpass(noise(2.0, rng), 600) * env_exp(2.0, 0.5, 0.005), 0.0, 0.8)
    chord = ["E6", "G#6", "B6", "D#7", "F#7"]
    tt = time(3.2)
    for i, note in enumerate(chord):
        tone = np.sin(2 * np.pi * hz(note) * tt) * (0.6 + 0.4 * np.sin(2 * np.pi * (5 + i) * tt))
        env = np.clip(tt / 0.3, 0, 1) * np.exp(-tt / 1.1)
        mix_into(out, tone * env, 0.05 + i * 0.04, 0.12)
    mix_into(out, sparkle(1.2, rng, 25, 3000, 9000, False, 0.25), 0.1, 0.6)
    out = soft_clip(out, 1.3)
    return reverb(out, 3.0, 0.4, rng, 6000)


# ====================================================================== crowd

VOWELS = {
    "a": (800, 1200, 2500),
    "o": (500, 900, 2400),
    "e": (550, 1800, 2500),
    "i": (320, 2200, 2900),
    "u": (350, 800, 2300),
    "ae": (650, 1700, 2500),
}
VOWEL_GAINS = (1.0, 0.6, 0.25)


def voice(f0_curve, vowel, rng, voicing=0.3):
    """One voice: a soft glottal tone mixed with breath, through three vowel formants.
    voicing 0..1 = how much pitched tone vs. breath. Many strongly voiced synthetic voices together
    drone like a buzz, so crowds keep this low (breathy) and the pitch a little unsteady."""
    n = len(f0_curve)
    jitter = 1 + 0.03 * np.interp(np.arange(n), np.linspace(0, n, 40), rng.uniform(-1, 1, 40))
    glottal = lowpass(signal.sawtooth(phase_of(f0_curve * jitter, n)), 900)
    src = voicing * glottal + (1 - voicing) * rng.uniform(-1, 1, n)
    out = np.zeros(n)
    for formant, gain in zip(VOWELS[vowel], VOWEL_GAINS):
        out += gain * bandpass(src, formant * 0.8, formant * 1.2, 1)
    return out


def babble(seconds, rng, voices, syl=(0.1, 0.32), gap=(0.05, 0.6), f0=(100, 260), wrap=True):
    """Crowd murmur: many people chatting (stereo, optionally wrap-around for loops)."""
    buf = np.zeros((n_of(seconds), 2))
    for _ in range(voices):
        base = rng.uniform(*f0)
        position = rng.uniform(-0.9, 0.9)
        level = rng.uniform(0.3, 1.0)
        t = rng.uniform(0, seconds)
        end = t + seconds
        while t < end:
            d = rng.uniform(*syl)
            n = n_of(d)
            contour = base * (1 + 0.15 * np.sin(np.linspace(0, np.pi * rng.uniform(0.5, 1.5), n)) * rng.choice([-1, 1]))
            v = voice(contour, rng.choice(list(VOWELS)), rng, 0.15) * np.hanning(n)
            st = pan(v * level, position)
            idx = (n_of(t % seconds) + np.arange(n)) % len(buf) if wrap else None
            if wrap:
                np.add.at(buf, idx, st)
            t += d + rng.uniform(*gap) * rng.choice([0.3, 1.0, 2.0])
    return buf


def shout_crowd(seconds, rng, voices, rise, claps, whistles):
    """Cheering crowd: sustained shouted vowels rising in pitch, claps and whistles (stereo)."""
    buf = np.zeros((n_of(seconds + 0.5), 2))
    for _ in range(voices):
        start = rng.uniform(0, 0.35) ** 1.5
        d = rng.uniform(0.5, 1.0) * (seconds - start)
        n = n_of(d)
        base = rng.uniform(170, 430)
        tt = np.linspace(0, 1, n)
        contour = base * (1 + rise * np.sin(np.pi * np.clip(tt * 1.3, 0, 1)) * rng.uniform(0.5, 1.2))
        contour *= 1 + 0.02 * np.sin(2 * np.pi * rng.uniform(4, 7) * tt * d)
        env = np.clip(tt * d / 0.08, 0, 1) * (1 - tt) ** rng.uniform(0.6, 1.5)
        v = voice(contour, rng.choice(["a", "o", "e", "ae", "u"]), rng, 0.3) * env
        mix_into(buf, pan(v * rng.uniform(0.3, 1.0), rng.uniform(-0.95, 0.95)), start)
    for _ in range(claps):
        at = rng.uniform(0.1, seconds * 0.9)
        mix_into(buf, pan(clap(rng, rng.uniform(0.5, 1.0)), rng.uniform(-1, 1)), at, rng.uniform(0.1, 0.35))
    for _ in range(whistles):  # two-finger whistles
        at = rng.uniform(0.1, seconds * 0.5)
        d = rng.uniform(0.5, 1.2)
        tt = time(d)
        f = rng.uniform(2200, 3200) * (1 + 0.12 * np.sin(np.pi * tt / d)) * (1 + 0.01 * np.sin(2 * np.pi * 6 * tt))
        w = np.sin(phase_of(f, len(tt))) * np.sin(np.pi * tt / d) ** 0.5
        mix_into(buf, pan(w, rng.uniform(-0.8, 0.8)), at, 0.08)
    bed = lowpass(noise(seconds + 0.5, rng), 1800)
    bed_env = np.interp(time(seconds + 0.5), [0, 0.3, seconds * 0.6, seconds + 0.5], [0, 1, 0.8, 0])
    buf[:, 0] += bed * bed_env * 0.25
    buf[:, 1] += np.roll(bed, 777) * bed_env * 0.25
    for ch in range(2):
        buf[:, ch] = lowpass(buf[:, ch], 5000)
    return reverb_stereo(buf, 2.0, 0.45, rng, 4000)


@sfx
def CrowdCheer(rng):
    return shout_crowd(2.6, rng, voices=70, rise=0.25, claps=60, whistles=2)


@sfx
def CrowdRoar(rng):
    return shout_crowd(4.5, rng, voices=160, rise=0.4, claps=160, whistles=5)


# ====================================================================== swing UI


@sfx
def SwingReady(rng):
    out = np.zeros(n_of(0.9))
    mix_into(out, chime(hz("G5"), 0.8, 0.2), 0.0, 0.6)
    mix_into(out, chime(hz("D6"), 0.8, 0.22), 0.09, 0.6)
    mix_into(out, whoosh(0.3, 800, 2200, 1500, rng, 0.6, 0.6) * 0.3, 0.0)
    return reverb(out, 0.6, 0.2, rng)


@sfx
def SwingClick(rng):
    """Woodblock tick (pitched up per click by the game)."""
    out = modes(0.25, [1050, 2450, 3900], [0.045, 0.02, 0.01], [1, 0.45, 0.2], rng)
    out[: n_of(0.003)] += click_transient(rng, 0.003)[: n_of(0.003)] * 0.5
    return reverb(out, 0.3, 0.1, rng)


@sfx
def SwingCancel(rng):
    out = np.zeros(n_of(0.5))
    for i, note in enumerate(["E5", "A4"]):
        tone = lowpass(square_bl(hz(note), 0.16, brightness=0.7), 2500) * adsr(0.12, 0.005, 0.05, 0.6, 0.04, total=n_of(0.16))
        mix_into(out, tone, i * 0.11, 0.4)
    return reverb(out, 0.4, 0.12, rng)


@sfx
def Streak(rng):
    """Fast rising arpeggio (the game raises the pitch with the streak)."""
    out = np.zeros(n_of(1.2))
    for i, note in enumerate(["C5", "E5", "G5", "C6", "E6"]):
        mix_into(out, chime(hz(note), 0.9, 0.35), i * 0.05, 0.45)
    mix_into(out, sparkle(0.4, rng, 14, 4000, 9000, True, 0.12), 0.15, 0.4)
    return reverb(out, 0.8, 0.22, rng)


# ====================================================================== rewards


@sfx
def CrateShake(rng):
    """The pet ball wobbles: a knock and a little rattle."""
    out = np.zeros(n_of(0.25))
    mix_into(out, modes(0.15, [420, 980, 1900], [0.03, 0.015, 0.008], [1, 0.5, 0.25], rng), 0.0, 0.8)
    for _ in range(6):
        r = modes(0.05, [rng.uniform(2500, 4500)], [0.01], [1], rng)
        mix_into(out, r, rng.uniform(0.0, 0.09), rng.uniform(0.1, 0.3))
    return out


@sfx
def CrateOpen(rng):
    out = np.zeros(n_of(1.2))
    mix_into(out, thump(520, 180, 0.2, 0.04), 0.0, 0.9)
    mix_into(out, bandpass(noise(0.1, rng), 800, 6000) * env_exp(0.1, 0.015, 0.0005), 0.0, 0.8)
    mix_into(out, sparkle(0.6, rng, 22, 2500, 10000, True, 0.15), 0.03, 0.5)
    return reverb(out, 0.8, 0.22, rng, 9000)


def arpeggio(notes, step, decay, level):
    out = np.zeros(n_of(step * len(notes) + decay * 4))
    for i, note in enumerate(notes):
        mix_into(out, chime(hz(note), decay * 4, decay), i * step, level)
    return out


@sfx
def RevealCommon(rng):
    out = arpeggio(["C5", "E5", "G5"], 0.08, 0.35, 0.5)
    return reverb(out, 0.8, 0.2, rng)


def pad_chord(notes, seconds, attack, rng, vowel="a"):
    """Soft choir-like pad: detuned saws through vowel formants."""
    out = np.zeros(n_of(seconds))
    for note in notes:
        for detune in (-0.006, 0.0, 0.007):
            f = hz(note) * (1 + detune)
            v = saw_bl(f, seconds, vibrato=(5.0, 0.08), brightness=0.85)
            out += v
    shaped = np.zeros_like(out)
    for formant, gain in zip(VOWELS[vowel], VOWEL_GAINS):
        shaped += gain * bandpass(out, formant * 0.8, formant * 1.2, 1)
    t = time(seconds)
    env = np.clip(t / attack, 0, 1) * np.clip((seconds - t) / (seconds * 0.4), 0, 1)
    return shaped * env


@sfx
def RevealRare(rng):
    out = np.zeros(n_of(2.2))
    mix_into(out, arpeggio(["C5", "E5", "G5", "C6", "E6"], 0.07, 0.4, 0.45), 0.0)
    mix_into(out, pad_chord(["C4", "G4", "E5"], 1.6, 0.2, rng) * 0.08, 0.1)
    mix_into(out, sparkle(0.8, rng, 20, 3500, 9500, True, 0.18), 0.2, 0.4)
    return reverb(out, 1.2, 0.28, rng)


@sfx
def RevealLegendary(rng):
    d = 3.6
    out = np.zeros(n_of(d))
    # timpani-ish hit
    mix_into(out, thump(110, 75, 1.2, 0.35), 0.0, 0.7)
    mix_into(out, lowpass(noise(0.2, rng), 800) * env_exp(0.2, 0.03), 0.0, 0.7)
    # choir swell
    mix_into(out, pad_chord(["C4", "G4", "C5", "E5", "G5"], 3.0, 0.35, rng, "a") * 0.12, 0.0)
    # bells
    mix_into(out, arpeggio(["G5", "C6", "E6", "G6", "C7"], 0.09, 0.5, 0.35), 0.15)
    mix_into(out, sparkle(1.5, rng, 45, 3000, 10000, True, 0.25), 0.2, 0.45)
    mix_into(out, highpass(noise(2.5, rng), 7000) * np.interp(time(2.5), [0, 0.6, 2.5], [0, 1, 0]), 0.0, 0.08)
    return reverb(out, 2.2, 0.35, rng, 8000)


@sfx
def NewDiscovery(rng):
    """Magical pentatonic glissando."""
    notes = ["C6", "D6", "E6", "G6", "A6", "C7", "D7", "E7", "G7", "A7", "C8"]
    out = np.zeros(n_of(1.8))
    for i, note in enumerate(notes):
        mix_into(out, bell(hz(note), 0.8, 0.3, rng, 0.3), i * 0.045, 0.22)
    return reverb(out, 1.4, 0.35, rng, 10000)


def brass(note, seconds, rng, level=1.0):
    """Synth brass: saw with a filter that opens on the attack, slight vibrato."""
    f = hz(note)
    raw = saw_bl(f, seconds + 0.15, vibrato=(5.5, 0.06))
    t = time(seconds + 0.15)
    cutoff = 600 + 3500 * np.clip(t / 0.06, 0, 1) * (0.6 + 0.4 * np.exp(-t / 0.2))
    x = sweep_filter(raw, cutoff, "lowpass", block=128)
    env = adsr(seconds, 0.025, 0.12, 0.75, 0.15, total=len(x))
    return x[: len(env)] * env * level


def cymbal(rng, seconds=2.0, swell=False):
    t = time(seconds)
    x = highpass(noise(seconds, rng), 5000) + 0.4 * bandpass(noise(seconds, rng), 3000, 8000)
    env = np.interp(t, [0, seconds * 0.85, seconds], [0, 1, 0]) ** 2 if swell else np.exp(-t / (seconds * 0.35))
    return x * env


@sfx
def NewRecord(rng):
    """Short original fanfare for a new best distance."""
    d = 3.0
    out = np.zeros(n_of(d))
    line = [("G4", 0.0, 0.12), ("C5", 0.14, 0.12), ("E5", 0.28, 0.12), ("G5", 0.42, 1.0)]
    for note, at, length in line:
        mix_into(out, brass(note, length, rng), at, 0.35)
    for note in ["C4", "E4", "G4", "C5"]:
        mix_into(out, brass(note, 0.9, rng), 0.42, 0.16)
    mix_into(out, cymbal(rng, 2.0), 0.42, 0.25)
    mix_into(out, thump(100, 60, 0.8, 0.25), 0.42, 0.5)
    out = soft_clip(out, 1.2)
    return reverb(out, 1.6, 0.3, rng)


@sfx
def WallSmash(rng):
    """Ball smashes past the end wall: a crumbling crash and a big fanfare."""
    d = 4.2
    out = np.zeros(n_of(d))
    mix_into(out, lowpass(noise(0.6, rng), 2500) * env_exp(0.6, 0.12, 0.002), 0.0, 1.0)
    mix_into(out, thump(90, 40, 0.9, 0.25), 0.0, 1.0)
    for _ in range(40):  # bricks tumbling
        at = rng.uniform(0.03, 1.0)
        k = modes(0.12, [rng.uniform(300, 1200), rng.uniform(1200, 3000)], [0.04, 0.02], [1, 0.4], rng)
        mix_into(out, k, at, rng.uniform(0.1, 0.4) * (1.1 - at))
    line = [("C5", 0.35, 0.1), ("C5", 0.47, 0.1), ("C5", 0.59, 0.1), ("E5", 0.71, 0.22), ("G5", 0.95, 0.22), ("C6", 1.19, 1.6)]
    for note, at, length in line:
        mix_into(out, brass(note, length, rng), at, 0.33)
    for note in ["C4", "G4", "C5", "E5"]:
        mix_into(out, brass(note, 1.5, rng), 1.19, 0.14)
    mix_into(out, cymbal(rng, 0.8, swell=True), 0.4, 0.15)
    mix_into(out, cymbal(rng, 2.5), 1.19, 0.3)
    mix_into(out, thump(100, 55, 1.0, 0.3), 1.19, 0.6)
    out = soft_clip(out, 1.2)
    return reverb(out, 1.8, 0.3, rng)


# ====================================================================== menus


@sfx
def Click(rng):
    t = time(0.05)
    x = np.sin(2 * np.pi * 1900 * t) * np.exp(-t / 0.008) + 0.4 * np.sin(2 * np.pi * 3800 * t) * np.exp(-t / 0.004)
    x[: n_of(0.002)] += click_transient(rng, 0.002, 3000) * 0.3
    return x


@sfx
def Purchase(rng):
    """Cash register: 'ka' (mechanism) + 'ching' (bell) + coins."""
    out = np.zeros(n_of(1.6))
    for at in (0.0, 0.035):
        mix_into(out, bandpass(noise(0.04, rng), 600, 4000) * env_exp(0.04, 0.008, 0.0003), at, 0.7)
        mix_into(out, modes(0.08, [700, 1600], [0.02, 0.01], [1, 0.5], rng), at, 0.4)
    mix_into(out, bell(2650, 1.5, 0.6, rng, 0.7), 0.09, 0.6)
    mix_into(out, bell(3980, 1.2, 0.45, rng, 0.5), 0.09, 0.35)
    for _ in range(8):
        f = rng.uniform(3500, 6500)
        mix_into(out, modes(0.3, [f, f * 1.41], [0.08, 0.05], [1, 0.4], rng), rng.uniform(0.12, 0.5), rng.uniform(0.1, 0.25))
    return reverb(out, 0.7, 0.18, rng, 10000)


@sfx
def Sell(rng):
    """Handful of coins."""
    out = np.zeros(n_of(1.0))
    for i in range(10):
        f = rng.uniform(3000, 6000)
        at = 0.045 * i + rng.uniform(0, 0.03)
        mix_into(out, modes(0.35, [f, f * 1.41, f * 2.2], [0.1, 0.06, 0.03], [1, 0.5, 0.25], rng), at, rng.uniform(0.2, 0.45))
    return reverb(out, 0.6, 0.18, rng, 10000)


@sfx
def Equip(rng):
    out = np.zeros(n_of(0.5))
    mix_into(out, whoosh(0.2, 500, 3200, 3200, rng, 0.6, 0.9), 0.0, 0.5)
    mix_into(out, modes(0.2, [1500, 3300], [0.04, 0.02], [1, 0.4], rng), 0.17, 0.7)
    mix_into(out, chime(hz("A6"), 0.3, 0.1), 0.17, 0.2)
    return reverb(out, 0.4, 0.12, rng)


@sfx
def Travel(rng):
    """Teleport: rising shimmering sweep."""
    d = 1.8
    out = np.zeros(n_of(d))
    t = time(1.3)
    f = 180 * 2 ** (3 * t / 1.3)
    tone = np.sin(phase_of(f, len(t)) + 1.5 * np.sin(phase_of(f * 2.01, len(t))))
    env = np.interp(t, [0, 0.2, 1.1, 1.3], [0, 1, 0.8, 0])
    mix_into(out, tone * env, 0.0, 0.35)
    mix_into(out, whoosh(1.3, 300, 1500, 6000, rng, 0.6, 0.7), 0.0, 0.7)
    mix_into(out, sparkle(1.2, rng, 30, 2000, 10000, True, 0.15), 0.1, 0.4)
    mix_into(out, thump(200, 400, 0.2, 0.08) * 0.5, 1.15, 0.6)
    return reverb(out, 1.0, 0.3, rng, 9000)


@sfx
def Error(rng):
    """Soft descending 'bonk-bonk' (not a harsh buzzer)."""
    out = np.zeros(n_of(0.5))
    for i, f in enumerate([330, 247]):
        t = time(0.22)
        tone = np.sin(2 * np.pi * f * t) + 0.3 * np.sin(2 * np.pi * f * 2 * t) + 0.15 * triangle_bl(f * 3, 0.22)
        mix_into(out, lowpass(tone, 1800) * env_exp(0.22, 0.06, 0.004), i * 0.13, 0.5)
    return reverb(out, 0.3, 0.1, rng)

