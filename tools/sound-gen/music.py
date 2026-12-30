"""Instruments, drums and the step sequencer used by songs.py, plus the ambience loops.
Ambience loops are stereo and seamless: reverb tails and anything that runs past the end are folded
back onto the start, so Looped = true never clicks."""

import numpy as np

from dsp import (
    SR,
    adsr,
    additive,
    bandpass,
    env_exp,
    fm_bell,
    highpass,
    hz,
    karplus,
    lowpass,
    mix_into,
    modes,
    n_of,
    noise,
    pan,
    phase_of,
    reverb_stereo,
    saw_bl,
    sine,
    square_bl,
    time,
    triangle_bl,
    fold_tail,
)
from sfx import clap, thump

MUSIC = {}


def track(fn):
    MUSIC[fn.__name__] = fn
    return fn


# ====================================================================== instruments
# Each takes (frequency Hz, length seconds, velocity 0..1, rng) and returns mono audio.


def i_pluck(f, d, v, rng):
    x = karplus(f, d + 1.2, rng, decay=0.997, bright=0.35 + 0.3 * v)
    return lowpass(x, 5000) * env_exp(d + 1.2, d + 0.6, 0.001)


def i_epiano(f, d, v, rng):
    t = time(d + 1.0)
    x = fm_bell(f, d + 1.0, ratio=1.0, index=1.2 + v, decay=0.9 + d * 0.4)
    x += 0.25 * fm_bell(f * 4, d + 1.0, ratio=1.0, index=0.5, decay=0.25)
    release = np.clip((d + 0.4 - t) / 0.4, 0, 1)
    return x * release


def i_bass(f, d, v, rng):
    x = 0.8 * sine(f, d + 0.3) + 0.35 * triangle_bl(f, d + 0.3) + 0.15 * saw_bl(f, d + 0.3, brightness=0.6)
    x = lowpass(x, 700 + 500 * v)
    return x * adsr(d, 0.005, 0.25, 0.6, 0.08, total=len(x))


def i_square(f, d, v, rng):
    t = time(d + 0.2)
    vib_depth = 0.12 * np.clip((t - 0.18) / 0.2, 0, 1)
    freq = f * 2 ** (vib_depth * np.sin(2 * np.pi * 5.5 * t) / 12)
    top = max(1, int(16000 / f))
    x = np.zeros(len(t))
    ph = phase_of(freq, len(t))
    for k in range(1, min(top, 25) + 1, 2):
        x += np.sin(ph * k) / k * 0.82 ** (k - 1)
    x = lowpass(x, 3800)
    return x * adsr(d, 0.006, 0.15, 0.7, 0.12, total=len(x))


def i_chip_chord(f, d, v, rng):
    x = triangle_bl(f, d + 0.1) * 0.7 + 0.3 * square_bl(f, d + 0.1, brightness=0.6)
    return lowpass(x, 3000) * adsr(d, 0.003, 0.06, 0.3, 0.05, total=n_of(d + 0.1))


DRAWBARS = [(0.5, 0.55), (1, 1.0), (1.5, 0.35), (2, 0.8), (3, 0.45), (4, 0.35), (6, 0.15), (8, 0.12)]


def i_organ(f, d, v, rng):
    t = time(d + 0.15)
    x = additive(f, d + 0.15, DRAWBARS)
    # rotating-speaker feel: fast tremolo + tiny vibrato
    x *= 1 + 0.18 * np.sin(2 * np.pi * 6.3 * t)
    key_click = highpass(noise(0.01, rng), 2000) * np.linspace(1, 0, n_of(0.01)) * 0.15
    x[: len(key_click)] += key_click
    x = lowpass(x, 6000)
    return x * adsr(d, 0.004, 0.1, 0.85, 0.06, total=len(x))


def i_glock(f, d, v, rng):
    return modes(1.5, [f, f * 2.76, f * 5.4], [0.6, 0.2, 0.08], [1, 0.3, 0.1], rng)


# ---------------------------------------------------------------- drums: (velocity, rng) -> mono


def d_kick(v, rng):
    x = thump(150, 48, 0.45, 0.13)
    x[: n_of(0.003)] += highpass(noise(0.003, rng), 1500) * 0.4
    return x * v


def d_snare(v, rng):
    t = time(0.3)
    tone = np.sin(2 * np.pi * 190 * t) * np.exp(-t / 0.05)
    rattle = bandpass(noise(0.3, rng), 1200, 9000) * np.exp(-t / 0.09)
    return (tone * 0.6 + rattle) * v


