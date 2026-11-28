# CLAUDE.md — context for AI assistants working on Riven

Read `README.md` first (what the game is, controls, layout). This file is the short list of rules and
facts that save you from re-discovering the project.

## What this is
Godot **4.7.2** (Forward+, Jolt) game: a photoreal small world seen through camera devices (FPV drone VTX,
bodycam, dashcam, cinematic). Levels: `forest` and `city` (Ottawa from OpenStreetMap). Team focus:
**Ottawa + forest only** (Miami data is an old test; don't spend effort on other cities). The team is
building the **UI** now; **multiplayer** comes later (`docs/MULTIPLAYER.md`) — don't implement it unasked,
but don't make it harder (keep rigs input-driven via `set_virtual_input`, keep world generation deterministic).

## Setup and running
- First time: `python tools/setup.py` (portable Godot into `tools/godot/`, first import).
- **Always run Godot through `bash tools/godot.sh`** (`import` | `run [scene] [flags] -- [args]` | `raw [flags]`).
  It serializes runs with a lock (one GPU, shared import cache in `game/.godot`). Never run two at once.
- Verify visually with the Cli autoload: `bash tools/godot.sh run --resolution 1920x1080 -- --level=city
  --city=ottawa --rig=walker --cam=spawn --shot=../shots/x.png`, then open the PNG. Other tool args:
  `--cam=bench:0.4|spawn|at:x,y,z,yaw`, `--bench=15 --out=../shots/b.json`, `--edge-test=8`, `--look=`,
  `--profile=`, `--quality=`. Tool args only exist in tool mode; plain game args never auto-quit.
- Contact sheets: `python -I tools/contact_sheet.py shots/sheet.png --width 640 a.png b.png`.
- Tests (must stay green): physics playground, Ottawa city tests, edge test — commands in README.

## Code rules
- GDScript with **static types**. Variant-inference warnings are treated as **errors** here: write
  `var x: Variant = dict.get(...)` / explicit types, or the script fails to parse.
- After a teleport, call `reset_physics_interpolation()` (physics interpolation is on; physics at 60 Hz).
- `project.godot` holds input actions, physics layer names and global shader uniforms
  (`wetness`, `rain`, `night`); keep them in sync with `docs/AGENTS.md`.
- Don't commit: `game/.godot/`, `build/` binaries, `shots/`, `tools/godot|blender|downloads/`, secrets,
  copyrighted reference images (`docs/reference/`), trademarked logos (`game/cities/*/brands/`).
- Assets must be CC0 (Poly Haven, ambientCG) or our own; credit them in the CREDITS files.

## Architecture facts
- `core/main.gd` wires everything: Feed (camera layer) hosts the level + the active rig; Tab cycles rigs;
  V toggles cinematic; builds invisible map walls (layer 9) from the terrain HeightMapShape3D; rescues a rig
  that falls below the terrain; applies `core/quality.gd` (auto ultra on RTX + dynamic resolution).
- `signal/feed.gd`: 3D SubViewport (FSR2) + `analog_vtx.gdshader` + OSD in its own SubViewport (overlaid
  after the lens). Profiles in `signal/profiles/*.tres` (`uses_signal=false` everywhere now: no signal loss).
- Rig contract (drone `core/drone_rig.*`, walker `physics/walker/`, car `physics/vehicle/`): group `rig`,
  `handle_input`, `place_on_path`, `start_autopilot`, `get_telemetry`, `set_virtual_input`, `reset_rig`.
- Level contract: WorldEnvironment, `Sun`, `SpawnPoint`, `Antenna`, `BenchPath` (group `bench_path`),
  `DebugCamera`; collisions on layer 1. City level also has `get_attribution()` and `get_city_meta()`.
- Physics layers: 1 world_static, 2 world_dynamic, 3 player, 4 vehicle, 5 npc, 6 trigger, 7 projectile,
  8 signal_only, 9 boundary.
- City: `factory/city/fetch_city.py` -> `game/cities/<name>/city.json` -> `world/city/city_builder.gd`
  (chunked meshes, trimesh collisions, 15 cm curbs, breakable lamps/traffic lights/trees, sidewalk props);
  identity from OSM tags + `game/cities/ottawa/landmarks.json` (`world/city/landmarks/`).
- Looks: `looks/look_controller.gd` presets, L cycles. Facade shader override hook: vertex `COLOR.a`
  (see `docs/status/lookdev.md`).
- History and decisions per area: `docs/status/*.md` (factory, world, signal, physics, city, lookdev,
  landmarks, orchestrator).

## Performance budget
60+ fps at 1080p on an RTX 4070 Laptop (measured: Ottawa ~96–118 fps ultra, forest ~65 fps auto→high).
Check with `--bench` before and after visual changes.
