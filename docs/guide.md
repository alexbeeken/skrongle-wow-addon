# Skrongle user guide

This guide covers the Skrongle addon for WoW: Forever. For installing and a first look, see the [README](../README.md). When something does not work, see [Troubleshooting](troubleshooting.md).

Contents:

- [Pace and settings](#pace-and-settings)
- [The panel](#the-panel)
- [NPC questions](#npc-questions)
- [Flight lessons](#flight-lessons)
- [Nameplate words](#nameplate-words)
- [How progress works](#how-progress-works)
- [Exercise types](#exercise-types)
- [Using your own courses from skrongle.com](#using-your-own-courses-from-skronglecom)
- [Syncing progress](#syncing-progress)
- [Several characters and accounts](#several-characters-and-accounts)
- [Controller use](#controller-use)
- [Privacy](#privacy)
- [Uninstalling](#uninstalling)

## Pace and settings

### Pace

The setup window asks how much Skrongle should ask of you. You can run it again with `/skrongle setup`.

| Pace | What it turns on |
|---|---|
| Casual | Words on enemy nameplates, and a lesson offer when you fly. NPCs never make you wait. |
| Committed | All of that, and a question before trainers, the auction house, quest turn-ins and flights. |

A pace is a starting point. Choosing one switches the four NPC questions on or off together; you can then change each of them by itself in the settings.

If you skip the setup, you get the defaults in the table below, which are the Casual pace.

### Settings

Open the settings with the **Settings** button in the panel, with `/skrongle settings`, or in the game's own Settings window under AddOns. The settings page does not open in combat.

Every setting can also be changed from chat. `/skrongle set` lists them with their current values. `/skrongle set <name> <value>` changes one, for example `/skrongle set trainer on` or `/skrongle set cooldown 10`. If the settings page cannot be made, Skrongle says so at login and the chat commands still work.

| Setting | Name for `/skrongle set` | Default | What it does |
|---|---|---|---|
| Enable Skrongle | `enabled` | on | Turns every question and nameplate word on or off. `/skrongle on` and `/skrongle off` do the same. Turning it off closes a question that is open and pauses a lesson that is running. |
| Active course | `course` | Adventurer's Spanish (`demo`) | The course questions come from. Takes a course id; `/skrongle course` lists them. |
| Ask at trainers | `trainer` | off | Answer a question before using a trainer. |
| Ask at the auction house | `auction` | off | Answer a question before using the auction house. |
| Ask at quest turn-ins | `quest` | off | Answer a question before handing in a quest. |
| Ask at flight masters | `flight` | off | Answer a question before choosing a flight. |
| Minutes between questions at the same kind of NPC | `cooldown` | 0 | 0 asks every time. Otherwise, after a right answer the same kind of NPC does not ask again for this many minutes (0 to 60, in steps of 5). |
| Offer lessons on flights | `flightoffers` | on | Offers your next lesson when a flight starts. |
| Words on enemy nameplates | `plates` | on | Shows a word under each enemy, and its meaning when you target it. |
| Also in dungeons and raids | `instances` | off | Shows nameplate words inside instances too. |
| Most nameplate words at once | `platemax` | 8 | How many enemies can carry a word at the same time (1 to 20). |
| Text size | `textsize` | 100% | The size of Skrongle's windows and nameplate words (80 to 160, in steps of 10). |

On/off settings take `on` or `off`.

## The panel

`/skrongle` opens the panel. So does clicking Skrongle in the addon list by the minimap. The panel shows:

- the active course, with lessons passed, words due and your streak;
- a bar for today's goal;
- three buttons: **Next lesson** (or **Continue lesson** when one is paused), **Review** (one question from what you have learned) and **Settings**;
- the lesson list, with a word beside each lesson: New, Started, Passed, Mastered, Practise or Skipped;
- the sync lines (see [Syncing progress](#syncing-progress)).

The panel can be open in combat, but its lesson and review buttons do nothing until the fight is over.

## NPC questions

When one of the four NPC questions is switched on, Skrongle lays a question over the NPC's window as it opens:

| Setting | Asked when you open |
|---|---|
| Ask at trainers | a trainer's window |
| Ask at the auction house | the auction house |
| Ask at quest turn-ins | a quest you can hand in (a quest you cannot finish yet is not gated) |
| Ask at flight masters | the flight map |

How it goes:

- A right answer removes the question and you use the NPC as usual.
- After a wrong answer you get another question, until one is right or you leave.
- **Leave**, Escape or the controller's B button closes the question and the NPC's window with it. You can always walk away.
- Nothing is asked in combat. If a fight starts while a question is open, it closes, nothing is recorded, and the NPC's window stays usable.
- Handing in a quest shows two windows. One right answer covers both.
- Questions come only from lessons you have finished. Until then there is nothing to ask and the NPC opens as usual; Skrongle says so once in chat.
- Flashcards are never used here, since you grade them yourself.

Merchants, banks, mailboxes and other NPCs are never gated.

## Flight lessons

When you take a flight path, a small offer appears at the top of the screen. It offers one of these, in this order:

1. **Continue** a lesson you paused.
2. **Learn on the way**: the next lesson you have not taken.
3. **Review on the way**: up to ten questions from what you have learned, when every lesson has been taken.

Press **Start** (or **Continue**) to begin, or **Not now**. The offer goes away by itself after 20 seconds. Skrongle times each flight, so from the second time you fly a route the offer also says about how long the flight is.

A lesson is a few teaching cards followed by mixed exercises. At the end you see how many answers were right and whether the lesson is passed.

### Pausing and resuming

- If you land before the lesson ends, it is paused at the step you were on. Chat tells you the step.
- Leaving the lesson yourself (**Leave**, Escape, or B on a controller) pauses it too. So does a fight.
- A paused lesson is offered again on your next flight. You can also continue it any time with `/skrongle lesson` or the panel's **Continue lesson** button.
- A paused lesson survives `/reload` and logging out.
- If the course is updated and the paused lesson no longer matches it, the paused lesson is dropped and you start it again.

You do not need to fly to learn. `/skrongle lesson` continues a paused lesson, or repeats a lesson you finished without passing (the panel's button then reads **Repeat lesson**), or starts the next new one. A lesson you have not passed stays first in line until you pass it, also after `/reload` or on another day. The offer on a flight is different: it never repeats a lesson, it offers the next new one. `/skrongle flight` shows the offer wherever you are.

To stop the offers, switch off **Offer lessons on flights**.

## Nameplate words

Each enemy nameplate carries one word from your course under it. Target the enemy and the label also shows what the word means.

- Words come from lessons you have finished: first the words that are due for review, then the other words you have collected, then the rest of those lessons' vocabulary.
- This is for exposure only. Nothing is asked, graded or recorded.
- Only enemies you can attack get a word. Friendly units do not.
- The game's enemy nameplates must be switched on; Skrongle adds to them and does not make its own.
- At most 8 enemies carry a word at once (the **Most nameplate words at once** setting).
- Inside dungeons and raids the words are off unless you switch on **Also in dungeons and raids**.
- Nothing is shown on a dead enemy.
- An enemy may carry a different word the next time you see it. The game often hides from addons which enemy is which.
- In content where the game hides unit information from addons, the meaning may not appear when you target the enemy. The word itself is still shown.

How the words sit next to other nameplate addons is recorded in [compatibility.md](compatibility.md).

## How progress works

Skrongle follows the same rules as skrongle.com.

**Seen.** A lesson counts as seen (the panel says "Started") once you have gone through all its steps, whether or not you passed. From then on its questions can come up at NPCs and in reviews, and its words appear on nameplates.

**Passed.** A lesson is passed when, in one go through it, at least 70% of your answers are right, over at least 3 answers (fewer if the lesson has fewer questions). Only questions and the three rule games count; teaching cards and word exercises do not. A course from skrongle.com can set other numbers. A passed lesson stays passed.

**Mastery.** Each lesson has a mastery score from 0 to 100. A right answer to one of its questions raises it, and several right answers in a row raise it faster. A wrong answer lowers it. After three days without practice it slowly fades, though never below 40% of what it was. The panel shows the score beside the lesson. A passed lesson with a score of 80 or more reads "Mastered". A lesson whose score has dropped below 50 reads "Practise".

**Word reviews.** You collect a word when you answer a question about it correctly, or when you show you know it in a word exercise. A collected word comes back for review after 1 day, then 3, 7, 16, 35, 75 and 150 days. Each time you know it when it is due, it moves one step along. If you do not know it, it goes back to 1 day. Reviewing a word before it is due does not move it. "Words due" in the panel counts the words whose day has come.

**Daily goal.** The goal is 20 points a day. A quiz question earns 1 point. A rule game (sorting, spot the mistake, build the sentence) earns 0.6. A flashcard, a word pick, a whole pair-matching exercise or a teaching card earns 0.3. Wrong answers earn points too: the goal measures effort.

**Streak.** The streak counts days in a row on which you did something in the course. It goes up by one on your first activity of a day that follows an active day, and starts again at 1 after a day without any.

`/skrongle stats` prints these numbers in one line.

`/skrongle reset` erases your progress in the active course on this computer. It asks you to confirm with `/skrongle reset confirm` within 30 seconds. For a course from skrongle.com, progress the site already holds is not touched and returns the next time the course is loaded.

## Exercise types

A lesson is made of teaching cards and ten kinds of exercise. A teaching card asks nothing; the other ten are answered.

| Exercise | What you do |
|---|---|
| Teaching card | Read a short rule with an example, then press **Got it**. |
| Pick one | Choose the right answer from up to six options. |
| True or false | Decide whether a statement is right. |
| Typed answer | Type the answer and press **Check** or Enter. Buttons under the box type the course's special characters. Capital letters, extra spaces and punctuation at the ends do not matter. Accents do: an answer that is right apart from its accents is marked wrong, with the note "Check the accents." |
| Number | Type a number. |
| Word pick | See a word and choose its meaning, or see a meaning and choose the word. |
| Pair matching | Match three to five words with their meanings. |
| Flashcard | See a word, press **Show answer**, then say whether you knew it. |
| Sorting | Put each item into the group it belongs to. |
| Spot the mistake | Pick the word in the sentence that is wrong. |
| Build the sentence | Put the words in order to make the sentence. Some words do not belong. |

After an answer the window shows "Correct" or "Not quite", the right answer when you were wrong, and the explanation if the course has one. **Continue** moves on. **Leave** closes the window.

`/skrongle test` shows a sample exercise at any time; nothing in it is recorded.

## Using your own courses from skrongle.com

The addon cannot reach the internet: the game does not let addons do that. A small program called `skrongle-wow` runs outside the game, fetches your courses into the game folder and sends your answers back. It is optional. Without it, Skrongle works with the built-in course.

The full instructions, for macOS, Windows and Linux, are in the [skrongle-wow README](sync-tool.md). The game has a short version: the last row of Skrongle's settings page, **Instructions on importing courses**, opens it, and so does `/skrongle import`. In short:

1. **Install the addon**, log in once with it enabled, and log out again.
2. **Create a token.** On skrongle.com go to Profile > Connected apps > New token. If the site asks which permissions the token gets, it needs both progress permissions: `progress:read` and `progress:write`. Copy the token.
3. **Install the sync tool.** Download `skrongle-wow` for your system from the [releases page](https://github.com/alexbeeken/skrongle-wow-addon/releases) and unpack it. It has no installer and no window; you run it in a terminal.
4. **Store the token:** run `skrongle-wow login` and paste the token when asked. It is not shown as you paste.
5. **Find your course:** `skrongle-wow courses` lists your courses. Note the id in the first column.
6. **Fetch it:** `skrongle-wow pull <COURSE_ID>`.
7. **Restart the game.** Quit it fully and start it again; `/reload` is not enough the first time, because the game looks for new addon folders only when it starts. Check that both `Skrongle` and `Skrongle Courses` are enabled in the addon list.
8. **Choose the course** in the game: `/skrongle course` lists the ids, `/skrongle course <id>` switches. The settings page and `/skrongle setup` can do it too.

To get a course out of the site as a file, for a backup or another app, see [Exporting a course from skrongle.com](exporting-a-course.md).

Not everything in a course comes across. Questions that need drawing, audio or notation are left out, so a lesson may have fewer questions in the game than on the site. `pull` prints how many it skipped.

### Without the sync tool

Once it is available on skrongle.com, each course has a "Play in World of Warcraft" page. There you can download the course as a zip and unzip it into the game's `Interface/AddOns` folder, and upload your `Skrongle.lua` file (see [Privacy](#privacy) for where it is) to send your answers. The same rules about restarting and reloading apply.

## Syncing progress

### Why reloads are needed

The game gives addons no way to write a file or use the network while you play. Two rules follow:

- **Your answers leave the game only when the game saves.** The game keeps addon data in memory and writes it to disk only when you type `/reload`, log out or quit.
- **Updates enter the game only when it loads.** The game reads course files only when it loads the interface: at login or on `/reload`.

So a full round trip is:

1. Play and answer questions.
2. Type `/reload` or log out. The game writes your answers to disk.
3. Run `skrongle-wow sync`. It sends the new answers to skrongle.com and fetches the updated course, which also records how far your answers got.
4. Type `/reload` or log in. The addon loads the update and stops counting those answers as waiting.

Skipping step 4 loses nothing. The answers stay in the game and are not sent twice.

If you leave `skrongle-wow watch` running while you play, it does step 3 by itself each time the game saves. You still do steps 2 and 4.

### The sync lines in the panel

The bottom of the panel has a **Sync** section for the active course. `/skrongle sync` prints the same lines in chat, and adds "Type /reload to save now." when answers are waiting.

| Line | What it means |
|---|---|
| This course lives on this computer only. | The course is the built-in one. It is never sent anywhere. |
| Everything here has reached skrongle.com. (with a tick) | Every answer you gave in this course has been recorded by the site, and the game has been told. |
| 3 answers waiting to sync. | This many answers are in the game and not yet confirmed by the site. They are confirmed after the round trip above. |
| Course updated today. / Course updated 3 days ago. | When the sync tool last fetched this course. |
| ! Course updated 8 days ago. Run the Skrongle sync tool to refresh it. | The course in the game is a week old or more. Changes you made on the site since then are not in the game. |
| ! The answer log is nearly full (4,500 of 5,000). Sync soon. | The game holds at most 5,000 entries that are waiting to be sent. Sync before it fills. |
| !! The answer log is full. New answers are not being saved for sync until you sync. | New answers are not kept for the site, and what they change in the game is lost the next time the course is updated. Do the round trip now. |

A tick marks good news, a leading `!` a warning and `!!` a problem, so the lines do not depend on colour alone.

If the log is nearly full or full when you log in, and a course from skrongle.com is installed, Skrongle prints that line once in chat.

### Save progress now

For a course from skrongle.com the panel has a **Save progress now** button. It reloads the interface, which makes the game write your answers to disk; it is the same as typing `/reload`. It asks first, in the same place: "This reloads the interface so the game writes your answers to disk. It takes a few seconds.", with a reminder to run the sync tool afterwards and the buttons **Reload** and **Cancel**. In combat the button is greyed out and its tooltip reads "Not available in combat." The built-in course has no such button.

It is worth using now and then in a long session: if the game crashes, everything since the last reload or logout is lost.

## Several characters and accounts

- **Characters.** Progress and settings belong to the game account, not the character. Every character on the account shares the same courses, progress, streak and settings.
- **Game accounts.** Each game account on the computer has its own saved file and so its own progress and settings in the game. The course files are shared by all of them.
- **Sending answers.** `skrongle-wow sync` reads the saved file of every game account it finds and sends all of them to the skrongle.com account the token belongs to. To send only one, use `skrongle-wow sync --account <NAME>`, where the name is a folder under `WTF/Account`.
- **Several computers.** Sync on one computer before you play on another. Each computer then gets your progress from the site with its next `pull` or `sync`.

## Controller use

Skrongle's windows work with the game's controller cursor.

- Move between buttons with the d-pad or the stick. A presses the button under the cursor.
- B presses **Leave** in a question, and closes the panel, the setup window and the flight offer.
- There is no on-screen keyboard an addon can open. For a typed answer, Skrongle offers up to six answer tiles and you pick one. If it cannot make tiles for a question, it shows the text box after all.
- While a question covers an NPC's window, the cursor stays inside the question.
- The settings page uses the game's own controls: press a checkbox, step a slider or the course list with left and right.

With a keyboard, the number keys 1 to 6 pick an option in questions that offer a list, and Escape leaves.

## Privacy

Skrongle keeps data on your computer in two places inside the game folder:

| Where | What is in it | Who writes it |
|---|---|---|
| `Interface/AddOns/Skrongle_Courses/` | The courses you fetched from skrongle.com: lesson text, questions, vocabulary, and your progress as the site had it when the course was fetched. | The sync tool. The addon only reads it. |
| `WTF/Account/<ACCOUNT>/SavedVariables/Skrongle.lua` | Your settings, your progress, the answers waiting to be sent (the lesson, the question, what you answered, whether it was right, and when), how long your flights took, and a random id for this install. | The game, when you reload, log out or quit. |

The built-in course is part of the addon itself, in `Interface/AddOns/Skrongle/`.

- **Nothing leaves your computer unless you send it.** The addon cannot use the network. Data goes to skrongle.com only when you run the sync tool, or upload the saved file yourself on the site.
- **The built-in course is never sent**, even when you sync.
- **Your token is never in the game folder.** The sync tool keeps it in your system's keychain and sends it only to skrongle.com. The addon never sees it. The [skrongle-wow README](sync-tool.md#what-it-does-with-your-token) has the details.
- The addon sends no chat messages and no messages to other players' addons.
- The sync tool keeps a small config file outside the game folder. It holds the game folder's location and which courses you fetched, not the token.

## Uninstalling

1. Quit the game.
2. Delete `Interface/AddOns/Skrongle` in the game's `_forever_` folder.
3. Delete `Interface/AddOns/Skrongle_Courses`, if you fetched courses.
4. To erase your progress and settings in the game as well, delete `WTF/Account/<ACCOUNT>/SavedVariables/Skrongle.lua` for each game account, and `Skrongle.lua.bak` beside it if there is one.

Progress that already reached skrongle.com stays on the site.

If you used the sync tool, its own [uninstall steps](sync-tool.md#uninstall) remove the program, its config file and the stored token.
