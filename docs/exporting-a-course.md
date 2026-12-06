# Exporting a course from skrongle.com

How to get a course you study on skrongle.com out of the site as one JSON file, with or without your progress. There are two ways:

- **With the browser and one command**: you make a token on the site, then download the file. This always gives the whole course.
- **With an AI chat connected to Skrongle (MCP)**: you ask the chat for the export. Best for small courses and for asking questions about a course; a large course comes in pieces.

Both give the same format, `skrongle-learning/1`. You can export any course you can open: your own, a built-in one, or one shared with you. Exporting only reads. It changes nothing on the site.

**To play a course in the game you do not need this page.** `skrongle-wow pull <COURSE_ID>` exports the course and writes it into the game in one step; see [Using your own courses from skrongle.com](guide.md#using-your-own-courses-from-skronglecom). `skrongle-wow` does not read an export file you saved yourself. Export by hand when you want the file for something else: a backup, a look at what the game will get, a bug report, or another app.

Written from the site's documentation as of 2026-11-30. If a button or a name on the site differs from this page, the site is right.

## What is in the file

| Part | Holds |
|---|---|
| `course` | The id, title, subject and the two languages. |
| `units` | Every unit and lesson, each with the whole lesson file: text, vocabulary and the questions **with their answers**. |
| `progress` | Only when you ask for it: per lesson whether you saw and passed it, and for the course your streak, today's goal and the words you learned with their review dates. |

The file holds no name, e-mail address or user id. It does hold the answers to every question, so do not publish an export of a course that is not yours.

## With the browser

### 1. Make a token

1. Sign in at https://www.skrongle.com and open your profile.
2. Under **Connected apps**, click **New token**.
3. Give it a name that says what it is for, for example `Course export`.
4. Under what the token may do, tick **Read what you study and how far you are** and untick everything else. A token that can only read can change nothing if it leaks.
5. Optional: under **Only these courses**, tick the course you want. With none ticked the token reads all your courses.
6. Click **Make token** and copy it. It is shown once and works for 90 days.

Treat the token like a password. Do not paste it into a chat, a bug report or a web address.

### 2. Download the file

The site has no download button for this format: the token has to travel in a request header, which a browser's address bar cannot send. One command in a terminal does it.

macOS and Linux:

```sh
read -rs SKRONGLE_TOKEN && export SKRONGLE_TOKEN     # paste the token, press Enter; it is not shown
curl -sH "Authorization: Bearer $SKRONGLE_TOKEN" "https://www.skrongle.com/api/v1/learning"
```

The second line lists your courses. Find the `id` of the one you want (for example `spanish`), then:

```sh
curl -fsH "Authorization: Bearer $SKRONGLE_TOKEN" \
  "https://www.skrongle.com/api/v1/learning/spanish?progress=true" \
  -o ~/Desktop/spanish-export.json
```

Windows (PowerShell):

```powershell
$token = Read-Host -MaskInput "Token"
$headers = @{ Authorization = "Bearer $token" }
Invoke-RestMethod -Headers $headers "https://www.skrongle.com/api/v1/learning" | ConvertTo-Json -Depth 5
Invoke-WebRequest -Headers $headers "https://www.skrongle.com/api/v1/learning/spanish?progress=true" -OutFile "$HOME\Desktop\spanish-export.json"
```

### 3. Choose what the file holds

Add these to the address after the `?`, joined with `&`.

| Option | Values | Without it | Effect |
|---|---|---|---|
| `progress` | `true`, `false` | `false` | `true` adds your progress and your learned words. |
| `content` | any of `review`, `new`, `finished`, with commas | all three | Which lessons: `review` is what needs practice, `new` is what you have not seen, `finished` is the rest. |
| `include_skipped` | `true`, `false` | `true` | `false` leaves out lessons below the level you started at. |
| `since` | a time in unix seconds | none | Needs `progress=true`. Only lessons and words whose progress changed at or after that time. |

Examples:

| You want | Address ends in |
|---|---|
| The whole course, no progress | `/api/v1/learning/spanish` |
| The whole course with progress | `/api/v1/learning/spanish?progress=true` |
| Only what is still open | `/api/v1/learning/spanish?progress=true&content=review,new` |
| One lesson | `/api/v1/learning/spanish/lessons/a1-greetings?progress=true` |
| Your answers, newest first | `/api/v1/learning/spanish/history` |

### 4. Check the file

```sh
python3 -c "import json,sys; d=json.load(open(sys.argv[1])); print(d['format'], d['course']['title'], sum(len(u['lessons']) for u in d['units']), 'lessons')" ~/Desktop/spanish-export.json
```

It should print something like `skrongle-learning/1 Spanish 101 lessons`.

### The editor's "Download all files" is something else

A course you made has **Download all files** in its editor. That file is the course's source files, in another format, without progress, and only for your own courses. `skrongle-wow` and the importers described on the site do not read it. Use it to back up or move a course you wrote, not to export what you study.

## With an AI chat (MCP)

Skrongle has an MCP server at `https://www.skrongle.com/mcp`. An AI chat or coding tool connected to it can read your courses with four tools. No token is copied by hand: you sign in and click **Allow**.

### 1. Connect the chat

On the site, **Courses > Connect your AI chat** has these steps with Copy buttons.

| Tool | How |
|---|---|
| Claude (web, desktop, phone) | **Customize > Connectors > + Add > Add custom connector**. Name it Skrongle, paste the address, click **Connect**, sign in, click **Allow**. |
| Claude Code | `claude mcp add --transport http skrongle https://www.skrongle.com/mcp`, then `/mcp`, pick skrongle, **Authenticate**, **Allow**. |
| ChatGPT | Turn on developer mode (Settings > Apps & Connectors > Advanced settings). **Create**, name it Skrongle, paste the address, choose OAuth, sign in, **Allow**. |
| Codex | `codex mcp add skrongle --url https://www.skrongle.com/mcp`, then `codex mcp login skrongle`, **Allow**. |
| Gemini CLI | `gemini mcp add --transport http skrongle https://www.skrongle.com/mcp`, then `/mcp auth skrongle`, **Allow**. |

The consent page lists what the chat may do. Exporting needs **Read what you study and how far you are** (`progress:read`). A chat you connected before that permission existed does not have it: disconnect it and connect again.

### 2. Ask for the export

Say what you want in plain words. For example, in a tool that can write files (Claude Code, Codex, Gemini CLI):

> List my Skrongle courses. Then export the course "Spanish" with my progress and save it as spanish-export.json in this folder, exactly as Skrongle returns it.

The chat uses these tools:

| Tool | Gives |
|---|---|
| `list_learning` | Your courses: id, title, lessons, lessons passed, streak. |
| `export_course` | One course. Takes `course_id` and the options above (`progress`, `content`, `include_skipped`, `since`). |
| `export_lesson` | One lesson, by its id or slug. |
| `export_history` | Your graded answers in one course, a page at a time. |

### 3. Large courses come in pieces

Over MCP an export larger than 256 KiB arrives without the lesson files: the answer has `"content_omitted": true` at the top and each lesson has no `content`. Every built-in course is that large. The chat then has to fetch the lessons one at a time with `export_lesson`.

For a whole large course as one file, use the browser way above; it has no size limit. If you do want it through the chat, ask for it explicitly:

> If content_omitted is true, read every lesson with export_lesson and put each one's content back into the export before saving the file.

A chat in a browser tab (Claude, ChatGPT) cannot save a file to your disk. It can show you the JSON or answer questions about the course ("which lessons have I not passed?"), which is what this way is best at.

### 4. Check the file

The check under [With the browser](#4-check-the-file) works here too. Also make sure the file does not contain `"content_omitted": true`, and that it is the JSON as Skrongle returned it, not a summary the chat wrote.

## Limits

- One token or one connected chat may make 600 requests in ten minutes, and one account 1,200 over all of them. Reading a large course lesson by lesson stays well under this.
- A course you cannot open answers "no course" (404), the same as one that does not exist. So does a course a token was not given under **Only these courses**.
- Times in the file are unix seconds. Days (streak, today's goal) are UTC days.

## Stop access

On your profile, under **Connected apps**, click **Revoke** beside the token or the chat. Its next request fails. Files already exported stay where they are.

## If it does not work

| You see | Do |
|---|---|
| `401` and `invalid_token` | The token was mistyped, revoked, or is older than 90 days. Make a new one. |
| `403` and `insufficient_scope` | The token or the chat lacks **Read what you study and how far you are**. Make a new token with it ticked, or connect the chat again. |
| `404`, or the chat says "no course" | The course id is wrong, or the token is limited to other courses. List your courses first. |
| `422` | An option is misspelt or has a value it does not take; the answer names it. `since` needs `progress=true`. |
| `429` | Too many requests. Wait ten minutes. |
| An empty or tiny file | The download failed and the error went into the file. Open it and read the error. With `curl -f` a failure writes no file instead. |
| The chat's file has `content_omitted` | See [Large courses come in pieces](#3-large-courses-come-in-pieces). |
