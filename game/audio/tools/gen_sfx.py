"""Procedural SFX generator for Super Smash Ottawa.

Usage (from repo root):  python3 game/audio/tools/gen_sfx.py [--only id1,id2]
Writes game/audio/sfx/<id>.wav (44.1 kHz, mono, 16-bit, peak-normalized).
Deterministic: every sound seeds its own RNG from its id.
"""
from __future__ import annotations

import argparse
import sys
import zlib
from pathlib import Path

import numpy as np
import soundfile as sf

sys.path.insert(0, str(Path(__file__).resolve().parent))
from synth import (SR, bp, brown, env_adsr, env_exp, expline, fade, fm, hp, line, lp, mix,  # noqa: E402
                   midi_hz, noise, normalize, pad_to, peak_eq, pink, resonator, reverb, saw_bl, seed,
                   sine, softclip, square_bl, sweep_filter, t_axis, tri, trim_tail, delay)
import synth  # noqa: E402

OUT = Path(__file__).resolve().parents[1] / "sfx"
SOUNDS: dict[str, callable] = {}
# Peak level per sound (dBFS). UI quieter than impacts; loops quieter.
LEVEL: dict[str, float] = {}
LOOPS: set[str] = set()


def sound(name: str, level: float = -1.0, loop: bool = False):
    def deco(fn):
        SOUNDS[name] = fn
        LEVEL[name] = level
        if loop:
            LOOPS.add(name)
        return fn
    return deco


# ======================================================================= building blocks
def click(dur=0.004, f=4000.0):
    return hp(noise(dur), f) * env_exp(dur, dur / 3, 0.0001)


def thump(f0=120.0, f1=45.0, dur=0.35, decay=0.12, drive=1.5):
    """Pitch-swept sine body (kick-like)."""
    f = expline(dur, f0, f1)
    x = sine(f) * env_exp(dur, decay, 0.0008)
    return softclip(x, drive)


def noise_burst(dur, lo, hi, decay, attack=0.0005):
    return bp(noise(dur), lo, hi) * env_exp(dur, decay, attack)


def bell(freq, dur=1.2, decay=0.5, bright=1.0):
    """Inharmonic FM bell / glockenspiel."""
    n = env_exp(dur, decay, 0.0008)
    idx = 3.0 * bright * env_exp(dur, decay * 0.4)
    x = fm(freq, 3.5, idx, dur) * n
    x += 0.35 * sine(freq * 2.0, dur) * env_exp(dur, decay * 0.5)
    x += 0.2 * sine(freq * 5.4, dur) * env_exp(dur, decay * 0.15)
    return x


def jingle(dur=0.25, base=None):
    """One shake of a small sleigh-bell cluster: many tiny detuned metallic partials."""
    out = np.zeros(synth.n_samples(dur))
    for _ in range(9):
        f = (base or 1.0) * synth.RNG.uniform(3800, 7600)
        st = synth.RNG.uniform(0, 0.03)
        d = synth.RNG.uniform(0.05, 0.16)
        part = (sine(f, dur) + 0.6 * sine(f * 1.47, dur) + 0.4 * sine(f * 2.09, dur)) * env_exp(dur, d, 0.0005)
        out += pad_to(np.concatenate([np.zeros(int(st * SR)), part]), len(out)) / 9
    out += 0.4 * hp(noise(dur), 6000) * env_exp(dur, 0.03)
    return out


def whoosh_core(dur, f_from, f_to, peak_at=0.5, width=0.7, amount=1.0):
    t = t_axis(dur)
    e = np.exp(-((t / dur - peak_at) ** 2) / (2 * (0.18 * width) ** 2))
    fc = expline(dur, f_from, f_to)
    x = sweep_filter(pink(dur) * 0.7 + noise(dur) * 0.3, fc, "bandpass", q_bw=0.9)
    return x * e * amount


def chord_hz(root_midi, intervals):
    return [midi_hz(root_midi + i) for i in intervals]


def crackle(dur, density=400.0, decay=0.003, lo=1500, hi=9000):
    """Random clicks (ice, fire, electricity)."""
    n = synth.n_samples(dur)
    x = np.zeros(n)
    count = int(dur * density)
    pos = synth.RNG.integers(0, n, count)
    amp = synth.RNG.uniform(0.2, 1.0, count)
    x[pos] = amp * synth.RNG.choice([-1, 1], count)
    k = env_exp(decay * 6, decay)
    x = np.convolve(x, k * noise(decay * 6))[:n]
    nf = int(n * 0.3)
    x[n - nf:] *= np.linspace(1.0, 0.0, nf) ** 2  # fade out, never stop abruptly
    return bp(x, lo, hi)


# ======================================================================= UI
@sound("ui_move", -9)
def ui_move():
    d = 0.07
    x = sine(expline(d, 1900, 2300)) * env_exp(d, 0.018, 0.001)
    x += 0.3 * sine(4600, d) * env_exp(d, 0.008)
    return x


@sound("ui_select", -6)
def ui_select():
    d = 0.35
    a = bell(midi_hz(84), d, 0.12, 0.6)
    b = bell(midi_hz(91), d, 0.16, 0.6)
    x = mix(a, b * 0.9, offsets=[0, 0.055])
    return reverb(x, 0.18, 0.5, tail=0.3)


@sound("ui_back", -7)
def ui_back():
    d = 0.18
    x = tri(expline(d, 900, 420)) * env_exp(d, 0.06, 0.002)
    x = lp(x, 3000)
    return reverb(x, 0.12, 0.4, tail=0.2)


