# Accessibility

What Skrongle does so that more players can read and use it, and where it stops.

Nothing on this page has been checked in the game yet. The parts that depend on the game's fonts are marked "not yet confirmed"; they wait for the in-game checks of issue #1.

## What is supported

| | |
|---|---|
| Text size | One setting, **Text size**, from 80% to 160% in steps of 10 (Settings, or `/skrongle set textsize 130`). It scales the main panel, the introduction, the exercise window, the flight offer and the words on nameplates. Buttons and panels grow with their text. |
| Right and wrong | Never shown by colour alone. A right answer has a tick, a wrong one a cross, and the text of a wrong button is struck through. The feedback line says "Correct" or "Not quite" in words. |
| Other states | Each lesson state in the panel has its own shape as well as its own word (see below). Warnings start with `!`, errors with `!!`. |
| Look | The windows are drawn with the game's own window art, buttons and fonts, so they follow whatever the game ships. |
| Contrast | Every text colour reaches at least 4.5 to 1 against the backgrounds it is used on. A unit test computes this from the colour values. The backgrounds are the game's art, which an addon cannot read, so the test uses an estimate of each one's colour; not yet confirmed in the game. |
| Controller | Every screen can be used with a controller alone. B closes the screen. Nothing needs a drag, and typed answers are replaced by answer tiles. |
| Keyboard | Escape closes every screen. In a question, 1 to 6 pick an option and Enter or Space continues. |
| Combat | No question is ever shown in combat, and none stays open when combat starts. |
| Languages | The interface is in English only. Every string is in one table (`Skrongle/Locale/enUS.lua`), ready for translations. |

### Text size, surface by surface

| Surface | How it follows the setting |
|---|---|
| Main panel | Scaled as a whole. If the scaled panel would not fit the screen it is scaled down until it does. |
| Introduction | Same as the panel. |
| Import instructions | Same as the panel. |
| Exercise window, standalone | Scaled as a whole, 80% to 160%, except the course title in the title bar, which stays at the game's size for window titles. |
| Exercise window over an NPC window | Scaled, but never larger than the NPC window it covers, and never below 60%. On a small NPC window the largest sizes look the same. |
| Flight offer | Scaled as a whole. |
| Nameplate words | The label is scaled. It is also scaled by the nameplate it hangs from. |
| Game's Settings page, chat lines | Drawn by the game; they follow the game's own settings, not this one. |

A change takes effect at once, except in an exercise window that is already open: it uses the new size from the next question.

### Lesson states in the panel

| State | Mark | Word |
|---|---|---|
| New | small dot | New |
| Started | square | Started |
| Passed | tick | Passed |
| Mastered | star (a gold tick if the client lacks the star) | Mastered |
| Needs practice | red square | Practise |
| Skipped | dash | Skipped |

## Scripts

The addon looks at a course's title and its first 50 vocabulary entries and notes which scripts they use.

| Script | Status | Notes |
|---|---|---|
| Latin, with accents | Supported | |
| Cyrillic | Expected to work, not yet confirmed | The game's font families have a Cyrillic member (`FRIZQT___CYR.TTF`). |
| Korean (Hangul) | Expected to work, not yet confirmed | Font member `2002.TTF`. |
| Chinese (Han) | Expected to work, not yet confirmed | Font members `ARKai_T.ttf` (simplified) and `blei00d.TTF` (traditional). |
| Japanese kana | Expected to work, not yet confirmed | The families have no Japanese member. Kana should come from the Chinese fonts; this is the least certain row. |
| Greek | Expected to work, not yet confirmed | The families have no Greek member. |
| Arabic | **Warned** | The game joins no letters and writes nothing right to left. |
| Hebrew | **Warned** | No right-to-left layout. |
| Thai | **Warned** | Marks above and below letters are not placed. |
| Devanagari | **Warned** | Conjuncts and vowel signs are not formed. |

A warned course still loads and can be studied. The panel shows, under the title:

> ! This course uses a script the game cannot display correctly (Arabic). Words may look wrong.

If words in an "expected to work" script show as boxes, question marks or nothing at all, there is no fix in the addon yet. Please report the course language. The addon uses only the game's own fonts and bundles none.

## Controller

The game's controller cursor moves between the buttons of the screen that is open: d-pad or stick to move, A to press, B to close. Each screen below asks the game for controller focus when it opens and gives it back when it closes. In combat the game refuses both, so they happen when combat ends.

Every button is a real button with a name starting `Skrongle`. The name is listed so a problem can be reported precisely.

### Exercise window (`SkrongleWindow`)

Used for lessons, reviews, questions at NPCs and `/skrongle test`.

| Button | Name | Does |
|---|---|---|
| Continue | `SkrongleWindowContinueButton` | Next step, after the feedback. The cursor moves here when an answer is judged. |
| Leave (B) | `SkrongleWindowCloseButton` | Closes the window. In a lesson this pauses it. Over an NPC window it closes that too. |
| X | `SkrongleWindowExitButton` | The same as Leave, at the top right like the X of every game window. |

Inside it, by exercise type:

