# Fatal Z

HOW LONG CAN YOU LAST?

A top-down zombie survival game set in a post-apocalyptic city, in the style of Call of Duty: Zombies. Built with Godot 4.7.

For the team writing the GDD, **[docs/REFERENCIA_GDD.md](docs/REFERENCIA_GDD.md)** (in Portuguese) gathers the design in one place: the pitch, the game loop, the map, and every number of the game as it is in the code (rounds, zombies, weapons, Mystery Box odds, economy and income curve, syringes, power-ups, difficulty), each with the file it comes from.

## Story

A man is heading off on vacation when he has an accident. He falls into a coma. While he is out, a zombie virus spreads and infects humanity. He wakes up in an abandoned hospital, in a city that has fallen, with a pistol and nowhere left to run. To survive the apocalypse he has to hold out, one round at a time.

## How a game works

1. **First launch** types out the story, then asks the hero's name on his hospital wristband: the player names the character (it is also the account name, shown on a dog tag in the top right corner of the menus and over the player in multiplayer).
2. **Main menu:** SOLO, MULTIPLAYER, CONTROLS, SETTINGS, CREDITS, QUIT. SETTINGS (also in the pause menu) holds window or fullscreen, window size, vsync, three volumes, mouse sensitivity and the keys; every change is applied and saved at once (`user://settings.cfg`). SOLO and MULTIPLAYER each show the player's **best run** in that mode: the highest round reached and its score.
3. **Solo:** pick the MAP and START. The panel shows the map and the solo best run on it.
4. **The game.** The player wakes up at the hospital with 500 points and the Service Pistol; the rest of the city is closed off by barricades. Zombies come out of the dark doorways of the buildings in rounds that get harder and harder: more zombies, more health, faster, and new kinds as the rounds go by (leapers from round 3, spitters from round 5, tanks from round 7). Every 10th round PATIENT ZERO, the mini-boss, joins the horde; the round only ends when it falls, and it drops a Max Ammo. There are 10 seconds between rounds.
5. **Points are the money:** 10 per hit and 60 to 250 per kill (by kind, 1500 for PATIENT ZERO). They buy:
   - **Wall weapons:** guns chalked on the building walls (walk up and press F). Buying one you already carry refills its ammo for half the price.
   - **Barricades:** lines of junk piled across the streets (concrete blocks, sandbags, barbed wire, wrecked cars, barrels, crates, rubble) close off each area of the city. Walk up to one and press F to clear it (750 to 1500): it collapses and the area behind it opens. A barricade between two areas already opened another way comes down by itself. Zombies only come out of the doorways of open areas, and the Mystery Box only moves to spots in open areas.
   - **The Mystery Box** (950): it spins through the weapons and lands on a random one; press F to take it. It starts at a random one of the map's seven spots, often behind a barricade. A pillar of light shows where it is from afar; when it is off screen, a marker on the screen edge and a small arrow around the player point at it. After a few rolls a bear may come out instead: the points come back and the box moves to another open spot.
   The player carries two guns; taking a third one replaces the gun in the hands. Every gun has a magazine and a limited reserve of ammo. V (pad B) swings the rifle butt (it cuts a reload short): it hits the zombies right in front, knocks them back and staggers them (tanks and PATIENT ZERO only get pushed), and a few strikes kill a walker at any round (the damage grows with the zombie health).
6. **Power-ups** pop out of a zombie and bounce on the ground; they drop from kills now and then (at most four a round): MAX AMMO, INSTA-KILL (30 s), DOUBLE POINTS (30 s) and NUKE (every zombie on the map dies, +400 points).
7. **Game over** when the player dies: the round reached, the score and the stats of the game (kills, points earned, accuracy, barricades cleared, box rolls, mini-bosses killed, time), the best run of that mode on that map, and NEW BEST RUN when the game beat it. Two choices: PLAY AGAIN (the same map again) or MAIN MENU.

There is one difficulty, HARD, in solo and multiplayer. It multiplies the round numbers (`scripts/rounds/rounds.gd`), and its table is `scripts/game/difficulty.gd`:

