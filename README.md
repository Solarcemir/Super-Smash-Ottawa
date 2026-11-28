# Super Smash Santa (built on Riven)

**Now building (Christmas game jam):** a multiplayer Christmas brawler in Ottawa. Players pick a fighter
(Santa, the Grinch, Tung Tung Tung Sahur, Rudolph, Frosty, Spider-Man, John Cena, Donald Trump,
Kim Jong-un, Jensen Huang; Mark Carney guards Parliament as an NPC), host or join over LAN / join code,
super-jump across rooftops and fight players and NPC brawlers with 3 abilities each (basic, power,
ultimate) and very vibrant VFX.

| Doc | What |
|---|---|
| [docs/TASKS.md](docs/TASKS.md) | task list split between the two of us, milestones, decisions to make |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | folder structure, code contracts, controls, multiplayer model — **everyone follows it** |
| [docs/ROSTER.md](docs/ROSTER.md) | every character's 3 abilities, colours, VFX notes |
| [docs/ASSETS_DECLARATION.md](docs/ASSETS_DECLARATION.md) | jam requirement: declare every asset, pre-jam work and AI use |

Nothing of the brawler is implemented yet; the base below (Riven) is what exists today.

## The base: Riven (what exists today)
A small, photoreal 3D world seen through **real camera devices**: an analog FPV drone (VTX), a bodycam
and a dashcam, plus a clean cinematic camera. Two levels: a golden-hour **forest**, and **Ottawa**
(downtown + Parliament Hill + uOttawa) built from OpenStreetMap, with walkable/drivable physics.

Built with **Godot 4.7.2** (Forward+, Jolt physics). Target machine: RTX 4070 Laptop (8 GB VRAM, 16 GB RAM);
auto quality keeps 60+ fps.

| Forest (bodycam) | Ottawa looks (golden, blue hour, night rain) | Ottawa landmarks |
|---|---|---|
| ![forest](docs/media/forest_bodycam.jpg) | ![looks](docs/media/ottawa_looks.jpg) | ![landmarks](docs/media/ottawa_landmarks.jpg) |

## Quick start (fresh clone)
Requirements: a Vulkan GPU, Python 3.8+, ~2.5 GB free disk (repo ~0.9 GB + Godot import cache ~0.4 GB +
engine). On Windows, Git Bash is used for `tools/godot.sh`.

```bash
git clone https://github.com/Solarcemir/Super-Smash-Santa.git && cd Super-Smash-Santa
python tools/setup.py          # downloads Godot 4.7.2 (portable) into tools/godot + first import (a few min)
```
Play:
- Windows: double-click `Jugar_Ottawa.bat` (Ottawa, walker) or `Jugar_Bosque.bat` (forest, drone).
- Any OS: `bash tools/godot.sh run -- --level=city --city=ottawa --rig=walker`
- Open the editor: `tools/godot/Godot_v4.7.2-stable_win64.exe --path game -e` (Linux/macOS: the binary in `tools/godot/`).

Build an executable (optional): `python tools/setup.py --templates`, then
`bash tools/godot.sh raw --headless --export-release "Windows Desktop" ../build/Riven.exe`
(launchers in `build/*.bat`). Builds are not committed.

## Controls
| Key | Drone | Walker (bodycam) | Car (dashcam) |
|---|---|---|---|
| Click / Mouse | capture mouse / yaw | capture mouse / look | capture mouse / camera |
| W A S D | fly (tilts to accelerate) | walk | throttle, brake, steer |
| Space | climb | jump | handbrake |
| Shift | descend | sprint | — |
| E | — | interact | — |
| R | respawn after a crash | respawn | flip upright |
| P | autopilot on the bench path | autopilot | autopilot |
| Tab | switch rig: drone -> walker -> car (spawns where you are) | | |
| V | toggle the clean cinematic camera | | |
| L | cycle look: golden / blue hour / noon / overcast wet / night rain | | |
| Esc | free mouse, press again to quit | | |

