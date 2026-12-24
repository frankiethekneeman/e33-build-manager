# Nexus page

One file for each thing on Nexus. A pushed `v<version>` tag sends most of them there, after
making the GitHub release; `tools/nexus.py` prepares them. Images cannot be uploaded through
Nexus's API, so those are done by hand.

| Thing | File | How it gets there |
|---|---|---|
| Short description | [short-description.txt](short-description.txt) | CI |
| Full description | [description.md](description.md) | CI |
| File name | [file-name.txt](file-name.txt) | CI |
| File version | [version.txt](version.txt) | CI |
| File description | [file-description.txt](file-description.txt) | CI |
| Changelog | [changelog.md](changelog.md) | CI |
| Images | [images.md](images.md) | By hand |

Before tagging, change the version in `main.lua` and `version.txt`, and add a `## <version>`
section to `changelog.md`. The checks fail if they disagree.

## One-time setup

In the repository's settings, make an environment called `nexus`, limited to `v*` tags, with:

- the secret `NEXUSMODS_API_KEY`, from <https://www.nexusmods.com/settings/api-keys>
- the variable `NEXUS_FILE_ID`, shown under Advanced on the mod's Files tab

## If a Nexus job fails

Run that job again. Do not run `nexus-file` again if the file reached Nexus: it would upload a
second copy. Add what is missing on the site instead.
