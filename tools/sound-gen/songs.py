"""The music: three original tracks per world (Backyard = chill, Sandlot = playful, Stadium = exciting,
Beach = sunny / tropical).
Each is a finished ~1.5 minute piece with an intro and an ending; the game plays a world's tracks one
after another in shuffled order.

Notation used below:
  mel("E5:1.5 D5:.5 C5 G4 | A4:2")  note:beats, the length carries on until changed; r = rest; | is
                                     only for reading (bars). Returns [(beat, beats, midi)].
  chords "Cmaj7 Am7 Dm7 G7"           one chord per bar; voiced automatically around the middle of the piano.
"""

import numpy as np
from scipy import signal

from dsp import (
    NOTE_INDEX,
    SR,
    adsr,
    bandpass,
    env_exp,
    highpass,
    karplus,
    lowpass,
    midi,
    modes,
    n_of,
    noise,
    phase_of,
    saw_bl,
    soft_clip,
    sweep_filter,
    time,
)
from music import (
    Song,
    d_clap,
    d_hat,
    d_kick,
    d_rim,
    d_shaker,
    d_snare,
    d_tamb,
    i_bass,
    i_chip_chord,
    i_epiano,
    i_glock,
    i_organ,
    i_pluck,
    i_square,
)
from sfx import thump

SONGS = {}


def song(fn):
    SONGS[fn.__name__] = fn
    return fn


# ====================================================================== notation


def mel(text, shift=0):
    out, beat, length = [], 0.0, 1.0
    for tok in text.replace("|", " ").split():
        name, _, dur = tok.partition(":")
        if dur:
            length = float(dur)
        if name != "r":
            out.append((beat, length, midi(name) + shift))
        beat += length
    return out


QUALITIES = {
    "": [0, 4, 7], "m": [0, 3, 7], "7": [0, 4, 7, 10], "maj7": [0, 4, 7, 11], "m7": [0, 3, 7, 10],
    "9": [0, 4, 7, 10, 14], "maj9": [0, 4, 7, 11, 14], "m9": [0, 3, 7, 10, 14], "6": [0, 4, 7, 9],
    "sus4": [0, 5, 7], "sus2": [0, 2, 7], "7sus4": [0, 5, 7, 10], "add9": [0, 4, 7, 14], "5": [0, 7, 12],
    "dim": [0, 3, 6],
}


def chord(name, center=64):
    """'Cmaj7' -> (voicing midi notes near `center`, bass root midi in octave 2, intervals)."""
    root = NOTE_INDEX[name[0]]
    rest = name[1:]
    if rest[:1] in ("#", "b"):
        root += 1 if rest[0] == "#" else -1
        rest = rest[1:]
    ivs = QUALITIES[rest]
    notes = [48 + root + i for i in ivs]
    while np.mean(notes) < center - 5:
        notes = sorted(notes[1:] + [notes[0] + 12])
    while np.mean(notes) > center + 5:
        notes = sorted([notes[-1] - 12] + notes[:-1])
    bass = 36 + (root % 12)
    if bass > 43:
        bass -= 12
    return notes, bass, ivs


def bars_of(text):
    return text.split()


def humanize(rng, amount=0.08):
    return 1 - rng.uniform(0, amount)


# ====================================================================== more instruments (f Hz, d seconds, v 0..1, rng)


def i_flute(f, d, v, rng):
    n = n_of(d + 0.3)
    t = np.arange(n) / SR
    vib = 0.16 * np.clip((t - 0.2) / 0.3, 0, 1) * np.sin(2 * np.pi * 5.0 * t)
    ph = phase_of(f * 2 ** (vib / 12), n)
    x = np.sin(ph) + 0.22 * np.sin(2 * ph) + 0.06 * np.sin(3 * ph)
    x += highpass(noise(d + 0.3, rng), 2500) * 0.025
    return x * adsr(d, 0.05, 0.2, 0.85, 0.15, total=n)


def i_whistle(f, d, v, rng):
    n = n_of(d + 0.2)
    t = np.arange(n) / SR
    vib = 0.25 * np.clip((t - 0.12) / 0.2, 0, 1) * np.sin(2 * np.pi * 5.8 * t)
    slide = -0.5 * np.exp(-t / 0.03)  # little scoop up into each note
    x = np.sin(phase_of(f * 2 ** ((vib + slide) / 12), n)) + highpass(noise(d + 0.2, rng), 3000) * 0.015
    return x * adsr(d, 0.03, 0.15, 0.8, 0.1, total=n)


def i_marimba(f, d, v, rng):
    dec = 0.5 * (440 / f) ** 0.4
    x = modes(dec * 4 + 0.1, [f, f * 3.93, f * 9.2], [dec, dec * 0.25, dec * 0.08], [1, 0.35, 0.1], rng)
    return lowpass(x, 6000)


def i_uke(f, d, v, rng):
    x = karplus(f, d + 0.8, rng, decay=0.994, bright=0.55 + 0.2 * v)
    return lowpass(x, 6000) * env_exp(d + 0.8, d + 0.3, 0.001)


def i_jangle(f, d, v, rng):
    """Bright clean electric guitar."""
    x = karplus(f, d + 0.6, rng, decay=0.996, bright=0.8)
    x = highpass(x, 150) * env_exp(d + 0.6, d * 0.7 + 0.15, 0.001)
    return x


def i_clav(f, d, v, rng):
    n = n_of(d + 0.05)
    x = signal.square(phase_of(f, n), 0.3) * 0.6 + signal.sawtooth(phase_of(f * 2, n)) * 0.2
    x = sweep_filter(x, 600 + 3500 * np.exp(-np.arange(n) / SR / 0.06), "lowpass", block=128)
    return x * adsr(d * 0.7, 0.002, 0.05, 0.5, 0.03, total=n)


def i_slap(f, d, v, rng):
    n = n_of(d + 0.15)
    t = np.arange(n) / SR
    x = 0.8 * np.sin(phase_of(f, n)) + 0.4 * signal.sawtooth(phase_of(f, n))
    x = sweep_filter(x, 400 + 2600 * np.exp(-t / 0.05), "lowpass", block=128)
    x[: n_of(0.004)] += highpass(noise(0.004, rng), 1500) * 0.4 * v
    return x * adsr(d, 0.003, 0.12, 0.55, 0.05, total=n)


def i_brass(f, d, v, rng):
    n = n_of(d + 0.2)
    raw = saw_bl(f, d + 0.2, vibrato=(5.5, 0.07))
    t = np.arange(n) / SR
    cutoff = 500 + 3200 * v * np.clip(t / 0.05, 0, 1) * (0.55 + 0.45 * np.exp(-t / 0.2))
    x = sweep_filter(raw, cutoff, "lowpass", block=128)
    return x * adsr(d, 0.03, 0.15, 0.75, 0.12, total=n)


def i_strings(f, d, v, rng):
    n = n_of(d + 0.6)
    x = np.zeros(n)
    for det in (-0.08, 0.0, 0.09):
        x += signal.sawtooth(phase_of(f * 2 ** (det / 12), n) + rng.uniform(0, 6.28))
    x = lowpass(x, 2200, 2)
    return x * adsr(d, 0.35, 0.5, 0.85, 0.5, total=n) * 0.5


