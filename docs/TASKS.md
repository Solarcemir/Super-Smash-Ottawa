# Tasks — Super Smash Ottawa (Christmas jam)

Two people, each with Claude: **A = Luis**, **B = teammate**. Each task lists the folders it owns; stay
inside them so merges don't conflict. Contracts live in `docs/ARCHITECTURE.md`, designs in
`docs/ROSTER.md`. Mark a task done by ticking it here in your PR.

## Decisions (resolved)
1. Reusing the Riven base is **approved by the organisers**; it stays listed as pre-jam work in
   `docs/ASSETS_DECLARATION.md`.
2. **AI declaration** — code written with Claude and any AI-generated model/texture/sound must be declared.
   Keep `docs/ASSETS_DECLARATION.md` updated in every PR.
3. **Characters owned by others** — Spider-Man, the Grinch, Rudolph, Frosty: names still open (parody
   names in `docs/ROSTER.md`). Real people: satirical, stylised caricatures only.
4. **Build target** — Windows .exe in a .zip. Repo made visible to judges at submission time.
5. **Look** — characters in **anime style** (toon/cel shading, rim light, outlines); the Ottawa background
   stays realistic, adjusted to sit well with anime characters, in **Christmas time with snow**.

## Definition of done (every task)
Runs without script errors (`bash tools/godot.sh run ...`), meets its acceptance test, 60 fps budget
holds (`--bench`), assets declared, PR merged into `main`.

---
## M0 — Foundation (do first; unblocks everything)
- [x] **T0.1 (A) Contracts + project setup** — `fighters/core/` stubs of every class in ARCHITECTURE
  (CharacterDef, AbilityDef, AbilityEffect, HitInfo, Hitbox, Fighter with movement only), input map +
  autoload `Net` in `project.godot`, `run/main_scene` = `res://ui/boot.tscn`, empty `modes/session.tscn`
  that loads Feed + Ottawa level and spawns one Fighter at the SpawnPoint.
  *Accept:* walk/super-jump around Ottawa with a capsule fighter; old sandbox still runs.
- [x] **T0.2 (B) UI flow skeleton** — `ui/`: boot (flashing-lights/violence warning), main menu, lobby,
  character select (grid of 11 portraits, placeholders ok), results; wired to `Net` signals (use a stub
  `Net` until T0.3 lands). *Accept:* click through Menu → Host → Select → loads `modes/session.tscn`.
- [x] **T0.3 (A) Net session** — `net/`: host/join (ENet), UPnP + join code, players dict, character
  choice sync, `MultiplayerSpawner` of fighters in the session, movement sync.
  *Accept:* two instances on one PC (and two PCs on LAN) see each other running and jumping.
