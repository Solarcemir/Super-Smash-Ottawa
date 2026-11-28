# game/audio — sound effects and music (T2.5, Part B)

Everything here is **procedurally generated** by the Python scripts in `tools/` (numpy + scipy
synthesis, no samples, no downloads). Music arranges two public-domain carols. See
`docs/ASSETS_DECLARATION.md` ("Jam-period assets").

## Using it from code (no autoload needed)

```gdscript
Sfx.play(&"hit_heavy")                            # 2D one-shot (pooled, recycles itself)
Sfx.play(&"explosion", global_position)           # 3D one-shot at a world position
Sfx.play(&"ui_select", Vector3.INF, -3.0, 0.0)    # volume_db, pitch_jitter (default ±8 %)
var beam := Sfx.play_attached(&"beam_loop", self) # 3D, follows a Node3D, loops until stopped
Sfx.stop(beam)                                    # short fade, then frees itself
var wind := Sfx.play_loop(&"glide_loop")          # 2D loop (local player glide)
Sfx.stop(wind)
Music.play(&"music_menu")                         # crossfade (1.2 s default) between tracks
Music.play(&"music_battle", 0.6)
Music.stop(2.0)
Sfx.set_bus_volume(&"Music", 0.7)                 # settings menu: linear 0..1 per bus
```

- `AudioBank` (`bank.gd`) maps ids → files (`sfx/<id>.wav`, `music/<id>.ogg`), loads lazily, caches,
  and forces looping on loop ids (also set in the committed `.import` files).
- `ui_*` ids play on the **UI** bus, everything else on **SFX**, music on **Music**.
- One-shots: don't keep the returned player — it goes back to the pool. The same 2D id fired twice
  within 25 ms plays once.

## Buses — Part A: please wire this in project.godot
`default_bus_layout.tres` here defines Master (with a hard limiter at −0.5 dB) → Music (−3 dB),
SFX (0 dB), UI (−2 dB). Part A owns `project.godot`; please add:

```ini
[audio]
buses/default_bus_layout="res://audio/default_bus_layout.tres"
```

Until then `Sfx` applies this layout at runtime the first time a sound plays (only when the
project has nothing but the Master bus) and creates any missing bus, so it already works.

## Ids (67 sfx + 2 music)

| Group | Ids |
|---|---|
| UI | `ui_move` `ui_select` `ui_back` `ui_error` `ui_ready` (lock-in) `ui_countdown` (3-2-1 beep) `ui_countdown_go` `ui_match_start` (stadium horn) |
| Hits / movement | `hit_light` `hit_medium` `hit_heavy` `block` `whoosh` `swing_heavy` `dash` `jump` `air_jump` `super_jump` `land` `land_heavy` `glide_loop`* `respawn` |
| KO / impacts | `ko_star` (launched off-screen ding) `explosion` `explosion_small` `pop` `confetti_pop` `shockwave` `stomp` |
| Beams / elements | `laser_fire` `beam_loop`* `nose_beam` `freeze` `ice_shatter` `snowball_throw` `snowball_splat` `snow_burst` `sneeze` `zap` `web_shoot` |
| Christmas / signature | `sleigh_bells` `present_bounce` `ho_ho_ho` · `wood_tung` `tung_tung_tung` `bat_swing` `home_run` `crowd_cheer` · `trumpet_sting` (original, not Cena's theme) · `slap` `wall_rise` `tariff_drop` · `clap` `firework_launch` `firework_burst` `march_drums` `rocket_loop`* · `steal` `heart_burst` `grow` · `stampede` · `card_throw` `card_split` `rtx_on` · `rate_cut` `shield_up` `reflect` |
| Music | `music_battle` (82 s loop, "Jingle Bells", 152 bpm, D major) · `music_menu` (70 s loop, "Silent Night", music box + harp + pad) |

\* seamless loops.

Suggested mapping per character (ROSTER.md): Santa → `sleigh_bells`, `present_bounce` +
`confetti_pop`, `laser_fire` + `beam_loop`, `ho_ho_ho`; Grinch → `steal`, `grow`, `stomp`,
`heart_burst`; Tung Tung Tung Sahur → `bat_swing`, `wood_tung`, `tung_tung_tung`, `home_run` +
`crowd_cheer`; Rudolph → `nose_beam`, `stampede`; Frosty → `snowball_throw`/`snowball_splat`,
`rocket_loop`, `sneeze`, `freeze`/`ice_shatter`; Spider-Man → `web_shoot`, `zap`; Cena →
`trumpet_sting`, `stomp`; Trump → `slap`, `wall_rise`, `tariff_drop`; Kim → `clap`,
`firework_launch`/`firework_burst`, `rocket_loop`, `march_drums`; Carney → `rate_cut`, `shield_up`,
`reflect`; Jensen → `card_throw`, `card_split`, `rtx_on`. Everyone: hits, `ko_star`, movement.

## Regenerating
```bash
pip install numpy scipy soundfile matplotlib       # ffmpeg with libvorbis for the .ogg export
python3 game/audio/tools/gen_sfx.py                # all sfx (~10 s); --only id1,id2 for a few
python3 game/audio/tools/gen_music.py [battle|menu] # ~2 min
python3 game/audio/tools/analyze.py --png shots/audio.png hit_heavy explosion   # peak/RMS/DC/clip + spectrograms
bash tools/godot.sh import
timeout 600 bash tools/godot.sh raw --headless -s res://audio/dev/audio_test.gd  # PASS/FAIL
```
Output is deterministic (each sound seeds its RNG from its id). Levels: SFX peak-normalized per
sound (UI −4…−9 dBFS, impacts −0.5…−2 dBFS), DC removed, no clipping; music −1 / −3 dBFS peak.

## Honest caveats
Nobody has listened to these yet (generated and checked only by analysis: waveforms,
spectrograms, levels). Expect to retune by ear: the voice-like sounds (`ho_ho_ho`, `crowd_cheer`,
`sneeze`) are formant-synth approximations and will sound synthetic; hits are kick-drum-like
(punchy body + noise snap); the music is a clean synth arrangement, not a produced track.
