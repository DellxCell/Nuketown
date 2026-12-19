<img src="../assets/icon.svg" width="64" height="64" alt="">

# Nuketown

A Kronos Zombies mod by DellxCell for Paradox Junction. Individual perk machines, the Arsenal and Pack-a-Punch fall from the sky as the rounds go on. Wunderfizz stays disabled.

Choose **Nuketown** from **Survival** or **Cursed Survival** in Solo or Squads. For **Mr. Peeks Mayhem**, choose Nuketown in Cursed Survival and equip the Mr. Peeks relic.

## Drop schedule

Scheduled drops start at round 2 and repeat every two rounds until all machines have landed. Each warning starts ten seconds after the scheduled round is reached. If a round ends before the warning, the next drop is scheduled two rounds after the warning actually starts.

In Solo, Quick Revive drops first, with its warning starting about 45 seconds after spawn. The other 15 machines are shuffled. In Squads, all 16 machines are shuffled. Each machine lands 14 seconds after its warning.

## Landing spots

Each machine takes a random free spot from all 16 locations, including saved spots. Each spot is used once per match.

| Spot | Position | Source |
|---|---|---|
| `quick_revive_spot` | 55518, -30970 | stock Quick Revive |
| `house1_upstairs` | 55168, -30408 | stock perk group 3 |
| `house2_upstairs` | 56325, -31532 | stock perk group 1 |
| `house1_backyard` | 54499, -29665 | stock perk group 2 |
| `house2_backyard` | 57082, -32530 | stock perk group 4 |
| `arsenal_spot` | 55534, -31640 | stock Arsenal |
| `house1_downstairs` (spare) | 55338, -30315 | intact side's perk group 7, moved to the ruined side |
| `house2_downstairs` (spare) | 56325, -31486 | intact side's perk group 5, moved to the ruined side |

The two downstairs spots come from the intact neighborhood. The eight additional defaults use the playtested coordinates and facing directions in `spare_spots()`. A valid locally saved layout can override those eight spots.

### Junk piles (0.2.85)

As in BO2 Nuketown, each of the 16 spots holds a pile of old trunks about 5.5 ft tall until its machine lands. The pile is removed the moment the machine hits the ground. It's modeled on BO2's pile: trunks only, in four layers that get smaller toward the top, each trunk twisted a little. The bottom and second layers are two trunks set at an angle, and a tiny bucket sits on top. The models are `military_cp_crafting_crate_metal` (scaled with `setscale`) and `decor_misc_props_01_bucket_metal`. `decor_metal_bucket_small_01` never rendered. Each pile checks player movement against the six angled trunks and reserves space on the zombie navigation mesh. Both checks stop when the machine lands. The runtime log records the number of guards started, the first nearby player position and the first correction.

The six fixed spots keep the map's collision. For the ten extra spots, the mod looks for a collision brush at an original perk marker and rotates a copy to match each new spot. A perk keeps the copy when it lands. The Arsenal and Pack-a-Punch clear the copy and use their own service setup. If no suitable brush is available, the scripted crate check still runs until impact. In the runtime log, `perk_clip_source` identifies the source and `site_clip_*` reports placement or a reason the copy was skipped. `pile_first_brake` and `pile_first_contact` distinguish slowing down from correcting an overlap.

## Trinity Ave is sealed

The map's own truck and its collision brush block the street. Survival drives that truck away at the start, so once the drive has stopped the mod plays the map's start animation on it again at the regular Paradox Junction roadblock spot (`native_truck_reparked`). If the map's truck or brush can't be found, a copy truck with a footprint guard is used instead.

- The street zones (`zone_street_1/3/4/5/6/7_f` and `zone_street_5_f_garage`) spawn no zombies.
- The Mystery Box site on that street is taken out of the rotation.
- Lucky Egg locations must have both the Mr. Peeks perch and the egg landing on the accessible side of the ruined map.
- 0.2.37 switched to the copy truck after a client freeze. The copy truck's collision didn't work, and the freezes continued with it. Version 0.2.66 restored the map's own truck.
- A backup wall covers any gap around the truck. A player who gets clearly behind the truck line, on the Trinity Ave side, is put back where they stood a moment before. Standing next to the truck never triggers it. Any zombie that ends up there is moved to a cul-de-sac entry.

## Opening controls

Version 0.2.133 uses a single HUD check for each life of the host. It begins at least five seconds after spawn and three seconds after the native fade flag. If the flag is missing, the visibility check begins at 20 seconds. Two clear samples after loading let an ordinary match start even if the host is idle. Moving more than 64 units and turning more than five degrees also allows play when the HUD stops replying.

In solo round one, four dark samples with clear world and HUD layers can trigger a native fade retry for the stationary host. A silent HUD gets at most one native retry. A late dark report can still continue the recovery. Loading has its own reply and cannot trigger this retry. If the native fade fails, the HUD tries to clear the two intro layers. It checks for a stale total fade twice and requires server approval before resetting it.

