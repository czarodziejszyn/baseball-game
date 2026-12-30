"""Small DSP toolkit for synthesizing the game's sounds (numpy + scipy only)."""

import os
import subprocess
import tempfile

import numpy as np
from scipy import signal
from scipy.io import wavfile

SR = 44100


def n_of(seconds: float) -> int:
    return int(round(seconds * SR))


def time(seconds: float) -> np.ndarray:
    return np.arange(n_of(seconds)) / SR


def rng_for(name: str) -> np.random.Generator:
    """Deterministic random generator per sound, so every run gives the same files."""
    seed = sum((i + 1) * ord(c) for i, c in enumerate(name))
    return np.random.default_rng(seed)


# ---------------------------------------------------------------- sources


def noise(seconds: float, rng: np.random.Generator) -> np.ndarray:
    return rng.uniform(-1, 1, n_of(seconds))


def phase_of(freq, n: int) -> np.ndarray:
    f = np.broadcast_to(np.asarray(freq, dtype=float), (n,))
    return 2 * np.pi * np.cumsum(f) / SR


def sine(freq, seconds: float, phase0: float = 0.0) -> np.ndarray:
    n = n_of(seconds)
    return np.sin(phase_of(freq, n) + phase0)


def additive(freq: float, seconds: float, partials, vibrato=(0.0, 0.0)) -> np.ndarray:
    """Band-limited tone from (ratio, amplitude) partials. vibrato = (rate Hz, depth semitones)."""
    n = n_of(seconds)
    t = np.arange(n) / SR
    f = freq * 2 ** (vibrato[1] * np.sin(2 * np.pi * vibrato[0] * t) / 12) if vibrato[1] else freq
    base = phase_of(f, n)
    out = np.zeros(n)
    for ratio, amp in partials:
        if freq * ratio < SR / 2 - 500:
            out += amp * np.sin(base * ratio)
    return out


def saw_bl(freq: float, seconds: float, vibrato=(0.0, 0.0), brightness: float = 1.0) -> np.ndarray:
    top = max(1, int((SR / 2 - 500) / freq))
    partials = [(k, (1 / k) * brightness ** (k - 1)) for k in range(1, min(top, 60) + 1)]
    return additive(freq, seconds, partials, vibrato)


def square_bl(freq: float, seconds: float, vibrato=(0.0, 0.0), brightness: float = 1.0) -> np.ndarray:
    top = max(1, int((SR / 2 - 500) / freq))
    partials = [(k, (1 / k) * brightness ** (k - 1)) for k in range(1, min(top, 60) + 1, 2)]
    return additive(freq, seconds, partials, vibrato)


