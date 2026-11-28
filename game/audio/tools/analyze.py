"""Sanity-check generated audio without listening.

python3 game/audio/tools/analyze.py [--png out.png] [ids...]
Prints duration / peak / RMS / DC / clipped-sample count / loop-seam jump for every file in
game/audio/sfx and game/audio/music, and optionally draws waveform + spectrogram panels.
"""
from __future__ import annotations

import argparse
from pathlib import Path

import numpy as np
import soundfile as sf

ROOT = Path(__file__).resolve().parents[1]


def stats(path: Path) -> tuple[np.ndarray, int, str]:
    x, sr = sf.read(path, always_2d=True)
    m = x.mean(axis=1)
    pk = np.max(np.abs(x))
    rms = np.sqrt(np.mean(m ** 2))
    dc = float(np.mean(m))
    clip = int(np.sum(np.abs(x) >= 0.999))
    seam = float(np.max(np.abs(x[0] - x[-1])))
    line = (f"{path.stem:18s} {len(x)/sr:6.2f}s ch{x.shape[1]} peak {20*np.log10(pk+1e-12):6.1f} dB "
            f"rms {20*np.log10(rms+1e-12):6.1f} dB dc {dc:+.4f} clip {clip:4d} seam {seam:.3f}")
    return m, sr, line


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--png", default="")
    ap.add_argument("ids", nargs="*")
    a = ap.parse_args()
    files = sorted((ROOT / "sfx").glob("*.wav")) + sorted((ROOT / "music").glob("*.ogg"))
    total = 0
    bad = 0
    sel = []
    for f in files:
        m, sr, line = stats(f)
        total += f.stat().st_size
        flag = ""
        if abs(np.mean(m)) > 0.005 or "clip    0" not in line.replace("clip    0", "clip    0"):
            pass
        if abs(np.mean(m)) > 0.005:
            flag += " DC!"
        if int(np.sum(np.abs(m) >= 0.999)) > 0:
            flag += " CLIP!"
        bad += bool(flag)
        print(line + flag)
        if f.stem in a.ids:
            sel.append((f.stem, m, sr))
    print(f"total {total/1e6:.2f} MB, {len(files)} files, {bad} flagged")
    if a.png and sel:
        import matplotlib
        matplotlib.use("Agg")
        import matplotlib.pyplot as plt
        n = len(sel)
        fig, axs = plt.subplots(n, 2, figsize=(14, 2.2 * n), squeeze=False,
                                gridspec_kw={"width_ratios": [1, 2]})
        for i, (name, m, sr) in enumerate(sel):
            t = np.arange(len(m)) / sr
            axs[i][0].plot(t, m, lw=0.4)
            axs[i][0].set_ylim(-1, 1)
            axs[i][0].set_title(name, fontsize=9, loc="left")
            axs[i][1].specgram(m, NFFT=1024, Fs=sr, noverlap=768, cmap="magma", vmin=-120)
            axs[i][1].set_ylim(0, 12000)
        fig.tight_layout()
        fig.savefig(a.png, dpi=70)
        print("wrote", a.png)


if __name__ == "__main__":
    main()
