# Fatal-Beat

EVERY BEAT IS YOUR LAST.

A top-down zombie survival game set in a post-apocalyptic city, in the style of Call of Duty: Zombies. Built with Godot 4.7. Rhythm and music elements are planned, but not in the game for now.

## Story

A musician is on the way to a show when the tour bus crashes. He falls into a coma. While he is out, a zombie virus spreads and infects humanity. He wakes up in an abandoned hospital, in a city that has fallen, and the only thing he still has is his music. To survive the apocalypse he has to fight to the beat.

## How a game works

1. **First launch** asks the player's name (the account name, shown in the top right corner of the menus).
2. **Main menu:** SOLO, MULTIPLAYER (coming in a future update), CREDITS, QUIT.
3. **Solo:** pick the MAP and the DIFFICULTY (EASY, MEDIUM or HARD). The panel shows the map and its records at every difficulty (best round and score).
4. **The game.** The player wakes up at the hospital with 500 points and the Service Pistol; the rest of the city is closed off by barricades. Zombies come out of the dark doorways of the buildings in rounds that get harder and harder: more zombies, more health, faster, and new kinds as the rounds go by (leapers from round 3, spitters from round 5, tanks from round 7). Every 10th round THE HEADLINER, the mini-boss, joins the horde; the round only ends when it falls, and it drops a Max Ammo. There are 10 seconds between rounds.
5. **Points are the money:** 10 per hit and 60 to 250 per kill (by kind, 1500 for THE HEADLINER). They buy:
   - **Wall weapons:** guns chalked on the building walls (walk up and press F). Buying one you already carry refills its ammo for half the price.
   - **Barricades:** lines of junk piled across the streets (concrete blocks, sandbags, barbed wire, wrecked cars, barrels, crates, rubble) close off each area of the city. Walk up to one and press F to clear it (750 to 1500): it collapses and the area behind it opens. A barricade between two areas already opened another way comes down by itself. Zombies only come out of the doorways of open areas, and the Mystery Box only moves to spots in open areas.
   - **The Mystery Box** (950): it spins through the weapons and lands on a random one; press F to take it. A pillar of light shows where it is from afar; when it is off screen, a marker on the screen edge and a small arrow around the player point at it. After a few rolls a bear may come out instead: the points come back and the box moves to another open spot.
   The player carries two guns; taking a third one replaces the gun in the hands. Every gun has a magazine and a limited reserve of ammo.
6. **Power-ups** drop from kills now and then (at most four a round): MAX AMMO, INSTA-KILL (30 s), DOUBLE POINTS (30 s) and NUKE (every zombie on the map dies, +400 points).
7. **Game over** when the player dies: the round reached, the score and the stats of the game (kills, points earned, accuracy, barricades cleared, box rolls, mini-bosses killed, time), and NEW RECORD when it beat the best game on that map at that difficulty.

The **score** (records) is every point earned, times the difficulty. Not in the game yet: the perk machines (their effects are already in `scripts/game/perks.gd`, see `Game.has_perk()`), the upgrade machine, multiplayer, and the rhythm and music.

| Difficulty | Zombie health | Damage taken | Horde | Speed | Score |
|---|---|---|---|---|---|
| EASY | ×0.7 | ×0.6 | ×0.75 | ×0.9 | ×0.75 |
| MEDIUM | ×1 | ×1 | ×1 | ×1 | ×1 |
| HARD | ×1.3 | ×1.3 | ×1.25 | ×1.12 | ×1.5 |

HARD also makes zombies attack more often. Everything permanent (name, records, lifetime stats) is saved in `user://save.cfg`.

### The map

There is one map, **THE CITY**: the whole city, split into eight areas by barricades across the streets (the West Street, the Boulevard, the East Street, the passage east of the plaza and the median of the avenue). The game starts in the HOSPITAL GROUNDS.

| Area | Opens from (price) |
|---|---|
| HOSPITAL GROUNDS | start |
| OLD FACTORY | Hospital grounds (750) |
| SURVIVOR CAMP | Hospital grounds (1000), Central plaza (1000) |
| CENTRAL PLAZA (with the apartments) | Hospital grounds (1000), Survivor camp (1000) |
| RESIDENTIAL BLOCK | Old factory (1000), Central plaza (1000) |
| THE SCHOOL | Central plaza (1250), Survivor camp (1250) |
| ARMY CHECKPOINT | Survivor camp (1250) |
| GAS STATION | The school (1500), Army checkpoint (1500) |

To add a map, create a `.tres` in `data/maps/` with the `MapData` script (see `01_city.tres`): the play area (`bounds`, world px), where the player starts, its areas (`areas`: id, name and rectangle, the first one is the start) and the barricades between them (`barricades`: the two ends of the line, the price and the two areas it separates), the Mystery Box spots it uses (`spot_id` of the `MysteryBoxSpawn` markers of the city) and the wall weapons (weapon, building, position and height on the facade, optional size, price). No code changes needed. The round numbers (zombie count, health, speed, mix, spawn pace, mini-boss) are all in `scripts/rounds/rounds.gd`; the weapon rules (starter, box pool and weights, ammo reserves) in `scripts/game/arsenal.gd`.

## Running

Open the project in Godot and press F5. The game starts at the name screen on the first launch, then the main menu. The game scene is `scenes/maps/city_playtest.tscn`; running it on its own (F6) uses the last map.

