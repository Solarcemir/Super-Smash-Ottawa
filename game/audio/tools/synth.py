"""Small DSP toolkit used by gen_sfx.py and gen_music.py (numpy + scipy only).

Everything works on float64 mono numpy arrays at SR = 44100 Hz. Written for the
Super Smash Ottawa jam (procedural audio, no samples).
"""
from __future__ import annotations

import numpy as np
from scipy import signal

SR = 44100
RNG = np.random.default_rng(1225)


def seed(n: int) -> None:
    global RNG
    RNG = np.random.default_rng(n)


def t_axis(dur: float) -> np.ndarray:
    return np.arange(int(dur * SR)) / SR


def n_samples(dur: float) -> int:
    return int(dur * SR)


# ---------------------------------------------------------------- envelopes
def env_exp(dur: float, decay: float, attack: float = 0.001) -> np.ndarray:
    """Fast attack, exponential decay (decay = time constant in seconds)."""
    t = t_axis(dur)
    a = np.clip(t / max(attack, 1e-5), 0.0, 1.0)
    e = a * np.exp(-t / max(decay, 1e-5))
    # always reach exactly zero at the end (no click when a layer stops)
    nf = min(len(e), max(1, int(min(0.02, dur * 0.25) * SR)))
    e[-nf:] *= np.linspace(1.0, 0.0, nf) ** 2
    return e


def env_adsr(dur: float, a: float, d: float, s: float, r: float) -> np.ndarray:
    n = n_samples(dur)
    t = np.arange(n) / SR
    e = np.empty(n)
    rel_start = max(dur - r, a + d)
    e = np.where(t < a, t / max(a, 1e-5),
                 np.where(t < a + d, 1.0 - (1.0 - s) * (t - a) / max(d, 1e-5), s))
    rel = np.clip((t - rel_start) / max(r, 1e-5), 0.0, 1.0)
    return e * (1.0 - rel) ** 2


def fade(x: np.ndarray, fin: float = 0.002, fout: float = 0.01) -> np.ndarray:
    x = x.copy()
    ni = min(len(x), max(1, int(fin * SR)))
    no = min(len(x), max(1, int(fout * SR)))
    x[:ni] *= np.linspace(0, 1, ni)
    x[-no:] *= np.linspace(1, 0, no) ** 2
    return x


def line(dur: float, a: float, b: float) -> np.ndarray:
    return np.linspace(a, b, n_samples(dur))


def expline(dur: float, a: float, b: float) -> np.ndarray:
    return a * (b / a) ** np.linspace(0, 1, n_samples(dur))


# ---------------------------------------------------------------- oscillators
def phase_of(freq) -> np.ndarray:
    """freq: array (per-sample Hz) -> phase in cycles."""
    return np.cumsum(np.asarray(freq, dtype=np.float64)) / SR


def sine(freq, dur: float | None = None, phase0: float = 0.0) -> np.ndarray:
    if np.isscalar(freq):
        freq = np.full(n_samples(dur), float(freq))
    return np.sin(2 * np.pi * (phase_of(freq) + phase0))


