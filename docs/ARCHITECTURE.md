# Super Smash Ottawa — architecture and shared contracts

**Everyone (and every Claude) follows this file.** If you need to change a contract, change this file in
the same PR and say so in the PR description.

Game: Christmas-themed multiplayer brawler in **Ottawa** (the existing OSM city). Pick a fighter on a
character-select screen, host or join over LAN / join code, roam the city with huge jumps, fight other
players and NPC fighters with 3 abilities each (basic, power, ultimate) and very vibrant VFX.
Third-person action camera (scroll zoom, first-person toggle), inspired by action-MMO combat feel.
Engine: Godot 4.7.2, Forward+, Jolt, 60 Hz physics with interpolation (unchanged).

## Folder structure (new code goes here — one owner per folder, see docs/TASKS.md)
```
game/
  core/                  existing: main.tscn (old sandbox: drone/walker/car), quality.gd, drone rig
  net/                   Net autoload (host/join/players), join codes, UPnP
  fighters/
    core/                Fighter, CharacterDef, AbilityDef, AbilityEffect, Hitbox, HitInfo,
                         PlayerController, ActionCamera, fighter.tscn
    roster/<id>/         one folder per character (see docs/ROSTER.md):
                           character.tres, model.tscn (+ .glb), portrait.png,
                           abilities/<ability_id>.tscn + .gd, vfx/, sfx/, README.md (design notes)
  npc/                   AIController, NPC spawner, carney/ (Parliament NPC)
  vfx/                   shared VFX: aura, beam, explosion, shockwave, trail, hit spark, decals,
                         camera_shake.gd, hitstop.gd, vfx shaders
  ui/                    boot/warning screen, main menu, lobby, character select, HUD, pause, results
  modes/                 session.tscn (gameplay root), sandbox_mode.gd (rules, spawns, KO, score)
  world/christmas/       snow, Christmas lights, trees, decorations for the Ottawa level
  looks/                 + christmas presets (snowy_day, christmas_eve) in look_controller
  audio/                 music + sfx (CC0 / declared)
  signal/ world/ physics/ cities/ assets/   existing systems (camera feed, city, physics kit, data)
```
Naming: files `snake_case`, classes `PascalCase` (`class_name`), character ids lowercase:
`santa grinch tungtung rudolph frosty spiderman cena trump kim carney jensen`.

## Scene flow
`ui/boot.tscn` (flash/violence warning) → `ui/main_menu.tscn` (Host / Join / Settings / Quit) →
`ui/lobby.tscn` (players, join code) → `ui/character_select.tscn` → `modes/session.tscn`
(Feed + Ottawa level + fighters + NPCs + HUD) → `ui/results.tscn`.
`run/main_scene` = `res://modes/launcher.tscn`: it opens `res://ui/boot.tscn` as soon as that file exists
(Part B), otherwise the session directly. UI → game: `Net.host()/join()`, `Net.set_character(id)`, then
`Net.start_session()` (host; offline it just loads the session). The old sandbox stays runnable with
`--sandbox` / `--level=` / `--rig=` args, e.g. `bash tools/godot.sh run -- --level=city --city=ottawa`.