def i_supersaw(f, d, v, rng):
    n = n_of(d + 0.3)
    x = np.zeros(n)
    for det in (-0.18, -0.1, -0.04, 0.0, 0.05, 0.11, 0.17):
        x += signal.sawtooth(phase_of(f * 2 ** (det / 12), n) + rng.uniform(0, 6.28))
    x = lowpass(x, 5200, 2)
    return x * adsr(d, 0.01, 0.3, 0.85, 0.2, total=n) * 0.25


def i_synth_pluck(f, d, v, rng):
    n = n_of(0.45)
    t = np.arange(n) / SR
    x = signal.sawtooth(phase_of(f, n)) + 0.5 * signal.sawtooth(phase_of(f * 1.005, n))
    x = sweep_filter(x, 500 + 5500 * np.exp(-t / 0.07), "lowpass", block=64)
    return x * np.exp(-t / 0.16) * 0.6


def i_power(f, d, v, rng, muted=False):
    """Distorted power chord (root, fifth, octave)."""
    n = n_of(d + 0.2)
    x = np.zeros(n)
    for ratio in (1.0, 1.4983, 2.0):
        for det in (-0.03, 0.03):
            x += signal.sawtooth(phase_of(f * ratio * 2 ** (det / 12), n) + rng.uniform(0, 6.28))
    x = soft_clip(x * 0.9, 3.5)
    x = highpass(lowpass(x, 1400 if muted else 3400, 2), 90)
    if muted:
        return x * env_exp(d + 0.2, 0.09, 0.002) * 0.8
    return x * adsr(d, 0.004, 0.4, 0.8, 0.1, total=n)


def i_power_mute(f, d, v, rng):
    return i_power(f, d, v, rng, muted=True)


def i_lead_guitar(f, d, v, rng):
    n = n_of(d + 0.2)
    t = np.arange(n) / SR
    vib = 0.3 * np.clip((t - 0.2) / 0.3, 0, 1) * np.sin(2 * np.pi * 5.5 * t)
    x = signal.sawtooth(phase_of(f * 2 ** (vib / 12), n)) + 0.5 * np.sin(phase_of(f * 2 ** (vib / 12), n))
    x = soft_clip(x, 4.0)
    x = lowpass(highpass(x, 200), 3800, 2)
    return x * adsr(d, 0.008, 0.3, 0.85, 0.1, total=n)



# ====================================================================== more drums (v, rng) -> mono


def d_kick_big(v, rng):
    x = thump(170, 45, 0.5, 0.2)
    x[: n_of(0.004)] += highpass(noise(0.004, rng), 2000) * 0.5
    return soft_clip(x * 1.3, 1.5) * v


def d_snare_rock(v, rng):
    t = time(0.45)
    tone = np.sin(2 * np.pi * 185 * t) * np.exp(-t / 0.06) + 0.5 * np.sin(2 * np.pi * 330 * t) * np.exp(-t / 0.04)
    rattle = bandpass(noise(0.45, rng), 1500, 10000) * np.exp(-t / 0.16)
    return (tone * 0.7 + rattle) * v


def d_brush(v, rng):
    """Soft, dusty snare for lo-fi."""
    t = time(0.3)
    x = bandpass(noise(0.3, rng), 500, 3500) * np.exp(-t / 0.09) * np.clip(t / 0.008, 0, 1)
    x += np.sin(2 * np.pi * 200 * t) * np.exp(-t / 0.04) * 0.3
    return x * v


def d_crash(v, rng):
    t = time(2.5)
    x = highpass(noise(2.5, rng), 4500) * np.exp(-t / 0.8)
    x += modes(2.5, [3170, 4410, 5630, 6980], [0.9, 0.7, 0.6, 0.5], [0.2, 0.15, 0.12, 0.1], rng, 0.02)
    return x * v


def d_tom(v, rng, pitch=120):
    x = thump(pitch * 1.5, pitch, 0.5, 0.18) + bandpass(noise(0.5, rng), 200, 2000) * env_exp(0.5, 0.05) * 0.3
    return x * v


def d_openhat(v, rng):
    return d_hat(v, rng, open_=True)


KIT = {  # step letter -> (drum, gain, pan, reverb send)
    "k": (d_kick, 0.8, 0.0, 0.02),
    "K": (d_kick_big, 0.9, 0.0, 0.03),
    "s": (d_snare, 0.45, 0.05, 0.2),
    "S": (d_snare_rock, 0.55, 0.05, 0.35),
    "b": (d_brush, 0.4, 0.05, 0.2),
    "h": (d_hat, 0.28, 0.35, 0.05),
    "o": (d_openhat, 0.22, 0.35, 0.1),
    "z": (d_shaker, 0.25, 0.4, 0.1),
    "r": (d_rim, 0.35, -0.1, 0.15),
    "t": (d_tamb, 0.3, 0.45, 0.2),
    "c": (d_clap, 0.5, 0.1, 0.45),
    "C": (d_crash, 0.35, -0.3, 0.2),
}


def drums(s, bar, lines, swing=0.0, vel=1.0):
    """lines: {"k": "x...x...", ...} 16 steps per bar (x = accent, o = soft, . = rest).
    swing delays every second 16th by that fraction of a 16th."""
    rng = s.rng
    for letter, pattern in lines.items():
        drum, gain, p, verb = KIT[letter]
        steps = len(pattern)
        for i, ch in enumerate(pattern):
            if ch == ".":
                continue
            beat = bar * 4 + i * 4 / steps
            if swing and steps == 16 and i % 2 == 1:
                beat += swing * 0.25
            v = (1.0 if ch == "x" else 0.55) * humanize(rng, 0.1) * vel
            s.hit(drum, beat, v, gain, p, verb)


def play_mel(s, inst, notes, bar, vel=0.8, gain=0.4, pan_pos=0.0, verb=0.3, bus="main", staccato=1.0):
    for beat, length, m in notes:
        s.note(inst, m, bar * 4 + beat, length * staccato, vel * humanize(s.rng, 0.06), gain, pan_pos, verb, bus)


def strum(s, inst, notes, beat, length, vel=0.7, gain=0.3, up=False, spread=0.012, verb=0.25, pan_pos=0.0):
    order = notes[::-1] if up else notes
    for k, m in enumerate(order):
        s.note(inst, m, beat + k * spread / s.beat, length, vel * (0.8 if up else 1.0) * humanize(s.rng, 0.1), gain,
               pan_pos + (k - len(notes) / 2) * 0.08, verb)


def riser(s, bar, bars, gain=0.25):
    """White-noise sweep up over `bars` bars (dance-music build-up)."""
    d = bars * 4 * s.beat
    t = time(d)
    x = noise(d, s.rng)
    x = sweep_filter(x, 400 * (20 ** (t / d)), "bandpass", 0.8)
    x *= (t / d) ** 2
    s.add_audio(np.stack([x, np.roll(x, 300)], axis=1), bar * 4, gain, 0.3)


# ====================================================================== BACKYARD: chill


