# Build Manager

Save, load and share character builds in *Clair Obscur: Expedition 33*, from the game's own
menus. A build is a weapon, Pictos, Luminas and skills.

## Requires

UE4SS for Clair Obscur: <https://www.nexusmods.com/clairobscurexpedition33/mods/630>

Tested on the Steam version with UE4SS 4.0.0. The Game Pass version is untested.

## Install

- **Vortex:** install the zip like any other mod.
- **By hand:** put the `BuildManager` folder in `Sandfall/Binaries/Win64/ue4ss/Mods`
  (`WinGDK` instead of `Win64` on Game Pass).

## Use

- **One character:** open their overview and press **Builds**. Pick a build to wear it, or
  **New Build** to save what they have on.
- **The whole party:** on the party screen, press **Party Builds**, at the bottom left. Pick one to wear it,
  or **New Party Build** to make one. This does not change who is in the party.
- **A new party build:** everyone starts with what they have on. Choose a character to give them one of
  their saved builds instead, or to leave them out, then press **Save**, at the bottom right (F, or Y), and name it.
- **Edit a party build:** right-click it, or highlight it and use the **Edit** prompt (E, or Y). Change
  who is in it and which saved build each wears. Its name stays.
- **Delete:** for a character's build, right-click it, or highlight it and use the **Delete** prompt. For
  a party build, use **Delete** on its edit page, which also deletes the characters' own builds of exactly
  that name that it uses. Hold to confirm.
- **Catalog:** on the party screen, hold **Export Catalog** (T, or click the right stick). It
  writes `catalog.json` to the `BuildManager` folder: every weapon, Picto, Lumina and skill
  you have, under both the name a build file uses and the name on screen, with levels, stats,
  what is equipped and what weapon upgrades cost.

**Empty** takes off all Pictos, Luminas and skills, and leaves the weapon.

Loading a build never takes a Picto from someone it is not dressing, and a build that cannot
be worn in full is not offered. **Failed Loads** says why.

Back up your save before using any mod.

## Screenshots

**Builds**, on a character's screen:

![Lune's character screen with the Builds button](docs/screenshots/character-screen.png)

A build file that can't be worn isn't offered. It's counted under **Failed Loads**, which says why:

![Lune's list of builds, with Failed Loads](docs/screenshots/lune-builds.png)

![Maelle's list of builds](docs/screenshots/maelle-builds.png)

**Export Catalog** and **Party Builds**, on the party screen:

![The party screen with the Export Catalog prompt and the Party Builds button](docs/screenshots/party-screen.png)

With party builds [turned off](#settings), only **Export Catalog** is added:

![The party screen with only the Export Catalog prompt added](docs/screenshots/party-screen-no-builds.png)

![The list of party builds](docs/screenshots/party-builds.png)

## Settings

`ue4ss/Mods/BuildManager/settings.json` is created the first time you reach the title
screen.

- `"partyBuilds": false` removes the **Party Builds** button, from the next time you open the
  party screen.
- `"loadedToast": false` hides the **Build Manager loaded** notice at the title screen.

## Sharing builds

Builds are small JSON files under `ue4ss/Mods/BuildManager/Builds`. Keep a copy of that folder
before updating or removing the mod.

| Folder | Holds |
| --- | --- |
| `Builds/<Character>/` | That character's builds |
| `Builds/Everyone/` | Builds any character can wear |
| `Builds/Party/` | Party builds |

To share a build, send the file. [Writing and sharing builds](docs/builds.md) covers the
format, party builds, and why one might not load.

## Developing

Tools are pinned in `.tool-versions`: run `asdf install`, then `./check.sh`, which is all
that CI runs. The tests drive the mod's Lua against a stand-in for the game
(`tests/fake_ue4ss.lua`). Releases are drafted by the Release action; publishing the draft
sends it to Nexus ([docs/nexus](docs/nexus/README.md)).

To try a branch in the game, run `uv run python tools/install.py "<UE4SS's Mods folder>"`,
or set `E33_MODS` to that folder. The installed copy takes the branch's name as its version,
so its log line says which build is running and its `$schema` links lead to that branch, once
pushed. Restart the game afterwards.

The [schemas](schema) are the mod's public API, so a change to one decides how far the
version moves:

- **Major:** other people's code would have to change: a key dropped or renamed, a
  declared order changed, or any other break in what was promised.
- **Minor:** their code could make use of it, but need not change: a key added, or an order
  declared for a list that had none.
- **Patch:** never a change to the format. Rewording a description is the most it can be.

## Licence

Copyright (C) 2026 frankiethekneeman. GPL-3.0-or-later; see `LICENSE`.

JSON reading is [rxi/json.lua](https://github.com/rxi/json.lua), MIT; its notice is in
`Scripts/vendor/json.lua`.
