# signal status

Done
- game/signal/: feed.tscn/feed.gd (contract API, frame hold, --profile=<name> cli arg), analog_vtx.gdshader (18 taps), signal_model.gd (distance 150/400 m, 5 raycasts/0.1 s, multipath fades), osd.gd (in-viewport OSD), feed_profile.gd, profiles/vtx_analog.tres + clean.tres, test/feed_photo_test.tscn.
- Orchestrator feedback applied: no black corners (zoom 1.09 covers the distorted frame), grain halved and mostly in shadows, softer luma (luma_blur 0.9), subtle ringing.

Screenshots
- shots/signal_photo_s10.png (latest look), signal_photo_s06.png, signal_photo_s025.png (s06/s025 not re-viewed after last grain tweak), signal_main.png

Numbers (1920x1080, shots/signal_bench.json vs signal_bench_clean.json)
- root gpu_ms 0.21 (analog) vs 0.17 (clean): shader cost ~0.04 ms. Viewport 1.4 ms with the current partial world.

Next
- Re-tune on the finished forest; OSD is warped by the lens shader (small at distortion 0.08).

Problems
- World textures failed to load in my main run ("No loader found ... .jpg.import"), so signal_main.png shows an unfinished level (world/assets owner, import state).