@sound("ui_error", -8)
def ui_error():
    d = 0.22
    x = square_bl(170, d, 12) * env_adsr(d, 0.003, 0.05, 0.6, 0.05)
    x += 0.6 * square_bl(178, d, 12) * env_adsr(d, 0.003, 0.05, 0.6, 0.05)
    return lp(x, 2200)


@sound("ui_ready", -4)
def ui_ready():
    """Lock-in: punchy thud + rising bright triad + jingle."""
    notes = [72, 76, 79, 84]
    parts, offs = [], []
    for i, m in enumerate(notes):
        parts.append(bell(midi_hz(m), 0.8, 0.25, 0.9) * (0.7 + 0.1 * i))
        offs.append(i * 0.045)
    parts.append(thump(160, 60, 0.25, 0.07) * 0.8)
    offs.append(0)
    parts.append(jingle(0.4) * 0.5)
    offs.append(0.12)
    return reverb(mix(*parts, offsets=offs), 0.22, 0.6, tail=0.5)


@sound("ui_countdown", -5)
def ui_countdown():
    d = 0.3
    f = midi_hz(76)
    x = (sine(f, d) + 0.3 * sine(2 * f, d) + 0.12 * sine(3 * f, d)) * env_adsr(d, 0.002, 0.04, 0.5, 0.15)
    return reverb(x, 0.15, 0.5, tail=0.3)


@sound("ui_countdown_go", -2)
def ui_countdown_go():
    d = 0.8
    f = midi_hz(88)
    x = (sine(f, d) + 0.4 * sine(2 * f, d) + 0.2 * sine(3 * f, d)) * env_adsr(d, 0.002, 0.08, 0.6, 0.5)
    x = mix(x, bell(midi_hz(100), 1.0, 0.35) * 0.4, jingle(0.5) * 0.4)
    return reverb(x, 0.25, 0.7, tail=0.6)


@sound("ui_match_start", -1)
def ui_match_start():
    """Air-horn / stadium horn: stacked detuned saws with a brass filter swell."""
    d = 1.4
    t = t_axis(d)
    vib = 1 + 0.004 * np.sin(2 * np.pi * 5.5 * t)
    bend = expline(d, 0.94, 1.0) ** (1 - np.exp(-t * 18))  # quick scoop up into pitch
    x = np.zeros(len(t))
    for m in (55, 62, 67, 71):
        for det in (-0.12, 0.0, 0.11):
            x += saw_bl(midi_hz(m + det) * vib * bend, max_h=40)
    env = env_adsr(d, 0.03, 0.1, 0.85, 0.35)
    fc = 600 + 3500 * env
    x = sweep_filter(x * env, fc, "lowpass")
    x = softclip(x / 6, 2.5)
    x = peak_eq(x, 1200, 4, 0.8)
    x = mix(x, thump(110, 45, 0.5, 0.15) * 0.6)
    return reverb(x, 0.3, 0.8, tail=0.9)


# ======================================================================= hits
def punch(weight: float):
    """weight 0..1: light jab -> heavy smash."""
    d = 0.25 + 0.5 * weight
    body = thump(140 - 50 * weight, 50 - 15 * weight, d, 0.04 + 0.12 * weight, 1.5 + 2 * weight)
    snap = noise_burst(0.06, 1500, 9000, 0.008 + 0.006 * weight) * (1.2 - 0.3 * weight)
    smack = noise_burst(0.2, 300, 3000, 0.02 + 0.04 * weight) * (0.6 + 0.4 * weight)
    crunch = lp(crackle(0.15 + 0.2 * weight, 300, 0.002, 800, 5000), 6000) * (0.6 * weight)
    x = mix(body * (0.9 + 0.4 * weight), snap, smack, crunch)
    x = softclip(x, 1.5 + weight * 2)
    if weight > 0.6:
        x = reverb(x, 0.18, 0.6, tail=0.5)
    return x


@sound("hit_light", -2)
def hit_light():
    return punch(0.1)


@sound("hit_medium", -1)
def hit_medium():
    return punch(0.5)


@sound("hit_heavy", -0.5)
def hit_heavy():
    return punch(1.0)


@sound("block", -3)
def block():
    d = 0.3
    x = mix(bell(midi_hz(74), d, 0.07, 0.4) * 0.6, noise_burst(0.08, 2000, 8000, 0.01), thump(220, 120, 0.12, 0.03))
    return x


@sound("whoosh", -4)
def whoosh():
    return whoosh_core(0.32, 700, 2600, 0.45, 0.8)


@sound("swing_heavy", -3)
def swing_heavy():
    x = whoosh_core(0.5, 250, 1400, 0.5, 1.1)
    x += 0.5 * lp(brown(0.5), 400) * np.exp(-((t_axis(0.5) - 0.25) ** 2) / 0.01)
    return x


@sound("dash", -3)
def dash():
    d = 0.4
    x = whoosh_core(d, 3500, 600, 0.3, 0.6)
    x += 0.3 * sine(expline(d, 900, 300)) * env_exp(d, 0.08)
    x = mix(click(0.006, 3000) * 0.6, x)
    return x


@sound("jump", -6)
def jump():
    d = 0.22
    x = whoosh_core(d, 500, 2200, 0.35, 0.6)
    return mix(x, 0.35 * lp(noise_burst(0.05, 200, 1500, 0.01), 1500))  # foot push