| Zombie health | Damage taken | Horde | Speed | Attacks | Score |
|---|---|---|---|---|---|
| ×1.3 | ×1.3 | ×1.25 | ×1.12 | 25% more often | ×1.5 |

The **score** is every point earned, times 1.5. **Best runs** are kept per mode (solo and multiplayer) and per map: a higher round wins, and on the same round the higher score. Everything permanent (name, best runs, lifetime stats) is saved in `user://save.cfg`, with the last good copy kept as `save.cfg.bak` (read if the save cannot be). An empty profile is never written over a player's save, and two copies of the game on one computer (testing multiplayer) never write over each other.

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

## Multiplayer

Up to 4 players on the same network: a LAN, or a virtual LAN like Radmin VPN to play over the internet (everyone joins the same Radmin network first).

- **MULTIPLAYER > HOST A GAME** opens a lobby on this computer. The host picks the map; everyone marks themselves READY, and the game starts after a 3-second countdown once all of them are. The lobby shows the host's addresses (the Radmin one is 26.x.x.x).
- **Joining:** open games show up in the MULTIPLAYER list by themselves (the host broadcasts on the network every second). If one does not, **JOIN BY IP** connects to the host's address.
- The game is the same as solo, for the whole team: zombies go after the nearest player on their feet, and there are more of them the more players there are. **Points are each player's own** (kills and hits pay the player who shot; the Nuke pays everyone). Power-ups count for everyone (Max Ammo fills every player's guns). Only the player who rolled the Mystery Box can take its gun.
- **Down, not out:** a player who loses all health goes down: they crawl and can still shoot. A teammate holds F next to them for 3 seconds to revive them (half health). After 30 seconds they bleed out, lose half their points, and watch a teammate (click, Q / E or the wheel switches teammate) until the next round, when they come back with the starting pistol. The game is over when nobody is left standing.
- **Friendly fire:** bullets and explosions hurt teammates, at 10% of the damage.
- **Ask the squad:** a player short of points for something (a wall gun, the Mystery Box, a barricade, a syringe) presses T in front of it; the request shows up for the others, and a teammate who presses Y pays for it with their own points, while the item goes to the one who asked.
- These numbers (and the zombie blocking, the slide shove and the spitter goo) are in `scripts/game/tuning.gd`. PATIENT ZERO gets 100% more health per extra player (`scripts/rounds/rounds.gd`).
- Escape opens a menu but does not stop the game (resume or leave). If the host leaves, the game ends for everyone. Games cannot be joined once started. After a game, PLAY AGAIN takes a player back to the lobby already READY (the next game starts when everyone is back and ready); MAIN MENU leaves the session (the host leaving ends it for everyone). Multiplayer games have their own best runs, apart from solo: the round the team reached and the player's own score.
- Network: ENet on UDP port 24680 (games are found on UDP 24681). The first time, Windows may ask to let Godot through the firewall: allow it on private networks.

How it works: the host runs the game (the Round Director, the zombies, points, the Mystery Box, barricades, power-ups) and the other copies follow it. Each player runs their own character and gun: movement, aim and shots are local, so there is no input lag, and the hits are sent to the host. See `scripts/net/net.gd` (session, lobby, finding games) and `scripts/net/net_game.gd` (what is sent during a game).

Testing on one computer: run two copies, one with `-- --mp-host --mp-autostart=2 --mp-name=A` and the other with `-- --mp-join=127.0.0.1 --mp-name=B` (the host starts by itself when both are in).

To add a map, create a `.tres` in `data/maps/` with the `MapData` script (see `01_city.tres`): the play area (`bounds`, world px), where the player starts, its areas (`areas`: id, name and rectangle, the first one is the start) and the barricades between them (`barricades`: the two ends of the line, the price and the two areas it separates), the Mystery Box spots it uses (`spot_id` of the `MysteryBoxSpawn` markers of the city) and the wall weapons (weapon, building, position and height on the facade, optional size, price). No code changes needed. The round numbers (zombie count, health, speed, mix, spawn pace, mini-boss) are all in `scripts/rounds/rounds.gd`; the weapon rules (starter, box pool and weights, ammo reserves) in `scripts/game/arsenal.gd`.

## Running