def d_hat(v, rng, open_=False):
    d = 0.35 if open_ else 0.08
    x = highpass(noise(d, rng), 7000) * env_exp(d, 0.12 if open_ else 0.022, 0.0005)
    return x * v


def d_shaker(v, rng):
    x = bandpass(noise(0.1, rng), 3500, 10000) * np.interp(time(0.1), [0, 0.015, 0.1], [0, 1, 0])
    return x * v


def d_rim(v, rng):
    return modes(0.1, [1750, 3900], [0.02, 0.01], [1, 0.4], rng) * v


def d_tamb(v, rng):
    jingle = modes(0.2, [5200, 6900, 8300], [0.06, 0.05, 0.04], [1, 0.8, 0.6], rng, 0.03)
    return (jingle * 0.5 + highpass(noise(0.2, rng), 6000) * env_exp(0.2, 0.04)) * v


def d_clap(v, rng):
    return clap(rng) * v


# ====================================================================== sequencer


class Song:
    """Collects notes and drum hits (times in beats) into a stereo mix with a reverb send.
    bus="pump" puts a part on a bus that ducks on every beat (the 'sidechain pump' of dance music)."""

    def __init__(self, bpm, bars, rng, tail=6.0):
        self.beat = 60.0 / bpm
        self.bars = bars
        self.length = bars * 4 * self.beat
        self.rng = rng
        self.dry = np.zeros((n_of(self.length + tail), 2))
        self.send = np.zeros_like(self.dry)  # goes through the reverb
        self.pump = np.zeros_like(self.dry)
        self.pump_beats: list[float] = []

    def _add(self, st, beat, verb, bus):
        target = self.pump if bus == "pump" else self.dry
        mix_into(target, st, beat * self.beat)
        mix_into(self.send, st * verb, beat * self.beat)

    def note(self, inst, note, beat, beats, vel=0.8, gain=1.0, pan_pos=0.0, verb=0.3, bus="main"):
        f = hz(note) if isinstance(note, str) else hz(int(note))
        x = inst(f, beats * self.beat, vel, self.rng) * gain * vel
        self._add(pan(x, pan_pos), beat, verb, bus)

    def hit(self, drum, beat, vel=0.8, gain=1.0, pan_pos=0.0, verb=0.15, **kw):
        x = drum(vel, self.rng, **kw) * gain
        self._add(pan(x, pan_pos), beat, verb, "main")

    def add_audio(self, x, beat, gain=1.0, verb=0.0):
        """Mixes prepared stereo audio (risers, effects) in at a beat."""
        self._add(x * gain, beat, verb, "main")

    def duck_on(self, beat):
        self.pump_beats.append(beat)

    def _mix(self, room, bright):
        pumped = self.pump.copy()
        if self.pump_beats:
            env = np.ones(len(pumped))
            t = np.arange(len(pumped)) / SR
            for b in self.pump_beats:
                start = n_of(b * self.beat)
                seg = t[start : start + n_of(self.beat)] - b * self.beat
                env[start : start + len(seg)] = np.minimum(env[start : start + len(seg)], 1 - 0.75 * np.exp(-seg / (self.beat * 0.28)))
            pumped *= env[:, None]
        wet = reverb_stereo(self.send, room, 1.0, self.rng, bright)
        wet = wet - np.concatenate([self.send, np.zeros((len(wet) - len(self.send), 2))]) * 0.5  # wet only
        out = np.zeros((max(len(wet), len(self.dry)), 2))
        out[: len(self.dry)] += self.dry + pumped
        out[: len(wet)] += wet * 0.8
        return out

    def render(self, room=1.6, bright=6000):
        """Seamless loop of exactly `bars` bars (tails folded onto the start)."""
        return fold_tail(self._mix(room, bright), self.length)

    def render_track(self, room=1.6, bright=6000):
        """A finished piece: plays `bars` bars and lets the last notes and reverb ring out."""
        out = self._mix(room, bright)
        level = np.max(np.abs(out), axis=1)
        loud = np.nonzero(level > np.max(level) * 10 ** (-60 / 20))[0]
        end = min(len(out), loud[-1] + n_of(0.05)) if len(loud) else len(out)
        out = out[:end]
        f = min(n_of(1.0), len(out))
        out[-f:] *= np.linspace(1, 0, f)[:, None] ** 2
        return out


def phrase(song, inst, notes, bar, **kw):
    """notes: [(beat in phrase, length in beats, note name)], starting at `bar`."""
    for beat, length, note in notes:
        song.note(inst, note, bar * 4 + beat, length, **kw)


def humanize(rng, amount=0.08):
    return 1 - rng.uniform(0, amount)


