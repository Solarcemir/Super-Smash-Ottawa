# game/vfx — shared anime VFX

Reusable, colour-tintable effects for every fighter's abilities. Everything here is a **local visual**:
`AbilityEffect` spawns it on every peer; nothing is networked and nothing applies damage.
No texture files: all shapes and noise are procedural (shaders + generated decal images).

Common rules
- Spawned effects are `top_level` (world space; they don't follow a moving parent) and free themselves.
  Pass any node in the level (e.g. the session's effects root) as `parent`.
- `color`: pass the character's `CharacterDef.aura_color` (or any colour). Core stays white-hot, rims
  and glows take the tint. `scale`: 1 = the sizes noted below.
- Shared materials/meshes are built once and cached (`Vfx`); per-spawn colour goes through shader
  `instance uniform tint`, so a spawn creates nodes only (no new materials, no shader recompiles).
- Global knobs: `Vfx.particle_density` (0.25..1, quality setting), `Vfx.flash_scale` (photosensitivity:
  scales flash brightness and lights), `CameraShake.intensity` (0 = no shake), `Hitstop.enabled`.
- Brightness: emission energies 1.5–4 so cores bloom with the environment's glow (threshold ~1).
  Looks best with glow on and ACES (AGX also works, a bit less saturated).

## Effects

| Effect | API | Notes |
|---|---|---|
| Hit spark | `HitSpark.spawn(parent, pos, color := gold, scale := 1.0, large := false, dir := Vector3.ZERO) -> HitSpark` | Star-burst flash, impact ring, velocity streak sparks. `large` adds a second ring, hot shards and a light flash. `dir` = hit direction (cone spray), ZERO = all around. ~0.45 s. |
| Explosion | `Explosion.spawn(parent, pos, color := orange, scale := 1.0, smoke := true) -> Explosion` | Flash + light, opaque cel-shaded fireball that cools into smoke, additive hot core, embers, debris, ground ring, air blast ring with screen distortion. `pos` = ground point (fireball sits ~1 m above). scale 1 ≈ 3 m fireball / 6.5 m ring. ~2.6 s. |
| Shockwave / ground slam | `Shockwave.spawn(parent, pos, color := orange, scale := 1.0, distortion := true) -> Shockwave` | Expanding ground ring with screen-space distortion, second ring, centre star flash + light, radial snow dust, rising flecks. scale 1 = 6 m radius (Tung Tung 25 m: scale ≈ 4). ~1.2 s. |
| Beam | `Beam.spawn(parent, from, to, color := red, width := 1.0, duration := 0.0) -> Beam` | White-hot core + tinted glow cylinder (scrolling noise), muzzle star, impact flare + spark spray + light. Steer with `beam.set_points(from, to, normal := ZERO)` every frame; `beam.stop()` fades it out (or `duration > 0`). width 1 ≈ 0.18 m core / 0.64 m glow. Caller does the raycast. |
| Projectile trail | `ProjectileTrail.attach(target: Node3D, color := gold, width := 0.35, trail_time := 0.3, parent := null) -> ProjectileTrail` | Camera-facing tapered ribbon (white centre line), head glow, sparkles. Follows `target`; when the target is freed (or `stop()`), the tail fades and it frees itself. Ring buffer of 32 points, no per-frame allocations. |
| Aura | `Aura.attach(target: Node3D, color := gold, scale := 1.0, duration := -1.0, parent := null) -> Aura` | Looping power-up: flame-tongue shell around the body, rising wisps, sparkles, pulsing ground ring + glow, coloured light, power-up burst ring at start. `height` (default 1.8 m) fits the shell. `stop()` / duration / target freed -> fades out. |
| Impact decal | `ImpactDecal.spawn(parent, pos, normal := UP, kind := ImpactDecal.Kind.SCORCH, color := orange, scale := 1.0) -> ImpactDecal` | `SCORCH`: burnt blast mark with ember cracks that glow in `color` and cool down. `SNOW`: white snow splat. Holds `hold_time` (8 s) then fades over `fade_time` (2 s). Max 40 alive (oldest removed). scale 1 ≈ 2.4 m. |
| Snow burst | `SnowBurst.spawn(parent, pos, color := ice blue, scale := 1.0) -> SnowBurst` | Christmas puff: cel-shaded snow cloud, flying snow clumps, icy glints (tinted), flash, ground ring. Snowballs, landings, presents. ~1.6 s. |

## Camera shake and hitstop

```gdscript
CameraShake.add(0.25)                    # trauma 0..1 (hit 0.15-0.3, explosion 0.5-0.8); shake = trauma^2
CameraShake.add_at(0.6, blast_pos, 30.0) # attenuated by camera distance
CameraShake.set_camera(cam)              # optional; else Feed SubViewport camera, else root viewport camera
Hitstop.hit(attacker, victim, 0.0..1.0)  # 60-90 ms per-node freeze of what you SEE
Hitstop.freeze(nodes, 75)                # pauses AnimationPlayer/AnimationTree/GPUParticles3D under nodes
Hitstop.freeze_global(80)                # Engine.time_scale dip; no-op while a real multiplayer peer is active
```
- CameraShake attaches itself as a child of the active Camera3D and moves `h_offset`/`v_offset` + a small
  roll on top of the controller; runs in real time (keeps shaking during hitstop).
- Hitstop per-node freeze never touches physics, input, timers or networking, so it is multiplayer-safe.
  Nodes can implement `set_hitstop(frozen: bool)` to freeze more (e.g. Fighter visuals).

## Shaders (`shaders/`)
`vfx_common.gdshaderinc` (hash/value noise/fbm, billboards), `vfx_particle_add` (additive two-tone
sprite: glow, star, streak, ring, fire, glint, shard), `vfx_particle_mix` (cel-lit smoke/snow/fireball
puffs), `vfx_ring` (shockwave ring + screen-texture distortion), `vfx_beam`, `vfx_trail`, `vfx_aura`.

## Budget
Particle counts per effect: hit 14 (large 38), explosion ~80, shockwave 52, snow burst 56, beam 40
continuous, aura 46 continuous, trail 24 continuous. All sprites are unshaded and shadowless; one
`hint_screen_texture` copy per frame is shared by every distortion ring. Target ≤ 1 ms GPU per effect
on an RTX 4070 Laptop — not measured yet on real hardware (dev machine has no GPU); check with
`--bench` once abilities use them. First use of each effect compiles its shaders (Godot's ubershaders
hide most of the hitch); spawn each once at session load if a hitch shows.

## Showcase / test bench
`dev/vfx_showcase.tscn`: every effect in a row (top row default colours, back row character-tinted),
looping. Keys 1-9 respawn a slot, Space = big explosion + shake + hitstop.
```
bash tools/godot.sh run res://vfx/dev/vfx_showcase.tscn --resolution 1280x720 --fixed-fps 30 -- --vfx-shot=../shots/vfx.png
  --vfx-t=1.0                 shot time          --vfx-focus=explosion   close-up of one slot
  --vfx-sheet=../shots/dir --vfx-times=0.06,0.25,0.7 [--vfx-only=hit_large,beam]   per-effect time series
  --vfx-selftest              spawn all, exercise CameraShake/Hitstop, verify everything self-frees
  --vfx-tonemap=aces|agx|filmic
```
(`--vfx-shot` rather than `--shot` because the Cli autoload owns `--shot`.)
