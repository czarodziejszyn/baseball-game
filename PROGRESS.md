# Progress & handoff

Status of the Baseball Simulator as of **2026-12-30 (end of session)**, for picking up in a new session.
Read this together with `README.md` (setup, core loop, where things are).

## START HERE (next session)

**Where we are:** the game is feature-complete for a first public launch and the user is in the middle
of the launch steps. Last shared commit: see `git log -1` (the user's copy and ours were identical at
`b9039bf` + this doc update). Everything from the long run (arena polish, retention, publish readiness,
World 4 Beach, tutorial, menu icons, Beach music, promo art) is committed; most of it has NOT been
seen in Studio yet, so expect a round of bug / polish feedback first.

**Game today:** 4 worlds (Backyard, Sandlot, Stadium, Beach), 36 pets (9 per world, Common..Secret),
3 bats + 3 balls per world, swing = 3 timed clicks (power, aim up/down, aim sideways), pets earn cash
per second, daily reward (7-day streak), 3 daily quests, rebirth, pet index bonus, global leaderboards,
first-time tutorial, 7 gamepasses + 3 developer products (real IDs in `Config.luau`), full original
sound + 3 music tracks per world, per-world lighting, real barriers, session-locked saves.

**Launch checklist (user's side, 2026-12-30):**
- [x] Gamepasses + developer products created, IDs in Config (icons: `assets/icons/passes/`)
- [x] All sounds uploaded (incl. AmbientBeach, MusicBeach1-3)
- [~] Experience Questionnaire - in progress. Answers we agreed (they must stay true):
      digital purchases = YES (Robux passes/products); paid random items / probability-based purchases =
      **YES** (Lucky, Super Lucky and Luck Potion raise the odds of rare pets; the odds are shown in the
      Zones panel, incl. the player's luck); trading for real money / Robux = NO; cash-out rewards,
      crypto, NFTs = NO.
      If a purchase that gives random items (eggs, crates) is ever added, the odds must be shown.
- [ ] Game icon + 4 thumbnails (`assets/icons/game/`): Studio -> File -> Game Settings -> Basic Info
      (also description, genre Simulation, devices Computer/Phone/Tablet; console untested)
- [ ] Allow Copying off (place settings on create.roblox.com; default off)
- [ ] Test in Studio: tutorial (Store -> Test tools -> "Tutorial again"), a test purchase of a pass
      and a product, Beach music + world, phone emulator
- [ ] Publish (Alt+P), Game Settings -> Permissions -> Public, quiet test with friends, then promote

**Next session, in order:**
1. Fix whatever the user reports from Studio / the first public test (bugs first, then looks).
2. Watch early numbers with the user (Creator Dashboard: retention D1/D7, session length, errors in
   the Developer Console) and tune: progression speed (world unlock costs, bat/ball prices in
   `Worlds.luau`), quest/daily rewards (`Retention.luau`), rebirth cost. Nothing has been playtested
   for balance.
3. Phone performance check (Stadium ~6.1k parts, Beach ~4.7k; pets up to 191 parts each).
4. Post-launch ideas (not started, ask the user which first): promo codes, group reward, save the
   Music/Sound toggles, a 5th world (city rooftop / Moon), trading (would change the questionnaire!),
   pet sounds, gamepad support check, proper thumbnails from real Studio screenshots
   (`tools/icon-gen/promo.py --shot`).

**Working rules with this user:** they test on Windows in Studio + the Roblox player and judge by
look/feel; show before/after with the preview tools; keep them in the loop with short plain-language
summaries. Never ask for or store the Open Cloud API key.

## How code gets to the game

- Development happens in `~/baseball-game` (git, branch `main`).
- After each change set: commit, then `git bundle create ~/baseball-game.bundle main` (full history).
- The user applies it in their own copy with `git pull /path/to/baseball-game.bundle main` and syncs with Rojo.
- Nothing can be run in Roblox from the dev machine. Verification available here:
  - `stylua src` (format), `rojo build -o test.rbxl` (project builds)
  - `selene` with a temporary `std = "luau"` config (the Roblox std can't be downloaded offline):
    only "undefined variable" errors for Roblox globals are expected. Put the temp config in a scratch
    dir and pass `--config`; the repo's own `selene.toml` (`std = "roblox"`) must stay as it is
  - **Pet preview harness** in `tools/pet-preview/` (Lune + Python): runs the real `PetModels.luau`
    and renders pets to PNG. See `tools/pet-preview/README.md`.
  - **UI preview harness** in `tools/ui-preview/` (Lune + Python): runs the real client UI and renders
    every screen at desktop + phone size (`./render_all.sh`). Lune is at `~/.cargo/bin/lune`.
  - **Map preview** in `tools/map-preview/` (Lune + numpy): runs the real MapBuilder and renders
    each world from the plate, down the field and from above. See its README.
  - **Sound generator** `tools/sound-gen/` (numpy/scipy/ffmpeg): every sound + the music, `upload.py`
    (Open Cloud; the user runs it with their own key, `--only Name1,Name2`).
  - **Icon / promo art** `tools/icon-gen/`: pass icons (`passes.py`), game icon + thumbnails (`promo.py`).
  - UI rule learned: `UI.button` already has a UIScale (press animation) - never `UI.scaled` a button
    directly (Roblox uses one UIScale per object); scale a frame around it. TextScaled text wraps.

## Done (newest first)

| Commit | What |
|---|---|
| `332bf9f` | **Launch prep**: first-time tutorial (`client/Tutorial.luau`, saved `TutorialDone`), menu icons (Worlds / Zones / Quests / Store rows; Store shows the real pass pictures), Beach music (3 tracks), game icon + 4 thumbnails (`tools/icon-gen/promo.py`) |
| `961b962` | **World 4 Beach** (see Roadmap 5); map preview: per-pixel fog, water visible, `machine` close-up view |
| `6da8ba8` | **Publish readiness**: session-locked saves, Robux cash / luck packs (`ProductService`), test mode off |
| `1e74469` | **Retention**: pet index + bonus, daily rewards (7-day streak), 3 daily quests, rebirth, global leaderboards |
| `e1aa33a` | **Arena polish**: per-world time of day (`WorldLook`), stadium floodlights, raised signs, outfield detail |
| `fe2018b` | Real barriers (fences / stands) instead of invisible walls; gloves fit any hand; pets follow freely |
| `cac76d0` | Realistic but colourful worlds: Future lighting, terrain, more detail (candy look removed in `6972d82`) |
| `ea397f1` | **Music playlists + buzz fix**: 3 original tracks per world (~1.5 min, `songs.py`): Backyard = Lazy Afternoon / Lemonade Stand (lo-fi) / Hammock Swing (ukulele); Sandlot = Sandlot Heroes (chiptune) / Bike Ride (indie-surf) / Bubblegum Bounce (funk); Stadium = Seventh Inning (organ) / Big League (rock) / Stadium Lights (EDM). `Sounds.luau` plays each world's tracks shuffled, no repeats, 3 s gap. Removed the buzzing: Sandlot cicadas (now breeze, leaves, birds, distant bat knocks), droning crowd voices (Stadium murmur, cheer, roar) and identical claps. Ogg output made byte-deterministic |
| `5bb54fe` | **Generated sounds**: all 43 sounds + 3 music loops + 3 ambience loops synthesized from scratch (`tools/sound-gen`, original music), files in `assets/sounds/*.ogg`; `upload.py` uploads them via Open Cloud and writes the IDs into `Sounds.luau` (or `--set-ids` from `assets/sounds/ids.txt`) |
| `fa6af89`+ | **Sound system** (`client/Sounds.luau`): all sounds wired with placeholder IDs (silent until set) - bat crack per hit quality, PERFECT explosion per bat Fx kind, slow-mo, flame loop on blazing balls, landing / meteor, Stadium crowd, swing clicks/cancel/streak, pet crate + reveal by rarity, record / wall smash, UI clicks, buy/sell/equip/travel, errors, music + ambience per world with crossfade, Music / Sound toggles under the HUD menu |
| `2244d4d` | Pet markings painted flush on the skin (ray-traced onto the body ellipsoids), natural hind legs, darker kitten stripes |
| `55230c7` | Movement locked from SWING until the follow-through ends; server always snaps the batter onto the spot; **Cancel swing** (button, Q, gamepad B, `SwingCancel` remote); **realistic pets** rebuilt (species presets, jointed legs, muzzles, eyes with iris/pupil/lid, fur, birds/crab/turtle/lizard detail), far pets culled |
| `ff27235` | 3D pets (first, chibi version), rarity effects (sparkles / glow / halo / orbs), follower animations (hop, wag, fly, cheer on PERFECT), 3D baseball reveal, 3D previews in the Pets panel |
| `50f2b66` | Six bugs from the test session: full inventory sells the weakest unequipped pet instead of the new one; test mode / Studio save to separate DataStores (real store bumped to `v2`); abandoned swings expire so Auto Swing keeps running AFK; travelling cancels the swing (no world-switch exploit); no lane leak when leaving during load; pets line up inside the own lane while batting |
| `e727203` | Themed worlds (Backyard / Sandlot / Stadium) with scenery, a different ball machine per world, pentagon plates + batter's boxes, atmosphere/bloom lighting. `MapBuilder` became a folder |
| `d6e3d80` | Detailed ball skins; PERFECT contact explosion per **bat**; flame/streak trail and meteor landing per **ball** (`client/HitEffects.luau`, `Fx` fields in `Skins.luau`) |
| `40ae9c7` | Bug: only the bat's handle followed the hand (WeldConstraints created outside the world). Now classic `Weld`s with explicit C0 |
| `813e0fa` | Longer, realistic bats with taped grips |
| `293935a` | Swing UI back at bottom center, camera frames the batter on the left, bat kept out of the body in stance |
| earlier | Core game, skins, test mode, TV batting camera + slow motion, realistic distance scale (see `git log`) |

The user has approved: bat look and position, character/camera position, ball skins + hit effects, the world
scenery, and the pets ("approved for now", 2026-12-30).

## Where the new systems live

| Area | Files |
|---|---|
| Bats / balls look, effect settings (`Fx`) | `src/shared/Skins.luau` |
| Hit effects (contact explosion, flight flame, meteor landing) | `src/client/HitEffects.luau`, called from `src/client/BallRenderer.luau` |
| Batting camera, pitch, flight | `src/client/BallRenderer.luau` (camera tuning constants `TV_CAMERA_OFFSET` etc.) |
| Batter animation + grip angles | `src/client/BatterAnimator.luau`, grips in `Skins.luau` (`GRIP_IDLE/STANCE/SWING`) |
| Swing UI, movement lock, cancel | `src/client/SwingController.luau` |
| Swing server logic (pending swings, expiry, cancel, auto swing) | `src/server/SwingService.luau` |
| Maps | `src/server/MapBuilder/` - `init.luau` (field, zones, plates, walls, lighting), `Themes.luau` (scenery per `Theme.Style`), `Dispensers.luau` (ball machines), `Props.luau` (trees, houses, fences, cars, bleachers...) |
| Pet models | `src/shared/PetModels.luau` - `SPECIES` presets, `LOOKS` per pet id, body plans (`quadruped`, `rabbit`, `rodent`, `bird`, `crab`, `turtle`, `lizard`), markings (`surfaceHit`, `skinPatch`, `bodyStripe`), rarity effects |
| UI kit, HUD, panels | `src/client/UI.luau` (palette, `UI.button`, `UI.card`, `UI.chip`, screen scale), `Hud.luau` (menu tiles = `Hud.Menu`), `Panels.luau` (window + 5 panels). Preview: `tools/ui-preview` |
| Pets in the world | `src/client/PetFollower.luau` (follow/batting slots, hop/fly/wag, cheer, distance culling) |
| Pet reveal / inventory | `src/client/PetReveal.luau`, `src/client/Panels.luau` (Pets panel) |
| Sounds | `src/client/Sounds.luau` - `LIBRARY` (every sound: Id, Volume, Group, Vary, Looped, Gap), `MUSIC`/`AMBIENT` per `Theme.Style`, SoundGroups Sfx/Ui/Music/Ambient. Hooks: `BallRenderer` (hit), `SwingController`, `PetReveal`, `RecordBanner`, `UI.button` (click), `ClientState.Action` (`ACTION_SOUNDS`), `Notifications` (error) |
| Saves | `src/server/DataService.luau` (`Config.DataStoreName` = `..._v2`; `_TestMode` / `_Studio` suffixes) |

Geometry facts worth knowing (all measured from the R15 model used for the grips/camera):
- Batter faces world -X; contact point = batting spot + `Worlds.ContactOffset` (`-5.24, -1.49, 3.53`);
  the pitch comes from +Z (`Worlds.PitchOffset`). Lanes are 12 studs apart in X.
- Bats: 7.2 studs (`Length` 4.8 × `BAT_SCALE` 1.5), sweet spot = middle of the part named `Barrel`.
  Changing bat length means recomputing `ContactOffset` (see commit `813e0fa`).
- Keep map X = 75..100 clear on both sides (zone signs, distance markers) and nothing tall over the
  field / batting area (cameras look through there).

## To do next

### Waiting on the user
- The launch checklist at the top.
- Listen in game: all sounds were only checked by numbers / spectrograms. Redo a sound = edit the function
  of the same name in `sfx.py` / `music.py` / `songs.py`, regenerate (`generate.py Name`), the user
  re-uploads with `upload.py --only Name` and sends a bundle. Tune levels via `Volume` in `LIBRARY`.
- Sync rule: the user commits in their copy and uploads a bundle
  (`git bundle create my-changes.bundle <last shared commit>..main`) to ~/Uploads; fetch it into
  `refs/remotes/user/main`, check the diff, fast-forward. Check the bundle really has new commits (once it
  didn't: uncommitted changes aren't in a bundle). ids.txt must keep LF line endings.

### Roadmap (agreed order: pets -> sound -> the rest)
1. ~~Sound~~ - wired and generated (see above); only uploading, listening and volume tuning are left.
   Possible follow-ups: save the Music / Sound toggles (now per session only), pet sounds.
2. **UI polish** - IN PROGRESS (user chose the "bright cartoon" style). Done, not yet seen in Studio:
   `UI.luau` kit (chunky shaded buttons with press/hover feel, cream panels, white cards, chips, palette
   `UI.Colors`, screen scale `UI.scaled` / `UI.GetScale`), new HUD (cash pill, chips, icon menu tiles,
   big SWING), all 5 panels (coloured headers matching the tiles, rarity-coloured pet cards, pop-open /
   shrink-close), swing UI + notifications + record banner + pet reveal scaled. Phones: 2-column menu
   under the top bar, compact 620x400 panel scaled up for finger-sized buttons, nothing on the
   thumbstick / jump button. Checked with `tools/ui-preview` (renders the real UI code to PNG).
   User feedback round 1 (2026-12-30): "looks much better". Then: cash / income / world moved up into
   the Roblox top bar row (own ScreenGui `HUDTop`, IgnoreGuiInset, `Hud.TOP_Y`), and the batting display
   redone: glass power tube (green->yellow->orange fill, ticks, star cap, diamond level marker), the aim
   ball is a shaded baseball with red stitching (seams in the white band outside the GREAT ring), aim
   lines are thick bars with knobs, orange while moving and dark once clicked (`setLineLocked`).
   New pet reveal (user picked "rarity capsule", then asked for "more realistic"): a 3D capsule
   (`client/RevealCapsule.luau`, in a ViewportFrame: pill = cylinder + sphere caps per half, glossy
   rarity-colour top, white base, gold ridge, neon seam ring; deliberately NOT a round red/white ball
   with a centre button, which would copy a famous franchise's look) drops, wobbles from its base while
   the seam glows brighter, then the lid flies off with a flash + confetti; the
   pet turns on a pedestal, sparkles for Legendary+, name card like the Pets cards. Preview scenes
   reveal_drop / reveal_shake / reveal_open / reveal (`PetReveal.PreviewPhase`, preview tool only).
   Possible next: save the sound toggles, 5 pet cards per row on phones, shine on Legendary+ cards.
2d. **Long autonomous run (user, 2026-12-30): "polish the arena and do everything left, I'll judge it all"**
   - Arena polish DONE: per-world look on the client (`client/WorldLook.luau`: Backyard midday,
     Sandlot golden afternoon, Stadium dusk with real floodlights + tower glow); zone signs and distance
     markers raised on posts above the (now taller) fences, padded sign text; Stadium crowd to 3000
     studs, ad boards the whole way, outfield-wall sponsor panels; Sandlot billboards, shacks, old cars,
     tires down the long field; Backyard treehouse + vegetable gardens near the end.
2c. **Feedback round 2026-12-30 (done, not yet seen in game)**: gloves are now a 1.08x copy of the
   player's own hand mesh in leather (fits any hand shape; R6 keeps the box glove). Pets follow freely
   (`PetFollower`): personal leash 4.5-9 studs (0.7x while walking), walk only when too far, stop and
   look at the owner, wander now and then, keep space (3 between pets, 3.6 from owner), stay inside the
   play area; batting slots unchanged. Tuned with an offline simulation.
2b. **Arenas** (user request 2026-12-30), in this order:
   a) DONE: no invisible walls (user: "something has to stand"). Real barriers, too tall to jump (>8):
      Backyard 10-stud wood fences + the house and fences beside it at the back (deck is walkable);
      Sandlot 11-stud chain link + 16-stud backstop; Stadium padded walls + netting in front of the side
      stands and behind home, padded corners at the outfield wall. Play area per world in
      `Worlds.GetPlayArea` (Stadium is wider: +-99 up to the stands). `tools/map-preview/barriers.luau`
      audits every edge (all closed). `BoundaryService` still puts anyone outside / below ground back
      on their plate. Nets: CanQuery off (camera).
   b) Visual overhaul. The "bright toy world" candy pass was REJECTED by the user ("don't make worlds look
      like candy ... realistic but also colourful, not pink houses with sugar rooftops") and removed.
      Direction now: **realistic but colourful** (like well-lit modern Roblox games). Done (2026-12-30,
      not yet seen in game):
      - Future lighting (default.project.json -> Lighting.Technology), bright clear daylight, light-blue
        haze, +saturation/contrast, real drifting Clouds; terrain colours + grass blades (`MapBuilder/
        Ground.luau`).
      - Terrain replaces the flat outer-ground plates; every world has hills with forests (or mesas) on
        the horizon (`horizon` in Themes.luau).
      - Backyard: vivid natural house colours, shutters / trim / porches, shingle roofs, yard details
        (trampoline, pool, picnic tables, hedges, flower beds), a street with lamps and parked cars and
        a second row of (simpler) houses, a pond.
      - Sandlot: grass / sand patches, red-rock mesas, coloured shipping containers, school bus, mural wall.
      - Stadium: bright blue seats, multicolour crowd blocks the whole way down, flags, parking with cars,
        tree rows, a city skyline.
      Parts: Backyard ~4800, Sandlot ~1400, Stadium ~5400 (was ~2100 / 1300 / 2500) - watch on phones.
      Next: the user's screenshots from the real game (the preview has no materials / terrain detail).

3. **Retention** - DONE (2026-12-30, not yet seen in game). Rules + tuning: `shared/Retention.luau`;
   server: `RetentionService.luau` (daily streak, 3 daily quests seeded by user+day, rebirth),
   `LeaderboardService.luau` (OrderedDataStores "Longest Hit" / "Most Earned", boards in every lobby,
   refresh every 2 min, test/Studio stores separate). Data fields: Daily, Quests, Rebirths, Boosts,
   Receipts. Cash multiplier = gamepass x (1 + 0.5 per rebirth) x (1 + 10% per completed index world);
   luck x2 while a boost runs (day-7 reward). UI: tiles Quests + Daily (red dots), Daily pops up once
   per session, Pets panel tabs My Pets | Index (silhouettes), rebirth card in Worlds, luck chip.
   Logic unit-tested in Lune with a fake clock (all checks pass).
4. **Publish readiness** - DONE except what only the user can do:
   - Session locking in `DataService` (`_Lock = { JobId, Time }` in the save; waits for / takes over
     stale locks; a session whose lock was taken stops saving). Tested in Lune with fake servers.
   - Developer products (`Config.DevProducts`: CashSmall, CashBig, LuckPotion) + `ProductService`
     (ProcessReceipt, receipt ids remembered in data.Receipts, saved before PurchaseGranted). Store
     section "Cash & Boosts"; free "test" buttons where test tools are on.
   - `Config.TestMode = false` (2026-12-30). Studio keeps test tools + its own save store.
   - Anti-cheat already in place: server-side swing maths + timing checks, action rate limit (10/s,
     burst 20), argument validation, boundary safety net, test actions refused outside test tools.
   - Gamepasses + developer products created by the user (2026-12-30, icons from `tools/icon-gen`, prices =
     PriceHint); IDs in Config. In Studio the R$ buttons open a test purchase (real receipt code, no Robux);
     "Studio: free" / "Studio: toggle" skip the prompt. Not yet test-bought.
5. **More content** - World 4 **Beach** DONE (2026-12-30, not yet seen in game): wall at 3M ft, unlock
   $5B + 1.0x Stadium wall, bar speed 1.4, 5 zones. Bats Driftwood / Coral / Tsunami, balls Beach Ball /
   Pearl / Sunstone (`Skins.luau`), 9 pets Sand Crab ... Pearl Pegasus (Secret) with `LOOKS`. Map
   (`Themes.Beach`): sand field, terrain sea on the left (`Ground.Sea`, water up to y 0), pier, sailboats,
   boardwalk with 5 shops, umbrellas, palms, lifeguard towers, sandcastles, dunes; bamboo fences as the
   barriers (audit: closed). Dispenser: surf-shack air cannon on a bamboo stand. Tropical noon lighting
   (`WorldLook`), leaderboards, music = reused Backyard/Sandlot tracks, new `AmbientBeach` (waves + gulls,
   uploaded by the user). ~4.7k parts.
   Next world ideas: city rooftop / Moon. New worlds: add to `Worlds.luau` with a `Theme.Style`, a theme
   function in `Themes.luau`, a dispenser in `Dispensers.luau`, pet entries in `Pets.luau` + `LOOKS`,
   skins in `Skins.luau`, `PLAY_AREAS`, leaderboard `SPOTS`, a `WorldLook` preset, music/ambience in
   `Sounds.luau`.

### Unverified in game / watch list
- Stadium crowd (user: "sounds weird and is loud, covers the music"): the voiced murmur is gone. Ambience =
  breeze + faint crowd air + scattered claps + a distant clap chant once per loop, Volume 0.25. Crowd only
  reacts to GREAT (cheer) and PERFECT / record / over the wall (roar), quieter (0.4 / 0.6). The synthetic
  voices are the weakest generated sounds: avoid constant voice layers; prefer claps for crowd texture.
  New AmbientStadium uploaded by the user (ID 72532877346239, 2026-12-30); not yet reviewed in game.
- Sounds play in game once the place is **published** by the same owner as the audio (unpublished
  Baseplate = silent). User reported sounds a bit late in Studio: fixed by preloading all sounds at start,
  pooling 2D one-shots (no new Sound per play) and playing UI clicks on press. Not yet re-checked by the user.
- Sounds: the generated files were never listened to (checked only by numbers and spectrograms:
  levels, no clicks, seamless loops). `upload.py` is tested only against a fake server.
- Sounds: never heard in game yet. Other players' hits and all landings are 3D (heard up to 250 studs
  from the camera), your own hits are 2D. Landings of your own Auto Swing far down the field may be
  too quiet to hear.
- Particle textures use built-in `rbxasset://textures/particles/{fire_main,smoke_main,sparkles_main}.dds`
  (effects, pet flames). If they don't show, swap the paths in `HitEffects.luau` / `PetModels.luau`.
- Performance: pets are 29-191 parts (avg ~84); 6 per player. Culled beyond 220 studs
  (`DRAW_DISTANCE` in `PetFollower.luau`). Pets panel builds a 3D preview per card (only rebuilt when
  pets/equips change) - if slow with 100 pets, render previews only for visible cards.
- Map: Atmosphere `Density` 0.27 (`setupLighting` in `MapBuilder/init.luau`) may be too hazy; Backyard
  world sign may cover upper house windows; stadium crowd ~1400 parts.
- Auto Swing still animates the character even if the player walks (only manual swings lock movement).
- Old saves: the real DataStore moved from `_v1` (contains test-mode cash) to `_v2`, so everyone starts
  fresh. Changing the name back restores v1.

### First-time tutorial (client/Tutorial.luau)
Speech bubble + bouncing pointer: SWING -> power (tap at the top) -> aim up/down -> aim sideways -> "every hit
finds a pet" -> open the Shop -> claim the Daily reward -> done. Steps advance on game events
(`SwingController.OnEvent`, `Panels.OnOpen`, `PetReveal.IsBusy`); cancelling a swing goes back to step 1.
Shown once per account: `data.TutorialDone` (false for new players; saves from before the tutorial count
as done). "Skip tutorial" on the non-swing steps. The daily pop-up waits until the tutorial is done.
Studio: Store -> Test tools -> "Tutorial again". Preview scenes `tut_*` (two render passes so the pointer
uses real positions). Not yet tried in Studio.
