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
| UI screens (`game/ui/`: boot warning, main menu, lobby, character select, results, character cards, UiKit theme), menu backdrop shader (`ui/backdrop.gdshader`), Net stub + UI flow test (`ui/dev/`) | Original (jam) + AI-generated code | Written with Claude (Anthropic); procedural visuals only, no external textures or fonts (system font) |

Characters based on public figures are satirical caricatures; characters owned by others (if kept) are
fan parodies and declared here with their owners.