@song
def MusicBackyard1(rng):
    """Lazy Afternoon - plucked guitar arpeggios, e-piano melody, shaker (C major, 88 bpm)."""
    s = Song(88, 32, rng)
    A = bars_of("C6 Am7 Dm7 G7")  # C6, not Cmaj7: the melody sits on C, right next to a maj7's B
    B = bars_of("Fmaj7 Em7 Am7 D7")
    B2 = bars_of("Fmaj7 Em7 Dm7 G7")
    form = [("intro", A), ("a1", A), ("a2", A), ("b1", B), ("b2", B2), ("a1x", A), ("a2", A), ("outro", bars_of("Fmaj7 G7 Cmaj7 Cmaj7"))]
    a1 = mel("E5:1.5 D5:.5 C5:1 G4 | A4:1.5 C5:.5 E5:2 | F5:1.5 E5:.5 D5:1 A4 | B4:1 D5 G5:2")
    a2 = mel("E5:1.5 D5:.5 C5:1 G4 | A4:1.5 C5:.5 E5:1 G5 | F5:1.5 A5:.5 G5:1 F5 | D5:1 B4 G4:2")
    b1 = mel("A4:1 C5 E5 A5 | G5:1.5 E5:.5 B4:2 | C5:1 E5 A5 G5 | F#5:2 D5:2")
    b2 = mel("A4:1 C5 E5 G5 | G5:1.5 E5:.5 B4:2 | A4:1 F5 E5 D5 | D5:1 B4 G4:2")
    melodies = {"a1": a1, "a2": a2, "b1": b1, "b2": b2, "a1x": a1}
    arp = [0, 2, 1, 3, 2, 1, 3, 2]
    bar = 0
    for name, chords in form:
        for i, c in enumerate(chords):
            notes, root, ivs = chord(c, 64)
            last = name == "outro" and i >= 2
            if last and i == 3:
                strum(s, i_pluck, notes + [notes[0] + 12], bar * 4, 6, 0.7, 0.5, spread=0.05)
                s.note(i_bass, root, bar * 4, 4, 0.8, 0.8, 0, 0.05)
                bar += 1
                continue
            for k, idx in enumerate(arp):
                s.note(i_pluck, notes[idx % len(notes)], bar * 4 + k * 0.5, 1.2, humanize(rng) * (0.85 if k % 2 else 1), 0.5, 0.35 * (1 if k % 2 else -1), 0.3)
            s.note(i_bass, root, bar * 4, 1.5, 0.8, 0.8, 0, 0.05)
            s.note(i_bass, root, bar * 4 + 2, 0.5, 0.6, 0.8, 0, 0.05)
            s.note(i_bass, root + 7, bar * 4 + 2.5, 1.4, 0.7, 0.8, 0, 0.05)
            if name != "intro" or i >= 2:
                drums(s, bar, {"z": "o.x.o.x.o.x.o.x.", "r": "....x.......x...", "k": "x.........o....."}, vel=0.9)
            bar += 1
        if name in melodies:
            start = bar - 4
            play_mel(s, i_epiano, melodies[name], start, 0.8, 0.5, 0.1, 0.45)
            if name == "a1x":
                play_mel(s, i_glock, [(b, l, m + 12) for b, l, m in a1], start, 0.7, 0.22, -0.2, 0.5)
    return s.render_track(1.8, 5000)


@song
def MusicBackyard2(rng):
    """Lemonade Stand - lo-fi: swung dusty beat, Rhodes jazz chords, soft flute (F major, 78 bpm)."""
    s = Song(78, 28, rng)
    A = bars_of("Gm9 C9 Fmaj7 Dm9")
    B = bars_of("Bbmaj7 Am7 Gm7 C9")
    form = [("intro", A), ("a1", A), ("a2", A), ("b", B), ("a1g", A), ("b", B), ("outro", bars_of("Gm9 C9 Fmaj7 Fmaj7"))]
    mels = {
        "a1": mel("r:1 D5:.5 F5 A5:1 G5 | E5:1.5 C5:.5 r:1 Bb4:.5 C5 | A4:2 C5:1 F5 | E5:1.5 D5:.5 r:2"),
        "a2": mel("r:1 D5:.5 F5 A5:1 C6 | Bb5:1.5 G5:.5 E5:1 C5 | F5:2 E5:1 C5 | D5:3 r:1"),
        "b": mel("F5:1.5 D5:.5 A4:2 | E5:1.5 C5:.5 G4:2 | D5:1 F5 Bb5 A5 | G5:2 E5:2"),
    }
    mels["a1g"] = mels["a1"]
    swing = 0.55
    bar = 0
    for name, chords in form:
        for i, c in enumerate(chords):
            notes, root, ivs = chord(c, 62)
            end = name == "outro" and i == 3
            # Rhodes: lazy strum on 1, a soft push on the "and" of 2
            strum(s, i_epiano, notes, bar * 4, 4 if end else 1.8, 0.6, 0.28, spread=0.02, verb=0.35)
            if not end:
                strum(s, i_epiano, notes, bar * 4 + 2.5 + swing * 0.125, 1.3, 0.45, 0.22, spread=0.015, verb=0.35)
                s.note(i_bass, root, bar * 4, 1.4, 0.75, 0.85, 0, 0.03)
                s.note(i_bass, root + (7 if i % 2 else 12), bar * 4 + 2.5 + swing * 0.125, 1.2, 0.6, 0.85, 0, 0.03)
            else:
                s.note(i_bass, root, bar * 4, 4, 0.75, 0.85, 0, 0.03)
            drums_on = not (name == "intro" and i < 2) and not (name == "outro" and i >= 2)
            if drums_on:
                drums(s, bar, {"k": "x......o..x.....", "b": "....x.......x..o", "h": "o.o.o.o.o.o.o.oo"}, swing=swing, vel=0.9)
            bar += 1
        if name in mels:
            start = bar - 4
            play_mel(s, i_flute, mels[name], start, 0.7, 0.32, 0.15, 0.45)
            if name == "a1g":
                play_mel(s, i_glock, [(b, l, m + 12) for b, l, m in mels["a1"]], start, 0.5, 0.14, -0.25, 0.5)
    out = s.render_track(1.6, 4500)
    # warm, a little dusty: roll off the top end like an old tape
    for ch in range(2):
        out[:, ch] = lowpass(out[:, ch], 6500, 2)
    return out


@song
def MusicBackyard3(rng):
    """Hammock Swing - ukulele strums, marimba, a whistled tune (G major, 100 bpm)."""
    s = Song(100, 36, rng)
    A = bars_of("G D Em C")
    B = bars_of("C G Am D")
    form = [("intro", A), ("a", A), ("a_hi", A), ("b1", B), ("b2", B), ("aw", A), ("break", A), ("b1", B), ("outro", bars_of("C D G G"))]
    a = mel("B4:.5 D5 G5:1 F#5:.5 E5 D5:1 | A4:.5 D5 F#5:1 E5:.5 D5 A4:1 | G4:.5 B4 E5:1 D5:.5 B4 G4:1 | E4:.5 G4 C5:1 B4:.5 A4 G4:1")
    b1 = mel("E5:2 G5:1 E5 | D5:3 B4:1 | C5:2 E5:1 A5 | F#5:3 r:1")
    b2 = mel("E5:2 G5:1 C6 | B5:2 G5:1 D5 | C5:1 E5 A5 G5 | F#5:2 A5:1 F#5")
    strum_pattern = [(0, False), (1, False), (1.5, True), (2.5, True), (3, False), (3.5, True)]
    bar = 0
    for name, chords in form:
        for i, c in enumerate(chords):
            notes, root, ivs = chord(c, 66)
            uke = [notes[0], notes[1], notes[2], notes[0] + 12] if len(notes) >= 3 else notes
            end = name == "outro" and i == 3
            if end:
                strum(s, i_uke, uke, bar * 4, 4, 0.8, 0.35, spread=0.04)
                s.note(i_marimba, root + 24, bar * 4, 2, 0.7, 0.4, 0.1, 0.4)
                s.note(i_bass, root, bar * 4, 3, 0.7, 0.75, 0, 0.03)
                bar += 1
                continue
            for beat, up in strum_pattern:
                strum(s, i_uke, uke, bar * 4 + beat, 0.45, 0.75 if not up else 0.6, 0.3, up=up, spread=0.01, pan_pos=-0.15)
            if name != "intro":
                s.note(i_bass, root, bar * 4, 1.5, 0.7, 0.75, 0, 0.03)
                s.note(i_bass, root + 7, bar * 4 + 2, 1.5, 0.6, 0.75, 0, 0.03)
                drums(s, bar, {"z": "x.o.x.o.x.o.x.o.", "k": "x.......x.......", "r": "........" + ("....x..." if name != "break" else "........")}, vel=0.85)
            bar += 1
        start = bar - 4
        if name in ("a", "a_hi", "aw"):
            play_mel(s, i_marimba, [(b, l, m + (12 if name == "a_hi" else 0)) for b, l, m in a], start, 0.8, 0.5, 0.15, 0.35)
        if name == "aw":
            play_mel(s, i_whistle, a, start, 0.6, 0.18, -0.1, 0.4)
        if name == "b1":
            play_mel(s, i_whistle, b1, start, 0.7, 0.28, -0.05, 0.4)
        if name == "b2":
            play_mel(s, i_whistle, b2, start, 0.7, 0.28, -0.05, 0.4)
            play_mel(s, i_marimba, b2, start, 0.6, 0.25, 0.3, 0.35)
    return s.render_track(1.4, 6000)


