> Original multi-agent build contract (Nov 2026). Start with `CLAUDE.md` and `README.md`; this file keeps the detailed contracts.

# Riven — agent contract (Phase 0)

Read this whole file before you start. Keep your own work inside the folders you own.

## Goal
A small, theme-agnostic 3D world in **Godot 4.7.2 (Forward+)** that looks photoreal *through an analog camera feed*
(first look: FPV drone analog VTX). Target scene for Phase 0: **golden-hour pine/fir forest with a dirt trail,
dry golden grass, ferns, mossy rocks, low warm sun behind trees, god rays through volumetric fog.**
Composition reference (internal only, never copy it into `game/`): `docs/reference/ref_forest.png`.

"Hyper-real but hyper-optimized": realism comes from light, fog, exposure, lens and sensor imperfections,
not from polygon counts. The 3D renders at a low internal resolution (default 960x540) inside a SubViewport;
the analog shader upscales it to the window.

## Hardware and budgets (Lenovo Legion laptop)
RTX 4070 Laptop **8 GB VRAM**, **16 GB RAM**, i9-13900HX. Budgets for the whole game:
- 60+ fps at 960x540 internal resolution (target GPU time for the 3D SubViewport <= 9 ms; feed shader <= 1 ms at 1080p)
- VRAM <= 4 GB, game RAM <= 4 GB
- Downloaded assets <= 3 GB for Phase 0. Textures: 2K for terrain layers and hero assets, 1K for everything else.

## Layout and ownership
```
Riven/
  docs/AGENTS.md            this contract (orchestrator)
  docs/status/<agent>.md    each agent's short status file (you own yours)
  docs/reference/           reference images (read-only)
  tools/godot.sh            the ONLY way to run Godot (serializes runs; see below)
  factory/                  asset pipeline scripts            -> owner: assets
  shots/                    screenshots + bench json (anyone writes, prefix files with your agent name)
  game/                     the Godot project (res://)
    project.godot           orchestrator only (ask in your status file if you need a setting)
    tools/cli.gd            orchestrator (autoload "Cli": shots, camera placement, bench)
    core/                   orchestrator: main.tscn/main.gd, drone_rig.tscn/drone_rig.gd
    assets/ph/              downloaded Poly Haven assets      -> owner: assets
    assets/catalog.json     asset catalog                     -> owner: assets
    world/                  terrain, scatter, level scene     -> owner: world
    looks/                  lighting/look presets             -> owner: world
    signal/                 analog feed, OSD, signal model    -> owner: signal
```
Never edit files outside what you own. If you need something from another owner, write it under
"Requests" in your status file; the orchestrator reads status files.

## Running Godot
Always use `tools/godot.sh` (it waits for a lock; never run the Godot exe directly; never run two at once):
```
tools/godot.sh import
tools/godot.sh run res://world/forest_level.tscn --resolution 960x540 -- --cam=bench:0.3 --shot=../shots/world_a.png
tools/godot.sh run -- --cam=bench:0.3 --shot=../shots/main_a.png --shot-raw=../shots/main_a_raw.png
tools/godot.sh run res://world/forest_level.tscn --resolution 960x540 -- --bench=15 --out=../shots/world_bench.json
```
Cli args (after `--`): `--shot`, `--shot-raw`, `--wait=<frames, default 150>`, `--cam=bench:<0..1>|spawn`,
`--signal=<0..1>`, `--bench=<seconds> --out=<json>`, `--timeout=<s>`. Read `game/tools/cli.gd` for details.
Look at your own screenshots (they are PNG files you can open) and judge them against the reference.
Keep runs short; release the GPU for others.

## Contracts between parts

### Level (owner: world) — `res://world/forest_level.tscn`
Root `Node3D` named `ForestLevel`. Must contain:
- `WorldEnvironment` (Environment + CameraAttributesPractical), `DirectionalLight3D` named `Sun`
- terrain with collision (StaticBody3D + HeightMapShape3D is cheapest), world size about 256 x 256 m
- `Marker3D` `SpawnPoint` (on the trail, ~2 m above ground, facing along the trail toward the sun)
- `Marker3D` `Antenna` (signal origin, near the spawn, a few meters up)
- `Path3D` `BenchPath` in group `bench_path`: follows the trail 1.5–4 m above ground, smooth, 150–300 m long
- `Camera3D` `DebugCamera` (current = true) so the level can be run and screenshotted on its own.
  The orchestrator's main scene deletes it.
Lighting looks live in `res://looks/` (Environment + CameraAttributes resources), e.g. `golden_hour_forest.tres`.
The level must work inside a SubViewport with `own_world_3d = true` (no autoload/global lighting tricks).

### Feed (owner: signal) — `res://signal/feed.tscn`
Root `Control` named `Feed` (full rect), in group `feed`, script `res://signal/feed.gd`. Must provide:
- a `SubViewport` (group `feed_viewport`, `own_world_3d = true`, default size 960x540) that hosts the 3D world
- `func get_world_root() -> Node` — the node where main adds the level and the rig
- `var forced_signal: float = -1.0` — when >= 0, overrides the computed signal quality (0 = lost, 1 = perfect)
- `func set_tracking(rig: Node3D, antenna: Node3D) -> void` — the signal model uses distance and obstruction
  (physics raycasts against terrain/trees) between them