@sound("air_jump", -6)
def air_jump():
    d = 0.3
    x = whoosh_core(d, 900, 3200, 0.3, 0.5) * 0.8
    x += 0.25 * sine(expline(d, 600, 1300)) * env_exp(d, 0.07, 0.005)
    return x


@sound("super_jump", -1)
def super_jump():
    """Charge-free launch: deep boom + rising rocket whoosh + sparkle."""
    d = 1.1
    boom = thump(90, 32, 0.8, 0.2, 2.5)
    rise = whoosh_core(d, 200, 5000, 0.35, 1.2) * 1.3
    tone = 0.25 * saw_bl(expline(d, 110, 880), max_h=20) * env_exp(d, 0.3, 0.02)
    tone = lp(tone, 3000)
    sp = jingle(0.6) * 0.35
    x = mix(boom, rise, tone, sp, offsets=[0, 0, 0, 0.2])
    return reverb(x, 0.2, 0.7, tail=0.6)


@sound("land", -4)
def land():
    d = 0.3
    x = mix(thump(110, 50, d, 0.05, 2), lp(noise_burst(0.25, 200, 3000, 0.04), 4000) * 0.7)
    return x  # snow crunch


@sound("land_heavy", -1)
def land_heavy():
    d = 1.0
    x = mix(thump(80, 28, d, 0.2, 3.0), lp(noise_burst(0.8, 80, 2500, 0.15), 3000) * 0.8,
            crackle(0.4, 200, 0.003, 300, 4000) * 0.4)
    return reverb(x, 0.2, 0.7, tail=0.5)


@sound("glide_loop", -9, loop=True)
def glide_loop():
    """2 s seamless wind loop (rendered 3 s, crossfaded)."""
    total, L = 3.0, 2.0
    t = t_axis(total)
    fc = 900 + 500 * np.sin(2 * np.pi * t / L) + 300 * np.sin(2 * np.pi * 2 * t / L + 1)
    x = sweep_filter(pink(total), fc, "bandpass", q_bw=1.0)
    x += 0.4 * lp(brown(total), 300)
    return loopify(x, L)


def loopify(x, L):
    """Crossfade the last (len-L) seconds into the head to get a seamless L-second loop."""
    n = int(L * SR)
    extra = x[n:]
    k = len(extra)
    out = x[:n].copy()
    w = np.linspace(0, 1, k)
    out[:k] = out[:k] * np.sqrt(w) + extra * np.sqrt(1 - w)
    return out


@sound("respawn", -3)
def respawn():
    d = 1.0
    parts = [bell(midi_hz(m), 1.0, 0.3, 0.6) * 0.5 for m in (79, 83, 86, 91, 95)]
    offs = [i * 0.06 for i in range(5)]
    parts.append(whoosh_core(d, 400, 6000, 0.4, 1.0) * 0.5)
    offs.append(0)
    return reverb(mix(*parts, offsets=offs), 0.3, 0.8, tail=0.6)


# ======================================================================= KO / explosions
@sound("ko_star", -1)
def ko_star():
    """Launch-off-screen 'star' ding: big bright bell + shimmering sparkle + downward whistle."""
    d = 2.0
    b = bell(midi_hz(96), d, 0.6, 1.2) + 0.7 * bell(midi_hz(103), d, 0.5, 1.0)
    sparkle = np.zeros(synth.n_samples(d))
    for i in range(14):
        f = midi_hz(96 + synth.RNG.choice([0, 4, 7, 12, 16, 19]))
        s = bell(f, 0.5, 0.08, 0.5) * 0.15
        st = int((0.05 + i * 0.07) * SR)
        sparkle[st:st + len(s)] += s[: len(sparkle) - st]
    whistle = 0.15 * sine(expline(0.6, 2400, 1200)) * env_adsr(0.6, 0.02, 0.1, 0.8, 0.3)
    x = mix(b * 0.6, sparkle, whistle, punch(0.7) * 0.5, offsets=[0.02, 0.05, 0, 0])
    return reverb(x, 0.35, 0.85, tail=1.0)


@sound("explosion", -0.5)
def explosion():
    d = 2.2
    t = t_axis(d)
    sub = thump(70, 25, d, 0.35, 3)
    rumble = lp(brown(d), expline(d, 2000, 150)[0]) * env_exp(d, 0.5, 0.003)
    rumble = sweep_filter(brown(d), expline(d, 3000, 120), "lowpass") * env_exp(d, 0.6, 0.002)
    blast = noise_burst(0.6, 400, 8000, 0.07) * 1.2
    deb = crackle(1.4, 120, 0.004, 1000, 7000) * env_exp(1.4, 0.5) * 0.8
    x = mix(sub * 1.2, rumble * 1.4, blast, deb, offsets=[0, 0, 0, 0.05])
    x = softclip(x, 2.5)
    return reverb(x, 0.25, 0.8, tail=0.8)


@sound("explosion_small", -1)
def explosion_small():
    d = 0.9
    x = mix(thump(110, 40, d, 0.12, 2.5), noise_burst(0.4, 500, 9000, 0.04),
            sweep_filter(brown(d), expline(d, 2500, 200), "lowpass") * env_exp(d, 0.2) * 0.8)
    return reverb(softclip(x, 2), 0.2, 0.6, tail=0.5)


@sound("pop", -3)
def pop():
    d = 0.12
    x = sine(expline(d, 1400, 300)) * env_exp(d, 0.02, 0.0005)
    x += 0.5 * noise_burst(d, 1000, 6000, 0.006)
    return x


