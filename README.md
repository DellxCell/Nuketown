# Nuketown

A custom Survival map for Black Ops 7 Zombies on Paradox Junction, made for Kronos and inspired by Nuketown Zombies from Black Ops II.

Start in the ruined neighborhood and watch the sky. Perk machines, the Arsenal, and Pack-a-Punch fall out of the mushroom cloud as the rounds go on.

## Download

Get **Nuketown-1.2.zip** from [Releases](https://github.com/DellxCell/Nuketown/releases/latest) and follow the [install steps](#install).

Choose **Nuketown** in **Zombies → Survival** or **Cursed Survival**, in Solo or Squads. For **Mr. Peeks Mayhem**, select Nuketown in Cursed Survival and equip the Mr. Peeks relic.

## Features

- **16 machine drops.** All 14 individual perk machines, the Arsenal, and Pack-a-Punch arrive at separate landing spots. Each spot gets one machine. Wunderfizz is disabled.
- **A drop every two rounds.** An inbound siren and countdown announce each landing. In Solo, Quick Revive arrives first. In Squads, the full lineup is shuffled.
- **Trinity Ave roadblock.** The truck seals off the intact neighborhood. The Mystery Box, zombies, and Mr. Peeks eggs use the playable side.
- **Past Mystery Box.** The wooden Mystery Box from the past timeline stands on its table at each Nuketown Box spot from the start of the match.
- **Sundergat workbench.** The truck door costs 5,000 Essence.
- **Custom loading screen.** The match opens with comic artwork.
- **Solo Save & Quit.** Resume through the game's Continue Saved Game menu.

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
| ![A stack of crates marking a landing spot](Screenshots/landing-spot.jpg) | ![The Sundergat workbench inside the truck](Screenshots/sundergat-workbench.jpg) | ![The wooden Mystery Box beside the burnt-out bus, under the mushroom cloud](Screenshots/mystery-box.jpg) |

## What's new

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

1. Download **Nuketown-1.2.zip** from [Releases](https://github.com/DellxCell/Nuketown/releases/latest).
2. Close Black Ops 7 and KronosLauncher.
3. Extract the ZIP into `C:\Kronos\cod25\kronos\mods`. You should see `mods\nuketown_survival\mod.json` alongside the `images`, `lua`, and `scripts` folders inside `nuketown_survival`.
4. Enable **Nuketown** in Kronos and launch Zombies.

Use the ZIP for manual installation. The individual files and `entry.json` in the release are for the Kronos Workshop.

## Save & Quit

Nuketown and Paradox Junction share a native save slot. Saving a new game in that slot replaces the previous save. An older untagged save keeps its native Paradox Junction identity.

For a legacy Pre-Nuked save, keep the old companion installed until you've resumed and re-saved using Pre-Nuked 0.3.61 or later.

## Known issues

- If the match opens on a black screen with Carry-forward enabled, turn it off in KronosLauncher and restart the game.
- If a stock Cursed Survival save still shows the Nuketown label after saving with the mod disabled, resume it and save again with the mod enabled.

[Development and Workshop packaging notes](docs/development.md).

Made by DellxCell.