In 0.2.141 the HUD checks its timer every two seconds for up to 40 seconds. If the timer stops, a second UI element takes over once and reads the recovery state again. The backup closes when gameplay starts. The HUD allows up to six seconds for the server to approve a reset while the same stale fade remains visible to the HUD on consecutive samples. A new transition or a gap over two seconds cancels the pending reset. Each reply has at most three write attempts per request.

If the HUD never replies, the stationary solo host in round one gets one native fade retry. With the same request still unanswered three seconds later, the server can try releasing controls once. A loading reply prevents this fallback. The server records the attempt in `silent_controls_release_ms` and waits for movement or a turn before starting world changes. This cannot restart a frozen game client.

After a dark recovery the server can release controls once, only after two visible samples on the same life. Movement, a turn, a player joining, or a late reply cancels the release. If the host has remained still, the mod waits for movement over 16 horizontal units or a turn over five degrees before starting the truck, piles and drops. This keeps a forced overlay reset from starting the countdown while a player is stuck.

## Scoreboard

Version 0.2.150 stops the server from intervening in the opening fade. Every saved match where the HUD first reported `dark` and the server answered with a native fade retry and a HUD reset ended stuck before play, frozen, overflowed or crashed; 0.2.149 waited 70 seconds with the scoreboard open. The server now records `intro_dark_ms` and keeps waiting. A `visible` reply or movement with a turn starts the drops, and `intro_timeout_ms` records a start 45 seconds after the fade began if neither arrives. It never changes the fade or the player's controls.

In Nuked Survival, version 0.2.147 keeps the standard scoreboard tabs while the host waits for gameplay to start. The optional Kronos Objective tab returns on the next open after the server signals `play`. The log entry `opening with standard tabs` confirms the startup workaround ran. Kronos can still log `objective tab added` because it constructs the extra entry before the mod filters it out.

The mod also skips the extra GobbleGum pack card inside the scoreboard. Equipped gums and the pack picker stay available. These changes address repeated crashes during scoreboard startup. The exact cause is unconfirmed.

## The drop

The drop stopwatch sits below the minimap and follows the 14-second native countdown. It uses three local textures in the mod's images folder (nd_stopwatch_face.png, nd_stopwatch_needle.png, and nd_stopwatch_glass.png). A short built-in click plays once per second. The Drop HUD toggle on the Confirm Loadout screen controls both the watch and the click. It and the GobbleGums toggle show only for Nuketown. Both are on by default. Kronos stores the two choices in `kronos/bo6/picks.json` and restores them at launch.

The solo warning uses the air-raid loop in the merged Battle Royale bank. Its alias is `affcabff57608db8`. The HUD stops it at impact and tries the stock siren once if the audio engine rejects the request or reports it inactive after five polls. Co-op uses a shared source above the landing spot. Preview skips audio preparation.

The `nd_siren` signal carries the drop number until impact. The `:br` suffix selects local playback. A bare number leaves playback to the server. With a clock and a verified restore record, music, dialogue and cinematic music drop to 5%. Quieter settings, Master and Effects stay unchanged. The mix restores at landing or after an 18-second timeout.

In `runtime.json`, `drop_N_siren` records the requested route. For solo, check `poi_reg.log` for `affcabff57608db8 playing true`. This confirms the engine reports active playback. A request ID alone does not establish playback or audibility.

From the school bus roof, look toward the upper left opening in the mushroom cloud. In 0.2.173 each drop travels straight from the cloud opening to its selected spot. It covers 63% of the distance in 12.39 seconds and the last 37% in about 1.61 seconds without turning. A single timed wait triggers the final move independently of position sampling.

The crossed exhaust keeps one heading throughout the drop. Every half second the script checks the direction toward the first player. Within about 32 degrees of head-on it adds an orange glow and fireball 18 units inside the exhaust. The attachment uses a 3.5 scale and is removed beyond 42 degrees. The embers stay attached throughout. The effect is shared in co-op. The log records the halfway mode in `drop_N_streak_halfway_soft` and any orange glow request in `drop_N_streak_orange_ready`. Check `drop_N_streak_front_ready` for the extra fireball request. The level contrail tag follows the same straight line and speed changes as the fire. Run `node tests/flight-log.cjs path/to/runtime.json` after a drop to check the sampled headings against the path, compare fire and smoke positions at 25% and 75% of the countdown and verify the landing.

The runtime log records the fire's starting position in `drop_N_streak_start` and the landing position in `drop_N_target`. Check `drop_N_streak_core_ready` for the wider exhaust, `drop_N_streak_cross_ready` for the second exhaust sheet and `drop_N_streak_ribbon_ready` for the ribbon. These entries confirm that the script issued the effect calls. Check visibility in-game against the darker part of the cloud around seven seconds left. Compare the `_early`, `_quarter`, `_halfway`, `_three_quarters`, `_finish_start`, `_finish_mid` and `_end` samples to check progress along the line.

## Zombie outfits

Nuketown uses the map's regular mix of zombie outfits, including any hazmat zombies the map spawns on its own.

