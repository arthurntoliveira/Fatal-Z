# Fatal-Beat

EVERY BEAT IS YOUR LAST.

A top-down zombie survival game with rhythm elements, set in a post-apocalyptic city. Built with Godot 4.7.

## Story

A musician is on the way to a show when the tour bus crashes. He falls into a coma. While he is out, a zombie virus spreads and infects humanity. He wakes up in an abandoned hospital, in a city that has fallen, and the only thing he still has is his music. To survive the apocalypse he has to fight to the beat.

## How a run works

Stage-based rhythm action, with Metal: Hellsinger as the reference for structure:

1. **First launch** asks the player's name (saved in the profile).
2. **Main menu:** PLAY, ARSENAL, CREDITS, QUIT, with the player name and the FRAGMENTS balance.
3. **Stage selection:** every stage with its picture, song, BPM, estimated length, description, best result per difficulty and lock state. THE HOSPITAL is open from the start; THE AVENUE opens after clearing it.
4. **Preparation:** primary weapon, secondary weapon, up to three perks and the difficulty (RESTING, ELEVATED or TACHYCARDIA). Locked weapons and perks show their price and can be unlocked right there with FRAGMENTS.
5. **The run.** The Stage Director plays the stage along its song. The song plays through once, and on every beat the encounter of the current section (intro, verse, chorus, breakdown...) decides whether a zombie comes out and which kind. Spawns always land on a beat, choruses push hardest, breakdowns can bring a mini-boss, and the zombies get tougher along the song. From the last section the stage boss arrives, and the song loops until it falls. Kills whose last hit was PERFECT, and kills on high Frenzy tiers, give health back: playing on the beat keeps you alive.
6. **Results:** stage clear or death, rank (S to D), score, accuracy, rhythm, kills, damage dealt, time, peak Frenzy, FRAGMENTS earned and new records. Options: PLAY AGAIN, MENU, ARSENAL. The reward is paid once per run.

### Progression

- **FRAGMENTS** are the permanent currency, earned at the end of every run: the stage reward (a share of it for a failed run, by how far it got), plus bonuses for score, rhythm and accuracy, scaled by the difficulty, plus a first-clear bonus. They are separate from the score points of a run.
- **Starter gear is weak on purpose** (Sawed-Off, Pocket Pistol, ADRENALINE) but enough to clear THE HOSPITAL on ELEVATED with good play. Better weapons and the other perks are unlocked in the ARSENAL.
- Everything permanent is saved in `user://save.cfg` (validated on load, with defaults for a new profile). Best results from the old prototype save are carried over.

| Difficulty | Zombie health | Damage taken | Horde | Speed | Score | FRAGMENTS |
|---|---|---|---|---|---|---|
| RESTING | ×0.7 | ×0.6 | ×0.75 | ×0.9 | ×0.75 | ×0.7 |
| ELEVATED | ×1 | ×1 | ×1 | ×1 | ×1 | ×1 |
| TACHYCARDIA | ×1.3 | ×1.3 | ×1.25 | ×1.12 | ×1.5 | ×1.6 |

TACHYCARDIA also tightens the timing windows and makes zombies attack more often.

### Adding a stage

Create a `.tres` in `data/stages/` with the `StageData` script (see the two existing ones). Set the song (a file in `assets/music/`), where the player starts, the stage to clear before it opens, the encounters per song section (intensity, zombie mix, mini-boss), the boss and the reward. No code changes needed.

## Running

Open the project in Godot and press F5. The game starts at the name screen on the first launch, then the main menu. The run scene is `scenes/maps/city_playtest.tscn`; running it on its own (F6) uses the last stage and loadout.

| Action | Input |
|---|---|
| Move | WASD / arrows / left stick |
| Aim | Mouse (hold right button to zoom in) |
| Slide | Space / pad A |
| Shoot | Left mouse button |
| Reload | R |
| Switch weapon | Mouse wheel / Q / E |
| Menus: select / change / confirm / back | W S / A D / Enter / Esc |
| Toggle metronome | M |
| Debug: spawn walker / tank / leaper / spitter | F1 / F2 / F3 / F4 |
| Pause (resume, restart, quit to menu) | Esc |
| Debug: skip to the boss | F5 |

## Zombies

Zombies come out of the dark doorways around the player, on the beat (a pair of eyes lights up first), or crawl out of the ground when no door is free. Zombies left far behind run to catch up.

| Type | Art | Behavior |
|---|---|---|
| Walker | `Zombie1` | The common one: shambles in and claws. |
| Leaper | `Zombie4` | Fast and fragile; crouches and pounces. Shoot it in the air to knock it down. Verses and choruses. |
| Spitter | `Zombie3` | Keeps its distance and spits goo that leaves a burning, slowing acid pool. Builds, choruses and breakdowns. |
| Tank | `Zombie2` | Big and tough; winds up and charges. Hitting a wall stuns it. Choruses and breakdowns, and as the breakdown mini-boss (two per stage at most). |

On-beat shots deal more damage (PERFECT ×1.5, GOOD ×1.25 by default; each weapon sets its own) and a PERFECT knocks walkers, leapers and spitters down. Points (10 per hit, more per kill) are multiplied by the Frenzy tier. Health regenerates after a few seconds without damage, and on-beat kills heal.

## Music

