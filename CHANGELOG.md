# Skrongle changelog

The newest version is at the top. Each release has a `## <version>` heading that is the git tag without its leading `v`. CurseForge shows this whole file as the changelog of every packaged file.

## 0.9.0-beta5

- Start a built-in course where you want. **Where to start** in the panel, or `/skrongle start`, lets you pick a level (A1, A2 and so on in Spanish and French) or any single lesson. The lessons before it are skipped, by the same rules as a starting level on skrongle.com: nothing is marked as passed and no score is given; they are left out of your next lessons, of reviews and of the totals, and one you study anyway counts again like any other lesson. Moving the start back brings them back as new.
- A placement test for Spanish and French: three questions from each level, in order, ending at the first level with a wrong answer. That level is where you start; with every answer right it is the level after the last one tested. Nothing in the test is recorded as progress, and you can still choose another start.
- The introduction at first login has a fourth step, **Where do you want to start?**, with the levels and **Take the placement test**, before **Start your first lesson**.
- For a course you imported from skrongle.com the level is still chosen on the site.
- **Reset progress** also puts the start back at the beginning of the course.

## 0.9.0-beta4

- skrongle.com's Spanish and French courses come with the addon: 101 and 75 lessons, with no account and no export. Choose one in the setup, in the settings or with `/skrongle course spanish` or `/skrongle course french`. Adventurer's Spanish stays as a short sampler.
- If you import your own copy of Spanish or French from skrongle.com, it replaces the built-in one, with the progress the site holds and with sync.
- A lesson teaches before it asks. Every rule of the lesson gets a card, and new words are shown three at a time on a "New words" card before any exercise uses them. A question waits until the words it is about have been shown. A lesson is now 19 to 24 steps.
- An introduction at your first login with the addon: how Skrongle works and where things are, then your pace and course, then **Start your first lesson**. It appears at login once and never again; `/skrongle setup` shows it on request. It replaces the first-run setup and its sample question.
- NPCs ask nothing before your first lesson: questions are for review. Instead, and also when every question has been answered right three times, a small notice at the top of the screen says "You have no more questions left. Complete a new lesson to get more questions." with a button that starts the lesson (**Take your first lesson**, **Next lesson**, **Continue lesson** or **Repeat lesson**). It does not block the NPC and goes away by itself. Nameplate words still start with the first lesson.

## 0.9.0-beta3

- The status window (click the badge on the minimap) has a lesson button: **Next lesson**, **Continue lesson** or **Repeat lesson**. Take a lesson where you stand, without a flight.
- A question you have answered right three times is not asked again at NPCs or in reviews. A lesson still shows its own questions.
- When every question has been answered right three times, chat says "you have no more questions left. Complete a new lesson to get more questions." and NPCs ask nothing.
- **Reset progress** at the end of the settings page erases your progress in the active course on this computer, after a yes-or-no question, as `/skrongle reset` does. The retired questions are asked again.

## 0.9.0-beta2

- Questions at more NPCs: vendors, battlemasters, bankers and every other NPC you talk to (innkeepers, guards, stable masters) each have a switch, next to trainers, the auction house, quest turn-ins and flight masters. "Ask at trainers" covers class trainers and profession trainers. If all four of the earlier switches were on, the new ones start on; otherwise they start off.
- **Number of questions** (`/skrongle set count 3`): how many questions an NPC asks in a row, 1 to 10. The whole round counts as one.
- **Require correct answer** (`/skrongle set correct off`): on, as before, only a right answer lets you through. Off, any answer does.
- **Minutes between questions at NPCs** (`/skrongle set cooldown 10`) is now "every time" or 1 to 60 minutes, in steps of 1, and counts for every NPC together instead of each kind by itself. It starts when a round is complete.
- Nothing is asked while you are dead or a ghost.
- Typed answers have buttons for accented letters in every course in a language that uses them, not only in courses that list their own. Spanish, French, German, Portuguese, Italian, Catalan, Dutch, Swedish, Finnish, Danish, Norwegian, Polish, Turkish and Hungarian are covered.
- The answers of pick-one, true-or-false and word-pick questions are the game's red buttons.
- One round covers an NPC's other windows for two minutes, so an innkeeper who talks and then opens the shop asks once.

