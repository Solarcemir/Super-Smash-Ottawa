# Super Smash Ottawa

A multiplayer Christmas brawler in snowy Ottawa, made for a Christmas game jam (built on our pre-jam
"Riven" engine work). Pick one of 11 fighters, host or join over LAN / join code, super-jump across
rooftops and fight other players and NPC brawlers with 3 abilities each. Mark Carney guards Parliament.

| Doc | What |
|---|---|
| [docs/TASKS.md](docs/TASKS.md) | who does what, what is done, what is open |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | folders, code contracts, multiplayer model, ability toolkit |
| [docs/ROSTER.md](docs/ROSTER.md) | every character's abilities |
| [docs/ASSETS_DECLARATION.md](docs/ASSETS_DECLARATION.md) | jam requirement: every asset, pre-jam work and AI use |
| [CLAUDE.md](CLAUDE.md) | short rules for AI assistants working on the repo |

## Quick start (fresh clone or after `git pull`)
Requirements: a Vulkan GPU (tested on an RTX 4070 Laptop), Python 3.8+, ~3 GB free disk.
On Windows, use Git Bash for the `bash` commands.

```bash
git clone https://github.com/Solarcemir/Super-Smash-Santa.git && cd Super-Smash-Santa   # repo keeps its first name
python tools/setup.py          # first time only: portable Godot 4.7.2 into tools/godot + first import
```
After a `git pull`, the next run re-imports changed assets automatically (first launch can take a minute).

**Play**
- Windows: double-click **`Play.bat`** (full game: warning screen → menu → lobby → character select → fight → results;
  on the `arkesh/play-together` branch it uses the light OpenGL mode for Intel Arc — on an RTX use **`Play_Ultra.bat`**)
  or **`Play_Quick.bat`** (straight into a fight as Santa, with NPCs).
- Any OS: `bash tools/godot.sh run` (full game) or `bash tools/godot.sh run -- --session --character=santa`.
- Editor: `tools/godot/Godot_v4.7.2-stable_win64.exe --path game -e`.

**Multiplayer**: one player picks *Host* in the menu and shares the join code shown in the lobby; the others
pick *Join* and type it. Everyone must run the **same version** (same build / `git pull`): a different
version is refused with a message. In the character select the host also picks the NPC brawlers
(specific fighters, + N random, Carney on/off).

**Security / network**: by default the game opens **no port on your router** (UPnP is off) — it works on the
same LAN/Wi-Fi. To play over the internet, the safest way is a private VPN like **Tailscale** (encrypted, no
open ports): join with the host's Tailscale IP. `--upnp` opens UDP 7777 on the router while hosting (removed
when you leave) — only use it with people you trust. When Windows Firewall asks, allow **Private networks**
only. The host validates what peers send (version, names, fighter ids, aim) and remote object decoding is
off, so peers can only send game inputs. Two copies on one PC, without the menus:
```bash
tools/godot/Godot_v4.7.2-stable_win64_console.exe --path game -- --host --character=santa
tools/godot/Godot_v4.7.2-stable_win64_console.exe --path game -- --join=127.0.0.1 --character=kim
```

## Controls
| Key | Action |
|---|---|
| W A S D + mouse | move (camera-relative), orbit the camera; wheel = zoom |
| Space | super jump (rooftop to rooftop); again in the air = air jump; hold while falling = glide; Spider-Elf out of air jumps = web-zip to the wall ahead |
| Shift | dash (invulnerable for a moment) |
| Left mouse | basic attack / combo |
| Q or right mouse | power ability (cooldown) |
| R | ultimate (20 s cooldown) |
| F / C | skill 4 (leap slam) / skill 5 (themed barrage) |
| G | **NUKE** — earned every 2 KOs: a bomb falls where you aim and KOs everyone around (not you) |
| E | get in / out of a vehicle or mount (tanks, helicopters, planes and Christmas dinosaurs by Parliament) |
| Enter | chat (type **Merry Xmas!** for infinite nukes, 1 s apart — a GTA-style cheat) |
| V | first / third person |
| Tab (hold) | scoreboard |
| L | cycle the look (golden snow, snowy day, Christmas eve, night...) |
| Esc | menu: Resume / Restart match / Main menu / Quit |

**Vehicles** (by Parliament): tank (drive, LMB cannon, Q machine gun), helicopter (Space up, Shift down,
LMB rockets, Q minigun), plane (always flying, W/S speed, Space climb, Shift dive, LMB homing missiles,
Q bomb). Half damage inside; a KO sends the vehicle back to its pad. NPCs ride them too.

**Christmas dinosaurs** (ride on top): T-rex (runs and jumps, LMB chomp, Q roar that stuns), pterodactyl
(flies like the helicopter, LMB ornament-egg bombs, Q screech), giant brontosaurus (14 m, LMB mega stomp,
Q tail whip). Giant presents (jump on them), candy canes, ornaments and snowmen fill Parliament Hill.

**Match settings** (host, in the character select): duration (2-10 min or endless), mode (free for all or
**teams** — every player picks a side with *< RED TEAM* / *BLUE TEAM >*, no friendly fire, Carney fights
everyone), NPC fighters (click an NPC: off -> red -> blue). Only one NPC per team may ride a vehicle or
dinosaur, and only after the first minute.

