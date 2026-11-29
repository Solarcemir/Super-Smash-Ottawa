"""Procedural music for Super Smash Ottawa: seamless loops, stereo, exported as .ogg.

python3 game/audio/tools/gen_music.py            # both tracks
python3 game/audio/tools/gen_music.py battle     # one track

- music_battle: upbeat arrangement of "Jingle Bells" (James Lord Pierpont, 1857 - public domain)
- music_menu:   gentle music-box arrangement of "Silent Night" (Franz Xaver Gruber, 1818 - public domain)
Melodies are transcribed from memory of the public-domain tunes; the arrangement (bass lines, drums,
pads, counter-melodies) and every sound are synthesized by this script. Needs ffmpeg with libvorbis.
"""
from __future__ import annotations

import subprocess
import sys
import tempfile
from functools import lru_cache
from pathlib import Path

import numpy as np
import soundfile as sf

sys.path.insert(0, str(Path(__file__).resolve().parent))
import synth  # noqa: E402
from synth import (SR, bp, env_adsr, env_exp, expline, fm, hp, lp, midi_hz, noise, peak_eq,  # noqa: E402
                   reverb, saw_bl, seed, sine, softclip, square_bl, sweep_filter, tri)

OUT = Path(__file__).resolve().parents[1] / "music"
NOTE = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def nm(s: str) -> int:
    """'C#5' -> midi."""
    n = NOTE[s[0]]
    i = 1
    if s[i] == "#":
        n += 1
        i += 1
    elif s[i] == "b":
        n -= 1
        i += 1
    return 12 * (int(s[i:]) + 1) + n


def parse(melody: str) -> list[list[tuple[int | None, float]]]:
    """'E5:1 E5:1 E5:2 | ...' -> bars of (midi|None, beats)."""
    bars = []
    for bar in melody.split("|"):
        notes = []
        for tok in bar.split():
            p, d = tok.split(":")
            notes.append((None if p == "r" else nm(p), float(d)))
        if notes:
            bars.append(notes)
    return bars


CHORD = {"": [0, 4, 7], "m": [0, 3, 7], "7": [0, 4, 7, 10], "maj7": [0, 4, 7, 11], "m7": [0, 3, 7, 10],
         "sus4": [0, 5, 7], "add9": [0, 4, 7, 14]}


def chord(sym: str) -> tuple[int, list[int]]:
    """'G7' -> (root pitch class, intervals)."""
    root = NOTE[sym[0]]
    q = sym[1:]
    if q.startswith("#"):
        root += 1
        q = q[1:]
    elif q.startswith("b"):
        root -= 1
        q = q[1:]
    return root % 12, CHORD[q]


# ============================================================ track buffer (stereo)
class Track:
    def __init__(self, seconds: float):
        self.n = int(seconds * SR)
        self.buses: dict[str, np.ndarray] = {}

    def add(self, bus: str, x: np.ndarray, at: float, pan: float = 0.0, gain: float = 1.0):
        if bus not in self.buses:
            self.buses[bus] = np.zeros((2, self.n))
        s = int(at * SR)
        if s >= self.n:
            return
        x = x[: self.n - s] * gain
        a = (pan + 1) * np.pi / 4
        self.buses[bus][0, s:s + len(x)] += x * np.cos(a)
        self.buses[bus][1, s:s + len(x)] += x * np.sin(a)


# ============================================================ instruments (cached per pitch/length)
@lru_cache(maxsize=None)
def lead(m: int, dur: float) -> np.ndarray:
    """Bright synth-brass lead with a bell sparkle on the attack."""
    d = dur + 0.12
    t = np.arange(int(d * SR)) / SR
    f = midi_hz(m) * (1 + 0.005 * np.sin(2 * np.pi * 5.2 * t) * np.clip((t - 0.15) / 0.2, 0, 1))
    env = env_adsr(d, 0.012, 0.12, 0.7, 0.1)
    x = saw_bl(f, max_h=40) + 0.7 * saw_bl(f * 1.006, max_h=40) + 0.4 * square_bl(f * 0.5, max_h=30)
    fenv = 900 + 4200 * env_exp(d, 0.12, 0.005) + 1200 * env
    x = peak_eq(sweep_filter(x * env, fenv, "lowpass"), 2500, 4.0, 0.9) * 0.35
    b = bell_note(m + 12, 0.6) * 0.18
    return mixn(x, b)


