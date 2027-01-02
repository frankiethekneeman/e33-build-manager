## 2.0.0

- The buttons along the foot of the mod's windows now look like key prompts, with no button
  drawn behind them.
- **New Party Build** now lets you choose for each character: what they have on, one of their
  saved builds, or leaving them out. It says why if the choices cannot be worn together.
- Party builds can be edited: who is in one, and which saved build each wears. **Edit** takes
  the place of **Delete** on their list, with its own key and button (E, or Y). **Delete** is
  on the edit page.
- A party build can share its name with the saved builds it uses. Deleting it now deletes
  only the builds of its name that it uses.
- A party build in **Failed Loads** can be opened with **Edit**, to fix or delete it.
- What is wrong with a build now names things as the game shows them, in quotes, with the
  name the build file uses in brackets. Every reason starts with a capital.
- The builds windows open faster, **Party Builds** most of all.

## 1.2.0

- **New Party Build** on the party screen saves what every character has on: a build of that
  name for each, and a party build that wears them.
- Party builds can be deleted, like other builds. This also deletes each character's own
  build of exactly that name.
- A name that cannot be used for a new build now says why.

## 1.1.0

- Hold **Export Catalog** on the party screen to write catalog.json: every weapon,
  Picto, Lumina and skill you have, under its internal and on-screen names, with your party,
  what each character has on, levels, skill points, Colours of Lumina and upgrade materials.
  Skills come with their AP cost, description and mechanics, along with the ones still to
  learn on each tree. Weapons come with their element, power, stats, scaling, passives and
  the cost of further upgrades, and Pictos and Luminas with what they do, Pictos with their stats too.
  A JSON Schema describes it.
- A guide to writing and sharing build files, linked from README.txt and the mod page.
- Build files can be checked and completed by editors that read JSON Schema. New Build and
  the shipped builds point at the schema published for their version.

## 1.0.1

- Fixed: a controller could move on to the Party Builds button and not get off it. The
  D-pad and stick now skip it; its controller button and a click still open the list.
- The zip has a short README.txt in place of the GitHub README.

## 1.0.0

First release.