## Command-line arguments (after `--`)
| Arg | Values |
|---|---|
| `--level=` | `forest` (default), `city` |
| `--city=` | `ottawa` (default for city), `miami` (old test data, not maintained) |
| `--rig=` | `drone` (default), `walker`, `car` |
| `--look=` | `golden`, `blue_hour`, `noon`, `overcast_wet`, `night_rain` (city) |
| `--profile=` | force a camera: `vtx_analog`, `vtx_lofi`, `bodycam`, `dashcam`, `cinematic`, `clean` |
| `--quality=` | `low`, `high`, `ultra` (default: auto — ultra with dynamic resolution on RTX-class GPUs, steps down to high if a level is too heavy) |
| tools | `--shot=`, `--shot-raw=`, `--cam=bench:0.4 / spawn / at:x,y,z,yaw`, `--bench=15 --out=`, `--edge-test=8` (see `game/tools/cli.gd`) |

## How it is built
```
game/                     Godot project (res://)
  core/                   main.gd (wiring, rig switching, map walls, fall rescue, quality), drone rig, quality presets
  signal/                 camera feed: 3D SubViewport -> analog_vtx.gdshader (lens, sensor, flare, grade, composite,
                          transmission) + OSD (fpv / bodycam / dashcam styles) + profiles/*.tres
  world/                  forest: terrain_gen, trail, scatter (chunked MultiMesh), grass shader, species, horizon
  world/city/             OSM city builder: buildings (photo facades, interior-mapped windows), roads, curbs,
                          lamps, collisions; landmarks/ (tag-driven roofs/colours + hand-tuned Ottawa landmarks)
  looks/                  look_controller.gd (presets, global shader uniforms wetness/rain/night), night sky, lamp pools
  physics/                layers, walker, raycast car, props, breakable street furniture, automated tests
  cities/<name>/          city.json (+ heightmap .bin), landmarks.json, ATTRIBUTION.md, optional brands/*.png
  assets/                 Poly Haven + ambientCG CC0 assets, catalog.json, CREDITS.md
  tools/cli.gd            autoload for screenshots / benchmarks / tests (active only with tool args)
factory/                  offline asset pipeline (Poly Haven fetch, Blender tree LODs, OSM city fetch, facades)
tools/                    godot.sh (serialized Godot runner), setup.py, contact_sheet.py
docs/                     AGENTS.md (contracts: layers, rigs, levels), MULTIPLAYER.md (plan), status/ (build log)
```
Key ideas:
- Every rig is seen through the device it would carry (drone=VTX, walker=bodycam, car=dashcam); V = cinematic.
- The 3D renders in a SubViewport (FSR2 upscaling, dynamic resolution on ultra); the feed shader adds the
  camera's optics and colour science. Realism comes from light + camera, not polygon counts.
- Cities are generated at load from `city.json` with fixed seeds, so every machine builds the same city.
- Map edges have invisible walls (physics layer 9) and a fall rescue; see `core/main.gd`.

## Tests
```bash
bash tools/godot.sh run res://physics/test/physics_playground.tscn --resolution 960x540 -- --timeout=180
bash tools/godot.sh run res://physics/test/city_tests.tscn --resolution 960x540 -- --city=ottawa
bash tools/godot.sh run --resolution 960x540 -- --level=city --city=ottawa --rig=walker --edge-test=8
bash tools/godot.sh run --resolution 1920x1080 -- --level=city --city=ottawa --bench=15 --out=../shots/bench.json
```
Results go to `shots/` (git-ignored).

## Data, assets and licences
- 3D assets and textures: Poly Haven and ambientCG, **CC0** (`game/assets/CREDITS.md`, `game/cities/CREDITS.md`).
- City data: © OpenStreetMap contributors, **ODbL** (credit shown in game); terrain: AWS Terrain Tiles.
  `city.json` files are derived from OSM and stay under ODbL.
- Brand names on Ottawa buildings are text only; no logo artwork is included. Optional local logos go in
  `game/cities/ottawa/brands/<slug>.png` (see `game/cities/README.md`) — don't commit trademarked logos.
- Re-fetch a city: `python -I factory/city/fetch_city.py --name ottawa --center 45.4235,-75.6937 --size 2000`.

## Status and next steps
- Working: forest + Ottawa, 3 rigs, 6 camera profiles, 5 looks, physics with tests, breakable street furniture.
- Known issues: some golden-hour views are backlit so facades look darker than reality; small Shopify sign.
- Next: game UI (in progress by the team), then multiplayer — read `docs/MULTIPLAYER.md` first.