## Install

Copy `nuketown_survival` into `cod25/kronos/mods` and enable **Nuketown** in the Kronos mod list.

## Save & Quit

Use the game's **Save & Quit** menu in a solo Nuketown match. Survival, Cursed Survival, and Mr. Peeks Mayhem use the shared Paradox Junction slot. Continue Saved Game shows Nuketown's name and mode, with the stock Nuked artwork, for a save made in Nuketown. Resume uses the native checkpoint for that mode and loads the ruined Nuketown variant. Saving a stock Paradox Junction match in the shared slot replaces the previous save and brings back the stock presentation.

Cursed Survival's checkpoint refuses a save if the save context changes during the match (`save_refused_changed_context`). For Cursed Survival and Mr. Peeks Mayhem, Nuketown therefore leaves the native context alone and records the mode as `nd_save` in Kronos's saved picks (`kronos/bo6/picks.json`). A failed save restores the previous record. A stock Cursed save on Paradox Junction made with the mod turned off does not update that record, so its row can still read Nuketown. Re-save it with the mod enabled to fix the label.

Earlier Nuketown builds did not write a map tag or ship a save companion. An untagged save remains a native Paradox Junction save because its metadata cannot identify which variant created it. This update leaves those saves alone. For a legacy **Pre-Nuked** save, leave its old companion in place until you resume and re-save it using Pre-Nuked 0.3.61 or later.

## Workshop packaging

Use `nuketown_survival/` as the package root. Include `mod.json`, `scripts/zm_nuked_drops.gsc` and the three `lua/zm_nuked_drops_*_post.lua` files. Audio uses game assets in place. No global overrides or external player are needed.

For a Workshop release, use the ID `nuketown_survival` and the type `script`. Upload the files individually to a versioned GitHub release. List each install-relative path, exact byte size, empty hash and direct HTTPS download URL in the catalog entry. Supply a separate 16:9 in-game PNG or JPG up to 16 MB for the preview. See the [Kronos submission guide](https://github.com/Divity/kronos-data/wiki).

## How it works

- **Perks** keep their original markers when selected by the map. The mod adds a separate marker for each missing type from the 14 observed in Nuked Survival. The stock builder creates the machine and purchase trigger at impact.
- **Pack-a-Punch and Wunderfizz** are held by excluding the current variant from their ruined-side markers. Only Pack-a-Punch is released at its drop. Other modes restore both markers.
- **Arsenal (`arsenal`):** it spawns later, so the instance system's handler is swapped for one that keeps the instance. At the drop the stock handler runs.

## Playtest

Start a Nuked Survival match and check that there are no perk machines, Wunderfizz, Arsenal or Pack-a-Punch, including down Trinity Ave. In Solo, move and look around through the 14-second mark. The match timer should keep advancing. Watch the cloud at 30 seconds for Quick Revive. The mod writes `kronos/nuked_drops/runtime.json` with these values:

- `hook_*`: whether each machine was held before the map spawned it (`marker_held`, `wrapped_at_frame_N`). `already_spawned` or `marker_missing` means it appeared anyway.
- `held_at_start` should list 14 distinct perks, Arsenal and Pack-a-Punch. Check `drop_N_spot` for each landing and `clip_*` for Pack-a-Punch collision.
- `held_at_start`: what was held back.
- `drop_interval_rounds`: the two-round interval between scheduled drops.
- `next_drop_round`: the round the next drop is scheduled for.
- `drop_N`, `drop_N_round` and `drop_N_spot`: what dropped, on which round, and where.
- `road_truck_status` records whether the stationary model persisted after spawn. `road_truck_spawn_ms` records when it was placed, and `road_truck_guard` records whether its footprint is blocked.
- `opening_fade_start_ms` records the native flag. `idle_check_ms`, `intro_origin` and `intro_view` describe the start of the HUD check. `opening_clear_sent_ms` records a dark recovery and `unanswered_fade_ms` records a silent retry.
- `intro_reset_allowed_ms` records when the server approved a stale fade reset. `intro_reset_timeout_ms` records when the approval window closed without a reset. Both events now save immediately.
- `intro_visible_ms` and `intro_controls_release_ms` distinguish the HUD response from the control release. A release is only an attempt. After a stall, `waiting_for_input` means the mod has yet to observe a turn or movement. `intro_input_ms` records that observation.
- `opening_gate` records `visible`, `recovered_input` or `movement_and_turn`. `play_start_ms` records when gameplay work began.
- `sealed_zones_closed` and `sealed_box_sites`: the zones and box sites that were closed.
- `players_returned_from_trinity` and `zombies_moved_from_trinity`: how often the invisible wall kicked in. `trinity_entry_N` and `trinity_entry_N_from` (first eight) show where a player got into the street, to find gaps that need a prop.

0.2.28 was played: the truck and its collision were re-parked at the blocking spot (`native_truck_reparked`, brush at 54970, -31566, 549) and the collision blocks.