## Core contracts (GDScript signatures — implement exactly)
```gdscript
class_name CharacterDef extends Resource          # fighters/core/character_def.gd
@export var id: StringName                         # "santa"
@export var display_name: String
@export var portrait: Texture2D
@export var model_scene: PackedScene               # humanoid rig, see "Models" below
@export var aura_color: Color                      # signature VFX colour
@export var max_hp := 1000.0
@export var weight := 1.0                          # knockback resistance
@export var move_speed := 8.0
@export var jump_velocity := 36.0                  # with Fighter.GRAVITY 30: ~21 m jump, ~34 m with air jump
@export var air_jumps := 1
@export var abilities: Array[AbilityDef] = []      # exactly 3: [BASIC, POWER, ULTIMATE]; empty = placeholders
@export var model_yaw := 180.0                     # charkit models face +Z after export
@export var model_scale := 1.0
@export var anim_basic: Array[StringName] = [&"Punch_Jab", &"Punch_Cross"]  # combo, from ual1.glb
@export var anim_power: StringName = &"Spell_Simple_Shoot"
@export var anim_ultimate: StringName = &"Sword_Attack"
# Shared animations available (fighters/core/anim/ual1.glb): Idle Walk Jog_Fwd Sprint Jump_Start Jump
# Jump_Land Roll Punch_Jab Punch_Cross Punch_Enter Spell_Simple_Shoot Spell_Simple_Enter Sword_Attack
# Hit_Chest Hit_Head Death01 Dance Interact Push Crouch_Idle Pistol_Shoot ... (46 total).
# Models: factory/characters (charkit) -> roster/<id>/model.glb; Fighter applies fighters/core/toon.gd
# (anime toon + outline) and FighterAnimator (state -> animation) automatically.

class_name AbilityDef extends Resource            # fighters/core/ability_def.gd
enum Slot { BASIC, POWER, ULTIMATE }
@export var id: StringName
@export var display_name: String
@export var slot: Slot
@export var icon: Texture2D
@export var cooldown := 1.0                        # seconds
@export var cast_time := 0.2                       # wind-up before the effect starts
@export var damage := 50.0
@export var knockback := 10.0
@export var effect_scene: PackedScene              # root script extends AbilityEffect
@export_multiline var description: String

class_name AbilityEffect extends Node3D            # fighters/core/ability_effect.gd
var caster: Fighter
var ability: AbilityDef
func start(p_caster: Fighter, p_ability: AbilityDef, aim_point: Vector3) -> void: pass  # override
# Spawned on EVERY peer (visuals everywhere); only the host applies damage (see Hitbox).

class_name HitInfo extends RefCounted             # fighters/core/hit_info.gd
var attacker_peer := 0
var ability_id: StringName
var damage := 0.0
var knockback := Vector3.ZERO                      # direction * strength (scaled by victim %)
var stun := 0.0

class_name Hitbox extends Area3D                  # fighters/core/hitbox.gd
# Collision layer 7 (attack); detects fighter BODIES directly (layers 3 player, 5 npc), each victim once.
# Only acts when multiplayer.is_server(); calls Fighter.apply_hit(info) (host -> RPC to all).
# Create them with AbilityEffect.make_hitbox(shape, local_xform, active_time, knock_dir).
# Example effect: fighters/core/test/test_punch.gd.

class_name Fighter extends CharacterBody3D        # fighters/core/fighter.gd
signal damaged(amount: float, info: HitInfo)
signal knocked_out(by_peer: int)
signal ability_cast(slot: int)
var def: CharacterDef
var peer_id := 1                                   # owning peer (NPCs: 1 = host)
var hp := 1000.0
var percent := 0.0                                 # Smash-style: knockback grows with percent
func setup(p_def: CharacterDef, p_peer: int) -> void
func set_virtual_input(input: Dictionary) -> void  # same pattern as the old rigs, see below
func cooldown_left(slot: int) -> float
func apply_hit(info: HitInfo) -> void              # host-authoritative
func get_telemetry() -> Dictionary                 # hp, percent, cooldowns, speed (HUD reads this)
```
**Input dictionary** (`set_virtual_input`, also used by NPC AI and tests):
`move: Vector2, look_yaw: float, look_pitch: float, jump: bool, dash: bool, basic: bool, power: bool,
ultimate: bool, aim_point: Vector3`. Local players get it from `PlayerController`, NPCs from `AIController`.

## Controls (input map, set in T0.1)
| Action | Key | Notes |
|---|---|---|
| move | WASD | camera-relative |
| jump | Space | super jump + air jump; hold to glide |
| dash | Shift | ground/air dash, i-frames |
| basic | Left mouse | basic attack / combo |
| power | Q or Right mouse | power ability (cooldown) |
| ultimate | R | ultimate (long cooldown) |
| interact | E | |
| camera | mouse orbit, wheel zoom, V first/third person | |
| scoreboard | Tab (hold) | |
| menu | Esc | |
Old sandbox actions (`reset_rig` R, `switch_rig` Tab, `cycle_look` L) stay but are only read by the old
sandbox scene; in sessions use the actions above.

## Multiplayer model (Godot high-level MP, ENet)
- `Net` autoload (`net/net.gd`, implemented): `host(port := 7777)`, `join(address_or_code, port := 7777)`,
  `leave()`, `set_player_name(n)`, `set_character(id)`, `set_ready(b)`, `start_session()` (host),
  `report_loaded()`, `is_online()`, `is_host()`, `is_loaded(pid)`, `character_of(pid)`;
  `players: Dictionary` {peer_id: {name, character_id, ready, loaded}}; `lan_code`, `internet_code`;
  signals `player_joined`, `player_left`, `players_changed`, `connected`, `connection_failed(reason)`,
  `session_started`, `peer_loaded` (host), `codes_changed`. Host tries **UPnP** (background thread,
  removed on exit; `--no-upnp` disables it); join codes look like `XXXXX-XXXXX` (ip:port in base32).
  Internet fallback without UPnP: forward UDP 7777, or both players on Tailscale/ZeroTier and join by IP.
