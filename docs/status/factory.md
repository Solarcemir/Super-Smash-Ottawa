# factory status

## Done
- Tier 1: 5 textures 2K, 4 HDRIs 2K, 17 glTF 1K models in game/assets/ph/; catalog game/assets/catalog.json (36 assets, model variants listed with tris); CREDITS.md.
- Tier 2: game trees as .glb in game/assets/ph/trees/ (near <=40k tris, far <=8k tris, alpha MASK 0.5):
  fir_tree_01_{a,b,c} (14-19 m), pine_tree_01_{a,b,c} (15-20 m), fir_sapling_medium_{a,b,c} (6-9 m), tree_small_02_main (4.5 m).
  Method: source LOD2/LOD1 from .blend, needle/leaf islands thinned (whole cards kept, scaled up), trunk collapse-decimated. Scripts: factory/*.py.
- `tools/godot.sh import`: no errors.

## Numbers
- game/assets 827 MB on disk (Godot extracted embedded glb textures next to each glb, ~670 MB in trees/); tools/downloads 1.5 GB (blends, gitignored).
- Tris near/far: fir a 38.7k/7.8k, b 31.5k/7.7k, c 17.4k/7.8k; pine ~38.4k/7.7k; sapling 11-17k/5-7k; tree_small_02 39.7k/7.8k.

## Problems
- Pine looks sparse/blobby after thinning (needle clusters scaled up); fir reads well. Prefer fir for hero trees.
- Far LODs have no dead branches; Poly Haven info dimensions for small models look odd (use glTF bounds if size matters).
- Each glb carries its own textures (not shared) -> more VRAM if many variants are loaded.
- Thumbnails: shots/factory_*.png (framing crops wide trees).

## Requests
- none