@sound("confetti_pop", -2)
def confetti_pop():
    d = 1.0
    x = mix(pop() * 1.0, thump(180, 70, 0.3, 0.05),
            crackle(0.8, 150, 0.002, 3000, 12000) * env_exp(0.8, 0.3) * 0.6, jingle(0.5) * 0.4,
            offsets=[0, 0, 0.03, 0.05])
    return reverb(x, 0.2, 0.6, tail=0.4)


@sound("shockwave", -0.5)
def shockwave():
    d = 1.6
    t = t_axis(d)
    sub = thump(60, 22, d, 0.45, 3.5)
    ring = sweep_filter(noise(d), expline(d, 4000, 200), "bandpass", q_bw=0.5) * env_exp(d, 0.35, 0.002)
    wob = sine(48, d) * env_exp(d, 0.5) * (0.5 + 0.5 * np.sin(2 * np.pi * 7 * t))
    x = mix(sub * 1.2, ring * 1.3, wob * 0.5, noise_burst(0.1, 200, 4000, 0.01))
    return reverb(softclip(x, 2), 0.25, 0.85, tail=0.7)


@sound("stomp", -0.5)
def stomp():
    x = mix(thump(65, 25, 1.0, 0.25, 4.0), lp(noise_burst(0.5, 60, 1500, 0.08), 1200) * 1.2,
            crackle(0.3, 250, 0.003, 400, 3000) * 0.5)
    return reverb(x, 0.25, 0.8, tail=0.6)


# ======================================================================= beams / elements
@sound("laser_fire", -2)
def laser_fire():
    d = 0.45
    f = expline(d, 3200, 400)
    x = saw_bl(f, max_h=30) * env_exp(d, 0.12, 0.002)
    x = sweep_filter(x, expline(d, 8000, 800), "lowpass")
    x += 0.5 * fm(f * 0.5, 1.5, 4 * env_exp(d, 0.1), d) * env_exp(d, 0.1)
    return delay(x, 0.07, 0.35, 0.25, 3)


@sound("beam_loop", -6, loop=True)
def beam_loop():
    """Sustained laser/beam hum, 2 s seamless loop."""
    total, L = 2.6, 2.0
    t = t_axis(total)
    base = 110.0
    lfo = 1 + 0.01 * np.sin(2 * np.pi * 6 * t)
    x = saw_bl(base * lfo, max_h=60) + saw_bl(base * 1.007 * lfo, max_h=60) + 0.6 * saw_bl(base * 2.003 * lfo, max_h=40)
    x = sweep_filter(x, 1600 + 900 * np.sin(2 * np.pi * t / 1.0), "lowpass")
    x += 0.25 * sweep_filter(noise(total), 4000 + 1000 * np.sin(2 * np.pi * 3 * t), "bandpass", q_bw=0.4)
    x += 0.3 * sine(55, total)
    x = softclip(x * 0.4, 1.5)
    return loopify(x, L)


@sound("nose_beam", -3)
def nose_beam():
    d = 1.0
    t = t_axis(d)
    x = (sine(880 * (1 + 0.02 * np.sin(2 * np.pi * 8 * t)), d) + 0.5 * sine(1320, d)) * env_adsr(d, 0.05, 0.1, 0.7, 0.4)
    x += 0.3 * sweep_filter(noise(d), 3000, "bandpass", q_bw=0.3) * env_adsr(d, 0.05, 0.1, 0.6, 0.4)
    return reverb(x, 0.25, 0.7, tail=0.5)


@sound("freeze", -2)
def freeze():
    """Ice forming: rising glassy tones + crackle."""
    d = 1.3
    cr = crackle(d, 600, 0.0015, 2500, 12000) * line(d, 0.3, 1.0) * env_adsr(d, 0.01, 0.1, 1, 0.3)
    glass = np.zeros(synth.n_samples(d))
    for i, m in enumerate([84, 88, 91, 95, 100]):
        g = bell(midi_hz(m), 1.0, 0.25, 0.4) * 0.3
        st = int(i * 0.12 * SR)
        glass[st:st + len(g)] += g[: len(glass) - st]
    wind = sweep_filter(noise(d), expline(d, 2000, 8000), "bandpass", q_bw=0.5) * env_adsr(d, 0.2, 0.3, 0.5, 0.5) * 0.4
    return reverb(mix(cr, glass, wind), 0.3, 0.8, tail=0.7)


@sound("ice_shatter", -1)
def ice_shatter():
    d = 1.2
    shards = np.zeros(synth.n_samples(d))
    for _ in range(26):
        f = synth.RNG.uniform(2500, 9000)
        s = (sine(f, 0.4) + 0.5 * sine(f * 1.53, 0.4)) * env_exp(0.4, synth.RNG.uniform(0.02, 0.09))
        st = int(abs(synth.RNG.normal(0, 0.12)) * SR)
        shards[st:st + len(s)] += s[: len(shards) - st] * synth.RNG.uniform(0.1, 0.35)
    x = mix(noise_burst(0.3, 2000, 14000, 0.03) * 1.2, shards, thump(200, 80, 0.2, 0.04) * 0.6,
            crackle(0.6, 500, 0.0015, 3000, 12000) * env_exp(0.6, 0.2) * 0.7)
    return reverb(x, 0.25, 0.7, tail=0.6)


@sound("snowball_throw", -5)
def snowball_throw():
    return whoosh_core(0.25, 1200, 3000, 0.35, 0.6)