- Authority: each peer owns **its own fighter's movement** (`set_multiplayer_authority(peer_id)`; NPCs =
  host). The owner streams `Fighter._net_state(pos, yaw, vel)` (unreliable RPC, ~30 Hz) only to peers
  whose session finished loading (`Net.is_loaded`); remote copies ease toward it.
  The **host** owns hp/percent/KOs, NPCs, breakables, props, weather and the match clock.
- Abilities (implemented in `fighter.gd`): owner presses a slot → local cooldown prediction →
  `_request_cast` RPC to the host (checks the sender owns the fighter) → host `_do_cast` RPC to all →
  every peer waits `cast_time`, spawns `effect_scene` next to the fighter and calls `start()`.
  Hitboxes only act on the host → `Fighter.apply_hit` → `_receive_hit` RPC to all (hp/percent on all,
  knockback velocity on the owner). KO: `knocked_out` signal; host respawns via `respawn_at()`.
- Spawning (implemented in `modes/session.gd`): each peer calls `Net.report_loaded()` when its session
  scene is ready; the host then RPCs `_rpc_spawn(pid, character_id, xform)` to everyone and sends all
  existing fighters to the newcomer. No MultiplayerSpawner/Synchronizer (explicit RPCs are easier to
  reason about across scene loads).
- Quick tests without the UI: `--host`, `--join=<ip or code>`, `--character=<id>`, `--no-upnp`,
  `--demo-move` (local fighter walks/jumps by itself), `--net-report` (prints where each peer sees everyone).