| Action | Input |
|---|---|
| Move | WASD / arrows / left stick |
| Aim | Mouse (hold right button to zoom in) |
| Slide | Space / pad A |
| Shoot | Left mouse button |
| Reload | R |
| Switch weapon | Mouse wheel / Q / E |
| Buy / use (wall weapons, barricades, Mystery Box) | F / pad X |
| Menus: select / change / confirm / back | W S / A D / Enter / Esc |
| Pause (resume, restart, quit to menu) | Esc |
| Debug: spawn walker / tank / leaper / spitter | F1 / F2 / F3 / F4 |
| Debug: end the round / +5000 points / drop a power-up | F5 / F6 / F7 |

## Zombies

Zombies come out of the dark doorways around the player (a pair of eyes lights up first), or crawl out of the ground when no door is free. Zombies left far behind run to catch up, and the last zombies of a round run at the player.

| Type | Art | Behavior |
|---|---|---|
| Walker | `Zombie1` | The common one: shambles in and claws. |
| Leaper | `Zombie4` | Fast and fragile; crouches and pounces. Shoot it in the air to knock it down. From round 3. |
| Spitter | `Zombie3` | Keeps its distance and spits goo that leaves a burning, slowing acid pool. From round 5. |
| Tank | `Zombie2` | Big and tough; winds up and charges. Hitting a wall stuns it. From round 7, one or two at a time. |
| THE HEADLINER | `Zombie2` | The mini-boss of every 10th round, tougher each time. Charges, and every few seconds slams the ground (a red ring warns a second ahead). Drops a Max Ammo. |

Health regenerates after a few seconds without damage.

## Project structure

```
assets/
  fonts/           Jersey 10 pixel font (OFL, license in OFL.txt), the game font
  guns/            weapon sprites (one static image per gun, facing right)
  maps/            tile and prop sheets for the city
    generated/     textures produced by the city generator (do not edit)
  music/           songs kept for the future rhythm mode (not used by the game now)
  player/          player animation sheets
  zombies/         zombie animation sheets (one folder per type)
  shaders/         canvas shaders (fog, edge fog, vignette, screen punch, edge pulse, hit flash, chalk)
  ui/cursor/       crosshair sheet
data/
  maps/            one MapData .tres per map (play area, areas, barricades, start, Mystery Box spots, wall weapons)
scenes/
  maps/            city map, game (city_playtest) and preview scenes
    poi/           perk machine (set dressing for now) and Mystery Box spot markers
    fx/            shared map resources (light texture)
  player/          player scene
  ui/              crosshair and the menu screens (name entry is the main scene)
scripts/
  maps/            city generator, prop catalog, map data and catalog, map helpers, falling ash and the game setup
  fx/              pixel-art texture generators, synthesized sound effects and the visual heartbeat (Pulse)
  game/            session (Game), save, weapon rules (Arsenal), perk effects, difficulty table, light beacon
  rounds/          Round Director, round numbers, spawn service, map areas and barricades, Mystery Box, wall weapons, power-ups, "press F" finder
  player/          movement, slide, camera and aim line
  zombies/         zombie types (and the boss), behavior, spit and doors
  weapons/         weapon catalog, weapon handling and weapon effects
  ui/              crosshair, HUDs and the menu screens (MenuScreen base)
```

### Visual style

Everything follows the pixel art: one art pixel is about 2 world px (3 screen px at the default zoom). Effects use flat tones, hard edges and ordered dithering instead of smooth gradients (`scripts/fx/pixel_art.gd`, and the fog, vignette and pulse shaders). Text uses the Jersey 10 pixel font (project default font) at multiples of 10 px so it stays crisp.

Feedback while playing: zombies flash on every hit, damage numbers rise from them (hits in quick succession add up; killing hits are gold), a pixel heart beside the health bar beats (a fixed, purely visual heartbeat: `Pulse`), and markers on the screen edge point at nearby zombies off screen and at the Mystery Box. Every sound (guns, hits, kills, reloads, slides, explosions, the boss, the rounds, the Mystery Box, barricades, power-ups, the menus) is synthesized at startup by the `Sfx` autoload (`scripts/fx/sfx.gd`), so the game uses no audio files.

### Autoloads

- `Save` (`scripts/game/save_manager.gd`): permanent profile (name, last map and difficulty, records per map and difficulty, lifetime stats).
- `Game` (`scripts/game/game.gd`): session: map and difficulty of the next game, game stats, perks held, finishing a game once (records), scene changes.
- `Cursor` (`scenes/ui/cursor.tscn`): animated crosshair and reload ring.
- `WeaponFX` (`scripts/weapons/weapon_fx.gd`): muzzle flashes, tracers, casings, explosions and screen punch.
- `Sfx` (`scripts/fx/sfx.gd`): synthesized sound effects.

### Zombie doors

The doorways zombies use are listed per building in `scripts/zombies/zombie_doors.gd` (measured on the building art), so they follow the buildings when the map is regenerated. A new building with a dark door needs an entry there.

### Regenerating the city

`scenes/maps/city.tscn` and the files in `assets/maps/generated/` are generated by a script. Do not edit them by hand. To rebuild the map, run this from the project folder:

```
godot --headless --path . --script res://scripts/maps/build_city.gd
```