# ====================================================================== SANDLOT: playful


@song
def MusicSandlot1(rng):
    """Sandlot Heroes - chiptune-flavoured lead, bouncing bass, off-beat stabs (G major, 124 bpm)."""
    s = Song(124, 44, rng)
    A = bars_of("G D Em C")
    B1 = bars_of("C D Bm Em")
    B2 = bars_of("C D G D")
    form = [("intro", A), ("p1", A), ("p2", A), ("b1", B1), ("b2", B2), ("break", A), ("p1g", A), ("p2", A), ("b1g", B1), ("b2g", B2),
            ("outro", bars_of("G D C G"))]
    mels = {
        "p1": mel("B4:.5 D5 G5:1 F#5:.5 E5 D5:1 | A4:.5 D5 F#5:1 E5 D5 | B4:.5 E5 G5:1 F#5:.5 G5 B5:1 | A5:1.5 G5:.5 E5:1 D5"),
        "p2": mel("B4:.5 D5 G5:1 F#5:.5 E5 D5:1 | A4:.5 D5 F#5:1 E5 D5 | B4:.5 E5 G5 B5 A5:1 G5 | E5:1 G5 G5:2"),
        "b1": mel("E5:1 G5 C6:1.5 B5:.5 | A5:1 F#5 D5:2 | D5:1 F#5 B5:1.5 A5:.5 | G5:1 E5 B4:2"),
        "b2": mel("E5:1 G5 C6:1.5 B5:.5 | A5:1 B5 C6:2 | B5:3 A5:1 | A5:2 F#5:1 D5"),
    }
    bar = 0
    for name, chords in form:
        for i, c in enumerate(chords):
            notes, root, ivs = chord(c, 60)
            end = name == "outro" and i == 3
            if end:
                for m in notes:
                    s.note(i_chip_chord, m, bar * 4, 2, 0.8, 0.2, 0, 0.3)
                s.note(i_square, notes[-1] + 12, bar * 4, 2, 0.85, 0.3, 0.05, 0.3)
                s.note(i_bass, root, bar * 4, 2, 0.9, 0.7, 0, 0.03)
                drums(s, bar, {"k": "x...............", "C": "x..............."})
                bar += 1
                continue
            for k in range(8):
                s.note(i_bass, root + (12 if k % 2 else 0), bar * 4 + k * 0.5, 0.45, 0.75 if k % 2 else 0.9, 0.7, 0, 0.03)
            if name != "break":
                for off in (0.5, 1.5, 2.5, 3.5):
                    for j, m in enumerate(notes):
                        s.note(i_chip_chord, m, bar * 4 + off, 0.3, 0.8, 0.16, -0.3 + 0.3 * j, 0.2)
            lines = {"k": "x.......x.....o." if bar % 2 else "x.......x.......", "h": "x.o.x.o.x.o.x.o" + ("o" if bar % 2 else ".")}
            if name != "break":
                lines["s"] = "....x.......x..."
            if name == "intro" and i < 2:
                lines = {"h": "x.o.x.o.x.o.x.o."}
            if i == 0 and name in ("p1", "b1", "p1g"):
                lines["C"] = "x..............."
            drums(s, bar, lines)
            if name == "break":  # glockenspiel arpeggio over the breakdown
                for k in range(8):
                    s.note(i_glock, notes[k % len(notes)] + 24, bar * 4 + k * 0.5, 0.5, 0.6, 0.18, -0.3, 0.4)
            bar += 1
        start = bar - 4
        key = name.rstrip("g") if name.endswith("g") else name
        if key in mels:
            play_mel(s, i_square, mels[key], start, 0.85, 0.32, 0.05, 0.25)
            if name.endswith("g"):
                play_mel(s, i_glock, [(b, l, m + 12) for b, l, m in mels[key]], start, 0.6, 0.13, -0.3, 0.4)
    return s.render_track(1.2, 7000)


@song
def MusicSandlot2(rng):
    """Bike Ride - bright indie/surf: jangly guitar, whistled lead, driving drums (D major, 136 bpm)."""
    s = Song(136, 48, rng)
    A = bars_of("D A Bm G")
    B = bars_of("G A F#m Bm")
    C = bars_of("Em G A A")
    form = [("intro", A), ("a", A), ("a", A), ("b", B), ("c", C), ("ag", A), ("ag", A), ("break", A), ("b", B), ("c", C), ("a", A),
            ("outro", bars_of("D A G D"))]
    mels = {
        "a": mel("F#5:1 A5 F#5:.5 E5 D5:1 | E5:1 C#5 A4:2 | B4:1 D5 F#5:.5 E5 D5:1 | B4:1 D5:.5 E5 D5:2"),
        "b": mel("D5:1.5 B4:.5 G4:2 | E5:1.5 C#5:.5 A4:2 | F#5:1 E5 C#5 A4 | B4:3 r:1"),
        "c": mel("G5:1 F#5 E5 B4 | D5:1 E5 G5:2 | A5:1.5 G5:.5 E5:1 C#5 | E5:4"),
    }
    bar = 0
    for name, chords in form:
        for i, c in enumerate(chords):
            notes, root, ivs = chord(c, 64)
            end = name == "outro" and i == 3
            if end:
                strum(s, i_jangle, notes + [notes[0] + 12], bar * 4, 4, 0.8, 0.3, spread=0.03)
                s.note(i_bass, root, bar * 4, 3, 0.9, 0.8, 0, 0.03)
                drums(s, bar, {"K": "x...............", "C": "x..............."})
                bar += 1
                continue
            # guitar: off-beat upstrokes with a downstroke on 1
            strum(s, i_jangle, notes, bar * 4, 0.45, 0.8, 0.22, spread=0.008, pan_pos=-0.3)
            for off in (0.5, 1.5, 2.5, 3.5):
                strum(s, i_jangle, notes, bar * 4 + off, 0.35, 0.65, 0.2, up=True, spread=0.006, pan_pos=0.3)
            if name != "intro" or i >= 2:
                for k in range(8):
                    s.note(i_bass, root + (7 if k in (3, 7) else 0), bar * 4 + k * 0.5, 0.4, 0.8, 0.7, 0, 0.03)
            if name == "break":
                lines = {"h": "x.x.x.x.x.x.x.x."}
            else:
                lines = {"K": "x.....x.x.......", "S": "....x.......x...", "h": "x.x.x.x.x.x.x.xo"}
                if i == 0 and name in ("a", "b", "ag"):
                    lines["C"] = "x..............."
                if name == "c" and i == 3:
                    lines["S"] = "....x...x.x.xxxx"
            if name == "intro" and i < 2:
                lines = {"h": "x.x.x.x.x.x.x.x."}
            drums(s, bar, lines)
            bar += 1
        start = bar - 4
        key = "a" if name == "ag" else name
        if key in mels:
            play_mel(s, i_whistle, mels[key], start, 0.8, 0.3, 0.05, 0.3)
            if name == "ag":
                play_mel(s, i_glock, [(b, l, m + 12) for b, l, m in mels["a"]], start, 0.6, 0.14, -0.3, 0.4)
    return s.render_track(1.1, 7000)


