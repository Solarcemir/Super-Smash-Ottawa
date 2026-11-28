# city status
Done: factory/city/fetch_city.py (Overpass + AWS terrarium -> game/cities/<name>/city.json, heightmap.bin, ATTRIBUTION.md; cache in tools/downloads/city/<name>/), factory/city/fetch_textures.py (Poly Haven CC0 city textures + catalog entries), game/world/city/{city_level.tscn, city_builder.gd, city_geo.gd, city_data.gd, mesh_buf.gd, facade/road/terrain .gdshader}, looks/city_day.tres.
Usage: python -I factory/city/fetch_city.py --name X --center lat,lon --size 1200 (or --query "place"); run with --level=city --city=X. Optional --bake (city_baked.scn, 16 MB, only ~0.4 s faster; do not commit) / --rebuild; --ctest prints physics ground rays.
Level API: get_attribution(), get_city_meta() {name, center_lat, center_lon, size_m}. Contract nodes all present; Antenna on tallest roof within 150 m (+5 m).
Collision: layer 1 per 128 m tile (concave trimesh: buildings; roads+sidewalks+curbs), one HeightMapShape3D (2 m) for terrain. Curbs 15 cm. Ray test hits road ribbons (+5-13 cm over terrain) and terrain.
Numbers (Ottawa 1200 m, 1920x1080): load ~1.7 s, avg 378 fps, p99 3.6 ms, VRAM 0.5 GB, 777 draw calls. Miami Brickell 1000 m: no code change, loads ~1.5 s.
Shots: shots/city_ottawa_{a,b,c,0.1,0.5,0.8,spawn}.png, shots/city_miami_a.png, shots/city_ottawa_bench.json.
Limits: building courtyards (inner rings) are filled, flat roofs only, no collision on trees/lamps, tunnels skipped, bridges are flat ribbons, coastline ways ignored (only natural=water). Overpass public servers are often at capacity: fetch retries across 4 mirrors; cached raw JSON makes reruns instant.
Not tested: --rig=walker / car (rigs not present when I tested).

## Round 2-3 (realism, weather, night)
- Facades: ambientCG photo facades (CC0, game/assets/ambientcg, fetched by factory/city/fetch_facades.py, credits in game/cities/CREDITS.md) in Texture2DArrays; procedural interior-mapped windows remain for low buildings; storefronts, cornices, streaks. Crosswalks, stop lines, traffic lights, street trees, roof clutter. Physics suite (physics/test/city_tests.tscn) passed after round 2.
- Looks: game/looks/look_controller.gd, `LookController.attach(level)` (static; main may call it for any level that has WorldEnvironment + Sun; city does it itself). Presets golden (default), noon, overcast_wet, night_rain; `--look=<name>`, L cycles. Sets globals wetness/rain/night, sky/sun/fog/exposure, rain particles, 48 pooled OmniLights on nearest lamps (level.lamp_positions), calls level.refresh_probes().
- City: SDFGI+SSIL+SSAO, up to 49 box-projected ReflectionProbes (core +-360 m), wet.gdshaderinc (wet darkening, puddles, ripples) used by road/terrain/surface (sidewalk, roof) shaders; facade night lit windows, emissive lamp heads/traffic lenses (props.gdshader).
- Numbers (Ottawa, 1080p, night_rain, SDFGI on): avg 237 fps, p99 6.0 ms, GPU 3.3 ms, VRAM 1.77 GB. Shots: shots/city3_sheet.png, shots/city3_bench.json.
- Notes: night uses fixed exposure (auto-exposure pumps to white); drone view at night is dark away from lamps; photo facade floor lines are not phase-aligned; Image.load_from_file for textures needs res:// files present (dev run, not an exported pck).