| Exercise | Buttons | Names |
|---|---|---|
| Teaching card, lesson summary | Got it | `SkrongleCardNextButton` |
| Choice | one per option, up to 6 | `SkrongleChoice1` … `SkrongleChoice6` |
| True or false | True, False | `SkrongleChoice1`, `SkrongleChoice2` |
| Typed answer, number | With a controller: answer tiles instead of the text box, then Check. Hint when the question has hints. | `SkrongleTile1` …, `SkrongleAnswerCheckButton`, `SkrongleAnswerHintButton` |
| Word pick | one per option, up to 4 | `SkrongleWordPick1` … `SkrongleWordPick4` |
| Match the pairs | a left and a right column; press one of each | `SkrongleMatchL1` …, `SkrongleMatchR1` … |
| Flashcard | Show answer, then Knew it or Didn't know | `SkrongleFlashcardShowButton`, `SkrongleFlashcardKnewButton`, `SkrongleFlashcardMissedButton` |
| Categorise | one per category | `SkrongleSortBucket1` … |
| Spot the mistake | one per word of the sentence | `SkrongleSpotWord1` … |
| Build the sentence | word tiles below, placed words above (press one to take it back), Check | `SkrongleBuildTile1` …, `SkrongleBuildPlaced1` …, `SkrongleBuildCheckButton` |

With a keyboard and mouse a typed answer uses a text box (`SkrongleAnswerEditBox`) and a row of buttons for the course's special characters. Neither is shown with a controller.

### Lesson offer on a flight (`SkrongleFlightOffer`)

| Button | Name | Does |
|---|---|---|
| Start or Continue | `SkrongleFlightOfferStartButton` | Opens the lesson or review in the exercise window. The cursor starts here. |
| Not now (B) | `SkrongleFlightOfferCloseButton` | Closes the offer. It also goes away by itself after 20 seconds. |

### "No more questions" notice at an NPC (`SkrongleFlightOffer`)

Shown in the frame of the flight offer, at the top of the screen, when an NPC that would have asked has nothing to ask. It does not cover the NPC's window.

| Button | Name | Does |
|---|---|---|
| Take your first lesson, Next lesson, Continue lesson or Repeat lesson | `SkrongleFlightOfferStartButton` | Starts, continues or repeats a lesson in the exercise window. The NPC's window stays open. The cursor starts here. Not shown when every lesson has been taken. |
| Not now (B); Close (B) when there is no lesson button | `SkrongleFlightOfferCloseButton` | Closes the notice. It also goes away by itself after 20 seconds and when a fight starts. |

### Lesson summary

A card in the exercise window: "Lesson passed" or "Not passed yet", with the numbers. Got it (`SkrongleCardNextButton`) or Leave (B) closes it.

### Main panel (`SkronglePanel`)

| Button | Name | Does |
|---|---|---|
| Next lesson / Continue lesson | `SkronglePanelLessonButton` | Starts or continues a lesson. The cursor starts here. |
| Review | `SkronglePanelReviewButton` | One review question. |
| Settings | `SkronglePanelSettingsButton` | Opens the game's Settings page for Skrongle. |
| Page arrows | `SkronglePanelPrevButton`, `SkronglePanelNextButton` | Pages of the lesson list. Shown only when there is more than one page. |
| Save progress now | `SkronglePanelSaveButton` | Asks before reloading. Only for courses from skrongle.com. |
| Reload, Cancel | `SkronglePanelReloadButton`, `SkronglePanelCancelReloadButton` | The answer to that question. |
| X (B) | `SkronglePanelCloseButton` | Closes the panel. |

### Introduction (`SkrongleSetup`)

| Button | Name | Does |
|---|---|---|
| Casual, Committed | `SkrongleSetupPace1`, `SkrongleSetupPace2` | Step 2. |
| one per course | `SkrongleSetupCourse1` … `SkrongleSetupCourse4` | Step 3. |
| Page arrows | `SkrongleSetupCoursePrevButton`, `SkrongleSetupCourseNextButton` | Step 3, with more than four courses. |
| Start your first lesson | `SkrongleSetupLessonButton` | Step 3, in the place of Next: closes the introduction and starts the lesson. Reads Continue lesson, Repeat lesson or Next lesson when the course is already begun. |
| Back, Next | `SkrongleSetupBackButton`, `SkrongleSetupNextButton` | Step 1, the page of text, has only Next and Skip. |
| Skip / Later (B) | `SkrongleSetupCloseButton` | Closes the introduction and keeps what was chosen. Reads Later on step 3. |
| X | `SkrongleSetupExitButton` | The same as Skip. |

### Import instructions (`SkrongleGuide`)

Four pages of text, opened from the last row of the settings page or with `/skrongle import`.

| Button | Name | Does |
|---|---|---|
| Back, Next | `SkrongleGuideBackButton`, `SkrongleGuideNextButton` | Turn the pages. The cursor starts on Next. |
| Close (B) | `SkrongleGuideCloseButton` | Closes the window. On the last page the cursor starts here. |
| X | `SkrongleGuideExitButton` | The same as Close. |

### Settings

Skrongle's settings are a page of the game's own Settings window and use the game's controls: checkboxes are pressed, and the sliders and the course list are stepped left and right. The last row is a button of the game's own, **Show**, that opens the import instructions.

## Known limits

- The interface is English only.
- No text to speech.
- No fonts are bundled. A script the game's fonts lack cannot be shown.
- Right-to-left and shaped scripts (Arabic, Hebrew, Thai, Devanagari) are not laid out correctly by the game. The addon warns and does not try to fix it.
- Text size stops at 160%. On a small screen the main panel may already be limited by the screen's height before that.
- A question over an NPC window cannot be larger than that window.
- A greyed-out button is dimmer than 4.5 to 1. It uses the game's own disabled-text colour.
- The panel can be moved by dragging its title with a mouse. There is no controller way to move it; nothing needs it moved.
- The colours do not change with the game's colour-blind modes. They do not need to: no state is told by colour alone.
- The words on nameplates have no background of their own, so their contrast depends on the scenery behind them. They have a drop shadow.
