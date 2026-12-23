# Nuketown

A custom Survival map for Black Ops 7 Zombies on Paradox Junction, made for Kronos and inspired by Nuketown Zombies from Black Ops II.

Start in the ruined neighborhood and watch the sky. Perk machines, the Arsenal, and Pack-a-Punch fall out of the mushroom cloud as the rounds go on.

## Download

Install it from the **Kronos Workshop**, or get **Nuketown-1.3.zip** from [Releases](https://github.com/DellxCell/Nuketown/releases/latest) and follow the [install steps](#install).

Choose **Nuketown** in **Zombies → Survival** or **Cursed Survival**, in Solo or Squads. For **Mr. Peeks Mayhem**, select Nuketown in Cursed Survival and equip the Mr. Peeks relic.

## Features

- **16 machine drops.** All 14 individual perk machines, the Arsenal, and Pack-a-Punch arrive at separate landing spots. Each spot gets one machine. Wunderfizz is disabled.
- **A drop every two rounds.** An inbound siren and countdown announce each landing. In Solo, Quick Revive arrives first. In Squads, the full lineup is shuffled.
- **Trinity Ave roadblock.** The truck seals off the intact neighborhood. The Mystery Box, zombies, and Mr. Peeks eggs use the playable side.
- **Past Mystery Box.** The wooden Mystery Box from the past timeline stands on its table at each Nuketown Box spot from the start of the match.
- **Sundergat workbench.** The truck door costs 5,000 Essence.
- **Custom loading screen.** The match opens with comic artwork.
- **[Save & Quit](#save--quit).** In Solo. Nuketown has its own save, and the machines that have landed come back with it.

## Confirm Loadout options

Choose Nuketown and open **Confirm Loadout**. Both switches appear beside **In-Game Pack-a-Punch Camos**. They start on by default, and Kronos remembers your choices for new Nuketown matches.

**Drop HUD** controls the stopwatch and its ticking sound while a machine falls.

![Drop HUD toggle on the Confirm Loadout screen](Screenshots/drop-hud-toggle.png)

**GobbleGums** lets you enable or disable GobbleGums for the match.

![GobbleGums toggle on the Confirm Loadout screen](Screenshots/gobblegums-toggle.png)

## Screenshots

| Inbound drop | The Arsenal | Pack-a-Punch |
| --- | --- | --- |
| ![An inbound drop streaking past the mushroom cloud](Screenshots/from-the-sky.jpg) | ![The Arsenal beside the backyard fence](Screenshots/arsenal.jpg) | ![Pack-a-Punch and the Arsenal below the mushroom cloud](Screenshots/pack-a-punch.jpg) |

| Landing spot | Sundergat workbench | Mystery Box |
| --- | --- | --- |
| ![A stack of crates marking a landing spot](Screenshots/landing-spot.jpg) | ![The Sundergat workbench inside the truck](Screenshots/sundergat-workbench.jpg) | ![The wooden Mystery Box in front of a collapsed fence](Screenshots/mystery-box.jpg) |

## What's new

**1.3**

- Nuketown has its own save. Saving Nuketown no longer replaces your regular Paradox Junction or Pre-Nuked save, and they no longer replace it.
- Using Save & Quit before the first round is over now tells you to finish the round, instead of making an empty save.

**1.2**

- The weapon now rises out of the past Mystery Box at the past Box's height. In 1.1 it could float high above the Box, at the future Box's height.

**1.1**

- The Mystery Box is now the wooden past-timeline Box, standing on its table, at all three Nuketown Box spots. It's in place from the start of the match.

**1.0.1**

- Fresh installs now use all eight playtested landing positions, including their height and facing direction.

**1.0**

- The Sundergat truck door now costs 5,000 Essence.
- This build includes the 16-drop schedule, Cursed Survival, Mr. Peeks Mayhem, and the comic loading screen.

## Requirements

- Black Ops 7 with Kronos set up. Run the Kronos launcher at least once.

## Install

**From the Kronos Workshop:** find Nuketown and install it. If you already have it, press **UPDATE** when 1.3 shows up.

**By hand:**

1. Download **Nuketown-1.3.zip** from [Releases](https://github.com/DellxCell/Nuketown/releases/latest).
2. Close Black Ops 7 and KronosLauncher.
3. If you're updating, delete the old `C:\Kronos\cod25\kronos\mods\nuketown_survival` folder first. Your saves aren't in it.
4. Extract the ZIP into `C:\Kronos\cod25\kronos\mods`. You should see `mods\nuketown_survival\mod.json` alongside the `images`, `lua`, and `scripts` folders inside `nuketown_survival`.
5. Enable **Nuketown** in Kronos and launch Zombies.

Use the ZIP for manual installation. The individual files and `entry.json` in the release are for the Kronos Workshop.

## Save & Quit

Save a Solo match from the pause menu and pick it up later, even after restarting the game. **Continue Saved Game** shows it as Nuketown. **Resume** brings back the mode, the machines that have landed, and the Drop HUD and GobbleGums choices of that match.

- **Nuketown has its own save.** Regular Paradox Junction and Pre-Nuked keep theirs, and none of them replaces another. If you play Pre-Nuked too, update it to 1.2.
- **Finish your first round before you save.** The game saves at the end of each round.
- **Keep the mod on** to see your Nuketown save.
- **Have a save from 1.2 or older?** It still shows up and resumes. When you save that match again, it moves to Nuketown's own save. The old one stays in the list as "(old save)" until a regular Paradox Junction save replaces it.

## Known issues

- If the match opens on a black screen with Carry-forward enabled, turn it off in KronosLauncher and restart the game.
- If a stock Cursed Survival save still shows the Nuketown label after saving with the mod disabled, resume it and save again with the mod enabled.

Made by DellxCell.