def triangle_bl(freq: float, seconds: float) -> np.ndarray:
    top = max(1, int((SR / 2 - 500) / freq))
    partials = [(k, ((-1) ** ((k - 1) // 2)) / (k * k)) for k in range(1, min(top, 40) + 1, 2)]
    return additive(freq, seconds, partials)


def karplus(freq: float, seconds: float, rng, decay: float = 0.996, bright: float = 0.5) -> np.ndarray:
    """Plucked string (Karplus-Strong), vectorised per period."""
    n = n_of(seconds)
    period = max(2, int(round(SR / freq - 0.5)))
    burst = rng.uniform(-1, 1, period)
    burst = lowpass(burst, 800 + 9000 * bright)
    y = np.zeros(n + period + 1)
    y[1 : period + 1] = burst
    k = period + 1
    while k < len(y):
        end = min(k + period, len(y))
        m = end - k
        y[k:end] = decay * 0.5 * (y[k - period : k - period + m] + y[k - period - 1 : k - period - 1 + m])
        k = end
    return y[period + 1 : period + 1 + n]


def fm_bell(freq: float, seconds: float, ratio: float = 3.5, index: float = 3.0, decay: float = 1.5) -> np.ndarray:
    t = time(seconds)
    idx = index * np.exp(-t * 3 / max(decay, 0.05))
    mod = np.sin(2 * np.pi * freq * ratio * t) * idx
    return np.sin(2 * np.pi * freq * t + mod) * np.exp(-t / decay)


def modes(seconds: float, freqs, decays, amps, rng=None, jitter: float = 0.0) -> np.ndarray:
    """Sum of exponentially decaying sines (modal synthesis: wood, metal, glass)."""
    t = time(seconds)
    out = np.zeros_like(t)
    for f, d, a in zip(freqs, decays, amps):
        if rng is not None and jitter:
            f *= 1 + rng.uniform(-jitter, jitter)
        if f < SR / 2 - 200:
            ph = rng.uniform(0, 2 * np.pi) if rng is not None else 0.0
            out += a * np.sin(2 * np.pi * f * t + ph) * np.exp(-t / d)
    return out


# ---------------------------------------------------------------- envelopes


def env_exp(seconds: float, decay: float, attack: float = 0.002) -> np.ndarray:
    t = time(seconds)
    e = np.exp(-t / decay)
    if attack > 0:
        e *= np.clip(t / attack, 0, 1)
    return e


def adsr(seconds: float, a: float, d: float, s: float, r: float, total: int | None = None) -> np.ndarray:
    """ADSR where `seconds` is the held length; the release is added after it.
    `total` pads (with silence) or cuts the envelope to exactly that many samples."""
    n = n_of(seconds + r)
    t = np.arange(n) / SR
    e = np.where(t < a, t / max(a, 1e-6), s + (1 - s) * np.exp(-(t - a) / max(d, 1e-6)))
    rel = t > seconds
    level_at_release = e[min(n_of(seconds), n - 1)]
    e[rel] = level_at_release * np.exp(-(t[rel] - seconds) / max(r / 4, 1e-6))
    if total is not None:
        e = np.concatenate([e, np.zeros(max(0, total - n))])[:total]
    return e


def ramp(seconds: float, points) -> np.ndarray:
    """Piecewise-linear curve through (time, value) points."""
    t = time(seconds)
    xs, ys = zip(*points)
    return np.interp(t, xs, ys)


def fade(x: np.ndarray, fin: float = 0.0, fout: float = 0.0) -> np.ndarray:
    x = x.copy()
    a, b = n_of(fin), n_of(fout)
    if a:
        x[:a] *= np.linspace(0, 1, a)
    if b:
        x[-b:] *= np.linspace(1, 0, b) ** 2
    return x


# ---------------------------------------------------------------- filters


def _sos(kind: str, freq, order: int = 2):
    return signal.butter(order, freq, kind, fs=SR, output="sos")


def lowpass(x, f, order: int = 2):
    return signal.sosfilt(_sos("lowpass", min(f, SR / 2 - 100), order), x)


def highpass(x, f, order: int = 2):
    return signal.sosfilt(_sos("highpass", f, order), x)


def bandpass(x, lo, hi, order: int = 2):
    return signal.sosfilt(_sos("bandpass", [lo, min(hi, SR / 2 - 100)], order), x)


def peak(x, f, q: float = 4.0, gain_db: float = 6.0):
    b, a = signal.iirpeak(f, q, fs=SR)
    return x + (10 ** (gain_db / 20) - 1) * signal.lfilter(b, a, x)


def sweep_filter(x: np.ndarray, freqs: np.ndarray, kind: str = "bandpass", width: float = 0.5, block: int = 256):
    """Time-varying filter: coefficients updated every `block` samples, state carried over.
    For bandpass, `width` is the bandwidth as a fraction of the centre frequency."""
    out = np.zeros_like(x)
    zi = None
    for start in range(0, len(x), block):
        fc = float(np.clip(freqs[min(start, len(freqs) - 1)], 30, SR / 2 - 2000))
        if kind == "bandpass":
            lo, hi = fc * (1 - width / 2), fc * (1 + width / 2)
            sos = _sos("bandpass", [max(lo, 20), min(hi, SR / 2 - 500)], 1)
        else:
            sos = _sos(kind, fc, 2)
        if zi is None or zi.shape[0] != sos.shape[0]:
            zi = np.zeros((sos.shape[0], 2))
        out[start : start + block], zi = signal.sosfilt(sos, x[start : start + block], zi=zi)
    return out


# ---------------------------------------------------------------- space


def reverb_ir(seconds: float, rng, bright: float = 6000.0, predelay: float = 0.01) -> np.ndarray:
    t = time(seconds)
    ir = rng.standard_normal(len(t)) * np.exp(-t * 6.9 / seconds)
    ir = lowpass(ir, bright)
    ir = np.concatenate([np.zeros(n_of(predelay)), ir])
    return ir / np.sqrt(np.sum(ir**2))


def reverb(x: np.ndarray, seconds: float, mix: float, rng, bright: float = 6000.0) -> np.ndarray:
    """Mono reverb; output is longer than the input by the tail."""
    wet = signal.fftconvolve(x, reverb_ir(seconds, rng, bright))
    dry = np.concatenate([x, np.zeros(len(wet) - len(x))])
    return dry * (1 - mix * 0.5) + wet * mix


def reverb_stereo(x: np.ndarray, seconds: float, mix: float, rng, bright: float = 6000.0) -> np.ndarray:
    """x: (n, 2) stereo. Independent tails per side for width. Output is longer by the tail."""
    outs = []
    for ch in range(2):
        wet = signal.fftconvolve(x[:, ch], reverb_ir(seconds, rng, bright))
        dry = np.concatenate([x[:, ch], np.zeros(len(wet) - len(x))])
        outs.append(dry * (1 - mix * 0.5) + wet * mix)
    return np.stack(outs, axis=1)


def pan(x: np.ndarray, position: float) -> np.ndarray:
    """Mono -> stereo, position -1 (left) .. 1 (right), equal power."""
    angle = (position + 1) * np.pi / 4
    return np.stack([x * np.cos(angle), x * np.sin(angle)], axis=1)


# ---------------------------------------------------------------- assembly


def mix_into(buf: np.ndarray, x: np.ndarray, at_seconds: float, gain: float = 1.0, wrap: bool = False):
    """Adds x into buf at a time. wrap=True folds anything past the end back to the start (loops).
    The end of x always gets a short fade, so a layer that is cut off while still ringing never clicks."""
    start = n_of(at_seconds)
    tail = min(n_of(0.03), len(x) // 4)
    if tail > 1:
        x = x.copy()
        curve = 0.5 + 0.5 * np.cos(np.linspace(0, np.pi, tail))
        x[-tail:] = (x[-tail:].T * curve).T
    if wrap:
        idx = (start + np.arange(len(x))) % len(buf)
        np.add.at(buf, idx, x * gain)
        return
    if start >= len(buf):
        return
    end = min(len(buf), start + len(x))
    buf[start:end] += x[: end - start] * gain


def concat(*parts) -> np.ndarray:
    return np.concatenate(parts)


def pad_to(x: np.ndarray, seconds: float) -> np.ndarray:
    n = n_of(seconds)
    if len(x) >= n:
        return x[:n]
    shape = (n - len(x),) + x.shape[1:]
    return np.concatenate([x, np.zeros(shape)])


def fold_tail(x: np.ndarray, loop_seconds: float) -> np.ndarray:
    """Makes a seamless loop: everything after loop_seconds (reverb tails...) is added onto the start."""
    n = n_of(loop_seconds)
    out = x[:n].copy()
    tail = x[n:]
    while len(tail):
        m = min(n, len(tail))
        out[:m] += tail[:m]
        tail = tail[m:]
    return out


def soft_clip(x: np.ndarray, drive: float = 1.0) -> np.ndarray:
    return np.tanh(x * drive) / np.tanh(drive)


def normalize(x: np.ndarray, peak_db: float = -1.0) -> np.ndarray:
    p = np.max(np.abs(x))
    if p == 0:
        return x
    return x * (10 ** (peak_db / 20) / p)


def trim_silence(x: np.ndarray, threshold_db: float = -60.0, keep: float = 0.02) -> np.ndarray:
    """Cuts the silent end of a one-shot (with a short fade)."""
    level = np.abs(x) if x.ndim == 1 else np.max(np.abs(x), axis=1)
    above = np.nonzero(level > np.max(level) * 10 ** (threshold_db / 20))[0]
    if len(above) == 0:
        return x
    end = min(len(x), above[-1] + n_of(keep))
    out = x[:end].copy()
    f = min(n_of(0.02), len(out))
    out[-f:] = (out[-f:].T * np.linspace(1, 0, f)).T
    return out


def write_ogg(path: str, x: np.ndarray, quality: int = 6):
    """Writes a mono or stereo float array as .ogg (Vorbis) via ffmpeg."""
    x = np.clip(x, -1, 1)
    pcm = (x * 32767).astype(np.int16)
    with tempfile.TemporaryDirectory() as tmp:
        wav = os.path.join(tmp, "x.wav")
        wavfile.write(wav, SR, pcm)
        subprocess.run(
            # bitexact: fixed stream serial + no encoder tag, so the same audio always gives the same
            # bytes (a file only shows up as changed in git when its sound really changed)
            ["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", str(quality),
             "-fflags", "+bitexact", "-flags:a", "+bitexact", path],
            check=True,
        )


def write_wav(path: str, x: np.ndarray):
    wavfile.write(path, SR, (np.clip(x, -1, 1) * 32767).astype(np.int16))


# ---------------------------------------------------------------- music helpers

NOTE_INDEX = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def midi(name: str) -> int:
    """'C4' -> 60, 'F#5' -> 78, 'Bb3' -> 58."""
    letter = name[0]
    rest = name[1:]
    acc = 0
    while rest and rest[0] in "#b":
        acc += 1 if rest[0] == "#" else -1
        rest = rest[1:]
    return 12 * (int(rest) + 1) + NOTE_INDEX[letter] + acc


def hz(note) -> float:
    m = midi(note) if isinstance(note, str) else note
    return 440.0 * 2 ** ((m - 69) / 12)
