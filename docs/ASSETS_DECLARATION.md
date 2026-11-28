# Asset and code declaration (jam requirement)

The jam rules require declaring **every** non-original asset, including code, tutorials, assets made by
team members **before** the jam, and anything **AI-generated**. Update this file in every PR that adds
or changes an asset. Categories: **Original (jam)** / **Pre-jam (team)** / **Third-party** / **AI-generated**.

## Engine and tools
| Item | Category | Source / licence |
|---|---|---|
| Godot Engine 4.7.2 | Third-party | godotengine.org, MIT |
| Jolt Physics (in Godot) | Third-party | MIT |
| Blender 5.3 (used to process tree LODs) | Third-party tool | GPL (tool only) |

## Pre-jam work by the team (built Nov 25–28, 2026, before the jam) — must be declared
| Item | Category | Notes |
|---|---|---|
| Ottawa/OSM city generator (`game/world/city/`, `factory/city/`) | Pre-jam (team) + AI-generated code | written with Claude (Anthropic) |
| Forest level (`game/world/*.gd`, shaders) | Pre-jam (team) + AI-generated code | written with Claude |
| Camera feed / OSD / lens + grading shader (`game/signal/`) | Pre-jam (team) + AI-generated code | written with Claude |
| Physics kit, rigs, breakables, tests (`game/physics/`, `game/core/`) | Pre-jam (team) + AI-generated code | written with Claude |
| Looks / weather / night lighting (`game/looks/`) | Pre-jam (team) + AI-generated code | written with Claude |
| Tools (`tools/`, `game/tools/cli.gd`) | Pre-jam (team) + AI-generated code | written with Claude |

## Third-party assets
| Item | Category | Source / licence |
|---|---|---|
| 3D models, textures, HDRIs in `game/assets/ph/` | Third-party | Poly Haven, CC0 (list: `game/assets/CREDITS.md`) |
| Facade / city textures in `game/assets/ambientcg/` | Third-party | ambientCG, CC0 (list: `game/cities/CREDITS.md`) |
| Map data (`game/cities/*/city.json`) | Third-party | © OpenStreetMap contributors, ODbL |
| Terrain heights | Third-party | AWS Terrain Tiles (Mapzen; SRTM/USGS/other open sources) |

## Jam-period assets (add rows as you go)
| Item | Category | Source / licence / tool |
|---|---|---|
| | | |
| Audio code: `game/audio/sfx.gd`, `music.gd`, `bank.gd`, `default_bus_layout.tres`, `dev/audio_test.gd` | Original (jam) + AI-generated code | written with Claude (Anthropic) |
| Audio generators `game/audio/tools/` (`synth.py`, `gen_sfx.py`, `gen_music.py`, `analyze.py`) | Original (jam) + AI-generated code | written with Claude (Anthropic); numpy/scipy/soundfile (BSD), ffmpeg/libvorbis used as tools |
| 67 sound effects `game/audio/sfx/*.wav` (UI, hits, movement, KO, explosions, elements, per-character stingers incl. synthesized "ho ho ho", crowd cheer, original trumpet sting) | Original (jam) + AI-generated (procedural) | synthesized from scratch by `gen_sfx.py` (no samples, no third-party audio) |
| Battle music `game/audio/music/music_battle.ogg` | Original (jam) arrangement + AI-generated (procedural) | melody "Jingle Bells" by James Lord Pierpont (1857), **public domain**; arrangement + synthesis by `gen_music.py` |
| Menu music `game/audio/music/music_menu.ogg` | Original (jam) arrangement + AI-generated (procedural) | melody "Silent Night" by Franz Xaver Gruber (1818), **public domain**; arrangement + synthesis by `gen_music.py` |

Characters based on public figures are satirical caricatures; characters owned by others (if kept) are
fan parodies and declared here with their owners.