- the analog post-process (shader on a full-rect TextureRect showing the SubViewport) and an OSD that is drawn
  *inside* the SubViewport (so it degrades with the signal, like a real analog OSD). OSD reads
  `rig.get_telemetry() -> Dictionary` with keys `alt_m`, `speed_ms`, `throttle`, `flight_time_s`, `battery_v`.
- profiles as Resources under `res://signal/profiles/` (at least `vtx_analog.tres` and `clean.tres`);
  a profile may set the camera FOV and exposure behavior of the current Camera3D in the SubViewport.

### Rig (owner: orchestrator) — `res://core/drone_rig.tscn`
Node in group `rig`, has a `Camera3D`. Methods: `place_on_path(path: Path3D, t: float)`,
`start_autopilot(path: Path3D)`, `get_telemetry() -> Dictionary`.

### Asset catalog (owner: assets) — `res://assets/catalog.json`
```json
{ "generated": "<iso time>", "assets": [
  { "id": "pine_tree_01", "kind": "model", "role": "tree_large",
    "path": "res://assets/ph/models/pine_tree_01/pine_tree_01_1k.gltf",
    "dimensions_m": [x, y, z], "polycount": 12345, "license": "CC0", "source": "https://polyhaven.com/a/pine_tree_01" },
  { "id": "rocky_trail", "kind": "texture", "role": "ground_trail",
    "maps": { "albedo": "res://...", "normal": "res://...", "orm": "res://...", "height": "res://..." }, ... },
  { "id": "...", "kind": "hdri", "role": "sky", "path": "res://assets/ph/hdri/<id>_2k.hdr", ... }
]}
```
Roles: `tree_large, tree_small, sapling, bush, grass, fern, ground_cover, deadwood, rock_large, rock_small,
ground_forest, ground_trail, ground_grass, ground_rock, sky`. Normal maps must be OpenGL convention (Godot).
`orm` = Poly Haven "arm" map (R=AO, G=roughness, B=metal), which matches Godot's ORM layout.

## Phase 1 — physics kit + real-city levels (added after Phase 0)
Goal: a reusable "blueprint" so that on hackathon day we can load a **real city** (Ottawa, Miami,
Washington, ... from OpenStreetMap) and walk, drive or fly through it with solid collisions and physics,
seen through the feed. It must work for any city without hand-tuning.

### Ownership changes
- `game/core/drone_rig.*` -> owner: **physics** (keep its public API). `game/core/main.*` stays orchestrator.
- `game/physics/` -> owner: physics.  `factory/city/`, `game/world/city/`, `game/cities/`, `game/looks/city_*` -> owner: city.

### Physics layers (project.godot names them; use these numbers everywhere)
| layer | name | who is on it |
|---|---|---|
| 1 | world_static | terrain, buildings, roads, curbs, static props |
| 2 | world_dynamic | RigidBody3D props (cones, bins, crates) |
| 3 | player | the active rig (drone, walker) |
| 4 | vehicle | cars |
| 5 | npc | pedestrians / AI cars (later) |
| 6 | trigger | Area3D checkpoints, pickups |
| 7 | projectile | (later) |
| 8 | signal_only | blocks the VTX signal raycasts but nothing else (e.g. tree canopies) |
| 9 | boundary | invisible map walls built by main.gd at the terrain edge (walker + car collide; drone uses a geofence) |
main.gd also rescues any rig that falls below the terrain (teleport to the last good spot), and puts the
drone's signal origin (PilotAntenna) where the drone takes off, not on the level's Antenna.
Signal raycasts use mask world_static | signal_only. Physics runs at 60 Hz with **physics interpolation on**:
move bodies in `_physics_process`, and call `reset_physics_interpolation()` after any teleport.

### Rig contract (all rigs: drone, walker, car)
Group `rig`; `handle_input(event) -> bool` (main forwards input; rigs live in a SubViewport that gets
no events — Input.* polling works normally); `place_on_path(path: Path3D, t: float)`;
`start_autopilot(path: Path3D)`; `get_telemetry() -> Dictionary` (keys: alt_m, speed_ms, throttle,
flight_time_s, battery_v, plus optional `crashed: bool`, `warning: String`); has a current Camera3D.
Scenes: `res://core/drone_rig.tscn`, `res://physics/walker/walker_rig.tscn`, `res://physics/vehicle/car_rig.tscn`.
Input actions in project.godot: move_forward/back/left/right (WASD), move_up/move_down (Space/Shift),
jump (Space), sprint (Shift), handbrake (Space), interact (E), reset_rig (R), switch_rig (Tab, main
handles it), toggle_autopilot (P).

### Level contract additions
Any level (forest or city): WorldEnvironment, Sun, SpawnPoint, Antenna, BenchPath (group bench_path),
DebugCamera, and all walkable/drivable surfaces with collision on layer 1. Main picks the level with
`--level=forest|city` and the rig with `--rig=drone|walker|car`; the city level reads `--city=<name>`.

## Status files
Update `docs/status/<agent>.md` when you finish a milestone (5–15 lines): Done / Screenshots / Numbers /
Next / Requests / Problems. Keep it short and factual. Paths, not pasted content.

## Code style
GDScript 2 with static types. Small files. Comment the *why*. No editor plugins or addons from the internet.
Only the assets agent downloads anything, and only from polyhaven.com (User-Agent `RivenAssetFactory/0.1`).
