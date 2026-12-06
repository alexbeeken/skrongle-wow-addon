# Skrongle

Skrongle is a World of Warcraft addon that lets you study while you play. It asks questions from a course at NPCs, offers a lesson when you take a flight path, and puts words from the course under enemy nameplates. It comes with a small Spanish course, Adventurer's Spanish, and can also load the courses you study on [skrongle.com](https://www.skrongle.com).

It is made for **WoW: Forever** only (TOC interface `16001`, client 1.60.x). It is not built for Classic or Retail.

- [User guide](docs/guide.md): settings, how progress works, your own courses, syncing, privacy, uninstalling.
- [Troubleshooting](docs/troubleshooting.md): what to do when something does not work.
- [The sync tool](docs/sync-tool.md): `skrongle-wow`, the optional program that carries courses in and answers out.
- [Exporting a course](docs/exporting-a-course.md): getting a skrongle.com course out as a file.
- [Report a bug or suggest an idea](https://github.com/alexbeeken/skrongle-wow-addon/issues/new/choose).

## Install

**With the CurseForge app:** choose World of Warcraft, pick the Forever version of the game, search for "Skrongle" and install it. While Skrongle is in beta, the app lists it only if you allow beta files.

**By hand:** download the addon zip and unzip it into the game's `Interface/AddOns` folder, so that this file exists:

```
World of Warcraft/_forever_/Interface/AddOns/Skrongle/Skrongle.toc
```

There must not be a second `Skrongle` folder inside the first. Start the game again afterwards: a new addon folder is only found when the game starts.

**From this repository:** the repository root is the addon folder. Clone it into `Interface/AddOns` under the name `Skrongle`:

```sh
git clone https://github.com/alexbeeken/skrongle-wow-addon.git Skrongle
```

In a clone the game's addon list shows the version as `@project-version@`. That is expected; the packager fills it in.

## First five minutes

1. Log in. A few seconds later the setup window appears.
2. Pick a pace. **Casual** shows words on enemy nameplates and offers a lesson when you fly. **Committed** also asks a question before trainers, the auction house, quest turn-ins and flights.
3. Pick a course. A new install has one, Adventurer's Spanish.
4. Press **Try one** to see a sample question. Nothing you answer there is recorded.
5. Take a flight path. Skrongle offers your first lesson; press **Start**. If you land before the end, the lesson is paused and offered again on your next flight.

Questions at NPCs and words on nameplates only use lessons you have finished, so they start after your first lesson. You do not have to fly to take one: type `/skrongle lesson`.

## Your own courses

Skrongle can load the courses you study on skrongle.com and send your answers back. The game does not let addons use the network, so this needs a small program that runs outside the game; see [Using your own courses from skrongle.com](docs/guide.md#using-your-own-courses-from-skronglecom) in the guide, or type `/skrongle import` in the game.

## Layout

| Path | What it is |
| --- | --- |
| `Skrongle.toc` | The addon's table of contents: interface number, saved variables and load order. |
| `Core/` | Courses, progress, the answer journal, picking and grading questions. No frames. |
| `UI/` | The exercise window, the main panel, settings, first-run setup and the import guide. |
| `World/` | Where the game meets the course: NPC questions, flight lessons, nameplate words. |
| `Locale/` | Every string the addon shows, in one table. English only for now. |
| `Demo/` | The built-in course, Adventurer's Spanish. |
| `docs/` | The guide and other pages for players. Not part of the addon zip. |

## Packaging

The zip a player installs holds one folder, `Skrongle/`, with everything in this repository except `README.md`, `docs/` and the files and folders whose names start with a dot. `.pkgmeta` says so, and both packagers below read it.

**CurseForge** packages this repository itself. In the CurseForge project's source settings, choose to package all commits or only tagged ones, then add a webhook to this repository (Settings > Webhooks > Add webhook) with this payload URL and every other setting left at its default:

```
https://www.curseforge.com/api/projects/<project id>/package?token=<CurseForge API token>
```

The project id is on the CurseForge project page; the token is made at <https://www.curseforge.com/account/api-tokens>. The token is a secret: it goes into the webhook and nowhere in this repository.

- An untagged commit is packaged as an **alpha** file, with the short commit hash as its version.
- A tag whose name contains `alpha` or `beta` is packaged as an alpha or beta file. Any other tag is a **release**.
- Tags look like `v1.2.3`, `v1.2.3-beta1` or `v1.2.3-alpha1`, and each needs a `## 1.2.3-beta1` heading in `CHANGELOG.md`. The whole of `CHANGELOG.md` is shown as the file's changelog.
- `## Version: @project-version@` in the TOC is replaced with the tag.

**GitHub** builds the same zip on every push (`.github/workflows/package.yml`) and checks what is in it with `.github/check-zip.sh`. On a version tag it attaches the zip to a GitHub release. It never uploads to CurseForge.

To build the zip yourself (needs bash 4.3 or newer, git and zip):

```sh
curl -fsSL -o /tmp/release.sh https://raw.githubusercontent.com/BigWigsMods/packager/v2.7.0/release.sh
bash /tmp/release.sh -d
bash .github/check-zip.sh .release/Skrongle-*.zip
```

## Licence

Skrongle is free software under the GNU Affero General Public License, version 3. The full text is in [LICENSE](LICENSE).

World of Warcraft is a trademark of Blizzard Entertainment. Skrongle is not affiliated with or endorsed by Blizzard Entertainment.
