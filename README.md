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
- **The whole party:** on the party screen, press **Party Builds**, at the bottom left. This does not change who
  is in the party.
- **Delete:** right-click a build, or highlight it and use the **Delete** prompt. Hold to
  confirm.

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

**Party Builds**, on the party screen:

![The party screen with the Party Builds button](docs/screenshots/party-screen.png)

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

To share a build, send the file; it goes in the same folder on the other side, which you can
make if it is not there yet. It loads only if they have everything in it.

```json
{
  "name": "Boss",
  "character": "Maelle",
  "loadout": {
    "weapon": "...",
    "pictos": [],
    "luminas": [],
    "skills": []
  }
}
```

Items and skills go by the game's internal names. The easy way to get them right is **New
Build**. A build in `Everyone` has no `character`. A build without a `weapon` keeps the one
held.

A party build names each character's build, or one build name for everyone:

```json
{ "name": "Boss", "builds": { "Maelle": "Boss", "Lune": "Boss" } }
```

```json
{ "name": "Empty", "everyone": "Empty" }
```

## Developing

Tools are pinned in `.tool-versions`: run `asdf install`, then `./check.sh`, which is all
that CI runs. The tests drive the mod's Lua against a stand-in for the game
(`tests/fake_ue4ss.lua`). Releases are drafted by the Release action; publishing the draft
sends it to Nexus ([docs/nexus](docs/nexus/README.md)).

## Licence

Copyright (C) 2026 frankiethekneeman. GPL-3.0-or-later; see `LICENSE`.

JSON reading is [rxi/json.lua](https://github.com/rxi/json.lua), MIT; its notice is in
`Scripts/json.lua`.