# ====================================================================== ambience


def circ(x, fn):
    """Apply a filter as if the signal were circular (so a loop has no seam)."""
    n = len(x)
    return fn(np.concatenate([x, x]))[n:]


def loop_lfo(seconds, cycles, phase=0.0):
    """Slow LFO 0..1 with a whole number of cycles in the loop, so it matches up at the seam."""
    t = time(seconds)
    return 0.5 + 0.5 * np.sin(2 * np.pi * cycles * t / seconds + phase)


def stereo_bed(seconds, rng, fn, level, lfo):
    left = circ(noise(seconds, rng), fn) * lfo
    right = circ(noise(seconds, rng), fn) * np.roll(lfo, n_of(1.3))
    return np.stack([left, right], axis=1) * level


def chirp(rng, kind):
    if kind == "tweet":  # two quick rising-falling whistles
        out = np.zeros(n_of(0.4))
        base = rng.uniform(2800, 4200)
        for i in range(rng.integers(2, 4)):
            d = rng.uniform(0.06, 0.1)
            t = time(d)
            f = base * (1 + 0.35 * np.sin(np.pi * t / d))
            mix_into(out, np.sin(phase_of(f, len(t))) * np.sin(np.pi * t / d), i * (d + 0.04))
        return out
    if kind == "trill":  # fast repeated down-chirps
        out = np.zeros(n_of(1.0))
        base = rng.uniform(3500, 5500)
        count = rng.integers(6, 14)
        for i in range(count):
            d = 0.035
            t = time(d)
            f = base * (1.25 - 0.4 * t / d)
            mix_into(out, np.sin(phase_of(f, len(t))) * np.sin(np.pi * t / d) * (1 - 0.5 * i / count), i * 0.055)
        return out
    # warble: slow FM song phrase
    d = rng.uniform(0.5, 0.9)
    t = time(d)
    f = rng.uniform(2000, 3000) * (1 + 0.25 * np.sin(2 * np.pi * rng.uniform(8, 14) * t)) * (1 + 0.3 * t / d)
    return np.sin(phase_of(f, len(t))) * np.sin(np.pi * t / d) ** 0.7


def birds(buf, seconds, rng, count, level):
    for _ in range(count):
        x = chirp(rng, rng.choice(["tweet", "trill", "warble"]))
        mix_into(buf, pan(x, rng.uniform(-0.9, 0.9)), rng.uniform(0, seconds), level * rng.uniform(0.3, 1.0), wrap=True)


def finish_ambient(buf, seconds, rng, room, mix):
    wet = reverb_stereo(buf, room, mix, rng, 5000)
    return fold_tail(wet, seconds)


@track
def AmbientBackyard(rng):
    """Light wind, rustling leaves, birds."""
    L = 40.0
    buf = np.zeros((n_of(L), 2))
    buf += stereo_bed(L, rng, lambda x: lowpass(x, 450), 1.0, 0.5 + 0.5 * loop_lfo(L, 3))
    buf += stereo_bed(L, rng, lambda x: bandpass(x, 2500, 7000), 0.025, loop_lfo(L, 5, 1.0) ** 2)
    birds(buf, L, rng, 22, 0.35)
    return finish_ambient(buf, L, rng, 1.2, 0.3)


@track
def AmbientSandlot(rng):
    """Open neighbourhood lot on a summer afternoon: warm breeze, rustling trees, birds, and now and
    then the knock of a bat from a game somewhere down the street.
    (No cicadas: pulsed insect noise sounded like a bee buzzing next to your ear.)"""
    L = 40.0
    buf = np.zeros((n_of(L), 2))
    buf += stereo_bed(L, rng, lambda x: lowpass(x, 380), 1.0, 0.45 + 0.55 * loop_lfo(L, 2))
    buf += stereo_bed(L, rng, lambda x: bandpass(x, 1800, 6000), 0.03, loop_lfo(L, 4, 2.0) ** 2)
    birds(buf, L, rng, 14, 0.25)
    for _ in range(5):  # distant bat knocks: dull, far away, lots of room
        f = rng.uniform(480, 620)
        knock = modes(0.3, [f, f * 2.3, f * 3.4], [0.04, 0.025, 0.015], [1, 0.6, 0.3], rng, 0.03)
        knock = lowpass(knock, 1800)
        mix_into(buf, pan(knock, rng.uniform(-0.7, 0.7)), rng.uniform(0, L), 0.18, wrap=True)
    return finish_ambient(buf, L, rng, 1.6, 0.4)


