# lookdev status
- Golden: PhysicalSky, sun 9 deg, warm (1,.8,.58) x4.2, fixed exposure .95 (no auto-EV), contrast 1.15, thin volumetric fog; long shadows, cool fill. Shot look4_w_golden.png. Honest take: reads like a golden-hour street but flat on materials (no sun-lit facade sparkle, empty street, sky haze a bit brown).
- Night windows: facade.gdshader room_light(): clusters of 2-4 windows x 1 floor, per-building 6-46% lit, warm/LED/cool TV + curtain variety; fades to room_avg() by fwidth so no aliasing (photo, glass photo, tower, procedural).
- Lamp pools: looks/lamp_pool.gdshader (depth-reading box MultiMesh, layer 2, additive, fades near camera where the 48 real OmniLights are) + looks/lamp_halo.gdshader (billboard glow, grows with distance). Built lazily by LookController._update_lamp_fx() from level.lamp_positions. Probes cull_mask=1 so pools stay out of captures.
- Night sky: looks/night_sky.gdshader (horizon light pollution, warm cloud undersides, faint moon); exposure 1.95, ambient 1.7, sun volumetric energy 0.25 (was a blue blob).
- Wet: roads rougher*0.3 when wet, SSR 96 steps; probes recapture on look change (lit windows/lamps seen in puddles, see w_night shot).
- Photo facades: tv phase fixed so sill sits 0.95 m above slab (texture period = 6 floors x 3.2 m); textures now load() imported resources + get_image()/decompress (export-safe); LookController HDRI read also via load().
- Bench 1080p Ottawa: night_rain 240 fps (3.3 ms GPU), golden 258 fps. Shots: shots/look4_sheet.png, look4_*.png.
- Limits: moon is a soft blob; far streets get pools only to 260 m; storefront band still bright; no cool/warm sun-facing reflections on glass towers by day.

## Round 2 (mood)
- golden: sun 16 deg, bluer Rayleigh sky, turbidity 2.2, near-zero fog, exposure 1.15, sat 1.12; no brown cast. New blue_hour (night 0.4, pink horizon, lamps+some windows on), after golden in the L cycle. noon: physical blue sky. night_rain: rain 0.5, ambient 2.1, warmer pools, magenta/green/blue window accents, emissive shop signs/fronts tinted per shop. Miami moon blob fixed (tiny disc).
- Lamp fx threshold now night > 0.3. Bench night_rain 1080p with quality preset: 112 fps. Shots: shots/look5_sheet.png.

## Facade override hook (world/city/facade.gdshader, Walls mesh vertex COLOR)
Default COLOR = (style, tint hash, window hash, glass flag) as before. COLOR.a selects the mode:
- a = 0.0 default procedural/photo building; a = 1.0 glass tower (legacy flag, unchanged).
- a in 0.1..0.9 = OVERRIDE. COLOR.rgb = wall colour (linear, e.g. OSM building:colour); family = round((a - 0.1) * 10):
  0 stone/sandstone (a=0.1), 1 brick (0.2), 2 concrete/plaster (0.3), 3 glass (0.4, rgb = glass tint), 4 copper-green roof/dome (0.5, no windows, metallic).
- Override skips the photo facade textures; the wall keeps the building's procedural windows (and night lit rooms) on top of rgb x a mild texture detail. Window hashes are derived from rgb, so set a slightly different rgb per building. Set the same COLOR on all vertices of a wall; UV (metres along, metres up) and UV2 (wall length, building height) unchanged.

## Round 3 (window flicker)
Causes fixed: window emission mask was sampled from the photo texture (muntins = barcode stripes, aliasing under jitter) -> analytic window rect in texture space; fade driven by view distance (no fwidth); lit room cluster aligned to the window centre bay; emission clamped to 1, glass roughness/normal flattened and pale blind-window albedo darkened at night; procedural interior flattens at distance/grazing. No TIME terms existed. Test (night_rain, static cam, wait 150 vs 160, 5px median to drop rain): windows regions mean diff 2-3 /255, <2% px > 25 (remaining = rain streaks).