The playlist is every `.ogg`, `.mp3` or `.wav` in `assets/music/` (at least one is needed). Each song needs its BPM to stay in sync. Put it, and optionally the title, artist, first-beat offset, preview start and sections, in `assets/music/songs.json` (see `songs.example.json`). Without sections, a standard structure (intro, verses, choruses, breakdown, outro) is laid over the song length.

The song analyzer fills `songs.json` by itself: it finds the BPM, the first-beat offset, the sections and the preview start of every song that has no BPM yet. Run it from the project folder after adding a song (`"bpm_hint"` points it at the right tempo when the song is ambiguous):

```
godot --headless --path . --script res://scripts/music/analyze_songs.gd
```

## Rhythm

A beat clock (`Beat`) drives the rhythm. It follows the song that is playing. The timing windows are fixed per difficulty, whatever the song: ±45 ms PERFECT and ±90 ms GOOD at ELEVATED (×1.3 on RESTING, ×0.85 on TACHYCARDIA). Only songs above ~200 BPM get a cap, so pressing nonstop cannot pass for rhythm. When a song loops, the clock moves on by a whole number of beats, so it stays locked to the music. Pressing the trigger or sliding on the beat is judged PERFECT or GOOD and fills the Frenzy meter (×1 STEADY → ×2 RUSH → ×4 FRENZY → ×8 MAYHEM → ×16 FATAL). Off-beat presses (EARLY / LATE) and idling drain it. Visuals: beat marks that land on the crosshair, a heartbeat bump, a heart monitor trace and meter in the HUD, edge pulses on higher tiers and stronger shots on the beat.

## Project structure

```
assets/
  fonts/           Jersey 10 pixel font (OFL, license in OFL.txt), the game font
  guns/            weapon sprites (one static image per gun, facing right)
  maps/            tile and prop sheets for the city
    generated/     textures produced by the city generator (do not edit)
  music/           the playlist (songs.json holds BPM and sections)
  player/          player animation sheets
  zombies/         zombie animation sheets (one folder per type)
  shaders/         canvas shaders (fog, edge fog, vignette, screen punch, beat pulse, hit flash)
  ui/cursor/       crosshair sheet
data/
  stages/          one StageData .tres per stage (song, start, encounters, boss, reward)
scenes/
  maps/            city map, run (city_playtest) and preview scenes
    poi/           perk machine and Mystery Box spawn markers (set dressing)
    fx/            shared map resources (light texture)
  player/          player scene
  ui/              crosshair and the menu screens (name entry is the main scene)
scripts/
  maps/            city generator, prop catalog, map helpers, falling ash and the run setup
  fx/              pixel-art texture generators and synthesized sound effects
  game/            session (Game), save, Fragments, unlocks, arsenal, difficulty table, rewards, light beacon
  stages/          stage data and catalog, the Stage Director and the spawn service
  music/           song library (playlist, metadata, test pattern) and the song analyzer
  player/          movement, slide, camera and aim line
  rhythm/          beat clock and Frenzy meter
  zombies/         zombie types (and the boss), behavior, spit and doors
  weapons/         weapon catalog, weapon handling and weapon effects
  ui/              crosshair, beat marks, HUDs and the menu screens (MenuScreen base)
```

### Visual style

Everything follows the pixel art: one art pixel is about 2 world px (3 screen px at the default zoom). Effects use flat tones, hard edges and ordered dithering instead of smooth gradients (`scripts/fx/pixel_art.gd`, and the fog, vignette and pulse shaders). Text uses the Jersey 10 pixel font (project default font) at multiples of 10 px so it stays crisp.

Feedback while playing: zombies flash on every hit (gold on a PERFECT), damage numbers rise from them (hits in quick succession add up), PERFECT kills freeze the frame for an instant (hitstop) and heal, a pixel heart beside the health bar beats with the music, and markers on the screen edge point at nearby zombies off screen. Every sound (guns, hits, kills, reloads, slides, explosions, the boss, the menus) is synthesized at startup by the `Sfx` autoload (`scripts/fx/sfx.gd`), so there are no audio files besides the songs.

### Autoloads

- `Beat` (`scripts/rhythm/beat.gd`): beat clock (locked to the playing song), music playback, metronome and on-beat judging.
- `Frenzy` (`scripts/rhythm/frenzy.gd`): Frenzy meter, tiers and multiplier.
- `Save` (`scripts/game/save_manager.gd`): permanent profile (name, Fragments, unlocks, loadout, best results, lifetime stats).
- `Game` (`scripts/game/game.gd`): session: stage and difficulty of the next run, run stats, finishing a run once, scene changes.
- `Cursor` (`scenes/ui/cursor.tscn`): animated crosshair, beat marks and reload ring.
- `WeaponFX` (`scripts/weapons/weapon_fx.gd`): muzzle flashes, tracers, casings, explosions and screen punch.
- `Sfx` (`scripts/fx/sfx.gd`): synthesized sound effects.

### Zombie doors

The doorways zombies use are listed per building in `scripts/zombies/zombie_doors.gd` (measured on the building art), so they follow the buildings when the map is regenerated. A new building with a dark door needs an entry there.

### Regenerating the city

`scenes/maps/city.tscn` and the files in `assets/maps/generated/` are generated by a script. Do not edit them by hand. To rebuild the map, run this from the project folder:

```
godot --headless --path . --script res://scripts/maps/build_city.gd
```
