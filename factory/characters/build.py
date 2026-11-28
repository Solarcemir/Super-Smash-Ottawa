"""Build one fighter model with Blender (headless).

    tools/blender/blender.exe -b -P factory/characters/build.py -- <id>

Runs factory/characters/specs/<id>.py (function build(kit)) on top of the shared skeleton and writes
game/fighters/roster/<id>/model.glb + portrait.png, plus a full-body preview in shots/char_<id>.png.
"""
import importlib.util
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import charkit  # noqa: E402


def main() -> None:
    char_id = sys.argv[sys.argv.index("--") + 1]
    spec_path = os.path.join(HERE, "specs", f"{char_id}.py")
    spec = importlib.util.spec_from_file_location(f"spec_{char_id}", spec_path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    kit = charkit.Kit(char_id)
    mod.build(kit)
    path = kit.export()
    shots = os.path.join(charkit.ROOT, "shots")
    os.makedirs(shots, exist_ok=True)
    kit.render_preview(os.path.join(shots, f"char_{char_id}.png"))
    print(f"[charkit] built {char_id}: {path}")


main()