## 0.9.0-beta1

First public beta, for WoW: Forever (interface 16001) only.

- A badge with the Skrongle logo on the minimap. A tick on it means the addon is loaded and working. Click it for the status window; drag it to move it; `/skrongle set badge off` hides it.
- A status window (`/skrongle status`): course progress, today's goal, streak, words, answers given and how many were right, and switches for everything, for questions at NPCs and for lessons on flights.
- Import a course from skrongle.com inside the game: export it on the site, type `/skrongle import paste`, paste the text, press Import and reload. No other program is needed. `/skrongle import list` and `/skrongle import remove <id>` manage the imported courses.
- Before you have finished a lesson, questions at NPCs and nameplate words come from the first lesson of the course. After that they come from every lesson you have finished, at once.
- New exercise window, with teaching cards and ten kinds of exercise: pick one, true or false, typed answer, number, word pick, pair matching, flashcard, sorting, spot the mistake and build the sentence. It replaces the Palabra quiz.
- Lessons: a few teaching cards, then mixed exercises, with a result at the end. A lesson can be paused and continued. `/skrongle lesson` starts or continues one.
- Flight lessons: taking a flight path offers your paused lesson, your next lesson or a review. A lesson is paused when you land.
- Questions at NPCs: trainers, the auction house, quest turn-ins and flight masters each have their own switch. All are off until you turn them on. Leave always closes the question.
- Words from your course under enemy nameplates, with the meaning when you target the enemy.
- Every window is drawn with the game's own window art, buttons and fonts.
- A main panel (`/skrongle`, or the addon list by the minimap) with your goal, streak, lesson list and sync status.
- A settings page in the game's Settings window, and `/skrongle set` for the same settings from chat.
- A first-run setup: choose a pace, choose a course, try a sample question.
- Instructions on importing courses from skrongle.com, in the game: the last row of the settings page, or `/skrongle import`. They end with the import window.
- Sync status in the panel, a "Save progress now" button and `/skrongle sync`.
- No question opens in combat. One that is open when a fight starts closes and records nothing. The same holds during a boss encounter, in an unfinished challenge-mode dungeon and in an unfinished battleground or arena match.
- A lesson you finished without passing is offered again by `/skrongle lesson` and the panel (**Repeat lesson**) until you pass it, also after `/reload`.
- Text size: one setting from 80% to 160% for every Skrongle window and the nameplate words.
- Right and wrong are never shown by colour alone: a tick or a cross, and a line through a wrong choice.
- A warning in the panel when a course uses a script the game cannot display correctly (Arabic, Hebrew, Thai, Devanagari).
- All of the addon's own text is in one table, ready for translations. English only for now.
- `/skrongle debug` prints the version, load times and sizes for a bug report.
- Restoring an older copy of the saved file no longer loses the answers given after it.
- Every window can be used with a controller. Typed answers become answer tiles.
- The optional `skrongle-wow` program brings your skrongle.com courses into the game and sends your answers back. It is a separate download.
- `/skrongle gates on` and `/skrongle gates off` are gone. Use the settings, or `/skrongle set trainer on`.
- User guide and troubleshooting pages.

## 0.1.0

First packaged build, for WoW: Forever (interface 16001) only. The course and progress groundwork is in place; the question window is still the original Palabra quiz and does not use it yet.

- Renamed from Palabra to Skrongle. Progress saved by Palabra is not carried over.
- Course packs written by the `skrongle-wow` companion are loaded and checked when the game starts.
- Progress follows the same rules as skrongle.com: lessons, word strength and a daily goal.
- Answers are kept in a journal and reconciled with the course pack at login.
- Exercise items and a question picker choose what to ask next.
- A bundled demo course, Adventurer's Spanish, works without a skrongle.com account.
- The original Palabra quiz still asks a word at trainers, the auction house and quest turn-ins (`/skrongle gates on`, `/skrongle test`) until the new question windows replace it.
