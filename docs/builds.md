# Writing and sharing builds

A build is a small JSON file in `ue4ss/Mods/BuildManager/Builds`. You never need to write
one by hand: **New Build** saves what a character has on. This page is for editing,
sharing and fixing them.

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
  "$schema": "../../schema/build.schema.json",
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
| `$schema` | No | For editors; the mod ignores it |

A build replaces what is on: an empty list takes everything in it off.

A character's own build hides a build in `Everyone` with the same name.

### Names of items and skills

Items and skills go by the game's internal names, which are often nothing like the names on
screen. To find one, put the thing on and use **New Build**, then open the file it writes.

## A party build

It names the build each character is to wear:

```json
{
  "$schema": "../../schema/party.schema.json",
  "name": "Boss",
  "builds": { "Maelle": "Boss", "Lune": "Boss" }
}
```

Or one build name for every character you have:

```json
{
  "$schema": "../../schema/party.schema.json",
  "name": "Empty",
  "everyone": "Empty"
}
```

Characters it does not name are left alone, and who is in the party does not change. It is
all or nothing: if any one build cannot be worn, nobody is dressed.

## Checking a file as you write it

An editor that reads JSON Schema, such as Visual Studio Code, follows the `$schema` line:
it marks mistakes, completes field names and explains each one. The line works for files
left in their folders. A schema cannot know what you own, so the rules below are still
checked in the game.

## Failed Loads

A build that cannot be worn in full is not offered. **Failed Loads** names the file and
every reason.

### What you have

| It says | Meaning |
| --- | --- |
| `weapon X is not owned`, `Picto X is not owned` | You do not have it, or the name is wrong |
| `X is not a weapon this character can use` | It is another character's kind of weapon |
| `X is not a Picto` | It is something else, listed under `pictos` |
| `Picto X is worn by Y` | Take it off Y, or use a party build that dresses both |
| `Picto X is not mastered, so it is not available as a Lumina` | Master it, or wear it as a Picto |
| `the Luminas cost N and there are M points` | Remove some, or raise the character's points |
| `skill X is not learned` | Learn it, or the name is wrong |
| `X is a Gradient Attack and takes no skill slot` | Remove it from `skills` |

### What the file says

| It says | Meaning |
| --- | --- |
| `X is listed twice in Y` | Remove the repeat |
| `there are N pictos and room for 3` (or `skills` and 6) | Remove the extra ones |
| `X is both a Picto and a Lumina` | Keep it in one list |
| `the build file needs ...` | That field is missing or the wrong kind |
| `a X build is in the Y folder` | Move the file, or fix `character` |
| `a build in the Everyone folder names no character` | Remove `character` |
| `X was not found` | You have no character of that name |
| Anything ending `at line N col M` | The JSON is broken there, often by a missing or extra comma |

### Party builds

A reason that starts with a character's name is about that character's build.

| It says | Meaning |
| --- | --- |
| `X has no build called Y` | Check the build's `name`, not its file name |
| `X has more than one build called Y` | Rename one |
| `you have no character called X` | Check the spelling |
| `Picto X is wanted by A and B` | Only one character can wear a Picto |
| `a party file needs ...` | `name`, or `builds`, is missing or the wrong kind |
| `a party file has builds or everyone, not both` | Remove one |
| `builds pairs a character with a build's name`, `everyone is given a build's name` | The value must be a name in quotes |