Open the project in Godot and press F5. The game starts at the name screen on the first launch, then the main menu. The game scene is `scenes/maps/city_playtest.tscn`; running it on its own (F6) uses the last map.

| Action | Input |
|---|---|
| Move | WASD / arrows / left stick |
| Aim | Mouse (hold right button to zoom in) |
| Slide (5-second cooldown) | Space / pad A |
| Shoot | Left mouse button |
| Rifle butt (melee) | V / pad B |
| Reload | R |
| Switch weapon | Mouse wheel / Q / E |
| Buy / use (wall weapons, barricades, Mystery Box) | F / pad X |
| Menus: select / change / confirm / back | W S / A D / Enter / Esc, or the mouse (hover, click, right click to go back; the arrows change a value) |
| Pause (resume, controls, restart, quit to menu) | Esc (keys or mouse) |
| Debug: spawn walker / tank / leaper / spitter | F1 / F2 / F3 / F4 |
| Debug: end the round / +5000 points / drop a power-up | F5 / F6 / F7 |

## Zombies

Zombies come out of the dark doorways around the player (a pair of eyes lights up first), or crawl out of the ground when no door is free. Zombies left far behind run to catch up, and the last zombies of a round run at the player. The horde does not queue up: about half the walkers and leapers are flankers that take up a spot on a side of the player (the least crowded one near them) and come in from there, all of them lead a running player, rush the last steps and lunge with the claw; new zombies favor doors on the far side from the horde and sometimes claw out of the ground behind the player. After round 5 they start to come out in groups (each from its own door), a little more often every round, up to three at a time; the number of zombies, how many are alive at once and the pace all grow a little every round, with no sudden jump. Zombies block the player's way (never locking them in: the player can always squeeze through slowly); the slide goes through them and shoves them aside.

| Type | Art | Behavior |
|---|---|---|
| Walker | `Zombie1` | The common one: shambles in and claws. From round 4 some are runners (more every round, up to over half). |
| Leaper | `Zombie4` | Fast and fragile; crouches and pounces. Shoot it in the air to knock it down. From round 3. |
| Spitter | `Zombie3` | Keeps its distance and spits goo where the player will be when it lands. The goo leaves a burning acid pool (9 s) that slows whoever steps in; a direct hit leaves the player reeking for 6 s (green fumes and flies on them, a timer on the HUD): zombies within 420 px smell it, go for them first, stop flanking and come straight in, flushed red and 10% faster (never past 180 px/s, so runners gain nothing). From round 5. |
| Tank | `Zombie2` | Big and tough; winds up and charges. Hitting a wall stuns it. From round 7, one or two at a time. |
| PATIENT ZERO | `Zombie2` | The mini-boss of every 10th round, tougher each time. Charges at where the player is going and steers through the start of it; up close it slams the ground, from further away it leaps at the player and slams where it lands (a red ring marks the spot, the leap clears low cover). Enraged below half health: faster, slams wider and more often and often follows a slam with a charge, but stands still for a moment after each slam (a little gentler solo than in a squad; `scripts/game/tuning.gd`). Drops a Max Ammo. |

Health regenerates after a few seconds without damage.

## Restore city power

Use **F** (pad X) to collect four generator parts. The whole team shares
them for the match, including when a player goes down or disconnects.
The HUD shows the four parts under the objective: faded until found, then
in color with a gold mark.

| Part | Location |
|---|---|
| Fuse | Apartment alley, near the dumpster |
| Wiring loom | School, beside the discarded computer desk |
| Drive belt | Survivor camp, next to the supply crates |
| Fuel filter | Gas station, outside the garage |

With all four parts, hold **F** at the diesel engine in the factory scrapyard
for a couple of seconds to install them (the wrench clanks and sparks fly off
the engine), then use the breaker on the right of the engine to turn on the
streetlights, syringe machines and INFESTOR. Repair and activation are free.

## Syringe machines

Approach a colored machine and press **F** (pad X) to buy its syringe with
points. The character raises the syringe and applies it for 1.6 seconds;
shooting, reloading, buying and sliding are unavailable during application,
and walking is slower. The buff activates when the animation finishes.
Purchased syringes appear as colored badges at the bottom left. Each can be
owned once; all are lost when going down or dying and can then be bought again.

