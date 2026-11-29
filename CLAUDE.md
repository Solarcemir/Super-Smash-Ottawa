# CLAUDE.md — context for AI assistants working on Super Smash Ottawa (built on Riven)

Read `README.md` first. This file is the short list of rules and facts that save you from
re-discovering the project.

## Current goal: Christmas game jam — "Super Smash Ottawa"
A multiplayer (LAN / join code) Christmas brawler in Ottawa: character select, 11 fighters with 3
abilities each (basic / power / ultimate, cooldowns), super jumps across rooftops, NPC brawlers that
fight each other, Mark Carney NPC at Parliament, vibrant VFX, third-person action camera.
**Before writing code, read in this order:** `docs/TASKS.md` (find your task and its owned folders),
`docs/ARCHITECTURE.md` (contracts you must implement exactly, folder structure, controls, netcode
model), `docs/ROSTER.md` (character designs). Two people work in parallel, each with Claude:
- Stay inside the folders your task owns; shared files (`project.godot`, autoloads, ARCHITECTURE) only
  via the task that owns them. Branch `<name>/<task-id>-...`, small PRs into `main`.
- **Jam rules:** every asset and AI-generated item must be declared in `docs/ASSETS_DECLARATION.md`
  in the same PR (code written with Claude counts as AI-generated). Only CC0/own/declared sources.
  Public figures = stylised satirical caricatures, no gore; keep the flashing-lights/violence warning.
- **Changed any `@rpc` (added/removed/renamed or new params)? Bump `Net.PROTOCOL` in `net/net.gd`** — peers
  with another protocol are refused with a clear message. UPnP stays opt-in (`--upnp`); validate anything a
  peer sends on the host (see `Net._register`, `Fighter._request_cast`).
- Fighters are driven only through `set_virtual_input(dict)` (players, NPC AI and tests alike);
  host applies damage; each peer owns its own fighter's movement (see ARCHITECTURE "Multiplayer model").

## Task split — who does what (details and acceptance tests in docs/TASKS.md)
Ask your human which part you are on if it isn't obvious. Never edit the other part's folders.

| | **Part A — Luis** | **Part B — teammate** |
|---|---|---|
| Owns folders | `fighters/core/`, `net/`, `modes/`, `world/christmas/`, `looks/`, `world/city/*.gdshader*`, `project.godot`, `docs/ARCHITECTURE.md`, `factory/characters/{charkit,build}.py`, `roster/{grinch,rudolph,frosty,spiderman,carney}/` + their `specs/<id>.py` | `ui/`, `vfx/`, `npc/`, `audio/`, `roster/dummy/`, `roster/{santa,tungtung,cena,trump,kim,jensen}/` + their `specs/<id>.py` |
| Character models + abilities | Grinch, Rudolph, Frosty, Spider-Elf, Carney: models ✓ + 3 abilities each with VFX ✓ (v1) | **Santa, Tung Tung Tung Sahur, John Cena, Donald Trump, Kim Jong-un, Jensen Huang**: models ✓ + 3 abilities each ✓ (v1, built by A's Claude while B was offline; B owns them — tune freely). Charkit: `factory/characters/README.md`; place faces with `kit.head_box()` heights (eyes ~1.35, mouth ~0.75) and `kit.hair_cap()`; test with `roster_tests.tscn -- --only=<id>` |
| M0 | T0.1 contracts + input map + session scene; T0.3 Net (host/join, UPnP, join code, spawn + sync) | T0.2 UI flow (boot warning, menu, lobby, character select, results) with a stub Net; T0.4 dummy fighter + first shared VFX |
| M1 | T1.1 combat core (casts, cooldowns, percent/knockback, KO/respawn, hitstop); T1.2 action camera; T1.4 rig + animation library + anime toon shader | T1.3 HUD; T1.5 Santa + Tung Tung Tung Sahur |
| M2 | T2.4 Christmas + snow Ottawa; T2.1 roster part A | T2.2 roster part B; T2.3 NPC AI + Carney at Parliament; T2.5 audio |
| M3 | T3.1 performance + netcode; T3.4 Windows build + submission | T3.2 menus polish + settings |

Hand-offs: B starts T0.2 right away against the `Net` API in ARCHITECTURE (stub it locally if T0.3
isn't merged yet); T0.4 needs T0.1's class stubs on `main` (pull first). Need something in the other
part's folders? Ask in the PR / to your human instead of editing it.

## What exists today (the Riven base)
Godot **4.7.2** (Forward+, Jolt): a photoreal small world seen through camera devices (FPV drone VTX,
bodycam, dashcam, cinematic). Levels: `forest` and `city` (Ottawa from OpenStreetMap). The jam game uses
**Ottawa only**; the forest and the old drone/walker/car sandbox (`res://core/main.tscn`) stay as they are.
Miami data is an old test; don't spend effort on other cities.

## Setup and running
- First time: `python tools/setup.py` (portable Godot into `tools/godot/`, first import).
- **Always run Godot through `bash tools/godot.sh`** (`import` | `run [scene] [flags] -- [args]` | `raw [flags]`).
  It serializes runs with a lock (one GPU, shared import cache in `game/.godot`). Never run two at once.
- Verify visually with the Cli autoload: `bash tools/godot.sh run --resolution 1920x1080 -- --level=city
  --city=ottawa --rig=walker --cam=spawn --shot=../shots/x.png`, then open the PNG. Other tool args:
  `--cam=bench:0.4|spawn|at:x,y,z,yaw`, `--bench=15 --out=../shots/b.json`, `--edge-test=8`, `--look=`,
  `--profile=`, `--quality=`. Tool args only exist in tool mode; plain game args never auto-quit.
- Contact sheets: `python -I tools/contact_sheet.py shots/sheet.png --width 640 a.png b.png`.
- Tests (must stay green): physics playground, Ottawa city tests, edge test — commands in README — plus
  the fighter contracts: `bash tools/godot.sh run res://fighters/core/test/core_tests.tscn --resolution 960x540`
  (9 checks: jump, air jump, glide, dash, step-up, cast→hit, cooldown, KO, Spider-Elf web swing).
  Roster: `bash tools/godot.sh run res://fighters/core/test/roster_tests.tscn --resolution 960x540` (48 checks:
  every character loads and each of its 3 abilities lands on a target; `-- --only=<id> --slot=<n> --shot-cam`
  plus Cli `--wait=<frames> --shot=../shots/x.png` frames one cast for a screenshot).
- Play the brawler without the UI: `bash tools/godot.sh run -- --session --character=santa` (`--npcs=<n>` NPC
  brawlers, default 4, plus Carney at Parliament unless `--no-carney`; `--match-time=<s>`, default 300).
  Two instances (multiplayer) — run the binary directly (the lock allows one): host
  `tools/godot/Godot_v4.7.2-stable_win64_console.exe --path game -- --host --no-upnp --demo-move --net-report`,
  client `... --path game -- --join=127.0.0.1 --no-upnp --character=tungtung --net-report`.
- Writing abilities: read ARCHITECTURE "Ability toolkit" (Fx, Projectile, Hitbox.area, statuses,
  force_move) and copy a finished character, e.g. `roster/frosty/frosty_fx.gd` + its `character.tres`.
  Minimal pattern: `fighters/core/test/test_punch.gd` (extends AbilityEffect,
  `super.start(...)`, then visuals + `make_hitbox(...)`), make a scene with it as root, and point the
  AbilityDef's `effect_scene` at it inside the character's `character.tres`.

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
