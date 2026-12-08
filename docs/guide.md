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
- [The badge and the status window](#the-badge-and-the-status-window)
- [Using your own courses from skrongle.com](#using-your-own-courses-from-skronglecom)
- [Keeping a course up to date](#keeping-a-course-up-to-date)
- [Several characters and accounts](#several-characters-and-accounts)
- [Controller use](#controller-use)
- [Privacy](#privacy)
- [Uninstalling](#uninstalling)

## Pace and settings

### Pace

A few seconds after your first login with the addon, an introduction appears. It has four steps: how Skrongle works and where things are, a pace, a course, and [where to start it](#where-to-start), with a button that starts your first lesson. It appears by itself only that once, even if you close it half way or reload; `/skrongle setup` shows it again.

The second step asks how much Skrongle should ask of you.

| Pace | What it turns on |
|---|---|
| Casual | Words on enemy nameplates, and a lesson offer when you fly. NPCs never make you wait. |
| Committed | All of that, and a question before vendors, trainers, the auction house, flight masters and other NPCs. |

A pace is a starting point. Choosing one switches all the NPC questions on or off together; you can then change each of them by itself in the settings.

If you skip the introduction, you get the defaults in the table below, which are the Casual pace.

### Settings

Open the settings with the **Settings** button in the panel, with `/skrongle settings`, or in the game's own Settings window under AddOns. The settings page does not open in combat.

Every setting can also be changed from chat. `/skrongle set` lists them with their current values. `/skrongle set <name> <value>` changes one, for example `/skrongle set trainer on` or `/skrongle set cooldown 10`. If the settings page cannot be made, Skrongle says so at login and the chat commands still work.

| Setting | Name for `/skrongle set` | Default | What it does |
|---|---|---|---|
| Enable Skrongle | `enabled` | on | Turns every question and nameplate word on or off. `/skrongle on` and `/skrongle off` do the same. Turning it off closes a question that is open and pauses a lesson that is running. |
| Active course | `course` | Adventurer's Spanish (`demo`) | The course questions come from. Takes a course id; `/skrongle course` lists them. |
| Ask at trainers | `trainer` | off | Answer a question before using a class trainer or a profession trainer. |
| Ask at the auction house | `auction` | off | Answer a question before using the auction house. |
| Ask at quest turn-ins | `quest` | off | Answer a question before handing in a quest. |
| Ask at flight masters | `flight` | off | Answer a question before choosing a flight. |
| Ask at vendors | `merchant` | off | Answer a question before buying, selling or repairing. |
| Ask at battlemasters | `battlemaster` | off | Answer a question before queueing at a battlemaster. |
| Ask at bankers | `bank` | off | Answer a question before using your bank. |
| Ask at other NPCs | `other` | off | Answer a question before talking to any other NPC, such as an innkeeper, a guard or a stable master. |
| Minutes between questions at NPCs | `cooldown` | 0 (every time) | 0 asks every time. Otherwise, after you complete the questions at one NPC, no NPC of any kind asks again for this many minutes (1 to 60). |
| Number of questions | `count` | 1 | How many questions an NPC asks in a row before you can use it (1 to 10). |
| Require correct answer | `correct` | on | On: only a right answer counts, and a wrong one brings another question. Off: any answer counts, right or wrong. |
| Offer lessons on flights | `flightoffers` | on | Offers your next lesson when a flight starts. |
| Words on enemy nameplates | `plates` | on | Shows a word under each enemy, and its meaning when you target it. |
| Also in dungeons and raids | `instances` | off | Shows nameplate words inside instances too. |
| Most nameplate words at once | `platemax` | 8 | How many enemies can carry a word at the same time (1 to 20). |
| Text size | `textsize` | 100% | The size of Skrongle's windows and nameplate words (80 to 160, in steps of 10). |

On/off settings take `on` or `off`.

The page ends with two buttons: **Reset progress** (see [How progress works](#how-progress-works)) and **Instructions on importing courses**.

## The panel

`/skrongle` opens the panel. So does clicking Skrongle in the addon list by the minimap. The panel shows:

- the active course, with lessons passed, words due and your streak;
- a bar for today's goal;
- three buttons: **Next lesson** (or **Continue lesson** when one is paused), **Review** (one question from what you have learned) and **Settings**;
- the lesson list, with a word beside each lesson: New, Started, Passed, Mastered, Practise or Skipped;
- **Where to start**, under the list: the level or lesson the course starts at, and the placement test (see [Where to start](#where-to-start));
- the sync lines (see [Keeping a course up to date](#keeping-a-course-up-to-date)).

The panel can be open in combat, but its lesson and review buttons do nothing until the fight is over.

## NPC questions

When one of the NPC questions is switched on, Skrongle lays a question over the NPC's window as it opens:

| Setting | Asked when you open |
|---|---|
| Ask at trainers | a class trainer's or a profession trainer's window |
| Ask at the auction house | the auction house |
| Ask at quest turn-ins | a quest you can hand in (a quest you cannot finish yet is not gated) |
| Ask at flight masters | the flight map |
| Ask at vendors | a vendor's window |
| Ask at battlemasters | a battlemaster's window |
| Ask at bankers | your bank |
| Ask at other NPCs | the talk window of any other NPC, or the stable |

How it goes:

- **Number of questions** sets how many questions make a round. When the round is complete the question goes away and you use the NPC as usual. With more than one question, dots show how far you are.
- With **Require correct answer** on, only a right answer counts toward the round: after a wrong answer you get another question, until enough are right or you leave. With it off, every answer counts, right or wrong, and you still see the right answer.
- **Minutes between questions at NPCs** is counted from the end of a round, and a whole round counts once however many questions it had. Until the minutes are over no NPC asks. Leaving in the middle of a round does not count; the next NPC starts a new round. At 0, every NPC asks every time.
- **Leave**, Escape or the controller's B button closes the question and the NPC's window with it. You can always walk away.
- Nothing is asked in combat. If a fight starts while a question is open, it closes, nothing is recorded, and the NPC's window stays usable.
- Nothing is asked while you are dead or a ghost. The spirit healer never makes you wait.
- One NPC often shows two windows in a row: an innkeeper talks and then opens the shop, and handing in a quest shows two. One round covers the same NPC for two minutes.
- Questions are for review only. They come from the lessons you have finished, and each lesson you finish joins them at once. Nothing is asked that a lesson has not taught you first.
- Before you have finished your first lesson there is nothing to ask. The NPC's window opens as usual, and a small notice appears at the top of the screen: "You have no more questions left. Complete a new lesson to get more questions." Press **Take your first lesson** to start the lesson there and then, or **Not now**. The NPC's window stays open and usable the whole time.
- Flashcards are never used here, since you grade them yourself.
- A question you have answered right three times is not asked again, at NPCs or in a review. Answers given in a lesson count too. A lesson still shows its own questions when you take or repeat it.
- When every question from your lessons has been answered right three times, NPCs ask nothing and the same notice appears. Its button then reads **Next lesson**, **Continue lesson** or **Repeat lesson**, like the lesson button of the panel; when every lesson has been taken there is only **Close**. Resetting your progress brings the questions back.
- The notice never covers the NPC's window. It goes away by itself after 20 seconds and when a fight starts, it is not shown in combat or while a lesson or review is open, and it appears at most once every two minutes. Chat says the same sentence once, until there are questions again.

Mailboxes are never gated. A kind of NPC that opens no window of its own in the game has nothing for the question to cover, and is not gated either.

## Flight lessons

When you take a flight path, a small offer appears at the top of the screen. It offers one of these, in this order:

1. **Continue** a lesson you paused.
2. **Learn on the way**: the next lesson you have not taken.
3. **Review on the way**: up to ten questions from what you have learned, when every lesson has been taken.

Press **Start** (or **Continue**) to begin, or **Not now**. The offer goes away by itself after 20 seconds. Skrongle times each flight, so from the second time you fly a route the offer also says about how long the flight is.

A lesson teaches first and asks afterwards. Nothing is asked before a card in the same lesson has shown it:

- Every rule of the lesson gets a teaching card. No question or rule game comes before the last of them.
- New words come on word cards, two or three at a time, each with its meaning and an example. A word exercise follows each word card and uses only words you have been shown so far.
- A question about a word is asked only after that word's card.

A lesson from the bundled courses is 19 to 24 steps: about four rule cards, four or five word cards with their exercises, up to six rule games and four questions. A lesson with more words than fit introduces the first fifteen or so and asks only about those. At the end you see how many answers were right and whether the lesson is passed.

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

- Words come from lessons you have finished: first the words that are due for review, then the other words you have collected, then the rest of those lessons' vocabulary. Before you have finished a lesson, they come from the first lesson of the course: a nameplate shows a word together with its meaning, so it introduces the word and asks nothing.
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

`/skrongle reset` erases your progress in the active course on this computer. It asks you to confirm with `/skrongle reset confirm` within 30 seconds. The **Reset progress** row at the end of the settings page does the same, after a yes-or-no question. Either way, questions you had answered right three times are asked again. For a course from skrongle.com, progress the site already holds is not touched and returns the next time the course is loaded.

### Where to start

If you already know the beginning of a course, start further in. Press **Where to start** under the lesson list of the panel, or type `/skrongle start`. The last step of the introduction is the same chooser.

- **A level.** Spanish and French are divided into levels (A1 to C2). Pick one and you start at its first lesson.
- **A lesson.** **Pick a lesson** lists every lesson of the course; pick the one to start at. A course without levels, such as Adventurer's Spanish, shows this list straight away.
- **The placement test.** Spanish and French have one: **Take the placement test**. It asks three questions from each level, drawn from that level's lessons, in order. It ends with the first level in which you answer something wrong, and that level is where you start. With every answer right, you start at the level after the last one tested. Its answers are not recorded as progress. Afterwards the level it found is chosen; you can pick another. Leaving the test half way changes nothing.

The lessons before your start are **skipped**. This follows the rules of a starting level on skrongle.com:

- Nothing is marked as passed and no score is given. You start with no points.
- Skipped lessons are left out of your next lessons, of questions at NPCs, of reviews and of nameplate words. The lesson list shows them as **Skipped**, and the totals ("3 of 80 lessons passed") leave them out.
- A skipped lesson you study anyway is yours from then on, like any other lesson.
- Moving the start changes nothing else. Passes, mastery, collected words and your streak stay. Moving it back to the beginning brings the skipped lessons back as new.

`/skrongle reset` and **Reset progress** also put the start back at the beginning.

For a course you brought in from skrongle.com, choose the level on the site (the gear on its Courses page) and bring the course in again; the game shows the lessons the site skipped and does not change them.

## Exercise types

A lesson is made of teaching cards and ten kinds of exercise. A teaching card asks nothing; the other ten are answered.

| Exercise | What you do |
|---|---|
| Teaching card | Read a short rule with an example, or two or three new words with their meanings and examples, then press **Got it**. |
| Pick one | Choose the right answer from up to six options. |
| True or false | Decide whether a statement is right. |
| Typed answer | Type the answer and press **Check** or Enter. Buttons under the box type the accented letters and marks of the course's language (á, ñ, ¿ and so on for Spanish). A course can list its own; otherwise they follow the language the course is in. Capital letters, extra spaces and punctuation at the ends do not matter. Accents do: an answer that is right apart from its accents is marked wrong, with the note "Check the accents." |
| Number | Type a number. |
| Word pick | See a word and choose its meaning, or see a meaning and choose the word. |
| Pair matching | Match three to five words with their meanings. |
| Flashcard | See a word, press **Show answer**, then say whether you knew it. |
| Sorting | Put each item into the group it belongs to. |
| Spot the mistake | Pick the word in the sentence that is wrong. |
| Build the sentence | Put the words in order to make the sentence. Some words do not belong. |

After an answer the window shows "Correct" or "Not quite", the right answer when you were wrong, and the explanation if the course has one. **Continue** moves on. **Leave** closes the window.

`/skrongle test` shows a sample exercise at any time; nothing in it is recorded.

## The badge and the status window

Skrongle puts a small round badge with its logo on the rim of the minimap.

- **A tick at its corner** means Skrongle is loaded and working. A grey badge without the tick means it is switched off, or no course is installed. Hover over it to read which.
- **Click it** to open the status window. `/skrongle status` opens it too. Right-click opens the main panel.
- **Drag it** to move it along the rim. `/skrongle set badge off` hides it; the setting is also on the settings page.

The status window shows the active course with a bar of lessons passed, today's points against your goal, your streak, words collected and due, how many answers you have given and what share was right, and the lesson that comes next.

A wide button under the switches takes a lesson where you stand, without a flight: **Next lesson**, **Continue lesson** when one is paused, or **Repeat lesson** when one was not passed. It does what `/skrongle lesson` does.

It also has three switches:

| Switch | What it does |
|---|---|
| Skrongle | Everything: questions, flight lessons and nameplate words. The same as `/skrongle on` and `/skrongle off`. |
| Questions at NPCs | Questions at vendors, trainers, the auction house, quest turn-ins, flight masters and the other kinds of NPC. Turning it on when no kind of NPC is chosen chooses all of them. Turning it off keeps your choice for the next time. |
| Lessons on flights | The lesson offer when a flight starts. |

## Using your own courses from skrongle.com

The addon cannot reach the internet: the game does not let addons do that. So a course travels as text. You export it from skrongle.com, paste it into the game, and the addon keeps it. Without any of this, Skrongle works with the built-in courses: Adventurer's Spanish, and the full Spanish and French courses of skrongle.com (ids `spanish` and `french`). Choose one in the introduction, in the settings, or with `/skrongle course <id>`.

The built-in Spanish and French courses need no account and no export, and nothing you do in them leaves your computer. If you later import your own copy of one of them from skrongle.com, your copy takes its place, with the progress the site holds, and from then on it syncs like any imported course. Progress you made in the built-in copy is not carried over to the site.

> **skrongle.com has a waiting list for new accounts.** To be moved to the front of the line, send the addon's author a message on CurseForge.

The game has a short version of this section: the last row of Skrongle's settings page, **Instructions on importing courses**, opens it, and so does `/skrongle import`.

### 1. Export the course

An export is one file of text (JSON) with the lessons of a course and, if you ask for it, your progress. There are two ways to get one. Both are described step by step in [Exporting a course from skrongle.com](exporting-a-course.md).

- **With an AI chat (recommended).** skrongle.com has an MCP server, which lets an AI chat or coding tool such as Claude or ChatGPT work with your account. On the site, open Courses and choose **Connect your AI chat**. Then ask the chat: "Export my course <name> from Skrongle with my progress, and give me the file." The chat can also list your courses, and help you write or change one.
- **By hand.** Create a token on the site (Profile > Connected apps > New token) and download the export with one command.

A chat receives a large course in pieces, without the lesson text. The addon needs the whole export, so for a large course download it by hand, or ask a coding tool to do that for you.

### 2. Import it in the game

1. Open the export in a text editor, select all of it and copy it.
2. In the game, type `/skrongle import paste` (or press **Paste a course** on the last page of the instructions).
3. Click the box and paste: Ctrl+V, or Cmd+V on a Mac. The window shows how many characters arrived. A large course can freeze the game for a few seconds while it arrives.
4. Press **Import**. The window says how many lessons and questions it found.
5. Press **Reload**. The course is in use after the interface has loaded again.
6. **Choose the course**: `/skrongle course` lists the ids, `/skrongle course <id>` switches. The settings page and `/skrongle setup` can do it too.

`/skrongle import list` shows the imported courses and `/skrongle import remove <id>` removes one. Up to 20 can be kept.

Not everything in a course comes across. Questions that need drawing, audio or notation are left out, so a lesson may have fewer questions in the game than on the site. The import window says how many it left out.

### A very large course

The game takes a paste one character at a time, so a course of several megabytes is slow to paste. Such a course can be handed over as a file instead. This is a good job for an AI coding tool connected to Skrongle: ask it to do the steps below.

1. In the game's `_forever_/Interface/AddOns` folder, make a folder named `Skrongle_Import`.
2. In it, make `Skrongle_Import.toc`:

   ```
   ## Interface: 16001
   ## Title: Skrongle Import
   ## Dependencies: Skrongle
   course.lua
   ```

3. Beside it, make `course.lua`, with the whole export between the two markers:

   ```lua
   Skrongle.ImportCourse([==[
   ...the text of the export...
   ]==])
   ```

4. Quit the game and start it again. The game looks for new folders only when it starts.

The addon reads the file when the game starts and keeps its own copy, as with a paste. An export it has already read is not read again.

## Keeping a course up to date

Nothing moves by itself, in either direction.

- **From the site to the game.** When you add lessons on the site, or study there, export the course again and import it again. The new copy replaces the old one. Answers you gave in the game since then are kept and applied on top.
- **From the game to the site.** Not yet. Answers you give in the game stay on this computer. A sync tool that sends them to skrongle.com exists but is not published yet. Until it is, the site does not know what you did in the game.

Inside the game everything is up to date at once: a finished lesson joins the questions at NPCs and the nameplate words straight away, with no reload.

### Why reloads are needed

The game gives addons no way to write a file or use the network while you play. Two rules follow:

- **Your answers are saved only when the game saves.** The game keeps addon data in memory and writes it to disk only when you type `/reload`, log out or quit.
- **A new course is loaded only when the interface loads**: at login or on `/reload`.

### The sync lines in the panel

The bottom of the panel has a **Sync** section for the active course. `/skrongle sync` prints the same lines in chat, and adds "Type /reload to save now." when answers are waiting.

| Line | What it means |
|---|---|
| This course lives on this computer only. | The course is a built-in one. It is never sent anywhere. |
| 3 answers waiting to sync. | This many answers were given in the game. They wait here until the sync tool is published. |
| Course updated today. / Course updated 3 days ago. | When this course was last exported from the site. |
| ! Course updated 8 days ago. Export it from skrongle.com and import it again to refresh it. | The course in the game is a week old or more. Changes you made on the site since then are not in the game. |
| ! The answer log is nearly full (4,500 of 5,000). Sync soon. | The game holds at most 5,000 answers that are waiting to be sent. |
| !! The answer log is full. New answers are not being saved for sync until you sync. | New answers still count in the game, but they are not kept for the site, and what they change is lost the next time you import the course again. |
| Everything here has reached skrongle.com. (with a tick) | Nothing is waiting. |

A tick marks good news, a leading `!` a warning and `!!` a problem, so the lines do not depend on colour alone.

If the log is nearly full or full when you log in, and a course from skrongle.com is installed, Skrongle prints that line once in chat.

### Save progress now

For a course from skrongle.com the panel has a **Save progress now** button. It reloads the interface, which makes the game write your answers to disk; it is the same as typing `/reload`. It asks first, in the same place, with the buttons **Reload** and **Cancel**. In combat the button does nothing.

It is worth using now and then in a long session: if the game crashes, everything since the last reload or logout is lost.

## Several characters and accounts

- **Characters.** Progress and settings belong to the game account, not the character. Every character on the account shares the same courses, progress, streak and settings.
- **Game accounts.** Each game account on the computer has its own saved file and so its own courses, progress and settings in the game. Import a course once for each game account that should have it.
- **Several computers.** Each computer has its own copy. Import the course on each one.

## Controller use

Skrongle's windows work with the game's controller cursor.

- Move between buttons with the d-pad or the stick. A presses the button under the cursor.
- B presses **Leave** in a question, and closes the panel, the introduction, the flight offer and the "no more questions" notice.
- There is no on-screen keyboard an addon can open. For a typed answer, Skrongle offers up to six answer tiles and you pick one. If it cannot make tiles for a question, it shows the text box after all.
- While a question covers an NPC's window, the cursor stays inside the question.
- The settings page uses the game's own controls: press a checkbox, step a slider or the course list with left and right.

With a keyboard, the number keys 1 to 6 pick an option in questions that offer a list, and Escape leaves.

## Privacy

Skrongle keeps its data on your computer in one file inside the game folder:

| Where | What is in it | Who writes it |
|---|---|---|
| `WTF/Account/<ACCOUNT>/SavedVariables/Skrongle.lua` | Your settings, the courses you imported (lesson text, questions, vocabulary, and your progress as the site had it at the export), your progress in the game, the answers you gave (the lesson, the question, what you answered, whether it was right, and when), how long your flights took, and a random id for this install. | The game, when you reload, log out or quit. |

The built-in courses are part of the addon itself, in `Interface/AddOns/Skrongle/`.

- **Nothing leaves your computer.** The addon cannot use the network, and nothing else sends its data anywhere.
- **Your skrongle.com token is never in the game.** The addon never sees it. An export does not contain it either.
- The addon sends no chat messages and no messages to other players' addons.

## Uninstalling

1. Quit the game.
2. Delete `Interface/AddOns/Skrongle` in the game's `_forever_` folder.
3. Delete `Interface/AddOns/Skrongle_Import`, if you made it.
4. To erase your imported courses, progress and settings as well, delete `WTF/Account/<ACCOUNT>/SavedVariables/Skrongle.lua` for each game account, and `Skrongle.lua.bak` beside it if there is one.

Your courses and your progress on skrongle.com are not touched.