@song
def MusicSandlot3(rng):
    """Bubblegum Bounce - funky: clav chops, slap bass, brass stabs (A, 108 bpm)."""
    s = Song(108, 40, rng)
    A = bars_of("A7 A7 D7 D7")
    B = bars_of("F#m7 Bm7 E7 E7")
    form = [("intro", A), ("a", A), ("ab", A), ("b", B), ("a", A), ("break", A), ("b", B), ("ab", A), ("a", A), ("outro", bars_of("A7 A7 D7 A7"))]
    mels = {
        "a": mel("E5:.5 G5 A5:1 r:.5 G5 E5:1 | C#5:.5 E5 r:1 A4:2 | F#5:.5 A5 C6:1 r:.5 A5 F#5:1 | D5:.5 F#5 r:1 A5:2"),
        "b": mel("C#5:1 E5 A5:1.5 F#5:.5 | D5:1 F#5 B5:2 | G#5:1 B5 D6:1.5 B5:.5 | G#5:1 E5 B4:2"),
    }
    clav_rhythm = "x..x..x.x..x.x.."
    bass_riff = [(0, 0.4, 0), (0.75, 0.2, 0), (1.5, 0.3, 12), (2, 0.3, 10), (2.5, 0.4, 7), (3, 0.3, 0), (3.5, 0.3, 12)]
    bar = 0
    for name, chords in form:
        for i, c in enumerate(chords):
            notes, root, ivs = chord(c, 64)
            end = name == "outro" and i == 3
            if end:
                for m in notes:
                    s.note(i_brass, m, bar * 4, 1.5, 0.9, 0.18, 0, 0.3)
                s.note(i_slap, root, bar * 4, 1.5, 0.9, 0.7, 0, 0.03)
                drums(s, bar, {"k": "x...............", "C": "x..............."})
                bar += 1
                continue
            for beat, length, step in bass_riff:
                s.note(i_slap, root + step, bar * 4 + beat, length, 0.9 if step == 0 else 0.75, 0.65, 0, 0.03)
            if not (name == "intro" and i < 2) and name != "break":
                for k, ch in enumerate(clav_rhythm):
                    if ch == "x":
                        for m in notes[1:]:
                            s.note(i_clav, m, bar * 4 + k * 0.25, 0.18, 0.8, 0.12, 0.3, 0.1)
            lines = {"k": "x.....x...x.....", "s": "....x..o....x...", "h": "xoxoxoxoxoxoxoxo"}
            if i == 0 and name in ("a", "b"):
                lines["C"] = "x..............."
            drums(s, bar, lines, swing=0.2)
            if name in ("b", "ab") and i % 2 == 1:  # brass stabs answer the melody
                for off in (2.5, 3.5):
                    for m in notes[:3]:
                        s.note(i_brass, m + 12, bar * 4 + off, 0.3, 0.9, 0.12, -0.2, 0.25)
            bar += 1
        start = bar - 4
        key = "a" if name == "ab" else name
        if key in mels:
            play_mel(s, i_brass if key == "b" else i_square, mels[key], start, 0.85, 0.26 if key == "b" else 0.3, 0.05, 0.25, staccato=0.9)
            if name == "ab":
                play_mel(s, i_brass, [(b, l, m - 12) for b, l, m in mels["a"]], start, 0.8, 0.16, -0.15, 0.25, staccato=0.9)
    return s.render_track(1.0, 7000)


# ====================================================================== STADIUM: exciting


@song
def MusicStadium1(rng):
    """Seventh Inning - ballpark organ, walking bass, big claps (F major, 112 bpm)."""
    s = Song(112, 40, rng)
    S = bars_of("F Bb C7 F")
    S2 = bars_of("Dm Bb G7 C7")
    Cc = bars_of("Bb F C7 F")
    form = [("intro", S), ("s1", S), ("s2", S2), ("s1o", S), ("s2", S2), ("c1", Cc), ("c2", Cc), ("s1", S), ("s2", S2),
            ("outro", bars_of("Bb C7 F F"))]
    mels = {
        "s1": mel("C5:.5 F5 A5 C6 A5:1 F5 | D5:.5 F5 Bb5 D6 Bb5:1 F5 | E5:.5 G5 Bb5 C6 E6:1 C6 | F6:1 C6:.5 A5 F5:2"),
        "s2": mel("D5:1 F5 A5 D6 | Bb5:1 A5:.5 G5 F5:2 | B4:1 D5 F5 G5 | C6:.5 C6 C6 Bb5 G5:1 E5"),
        "c1": mel("D5:1 F5 Bb5:2 | A5:1 F5 C5:2 | E5:1 G5 C6:1.5 Bb5:.5 | A5:4"),
        "c2": mel("D5:1 F5 Bb5 D6 | C6:1 A5 F5:2 | G5:.5 A5 Bb5:1 C6 E5 | F5:4"),
    }
    walk = [0, 7, 12, 7]
    bar = 0
    for name, chords in form:
        for i, c in enumerate(chords):
            notes, root, ivs = chord(c, 62)
            end = name == "outro" and i == 3
            if end:
                for m in notes + [notes[0] + 12]:
                    s.note(i_organ, m, bar * 4, 3, 0.9, 0.14, 0, 0.4)
                s.note(i_bass, root, bar * 4, 3, 0.9, 0.75, 0, 0.03)
                drums(s, bar, {"k": "x...............", "C": "x..............."})
                bar += 1
                continue
            for k, step in enumerate(walk):
                s.note(i_bass, root + step, bar * 4 + k, 0.8, 0.85, 0.75, 0, 0.03)
            for off in (0.5, 1.5, 2.5, 3.5):
                for m in notes:
                    s.note(i_organ, m, bar * 4 + off, 0.35, 0.8, 0.1, -0.25, 0.3)
            lines = {"k": "x.......x.......", "c": "....x.......x...", "t": "o.x.o.x.o.x.o.x."}
            if name == "intro" and i < 2:
                lines = {"c": "....x.......x..."}
            if i == 0 and name in ("s1", "c1"):
                lines["C"] = "x..............."
            drums(s, bar, lines)
            bar += 1
        start = bar - 4
        key = "s1" if name == "s1o" else name
        if key in mels:
            play_mel(s, i_organ, mels[key], start, 0.9, 0.3, 0.1, 0.35, staccato=0.85)
            if name == "s1o" or key.startswith("c"):
                play_mel(s, i_organ, [(b, l, m - 12) for b, l, m in mels[key]], start, 0.9, 0.18, -0.1, 0.35, staccato=0.85)
    return s.render_track(2.4, 4500)


