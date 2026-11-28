# Roster — characters and abilities

Every fighter: super jump (rooftop to rooftop), 1 air jump, dash with i-frames, hold-jump glide.
Slots: **Basic** (left mouse, ~0.4–0.8 s), **Power** (Q / right mouse, 6–12 s), **Ultimate** (R, 45–70 s).
Numbers are starting values — tune in each `character.tres`. Each character folder:
`game/fighters/roster/<id>/` (see docs/ARCHITECTURE.md).

> **Names / IP (team decision, see docs/TASKS.md "Decisions"):** Spider-Man (Marvel), the Grinch
> (Dr. Seuss), Rudolph and Frosty are owned characters. Santa is public domain. Public figures are fine
> as clearly satirical, stylised caricatures (no photoreal faces, no gore). Safer jam names are listed
> in brackets if you want them.

| id | Character | Colour | Role |
|---|---|---|---|
| santa | Santa Claus | red + gold | all-rounder |
| grinch | The Grinch [The Grumch] | sickly green + purple | thief / trickster |
| tungtung | Tung Tung Tung Sahur | wood brown + orange fire | heavy bruiser |
| rudolph | Rudolph [Blinky the Reindeer] | red nose glow + night blue | ranged / blinder |
| frosty | Frosty [Snowbert] | ice blue + white | zoner / control |
| spiderman | Spider-Man [Spider-Elf] | red + blue + string lights | mobility / grabs |
| cena | John Cena | green + orange | grappler |
| trump | Donald Trump | gold + red | builder / area denial |
| kim | Kim Jong-un | black + firework red | explosives |
| carney | Mark Carney (Parliament NPC) | maple red + white | defender / reflector |
| jensen | Jensen Huang | NVIDIA green + black leather | summoner / buffs |

---

### Santa Claus — `santa`
- **Basic — Ho-Ho-Hook:** 3-hit candy-cane combo; 3rd hit hooks and pulls the target in. Gold sparkle trails.
- **Power — Present Grenade (8 s):** lobs a wrapped gift that bounces twice and explodes into a
  confetti + ribbon shockwave (red/gold/green), launching everyone nearby.
- **Ultimate — Naughty-List Eye Lasers (60 s):** Santa's eyes fire twin red lasers for 3 s, steered with
  the mouse; burns a scorch line in the street; targets hit are marked NAUGHTY (+25% damage taken for 6 s).

### The Grinch — `grinch`
- **Basic — Grabby Claws:** fast swipes; each hit steals an ornament (+10 hp).
- **Power — Stole Your Christmas (10 s):** dashes through a target, puts **their** Power on cooldown and
  gets one free copy of it to use. Green smoke trail.
- **Ultimate — Heart Grew Three Sizes (60 s):** grows 3x for 8 s; stomps make heart-shaped shockwaves;
  ends with the heart bursting into pink hearts that heal him.

### Tung Tung Tung Sahur — `tungtung`
The wooden-log meme with a baseball bat.
- **Basic — Tung:** bat swings; the 3rd consecutive hit ("TUNG-TUNG-TUNG") launches upward.
- **Power — Home Run (9 s):** charged swing (hold up to 1.5 s); a full charge sends the target flying
  across the city with a stadium-light flash, a "HOME RUN!" text pop and crowd-cheer sfx.
- **Ultimate — Wake-Up Call (65 s):** pounds the ground 3 times — three expanding orange shockwaves
  (TUNG… TUNG… TUNG) that stun everyone in 25 m and shatter nearby street furniture (breakables).

### Rudolph — `rudolph`
- **Basic — Antler Jab:** two quick antler pokes, small knockback.
- **Power — Nose Beam (8 s):** the red nose fires a flashlight beam that burns and dims the victim's screen
  briefly (keep it gentle: no strobing; flashing-lights warning covers it).
- **Ultimate — Lead the Sleigh (60 s):** calls a stampede: a line of reindeer charges down the street
  in the aim direction, trampling everyone, with sleigh bells and a red light trail.

### Frosty — `frosty`
- **Basic — Snowball Volley:** rapid ranged snowballs (puffs of snow on impact).
- **Power — Carrot Missile (7 s):** fires his carrot nose as a homing missile; while it regrows (6 s) he
  sneezes small snow bursts.
- **Ultimate — Hard Freeze (60 s):** 15 m blizzard dome; enemies inside become snowmen for 2 s (frozen,
  +50% knockback), then shatter free in an ice burst.

### Spider-Man — `spiderman`
- **Passive:** web-swing between buildings (attach to the nearest facade while airborne).
- **Basic — Web Jab:** 4-hit combo with web flicks.
- **Power — Web Yank (6 s):** web line that pulls an enemy to you, or pulls you to a wall.
- **Ultimate — Christmas Lights Web (60 s):** webs the area with strings of Christmas lights; enemies
  stuck in it are lit up and zapped every 0.5 s for 4 s (no strobe).

### John Cena — `cena`
- **Basic — Five Knuckle Shuffle:** 5-hit punch combo.
- **Power — You Can't See Me (12 s):** truly invisible to other players for 4 s (faint shimmer only);
  his next hit deals +50%. Original trumpet sting sfx (do not use his real theme music).
- **Ultimate — Attitude Adjustment (60 s):** grabs the nearest enemy, lifts, slams them through the street
  leaving a crater; camera push-in and slow-motion for 0.5 s.

### Donald Trump — `trump`
- **Basic — Tremendous Slap:** wide open-hand slap, big pop text "TREMENDOUS".
- **Power — Build the Wall (10 s):** raises a golden wall in front of him that blocks projectiles and
  bounces enemies ("and Ottawa paid for it" text).
- **Ultimate — Tariff Storm (65 s):** giant "TARIFF 25%" price tags rain down on an area; each hit makes
  the victim's cooldowns 25% longer for 8 s. Rivalry voice lines with Carney.

### Kim Jong-un — `kim`
- **Basic — Supreme Clap:** applause shockwave in front of him.
- **Power — Rocket Man (9 s):** rides a firework rocket across the sky and crash-lands in a firework burst.
- **Ultimate — Grand Toy Parade (65 s):** a marching column of giant Christmas tin-toy soldiers and a toy
  tank parades forward, knocking everyone aside, confetti and drums.

### Mark Carney — `carney` (NPC that lives in Parliament; optionally playable later)
- **Behaviour:** patrols Parliament Hill (Centre Block lawn); defends it against anyone who attacks
  near it; extra hostile to Trump.
- **Basic — Elbows Up:** hockey body check with a maple-leaf impact.
- **Power — Rate Cut (8 s):** throws a spinning "−0.25%" sign that slices and slows targets for 4 s.
- **Ultimate — Counter-Tariffs (60 s):** maple-leaf shield for 5 s that reflects every projectile back
  at its owner, doubled.

### Jensen Huang — `jensen`
- **Basic — Leather Jacket Whip:** jacket-sleeve whip combo with green sparks.
- **Power — The More You Buy (8 s):** throws a graphics card that splits into more cards on every hit
  ("the more you buy, the more you save").
- **Ultimate — RTX ON (60 s):** everything around him turns chrome-reflective and 3 AI "frame-generated"
  clones appear and copy his attacks for 6 s.

---
## NPC fights
NPC fighters (random roster picks, never the same as a human player at the same time) wander the city;
when two NPCs see each other within 30 m they fight with their abilities (AIController). Players can
join or get dragged in. Carney stays at Parliament.
