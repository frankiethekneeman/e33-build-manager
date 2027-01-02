## Description

Build Manager lets you keep named builds (weapon, Pictos, Luminas and skills) and swap between
them in a click. Builds are small text files you can edit and share.

Source and licence (GPL-3.0-or-later): <https://github.com/frankiethekneeman/e33-build-manager>

## Installation instructions

Use Vortex, or put the BuildManager folder in Sandfall/Binaries/Win64/ue4ss/Mods
(WinGDK instead of Win64 on Game Pass).

Tested on the Steam version. The Game Pass version is untested; reports welcome.

**Back up your save before using any mod.**

## Main features

- A **Builds** button on each character's overview: load, save or delete builds.
- A **Party Builds** button on the party screen: dress several characters at once. Pictos can
  change hands between them. **New Party Build** takes what each character has on or one of
  their saved builds. **Edit** changes who is in one and what they wear. Deleting a party
  build also deletes the builds of its name that it uses.
- Hold **Export Catalog** on the party screen to write out everything you have, with levels,
  stats, what is equipped and what weapon upgrades cost, for planning and writing builds.
- A build that cannot be worn in full is not offered: **Failed Loads** lists it and says why,
  and a party build can be fixed or deleted from there.
- Ships with one build, **Empty**, which takes off all Pictos, Luminas and skills.
- Mouse, keyboard and controller.
- A notice at the title screen says it is loaded. It and party builds can each be turned off
  in settings.json.

It does not change who is in your party, and it only equips things you already have.

## Writing and sharing builds

Each build is a small JSON file in the mod's Builds folder. To share one, send the file.
[The guide](https://github.com/frankiethekneeman/e33-build-manager/blob/v{version}/docs/builds.md) covers what goes in it and why one might not load.

## Requirements

- [UE4SS for Clair Obscur](https://www.nexusmods.com/clairobscurexpedition33/mods/630)

## Shout outs

JSON reading is [rxi/json.lua](https://github.com/rxi/json.lua) (MIT).