@lru_cache(maxsize=None)
def bell_note(m: int, dur: float, decay: float = 0.35, ratio: float = 3.5) -> np.ndarray:
    d = dur
    f = midi_hz(m)
    x = fm(f, ratio, 2.2 * env_exp(d, decay * 0.35), d) * env_exp(d, decay, 0.001)
    x += 0.25 * sine(f * 2.0, d) * env_exp(d, decay * 0.5)
    x += 0.10 * sine(f * 4.2, d) * env_exp(d, decay * 0.2)
    return x


@lru_cache(maxsize=None)
def music_box(m: int, dur: float) -> np.ndarray:
    d = max(dur, 1.6)
    f = midi_hz(m)
    x = sine(f, d) * env_exp(d, 0.9, 0.002)
    x += 0.45 * sine(f * 3.0, d) * env_exp(d, 0.25)
    x += 0.2 * sine(f * 5.04, d) * env_exp(d, 0.08)
    x += 0.15 * fm(f * 2, 1.0, 1.5 * env_exp(d, 0.05), d) * env_exp(d, 0.3)
    return x * 0.5


@lru_cache(maxsize=None)
def bass(m: int, dur: float, soft: bool = False) -> np.ndarray:
    d = dur
    f = midi_hz(m)
    if soft:
        x = (sine(f, d) + 0.3 * sine(2 * f, d) + 0.1 * tri(f, d)) * env_adsr(d, 0.03, 0.2, 0.7, min(0.3, d / 2))
        return x * 0.5
    x = saw_bl(f, d, max_h=50) + 0.5 * square_bl(f * 0.5, d, max_h=30)
    env = env_adsr(d, 0.004, 0.08, 0.6, min(0.04, d / 3))
    x = sweep_filter(x * env, 250 + 1600 * env_exp(d, 0.06), "lowpass") + 0.5 * sine(f, d) * env
    return softclip(x * 0.5, 1.6) * 0.6


@lru_cache(maxsize=None)
def pad(notes: tuple[int, ...], dur: float, bright: float = 1.0) -> np.ndarray:
    d = dur + 0.4
    t = np.arange(int(d * SR)) / SR
    x = np.zeros(len(t))
    for i, m in enumerate(notes):
        f = midi_hz(m)
        for det in (-0.004, 0.0035):
            x += saw_bl(f * (1 + det) * (1 + 0.002 * np.sin(2 * np.pi * (0.3 + 0.1 * i) * t)), max_h=24)
    env = env_adsr(d, 0.25, 0.3, 0.8, 0.4)
    x = lp(x * env, 1100 * bright, 2)
    return x * (0.6 / len(notes))


@lru_cache(maxsize=None)
def pluck(m: int, dur: float) -> np.ndarray:
    """Harp-ish plucked triangle (menu arpeggio)."""
    d = max(dur, 1.0)
    f = midi_hz(m)
    x = (tri(f, d) * 0.6 + sine(f, d) * 0.4 + 0.2 * sine(2 * f, d) * env_exp(d, 0.1)) * env_exp(d, 0.45, 0.002)
    return lp(x, 3500) * 0.5


@lru_cache(maxsize=None)
def kick(v: int = 0) -> np.ndarray:
    seed(100 + v)
    d = 0.35
    x = sine(expline(d, 150, 45)) * env_exp(d, 0.14, 0.001)
    click = np.zeros(len(x))
    c = hp(noise(0.004), 2000) * 0.5
    click[: len(c)] = c
    return softclip((x + click) * 1.3, 1.6)


@lru_cache(maxsize=None)
def snare(v: int = 0) -> np.ndarray:
    seed(200 + v)
    d = 0.3
    body = sine(expline(d, 240, 170), d) * env_exp(d, 0.05, 0.001) * 0.6
    sn = bp(noise(d), 1200, 9000) * env_exp(d, 0.09, 0.001)
    return softclip(body + sn, 1.3) * 0.8


@lru_cache(maxsize=None)
def hat(v: int = 0, open_: bool = False) -> np.ndarray:
    seed(300 + v)
    d = 0.3 if open_ else 0.06
    x = hp(noise(d), 7000) * env_exp(d, 0.12 if open_ else 0.015, 0.0005)
    return x * 0.35


