"""Music loops (one per world style) and ambience loops. All stereo and seamless: reverb tails and
anything that runs past the end are folded back onto the start, so Looped = true never clicks.
The melodies are original, written for this game."""

import numpy as np

from dsp import (
    adsr,
    additive,
    bandpass,
    env_exp,
    fm_bell,
    highpass,
    hz,
    karplus,
    lowpass,
    midi,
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
from sfx import babble, clap, thump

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
    def __init__(self, bpm, bars, rng):
        self.beat = 60.0 / bpm
        self.bars = bars
        self.length = bars * 4 * self.beat
        self.rng = rng
        self.dry = np.zeros((n_of(self.length + 5), 2))
        self.send = np.zeros_like(self.dry)  # goes through the reverb

    def note(self, inst, note, beat, beats, vel=0.8, gain=1.0, pan_pos=0.0, verb=0.3):
        f = hz(note) if isinstance(note, str) else hz(int(note))
        x = inst(f, beats * self.beat, vel, self.rng) * gain * vel
        st = pan(x, pan_pos)
        mix_into(self.dry, st, beat * self.beat)
        mix_into(self.send, st * verb, beat * self.beat)

    def hit(self, drum, beat, vel=0.8, gain=1.0, pan_pos=0.0, verb=0.15, **kw):
        x = drum(vel, self.rng, **kw) * gain
        st = pan(x, pan_pos)
        mix_into(self.dry, st, beat * self.beat)
        mix_into(self.send, st * verb, beat * self.beat)

    def render(self, room=1.6, bright=6000):
        wet = reverb_stereo(self.send, room, 1.0, self.rng, bright)
        wet = wet - np.concatenate([self.send, np.zeros((len(wet) - len(self.send), 2))]) * 0.5  # wet only
        out = np.zeros((max(len(wet), len(self.dry)), 2))
        out[: len(self.dry)] += self.dry
        out[: len(wet)] += wet * 0.8
        return fold_tail(out, self.length)


def phrase(song, inst, notes, bar, **kw):
    """notes: [(beat in phrase, length in beats, note name)], starting at `bar`."""
    for beat, length, note in notes:
        song.note(inst, note, bar * 4 + beat, length, **kw)


def humanize(rng, amount=0.08):
    return 1 - rng.uniform(0, amount)


# ====================================================================== Backyard: relaxed, sunny (88 bpm, C major)


@track
def MusicBackyard(rng):
    s = Song(88, 16, rng)
    chords = [  # (arp voicing, bass root, fifth)
        (["C4", "E4", "G4", "B4"], "C2", "G2"),
        (["A3", "C4", "E4", "G4"], "A1", "E2"),
        (["D4", "F4", "A4", "C5"], "D2", "A2"),
        (["G3", "B3", "D4", "F4"], "G1", "D2"),
    ]
    arp = [0, 2, 1, 3, 2, 1, 3, 2]
    for bar in range(16):
        voicing, root, fifth = chords[bar % 4]
        for i, idx in enumerate(arp):
            s.note(i_pluck, voicing[idx], bar * 4 + i * 0.5, 1.2, humanize(rng) * (0.85 if i % 2 else 1), 0.5, 0.35 * (1 if i % 2 else -1), 0.3)
        s.note(i_bass, root, bar * 4, 1.5, 0.8, 0.8, 0, 0.05)
        s.note(i_bass, root, bar * 4 + 2, 0.5, 0.6, 0.8, 0, 0.05)
        s.note(i_bass, fifth, bar * 4 + 2.5, 1.4, 0.7, 0.8, 0, 0.05)
        for i in range(8):
            s.hit(d_shaker, bar * 4 + i * 0.5, (0.5 if i % 2 else 0.3) * humanize(rng, 0.2), 0.25, 0.4, 0.1)
        s.hit(d_rim, bar * 4 + 1, 0.6, 0.35, -0.1)
        s.hit(d_rim, bar * 4 + 3, 0.6, 0.35, -0.1)
        s.hit(d_kick, bar * 4, 0.8, 0.55, 0, 0.02)
        s.hit(d_kick, bar * 4 + 2.5, 0.5, 0.55, 0, 0.02)
    a1 = [(0, 1.5, "E5"), (1.5, 0.5, "D5"), (2, 1, "C5"), (3, 1, "G4"), (4, 1.5, "A4"), (5.5, 0.5, "C5"), (6, 2, "E5"),
          (8, 1.5, "F5"), (9.5, 0.5, "E5"), (10, 1, "D5"), (11, 1, "A4"), (12, 1, "B4"), (13, 1, "D5"), (14, 2, "G5")]
    a2 = [(0, 1.5, "E5"), (1.5, 0.5, "D5"), (2, 1, "C5"), (3, 1, "G4"), (4, 1.5, "A4"), (5.5, 0.5, "C5"), (6, 1, "E5"), (7, 1, "G5"),
          (8, 1.5, "F5"), (9.5, 0.5, "A5"), (10, 1, "G5"), (11, 1, "F5"), (12, 1, "D5"), (13, 1, "B4"), (14, 2, "C5")]
    phrase(s, i_epiano, a1, 4, vel=0.8, gain=0.5, pan_pos=0.1, verb=0.45)
    phrase(s, i_epiano, a2, 8, vel=0.8, gain=0.5, pan_pos=0.1, verb=0.45)
    phrase(s, i_glock, [(b, l, n) for b, l, n in a1], 12, vel=0.7, gain=0.25, pan_pos=-0.2, verb=0.5)
    phrase(s, i_epiano, a1, 12, vel=0.6, gain=0.35, pan_pos=0.1, verb=0.45)
    return s.render(1.8, 5000)


# ====================================================================== Sandlot: upbeat, playful (124 bpm, G major)


@track
def MusicSandlot(rng):
    s = Song(124, 20, rng)
    G, D, Em, C, Bm = (["G3", "B3", "D4"], "G1"), (["F#3", "A3", "D4"], "D2"), (["G3", "B3", "E4"], "E2"), (["G3", "C4", "E4"], "C2"), (["F#3", "B3", "D4"], "B1")
    chords = [G, D, Em, C] * 3 + [C, D, Bm, Em] + [C, D, G, D]
    for bar, (voicing, root) in enumerate(chords):
        r = midi(root)
        for i in range(8):  # bouncing octave bass
            s.note(i_bass, r + (12 if i % 2 else 0), bar * 4 + i * 0.5, 0.45, 0.75 if i % 2 else 0.9, 0.7, 0, 0.03)
        for off in (0.5, 1.5, 2.5, 3.5):  # off-beat chord stabs
            for k, n in enumerate(voicing):
                s.note(i_chip_chord, n, bar * 4 + off, 0.3, 0.8, 0.16, -0.3 + 0.3 * k, 0.2)
        s.hit(d_kick, bar * 4, 1.0, 0.8, 0, 0.02)
        s.hit(d_kick, bar * 4 + 2, 1.0, 0.8, 0, 0.02)
        if bar % 2:
            s.hit(d_kick, bar * 4 + 2.75, 0.6, 0.8, 0, 0.02)
        s.hit(d_snare, bar * 4 + 1, 0.9, 0.45, 0.05, 0.2)
        s.hit(d_snare, bar * 4 + 3, 0.9, 0.45, 0.05, 0.2)
        for i in range(8):
            open_ = bar % 2 == 1 and i == 7
            s.hit(d_hat, bar * 4 + i * 0.5, (0.7 if i % 2 == 0 else 0.45) * humanize(rng, 0.15), 0.3, 0.35, 0.05, open_=open_)
    p1 = [(0, 0.5, "B4"), (0.5, 0.5, "D5"), (1, 1, "G5"), (2, 0.5, "F#5"), (2.5, 0.5, "E5"), (3, 1, "D5"),
          (4, 0.5, "A4"), (4.5, 0.5, "D5"), (5, 1, "F#5"), (6, 1, "E5"), (7, 1, "D5"),
          (8, 0.5, "B4"), (8.5, 0.5, "E5"), (9, 1, "G5"), (10, 0.5, "F#5"), (10.5, 0.5, "G5"), (11, 1, "B5"),
          (12, 1.5, "A5"), (13.5, 0.5, "G5"), (14, 1, "E5"), (15, 1, "D5")]
    p2 = p1[:11] + [(8, 0.5, "B4"), (8.5, 0.5, "E5"), (9, 0.5, "G5"), (9.5, 0.5, "B5"), (10, 1, "A5"), (11, 1, "G5"),
                    (12, 1, "E5"), (13, 1, "G5"), (14, 2, "G5")]
    b1 = [(0, 1, "E5"), (1, 1, "G5"), (2, 1.5, "C6"), (3.5, 0.5, "B5"), (4, 1, "A5"), (5, 1, "F#5"), (6, 2, "D5"),
          (8, 1, "D5"), (9, 1, "F#5"), (10, 1.5, "B5"), (11.5, 0.5, "A5"), (12, 1, "G5"), (13, 1, "E5"), (14, 2, "B4")]
    b2 = [(0, 1, "E5"), (1, 1, "G5"), (2, 1.5, "C6"), (3.5, 0.5, "B5"), (4, 1, "A5"), (5, 1, "B5"), (6, 2, "C6"),
          (8, 3, "B5"), (11, 1, "A5"), (12, 2, "A5"), (14, 1, "F#5"), (15, 1, "D5")]
    kw = dict(vel=0.85, gain=0.32, pan_pos=0.05, verb=0.25)
    phrase(s, i_square, p1, 4, **kw)
    phrase(s, i_square, p2, 8, **kw)
    phrase(s, i_square, b1, 12, **kw)
    phrase(s, i_square, b2, 16, **kw)
    # glockenspiel doubles the melody an octave up in the second half
    up = lambda notes: [(b, l, midi(n) + 12) for b, l, n in notes]  # noqa: E731
    phrase(s, i_glock, up(b1), 12, vel=0.6, gain=0.12, pan_pos=-0.3, verb=0.4)
    phrase(s, i_glock, up(b2), 16, vel=0.6, gain=0.12, pan_pos=-0.3, verb=0.4)
    return s.render(1.2, 7000)


# ====================================================================== Stadium: ballpark organ (112 bpm, F major)


@track
def MusicStadium(rng):
    s = Song(112, 16, rng)
    F, Bb, C7, Dm, G7 = (
        (["A3", "C4", "F4"], "F1"),
        (["Bb3", "D4", "F4"], "Bb1"),
        (["Bb3", "C4", "E4"], "C2"),
        (["A3", "D4", "F4"], "D2"),
        (["B3", "D4", "F4"], "G1"),
    )
    chords = [F, Bb, C7, F, Dm, Bb, G7, C7] * 2
    walk = [0, 7, 12, 7]
    for bar, (voicing, root) in enumerate(chords):
        r = midi(root)
        for i, step in enumerate(walk):
            s.note(i_bass, r + step, bar * 4 + i, 0.8, 0.85, 0.75, 0, 0.03)
        for off in (0.5, 1.5, 2.5, 3.5):
            for n in voicing:
                s.note(i_organ, n, bar * 4 + off, 0.35, 0.8, 0.1, -0.25, 0.3)
        s.hit(d_kick, bar * 4, 1.0, 0.75, 0, 0.05)
        s.hit(d_kick, bar * 4 + 2, 1.0, 0.75, 0, 0.05)
        s.hit(d_clap, bar * 4 + 1, 0.9, 0.5, 0.1, 0.6)
        s.hit(d_clap, bar * 4 + 3, 0.9, 0.5, 0.1, 0.6)
        for i in range(8):
            s.hit(d_tamb, bar * 4 + i * 0.5, (0.6 if i % 2 else 0.35) * humanize(rng, 0.2), 0.3, 0.45, 0.2)
    s1 = [(0, 0.5, "C5"), (0.5, 0.5, "F5"), (1, 0.5, "A5"), (1.5, 0.5, "C6"), (2, 1, "A5"), (3, 1, "F5"),
          (4, 0.5, "D5"), (4.5, 0.5, "F5"), (5, 0.5, "Bb5"), (5.5, 0.5, "D6"), (6, 1, "Bb5"), (7, 1, "F5"),
          (8, 0.5, "E5"), (8.5, 0.5, "G5"), (9, 0.5, "Bb5"), (9.5, 0.5, "C6"), (10, 1, "E6"), (11, 1, "C6"),
          (12, 1, "F6"), (13, 0.5, "C6"), (13.5, 0.5, "A5"), (14, 2, "F5")]
    s2 = [(0, 1, "D5"), (1, 1, "F5"), (2, 1, "A5"), (3, 1, "D6"), (4, 1, "Bb5"), (5, 0.5, "A5"), (5.5, 0.5, "G5"), (6, 2, "F5"),
          (8, 1, "B4"), (9, 1, "D5"), (10, 1, "F5"), (11, 1, "G5"),
          (12, 0.5, "C6"), (12.5, 0.5, "C6"), (13, 0.5, "C6"), (13.5, 0.5, "Bb5"), (14, 1, "G5"), (15, 1, "E5")]
    # staccato-ish lead: shorten notes a little
    short = lambda notes: [(b, l * 0.85, n) for b, l, n in notes]  # noqa: E731
    kw = dict(vel=0.9, gain=0.3, pan_pos=0.1, verb=0.35)
    phrase(s, i_organ, short(s1), 0, **kw)
    phrase(s, i_organ, short(s2), 4, **kw)
    phrase(s, i_organ, short(s1), 8, **kw)
    phrase(s, i_organ, [(b, l, midi(n) - 12) for b, l, n in short(s1)], 8, vel=0.9, gain=0.18, pan_pos=-0.1, verb=0.35)
    phrase(s, i_organ, short(s2), 12, **kw)
    return s.render(2.4, 4500)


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
    """Summer afternoon: cicadas swelling, breeze, a few birds."""
    L = 40.0
    buf = np.zeros((n_of(L), 2))
    buf += stereo_bed(L, rng, lambda x: lowpass(x, 350), 0.45, 0.6 + 0.4 * loop_lfo(L, 2))
    t = time(L)
    for side, (freq, pulse, cycles) in enumerate([(5200, 47, 4), (6100, 53, 5)]):
        n = circ(noise(L, rng), lambda x: bandpass(x, freq * 0.85, freq * 1.15))
        pulses = (0.5 + 0.5 * np.sin(2 * np.pi * pulse * t)) ** 4
        swell = loop_lfo(L, cycles, side * 2.0) ** 2
        buf[:, side] += n * pulses * swell * 0.35
        buf[:, 1 - side] += n * pulses * swell * 0.1
    birds(buf, L, rng, 8, 0.18)
    return finish_ambient(buf, L, rng, 1.0, 0.25)


@track
def AmbientStadium(rng):
    """Crowd murmur with the odd clap and whistle."""
    L = 40.0
    crowd = babble(L, rng, voices=70)
    for ch in range(2):
        crowd[:, ch] = circ(crowd[:, ch], lambda x: lowpass(x, 2800))
    crowd /= np.max(np.abs(crowd))
    buf = crowd * 0.8
    buf += stereo_bed(L, rng, lambda x: lowpass(x, 900), 0.25, 0.8 + 0.2 * loop_lfo(L, 3))
    for _ in range(4):  # small bursts of clapping somewhere in the stands
        at = rng.uniform(0, L)
        side = rng.uniform(-1, 1)
        for k in range(rng.integers(8, 20)):
            mix_into(buf, pan(clap(rng, 0.6), side + rng.uniform(-0.2, 0.2)), at + k * rng.uniform(0.12, 0.3), 0.12, wrap=True)
    for _ in range(3):
        d = rng.uniform(0.5, 1.0)
        tt = time(d)
        f = rng.uniform(2300, 3100) * (1 + 0.1 * np.sin(np.pi * tt / d))
        mix_into(buf, pan(np.sin(phase_of(f, len(tt))) * np.sin(np.pi * tt / d), rng.uniform(-0.8, 0.8)), rng.uniform(0, L), 0.05, wrap=True)
    return finish_ambient(buf, L, rng, 2.2, 0.45)

