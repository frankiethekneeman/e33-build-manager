# Writing and sharing builds

A build is a small JSON file in `ue4ss/Mods/BuildManager/Builds`. You never need to write
one by hand: **New Build** saves what a character has on, and **New Party Build** puts a
party build together. This page is for editing, sharing and fixing them.

| Folder | Holds | Offered to |
| --- | --- | --- |
| `Builds/<Character>/` | That character's builds | That character |
| `Builds/Everyone/` | Builds anyone can wear | Every character |
| `Builds/Party/` | Party builds | The party screen |

Any file name ending `.json` will do; the list shows the `name` inside. The files are read
each time a list opens.

To share a build, send the file. It goes in the same folder on the other side, which can be
made by hand if it is not there.

## A build

```json
{
  "$schema": "https://raw.githubusercontent.com/frankiethekneeman/e33-build-manager/main/schema/build.schema.json",
  "name": "Boss",
  "character": "Maelle",
  "loadout": {
    "weapon": "WeaponsInternalName",
    "pictos": ["AutoShell"],
    "luminas": [],
    "skills": []
  }
}
```

| Field | Needed | Holds |
| --- | --- | --- |
| `name` | Yes | The name shown in the list |
| `character` | Yes, except in `Everyone` | The same name as the folder. Gustave is `Frey` |
| `loadout.weapon` | No | Left out, the character keeps the weapon they hold |
| `loadout.pictos` | Yes, may be empty | Up to 3 |
| `loadout.luminas` | Yes, may be empty | As many as the character's Lumina points allow |
| `loadout.skills` | Yes, may be empty | Up to 6 |
| `$schema` | No | Where editors find the format, for the version named in it. The mod ignores it |

A build replaces what is on: an empty list takes everything in it off.

A character's own build hides a build in `Everyone` with the same name.

### Names of items and skills

Items and skills go by the game's internal names, which are often nothing like the names on
screen. Holding **Export Catalog** on the party screen (T, or click the right stick) writes
both to `ue4ss/Mods/BuildManager/catalog.json`, in the format
[`catalog.schema.json`](../schema/catalog.schema.json) describes:

| List | Each entry |
| --- | --- |
| `party` | The `id` of each character in the party now, in order |
| `loadouts` | What each character has on: their `character` id and a `loadout` in the same shape as a [build file's](#a-build), with Pictos and skills in slot order |
| `coloursOfLumina` | How many are unused |
| `upgradeMaterials` | `id`, `name`, `tier`, `count`, for each tier you hold |
| `characters` | `id`, `name`, `level`, unspent `skillPoints` (`null` for Monoco, who spends none and so has no `unlearnedSkills`), `luminaPoints`, the `weapons` they can use, learned `skills`, `gradientAttacks` and `unlearnedSkills`, and for Monoco the `maskWheel` |
| `pictos` | `id`, `name`, `level`, Lumina `cost`, `mastered`, `stats` and `description`. `stats` is what it adds while worn, at its level, under the game's names for them |
| `luminas` | The mastered ones: `id`, `name`, `cost`, `description` |

`id` is what goes in a build file; a character's is also the folder name. `name` is what the
game shows. Only what you have is listed. Gradient Attacks are listed apart, as they take no
slot and do not go in a build. The file is a snapshot: export again after anything changes.

`maskWheel` is the masks in order round Monoco's wheel, with no weapon changing it. A weapon's
passive can reverse the order, move the wheel or set the starting mask, which its `description`
says. It is a circle, and where Monoco starts on it is not in the file.

Every weapon comes with these:

| Field | What it says |
| --- | --- |
| `level` | The level it is at |
| `element` | As the game names it. Left out if it has none of its own |
| `power` | The power in this character's hands (`TotalDamage`), made of the weapon's own (`BaseDamage`) and what the character's attributes add by its scaling (`ScalingDamage`). Zeroes are left out |
| `stats` | What the weapon itself adds at its level, whoever holds it, under the game's names for them |
| `scaling` | The grade for each attribute it scales with, as it is now |
| `passives` | Each with `id`, `description` and `unlockLevel`, the weapon `level` that unlocks it. The `unlockLevel` is left out if the game does not give it |
| `upgrades` | What further upgrades take, up to level 20 or ten levels ahead, whichever goes further: the `level` each reaches and the `materials` it takes, by their `id` in `upgradeMaterials`. Each is the cost of that one step, not a running total. Empty at the top level |

Every skill comes with these:

| Field | What it says |
| --- | --- |
| `apCost` | The cost before anything changes it. An upgrade that lowers it is only in the `description` |
| `element`, `target` | As the game names them. `element` is left out if the skill has none of its own |
| `description` | The game's own text, a line to each effect. An icon in it is written as its name in brackets, such as `[Stain_Fire]` |

A skill that uses its owner's mechanic says so in one of these. They give what upgrades a skill,
not what it takes to cast it. A list or object is empty when the game's record of the skill
lists nothing there.

| Field | What it says |
| --- | --- |
| `stains` | The stains the upgrade takes (`upgradeNeeds`) and those the skill produces (`produces`), by element |
| `wheel` | The masks it is upgraded on (`upgradedOn`) and how far it turns the wheel (`turns`) |
| `foretell` | Its `charge`, and the Foretell the upgrade takes: `onTargets`, `perTarget`, `inBattle`, or `noneOnTargets` |
| `rank` | The rank the upgrade takes: `exactly` that one, or `atLeast` it |
| `stance` | The stances it is upgraded in (`upgradedIn`) and can switch to (`switchesTo`) |
| `breaks` | `true` if it can Break |

These do not hold everything a skill does: applying or spending Foretell, gaining rank and
some upgrades are only in the `description`. A number where you expect a name means the game
gave no name for it.

An unlearned skill also has its `unlockCost`, the `requiresItem` it needs if any, and
`linkedTo`, the skills joined to it on the tree, learned or not. Skills the game keeps secret
are left out, as are those that need something you do not have.

## A party build

It names the build each character is to wear:

```json
{
  "$schema": "https://raw.githubusercontent.com/frankiethekneeman/e33-build-manager/main/schema/party.schema.json",
  "name": "Boss",
  "builds": { "Maelle": "Boss", "Lune": "Boss" }
}
```

Or one build name for every character you have:

```json
{
  "$schema": "https://raw.githubusercontent.com/frankiethekneeman/e33-build-manager/main/schema/party.schema.json",
  "name": "Empty",
  "everyone": "Empty"
}
```

Characters it does not name are left alone, and who is in the party does not change. It is
all or nothing: if any one build cannot be worn, nobody is dressed.

**New Party Build**, on the party screen, asks what each character is to wear: what they
have on, one of their saved builds, or nothing, which leaves them out. A saved build is named
in the party file as it is. What a character has on is saved as a new build of the party
build's name. No other party build may have that name, and for a character whose current
gear is being saved, no build of theirs and no shared one may have it either.

Editing a party build in the game, with **Edit** on the list of them, changes who is in it
and which saved build each wears. It makes no builds and keeps the name. Saving a change
rewrites the party file with `builds`, even one that had `everyone`.

Deleting a party build in the game, from its edit page, also deletes the builds of exactly
its name that it uses, whether or not **New Party Build** made them. Builds it does not use,
and builds in `Everyone`, are left alone.

## Checking a file as you write it

An editor that reads JSON Schema, such as Visual Studio Code, follows the `$schema` line:
it marks mistakes, completes field names and explains each one. It points at the schema for
that version of the mod, on GitHub, so the editor needs to reach it. A schema cannot know what you own, so the rules below are still
checked in the game.

## Failed Loads

A build that cannot be worn in full is not offered. **Failed Loads** names the file and
every reason. A party build there can still be opened with **Edit**, to change what it asks
for or delete it, as long as its file is well formed.

A weapon, Picto or skill is named as the game shows it, in quotes, then in brackets by the
name the file has to use: `“Energising Start IV” (InitialAp+1D)`. One the game has no name
for is quoted as it was written.

### What you have

| It says | Meaning |
| --- | --- |
| `Weapon X is not owned`, `Picto X is not owned` | You do not have it, or the name is wrong |
| `X is not a weapon this character can use` | It is another character's kind of weapon |
| `X is not a Picto` | It is something else, listed under `pictos` |
| `Picto X is worn by Y` | Take it off Y, or use a party build that dresses both |
| `Picto X is not mastered, so it is not available as a Lumina` | Master it, or wear it as a Picto |
| `The Luminas cost N and there are M points` | Remove some, or raise the character's points |
| `Skill X is not learned` | Learn it, or the name is wrong |
| `X is a Gradient Attack and takes no skill slot` | Remove it from `skills` |

### What the file says

| It says | Meaning |
| --- | --- |
| `X is listed twice in Y` | Remove the repeat |
| `There are N Pictos and room for 3` (or `skills` and 6) | Remove the extra ones |
| `X is both a Picto and a Lumina` | Keep it in one list |
| `The build file needs ...` | That field is missing or the wrong kind |
| `A X build is in the Y folder` | Move the file, or fix `character` |
| `A build in the Everyone folder names no character` | Remove `character` |
| `X was not found` | You have no character of that name |
| Anything ending `at line N col M` | The JSON is broken there, often by a missing or extra comma |

### Party builds

A reason that starts with a character's name is about that character's build.

| It says | Meaning |
| --- | --- |
| `X has no build called Y` | Check the build's `name`, not its file name |
| `X has more than one build called Y` | Rename one |
| `You have no character called X` | Check the spelling |
| `Picto X is wanted by A and B` | Only one character can wear a Picto |
| `A party file needs ...` | `name`, or `builds`, is missing or the wrong kind |
| `A party file has builds or everyone, not both` | Remove one |
| `Builds pairs a character with a build's name`, `Everyone is given a build's name` | The value must be a name in quotes |