**The ending** (~15 s, Esc skips): the winners make it inside Parliament (a Christmas House of Commons)
where the real Santa Claus is waiting... until he pulls off his head. Losers get their own (very bad)
Christmas. Preview: `-- --session --cinematic=win` or `--cinematic=lose`. On screen: arrows to the nearest enemies, a red wedge towards whoever hits you, nameplates with
HP bars, damage numbers and a crosshair that turns red over an enemy.

Damage raises your percent; the higher it is, the further hits launch you (Smash-style). You are KO'd at
0 HP or when launched out of the map; you respawn after 3 s on the start ring or a famous rooftop.
Matches last 5 minutes; most KOs wins.

## The roster
| Fighter | Basic / Power / Ultimate |
|---|---|
| Santa | Ho-Ho-Hook / Present Grenade / Naughty-List Lasers |
| Grinch | Grabby Claws / Stole Your Christmas / Heart Grew Three Sizes |
| Tung Tung Tung Sahur | Tung / Home Run / Wake-Up Call |
| Rudolph | Antler Jab / Nose Beam / Lead the Sleigh |
| Frosty | Snowball Volley / Carrot Missile / Hard Freeze |
| Spider-Elf | Web Jab / Web Yank / Christmas Lights Web |
| John Cena | Five Knuckle Shuffle / You Can't See Me / Attitude Adjustment |
| Donald Trump | Tremendous Slap / Build the Wall / Tariff Storm |
| Kim Jong-un | Supreme Clap / Rocket Man / Grand Toy Parade |
| Mark Carney (NPC at Parliament) | Elbows Up / Rate Cut / Counter-Tariffs |
| Jensen Huang | Leather Jacket Whip / The More You Buy / RTX ON |

Characters based on real public figures are stylised satirical caricatures (jam rule).

## Command-line arguments (after `--`)
| Arg | What |
|---|---|
| `--session` | skip the menus, go straight to a fight |
| `--character=<id>` | santa, grinch, tungtung, rudolph, frosty, spiderman, cena, trump, kim, carney, jensen, dummy |
| `--host` / `--join=<ip or code>` / `--upnp` | multiplayer without the menus / open UDP 7777 on the router (off by default) |
| `--npcs=<n>` / `--no-carney` | NPC brawlers (default 4 random, or what the host picked in character select; they stay around the players) / no Carney |
| `--match-time=<s>` | match length (default 300; 0 = endless) |
| `--dummy=<id>` | a training target in front of you |
| `--look=` | golden_snow (default), snowy_day, christmas_eve, golden, blue_hour, noon, overcast_wet, night_rain |
| `--quality=` | low, high, ultra (default auto) |
| `--char-style=anime` / `--no-forestry` | old toon-shaded fighters / no park trees and grass |
| tools | `--shot=`, `--cam=at:x,y,z,yaw`, `--bench=15 --out=`, `--wait=` (see `game/tools/cli.gd`) |

## Build the .exe
```bash
python tools/setup.py --templates        # once: export templates
bash tools/godot.sh raw --headless --export-release "Windows Desktop" ../build/SuperSmashOttawa.exe
```
`build/` is not committed (the exe is ~600 MB with everything embedded).
Submission zip (exe + judges' README + safe-mode launcher + credits): `python -I tools/make_submission.py .` -> `build/SuperSmashOttawa_submission.zip`.

## How it is built
```
game/
  modes/          launcher, session (the fight: spawning, KOs, scores, match clock, NPC spawner)
  net/            Net autoload: ENet host/join, join codes, UPnP
  fighters/core/  Fighter, abilities toolkit (Fx, Projectile, Hitbox), camera, animation, materials, tests
  fighters/roster/<id>/   model.glb + portrait + character.tres + <id>_fx.gd (3 abilities)
  npc/            NpcBrain: drives NPC fighters through the same input as players
  ui/ vfx/ audio/ HUD, menus, shared VFX, sounds + music (all procedural / original)
  world/city/     Ottawa built from OpenStreetMap at load; world/christmas/ snow, lights, park forest
  looks/          time-of-day presets; signal/ camera feed (upscaling, grade)
factory/characters/  charkit: Blender scripts that build every fighter model (see its README)
tools/            godot.sh (serialized runner), setup.py, contact_sheet.py
```
The old Riven sandbox (drone / walker / car, forest level) still runs:
`bash tools/godot.sh run -- --level=forest --rig=walker` (`Jugar_*.bat`).

## Tests (must stay green)
```bash
bash tools/godot.sh run res://fighters/core/test/core_tests.tscn --resolution 960x540     # 9 movement/combat checks
bash tools/godot.sh run res://fighters/core/test/roster_tests.tscn --resolution 960x540   # 48: every ability lands
bash tools/godot.sh run --resolution 1920x1080 -- --session --npcs=4 --bench=12 --out=../shots/b.json
```

## Data, assets and licences
- 3D assets and textures: Poly Haven and ambientCG, **CC0**; animations: Quaternius UAL, **CC0**.
- City data: © OpenStreetMap contributors, **ODbL** (credit shown in game); terrain: AWS Terrain Tiles.
- Music: public-domain melodies (Jingle Bells, Silent Night) arranged and synthesized by our scripts.
- Everything else is ours; code written with Claude (Anthropic) is declared in docs/ASSETS_DECLARATION.md.
