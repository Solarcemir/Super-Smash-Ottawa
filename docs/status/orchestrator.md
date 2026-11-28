# orchestrator status

Done
- Godot 4.7.2 portable in tools/godot (self-contained mode). Vulkan on RTX 4070 Laptop confirmed.
- project.godot, Cli autoload (game/tools/cli.gd), tools/godot.sh lock, core/main.tscn wiring.
- Blender 5.3.0 portable in tools/blender/ (blender.exe).
- core/drone_rig.tscn + drone_rig.gd: manual flight (WASD, mouse yaw, Space/Shift), P = autopilot on BenchPath,
  place_on_path / start_autopilot / get_telemetry per contract. Input is forwarded by main.gd.
- export_presets.cfg (Windows, embedded pck, shader baker). Export verified: build/Riven.exe.
  Command: tools/godot.sh raw --headless --export-release "Windows Desktop" ../build/Riven.exe
- tools/contact_sheet.py: python -I tools/contact_sheet.py OUT.png IN1.png IN2.png ... (labeled grid)

Doing
- Waiting for level + feed, then integration shots and bench.

Agents
- factory (Sonnet): downloads + Blender LOD pipeline + catalog.json   -> docs/status/factory.md
- signal  (Sonnet): analog VTX feed, OSD, signal model, profiles      -> docs/status/signal.md
- world   (Sonnet): terrain, scatter, golden-hour lighting, level     -> docs/status/world.md

Phase 0 result (22:17)
- Integrated game: shots/final_spawn.png, final_b40.png, final_b75.png; before/after: shots/before_after.png
- OSD moved to its own SubViewport (no lens warp, still gets transmission noise). Signal model verified (RSSI 71 at trail end).
- Bench full game 1920x1080: 90 fps, 3D GPU 10.6 ms, VRAM 1.27 GB. build/Riven.exe 491 MB.
- Open: dense golden grass (shader grass cards), fuller fir canopy, trail exposure, horizon sun band.
- Sharp pass (22:2x): default profile now FSR2 0.5 scale + finer filter; old look = profiles/vtx_lofi.tres. 77 fps avg, p99 15 ms, 3D GPU 12.3 ms. Compare: shots/sharp_compare.png
