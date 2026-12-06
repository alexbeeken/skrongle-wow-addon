# Troubleshooting

Find the symptom, then read its cause and fix. The [user guide](guide.md) explains how each feature is meant to work.

If nothing here helps, [report a bug](https://github.com/alexbeeken/skrongle-wow-addon/issues/new/choose). Never paste your skrongle.com token into a report.

## Installing and loading

| Symptom | Cause | Fix |
|---|---|---|
| Skrongle is not in the addon list. | The folder is in the wrong place or nested, the game was running when you installed it, or the files are for another version of the game. | The file `World of Warcraft/_forever_/Interface/AddOns/Skrongle/Skrongle.toc` must exist. There must be no `Skrongle/Skrongle/` folder. Quit the game fully and start it again. |
| The addon list marks Skrongle as out of date. | The game was patched and its interface number is newer than the addon's. | Look for a newer Skrongle. Until there is one, allow out-of-date addons in the addon list. |
| Chat says "Your saved data comes from a newer version of Skrongle. Update the addon." | You installed an older Skrongle over data written by a newer one. | Install the newest Skrongle. |
| Chat says "settings page unavailable, use /skrongle set". | Skrongle could not add its page to the game's Settings window. | Every setting still works from chat: `/skrongle set` lists them. Please report it. |
| The introduction did not appear. | It appears once, a few seconds after your first login with the addon, and waits while you are in combat. Once it has been on screen it does not come back by itself, also not after a reload. | Type `/skrongle setup`. |

## Questions, lessons and nameplates

| Symptom | Cause | Fix |
|---|---|---|
| No questions appear at NPCs. | One of: Skrongle is off; the question for that kind of NPC is off (all are off unless you chose the Committed pace); you are in combat, dead or a ghost; you completed the questions at an NPC within the **Minutes between questions at NPCs** time, or at this same NPC within the last two minutes; or there is nothing to ask, because you have not finished your first lesson yet (questions only review what a lesson has taught) or have answered every question right three times. In that last case a notice at the top of the screen says "You have no more questions left. Complete a new lesson to get more questions." (at most once every two minutes; chat says it once). | `/skrongle on`. Check the "Ask at" settings and the minutes setting (`/skrongle set` lists them). Take a lesson: the button on the notice, or `/skrongle lesson`. |
| No lesson is offered on a flight. | **Offer lessons on flights** is off, Skrongle is off, you were in combat at take-off, or another Skrongle window was open. | Check the settings. `/skrongle flight` shows the offer on the ground, and `/skrongle lesson` starts a lesson without it. |
| "not during combat." | Lessons, sample exercises and the flight offer do not open in a fight. The same holds during a boss encounter, in an unfinished challenge-mode dungeon and in an unfinished battleground or arena match, even between fights. | Try again after the fight, or after the encounter or match. |
| No words on nameplates. | One of: the game's enemy nameplates are off; **Words on enemy nameplates** is off; Skrongle is off; you are in a dungeon or raid and **Also in dungeons and raids** is off; the course has no vocabulary; or the limit of words at once is reached. | Turn on enemy nameplates in the game's options or with its key binding. Check the settings. |
| Only some enemies have a word. | At most 8 enemies carry a word at once by default. Friendly units and dead enemies never do. | Raise **Most nameplate words at once** (up to 20). |
| The meaning does not show when I target an enemy. | In some content the game hides from addons which unit you have targeted. The word has no meaning in the course, in rare cases. | Expected in that content. |
| Words look like boxes or question marks, or letters are in the wrong order. | The course uses a script the game's fonts do not cover, or one the game cannot lay out (Arabic, Hebrew, Thai, Devanagari). The panel then shows a warning under the course title. | See [Scripts](accessibility.md#scripts) in the accessibility page for what is known to work. The addon cannot change the game's fonts. Please report which course language it is. |
| A question was skipped, or a lesson has fewer questions than on the site. | Questions that need drawing, audio or notation cannot be shown in the game and are left out when the course is fetched. | Expected. |
| A typed question shows tiles instead of a text box. | The game's controller interface is on. An addon cannot open an on-screen keyboard, so Skrongle offers answer tiles. | Expected with a controller. |
| An error window appears, or chat says an action was blocked. | A bug. | Copy the error text. Type `/skrongle debug` and copy the lines it prints (they hold the version, load times and sizes; no character name, and only the first four characters of your install id). Note which other addons are enabled, then [report a bug](https://github.com/alexbeeken/skrongle-wow-addon/issues/new/choose). `/skrongle off` stops every question and nameplate word in the meantime. |
| The game stutters, or logging in takes longer with Skrongle. | Not expected. A very large course, or thousands of answers waiting to sync, cost a moment at login. | Type `/skrongle debug` and report the lines it prints. `/skrongle set plates off` turns the nameplate words off; say whether that helps. |

## Your own courses

| Symptom | Cause | Fix |
|---|---|---|
| The import window says the text is not a complete export. | Only part of the file was copied, or what was copied is not the export (for example a page of the site, or an error message from the download). | Open the export in a text editor, select all, copy, and paste again. It starts with `{` and ends with `}`. |
| The import window says the export came in pieces. | An AI chat exported a large course, and the lesson text was left out. | Download the export by hand: see [Exporting a course](exporting-a-course.md). |
| Pasting freezes the game for a long time. | The game takes a paste one character at a time. A course of several megabytes is slow. | Wait for it, or use the file way in the guide: [A very large course](guide.md#a-very-large-course). |
| My course does not show after the import. | A new course is loaded only when the interface loads, and it is not the active course by itself. | Press **Reload** in the import window or type `/reload`. Then `/skrongle course` lists your courses and `/skrongle course <id>` switches. |
| Chat prints a line about a course at login, such as "The course … needs a newer version of Skrongle". | The export was made for a newer addon. | Update Skrongle, then reload. |
| The course shows but is old. | The game has the course as it was when you exported it. | Export it again and import it again. |
| My answers are not on the site. | Nothing sends them yet. Answers you give in the game stay on this computer until the sync tool is published. | Expected for now. |
| "N answers waiting to sync." never goes down. | The same. | Expected for now. |
| The panel says "This course lives on this computer only." | The active course is a built-in one. Built-in courses are never synced. | Expected. Switch course with `/skrongle course <id>` if you meant to study another. |
| "The answer log is nearly full" or "is full". | The game holds at most 5,000 answers that are waiting to be sent, and nothing sends them yet. | Nothing is lost in the game as long as you do not import the course again. If you do, answers given after the log filled are not applied on top. |
| I lost progress after a crash. | The game writes saved data only on `/reload`, logout or a normal quit. Whatever you answered since then was only in memory. | Nothing can bring it back. In long sessions, use **Save progress now** in the panel or type `/reload` now and then. |
| My progress in a course went back after `/skrongle reset`. | For a course from skrongle.com, reset erases only what is on this computer. The site's progress returns with the course. | Expected. |