@sound("snowball_splat", -2)
def snowball_splat():
    d = 0.4
    x = mix(thump(150, 60, 0.2, 0.03, 1.5) * 0.8, lp(noise_burst(d, 300, 6000, 0.06), 5000),
            lp(crackle(0.3, 400, 0.002, 1000, 6000), 6000) * env_exp(0.3, 0.08) * 0.8)
    return x


@sound("snow_burst", -3)
def snow_burst():
    d = 0.6
    x = mix(lp(noise_burst(d, 200, 5000, 0.12), 4000), thump(120, 60, 0.2, 0.04) * 0.4,
            jingle(0.4) * 0.15)
    return reverb(x, 0.2, 0.6, tail=0.3)


@sound("sneeze", -2)
def sneeze():
    """'Ah-ah-CHOO': vowel-ish formant buzz then noise burst (cartoony)."""
    def ah(d, f0):
        src = saw_bl(expline(d, f0, f0 * 1.25), max_h=40)
        v = resonator(src, 800, 6) + 0.7 * resonator(src, 1200, 6) + 0.3 * resonator(src, 2500, 8)
        return v * env_adsr(d, 0.03, 0.05, 0.8, 0.08)
    choo = hp(noise(0.35), 1500) * env_exp(0.35, 0.08, 0.002)
    choo = peak_eq(choo, 3500, 8, 1.5)
    x = mix(ah(0.25, 260) * 0.5, ah(0.3, 300) * 0.6, choo * 1.4, offsets=[0, 0.35, 0.75])
    return reverb(x, 0.15, 0.5, tail=0.3)


@sound("zap", -3)
def zap():
    d = 0.5
    t = t_axis(d)
    buzz = square_bl(120 + 40 * np.sin(2 * np.pi * 30 * t), max_h=40) * (synth.RNG.uniform(0.5, 1, len(t)) > 0.3)
    x = hp(buzz, 800) * env_exp(d, 0.15, 0.002) * 0.6
    x += crackle(d, 900, 0.0008, 2000, 12000) * env_exp(d, 0.15) * 1.2
    return x


@sound("web_shoot", -3)
def web_shoot():
    d = 0.3
    x = mix(sine(expline(d, 2600, 700)) * env_exp(d, 0.06, 0.001) * 0.6,
            whoosh_core(d, 4000, 1500, 0.2, 0.5) * 0.8, click(0.005, 3000))
    return x


# ======================================================================= Christmas stingers
@sound("sleigh_bells", -2)
def sleigh_bells():
    """Rhythmic sleigh-bell shake: 1 . & 2 . & 3 (stinger) with a bright bell on top."""
    beat = 0.14
    hits = [0, 1, 2, 3, 4, 6]
    parts = [jingle(0.45) * (0.7 + 0.3 * (i == 6)) for i in hits]
    offs = [h * beat for h in hits]
    parts.append(bell(midi_hz(91), 1.2, 0.4) * 0.35)
    offs.append(6 * beat)
    return reverb(mix(*parts, offsets=offs), 0.2, 0.6, tail=0.6)


@sound("present_bounce", -4)
def present_bounce():
    d = 0.3
    x = mix(thump(260, 140, 0.18, 0.04, 1.2), noise_burst(0.1, 400, 3000, 0.015) * 0.6, resonator(noise_burst(0.2, 200, 2000, 0.01), 340, 20) * 2)
    return x


@sound("wood_tung", -0.5)
def wood_tung():
    """Tung Tung Tung Sahur: hollow log knock — modal resonators excited by a stick hit."""
    d = 0.8
    exc = mix(noise_burst(0.02, 200, 6000, 0.002), 0.5 * click(0.003, 1000))
    exc = pad_to(exc, synth.n_samples(d))
    modes = [(190, 40, 1.0), (412, 35, 0.7), (655, 30, 0.45), (980, 25, 0.25), (1530, 20, 0.15)]
    x = np.zeros(len(exc))
    for f, q, g in modes:
        x += resonator(exc, f, q) * g
    x = x / (np.max(np.abs(x)) + 1e-9)
    x += 0.6 * thump(170, 120, d, 0.09, 1.2)
    x = mix(x, 0.4 * noise_burst(0.03, 1500, 7000, 0.004))
    return reverb(softclip(x, 1.5), 0.15, 0.6, tail=0.4)


@sound("bat_swing", -3)
def bat_swing():
    return whoosh_core(0.4, 300, 1800, 0.55, 0.9) * 1.1


@sound("home_run", -0.5)
def home_run():
    """Bat crack + stadium echo."""
    crack = mix(noise_burst(0.05, 1500, 12000, 0.006) * 1.5, wood_tung() * 0.5, thump(300, 150, 0.1, 0.02))
    return reverb(delay(crack, 0.18, 0.3, 0.3, 3), 0.35, 0.9, tail=1.0)