@lru_cache(maxsize=None)
def shaker(v: int = 0) -> np.ndarray:
    """Tiny sleigh-bell shake for 16ths."""
    seed(400 + v)
    d = 0.12
    x = np.zeros(int(d * SR))
    for _ in range(5):
        f = synth.RNG.uniform(5000, 8000)
        x += sine(f, d) * env_exp(d, synth.RNG.uniform(0.02, 0.05))
    x += hp(noise(d), 6000) * env_exp(d, 0.015) * 1.5
    return x * 0.08


@lru_cache(maxsize=None)
def crash(v: int = 0) -> np.ndarray:
    seed(500 + v)
    d = 2.0
    x = hp(noise(d), 4000) * env_exp(d, 0.6, 0.001)
    x += 0.3 * bp(noise(d), 3000, 6000) * env_exp(d, 0.3)
    return x * 0.3


def mixn(*parts: np.ndarray) -> np.ndarray:
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[: len(p)] += p
    return out


# ============================================================ mixdown + loop wrap
def finish(tr: Track, loop_len: float, sends: dict[str, float], gains: dict[str, float], tail: float,
           room: float = 0.85, drive: float = 1.6, peak_db: float = -1.0) -> np.ndarray:
    n = int(loop_len * SR)
    mixbuf = np.zeros((2, tr.n))
    verb_in = np.zeros(tr.n)
    for bus, x in tr.buses.items():
        g = gains.get(bus, 1.0)
        mixbuf += x * g
        verb_in += (x[0] + x[1]) * 0.5 * g * sends.get(bus, 0.0)
    for ch in (0, 1):
        r = reverb(verb_in, room=room, damp=0.45, tail=0.0, predelay=0.02, spread=ch * 23, wet_only=True)
        r = r[: tr.n]
        mixbuf[ch, : len(r)] += r * 0.6
    # wrap the overflow (reverb/release tails past the loop end) onto the head -> seamless loop
    out = mixbuf[:, :n].copy()
    over = mixbuf[:, n:]
    out[:, : over.shape[1]] += over
    out = np.stack([hp(c, 30) for c in out])
    # gentle bus compression + limiter
    out = out / (np.max(np.abs(out)) + 1e-9)
    out = softclip(out * drive, 1.4)
    out = out - out.mean(axis=1, keepdims=True)
    out *= 10 ** (peak_db / 20) / (np.max(np.abs(out)) + 1e-9)
    return out


def export(name: str, stereo: np.ndarray) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as td:
        wav = Path(td) / f"{name}.wav"
        sf.write(wav, stereo.T, SR, subtype="PCM_16")
        dst = OUT / f"{name}.ogg"
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(wav), "-c:a", "libvorbis",
                        "-q:a", "4", str(dst)], check=True)
    pk = np.max(np.abs(stereo))
    rms = np.sqrt(np.mean(stereo ** 2))
    seam = np.max(np.abs(stereo[:, 0] - stereo[:, -1]))
    print(f"{name}: {stereo.shape[1]/SR:.2f}s peak {20*np.log10(pk):.1f} dB rms {20*np.log10(rms):.1f} dB "
          f"seam-jump {seam:.4f} -> {dst} ({dst.stat().st_size/1e6:.2f} MB)")


# ============================================================ BATTLE: Jingle Bells
JB_CHORUS = """
E5:1 E5:1 E5:2 | E5:1 E5:1 E5:2 | E5:1 G5:1 C5:1.5 D5:0.5 | E5:4 |
F5:1 F5:1 F5:1.5 F5:0.5 | F5:1 E5:1 E5:1 E5:0.5 E5:0.5 | E5:1 D5:1 D5:1 E5:1 | D5:2 G5:2 |
E5:1 E5:1 E5:2 | E5:1 E5:1 E5:2 | E5:1 G5:1 C5:1.5 D5:0.5 | E5:4 |
F5:1 F5:1 F5:1 F5:1 | F5:1 E5:1 E5:1 E5:0.5 E5:0.5 | G5:1 G5:1 F5:1 D5:1 | C5:3 r:1
"""
JB_CHORUS_CH = "C C C C F C D7 G7 C C C C F C G7 C".split()
JB_VERSE = """
G4:1 E5:1 D5:1 C5:1 | G4:3 G4:0.5 G4:0.5 | G4:1 E5:1 D5:1 C5:1 | A4:4 |
A4:1 F5:1 E5:1 D5:1 | B4:4 | G5:1 G5:1 F5:1 D5:1 | E5:4 |
G4:1 E5:1 D5:1 C5:1 | G4:4 | G4:1 E5:1 D5:1 C5:1 | A4:3 A4:1 |
A4:1 F5:1 E5:1 D5:1 | G5:1 G5:1 G5:1 G5:1 | A5:1 G5:1 F5:1 D5:1 | C5:3 r:1
"""
JB_VERSE_CH = "C C C F F G G7 C C C C F F G G7 C".split()
INTRO_CH = "C F G7 C".split()