@song
def MusicStadium2(rng):
    """Big League - rock anthem: power chords, big drums, brass chorus (E minor / G, 144 bpm)."""
    s = Song(144, 52, rng)
    V = bars_of("E5 C5 G5 D5")
    CH1 = bars_of("C D G Em")
    CH2 = bars_of("C D Em D")
    form = [("intro", V), ("v", V), ("v", V), ("ch1", CH1), ("ch2", CH2), ("break", V), ("v2", V), ("v2", V), ("ch1", CH1), ("ch2", CH2),
            ("ch1b", CH1), ("ch2b", CH2), ("outro", bars_of("C D E5 E5"))]
    mels = {
        "v": mel("E5:1.5 G5:.5 B5:1 A5 | G5:1.5 E5:.5 C5:2 | D5:1 G5 B5 D6 | A5:1.5 F#5:.5 D5:2"),
        "ch1": mel("E5:1 G5 C6:2 | D6:1 A5 F#5:2 | B5:1 A5 G5 D5 | E5:4"),
        "ch2": mel("E5:1 G5 C6:2 | D6:1 A5 F#5:2 | G5:1 B5 E6:2 | D6:2 F#5:2"),
    }
    bar = 0
    for name, chords in form:
        for i, c in enumerate(chords):
            notes, root, ivs = chord(c, 60)
            pc = root + 12  # power chords played an octave above the bass
            end = name == "outro" and i == 3
            if end:
                s.note(i_power, pc, bar * 4, 4, 0.9, 0.3, 0, 0.2)
                s.note(i_bass, root, bar * 4, 4, 0.9, 0.8, 0, 0.03)
                drums(s, bar, {"K": "x...............", "C": "x..............."})
                bar += 1
                continue
            chorus = name.startswith("ch")
            if name == "intro":
                if i >= 2:
                    for k in range(8):
                        s.note(i_power_mute, pc, bar * 4 + k * 0.5, 0.4, 0.8, 0.3, -0.35, 0.1)
                toms = {0: None, 1: None, 2: {"K": "x.......x......."}, 3: {"K": "x.......x.......", "S": "........x.x.xxxx"}}[i]
                if toms:
                    drums(s, bar, toms)
                if i == 1:
                    for k, p in enumerate([220, 180, 150, 120]):
                        s.hit(d_tom, bar * 4 + k, 0.9, 0.5, -0.3 + 0.2 * k, 0.3, pitch=p)
                bar += 1
                continue
            if chorus:
                s.note(i_power, pc, bar * 4, 1.9, 0.9, 0.3, -0.35, 0.15)
                s.note(i_power, pc, bar * 4 + 2, 1.9, 0.9, 0.3, 0.35, 0.15)
                for m in notes:
                    s.note(i_strings, m + 12, bar * 4, 4, 0.7, 0.12, 0, 0.35)
            elif name != "break":
                for k in range(8):
                    s.note(i_power_mute, pc, bar * 4 + k * 0.5, 0.4, 0.8, 0.3, -0.35 if k % 2 else 0.35, 0.1)
            for k in range(8):
                s.note(i_bass, root, bar * 4 + k * 0.5, 0.45, 0.9, 0.75, 0, 0.03)
            if name == "break":
                lines = {"K": "x.......x.......", "c": "x...x...x...x..."}
            else:
                lines = {"K": "x.....x.x.......", "S": "....x.......x...", "h": "x.x.x.x.x.x.x.x."}
                if chorus:
                    lines["h"] = ""
                    lines["o"] = "x.x.x.x.x.x.x.x."
                if i == 0 and (chorus or name in ("v", "v2")):
                    lines["C"] = "x..............."
                if i == 3 and name in ("ch2", "ch2b", "v2"):
                    lines["S"] = "....x...x.xxxxxx"
            drums(s, bar, {k: v for k, v in lines.items() if v})
            bar += 1
        start = bar - 4
        key = {"v2": "v", "ch1b": "ch1", "ch2b": "ch2"}.get(name, name)
        if key in mels:
            if key == "v":
                play_mel(s, i_lead_guitar, mels[key], start, 0.85, 0.22, 0.1, 0.3)
            else:
                play_mel(s, i_brass, mels[key], start, 0.95, 0.3, 0.05, 0.35)
                play_mel(s, i_lead_guitar, [(b, l, m - 12) for b, l, m in mels[key]], start, 0.8, 0.12, -0.1, 0.3)
            if name.endswith("b"):
                play_mel(s, i_glock, [(b, l, m + 12) for b, l, m in mels[key]], start, 0.7, 0.14, -0.3, 0.4)
    return s.render_track(1.6, 6000)