- [x] **T0.4 (B) Dummy fighter + first ability path** (`vfx/` merged; `roster/dummy/` done by A's Claude while B was offline) — `fighters/roster/dummy/` with 3 placeholder
  abilities (punch hitbox, projectile, AoE) using `AbilityEffect` + `Hitbox`; `vfx/` first shared
  effects (hit spark, explosion, shockwave). *Accept:* abilities cast, show VFX on both peers.

## M1 — Playable 1v1 (LAN)
> Already in place from M0: cast path with host validation, host-side damage/percent/knockback, KO +
> respawn, basic ActionCamera (orbit, zoom, collision, V first person, `add_trauma`). T1.1/T1.2 finish them.
- [x] **T1.1 (A) Combat core** — `fighters/core/`: request_cast → host validation → effect on all peers,
  cooldowns, hp/percent, knockback scaling, stun, dash, glide, KO + respawn (`modes/sandbox_mode.gd`),
  hitstop + camera shake. *Accept:* 1v1 dummy vs dummy on LAN, KOs counted on both screens.
- [x] **T1.2 (A) ActionCamera** — `fighters/core/action_camera.gd`: third-person orbit with collision,
  wheel zoom, V first/third person, ultimate push-in. *Accept:* never clips through buildings.
- [x] **T1.3 (B) HUD** (merged; A wired it into `modes/session.gd`) — `ui/hud.*`: hp/percent, 3 ability icons with cooldown sweeps, KO feed,
  scoreboard on Tab, join code display for host. Reads `Fighter.get_telemetry()`.
- [x] **T1.4 (A) Humanoid rig + animation library + anime shading** (done via T1.6/T1.7) — shared skeleton, retargeted
  animations (idle, run, jump, fall, dash, hit, KO, attack1-3), AnimationTree on Fighter driven by state;
  `fighters/core/toon.gdshader` (cel shading, rim light) + outline pass usable by every character model.
  Declare sources.
- [x] **T1.5 (B) First two real fighters** (v1 by A's Claude while B was offline — B: tune/polish freely) — `roster/santa/` and `roster/tungtung/` complete (model,
  portrait, 3 abilities + VFX + sfx per ROSTER.md). *Accept:* Santa vs Tung Tung 1v1 is fun.

## M2 — Content (parallel; one folder per character, no conflicts)
- [x] **T1.6 (A) charkit** — `factory/characters/`: procedural Blender toolkit, one spec per character,
  shared UAL1 skeleton (CC0), exports `roster/<id>/model.glb` + `portrait.png`. Examples: frosty, spiderman.
- [x] **T1.7 (A) Models in game** — load `model.glb` in Fighter, anime toon shader + outline, UAL1
  animation library driven by fighter state (idle/run/jump/fall/dash/hit/KO/3 attacks), `character.tres`
  for frosty + spiderman as the reference for everyone.
- [ ] **T2.0 Models (both, charkit)** — A: `specs/{grinch,rudolph,frosty,spiderman,carney}.py` (first drafts done + character.tres, placeholder abilities);
  B: `specs/{santa,tungtung,cena,trump,kim,jensen}.py`. See `factory/characters/README.md`.
- [x] **T2.1 (A) Roster part A** (v1: 15 abilities with VFX, see ARCHITECTURE "Ability toolkit"; web-swing passive done: `CharacterDef.web_swing`) — `roster/grinch`, `roster/rudolph`, `roster/frosty`, `roster/spiderman`
  (incl. web-swing), `roster/carney`.
- [x] **T2.2 (B) Roster part B** (v1 by A's Claude while B was offline — B: tune/polish freely) — `roster/cena`, `roster/trump`, `roster/kim`, `roster/jensen`.
- [x] **T2.3 (B) NPCs** (v1 by A's Claude: `npc/npc_brain.gd`, spawner in `modes/session.gd`, `--npcs=<n>`; "flee at low hp" not done) — `npc/`: AIController (wander on sidewalks/roofs, detect, fight with abilities,
  flee at low hp), NPC spawner (host only, ~6 NPCs), Carney patrols Parliament Hill. Drive fighters only
  through `set_virtual_input`. *Accept:* two NPCs meeting in the street fight visibly; players can join in.
- [x] **T2.4 (A) Christmas Ottawa** — `world/christmas/` + `looks/` + city shaders: snow on ground/roofs
  (global `snow` uniform), falling snow, Christmas lights along roof edges and lamp posts, a big tree on
  Parliament Hill, decorations at the Rideau Centre, presets `snowy_day` and `christmas_eve`; tune the
  background so anime characters sit well in it. *Accept:* reads as Christmas from street and rooftop, 60 fps.
- [x] **T2.5 (B) Audio** (merged; A added fighter + Part A ability sounds and battle music) — `audio/`: music loop, per-ability sfx, hit/KO sfx, UI sounds (CC0, declared).

## M3 — Polish and submission
- [ ] **T3.1 (A) Performance + netcode pass** — 2 players + 6 NPCs + ultimates at 60 fps; interpolation
  of remote fighters; disconnect handling.
- [ ] **T3.2 (B) Menus polish + settings** — volume, sensitivity, quality (`--quality` presets), name.
- [ ] **T3.3 (A+B) Playtest + balance** — cooldowns/damage in each `character.tres`.
- [ ] **T3.4 (A) Build + submission** — Windows export to `build/`, .zip, README for judges,
  `docs/ASSETS_DECLARATION.md` complete (originals vs non-original vs AI), make repo public/shared.

## Order and parallel work
A: T0.1 → T0.3 → T1.1 → T1.2 → T1.4 → T2.4 → T2.1 → T3.1 → T3.4
B: T0.2 → T0.4 → T1.3 → T1.5 → T2.2 → T2.3 → T2.5 → T3.2
B can start T0.2 immediately with a stub `Net`; T0.4 needs T0.1's class stubs (pull `main` first).

## Open after the 2026-11-28 push (who takes what is decided by the humans)
- **B (Arkesh):** T3.2 menus polish + settings; review/tune the 6 Part B characters (models in
  `factory/characters/specs/`, abilities in `roster/<id>/<id>_fx.gd` + `character.tres`); NPC polish
  (flee at low hp, sidewalk/roof wandering, more personality per character); per-character voice stingers.
- **A (Luis):** T3.1 performance (done so far: NPCs stay near players, cached forestry, effect warm-up;
  next: faster city load); T3.4 zip + judges README (the exe builds: README "Build the .exe").
- Known gaps: Santa's laser scorch is a dark decal-orb, not a real decal; Tung Tung's Wake-Up Call
  does not break street furniture yet; Trump's wall can overlap buildings.