def saw_bl(freq, dur: float | None = None, max_h: int = 60) -> np.ndarray:
    """Band-limited sawtooth by additive synthesis (freq scalar or array)."""
    if np.isscalar(freq):
        freq = np.full(n_samples(dur), float(freq))
    freq = np.asarray(freq, dtype=np.float64)
    ph = 2 * np.pi * phase_of(freq)
    out = np.zeros_like(ph)
    fmax = float(np.max(freq))
    nh = int(min(max_h, max(1, 18000 // max(fmax, 1.0))))
    for k in range(1, nh + 1):
        # fade harmonics that cross 18 kHz when freq is swept
        g = np.clip((19000 - k * freq) / 2000.0, 0.0, 1.0)
        out += g * np.sin(k * ph) / k
    return out * (2 / np.pi)


def square_bl(freq, dur: float | None = None, max_h: int = 40, width_harm: int = 2) -> np.ndarray:
    if np.isscalar(freq):
        freq = np.full(n_samples(dur), float(freq))
    freq = np.asarray(freq, dtype=np.float64)
    ph = 2 * np.pi * phase_of(freq)
    out = np.zeros_like(ph)
    nh = int(min(max_h, max(1, 18000 // max(float(np.max(freq)), 1.0))))
    for k in range(1, nh + 1, 2):
        g = np.clip((19000 - k * freq) / 2000.0, 0.0, 1.0)
        out += g * np.sin(k * ph) / k
    return out * (4 / np.pi)


def tri(freq, dur: float | None = None) -> np.ndarray:
    if np.isscalar(freq):
        freq = np.full(n_samples(dur), float(freq))
    ph = phase_of(freq) % 1.0
    return 4 * np.abs(ph - 0.5) - 1


def fm(carrier, ratio: float, index, dur: float | None = None) -> np.ndarray:
    """2-op FM. index may be an array (envelope)."""
    if np.isscalar(carrier):
        carrier = np.full(n_samples(dur), float(carrier))
    carrier = np.asarray(carrier, dtype=np.float64)
    mod = np.sin(2 * np.pi * phase_of(carrier * ratio))
    return np.sin(2 * np.pi * phase_of(carrier) + np.asarray(index) * mod)


def noise(dur: float) -> np.ndarray:
    return RNG.uniform(-1, 1, n_samples(dur))


def pink(dur: float) -> np.ndarray:
    n = n_samples(dur)
    w = RNG.standard_normal(n)
    # Paul Kellet's economy filter
    b = [0.049922035, -0.095993537, 0.050612699, -0.004408786]
    a = [1, -2.494956002, 2.017265875, -0.522189400]
    p = signal.lfilter(b, a, w)
    return p / (np.max(np.abs(p)) + 1e-9)


def brown(dur: float) -> np.ndarray:
    w = RNG.standard_normal(n_samples(dur))
    b = signal.lfilter([1.0], [1.0, -0.995], w)
    b = hp(b, 20)
    return b / (np.max(np.abs(b)) + 1e-9)


# ---------------------------------------------------------------- filters
def _sos(kind: str, f, order: int = 2):
    nyq = SR / 2
    if isinstance(f, (list, tuple)):
        wn = [min(max(x / nyq, 1e-4), 0.999) for x in f]
    else:
        wn = min(max(f / nyq, 1e-4), 0.999)
    return signal.butter(order, wn, btype=kind, output="sos")


def lp(x, f, order: int = 2):
    return signal.sosfilt(_sos("lowpass", f, order), x)


def hp(x, f, order: int = 2):
    return signal.sosfilt(_sos("highpass", f, order), x)


def bp(x, lo, hi, order: int = 2):
    return signal.sosfilt(_sos("bandpass", [lo, hi], order), x)


def peak_eq(x, f0: float, gain_db: float, q: float = 1.0):
    a = 10 ** (gain_db / 40)
    w0 = 2 * np.pi * f0 / SR
    alpha = np.sin(w0) / (2 * q)
    b = [1 + alpha * a, -2 * np.cos(w0), 1 - alpha * a]
    aa = [1 + alpha / a, -2 * np.cos(w0), 1 - alpha / a]
    return signal.lfilter(b, aa, x)


def resonator(x, f0: float, q: float):
    """Narrow 2-pole resonant bandpass (modal body)."""
    w0 = 2 * np.pi * f0 / SR
    alpha = np.sin(w0) / (2 * q)
    b = [alpha, 0, -alpha]
    a = [1 + alpha, -2 * np.cos(w0), 1 - alpha]
    return signal.lfilter(b, a, x)


def sweep_filter(x, f_curve, kind: str = "lowpass", block: int = 128, order: int = 2, q_bw: float = 0.6):
    """Time-varying Butterworth filter, coefficient update every `block` samples.

    kind 'bandpass' uses [f*(1-q_bw/2), f*(1+q_bw/2)]."""
    f_curve = np.asarray(f_curve, dtype=np.float64)
    if f_curve.ndim == 0:
        f_curve = np.full(len(x), float(f_curve))
    out = np.zeros_like(x)
    zi = None
    for s in range(0, len(x), block):
        f = float(f_curve[min(s, len(f_curve) - 1)])
        if kind == "bandpass":
            sos = _sos("bandpass", [f * (1 - q_bw / 2), f * (1 + q_bw / 2)], order)
        else:
            sos = _sos(kind, f, order)
        if zi is None:
            zi = np.zeros((sos.shape[0], 2))
        out[s:s + block], zi = signal.sosfilt(sos, x[s:s + block], zi=zi)
    return out


# ---------------------------------------------------------------- effects
def reverb(x, wet: float = 0.25, room: float = 0.8, damp: float = 0.4, tail: float = 1.0, predelay: float = 0.01, spread: int = 0,
           wet_only: bool = False):
    """Freeverb-ish: 8 parallel damped combs + 4 series allpasses. Adds `tail` seconds."""
    x = np.concatenate([np.zeros(int(predelay * SR)), x, np.zeros(int(tail * SR))])
    combs = [1557, 1617, 1491, 1422, 1277, 1356, 1188, 1116]
    fb = 0.7 + 0.28 * room
    acc = np.zeros_like(x)
    for d in combs:
        d += spread
        # damped feedback comb: y[n] = x[n] + fb * lp(y[n-d])  (approx: lowpass the input)
        a = np.zeros(d + 1)
        a[0] = 1.0
        a[d] = -fb
        y = signal.lfilter([1.0], a, x)
        acc += y
    acc = lp(acc, 9000 * (1 - damp) + 1500)
    for d in (556, 441, 341, 225):
        d += spread // 2
        g = 0.5
        b = np.zeros(d + 1)
        a = np.zeros(d + 1)
        b[0], b[d] = -g, 1.0
        a[0], a[d] = 1.0, -g
        acc = signal.lfilter(b, a, acc)
    acc /= len(combs) * 3.0
    if wet_only:
        return acc * 4.0
    dry = x
    return dry * (1 - wet * 0.5) + acc * wet * 4.0


def delay(x, time: float, fb: float = 0.35, wet: float = 0.3, n: int = 4):
    d = int(time * SR)
    out = np.concatenate([x, np.zeros(d * n)])
    tap = np.concatenate([x, np.zeros(d * n)])
    g = wet
    for i in range(1, n + 1):
        out[d * i:] += tap[:len(out) - d * i] * g
        g *= fb
    return out


def softclip(x, drive: float = 1.0):
    return np.tanh(x * drive) / np.tanh(drive)


def bitcrush(x, bits: int = 8):
    q = 2 ** (bits - 1)
    return np.round(x * q) / q


def mix(*parts, offsets=None) -> np.ndarray:
    """Sum arrays of different lengths; offsets in seconds."""
    offsets = offsets or [0.0] * len(parts)
    n = max(int(o * SR) + len(p) for p, o in zip(parts, offsets))
    out = np.zeros(n)
    for p, o in zip(parts, offsets):
        s = int(o * SR)
        out[s:s + len(p)] += p
    return out


def pad_to(x, n: int) -> np.ndarray:
    if len(x) >= n:
        return x[:n]
    return np.concatenate([x, np.zeros(n - len(x))])


def trim_tail(x, thresh_db: float = -60.0, min_len: float = 0.05) -> np.ndarray:
    """Cut the silent end (relative to peak), then a short fade."""
    pk = np.max(np.abs(x)) + 1e-12
    th = pk * 10 ** (thresh_db / 20)
    idx = np.nonzero(np.abs(x) > th)[0]
    end = int(idx[-1]) + 1 if len(idx) else len(x)
    end = max(end, int(min_len * SR))
    y = x[:end]
    return fade(y, 0.0005, min(0.03, end / SR / 4))


def normalize(x, peak_db: float = -1.0) -> np.ndarray:
    x = x - np.mean(x)
    pk = np.max(np.abs(x)) + 1e-12
    return x * (10 ** (peak_db / 20) / pk)


def midi_hz(m: float) -> float:
    return 440.0 * 2 ** ((m - 69) / 12)
