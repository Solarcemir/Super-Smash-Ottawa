> For the jam game, the binding multiplayer plan is in `docs/ARCHITECTURE.md` ("Multiplayer model"). This file is background.

# Multiplayer — design notes (NOT implemented yet)

Status: planned. The team is building the UI first. Nothing in the code is networked today.
This file records what the current architecture already gives us and what must change, so new code
doesn't make multiplayer harder.

## Target
Co-op: several players in the same world (forest or Ottawa), each as a drone, walker or car, seeing
each other, with shared weather/time of day and shared breakable street furniture.

## Recommended approach
- Godot high-level multiplayer (`MultiplayerAPI`) with `ENetMultiplayerPeer` (LAN / direct IP). Steam or
  WebRTC peers can be swapped in later without changing game code.
- **Host-authoritative**: one player hosts (listen server). The host owns shared state (breakables,
  props, weather); each client owns its own rig's input.
- `MultiplayerSpawner` under the world root spawns rigs; a `MultiplayerSynchronizer` per rig replicates
  transform, velocity, rig kind and a small telemetry subset at ~20–30 Hz, with interpolation on
  remote copies (physics interpolation is already on project-wide).

## What already helps
| Area | Why it is multiplayer-friendly |
|---|---|
| Worlds | Built locally from data with fixed seeds: forest (`world/terrain_gen.gd`, `world/scatter.gd`, `world/species.gd`) and city (`world/city/*` from `cities/<name>/city.json`). Every client builds the identical world; only dynamic state needs syncing. |
| Rigs | Input is separated from simulation: every rig (`core/drone_rig.gd`, `physics/walker/walker_rig.gd`, `physics/vehicle/car_rig.gd`) has `set_virtual_input(dict)`. Remote players can be driven by replicated input or by state snapshots. |
| Cameras | The analog feed (`signal/feed.*`) is a per-viewer view layer. Remote players need no feed. |
| Physics layers | Fixed numbering (see `docs/AGENTS.md`): remote players can go on layer 3 `player` or 5 `npc`. |
| Quality / Cli | Purely local (`core/quality.gd`, `tools/cli.gd`); keep them out of netcode. |

## What must change
1. **`core/main.gd` assumes one local rig** (`rig`, Tab switching, PilotAntenna, map geofence, fall
   rescue). Move this into a `PlayerManager` holding N players with a local player id; geofence and
   rescue run on whoever has authority over that rig.
2. **Car physics** (`RigidBody3D` on Jolt) is not deterministic. Simplest co-op model: each client
   simulates its own car and replicates state; the host only validates. Remote cars are kinematic
   interpolated copies (no local physics) to avoid fighting.
3. **Breakables** (`physics/breakables/breakable_field.gd`): give every instance a stable network id
   (field/tile + index). The host decides breaks and sends `break(id, impulse)` by RPC; clients
   spawn the debris locally (debris itself need not be synced).
4. **Props** (`physics/props/`): host-owned; sync only awake props, or keep them local-only cosmetic.
5. **Look / weather** (`looks/look_controller.gd`, global shader uniforms `wetness`, `rain`, `night`):
   the host sets the preset and replicates its name; clients apply it locally.
6. **Signal model**: per local drone pilot only (already local).
7. **Testing two instances**: `tools/godot.sh` serializes Godot runs with a lock (good for automated
   tests, bad for multiplayer). For MP testing run the binary directly, e.g.
   `GODOT_BIN=... "$GODOT_BIN" --path game -- --host` and a second `... -- --join=127.0.0.1`.

## Suggested files (when we start)
`game/net/net_session.gd` (host/join/leave, ENet), `game/net/player_manager.gd`,
`game/net/player_state.gd` (synchronizer config), and UI hooks in the menu the team is building.