RECOVERY in solo: a fall with it puts the player down instead of ending the
game (crawling, still shooting, ignored by the zombies). After 8 seconds they
get back up on half health and shove the zombies around them away. The fall
uses up the syringe, and after 3 self revives in a game the hospital machine
goes dark. In multiplayer RECOVERY halves the time to revive a teammate.

Going down: blood pools under the body (and smears behind it while crawling),
the colors drain from the screen and the player hears their own heart. A ring
on the ground at their feet tells the time: blood red and draining while they
bleed out (pale green while a teammate revives them), or filling in the
syringe's color while RECOVERY gets them back up alone. Syringes lost in the
fall drop off the HUD.

| Syringe | Machine | Price | Effect |
|---|---|---:|---|
| VITALITY | Gas station / red | 9000 | 250 maximum health |
| QUICK HANDS | Factory / blue | 8000 | Half reload time |
| DOUBLE DOSE | School court / yellow | 10000 | Double bullet damage, 33% higher fire rate |
| ENDURANCE | Residential porch / green | 6000 | 25% faster movement |
| RECOVERY | Hospital / white | 5000 | Half regeneration delay, faster healing. Solo: a fall puts you down, and you get back up alone after 8 seconds (up to 3 times a game, then the machine is empty). Multiplayer: revive teammates in half the time |
| REFLEX | Military checkpoint / purple | 7000 | Slide cooldown cut from 5 to 2 seconds |

Effects and prices are in `scripts/game/perks.gd`. A machine's `perk_id`
overrides the existing map spot assignment. Multiplayer purchases and
animation starts are authorized by the host; inventories are per player.

Behavior checks (Godot 4.7):

```sh
godot --headless --path . --fixed-fps 60 tests/syringe_machines.tscn
godot --headless --path . --fixed-fps 60 tests/self_revive.tscn
godot --headless --path . --fixed-fps 60 tests/city_power.tscn
```

## Weapon Infestor

The **INFESTOR** stands on the sand along the military bunker's left wall,
slightly behind the supply crates. Press **F** (pad X) and spend
**15,000 points** to double the current gun's
damage and coat it in living purple tissue with pulsing veins. Bullets become
laser beams with electronic shot sounds; launchers retain their explosive
behavior with glowing plasma projectiles and blasts that burst into purple goo.

The upgrade belongs to that carried weapon. Switching slots, reloading and
refilling ammunition preserve it. Replacing/discarding the gun at a wall or
the Mystery Box removes that gun's upgrade; acquiring it again starts normal.
The upgraded gun comes back with a full magazine and reserve. Both carried weapons may be improved, once each. Purchases are validated by
the host; a delayed purchase invalidated by a changed inventory is refunded.

```sh
godot --headless --path . --fixed-fps 60 tests/weapon_upgrade.tscn
```

Network checks run two copies in separate terminals (localhost port 24741):

```sh
godot --headless --path . --max-fps 120 tests/weapon_upgrade_network.tscn -- --upgrade-host
godot --headless --path . --max-fps 120 tests/weapon_upgrade_network.tscn -- --upgrade-client
```

The lobby READY flow (countdown, PLAY AGAIN back to the lobby) runs the same way, on the game's port 24680 (start the host first):

```sh
godot --headless --path . tests/lobby_ready.tscn -- --ready-host
godot --headless --path . tests/lobby_ready.tscn -- --ready-client
```

## Project structure