@sound("crowd_cheer", -2)
def crowd_cheer():
    """Crowd 'yeah!': many formant-filtered voices with random pitch + whistles + applause."""
    d = 2.6
    t = t_axis(d)
    env = env_adsr(d, 0.25, 0.4, 0.75, 1.2)
    x = np.zeros(len(t))
    vowels = [(700, 1200), (600, 1000), (400, 2000), (550, 1700)]
    for _ in range(36):
        f0 = synth.RNG.uniform(140, 330)
        vib = 1 + 0.02 * np.sin(2 * np.pi * synth.RNG.uniform(4, 7) * t + synth.RNG.uniform(0, 6))
        glide = 1 + 0.12 * (1 - np.exp(-t * synth.RNG.uniform(3, 8)))
        src = saw_bl(f0 * vib * glide, max_h=25) * 0.5 + 0.5 * pink(d)
        f1, f2 = vowels[synth.RNG.integers(0, 4)]
        v = resonator(src, f1, 5) + 0.6 * resonator(src, f2, 7) + 0.25 * resonator(src, 2800, 9)
        start = synth.RNG.uniform(0, 0.35)
        ve = np.clip((t - start) / 0.15, 0, 1) * np.exp(-np.clip(t - start - 0.6, 0, None) * synth.RNG.uniform(0.6, 2.0))
        x += v * ve
    x /= np.max(np.abs(x)) + 1e-9
    # applause: dense random claps
    clap = crackle(d, 900, 0.004, 800, 6000) * env
    x = x * env + 0.8 * clap / (np.max(np.abs(clap)) + 1e-9)
    # a couple of whistles
    for st in (0.5, 1.1):
        w = sine(expline(0.5, 2000, 2800), 0.5) * env_adsr(0.5, 0.05, 0.1, 0.8, 0.2) * 0.15
        x = mix(x, w, offsets=[0, st])[: len(t)]
    x = hp(x, 120)
    return reverb(x, 0.35, 0.9, tail=0.8)


@sound("trumpet_sting", -1)
def trumpet_sting():
    """Original brassy 'ta-da-da-DAAA' fanfare (NOT any existing theme)."""
    notes = [(67, 0.0, 0.12), (67, 0.14, 0.1), (72, 0.27, 0.12), (76, 0.42, 0.75)]
    parts, offs = [], []
    for m, st, dur in notes:
        d = dur + 0.15
        t = t_axis(d)
        vib = 1 + 0.006 * np.sin(2 * np.pi * 5.5 * t) * np.clip(t / 0.3, 0, 1)
        env = env_adsr(d, 0.025, 0.06, 0.8, 0.12)
        s = saw_bl(midi_hz(m) * vib, max_h=50) + 0.5 * saw_bl(midi_hz(m) * 1.004 * vib, max_h=50)
        s = sweep_filter(s * env, 500 + 4500 * env, "lowpass")
        parts.append(softclip(s * 0.6, 2))
        offs.append(st)
    return reverb(mix(*parts, offsets=offs), 0.3, 0.8, tail=0.8)


@sound("slap", -1)
def slap():
    d = 0.35
    x = mix(hp(noise_burst(d, 800, 10000, 0.02), 600) * 1.4, thump(200, 90, 0.12, 0.02) * 0.5,
            peak_eq(noise_burst(0.1, 1500, 5000, 0.01), 2500, 8, 2) * 0.6)
    return reverb(softclip(x, 2), 0.25, 0.6, tail=0.4)


@sound("wall_rise", -1)
def wall_rise():
    d = 1.2
    rumble = sweep_filter(brown(d), expline(d, 200, 900), "lowpass") * env_adsr(d, 0.05, 0.2, 0.8, 0.3) * 1.5
    grind = crackle(d, 300, 0.004, 300, 3000) * 0.6
    ding = bell(midi_hz(79), 1.0, 0.4, 0.8) * 0.4
    x = mix(rumble, grind, thump(80, 40, 0.4, 0.1) * 0.8, ding, offsets=[0, 0, 0.9, 0.95])
    return reverb(x, 0.2, 0.7, tail=0.5)


@sound("tariff_drop", -3)
def tariff_drop():
    """Falling price tag: whistle down + paper flap + cash-register ding."""
    d = 0.7
    whis = sine(expline(d, 2200, 700)) * env_adsr(d, 0.03, 0.1, 0.8, 0.05) * 0.3
    hit = mix(noise_burst(0.15, 1000, 6000, 0.02) * 0.8, thump(220, 100, 0.12, 0.03) * 0.6)
    ding = mix(bell(midi_hz(96), 0.6, 0.2, 0.6) * 0.5, bell(midi_hz(100), 0.6, 0.2, 0.6) * 0.4, offsets=[0, 0.04])
    return reverb(mix(whis, hit, ding, offsets=[0, d, d + 0.02]), 0.15, 0.5, tail=0.4)


@sound("clap", -1)
def clap():
    """Supreme Clap: layered hand-clap with a bright slap and a short room."""
    burst = np.zeros(synth.n_samples(0.3))
    for i, o in enumerate((0, 0.008, 0.017)):
        b = bp(noise(0.12), 900, 3500) * env_exp(0.12, 0.006 if i < 2 else 0.04, 0.0003)
        s = int(o * SR)
        burst[s:s + len(b)] += b[: len(burst) - s]
    x = mix(burst * 1.5, thump(160, 80, 0.15, 0.03) * 0.4)
    return reverb(x, 0.3, 0.6, tail=0.4)


@sound("firework_launch", -3)
def firework_launch():
    d = 1.1
    whistle = sine(expline(d, 700, 2600) * (1 + 0.01 * np.sin(2 * np.pi * 25 * t_axis(d)))) * env_adsr(d, 0.05, 0.1, 0.7, 0.2) * 0.35
    hiss = hp(noise(d), 3000) * env_adsr(d, 0.02, 0.2, 0.4, 0.4) * 0.4
    return mix(whistle, hiss, noise_burst(0.1, 300, 3000, 0.02))