@track
def AmbientStadium(rng):
    """Quiet open-air stadium between hits: breeze, a faint distant crowd 'air' (filtered noise, no
    voices), scattered claps, and once per loop a distant clapping chant (clap, clap, clap-clap-clap).
    No synthetic voices: a constant murmur sounded weird and covered the music. The crowd shouts
    only on good hits (CrowdCheer / CrowdRoar)."""
    L = 40.0
    buf = np.zeros((n_of(L), 2))
    buf += stereo_bed(L, rng, lambda x: lowpass(x, 380), 0.8, 0.5 + 0.5 * loop_lfo(L, 2))  # breeze
    buf += stereo_bed(L, rng, lambda x: bandpass(x, 250, 1400), 0.10, 0.7 + 0.3 * loop_lfo(L, 3, 1.0))  # far crowd air
    for _ in range(5):  # a few people clapping here and there
        at = rng.uniform(0, L)
        side = rng.uniform(-1, 1)
        for k in range(rng.integers(4, 10)):
            mix_into(buf, pan(clap(rng, 0.5), side + rng.uniform(-0.2, 0.2)), at + k * rng.uniform(0.15, 0.35), 0.06, wrap=True)
    # the chant: the whole stand claps a rhythm together, 3 times, far away
    beat = 0.5
    pattern = [0, 1, 2, 2.5, 3]  # clap . clap . clap-clap-clap
    start = rng.uniform(5, 25)
    for rep in range(3):
        for b in pattern:
            t0 = start + (rep * 5 + b) * beat
            for _ in range(35):  # many hands, never exactly together
                mix_into(buf, pan(clap(rng, 0.45), rng.uniform(-1, 1)), t0 + rng.normal(0, 0.018), 0.06 * (0.8 + 0.2 * rep), wrap=True)
    for ch in range(2):
        buf[:, ch] = circ(buf[:, ch], lambda x: lowpass(x, 4500))  # distance
    return finish_ambient(buf, L, rng, 2.4, 0.5)



def gull(rng):
    """A seagull call: a few falling 'kee-ow' cries. Soft harmonics, smooth envelopes (no buzz)."""
    out = np.zeros(n_of(2.0))
    base = rng.uniform(1100, 1500)
    at = 0.0
    for _ in range(rng.integers(2, 5)):
        d = rng.uniform(0.22, 0.38)
        t = time(d)
        f = base * (1.15 - 0.35 * (t / d) ** 1.5) * (1 + 0.012 * np.sin(2 * np.pi * 6 * t))
        ph = phase_of(f, len(t))
        cry = np.sin(ph) + 0.35 * np.sin(2 * ph) + 0.12 * np.sin(3 * ph)
        env = np.sin(np.pi * np.minimum(t / d * 1.4, 1.0)) ** 0.6 * (1 - 0.4 * t / d)
        mix_into(out, cry * env, at)
        at += d + rng.uniform(0.05, 0.14)
        base *= rng.uniform(0.95, 1.02)
    return lowpass(out, 3500)


@track
def AmbientBeach(rng):
    """Sunny beach: waves rolling in and washing out (a swell every ~8 s, never quite the same), a
    light sea breeze, and a few seagulls far off."""
    L = 40.0
    n = n_of(L)
    buf = np.zeros((n, 2))
    buf += stereo_bed(L, rng, lambda x: lowpass(x, 300), 0.5, 0.6 + 0.4 * loop_lfo(L, 2))  # breeze
    # waves: each one a swell of low rumble, then a brighter wash that fades out
    starts = np.arange(5) * 8.0 + rng.uniform(-1.2, 1.2, 5)
    for i, s in enumerate(starts):
        d = rng.uniform(6.5, 8.5)
        t = time(d)
        rise = rng.uniform(1.8, 2.6)
        env = np.where(t < rise, (t / rise) ** 2, np.exp(-(t - rise) / rng.uniform(1.4, 2.2)))
        for ch, side in enumerate((-1, 1)):
            rumble = lowpass(noise(d, rng), 500) * env * 1.6
            wash = bandpass(noise(d, rng), 900, 5000) * env ** 1.5 * 0.35
            w = rumble + wash
            lag = 0.12 * side * rng.uniform(0.3, 1.0)  # the wave breaks along the shore, left to right
            mix_into(buf[:, ch], w, s + max(0.0, lag), 0.9 + 0.2 * rng.uniform(), wrap=True)
    for _ in range(6):
        mix_into(buf, pan(gull(rng), rng.uniform(-0.9, 0.9)), rng.uniform(0, L), 0.06 * rng.uniform(0.5, 1.0), wrap=True)
    return finish_ambient(buf, L, rng, 1.4, 0.3)
