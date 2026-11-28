# Tasks — Super Smash Santa (Christmas jam)

Two people, each with Claude: **A = Luis**, **B = teammate**. Each task lists the folders it owns; stay
inside them so merges don't conflict. Contracts live in `docs/ARCHITECTURE.md`, designs in
`docs/ROSTER.md`. Mark a task done by ticking it here in your PR.

## Decisions to make first (before coding)
1. **Jam rule: "cannot be a continuation of an old project"** — the Ottawa city generator, physics kit,
   camera feed and assets in this repo were built before the jam (Nov 25–28, 2026). If the jam started
   later, ask the organisers whether reusing them is allowed; in any case they must be declared as
   non-original pre-jam work in `docs/ASSETS_DECLARATION.md` (already listed there).
2. **AI declaration** — code written with Claude and any AI-generated model/texture/sound must be declared.
   Keep `docs/ASSETS_DECLARATION.md` updated in every PR.
3. **Characters owned by others** — Spider-Man, the Grinch, Rudolph, Frosty: keep the names (risk of
   takedown when published) or use the parody names in `docs/ROSTER.md`. Real people: satirical, stylised
   caricatures only.
4. **Build target** — Windows .zip (Forward+ can't run in the browser build). Repo must be visible to the
   judges at submission (it is private now).

## Definition of done (every task)
Runs without script errors (`bash tools/godot.sh run ...`), meets its acceptance test, 60 fps budget
holds (`--bench`), assets declared, PR merged into `main`.

---
## M0 — Foundation (do first; unblocks everything)
- [ ] **T0.1 (A) Contracts + project setup** — `fighters/core/` stubs of every class in ARCHITECTURE
  (CharacterDef, AbilityDef, AbilityEffect, HitInfo, Hitbox, Fighter with movement only), input map +
  autoload `Net` in `project.godot`, `run/main_scene` = `res://ui/boot.tscn`, empty `modes/session.tscn`
  that loads Feed + Ottawa level and spawns one Fighter at the SpawnPoint.
  *Accept:* walk/super-jump around Ottawa with a capsule fighter; old sandbox still runs.
- [ ] **T0.2 (B) UI flow skeleton** — `ui/`: boot (flashing-lights/violence warning), main menu, lobby,
  character select (grid of 11 portraits, placeholders ok), results; wired to `Net` signals (use a stub
  `Net` until T0.3 lands). *Accept:* click through Menu → Host → Select → loads `modes/session.tscn`.
- [ ] **T0.3 (A) Net session** — `net/`: host/join (ENet), UPnP + join code, players dict, character
  choice sync, `MultiplayerSpawner` of fighters in the session, movement sync.
  *Accept:* two instances on one PC (and two PCs on LAN) see each other running and jumping.
- [ ] **T0.4 (B) Dummy fighter + first ability path** — `fighters/roster/dummy/` with 3 placeholder
  abilities (punch hitbox, projectile, AoE) using `AbilityEffect` + `Hitbox`; `vfx/` first shared
  effects (hit spark, explosion, shockwave). *Accept:* abilities cast, show VFX on both peers.

## M1 — Playable 1v1 (LAN)
- [ ] **T1.1 (A) Combat core** — `fighters/core/`: request_cast → host validation → effect on all peers,
  cooldowns, hp/percent, knockback scaling, stun, dash, glide, KO + respawn (`modes/sandbox_mode.gd`),
  hitstop + camera shake. *Accept:* 1v1 dummy vs dummy on LAN, KOs counted on both screens.
- [ ] **T1.2 (A) ActionCamera** — `fighters/core/action_camera.gd`: third-person orbit with collision,
  wheel zoom, V first/third person, ultimate push-in. *Accept:* never clips through buildings.
- [ ] **T1.3 (B) HUD** — `ui/hud.*`: hp/percent, 3 ability icons with cooldown sweeps, KO feed,
  scoreboard on Tab, join code display for host. Reads `Fighter.get_telemetry()`.
- [ ] **T1.4 (A) Humanoid rig + animation library** — shared skeleton, retargeted animations (idle, run,
  jump, fall, dash, hit, KO, attack1-3), AnimationTree on Fighter driven by state. Declare sources.
- [ ] **T1.5 (B) First two real fighters** — `roster/santa/` and `roster/tungtung/` complete (model,
  portrait, 3 abilities + VFX + sfx per ROSTER.md). *Accept:* Santa vs Tung Tung 1v1 is fun.

## M2 — Content (parallel; one folder per character, no conflicts)
- [ ] **T2.1 (A) Roster part A** — `roster/grinch`, `roster/rudolph`, `roster/frosty`, `roster/spiderman`
  (incl. web-swing), `roster/carney`.
- [ ] **T2.2 (B) Roster part B** — `roster/cena`, `roster/trump`, `roster/kim`, `roster/jensen`.
- [ ] **T2.3 (A) NPCs** — `npc/`: AIController (wander on sidewalks/roofs, detect, fight with abilities,
  flee at low hp), NPC spawner (host only, ~6 NPCs), Carney patrols Parliament Hill. *Accept:* two NPCs
  meeting in the street fight visibly; players can join in.
- [ ] **T2.4 (B) Christmas Ottawa** — `world/christmas/` + `looks/`: snow on ground/roofs (global `snow`
  uniform), falling snow, Christmas lights along roof edges and lamp posts, a big tree on Parliament
  Hill, decorations at the Rideau Centre, presets `snowy_day` and `christmas_eve`. *Accept:* reads as
  Christmas from street and rooftop, 60 fps.
- [ ] **T2.5 (B) Audio** — `audio/`: music loop, per-ability sfx, hit/KO sfx, UI sounds (CC0, declared).

## M3 — Polish and submission
- [ ] **T3.1 (A) Performance + netcode pass** — 2 players + 6 NPCs + ultimates at 60 fps; interpolation
  of remote fighters; disconnect handling.
- [ ] **T3.2 (B) Menus polish + settings** — volume, sensitivity, quality (`--quality` presets), name.
- [ ] **T3.3 (A+B) Playtest + balance** — cooldowns/damage in each `character.tres`.
- [ ] **T3.4 (A) Build + submission** — Windows export to `build/`, .zip, README for judges,
  `docs/ASSETS_DECLARATION.md` complete (originals vs non-original vs AI), make repo public/shared.

## Order and parallel work
A: T0.1 → T0.3 → T1.1 → T1.2 → T1.4 → T2.1 → T2.3 → T3.1 → T3.4
B: T0.2 → T0.4 → T1.3 → T1.5 → T2.2 → T2.4 → T2.5 → T3.2
B can start T0.2 immediately with a stub `Net`; T0.4 needs T0.1's class stubs (pull `main` first).