@sound("firework_burst", -0.5)
def firework_burst():
    d = 2.2
    boom = mix(thump(90, 35, 1.0, 0.18, 3), noise_burst(0.5, 300, 8000, 0.05))
    crk = crackle(1.6, 260, 0.003, 2000, 10000) * np.clip(t_axis(1.6) / 0.2, 0, 1) * env_exp(1.6, 0.6)
    x = mix(boom, crk * 0.8, offsets=[0, 0.25])
    return reverb(softclip(x, 2), 0.3, 0.9, tail=0.9)


@sound("march_drums", -1)
def march_drums():
    """Toy-soldier parade snare roll + bass drum (1 bar, 120 bpm)."""
    beat = 0.5
    parts, offs = [], []
    def snare(a=1.0):
        return mix(bp(noise(0.2), 1500, 8000) * env_exp(0.2, 0.05), 0.6 * sine(expline(0.1, 260, 180)) * env_exp(0.1, 0.03)) * a
    for i, o in enumerate([0, 0.25, 0.375, 0.5, 0.75, 1.0, 1.125, 1.25, 1.375, 1.5]):
        parts.append(snare(0.6 + 0.4 * (o % 0.5 == 0)))
        offs.append(o * beat * 2)
    for o in (0, 1.0, 2.0, 3.0):
        parts.append(thump(90, 50, 0.4, 0.1, 2) * 0.9)
        offs.append(o * beat)
    return reverb(mix(*parts, offsets=offs), 0.2, 0.6, tail=0.5)


@sound("steal", -3)
def steal():
    """Grinch steal: sneaky descending pizzicato + sparkle grab."""
    parts, offs = [], []
    for i, m in enumerate([76, 75, 72, 69]):
        d = 0.18
        s = (tri(midi_hz(m), d) + 0.4 * sine(midi_hz(m) * 2, d)) * env_exp(d, 0.05, 0.002)
        parts.append(lp(s, 3000) * 0.7)
        offs.append(i * 0.07)
    parts.append(jingle(0.3) * 0.4)
    offs.append(0.3)
    return reverb(mix(*parts, offsets=offs), 0.2, 0.6, tail=0.4)


@sound("heart_burst", -2)
def heart_burst():
    d = 1.4
    parts = [bell(midi_hz(m), 1.2, 0.4, 0.5) * 0.4 for m in (72, 76, 79, 84, 88)]
    offs = [0.1 + i * 0.08 for i in range(5)]
    parts += [pop() * 0.8, pop() * 0.6, pop() * 0.7]
    offs += [0, 0.06, 0.15]
    pad = sine(midi_hz(60), d) * env_adsr(d, 0.2, 0.2, 0.6, 0.6) * 0.2
    parts.append(pad)
    offs.append(0)
    return reverb(mix(*parts, offsets=offs), 0.35, 0.85, tail=0.8)


@sound("grow", -2)
def grow():
    d = 1.2
    f = expline(d, 80, 240)
    x = saw_bl(f, max_h=30) * env_adsr(d, 0.1, 0.2, 0.8, 0.3)
    x = sweep_filter(x, expline(d, 300, 2500), "lowpass") * 0.7
    x += lp(brown(d), 300) * env_adsr(d, 0.1, 0.2, 0.8, 0.3) * 0.6
    return reverb(softclip(x, 1.5), 0.25, 0.7, tail=0.5)


@sound("stampede", -1)
def stampede():
    """Reindeer stampede: many hoof thuds + sleigh bells, 2.5 s."""
    d = 2.5
    n = synth.n_samples(d)
    x = np.zeros(n)
    for _ in range(60):
        st = synth.RNG.uniform(0, d - 0.3)
        h = mix(thump(synth.RNG.uniform(90, 140), 50, 0.15, 0.03, 2), 0.3 * noise_burst(0.1, 300, 2500, 0.01))
        a = synth.RNG.uniform(0.3, 0.8) * min(1.0, st / 0.6 + 0.3)
        s = int(st * SR)
        x[s:s + len(h)] += h[: n - s] * a
    bells = np.zeros(n)
    for i in range(16):
        j = jingle(0.3) * 0.25
        s = int(i * 0.15 * SR)
        bells[s:s + len(j)] += j[: n - s]
    x = mix(x, bells, lp(brown(d), 200) * 0.5)
    x *= env_adsr(len(x) / SR, 0.3, 0.2, 1.0, 0.6)
    return reverb(softclip(x, 1.8), 0.2, 0.7, tail=0.5)


@sound("rocket_loop", -4, loop=True)
def rocket_loop():
    total, L = 2.6, 2.0
    t = t_axis(total)
    roar = sweep_filter(noise(total), 1500 + 300 * np.sin(2 * np.pi * t / 0.5), "lowpass") * 0.8
    roar += lp(brown(total), 250) * 0.7
    roar += crackle(total, 200, 0.002, 1000, 6000) * 0.4
    return loopify(roar, L)


@sound("card_throw", -3)
def card_throw():
    """GPU card throw: fast spin flutter + electronic chirp."""
    d = 0.45
    t = t_axis(d)
    flutter = whoosh_core(d, 2000, 3500, 0.4, 0.8) * (0.6 + 0.4 * np.sign(np.sin(2 * np.pi * 28 * t)))
    chirp = sine(expline(d, 1500, 3000)) * env_exp(d, 0.08, 0.002) * 0.25
    return mix(flutter, chirp)


@sound("card_split", -3)
def card_split():
    d = 0.4
    x = mix(fm(midi_hz(88), 2.0, 3 * env_exp(d, 0.05), d) * env_exp(d, 0.1) * 0.5,
            fm(midi_hz(95), 2.0, 3 * env_exp(d, 0.05), d) * env_exp(d, 0.1) * 0.4, click(0.005, 2000),
            offsets=[0, 0.05, 0])
    return reverb(x, 0.15, 0.5, tail=0.3)


