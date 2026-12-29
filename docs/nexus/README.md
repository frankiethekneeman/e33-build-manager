# Nexus page

One file for each thing on Nexus. Publishing a GitHub release sends most of them there;
`tools/nexus.py` prepares them. Images cannot be uploaded through Nexus's API, so those are
done by hand.

| Thing | File | How it gets there |
|---|---|---|
| Short description | [short-description.txt](short-description.txt) | CI |
| Full description | [description.md](description.md) | CI |
| File name | [file-name.txt](file-name.txt) | CI |
| File version | [version.txt](../../mod/BuildManager/version.txt), which ships with the mod | CI |
| File description | [file-description.txt](file-description.txt) | CI |
| Changelog | [changelog.md](changelog.md) | CI |
| Images | [images.md](images.md) | By hand |

`{version}` in `description.md` (and in the zip's `README.txt`) becomes the version released,
so that links lead to the files as they were then.

## Releasing

All of this works in a browser.

1. With each change worth telling players about, add a line under the newest heading in
   `changelog.md`.
2. Actions, Release, Run workflow. It checks `main` and drafts a release with the zip.
   Running it again replaces the draft. It refuses a version with no changes listed.
3. Read the draft, then publish it. That creates the tag and sends the release to Nexus.
4. Publishing also opens a "Start <version>" pull request, moving on to the next patch. In
   its merge box choose "Approve workflows to run", then merge. For a bigger step, change
   the number in `version.txt` and the `changelog.md` heading.

The page text goes out as it was at the release, so it never describes what is not in the
file. A correction between releases is made on the Nexus site and here too, or the next
release undoes it.

## One-time setup

In the repository's settings, make an environment called `nexus`, limited to `v*` tags, with:

- the secret `NEXUSMODS_API_KEY`, from <https://www.nexusmods.com/settings/api-keys>
- the variable `NEXUS_FILE_ID`, shown under Advanced on the mod's Files tab

And under Actions, General, allow GitHub Actions to create and approve pull requests.

## If a publish job fails

Run that job again. Do not run `file` again if the file reached Nexus: it would upload a
second copy. Add what is missing on the site instead. The release itself cannot be changed
once published; a wrong zip needs a new version.