@song
def MusicStadium3(rng):
    """Stadium Lights - electronic: four-on-the-floor, pumping synth chords, arps, build-ups and drops
    (A minor, 128 bpm)."""
    s = Song(128, 48, rng)
    P = bars_of("Am F C G")
    lead = mel("A5:.75 A5 C6:.5 E6:1 D6:.5 C6 | C6:.75 C6 A5:.5 F5:1 A5 | G5:.75 G5 C6:.5 E6:1 G6 | D6:1.5 B5:.5 G5:2")
    lead2 = mel("E6:.75 E6 D6:.5 C6:1 A5 | C6:.75 C6 A5:.5 F5:1 C6 | E6:.75 E6 G6:.5 E6:1 C6 | D6:1.5 B5:.5 G5:2")
    sections = [("intro", 8), ("build", 4), ("drop", 8), ("break", 8), ("build", 4), ("drop", 8), ("outro", 8)]
    bar = 0
    for name, count in sections:
        if name == "build":
            riser(s, bar, count, 0.22)
        for j in range(count):
            c = P[j % 4]
            notes, root, ivs = chord(c, 64)
            last = name == "outro" and j == count - 1
            if last:
                for m in notes:
                    s.note(i_supersaw, m, bar * 4, 4, 0.8, 0.35, 0, 0.5)
                s.note(i_bass, root, bar * 4, 2, 0.9, 0.8, 0, 0.03)
                drums(s, bar, {"K": "x...............", "C": "x..............."})
                bar += 1
                continue
            # 16th-note pluck arpeggio over two octaves
            arp = notes + [n + 12 for n in notes]
            if name != "build" or j < 2:
                for k in range(16):
                    s.note(i_synth_pluck, arp[(k * 2 + (k // 4)) % len(arp)] + 12, bar * 4 + k * 0.25, 0.25,
                           0.8 if k % 4 == 0 else 0.6, 0.16, 0.4 if k % 2 else -0.4, 0.35)
            if name in ("drop", "break", "outro") or (name == "intro" and j >= 4):
                for m in notes:
                    s.note(i_supersaw, m, bar * 4, 4, 0.8, 0.3 if name == "drop" else 0.2, 0, 0.3, bus="pump")
            four = name in ("drop",) or (name == "intro" and j >= 2) or (name == "outro" and j < count - 2)
            if four:
                for b in range(4):
                    s.duck_on(bar * 4 + b)
                lines = {"K": "x...x...x...x...", "o": "..x...x...x...x."}
                if name == "drop":
                    lines["c"] = "....x.......x..."
                    lines["h"] = "xxxxxxxxxxxxxxxx"
                    for k in range(4):  # off-beat bass
                        s.note(i_bass, root, bar * 4 + k + 0.5, 0.45, 0.95, 0.9, 0, 0.02)
                if j % 8 == 0 and name == "drop":
                    lines["C"] = "x..............."
                drums(s, bar, lines)
            if name == "build":  # snare roll speeding up
                steps = [4, 8, 16, 16][j]
                for k in range(steps):
                    s.hit(d_snare, bar * 4 + k * 4 / steps, 0.4 + 0.6 * (j * steps + k) / (4 * 16), 0.45, 0.05, 0.3)
            bar += 1
            if name == "drop" and j % 4 == 3:
                play_mel(s, i_supersaw, lead if (j // 4) % 2 == 0 else lead2, bar - 4, 0.9, 0.55, 0.0, 0.35)
            if name == "break" and j % 4 == 3:
                play_mel(s, i_synth_pluck, lead, bar - 4, 0.8, 0.4, 0.1, 0.5)
    return s.render_track(1.6, 7000)



# ====================================================================== BEACH: sunny, tropical


def i_steelpan(f, d, v, rng):
    """Steel drum: a bright 'ping' with near-harmonic partials (fundamental, octave, twelfth) and a
    slight shimmer, ringing out."""
    dec = 0.9 * (440 / f) ** 0.3
    x = modes(dec * 3 + 0.1, [f, f * 2.0, f * 3.01, f * 4.03], [dec, dec * 0.55, dec * 0.3, dec * 0.12], [1, 0.55, 0.28, 0.1], rng, 0.002)
    t = np.arange(len(x)) / SR
    x *= 1 + 0.06 * np.sin(2 * np.pi * 5.5 * t)  # shimmer
    x[: n_of(0.006)] += bandpass(noise(0.006, rng), 2000, 6000) * 0.3 * v
    return lowpass(x, 7000) * 0.8


def tremolo(s, inst, notes, bar, vel=0.8, gain=0.4, pan_pos=0.0, verb=0.5, step=0.25):
    """Surf-guitar tremolo picking: every note re-picked every `step` beats."""
    for beat, length, m in notes:
        k = 0.0
        while k < length - 1e-6:
            s.note(inst, m, bar * 4 + beat + k, step * 1.3, vel * humanize(s.rng, 0.12) * (1.0 if k == 0 else 0.8), gain, pan_pos, verb)
            k += step


@song
def MusicBeach1(rng):
    """Island Breeze - steel pan melody over a relaxed reggae one-drop, ukulele skank (D major, 96 bpm)."""
    s = Song(96, 32, rng)
    A = bars_of("D A Bm G")
    B = bars_of("Em A D Bm")
    B2 = bars_of("G A D D")
    form = [("intro", A), ("a1", A), ("a2", A), ("b1", B), ("b2", B2), ("a1m", A), ("a2", A), ("outro", bars_of("G A D D"))]
    mels = {
        "a1": mel("F#5:1 A5:.5 F#5:.5 E5:1 D5 | E5:1.5 C#5:.5 A4:2 | B4:1 D5:.5 F#5:.5 E5:1 D5 | B4:1.5 A4:.5 G4:1 B4"),
        "a2": mel("F#5:1 A5:.5 B5:.5 A5:1 F#5 | E5:1.5 G5:.5 E5:1 C#5 | D5:1 F#5:.5 B5:.5 A5:1 F#5 | G5:1.5 F#5:.5 E5:1 D5"),
        "b1": mel("G5:1.5 E5:.5 B4:2 | A4:1 C#5 E5 A5 | F#5:1.5 E5:.5 D5:2 | D5:1 F#5 B5:2"),
        "b2": mel("B5:1.5 A5:.5 G5:1 D5 | C#5:1 E5 A5 G5 | F#5:3 E5:1 | D5:4"),
    }
    mels["a1m"] = mels["a1"]
    bar = 0
    for name, chords in form:
        for i, c in enumerate(chords):
            notes, root, ivs = chord(c, 66)
            end = name == "outro" and i >= 2
            if end:
                if i == 2:
                    strum(s, i_uke, notes + [notes[0] + 12], bar * 4, 7, 0.8, 0.35, spread=0.05)
                    s.note(i_bass, root, bar * 4, 6, 0.8, 0.85, 0, 0.03)
                    s.note(i_steelpan, notes[0] + 12, bar * 4, 4, 0.7, 0.35, 0.15, 0.45)
                bar += 1
                continue
            # the skank: short chords on the offbeats
            for beat in (0.5, 1.5, 2.5, 3.5):
                strum(s, i_uke, notes, bar * 4 + beat, 0.3, 0.6, 0.22, up=True, spread=0.008, pan_pos=-0.2)
            # bass: root, a walk up to the fifth
            s.note(i_bass, root, bar * 4, 1.4, 0.85, 0.9, 0, 0.03)
            s.note(i_bass, root + 7, bar * 4 + 1.5, 0.5, 0.6, 0.9, 0, 0.03)
            s.note(i_bass, root + 12, bar * 4 + 2, 0.9, 0.7, 0.9, 0, 0.03)
            s.note(i_bass, root + 7, bar * 4 + 3, 0.9, 0.65, 0.9, 0, 0.03)
            if name != "intro" or i >= 2:
                drums(s, bar, {"k": "........x.......", "r": "........x.......", "h": "x.o.x.o.x.o.x.o.", "z": "..o...o...o...o."}, swing=0.3, vel=0.9)
            bar += 1
        if name in mels:
            start = bar - 4
            play_mel(s, i_steelpan, mels[name], start, 0.85, 0.5, 0.15, 0.4)
            if name == "a1m":
                play_mel(s, i_marimba, [(b, l, m - 12) for b, l, m in mels["a1"]], start, 0.6, 0.3, -0.3, 0.35)
        if name == "intro":
            play_mel(s, i_steelpan, mel("r:8 A5:.5 F#5 D5:1 r:2 | r:2 A5:.5 B5 A5:1"), bar - 4, 0.6, 0.35, 0.2, 0.5)
    return s.render_track(1.6, 6000)


@song
def MusicBeach2(rng):
    """Surf Rider - tremolo-picked surf guitar drenched in spring reverb, driving drums (E minor, 140 bpm)."""
    s = Song(140, 40, rng)
    A = bars_of("Em Em C B7")
    B = bars_of("Am Am Em Em")
    C = bars_of("C D Em Em")
    form = [("intro", A), ("v1", A), ("v2", A), ("b", B), ("c", C), ("break", A), ("v1", A), ("v2", A), ("b", B), ("outro", bars_of("Em C B7 Em"))]
    mels = {
        "v1": mel("E5:1 G5 B5:2 | A5:1 G5 F#5 E5 | G5:2 E5:1 C5 | D#5:2 B4:2"),
        "v2": mel("E5:1 G5 B5:1.5 A5:.5 | G5:1 F#5 E5 D5 | E5:2 G5:1 C6 | B5:4"),
        "b": mel("A5:2 C6:1 B5 | A5:1 G5 E5 C5 | B4:2 E5:1 G5 | B5:4"),
        "c": mel("C5:1 E5 G5 C6 | D6:1 A5 F#5 D5 | E5:2 B5:2 | E5:4"),
    }
    bar = 0
    for name, chords in form:
        for i, c in enumerate(chords):
            notes, root, ivs = chord(c, 60)
            end = name == "outro" and i == 3
            if end:
                strum(s, i_jangle, notes + [notes[0] + 12], bar * 4, 6, 0.9, 0.4, spread=0.03, verb=0.6)
                s.note(i_bass, root, bar * 4, 4, 0.9, 0.9, 0, 0.03)
                s.hit(d_crash, bar * 4, 0.9, 0.4, -0.3, 0.3)
                s.hit(d_kick_big, bar * 4, 0.9, 0.9)
                bar += 1
                continue
            # rhythm guitar: chord stabs on 1 and the "and" of 2, answered on 4
            strum(s, i_jangle, notes, bar * 4, 0.8, 0.7, 0.2, spread=0.012, verb=0.45, pan_pos=-0.35)
            strum(s, i_jangle, notes, bar * 4 + 1.5, 0.5, 0.55, 0.16, up=True, spread=0.01, verb=0.45, pan_pos=-0.35)
            strum(s, i_jangle, notes, bar * 4 + 3, 0.6, 0.6, 0.18, spread=0.012, verb=0.45, pan_pos=-0.35)
            # driving bass eighths
            for k in range(8):
                m = root + (12 if k in (3, 7) else 7 if k == 5 else 0)
                s.note(i_bass, m, bar * 4 + k * 0.5, 0.45, 0.75 if k % 2 else 0.9, 0.85, 0, 0.02)
            if name == "intro" and i < 2:
                pass
            elif name == "break":
                drums(s, bar, {"t": "x.x.x.x.x.x.x.x.", "K": "x.......x......."}, vel=0.9)
                if i == 3:
                    for k, p in enumerate((180, 150, 120, 100)):
                        s.hit(d_tom, bar * 4 + 2 + k * 0.5, 0.9, 0.45, -0.2 + k * 0.15, 0.25, pitch=p)
            else:
                drums(s, bar, {"K": "x.x...x.x.x...x.", "S": "....x.......x...", "h": "x.x.x.x.x.x.x.x."}, vel=0.95)
                if i == 3:
                    for k, p in enumerate((200, 170, 140, 110)):
                        s.hit(d_tom, bar * 4 + 3 + k * 0.25, 0.85, 0.4, -0.3 + k * 0.2, 0.25, pitch=p)
            if i == 0 and name in ("v1", "b", "c"):
                s.hit(d_crash, bar * 4, 0.8, 0.3, -0.3, 0.3)
            bar += 1
        if name in mels:
            tremolo(s, i_jangle, mels[name], bar - 4, 0.85, 0.42, 0.25, 0.7)
        if name == "break":
            play_mel(s, i_organ, mel("B4:4 | B4:4 | C5:4 | D#5:4"), bar - 4, 0.6, 0.16, 0.2, 0.4)
    return s.render_track(2.2, 6500)


@song
def MusicBeach3(rng):
    """Sunset Tiki - tropical house: steel pan hook, offbeat marimba, ukulele, pumping pads, four on the
    floor (F major, 108 bpm)."""
    s = Song(108, 40, rng)
    A = bars_of("Dm Bb F C")
    form = [("intro", False), ("build", False), ("drop1", True), ("drop2", True), ("break1", False), ("break2", False),
            ("build", False), ("drop1", True), ("drop2", True), ("outro", False)]
    hooks = {
        "drop1": mel("A5:1.5 F5:.5 D5:1 F5 | D5:1.5 F5:.5 Bb5:1 A5 | A5:1.5 G5:.5 F5:1 C5 | E5:1 G5 E5 C5"),
        "drop2": mel("D6:1.5 C6:.5 A5:1 F5 | F5:1.5 D5:.5 Bb4:1 D5 | C5:1 F5 A5 C6 | C6:2 Bb5:1 G5"),
    }
    bar = 0
    for name, full in form:
        for i, c in enumerate(A):
            notes, root, ivs = chord(c, 64)
            if name == "outro" and i == 3:
                strum(s, i_uke, chord("F", 66)[0] + [65 + 12], bar * 4, 6, 0.8, 0.35, spread=0.05)
                s.note(i_steelpan, 77, bar * 4, 4, 0.7, 0.35, 0.1, 0.5)
                s.note(i_bass, 41, bar * 4, 4, 0.8, 0.8, 0, 0.03)
                bar += 1
                continue
            # pumping pad on every section but the intro's first half
            if not (name == "intro" and i < 2):
                for k in range(4):
                    s.duck_on(bar * 4 + k)
                for m in notes:
                    s.note(i_strings, m, bar * 4, 4, 0.6, 0.2, 0, 0.3, bus="pump")
            # offbeat marimba
            for k in range(4):
                s.note(i_marimba, notes[(k + i) % len(notes)] + 12, bar * 4 + k + 0.5, 0.4, 0.7, 0.3, 0.3, 0.3)
            if name.startswith("break"):
                strum(s, i_uke, notes, bar * 4, 1.5, 0.7, 0.3, spread=0.03, pan_pos=-0.2)
                strum(s, i_uke, notes, bar * 4 + 2, 1.5, 0.6, 0.26, up=True, spread=0.03, pan_pos=-0.2)
            if full or name in ("build", "outro"):
                s.note(i_bass, root, bar * 4, 0.45, 0.85, 0.85, 0, 0.02)
                for k in (0.5, 1.5, 2.5, 3.5):
                    s.note(i_bass, root + (12 if k == 2.5 else 0), bar * 4 + k, 0.4, 0.75, 0.85, 0, 0.02)
            if full:
                drums(s, bar, {"k": "x...x...x...x...", "c": "....x.......x...", "z": "xoxoxoxoxoxoxoxo", "o": "..x...x...x...x."}, vel=0.9)
                strum(s, i_uke, notes, bar * 4 + 1.5, 0.3, 0.55, 0.18, up=True, spread=0.008, pan_pos=-0.3)
                strum(s, i_uke, notes, bar * 4 + 3.5, 0.3, 0.55, 0.18, up=True, spread=0.008, pan_pos=-0.3)
            elif name == "build":
                drums(s, bar, {"k": "x...x...x...x...", "z": "x.x.x.x.x.x.x.x."}, vel=0.8)
                if i == 3:
                    drums(s, bar, {"c": "x.x.x.x.xxxxxxxx"}, vel=0.7)
            elif name == "outro":
                drums(s, bar, {"z": "x.x.x.x.x.x.x.x."}, vel=0.6)
            bar += 1
        start = bar - 4
        if name in hooks:
            play_mel(s, i_steelpan, hooks[name], start, 0.9, 0.5, 0.1, 0.4)
            play_mel(s, i_glock, [(b, l, m + 12) for b, l, m in hooks[name]], start, 0.5, 0.1, -0.25, 0.5)
        if name == "build":
            riser(s, start + 2, 2, 0.2)
        if name == "break1":
            play_mel(s, i_whistle, hooks["drop1"], start, 0.6, 0.22, -0.1, 0.45)
        if name == "break2":
            play_mel(s, i_flute, hooks["drop2"], start, 0.6, 0.28, 0.1, 0.45)
        if name == "intro":
            play_mel(s, i_steelpan, mel("r:8 | A5:1 F5 D5:2 | C5:1 E5 G5:2"), start, 0.6, 0.3, 0.15, 0.5)
    return s.render_track(1.6, 6000)
