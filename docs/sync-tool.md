# skrongle-wow

## What it is

`skrongle-wow` is a small command-line program that carries your [skrongle.com](https://www.skrongle.com) courses into World of Warcraft: Forever and carries the answers you give in the game back to the site. It exists because the game does not let addons use the network. It is optional: the Skrongle addon works without it, with the demo course that comes with the addon.

## What it does with your token

To read your courses and record your answers, the program needs a personal token from your skrongle.com account.

- `skrongle-wow login` stores the token in your system's keychain: Keychain on macOS, Credential Manager on Windows, the kernel keyring on Linux. It is not stored in the config file or in any other file.
- The token is sent only to `https://www.skrongle.com`, in the `Authorization` header, over HTTPS. The program does not follow redirects to other sites. If you pass `--site` with another address, it warns you before the token goes there.
- The token is never written into the game folder, and it is never printed.
- The program reads the game's `WTF` folder and never writes to it. The only folder it writes in the game is `Interface/AddOns/Skrongle_Courses`.

You can remove the token at any time with `skrongle-wow logout`, and revoke it on skrongle.com under Profile > Connected apps.

## Install

Download the file for your system from the [releases page](https://github.com/alexbeeken/skrongle-wow-addon/releases). Pick the newest release whose name starts with `skrongle-wow` (the releases named `v…` are the addon). Each release says whether its files are signed.

| System | File |
|---|---|
| macOS (Apple silicon and Intel) | `skrongle-wow-macos-universal.zip` |
| Windows 10 and 11, 64-bit | `skrongle-wow-windows-x64.zip` |
| Linux x86-64 | `skrongle-wow-linux-x64.tar.gz` |

The program has no installer and no window. You run it by typing its name in a terminal.

### macOS

1. Double-click the zip. You get a folder `skrongle-wow` with the program, this README and the licence.
2. Move the folder somewhere it can stay, for example your home folder.
3. If the release says the macOS file is **not signed**, macOS refuses to run it until you allow it once: in Finder, right-click (or Control-click) the file `skrongle-wow`, choose **Open**, then **Open** again in the dialog. A Terminal window opens, prints the help text and can be closed. On macOS 15 and later the dialog has no Open button; instead go to System Settings > Privacy & Security, scroll down to the line about `skrongle-wow` and click **Open Anyway**.
4. Open Terminal (in Applications > Utilities) and go to the folder: `cd ~/skrongle-wow`
5. Check that it runs: `./skrongle-wow doctor`

macOS may ask whether `skrongle-wow` may use its keychain item, mostly after you replace the program with a newer version. Choose **Always Allow**, or it asks every time.

To type `skrongle-wow` instead of `./skrongle-wow` from any folder, copy the program to a folder on your `PATH`: `sudo cp skrongle-wow /usr/local/bin/`. The rest of this README writes `skrongle-wow`; type `./skrongle-wow` if you did not do this.

### Windows

1. Right-click the zip, choose **Extract All**, and extract to a folder that can stay, for example `C:\Users\<you>\skrongle-wow`.
2. Open that folder in File Explorer, click the address bar, type `powershell` and press Enter. A terminal opens in the folder.
3. Check that it runs: `.\skrongle-wow.exe doctor`
4. If the release says the Windows file is **not signed**, Windows may show "Windows protected your PC". Click **More info**, then **Run anyway**.

On Windows, type `.\skrongle-wow.exe` wherever this README writes `skrongle-wow`.

### Linux

```sh
tar -xzf skrongle-wow-linux-x64.tar.gz
mkdir -p ~/.local/bin && cp skrongle-wow/skrongle-wow ~/.local/bin/
skrongle-wow doctor
```

The game has no default folder on Linux, so the first command that needs it must be given `--wow-dir` (see below). The kernel keyring is emptied when you log out or restart, so run `skrongle-wow login` again after that, or set the environment variable `SKRONGLE_TOKEN`.

## First run

1. Install the Skrongle addon, start the game once with it enabled, and log out again.
2. On skrongle.com, go to Profile > Connected apps > New token. If the site asks which permissions the token gets, it needs `progress:read` and `progress:write`. Copy the token.
3. Store the token. Paste it when asked; it is not shown as you paste:
   ```
   skrongle-wow login
   ```
4. See what the program found:
   ```
   skrongle-wow doctor
   ```
   If it says `WoW: Forever folder: not found`, add the folder to the next command once, for example `skrongle-wow --wow-dir "D:\Games\World of Warcraft\_forever_" pull spanish`. It is remembered after that.
5. List your courses and note the id in the first column:
   ```
   skrongle-wow courses
   ```
6. Fetch a course:
   ```
   skrongle-wow pull <COURSE_ID>
   ```
7. **Restart the game.** The game looks for new addon folders and new files only when it starts, and `pull` has just made the addon `Skrongle_Courses`. Make sure `Skrongle_Courses` is enabled in the addon list.

## Everyday use

The game keeps your answers in memory and writes them to disk only when you type `/reload`, log out or quit. It reads course files only when it loads the interface. So answers travel in this order:

1. You play and answer questions.
2. You type `/reload` (or log out). The game writes `Skrongle.lua`.
3. `skrongle-wow` sends the new answers to skrongle.com and fetches the updated course, which also says how far your answers were recorded.
4. You type `/reload` once more (or log in). The addon loads the update and forgets the answers the site has recorded.

Skipping step 4 loses nothing. The answers stay in the game and are simply not sent twice.

There are two ways to do step 3.

**Leave it running: `skrongle-wow watch`.** Start it before you play and leave the terminal open. It syncs once at the start, then again each time the game writes `Skrongle.lua` (it waits 5 seconds after the last write). It also asks the site every 3 minutes whether a course changed there, and every 30 minutes once nothing has happened for 6 hours. Each sync prints one line that starts with the time:

```
21:47 spanish: sent 12, recorded 12. Type /reload in the game to load the update.
```

Press Ctrl-C to stop it. If a sync fails, for example with no internet connection, it prints the reason once, keeps running and tries again after 3 minutes.

**Or run it yourself: `skrongle-wow sync`** after you log out or type `/reload`. It does the same thing once and ends.

### Starting `watch` when you log in to your computer

This is not set up for you. If you want it:

- **macOS:** make a text file named `Skrongle watch.command` containing the two lines `#!/bin/sh` and `exec "$HOME/skrongle-wow/skrongle-wow" watch` (use the path where you put the program). In Terminal run `chmod +x "Skrongle watch.command"`. Then add the file under System Settings > General > Login Items. A Terminal window with the watcher opens at login.
- **Windows:** press Win+R, type `shell:startup`, press Enter. In the folder that opens, make a shortcut to `skrongle-wow.exe` and add ` watch` at the end of the shortcut's Target field (after the closing quote, if there is one).

## Commands

| Command | What it does |
|---|---|
| `skrongle-wow login` | Asks for a token (not shown while you paste) and stores it in the system keychain. |
| `skrongle-wow logout` | Deletes the stored token. |
| `skrongle-wow courses` | Lists your courses: id, lessons, lessons passed, title. |
| `skrongle-wow pull <COURSE_ID>…` | Fetches the named courses and writes them into `Interface/AddOns/Skrongle_Courses`. |
| `skrongle-wow pull` | Fetches the courses you pulled before. |
| `skrongle-wow pull --all` | Fetches every course on your course list. |
| `skrongle-wow push` | Sends the answers logged in the game to skrongle.com. Reads every account folder. |
| `skrongle-wow push --account <NAME>` | Sends only the answers of one account folder (a folder name under `WTF/Account`). |
| `skrongle-wow push --dry-run` | Shows what would be sent. Sends nothing, needs no token and changes no file. |
| `skrongle-wow sync` | `push`, then `pull`, so the game learns what the site recorded. |
| `skrongle-wow sync --account <NAME>` | The same, sending only one account folder's answers. |
| `skrongle-wow watch` | Keeps running: `sync` at the start and whenever the game saves, and fetches changes made on the site. Ctrl-C stops it. |
| `skrongle-wow doctor` | Shows the game folder, the account folders, whether there is a token (never the token itself) and where the config file is. |
| `skrongle-wow help`, `--help`, `-h` | Shows the help text. `skrongle-wow help <command>` shows one command's options. |
| `skrongle-wow --version`, `-V` | Shows the version. |

Options that work with every command:

| Option | What it does |
|---|---|
| `--wow-dir <PATH>` | The game's `_forever_` folder, or the `World of Warcraft` folder above it. Remembered in the config file after a command that used it. |
| `--site <URL>` | Talk to another site than `https://www.skrongle.com`. For development; your token is sent there. |
| `--quiet` | Print errors only. |

Environment variable: `SKRONGLE_TOKEN`, when set, is used instead of the keychain.

When a command ends it leaves an exit code: 0 success · 1 unexpected error · 2 wrong usage · 3 no token, or the token was refused · 4 game folder not found · 5 network error, the site is busy or down · 6 the site's format is newer than this program · 7 the game's saved file could not be read.

## Where things are

| What | Where |
|---|---|
| Config file, macOS | `~/Library/Application Support/com.skrongle.skrongle-wow/config.toml` |
| Config file, Windows | `%APPDATA%\skrongle\skrongle-wow\config\config.toml` |
| Config file, Linux | `~/.config/skrongle-wow/config.toml` |
| Token | The system keychain, service `skrongle-wow`, account `token`. |
| Game folder, macOS default | `/Applications/World of Warcraft/_forever_` |
| Game folder, Windows default | `C:\Program Files (x86)\World of Warcraft\_forever_`, then `C:\Program Files\World of Warcraft\_forever_` |
| Courses, written by this program | `<game folder>/Interface/AddOns/Skrongle_Courses` |
| Answers, written by the game, only read by this program | `<game folder>/WTF/Account/<ACCOUNT>/SavedVariables/Skrongle.lua` |

`skrongle-wow doctor` prints the config path and the game folder it found. The config file holds the game folder, the ids of the courses you pulled, and for each course what was last fetched and how far your answers were recorded (under `[state.<course>]` for skrongle.com; a site given with `--site` gets its own `[other_sites."<address>".<course>]`, so testing against another site never changes what is sent to skrongle.com). It is plain text and safe to read. It never holds the token.

## Troubleshooting

Messages are listed by how they start.

### Token

| Message | What to do |
|---|---|
| `No token. Create one on skrongle.com (Profile > Connected apps > New token), then run: skrongle-wow login` | Do that. On Linux this also appears after a restart; run `login` again. |
| `That does not look like a token. …` | The paste was empty or had a space or line break in it. Copy the whole token and run `skrongle-wow login` again. |
| `The token was refused (expired or revoked). Create a new one and run: skrongle-wow login` | Create a new token on the site and run `skrongle-wow login`. |
| `The token lacks a permission this needs (progress:read)…` or `(progress:write)…` | Create a new token with both `progress:read` and `progress:write`, then `skrongle-wow login`. |
| `Waiting for a new token. Run: skrongle-wow login` | `watch` got one of the two refusals above and has stopped talking to the site. Run `skrongle-wow login` in another terminal window; `watch` notices the new token within half a minute and carries on. If the token comes from `SKRONGLE_TOKEN`, stop `watch`, change the variable and start it again. |
| `Could not store the token in the OS keychain: …` / `Could not remove the token from the OS keychain: …` | The keychain refused. Unlock it, or on macOS allow `skrongle-wow` when asked. As a way around it, set the environment variable `SKRONGLE_TOKEN`. |
| `No token was stored.` | `logout` had nothing to delete. Nothing to do. |
| `Note: the environment variable SKRONGLE_TOKEN is still set.` | `logout` removed the keychain entry, but the variable still supplies a token. Unset it too. |
| `Warning: sending your token to …, not www.skrongle.com.` | You passed `--site`. If you did not mean to, stop and run the command without it. |

### Game folder and files

| Message | What to do |
|---|---|
| `Could not find WoW: Forever. Run again with --wow-dir "<path to the _forever_ folder>".` | Add `--wow-dir` with the folder that holds `Interface` and `WTF`. It is remembered. |
| `No account folder named "…". Found: …` | The name after `--account` must be one of the listed folder names. |
| `No Skrongle.lua in the game's account folders yet. …` | Log in with the Skrongle addon enabled, then type `/reload` or log out. The game writes the file then. |
| `The game is running. Answers since your last /reload or logout are not in the saved file yet.` | A reminder, not an error. Type `/reload` in the game and run the command again to include them. |
| `Could not read …Skrongle.lua: …. Nothing was sent.` | The file is damaged, larger than 8 MiB, or not readable by you. Type `/reload` in the game so it is written again, then retry. Nothing was sent, so nothing is lost. |
| `Skrongle.lua was written by a newer addon (schema …). Update skrongle-wow.` | Download the newest `skrongle-wow`. |
| `Skrongle.lua has a schema this tool does not know (…)` / `Skrongle.lua: journal is not a list.` | The file is not what the addon writes. If you edited it, undo that; otherwise report it. |
| `Skipped journal entry …: …` | One logged answer was malformed and was left out. The others are sent. Report it if it keeps happening. |
| `Course id "…" is not valid.` | Use an id exactly as `skrongle-wow courses` prints it. |
| `The config file … could not be read` | The config file is damaged. Delete it and run `pull <COURSE_ID>` again. |
| `Could not watch …` / `Could not start watching the game's folders.` | `watch` could not ask the system for file events. Use `skrongle-wow sync` after playing instead, and report it. |
| `writing …`, `creating …`, `removing …`, `reading …` followed by a system error | The program may not write there (the game folder is read-only for you, or the disk is full). Fix the permission and run the command again. |

### Courses and the site

| Message | What to do |
|---|---|
| `No courses yet. Add one on skrongle.com.` | Your account has no course. Add one on the site. |
| `No course to pull. Run: skrongle-wow courses, then: skrongle-wow pull <COURSE_ID>` | Nothing was pulled before, so name a course. |
| `Course "…" was not found for this account. Run: skrongle-wow courses` | The id is wrong, or the course was removed from your account. |
| `<course>: not one of your courses on skrongle.com; … kept in the game.` | The game holds answers for a course your account cannot reach (the demo course, or a course of another account). They stay in the game. |
| `<course>: the site no longer shows this course to your account.` | The course was removed while answers were being sent. The rest stays in the game. |
| `Could not reach skrongle.com: …` | No connection, or the site is down. Try again later. `watch` retries by itself. |
| `Skrongle asked us to slow down. Try again in a few minutes.` | Wait a few minutes. |
| `Skrongle asked us to slow down, or today's upload limit is reached. This batch was not recorded; run the command again later.` | Wait, then run `sync` again. The answers stay in the game until they are recorded. |
| `Not everything was sent. What was not sent stays in the game; run the command again later.` | Follows one of the messages above, which says why. |
| `Not every course could be pulled.` | Follows a line that names the course and the reason. |
| `<course>: … (N events not sent)` | The reason is in the line. Those answers stay in the game. |
| `not accepted: #… …` | The site refused one answer and says why (for example a lesson that no longer exists). It is not sent again. |
| `This version of skrongle-wow does not understand export format "…". Update skrongle-wow.` | Download the newest `skrongle-wow`. |
| `The site gave an unexpected answer (…)`, `The site has no learning export at this address (404).`, `The export is not valid JSON.`, `The export could not be read.`, `The course list could not be read.`, `The site's answer to the upload could not be read.`, `The export holds no progress…`, `The export holds no content for the lesson "…".`, `Asked for the course "…" but the site sent another one.` | The site answered something this version does not expect. If you used `--site`, check the address. Otherwise update `skrongle-wow`, and report it if it stays. |
| Any other text the site sends with a refusal | Shown as the site wrote it. |

### What the normal lines mean

| Line | Meaning |
|---|---|
| `Restart World of Warcraft to load new course files.` | A file was added or removed. The game only notices that when it starts; `/reload` is not enough. |
| `Type /reload in the game to load the update.` | Files changed but none was added. `/reload` or logging in loads them. |
| `<course>: no change.` | The course on the site is the one already in the game folder. |
| `Run: skrongle-wow pull, so the game learns what was accepted.` | After `push` alone, the game does not know yet what was recorded. `pull` tells it. `sync` does both. |
| `HH:MM nothing new.` | `watch` looked after a save and there was nothing to send or fetch. |
| `HH:MM <course>: updated from skrongle.com. …` | `watch` fetched a change made on the site. |

The game does not show my course: restart the game (not `/reload`) after the first `pull`, and check that both `Skrongle` and `Skrongle_Courses` are enabled in the addon list.

## Uninstall

1. Stop `watch` if it is running (Ctrl-C), and remove it from your login items if you added it.
2. Run `skrongle-wow logout` to delete the token from the keychain. You can also revoke the token on skrongle.com under Profile > Connected apps.
3. Delete the program (the `skrongle-wow` folder, and `/usr/local/bin/skrongle-wow` or `~/.local/bin/skrongle-wow` if you copied it there).
4. Delete the config folder: `~/Library/Application Support/com.skrongle.skrongle-wow` on macOS, `%APPDATA%\skrongle\skrongle-wow` on Windows, `~/.config/skrongle-wow` on Linux.
5. Delete `Interface/AddOns/Skrongle_Courses` in the game folder. The Skrongle addon keeps working with its demo course.
