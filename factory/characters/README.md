# Fighter models — charkit (Blender, procedural, same format for everyone)

Every fighter is a Python spec that Blender runs headless. All fighters share **one skeleton**
(Quaternius Universal Animation Library 1, CC0, `game/fighters/core/anim/ual1.glb`), so the game plays
the same animation library (idle, jog, sprint, jump, roll, punches, spell, sword, hit, death, dance…)
on every character without retargeting. Don't change the skeleton or `charkit.py` on your own —
ask the owner (Part A) if you need a new helper.

## Setup (once)
```bash
python tools/setup.py --blender      # portable Blender 5.3.0 into tools/blender/ (Windows/Linux)
```

## Make a character
1. Copy `specs/_template.py` to `specs/<id>.py` (ids: `santa grinch tungtung rudolph frosty spiderman
   cena trump kim carney jensen`, see docs/ROSTER.md). Only edit the specs you own (docs/TASKS.md).
2. Build: `tools/blender/blender.exe -b -P factory/characters/build.py -- <id>`
3. Look at `shots/char_<id>.png` (full body) and `game/fighters/roster/<id>/portrait.png`; iterate.
4. Commit `specs/<id>.py`, `game/fighters/roster/<id>/model.glb` and `portrait.png` (+ their `.import`
   files after opening the project once), and add a row to `docs/ASSETS_DECLARATION.md`.

Examples: `specs/spiderman.py` (anime human: recoloured body, mask, ears, hat) and `specs/frosty.py`
(non-human built from parts).

## Format rules (so every model works in the game)
- Armature named `Rig` = the UAL1 skeleton, unchanged. ~1.8 m tall, feet on the ground at the origin,
  facing Blender -Y (`kit.forward`). Export: glTF binary, skins on, no animations (charkit does this).
- Anything that isn't the body must be glued to a bone with `kit.add_part(obj, bone, material)`.
- Flat colours only (materials from `kit.mat()`); the game applies the anime toon shader + outline.
  Material names starting with `eye` or `glow` render unshaded/emissive in the game.
- Keep it light: < 30k triangles per character (`segments` low on small parts).
- Real people: stylised anime caricatures (hair, outfit, colours, props) — no photo textures of faces.

## API (`kit`)
| Call | What |
|---|---|
| `kit.scale_head(f)` | bigger head (anime proportions) without changing the skeleton |
| `kit.paint_body({region: rgb})` | colour the mannequin by region: head neck chest torso hips upper_arm forearm hand thigh shin foot |
| `kit.shell(regions, rgb, offset, name)` | clothing layer over regions that deforms with the body (jacket, coat, gloves) |
| `kit.hide_body()` | non-human: remove the mannequin, build from parts |
| `kit.prim(kind, loc, scale, rot, segments, name)` | sphere / cube / cylinder / cone / torus in world space |
| `kit.limb(a, b, radius, name)` | cylinder between two points (arms, antlers, ties, bats, sticks) |
| `kit.add_part(obj, bone, material)` | glue a mesh to one bone |
| `kit.mat(name, rgb, roughness, emission)` | flat colour material |
| `kit.anime_eyes(iris, size, spacing, height)` / `kit.brows(rgb)` / `kit.mouth()` | face |
| `kit.hair_spikes(rgb, count, length, radius, style)` | anime hair: `spiky`, `swept`, `short` |
| `kit.surface_point(height_frac, side, out)` | point on the front of the head (for face parts) |
| `kit.bone_head(name)`, `kit.bone_tail(name)`, `kit.head_center()`, `kit.forward`, `kit.right` | positions |

## Put it in the game
1. Copy `game/fighters/roster/frosty/character.tres` to `game/fighters/roster/<id>/character.tres` and
   change `id`, `display_name`, the two paths, `aura_color`, stats and the `anim_*` names (any of the 46
   shared animations, list in docs/ARCHITECTURE.md). Leave `abilities` empty to get placeholder powers.
2. Play it: `bash tools/godot.sh run -- --session --character=<id> --dummy=frosty`
   (`--demo-attack` makes your fighter chase the dummy and use all 3 abilities; add `--shot=../shots/x.png`).
The game applies the anime toon shader + outline and the animations automatically.