- World is deterministic from data (Ottawa `city.json`, fixed seeds): never replicate static geometry.
- Test two instances by running the Godot binary directly (tools/godot.sh's lock allows one at a time):
  `$GODOT --path game -- --host` and `$GODOT --path game -- --join=127.0.0.1`.

## Ability toolkit (fighters/core — use it for every character)
- `Fx` (fx.gd): `burst`, `trail`, `flash`, `ring`, `orb`, `explosion`, `beam`/`set_beam`, `text_pop`,
  `shake`, `hit_spark`, `glow_material`. Procedural, emissive (blooms with the scene glow), self-freeing.
- `Projectile` (projectile.gd): `Projectile.spawn(world, from, velocity, caster, ability, radius)`;
  options `gravity`, `homing_target`, `pierce`, `pull`, `extra`, `spin`, `on_impact(pos, hit)`. Moves on
  every peer, damage on the host, stops on buildings, bounces off fighters with `reflect`.
- `Hitbox.area(world, pos, radius, caster, ability, extra)` for explosions/stomps that must outlive the
  effect node; `make_hitbox(...)` for attached hits (`rehit_interval` for multi-hit, `pull`, `extra`).
- Statuses via `HitInfo.extra = {"status": {name: seconds}}` or `fighter.add_status(name, s)` on every
  peer: `slow`, `stuck`, `freeze` (ice block), `mark` (+25% damage taken), `blind`, `zap` (sparks),
  `reflect` (projectiles bounce, x2), `giant` (2.6x visual), `invisible` (hidden from other players).
  Also `{"steal_power": true}`, `{"heal_attacker": hp}`.
- Movement: `fighter.force_move(velocity, seconds)` for lunges, charges, zips (owner applies it).
- Every hit already spawns a hit spark; KO and respawn have their own FX.
- Reference implementations: `roster/{frosty,spiderman,grinch,rudolph,carney}/<id>_fx.gd` — one effect
  scene per character, `match ability.id`; abilities are sub-resources in each `character.tres`.

## Session API for the HUD and UI (implemented in `modes/session.gd`, node `/root/Session`)
- `local_fighter: Fighter` → `get_telemetry()`: hp, max_hp, percent, cooldowns[3], cooldown_max[3],
  ko, alive, respawn_in, peer_id, player_name, display_name, character_id, speed_ms. Ability
  names/icons: `local_fighter.def.abilities[i]`.
- `fighters: Dictionary` {peer_id: Fighter}; `scores: Dictionary` {fighter_node_name: {display, peer,
  npc, kos, deaths}} (host-authoritative, synced); signals `scores_changed`,
  `kill_feed(attacker_display, victim_display)` (attacker "" = fell / no credit).
- `camera: ActionCamera` (`add_trauma`, `push_in`, `first_person`), `controller.enabled` (disable input
  while a menu is open).
- HUD (Part B `ui/hud.tscn`) is instanced by the session when it exists: `bind_fighter(local_fighter)`,
  `set_score` on every `scores_changed`, `push_ko` with the fighters' aura colours, `set_match_time`.
- Match: host-owned clock (`--match-time=<s>`, default 300, 0 = endless), synced every second. At 0
  the arena freezes ("TIME!"), `UiKit.last_results = {"scores": [{peer_id, name, character_id, kos,
  falls}]}` and every peer switches to `UiKit.RESULTS`. Battle music (`Music.play(&"music_battle")`)
  starts with the session.
- Sounds (Part B `audio/`): the feed renders in its own World3D, so 3D sounds must live there:
  `fighter.sfx(&"id")` (follows the fighter) or `Fx.sound(world, &"id", pos)` (fixed point). The
  fighter already plays jump/air_jump/land/dash/hit_light|medium|heavy/ko_star/respawn; abilities play
  their own (see the Part A `<id>_fx.gd` scripts).
- NPCs: the host spawns `--npcs=<n>` (default 4) random fighters not picked by humans plus Carney on the
  Parliament lawn (`fighters` keys <= -10, nodes `NPC_<n>`, `is_npc`, authority 1). `npc/npc_brain.gd`
  (host only) drives each through `set_virtual_input`: NPC-vs-NPC aggro 30 m, players within 14 m or
  whoever hit it; Carney guards home with a 50 m leash and hates trump. Late joiners get NPCs replicated.
  Statuses added: `tariff` (cooldowns x1.25).
- Characters without a `roster/<id>/character.tres` get 3 placeholder abilities
  (`fighters/core/placeholder_strike.tscn`) so every id is playable from day one.

## Combat rules (implemented in `modes/session.gd` + `fighters/core/fighter.gd`)
Smash-style percent: hits add percent (damage × 0.2); knockback = base × (1 + percent/100) / weight,
capped at 45 m/s. KO at hp 0 or in a blast zone (below the terrain floor or above 600 m; map walls stop
horizontal exits) — falls credit whoever hit you in the last 6 s. Respawn after 3 s on the start ring
or the roof of a landmark (Centre Block, Library of Parliament, Château Laurier, Tabaret Hall…) with
1.5 s spawn protection. Score = KOs/deaths. Hitstop 60–80 ms and camera shake on hits; ultimates push
the camera in. Not done yet: Ottawa River as a blast zone.

## Visual direction
**Update 2026-11-28 (Luis):** switched to a realistic look — fighters use PBR materials
(`Toon.apply`, style "realistic"; `--char-style=anime` restores the toon shader + outline) and charkit
builds near-human proportions with subdivision (`CHARKIT_STYLE=anime` for the old style). Ottawa uses the
forest's golden-hour light (`golden_snow` look, default) and the forest's firs, pines and golden grass in
the parks (`world/christmas/forestry.gd`, `--no-forestry` to skip). Ultra keeps the internal resolution
>= 0.75 with max FSR2 sharpening. Measured: ~58 fps at 1080p with 4 NPCs fighting (70 without forestry).
The text below is the original anime plan.
**Anime-style fighters** (cel/toon shading from `fighters/core/toon.gdshader`, rim light, outlines,
saturated signature aura colours) over the **realistic Ottawa background**, kept as it is but tuned to
sit with the characters, in **Christmas time with snow** (`snowy_day`, `christmas_eve` looks). VFX:
additive glows, particles, trails, shockwave distortions, big bloom. Use the `cinematic` feed profile
(or a new `brawl` profile with more vibrance/glow) for the session camera. Must hold 60 fps on an
RTX 4070 Laptop with 2 players + 6 NPCs + effects; budget each ability's VFX ≤ 1 ms GPU.

## Models and animation
One shared **humanoid skeleton** (Godot `SkeletonProfileHumanoid`) so every character reuses the same
animation library (idle, run, jump, fall, dash, hit, KO, 3 attack anims + per-character extras).
Non-human characters (log, reindeer, snowman) are rigged as bipeds. Suggested pipeline for anime
humans: VRoid Studio (free, anime humanoid, export VRM/glTF) → Blender for costume/props → glTF into
`roster/<id>/`; animations from Mixamo retargeted to the shared humanoid skeleton. Sources must be
declarable (own / VRoid / Mixamo / CC0 / AI-generated, see docs/ASSETS_DECLARATION.md). Real people are
shown as **stylised anime caricatures**, not photoreal likenesses.

## Git workflow
- Branch per task: `<name>/<task-id>-short-name` (e.g. `luis/T1.2-hud`); PR into `main`; keep PRs small.
- Touch only the folders of your task (docs/TASKS.md). Shared files (`project.godot`, autoloads,
  `docs/ARCHITECTURE.md`) only via the task that owns them — otherwise ask in the PR.
- Never commit `game/.godot/`, builds, `shots/`. Commit `.uid` and `.import` files.
- Every new asset: add a line to `docs/ASSETS_DECLARATION.md` in the same PR (jam requirement).