@sound("rtx_on", -1)
def rtx_on():
    """Power-up whoosh + synth chord swell + digital glitch shimmer."""
    d = 1.6
    t = t_axis(d)
    chord = np.zeros(len(t))
    for m in (57, 64, 69, 73, 76):
        chord += saw_bl(midi_hz(m) * (1 + 0.003 * np.sin(2 * np.pi * 4 * t + m)), max_h=40)
    env = env_adsr(d, 0.4, 0.2, 0.8, 0.5)
    chord = sweep_filter(chord * env, 300 + 5000 * env, "lowpass") * 0.25
    glitch = bitcrush_noise(d) * env_exp(d, 0.4, 0.3) * 0.25
    x = mix(chord, whoosh_core(d, 200, 6000, 0.25, 1.0) * 0.6, glitch, thump(100, 35, 0.6, 0.15) * 0.8,
            offsets=[0, 0, 0, 0.35])
    return reverb(softclip(x, 1.5), 0.3, 0.8, tail=0.7)


def bitcrush_noise(d):
    t = t_axis(d)
    step = (np.floor(t * 40) % 2)
    return square_bl(800 + 1200 * step, max_h=20)


@sound("rate_cut", -3)
def rate_cut():
    """Spinning sign: metallic whirr + slice."""
    d = 0.6
    t = t_axis(d)
    whirr = sweep_filter(noise(d), 2500, "bandpass", q_bw=0.3) * (0.5 + 0.5 * np.sin(2 * np.pi * 18 * t)) * env_adsr(d, 0.03, 0.1, 0.8, 0.2)
    ring = bell(midi_hz(86), d, 0.2, 0.6) * 0.3
    return mix(whirr, ring, offsets=[0, 0.4])


@sound("shield_up", -2)
def shield_up():
    d = 1.0
    t = t_axis(d)
    x = sum(sine(midi_hz(m) * (1 + 0.004 * np.sin(2 * np.pi * 6 * t)), d) for m in (72, 79, 84, 91)) / 4
    x *= env_adsr(d, 0.1, 0.2, 0.6, 0.5)
    x = mix(x, whoosh_core(0.6, 500, 4000, 0.5, 1) * 0.5, thump(150, 70, 0.3, 0.08) * 0.4)
    return reverb(x, 0.3, 0.8, tail=0.6)


@sound("reflect", -3)
def reflect():
    d = 0.5
    x = mix(bell(midi_hz(93), d, 0.12, 1.0) * 0.6, sine(expline(d, 1200, 3500)) * env_exp(d, 0.08) * 0.4,
            noise_burst(0.05, 3000, 10000, 0.006))
    return reverb(x, 0.2, 0.6, tail=0.4)


@sound("ho_ho_ho", -1)
def ho_ho_ho():
    """Synthesized deep 'HO HO HO' (formant 'o' vowel on a low buzzy voice)."""
    parts, offs = [], []
    for i, f0 in enumerate((110, 104, 98)):
        d = 0.32
        t = t_axis(d)
        vib = 1 + 0.015 * np.sin(2 * np.pi * 5 * t)
        src = saw_bl(f0 * vib * expline(d, 1.08, 0.95), max_h=60) + 0.3 * pink(d)
        # 'h' breath onset + 'o' formants (~450, 800, 2830 Hz)
        v = resonator(src, 450, 5) * 1.0 + resonator(src, 800, 6) * 0.6 + resonator(src, 2830, 10) * 0.15
        env = env_adsr(d, 0.04, 0.05, 0.85, 0.12)
        h = bp(noise(0.08), 600, 3500) * env_exp(0.08, 0.03) * 0.06
        parts += [v * env, h]
        offs += [i * 0.38 + 0.03, i * 0.38]
    x = mix(*parts, offsets=offs)
    return reverb(softclip(x * 1.2, 1.5), 0.25, 0.7, tail=0.6)


@sound("tung_tung_tung", -0.5)
def tung_tung_tung():
    """Three log knocks with rising emphasis + boom on the third (ultimate / 3rd hit)."""
    k = wood_tung()
    x = mix(k * 0.7, k * 0.85, k * 1.0, thump(70, 28, 0.9, 0.25, 3) * 0.9,
            offsets=[0, 0.28, 0.56, 0.56])
    return x


# ======================================================================= main
def render(name: str) -> np.ndarray:
    seed(zlib.crc32(name.encode()))
    x = np.asarray(SOUNDS[name](), dtype=np.float64)
    x = hp(x, 25)  # kill DC / sub rumble below audibility
    if name not in LOOPS:
        x = trim_tail(x, -55.0)
        x = fade(x, 0.0005, 0.02)
    x = normalize(x, LEVEL[name])
    return x


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", default="")
    a = ap.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    names = [n for n in SOUNDS if not a.only or n in a.only.split(",")]
    for n in names:
        x = render(n)
        sf.write(OUT / f"{n}.wav", x, SR, subtype="PCM_16")
        print(f"{n:18s} {len(x)/SR:5.2f}s  peak {20*np.log10(np.max(np.abs(x))+1e-12):6.1f} dB"
              f"  rms {20*np.log10(np.sqrt(np.mean(x**2))+1e-12):6.1f} dB{'  (loop)' if n in LOOPS else ''}")


if __name__ == "__main__":
    main()
