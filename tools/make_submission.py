"""Builds build/SuperSmashOttawa_submission.zip from build/SuperSmashOttawa.exe + judges' docs and credits."""
import pathlib, sys, zipfile

ROOT = pathlib.Path(sys.argv[1])
BUILD = ROOT / 'build'
EXE = BUILD / 'SuperSmashOttawa.exe'
OUT = BUILD / 'SuperSmashOttawa_submission.zip'
TOP = 'SuperSmashOttawa/'

README = r"""SUPER SMASH OTTAWA
==================
A Christmas multiplayer brawler in a snowy, real-world Ottawa (built from OpenStreetMap).
Pick one of 11 fighters, super-jump across Parliament Hill, fight friends and NPC brawlers, ride tanks,
helicopters, planes and Christmas dinosaurs, earn a nuke with 2 KOs... and find out who is really behind
Santa's beard when you win.

WARNING: flashing lights and rapidly flickering effects; cartoon violence. Characters based on real public
figures are stylised satirical caricatures and do not represent the views of those people.


HOW TO RUN (Windows 10/11, 64-bit)
----------------------------------
- Double-click SuperSmashOttawa.exe  (Vulkan; best on a dedicated GPU, e.g. RTX).
- If the game crashes or the screen goes black on start (Intel / older GPUs), use Play_SafeMode.bat
  (OpenGL renderer, low quality, fewer NPCs).
- First launch builds the city (~10-20 s) and caches the park forest; later launches are faster.
- The game caps itself at 90 fps.


PLAY
----
Solo: Main menu -> Host game -> pick a fighter -> Lock in -> Start match. NPC brawlers fight with you.
Multiplayer (same Wi-Fi / LAN): one player hosts and shares the JOIN CODE shown in the lobby; the others
choose Join game and type it. Everyone must run this same build.
Over the internet: the safest way is a free private VPN such as Tailscale (join with the host's Tailscale IP).
By default the game opens NO port on your router. If Windows Firewall asks, allow "Private networks" only.

Match settings (the host, in the character select):
- Duration: 2 / 3 / 5 / 8 / 10 minutes or endless.
- Mode: Free for all, or Teams - every player picks a side ("< RED TEAM" / "BLUE TEAM >"), no friendly fire.
- NPC brawlers: click a fighter to add it as an NPC (in teams: off -> red -> blue), + N random, Carney on/off.


CONTROLS
--------
WASD + mouse ... move, aim / orbit the camera (wheel = zoom)
Space .......... jump; again in the air = higher air jump; hold while falling = glide
Shift .......... dash (briefly invulnerable)
Left mouse ..... basic attack / combo
Q / right mouse  power ability
R .............. ultimate (20 s cooldown)
F / C .......... skill 4 (leap slam) / skill 5 (themed barrage)
G .............. NUKE - earned every 2 KOs: a bomb falls where you aim and KOs everyone around (not you)
E .............. get in / out of a vehicle or mount (by Parliament)
Enter .......... chat   (cheat: type  Merry Xmas!  for infinite nukes, one per second)
Tab (hold) ..... scoreboard
V .............. first / third person
Esc ............ menu: Resume / Restart match / Main menu / Quit

On screen: arrows to the nearest enemies, a red wedge showing where hits come from, nameplates with HP,
damage numbers, and a crosshair that turns red over an enemy. Damage raises your % (Smash-style): the higher
it is, the further you fly. KO at 0 HP or when launched off the map; respawn after 3 s.

Vehicles and mounts (E, next to Parliament):
- Tank: drive; LMB cannon, Q machine gun.
- Helicopter: Space up, Shift down; LMB rockets, Q minigun.
- Plane: always flying; W/S speed, Space climb, Shift dive; LMB homing missiles, Q bomb.
- T-rex (runs, jumps; chomp / roar), pterodactyl (flies; ornament bombs / screech),
  giant brontosaurus (14 m; mega stomp / tail whip). You ride on top. Half damage while riding.


THE FIGHTERS
------------
Santa, the Grinch, Tung Tung Tung Sahur, Rudolph, Frosty, Spider-Elf, John Cena, Donald Trump,
Kim Jong-un, Jensen Huang, and Mark Carney (guards Parliament as an NPC). 5 abilities each.


CREDITS AND DECLARATION (full list in the CREDITS folder)
---------------------------------------------------------
Made by a two-person team for a Christmas game jam, on our own pre-jam engine work ("Riven": the
OpenStreetMap city builder, camera/lighting pipeline and physics), declared as pre-jam work.
- Engine: Godot 4.7.2 (MIT), Jolt Physics (MIT). Tools: Blender (procedural character builds).
- AI: code was written with Claude (Anthropic). Character models, music and sound effects were generated
  procedurally by our own scripts (no third-party audio; melodies Jingle Bells and Silent Night are public
  domain).
- 3D assets / textures / HDRIs: Poly Haven and ambientCG (CC0). Animations: Quaternius Universal
  Animation Library (CC0).
- Map data (C) OpenStreetMap contributors, ODbL. Terrain: AWS Terrain Tiles (Mapzen; SRTM/USGS and other
  open sources).
Source code: https://github.com/Solarcemir/Super-Smash-Santa
"""

SAFE_BAT = ('@echo off\r\n'
            'rem Super Smash Ottawa - safe mode for Intel / older GPUs: OpenGL renderer, low quality, fewer NPCs.\r\n'
            'cd /d "%~dp0"\r\n'
            'start "" "%~dp0SuperSmashOttawa.exe" --rendering-method gl_compatibility -- --quality=low --no-forestry --npcs=2\r\n')

assert EXE.exists(), EXE
with zipfile.ZipFile(OUT, 'w', compression=zipfile.ZIP_DEFLATED, compresslevel=6) as z:
    z.write(EXE, TOP + 'SuperSmashOttawa.exe')
    z.writestr(TOP + 'README.txt', README.replace('\n', '\r\n'))
    z.writestr(TOP + 'Play_SafeMode.bat', SAFE_BAT)
    for src, name in [('docs/ASSETS_DECLARATION.md', 'ASSETS_DECLARATION.md'), ('game/assets/CREDITS.md', 'assets_CREDITS.md'),
                      ('game/cities/CREDITS.md', 'cities_CREDITS.md'), ('game/cities/ottawa/ATTRIBUTION.md', 'ottawa_ATTRIBUTION.md')]:
        z.write(ROOT / src, TOP + 'CREDITS/' + name)
with zipfile.ZipFile(OUT) as z:
    bad = z.testzip()
    print('zip ok' if bad is None else 'CORRUPT: ' + bad)
    for i in z.infolist():
        print('%10d  %s' % (i.file_size, i.filename))
print('size MB', round(OUT.stat().st_size / 1048576, 1))