```
assets/
  fonts/           Jersey 10 pixel font (OFL, license in OFL.txt), the game font
  guns/            weapon sprites (one static image per gun, facing right)
  maps/            tile and prop sheets for the city
    generated/     textures produced by the city generator (do not edit)
  player/          player animation sheets
  zombies/         zombie animation sheets (one folder per type)
  shaders/         canvas shaders (fog, edge fog, vignette, screen punch, edge pulse, hit flash, chalk, menu shade)
  ui/cursor/       crosshair sheet
data/
  maps/            one MapData .tres per map (play area, areas, barricades, start, Mystery Box spots, wall weapons)
docs/              REFERENCIA_GDD.md: the design and all its numbers, for the GDD (Portuguese)
scenes/
  maps/            city map, game (city_playtest) and preview scenes
    poi/           syringe machines and Mystery Box spot markers
    fx/            shared map resources (light texture)
  player/          player scene
  ui/              crosshair and the menu screens (name entry is the main scene)
scripts/
  maps/            city generator, prop catalog, map data and catalog, map helpers, falling ash and the game setup
  fx/              pixel-art texture generators, synthesized sound effects and the visual heartbeat (Pulse)
  game/            session (Game), save, weapon rules (Arsenal), perk effects, the difficulty table, light beacon
  net/             multiplayer: session, lobby and finding games (Net), and the game sync (NetGame)
  rounds/          Round Director, round numbers, spawn service, map areas and barricades, Mystery Box, wall weapons, power-ups, "press F" finder
  player/          movement, slide, camera and aim line
  zombies/         zombie types (and the boss), behavior, spit and doors
  weapons/         weapon catalog, weapon handling and weapon effects
  ui/              crosshair, HUDs and the menu screens (MenuScreen base, the city behind them, the clipboard)
```

### Visual style

Everything follows the pixel art: one art pixel is about 2 world px (3 screen px at the default zoom). Effects use flat tones, hard edges and ordered dithering instead of smooth gradients (`scripts/fx/pixel_art.gd`, and the fog, vignette and pulse shaders). Text uses the Jersey 10 pixel font (project default font) at multiples of 10 px so it stays crisp.

The menus play over the game's own city at night, filmed like a security camera that cuts between the areas of the map (`MenuBackdrop`), with zombies shambling about, ash, wind and moans far away. The selected row sits on a stroke of red paint, the details of a row are on a patient chart on a hospital clipboard on the right (`PaperNote`: steel clip, ruled sheet with a red margin, a dog-eared corner and a bloody thumbprint), and no screen shows key hints: the keys are listed, drawn as keys, under CONTROLS in the main menu and in the pause menu (`ControlsSheet`). The interface sounds are things in the city too (a chalk tick, a heavy latch, a dull knock, a typewriter key), synthesized like everything else.

Loading screens (`LoadingScreen`) cover everything heavy, so nothing freezes in plain sight: launching the game (it opens on one: `scenes/ui/boot.tscn`), starting a game, and going back to the menus from a game (the city behind the menus loads again). The scene loads on a thread and is set up under the screen, which fades out once it has settled. It looks like the game: the night with ash falling, the FATAL Z logo where the menus have it (or the map and its line before a game), and the progress scratched in chalk tally marks like the rounds, `LOADING` with a red dot blinking like the camera's REC.

The game HUD stays clean: the round, the area name for a moment when the player walks into it, health, points, the syringes held and, until the power is on, the generator parts; the weapon and its ammo at the bottom right. The score is on the results screen and in the pause menu.

