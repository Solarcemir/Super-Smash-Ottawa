# world status
Done: res://world/forest_level.tscn (terrain+trail carve+HeightMap collision, 4-layer anti-tiled terrain shader, horizon ring, chunked MultiMesh scatter with real tree near/far LODs, grass/ferns/shrubs/rocks/deadwood, golden-hour look, contract nodes built at load).
Look: game/looks/golden_hour_forest.tres + golden_hour_camera.tres (AgX, SSAO, glow, volumetric fog g=0.75, aerial fog, HDRI belfast_sunset_puresky aligned to Sun). SDFGI/SSIL off (cost).
Screenshots: shots/world_sheet.png (bench 0.15 + spawn).
Numbers (960x540, before last range trim): 93 fps, p99 13 ms, GPU 10.3 ms, 1895 draws, 4.6 M prims, VRAM 1.2 GB. Load ~6 s.
Next: GPU slightly over 9 ms (ranges trimmed after measure: trees near 45 m, grass 38 m); grass looks sparse/stalky, could use a denser card grass; sun disc clipped.
Requests: none. Catalog paths ending in ".import" are stripped by the loader.
Problems: none open.
Round 2: fog halved, kloofendal blue sky, fir-dominant forest, denser golden grass, smooth horizon. Full game 1080p bench: 90 fps, p99 13 ms, 3D GPU 10.6 ms, 1921 draws, 3.3M prims, VRAM 1.27 GB. Shots: shots/w2_sheet.png. (grass gold tint raised afterwards, unmeasured)
Round 3: procedural blade grass (grass.gdshader, 14-blade clumps, dense <=26 m of trail, far sparse), denser/fuller firs (xz 1.0-1.4, near LOD to 48 m, understory saplings), darker rougher trail. Full game 1080p FSR bench: 71 fps, p99 17 ms, 3D GPU 13.5 ms, 2359 draws, 6.0M prims. Shots: shots/w3_*.png
