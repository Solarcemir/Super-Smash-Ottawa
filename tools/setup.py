"""One-time setup for a fresh clone of Riven.

Downloads the exact engine version the project uses (Godot 4.7.2, portable, into tools/godot/),
then runs the first asset import (a few minutes; Godot builds its cache in game/.godot/).

Usage, from the repo root:
    python tools/setup.py              # Godot editor + first import
    python tools/setup.py --templates  # also export templates (needed to build an executable)

Re-running is safe: finished steps are skipped. Nothing is installed system-wide on Windows/Linux
(Godot runs in self-contained mode; its settings live in tools/godot/editor_data/).
"""
import argparse
import os
import platform
import stat
import subprocess
import sys
import urllib.request
import zipfile
from pathlib import Path

VERSION = "4.7.2"
TAG = f"{VERSION}-stable"
BASE = f"https://github.com/godotengine/godot/releases/download/{TAG}/"
ROOT = Path(__file__).resolve().parent.parent
GODOT_DIR = ROOT / "tools" / "godot"
DL_DIR = ROOT / "tools" / "downloads"
UA = {"User-Agent": "RivenSetup/1.0"}


def platform_info() -> dict:
    system = platform.system()
    if system == "Windows":
        return {"zip": f"Godot_v{TAG}_win64.exe.zip", "bin": f"Godot_v{TAG}_win64_console.exe",
                "templates": ("windows_release_x86_64", "windows_debug_x86_64"), "self_contained": True}
    if system == "Darwin":
        return {"zip": f"Godot_v{TAG}_macos.universal.zip", "bin": "Godot.app/Contents/MacOS/Godot",
                "templates": ("macos.zip",), "self_contained": False}
    return {"zip": f"Godot_v{TAG}_linux.x86_64.zip", "bin": f"Godot_v{TAG}_linux.x86_64",
            "templates": ("linux_release.x86_64", "linux_debug.x86_64"), "self_contained": True}


def download(name: str) -> Path:
    DL_DIR.mkdir(parents=True, exist_ok=True)
    out = DL_DIR / name
    if out.exists() and out.stat().st_size > 0:
        print(f"  already downloaded: {name}")
        return out
    url = BASE + name
    print(f"  downloading {url}")
    tmp = out.with_suffix(out.suffix + ".part")
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=60) as r, open(tmp, "wb") as f:
        total = int(r.headers.get("Content-Length") or 0)
        done, step = 0, 0
        while chunk := r.read(1 << 20):
            f.write(chunk)
            done += len(chunk)
            if total and done * 10 // total > step:
                step = done * 10 // total
                print(f"    {step * 10}%")
    tmp.replace(out)
    return out


def install_godot(info: dict) -> Path:
    binary = GODOT_DIR / info["bin"]
    if binary.exists():
        print(f"Godot {VERSION} already installed: {binary}")
        return binary
    print(f"Installing Godot {VERSION} into {GODOT_DIR}")
    archive = download(info["zip"])
    GODOT_DIR.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(archive) as z:
        z.extractall(GODOT_DIR)
    if info["self_contained"]:
        (GODOT_DIR / "._sc_").touch()  # self-contained mode: settings/templates stay in tools/godot
    if platform.system() != "Windows":
        binary.chmod(binary.stat().st_mode | stat.S_IEXEC)
    return binary


def templates_dir(info: dict) -> Path:
    if info["self_contained"]:
        return GODOT_DIR / "editor_data" / "export_templates" / f"{VERSION}.stable"
    return Path.home() / "Library" / "Application Support" / "Godot" / "export_templates" / f"{VERSION}.stable"


def install_templates(info: dict) -> None:
    dest = templates_dir(info)
    if (dest / "version.txt").exists():
        print(f"Export templates already installed: {dest}")
        return
    print("Installing export templates (only the ones for this OS)")
    archive = download(f"Godot_v{TAG}_export_templates.tpz")
    dest.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(archive) as z:
        for member in z.namelist():
            name = member.split("/", 1)[-1]
            if name == "version.txt" or any(name.startswith(t) for t in info["templates"]):
                (dest / name).write_bytes(z.read(member))
    print(f"  templates in {dest}")


BLENDER_VERSION = "5.3.0"
BLENDER_DIR = ROOT / "tools" / "blender"


def install_blender() -> None:
    """Portable Blender 5.3.0 into tools/blender/ (used by factory/characters to build fighter models)."""
    system = platform.system()
    exe = BLENDER_DIR / ("blender.exe" if system == "Windows" else "blender")
    if exe.exists():
        print(f"Blender already installed: {exe}")
        return
    base = f"https://download.blender.org/release/Blender{BLENDER_VERSION.rsplit('.', 1)[0]}/"
    if system == "Windows":
        name = f"blender-{BLENDER_VERSION}-windows-x64.zip"
    elif system == "Linux":
        name = f"blender-{BLENDER_VERSION}-linux-x64.tar.xz"
    else:
        print(f"macOS: install Blender {BLENDER_VERSION} from {base} and run it as "
              "/Applications/Blender.app/Contents/MacOS/Blender (see factory/characters/README.md)")
        return
    print(f"Installing Blender {BLENDER_VERSION} into {BLENDER_DIR}")
    DL_DIR.mkdir(parents=True, exist_ok=True)
    archive = DL_DIR / name
    if not archive.exists():
        print(f"  downloading {base + name}")
        with urllib.request.urlopen(urllib.request.Request(base + name, headers=UA), timeout=60) as r, open(archive, "wb") as f:
            while chunk := r.read(1 << 20):
                f.write(chunk)
    extract_to = DL_DIR / "blender_extract"
    if name.endswith(".zip"):
        with zipfile.ZipFile(archive) as z:
            z.extractall(extract_to)
    else:
        import tarfile
        with tarfile.open(archive) as t:
            t.extractall(extract_to)
    inner = next(p for p in extract_to.iterdir() if p.is_dir())
    inner.rename(BLENDER_DIR)
    print(f"  Blender ready: {exe}")


def first_import(binary: Path) -> None:
    print("First import of the project (a few minutes the first time)...")
    result = subprocess.run([str(binary), "--headless", "--path", str(ROOT / "game"), "--import"],
                            capture_output=True, text=True, errors="replace")
    errors = [l for l in (result.stdout + result.stderr).splitlines() if "ERROR" in l]
    print(f"  import finished (exit {result.returncode}, {len(errors)} error lines)")
    for line in errors[:10]:
        print("   ", line)


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--templates", action="store_true", help="also install export templates")
    ap.add_argument("--skip-import", action="store_true", help="don't run the first import")
    ap.add_argument("--blender", action="store_true", help="also install Blender 5.3.0 (to build fighter models)")
    args = ap.parse_args()
    if sys.version_info < (3, 8):
        sys.exit("Python 3.8+ required")
    info = platform_info()
    binary = install_godot(info)
    if args.templates:
        install_templates(info)
    if args.blender:
        install_blender()
    if not args.skip_import:
        first_import(binary)
    print("\nDone. Play:  bash tools/godot.sh run -- --level=city --city=ottawa --rig=walker")
    if platform.system() == "Windows":
        print("      or double-click Jugar_Ottawa.bat / Jugar_Bosque.bat")


if __name__ == "__main__":
    main()