Effects stay physical and in the pixel art: no glowing rings or floating sparkles. A blast is a short flash, flames that burn out into black smoke, the ground kicked up around it and debris thrown up; a slam or a shove pushes dust along the ground; a syringe kicking in lights the body a moment in its color and lets out a breath; the slide leaves dust and a skid mark. Guns have no drawn animation, so it is procedural and per type: reloads are choreographed in step with their sounds (the gun tilted or raised, the support hand going for each magazine, cartridge or shell, a jolt when one seats and when the action is worked; empty magazines and the LMG's ammo box drop on the street and lie there a while, the sawed-off throws out its two shells), and a gun taken in hand comes up from the holster. The body jerks over when hit and settles when a run stops (no tilt while running: rotating the sprite would break the pixel grid); zombies that come out of the ground claw their way up through it; zombies are jolted back along each shot. The syringe machines' badges are backlit signs that stutter now and then like old tubes.

Feedback while playing: zombies flash on every hit and the crosshair shows a hitmarker (four short strokes, red when the hit kills; no floating damage numbers), a pixel heart beside the health bar beats (a fixed, purely visual heartbeat: `Pulse`), and markers on the screen edge point at nearby zombies off screen and at the Mystery Box.

## Sound

The game uses no audio files: every sound is built at startup from layers (`SoundLab`, `scripts/fx/sound_lab.gd`: filtered noise, gliding tones, metal partials, clicks, crackle, a rough throat for voices, saturation and the echo of the street), the menu sounds first and the rest on a worker thread while the menus are up. Each sound is made in a few variants and one is picked at random, so nothing repeats exactly. `Sfx` (`scripts/fx/sfx.gd`) plays them: world sounds come from where they happen (panned, quieter far away; explosions carry further), through a bus with a touch of street reverb; far-away sounds through a dark one with a lot of reverb; the menus dry; a limiter on top.

- **Guns:** every gun has a shot of its own: the sound of its type (snap, blast, pressure, rumble and echo) turned by what the gun is (small or big, chrome, wood, tactical, a drum or a belt, incendiary, pump or semi-auto) and a signature drawn from its name (pitch, the key its body rings in, brightness, tail, echo, action). The suppressed pistol is muffled. Each gun's voice is made in the background, the one in the hands first. The pump shotguns pump and the snipers work the bolt after each shot. Reloads play step by step over the real reload time, each step a touch early or late like real hands (and stop if it is cut short), built as foley: parts striking (a few micro-impacts ringing a dense cloud of the part's modes), parts sliding (stick-slip) and the street around them: the magazine out, a hand in the pouch, the new one in and slapped home, the slide or the charging handle; the LMG's cover and belt; the revolver's cylinder, one cartridge at a time, a spin and the snap shut; shells pushed into a shotgun and the pump; the sawed-off breaking open; the sniper's bolt; the rocket slid into its tube; the grenade launcher's cylinder.
- **Zombies** moan now and then, snarl before they strike, the leaper shrieks before it pounces, the spitter gurgles, the tank roars before it charges, some of them gurgle as they die. Bullets hit with a wet thud, kills burst and the body hits the street.
- **The player:** footsteps on grit, the slide on gravel, a grunt when hit, the syringe (the cap, the needle going in, the plunger, the rush when it kicks in), the heart while down, a gasp getting up.
- **The city:** every fire crackles where it burns, the generator chugs once it runs, the syringe machines hum and the INFESTOR bubbles while powered; wind in the streets and, now and then, something far away (a moan, a shot, a blast, a scream, metal creaking, a crow) (`Ambience`).
- **Power-ups:** a low, breathing drone over a dropped one; picking one up is a deep blow and a dark chord, with a sound of what it does (a gun racked, coins, a heartbeat); a sinking chord when one runs out. Rounds start and end with a bell, the game ends with a low one; the Mystery Box ratchets, creaks open, rings a low bell for the gun and laughs when it leaves.

### Autoloads

- `Save` (`scripts/game/save_manager.gd`): permanent profile (name, last map, the best run on each map in each mode, lifetime stats).
- `Settings` (`scripts/game/settings.gd`): the player's settings (window, volumes, mouse sensitivity, keys), applied at start; `Settings.key_name(action)` is the key shown in prompts and on the CONTROLS sheet.
- `Game` (`scripts/game/game.gd`): session: map of the next game, game stats, perks held, finishing a game once (best runs), scene changes.
- `Net` (`scripts/net/net.gd`): multiplayer session: hosting and joining (ENet), the players, the lobby settings, finding games on the network.
- `Cursor` (`scenes/ui/cursor.tscn`): animated crosshair and reload ring.
- `WeaponFX` (`scripts/weapons/weapon_fx.gd`): muzzle flashes, tracers, casings, explosions and screen punch.
- `Sfx` (`scripts/fx/sfx.gd`): plays the sounds made by `SoundLab` (variants, positional sounds, buses, reload steps).

### Zombie doors

The doorways zombies use are listed per building in `scripts/zombies/zombie_doors.gd` (measured on the building art), so they follow the buildings when the map is regenerated. A new building with a dark door needs an entry there.

### Regenerating the city

`scenes/maps/city.tscn` and the files in `assets/maps/generated/` are generated by a script. Do not edit them by hand. To rebuild the map, run this from the project folder:

```
godot --headless --path . --script res://scripts/maps/build_city.gd
```
