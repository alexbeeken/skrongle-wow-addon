-- Import.lua: a course exported from skrongle.com, brought in without any
-- program outside the game.
--
-- The player gets the export (a JSON file, format "skrongle-learning/1") from
-- the site and pastes its text into the game (UI/Import.lua), or a file in
-- another addon folder hands it over (Skrongle.ImportCourse, docs/guide.md).
-- This file turns that text into the same course and lesson tables a course
-- pack holds (spec #31, section 4), keeps them in the saved variable
-- (ns.db.imports) and registers them every time the player logs in. From there
-- on an imported course is a course from the site like any other.
--
--   ns.Import.Convert(export) -> pack, stats     pure; export is the decoded JSON
--   ns.Import.Convert(export) -> nil, message
--       pack  = { course = <RegisterCourse table>, lessons = { <RegisterLesson table>, ... } }
--       stats = { id, title, lessons, questions, skipped, words }
--   ns.Import.FromText(text) -> stats            decodes, converts and stores; stats.replaced
--   ns.Import.FromText(text) -> nil, message     is true when the course was stored before
--   ns.Import.List() -> array of { id, title, lessons, at }
--   ns.Import.Remove(id) -> boolean
--   Skrongle.ImportCourse(text) -> boolean, message
--       For a Lua file in another addon folder. Does nothing when this exact
--       text is already stored.
--
-- Stored courses are registered at login, so after pasting one the player
-- reloads. Nothing here reaches the network; an addon cannot.
--
-- The conversion follows the skrongle-wow program (companion/src/pack.rs and
-- mdlite.rs) so that both give the same course.

local addonName, ns = ...

local L = ns.L;

local Import = {};
ns.Import = Import;

local FORMAT = "skrongle-learning/1";
local MAX_IMPORTS = 20;
local DAY = 86400;
local LADDER = { 1, 3, 7, 16, 35, 75, 150 };
local ACTIVITIES = {
	["choice.pick.text"] = true,
	["claim.pick.text"] = true,
	["text-answer.type.text"] = true,
	["quantity.type.text"] = true,
};

local find, sub, gsub = string.find, string.sub, string.gsub;
local concat = table.concat;

-- Reading the export's values ------------------------------------------------------------

local function Str(value)
	return type(value) == "string" and value or "";
end

local function OptStr(value)
	return type(value) == "string" and value or nil;
end

local function Num(value)
	if type(value) == "number" and value == value then
		return value;
	end
	return nil;
end

local function List(value)
	return type(value) == "table" and value or {};
end

local function Strings(value)
	local out = {};
	local list = List(value);
	for i = 1, #list do
		if type(list[i]) == "string" then
			out[#out + 1] = list[i];
		end
	end
	return out;
end

local function Trim(s)
	return (gsub(gsub(s, "^%s+", ""), "%s+$", ""));
end

local function TrimEnd(s)
	return (gsub(s, "%s+$", ""));
end

-- Markdown to Markdown-lite ----------------------------------------------------------------
-- The result holds only plain text, blank lines, **bold**, lines starting
-- "### " and lines starting "- ".

local function IsSpace(s, at)
	return find(sub(s, at, at), "^%s$") ~= nil;
end

-- ![alt](url) goes; [text](url) keeps its text.
local function Links(s)
	if not find(s, "[", 1, true) then
		return s;
	end
	local out, i, n = {}, 1, #s;
	while i <= n do
		local c = sub(s, i, i);
		local image = c == "!" and sub(s, i + 1, i + 1) == "[";
		local open = image and i + 1 or i;
		local taken = false;
		if sub(s, open, open) == "[" then
			local close = find(s, "[%[%]]", open + 1);
			if close and sub(s, close, close) == "]" and sub(s, close + 1, close + 1) == "(" then
				local stop = find(s, ")", close + 2, true);
				if stop then
					if not image then
						out[#out + 1] = sub(s, open + 1, close - 1);
					end
					i = stop + 1;
					taken = true;
				end
			end
		end
		if not taken then
			out[#out + 1] = c;
			i = i + 1;
		end
	end
	return concat(out);
end

-- `code` keeps its text.
local function Code(s)
	if not find(s, "`", 1, true) then
		return s;
	end
	local out, i, n = {}, 1, #s;
	while i <= n do
		local c = sub(s, i, i);
		local close = c == "`" and find(s, "`", i + 1, true) or nil;
		if close and close > i + 1 then
			out[#out + 1] = sub(s, i + 1, close - 1);
			i = close + 1;
		else
			out[#out + 1] = c;
			i = i + 1;
		end
	end
	return concat(out);
end

-- *x* loses its stars; runs of two or more (**bold**) are kept.
local function Stars(s)
	if not find(s, "*", 1, true) then
		return s;
	end
	local n = #s;
	local function Single(at)
		return sub(s, at, at) == "*" and (at == 1 or sub(s, at - 1, at - 1) ~= "*") and sub(s, at + 1, at + 1) ~= "*";
	end
	local out, i = {}, 1;
	while i <= n do
		local c = sub(s, i, i);
		if c ~= "*" then
			out[#out + 1] = c;
			i = i + 1;
		else
			local _, last = find(s, "^%*+", i);
			if last > i then
				out[#out + 1] = sub(s, i, last);
				i = last + 1;
			else
				local close = nil;
				for at = i + 1, n do
					if Single(at) then
						close = at;
						break;
					end
				end
				if close and close > i + 1 and not IsSpace(s, i + 1) and not IsSpace(s, close - 1) then
					out[#out + 1] = sub(s, i + 1, close - 1);
					i = close + 1;
				else
					out[#out + 1] = "*";
					i = i + 1;
				end
			end
		end
	end
	return concat(out);
end

-- _x_ loses its underscores when x is not empty and has none. A gap (___)
-- and an underscore inside a word are left alone.
local function Underscores(s)
	if not find(s, "_", 1, true) then
		return s;
	end
	local n = #s;
	-- The start or end of the text, or a character that is no letter, digit or underscore.
	local function Edge(at)
		if at < 1 or at > n then
			return true;
		end
		return find(sub(s, at, at), "^[%w_\128-\255]$") == nil;
	end
	local out, i = {}, 1;
	while i <= n do
		local taken = false;
		if sub(s, i, i) == "_" and Edge(i - 1) then
			local close = find(s, "_", i + 1, true);
			if close and close > i + 1 and not IsSpace(s, i + 1) and not IsSpace(s, close - 1) and Edge(close + 1) then
				out[#out + 1] = sub(s, i + 1, close - 1);
				i = close + 1;
				taken = true;
			end
		end
		if not taken then
			out[#out + 1] = sub(s, i, i);
			i = i + 1;
		end
	end
	return concat(out);
end

local function Inline(s)
	return Underscores(Stars(Code(Links(s))));
end

-- The trimmed cells of a "| a | b |" row, or nil.
local function TableRow(trimmed)
	if #trimmed < 2 or sub(trimmed, 1, 1) ~= "|" or sub(trimmed, -1) ~= "|" then
		return nil;
	end
	local cells = {};
	for cell in (sub(trimmed, 2, -2) .. "|"):gmatch("(.-)|") do
		cells[#cells + 1] = Trim(cell);
	end
	return cells;
end

-- The "|---|:--:|" row under a table's header.
local function IsRuleRow(cells)
	for i = 1, #cells do
		if not find(cells[i], "-", 1, true) or find(cells[i], "[^%-:%s]") then
			return false;
		end
	end
	return true;
end

-- The rest of a line starting "- ", "* " or a number and ". ".
local function ListItem(line)
	local lead = sub(line, 1, 2);
	if lead == "- " or lead == "* " then
		return sub(line, 3);
	end
	local _, last = find(line, "^%d+%. ");
	if last then
		return sub(line, last + 1);
	end
	return nil;
end

local function ConvertLines(lines)
	local out = {};
	local fenced = false;
	for i = 1, #lines do
		local line = lines[i];
		local trimmed = Trim(line);
		local lead = sub(trimmed, 1, 3);
		if lead == "```" or lead == "~~~" then
			fenced = not fenced;
		elseif fenced then
			out[#out + 1] = TrimEnd(line);
		else
			local cells = TableRow(trimmed);
			if cells then
				if not IsRuleRow(cells) then
					for c = 1, #cells do
						cells[c] = Inline(cells[c]);
					end
					out[#out + 1] = concat(cells, " \194\183 ");
				end
			else
				local converted;
				local heading = (sub(line, 1, 5) == "#### " and sub(line, 6)) or (sub(line, 1, 4) == "### " and sub(line, 5)) or nil;
				local item = not heading and ListItem(line) or nil;
				if heading then
					converted = "### " .. Inline(Trim(heading));
				elseif item then
					converted = "- " .. Inline(Trim(item));
				elseif sub(line, 1, 1) == ">" then
					converted = Inline((gsub(sub(line, 2), "^%s+", "")));
				else
					converted = Inline(line);
				end
				out[#out + 1] = TrimEnd(converted);
			end
		end
	end
	-- At most one blank line in a row.
	local kept, blank = {}, 0;
	for i = 1, #out do
		if out[i] == "" then
			blank = blank + 1;
		else
			blank = 0;
		end
		if blank <= 1 then
			kept[#kept + 1] = out[i];
		end
	end
	return Trim(concat(kept, "\n"));
end

-- Splits a lesson's Markdown at its "## " headings into { title, text } sections.
local function Sections(markdown, lessonTitle)
	local out = {};
	local title, lines = nil, {};
	local function Flush()
		local text = ConvertLines(lines);
		if title then
			out[#out + 1] = { title = title, text = text };
		elseif text ~= "" then
			-- Text before the first heading.
			out[#out + 1] = { title = lessonTitle, text = text };
		end
	end
	for raw in (markdown .. "\n"):gmatch("(.-)\n") do
		local line = gsub(raw, "\r$", "");
		if sub(line, 1, 3) == "## " then
			Flush();
			lines = {};
			title = Trim(sub(line, 4));
		else
			lines[#lines + 1] = line;
		end
	end
	Flush();
	return out;
end

Import.Sections = Sections;   -- for tests

-- Export to pack ---------------------------------------------------------------------------

local function Side(raw)
	raw = List(raw);
	return { label = Str(raw.label), lang = Str(raw.lang) };
end

-- A collected word's rung on the review ladder: the export's gap_days, or the
-- smallest rung that covers the days between its last review and its due day.
local function Gap(word)
	local gap = Num(word.gap_days);
	if gap then
		return gap;
	end
	local due = Num(word.due_at);
	if not due then
		return 1;
	end
	local from = Num(word.last_reviewed_at) or Num(word.learned_at) or due;
	local days = math.floor((due - from + DAY - 1) / DAY);
	for i = 1, #LADDER do
		if LADDER[i] >= days then
			return LADDER[i];
		end
	end
	return LADDER[#LADDER];
end

local function WordTable(word)
	if type(word) ~= "table" or type(word.lesson) ~= "string" or type(word.term) ~= "string" or not Num(word.learned_at) then
		return nil;
	end
	return {
		lesson = word.lesson, term = word.term,
		learnedAt = word.learned_at, dueAt = Num(word.due_at), gap = Gap(word),
		seen = Num(word.times_seen) or 0, known = Num(word.times_known) or 0,
		last = Num(word.last_reviewed_at),
	};
end

-- A supported question as a pack table; nil for any other question.
local function QuestionTable(raw)
	if type(raw) ~= "table" or not ACTIVITIES[raw.activity] then
		return nil;
	end
	if type(raw.question_id) ~= "string" or type(raw.prompt) ~= "string" or type(raw.correct_answer) ~= "string" then
		return nil;
	end
	return {
		id = raw.question_id, activity = raw.activity, prompt = raw.prompt,
		options = Strings(raw.options), answer = raw.correct_answer,
		accepted = Strings(raw.accepted_answers), explanation = OptStr(raw.explanation),
		hints = Strings(raw.hints), teaches = Strings(raw.teaches),
		tolerance = Num(raw.tolerance), unit = OptStr(raw.unit),
	};
end

-- A sort with 1-based buckets. An item whose bucket is out of range or that
-- has no text is dropped; a sort with fewer than two buckets, or left with
-- no item, is dropped whole.
local function SortTable(raw)
	if type(raw) ~= "table" then
		return nil;
	end
	local buckets = Strings(raw.buckets);
	if #buckets < 2 then
		return nil;
	end
	local items = {};
	local list = List(raw.items);
	for i = 1, #list do
		local item = list[i];
		local bucket = type(item) == "table" and Num(item.bucket) or nil;
		if bucket and bucket >= 0 and bucket < #buckets and bucket == math.floor(bucket) and Str(item.text) ~= "" then
			items[#items + 1] = { text = item.text, bucket = bucket + 1 };
		end
	end
	if #items == 0 then
		return nil;
	end
	return { title = OptStr(raw.title), buckets = buckets, items = items, why = OptStr(raw.why) };
end

-- The wrong word occurs exactly once among the sentence's words.
local function SpotIsUsable(raw)
	local wanted = ns.Text.Normalize(Str(raw.wrong));
	if wanted == "" then
		return false;
	end
	local hits = 0;
	local words = ns.Text.Words(Str(raw.sentence));
	for i = 1, #words do
		if ns.Text.Normalize(words[i]) == wanted then
			hits = hits + 1;
		end
	end
	return hits == 1;
end

-- The stored, undecayed mastery: mastery_stored, or mastery with the site's
-- time decay undone. At most two decimals.
local function Mastery(progress, exportedAt)
	local stored = Num(progress.mastery_stored);
	if not stored then
		local mastery = Num(progress.mastery) or 0;
		local last = Num(progress.last_studied_at);
		stored = mastery;
		if last then
			local days = (exportedAt - last) / DAY;
			if days > 3 then
				stored = math.min(100, mastery / math.max(0.4, 1 - 0.015 * (days - 3)));
			end
		end
	end
	return math.floor(stored * 100 + 0.5) / 100;
end

local function ProgressTable(progress, lessonSkipped, exportedAt)
	local fallback = progress.mastery_state ~= "untested" and progress.mastery_state ~= nil and 1 or 0;
	local skipped = progress.skipped;
	if type(skipped) ~= "boolean" then
		skipped = lessonSkipped == true;
	end
	return {
		seen = progress.seen == true, passed = progress.passed == true,
		passedAt = Num(progress.passed_at), bestPct = Num(progress.best_pct),
		mastery = Mastery(progress, exportedAt),
		streak = Num(progress.streak) or 0,
		tested = Num(progress.times_tested) or fallback,
		correct = Num(progress.times_correct) or fallback,
		last = Num(progress.last_studied_at),
		skipped = skipped,
	};
end

local function LessonTable(lesson, exportedAt, stats)
	local file = lesson.content;
	local out = {
		id = lesson.id, slug = Str(lesson.slug), title = Str(lesson.title),
		summary = OptStr(file.summary), focus = OptStr(file.focus),
		sections = Sections(Str(file.content), Str(lesson.title)),
		vocabulary = {}, quiz = {}, bites = {}, sorts = {}, spots = {}, builds = {},
	};

	local vocabulary = List(file.vocabulary);
	for i = 1, #vocabulary do
		local entry = vocabulary[i];
		if type(entry) == "table" then
			out.vocabulary[#out.vocabulary + 1] = {
				term = Str(entry.term), meaning = Str(entry.meaning),
				example = OptStr(entry.example), exampleMeaning = OptStr(entry.example_meaning),
			};
		end
	end
	stats.words = stats.words + #out.vocabulary;

	local quiz = List(file.quiz);
	for i = 1, #quiz do
		local question = QuestionTable(quiz[i]);
		if question then
			out.quiz[#out.quiz + 1] = question;
		else
			stats.skipped = stats.skipped + 1;
		end
	end
	stats.questions = stats.questions + #out.quiz;

	local sprint = List(file.sprint);
	local bites = List(sprint.bites);
	for i = 1, #bites do
		local bite = bites[i];
		if type(bite) == "table" then
			out.bites[#out.bites + 1] = {
				title = OptStr(bite.title), emoji = OptStr(bite.emoji), rule = OptStr(bite.rule),
				example = OptStr(bite.example), exampleMeaning = OptStr(bite.example_meaning),
			};
		end
	end
	local sorts = List(sprint.sorts);
	for i = 1, #sorts do
		local sort = SortTable(sorts[i]);
		if sort then
			out.sorts[#out.sorts + 1] = sort;
		end
	end
	local spots = List(sprint.spots);
	for i = 1, #spots do
		local spot = spots[i];
		if type(spot) == "table" and SpotIsUsable(spot) then
			out.spots[#out.spots + 1] = {
				sentence = Str(spot.sentence), wrong = Str(spot.wrong),
				fix = OptStr(spot.fix), why = OptStr(spot.why),
			};
		end
	end
	local builds = List(sprint.builds);
	for i = 1, #builds do
		local build = builds[i];
		if type(build) == "table" then
			out.builds[#out.builds + 1] = {
				text = Str(build.text), meaning = OptStr(build.meaning),
				distractors = Strings(build.distractors),
			};
		end
	end

	if type(lesson.progress) == "table" then
		out.progress = ProgressTable(lesson.progress, lesson.skipped, exportedAt);
	end
	return out;
end

local function CourseTable(export, lessonIdsByUnit)
	local c = export.course;
	local progress = List(export.progress);
	local rules, totals = List(progress.rules), List(progress.totals);
	local goal = List(totals.goal_today);

	local ack = {};
	for install, seq in pairs(List(export.sync)) do
		if type(install) == "string" and Num(seq) then
			ack[install] = seq;
		end
	end
	local words = {};
	local vocabulary = List(progress.vocabulary);
	for i = 1, #vocabulary do
		local word = WordTable(vocabulary[i]);
		if word then
			words[#words + 1] = word;
		end
	end

	return {
		format = 1,
		id = c.id, title = Str(c.title), subject = Str(c.subject),
		terms = Side(c.terms), meanings = Side(c.meanings),
		chars = Strings(c.chars),
		source = "site",
		version = Str(export.version),
		exportedAt = Num(export.exported_at) or 0,
		ack = ack,
		rules = { passPct = Num(rules.pass_pct) or 70, minAnswers = Num(rules.min_answers) or 3 },
		goal = { points = Num(goal.points) or 0, of = Num(goal.of) or 20, streakDays = Num(totals.streak_days) or 0 },
		resumeLesson = OptStr(progress.resume_lesson),
		units = lessonIdsByUnit,
		words = words,
	};
end

-- Every string of a pack as the skrongle-wow program writes it: a tab is a
-- space, and other control characters (but not a line break) are gone.
local function Tidy(value)
	if type(value) == "string" then
		if find(value, "[%z\1-\9\11-\31\127]") then
			value = gsub(gsub(value, "\t", " "), "[%z\1-\8\11-\31\127]", "");
		end
		return value;
	elseif type(value) == "table" then
		for key, inner in pairs(value) do
			local tidy = Tidy(inner);
			if tidy ~= inner then
				value[key] = tidy;
			end
		end
	end
	return value;
end

function Import.Convert(export)
	if type(export) ~= "table" or export.format ~= FORMAT or type(export.course) ~= "table" then
		return nil, L["This is not a course export from skrongle.com."];
	end
	local id = export.course.id;
	if type(id) ~= "string" or #id > 64 or not find(id, "^[a-z0-9%-]+$") then
		return nil, L["The export's course id cannot be used."];
	end
	if export.content_omitted == true then
		return nil, L["This export came in pieces and has no lesson content. Export the whole course and try again."];
	end

	local exportedAt = Num(export.exported_at) or 0;
	local stats = { id = id, title = Str(export.course.title), lessons = 0, questions = 0, skipped = 0, words = 0 };
	if stats.title == "" then
		stats.title = id;
	end
	local lessons, units = {}, {};
	local list = List(export.units);
	for u = 1, #list do
		local unit = list[u];
		if type(unit) == "table" then
			local ids = {};
			local unitLessons = List(unit.lessons);
			for i = 1, #unitLessons do
				local lesson = unitLessons[i];
				if type(lesson) == "table" and type(lesson.id) == "string" then
					if type(lesson.content) ~= "table" then
						return nil, L["This export came in pieces and has no lesson content. Export the whole course and try again."];
					end
					lessons[#lessons + 1] = LessonTable(lesson, exportedAt, stats);
					ids[#ids + 1] = lesson.id;
				end
			end
			units[#units + 1] = { title = Str(unit.title), lessons = ids };
		end
	end
	if #lessons == 0 then
		return nil, L["The export holds no lessons."];
	end
	stats.lessons = #lessons;
	return Tidy({ course = CourseTable(export, units), lessons = lessons }), stats;
end

-- Stored imports ---------------------------------------------------------------------------

-- ns.db.imports once the saved variable is loaded, else nil.
local function Store()
	local db = ns.db;
	if type(db) ~= "table" then
		return nil;
	end
	if type(db.imports) ~= "table" then
		db.imports = {};
	end
	return db.imports;
end

-- Cheap to compute and different for every export: its length and its first
-- bytes, which hold the time it was made.
local function Fingerprint(text)
	return ("%d:%s"):format(#text, sub(text, 1, 200));
end

local function Valid(entry)
	return type(entry) == "table" and type(entry.course) == "table" and type(entry.lessons) == "table";
end

function Import.FromText(text)
	local store = Store();
	if not store then
		return nil, L["Skrongle has not finished loading. Try again in a moment."];
	end
	if type(text) ~= "string" or not find(text, "%S") then
		return nil, L["There is nothing to import. Paste the text of the export first."];
	end
	local export, problem = ns.Json.Decode(text);
	if export == nil then
		ns.Debug.importProblem = problem;
		return nil, L["The text is not a complete export. Copy the whole file, from the first { to the last }, and try again."];
	end
	local pack, stats = Import.Convert(export);
	if not pack then
		return nil, stats;
	end
	local count = 0;
	for _ in pairs(store) do
		count = count + 1;
	end
	stats.replaced = store[stats.id] ~= nil;
	if not stats.replaced and count >= MAX_IMPORTS then
		return nil, L["Too many imported courses. Remove one with /skrongle import remove <id> first."];
	end
	store[stats.id] = {
		course = pack.course, lessons = pack.lessons,
		at = ns.Now(), fingerprint = Fingerprint(text),
	};
	return stats;
end

function Import.List()
	local out = {};
	for id, entry in pairs(Store() or {}) do
		if type(id) == "string" and Valid(entry) then
			out[#out + 1] = {
				id = id, title = type(entry.course.title) == "string" and entry.course.title or id,
				lessons = #entry.lessons, at = Num(entry.at),
			};
		end
	end
	table.sort(out, function(a, b) return a.id < b.id; end);
	return out;
end

function Import.Remove(id)
	local store = Store();
	if not store or type(id) ~= "string" or store[id] == nil then
		return false;
	end
	store[id] = nil;
	return true;
end

local function Register(entry)
	if not Skrongle.RegisterCourse(entry.course) then
		return false;
	end
	for i = 1, #entry.lessons do
		Skrongle.RegisterLesson(entry.course.id, entry.lessons[i]);
	end
	return true;
end

-- For a Lua file in another addon folder that depends on Skrongle:
--     Skrongle.ImportCourse([==[ ...the text of the export... ]==])
-- The text is read only when it is not the one already stored. Such a file
-- runs while the game starts, before the stored courses are registered, so
-- what it brings is in use in the same session.
function Skrongle.ImportCourse(text)
	local store = Store();
	if not store or type(text) ~= "string" then
		return false, L["Skrongle has not finished loading. Try again in a moment."];
	end
	local fingerprint = Fingerprint(text);
	for _, entry in pairs(store) do
		if type(entry) == "table" and entry.fingerprint == fingerprint then
			return true;
		end
	end
	local stats, problem = Import.FromText(text);
	if not stats then
		table.insert(ns.Course.problems, problem);
		return false, problem;
	end
	return true;
end

-- Stored courses are registered at login: after every other addon folder has
-- been read (one of them may have just handed over a newer export), and
-- before the handlers of the files loaded after this one rebuild progress.
ns.On("PLAYER_LOGIN", function()
	local store = Store();
	if not store then
		return;
	end
	local ids = {};
	for id, entry in pairs(store) do
		if type(id) == "string" and Valid(entry) then
			ids[#ids + 1] = id;
		end
	end
	table.sort(ids);
	for i = 1, #ids do
		pcall(Register, store[ids[i]]);
	end
end);