def battle() -> np.ndarray:
    bpm = 152.0
    beat = 60.0 / bpm
    bar = 4 * beat
    transpose = 2  # play in D major: brighter for the lead
    sections = [("intro", INTRO_CH, None), ("verse", JB_VERSE_CH, parse(JB_VERSE)),
                ("chorus", JB_CHORUS_CH, parse(JB_CHORUS)), ("chorus2", JB_CHORUS_CH, parse(JB_CHORUS))]
    nbars = sum(len(c) for _, c, _ in sections)
    loop_len = nbars * bar
    tr = Track(loop_len + 4.0)
    b0 = 0
    for sec, chords, mel in sections:
        for i, sym in enumerate(chords):
            t0 = (b0 + i) * bar
            root, ivs = chord(sym)
            root += transpose
            last = i == len(chords) - 1
            # ---------------- pad (chord, voiced around C4..C5)
            notes = tuple(sorted(60 + ((root + iv - 0) % 12) for iv in ivs))
            tr.add("pad", pad(notes, bar, 1.0 if sec != "intro" else 0.7), t0, 0.0, 0.9)
            # ---------------- bass: driving 8ths  R R 8 R 5 R 8 5
            br = 36 + (root % 12)
            if br > 43:
                br -= 12
            pat = [0, 0, 12, 0, 7, 0, 12, 7] if sec != "verse" else [0, 0, 7, 0, 0, 0, 7, 12]
            for k, iv in enumerate(pat):
                tr.add("bass", bass(br + iv, beat * 0.48), t0 + k * beat / 2, 0.0, 1.0)
            # ---------------- drums
            for q in range(4):
                tq = t0 + q * beat
                four = sec in ("chorus", "chorus2") or (sec == "intro" and i >= 2)
                if four or q in (0, 2):
                    tr.add("drums", kick(q % 2), tq, 0.0, 1.0)
                if sec == "verse" and q == 2:
                    tr.add("drums", kick(1), tq + beat / 2, 0.0, 0.7)
                if q in (1, 3) and not (sec == "intro" and i < 2):
                    tr.add("drums", snare(q % 3), tq, 0.05, 0.9)
                for e in range(2):  # hats
                    if sec == "intro" and i < 1:
                        continue
                    op = sec in ("chorus", "chorus2") and e == 1
                    tr.add("hats", hat(q * 2 + e, op), tq + e * beat / 2, 0.35, 0.8 if e else 0.5)
                for s16 in range(4):  # sleigh bells shaker
                    tr.add("bells", shaker((q * 4 + s16) % 6), tq + s16 * beat / 4, -0.4,
                           1.0 if s16 % 2 == 0 else 0.55)
            if last:  # snare fill on beat 4
                for s16 in range(4):
                    tr.add("drums", snare(5 + s16), t0 + 3 * beat + s16 * beat / 4, 0.05, 0.4 + 0.15 * s16)
            if i % 8 == 0 and sec != "intro":
                tr.add("drums", crash(i // 8), t0, -0.25, 0.9)
            # ---------------- intro riff: bells on the chord tones
            if sec == "intro":
                arp = [root + 72 + iv for iv in ivs[:3]] + [root + 84]
                for k in range(8):
                    m = arp[[0, 1, 2, 3, 2, 1, 2, 3][k]]
                    tr.add("glock", bell_note(m, 0.6), t0 + k * beat / 2, 0.3, 0.6)
            # ---------------- chorus2 counter-melody: glock arpeggio 8ths
            if sec == "chorus2":
                arp = [root + 72 + iv for iv in ivs[:3]] + [root + 84]
                for k in range(8):
                    m = arp[[0, 2, 1, 3, 0, 2, 1, 3][k]]
                    tr.add("glock", bell_note(m, 0.5), t0 + k * beat / 2, 0.45, 0.45)
        # ---------------- melody
        if mel is not None:
            t = b0 * bar
            for bi, notes in enumerate(mel):
                tb = (b0 + bi) * bar
                acc = 0.0
                for m, d in notes:
                    if m is not None:
                        dur = d * beat * 0.92
                        tr.add("lead", lead(m + transpose, dur), tb + acc * beat, -0.1, 1.0)
                        if sec == "chorus2":  # octave-down doubling for the final chorus
                            tr.add("lead", lead(m + transpose - 12, dur), tb + acc * beat, 0.15, 0.45)
                    acc += d
        b0 += len(chords)
    gains = {"pad": 0.4, "bass": 0.55, "drums": 0.85, "hats": 0.55, "bells": 0.9, "lead": 1.1, "glock": 0.6}
    sends = {"pad": 0.3, "lead": 0.25, "glock": 0.4, "drums": 0.08, "bells": 0.15}
    return finish(tr, loop_len, sends, gains, 4.0, room=0.75)


# ============================================================ MENU: Silent Night
SN = """
G4:1.5 A4:0.5 G4:1 | E4:3 | G4:1.5 A4:0.5 G4:1 | E4:3 |
D5:2 D5:1 | B4:3 | C5:2 C5:1 | G4:3 |
A4:2 A4:1 | C5:1.5 B4:0.5 A4:1 | G4:1.5 A4:0.5 G4:1 | E4:3 |
A4:2 A4:1 | C5:1.5 B4:0.5 A4:1 | G4:1.5 A4:0.5 G4:1 | E4:3 |
D5:2 D5:1 | F5:1.5 D5:0.5 B4:1 | C5:3 | E5:3 |
C5:1.5 G4:0.5 E4:1 | G4:1.5 F4:0.5 D4:1 | C4:3 | r:3
"""
SN_CH = "C C C C G G C C F F C C F F C C G G7 C C C G7 C C".split()
SN_INTRO = "C Am F G".split()


def menu() -> np.ndarray:
    bpm = 72.0
    beat = 60.0 / bpm
    bar = 3 * beat
    transpose = 0
    chords = SN_INTRO + SN_CH
    loop_len = len(chords) * bar
    tr = Track(loop_len + 6.0)
    for i, sym in enumerate(chords):
        t0 = i * bar
        root, ivs = chord(sym)
        root += transpose
        notes = tuple(sorted(55 + ((root + iv - 55) % 12) for iv in ivs))
        tr.add("pad", pad(notes, bar, 0.8), t0, 0.0, 1.0)
        tr.add("bass", bass(36 + root % 12 if root % 12 <= 7 else 24 + root % 12, bar * 0.95, True), t0, 0.0, 1.0)
        # harp arpeggio in 8ths: R 5 8 10 12 10
        arp = [root + 48 + x for x in (0, 7, 12, 12 + ivs[1], 19, 12 + ivs[1])]
        for k, m in enumerate(arp):
            tr.add("harp", pluck(m, beat), t0 + k * beat / 2, 0.35 if k % 2 else -0.35, 0.55 if k else 0.7)
        if i % 2 == 0:
            tr.add("bells", shaker(i % 6), t0, 0.5, 2.5)
            tr.add("bells", shaker((i + 1) % 6), t0 + beat * 1.5, 0.5, 1.3)
        if i % 4 == 0:  # soft chime on phrase starts
            tr.add("chime", bell_note(root + 84, 2.5, 0.9, 3.5), t0, -0.5, 0.25)
    mel = parse(SN)
    off = len(SN_INTRO)
    for bi, notes in enumerate(mel):
        acc = 0.0
        for m, d in notes:
            if m is not None:
                tr.add("lead", music_box(m + 12 + transpose, d * beat), (off + bi) * bar + acc * beat, 0.1, 1.0)
            acc += d
    gains = {"pad": 0.35, "bass": 0.55, "harp": 0.5, "bells": 0.35, "chime": 0.6, "lead": 1.2}
    sends = {"pad": 0.4, "harp": 0.35, "lead": 0.55, "chime": 0.6, "bells": 0.4}
    return finish(tr, loop_len, sends, gains, 6.0, room=0.92, drive=1.0, peak_db=-3.0)


def main() -> None:
    which = sys.argv[1:] or ["battle", "menu"]
    if "battle" in which:
        export("music_battle", battle())
    if "menu" in which:
        export("music_menu", menu())


if __name__ == "__main__":
    main()
