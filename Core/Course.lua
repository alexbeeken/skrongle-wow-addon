-- Course.lua: receives courses and answers questions about them.
--
-- Course files (the Skrongle_Courses addon, the bundled demo and the bundled
-- courses under Courses/) call Skrongle.RegisterCourse and
-- Skrongle.RegisterLesson. A course from the site (a course pack or an import)
-- with the id of a bundled one replaces it: the player's own copy, with their
-- progress and their sync, is the one in use. The bundled files load first,
-- so the replacement always arrives second. Those files may have
-- been written by a stranger, so nothing they pass is trusted: every value is
-- type-checked, copied into a new table and capped in size, and every
-- displayable string goes through ns.Text.Sanitize exactly once, here. Text
-- read from ns.Course is therefore safe to hand to SetText as it is, and no
-- other code may sanitise it again.
--
-- A lesson is stored as a small header at registration. Its big lists are
-- cleaned the first time the lesson is used (Prepare), which keeps login fast.

local addonName, ns = ...

local L = ns.L;

local Text = ns.Text;

local Course = {};
ns.Course = Course;

-- Human-readable lines about course files that could not be used.
Course.problems = {};

local MAX_LESSONS = 1000;
local MAX_UNITS = 500;
local MAX_WORDS = 20000;
local MAX_COURSE_ID = 64;
local MAX_LESSON_ID = 96;
local MAX_QUESTION_ID = 128;
local MAX_PLACEMENT = 200;       -- written questions of a placement test
local SCRIPT_SCAN_WORDS = 50;   -- vocabulary entries read to find a course's scripts

local courses = {};        -- id -> course
local order = {};          -- course ids in registration order
local unitTitles = {};     -- course id -> { lesson id -> title of the first unit listing it }
local questionIndex = {};  -- course id -> { questions = {}, lessons = {}, upTo = n }
local overLimit = {};      -- course id -> true once the too-many-lessons problem is reported
local scriptScans = {};     -- course id -> vocabulary entries looked at for course.scripts
local vocabularyIndex = setmetatable({}, { __mode = "k" });   -- prepared lesson -> { term -> entry }

local ACTIVITIES = {
	["choice.pick.text"] = true,
	["claim.pick.text"] = true,
	["text-answer.type.text"] = true,
	["quantity.type.text"] = true,
};

local LIST_NAMES = { "sections", "vocabulary", "quiz", "bites", "sorts", "spots", "builds" };

-- Small checks -------------------------------------------------------------------------

local function Problem(text)
	table.insert(Course.problems, text);
	return text;
end

local function Clean(value, maxBytes)
	return Text.Sanitize(value, maxBytes);
end

local function IsBlank(s)
	return not s:find("%S");
end

-- A sanitised string, or nil when there is nothing in it.
local function Optional(value, maxBytes)
	local s = Clean(value, maxBytes);
	if IsBlank(s) then
		return nil;
	end
	return s;
end

-- A finite number, or nil.
local function Num(value)
	if type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge then
		return value;
	end
	return nil;
end

local function Bool(value)
	if type(value) == "boolean" then
		return value;
	end
	return nil;
end

-- Ids are keys, never displayed, so they are not sanitised; they only have to
-- be short strings without control characters.
local function IsId(value, maxBytes)
	return type(value) == "string" and #value >= 1 and #value <= maxBytes and not value:find("[%z\1-\31\127]");
end

-- An untrusted value made safe for a problem line.
local function Shown(value, maxBytes)
	if type(value) ~= "string" then
		return "?";
	end
	return Clean(value, maxBytes);
end

local function IntText(value)
	local n = Num(value);
	if not n or n > 1e9 or n < -1e9 then
		return "?";
	end
	return ("%d"):format(math.floor(n));
end

-- Number of entries at the front of an array, counting no further than limit + 1.
local function Count(list, limit)
	if type(list) ~= "table" then
		return 0;
	end
	local n = 0;
	while n <= limit and list[n + 1] ~= nil do
		n = n + 1;
	end
	return n;
end

-- Up to maxCount sanitised strings from list. Entries that are not strings
-- or hold nothing are left out.
local function Strings(list, maxCount, maxBytes)
	local out = {};
	if type(list) ~= "table" then
		return out;
	end
	local i = 1;
	while list[i] ~= nil and #out < maxCount do
		if type(list[i]) == "string" then
			local s = Clean(list[i], maxBytes);
			if not IsBlank(s) then
				out[#out + 1] = s;
			end
		end
		i = i + 1;
	end
	return out;
end

-- Registering a course -----------------------------------------------------------------

local function Label(value)
	if type(value) ~= "table" then
		return { label = "", lang = "" };
	end
	return { label = Clean(value.label, 60), lang = Clean(value.lang, 16) };
end

local function CopyUnits(list, titles)
	local units = {};
	if type(list) ~= "table" then
		return units;
	end
	local listed = 0;
	local i = 1;
	while list[i] ~= nil and #units < MAX_UNITS do
		local raw = list[i];
		if type(raw) == "table" then
			local unit = { title = Clean(raw.title, 120), lessons = {} };
			if type(raw.lessons) == "table" then
				local j = 1;
				while raw.lessons[j] ~= nil and listed < MAX_LESSONS do
					local lessonId = raw.lessons[j];
					if IsId(lessonId, MAX_LESSON_ID) then
						unit.lessons[#unit.lessons + 1] = lessonId;
						listed = listed + 1;
						if titles[lessonId] == nil then
							titles[lessonId] = unit.title;
						end
					end
					j = j + 1;
				end
			end
			units[#units + 1] = unit;
		end
		i = i + 1;
	end
	return units;
end

-- The placement test of a course with levels (the site's placement.json), or
-- nil: { perUnit = 0..10, questions = { { unit = <unit title>, prompt, options, answer }, ... } }.
-- A written question is kept only when it is about a unit of the course, has
-- two to six different options and its answer is one of them.
local function CopyPlacement(raw, units)
	if type(raw) ~= "table" then
		return nil;
	end
	local known = {};
	for i = 1, #units do
		known[units[i].title] = true;
	end
	local placement = { perUnit = math.max(0, math.min(10, math.floor(Num(raw.perUnit) or 0))), questions = {} };
	local list = type(raw.questions) == "table" and raw.questions or {};
	local i = 1;
	while list[i] ~= nil and #placement.questions < MAX_PLACEMENT do
		local q = list[i];
		if type(q) == "table" then
			local unit, prompt, answer = Clean(q.unit, 120), Clean(q.prompt, 400), Clean(q.answer, 200);
			local options, seen, hasAnswer = {}, {}, false;
			local j = 1;
			while type(q.options) == "table" and q.options[j] ~= nil and #options < 6 do
				local option = Clean(q.options[j], 200);
				if option ~= "" and not seen[option] then
					seen[option] = true;
					options[#options + 1] = option;
					hasAnswer = hasAnswer or option == answer;
				end
				j = j + 1;
			end
			if known[unit] and prompt ~= "" and #options >= 2 and hasAnswer then
				placement.questions[#placement.questions + 1] = { unit = unit, prompt = prompt, options = options, answer = answer };
			end
		end
		i = i + 1;
	end
	if placement.perUnit == 0 and #placement.questions == 0 then
		return nil;
	end
	return placement;
end

local function CopyWords(list)
	local words = {};
	if type(list) ~= "table" then
		return words;
	end
	local i = 1;
	while list[i] ~= nil and #words < MAX_WORDS do
		local raw = list[i];
		if type(raw) == "table" and IsId(raw.lesson, MAX_LESSON_ID) and type(raw.term) == "string" then
			local term = Clean(raw.term, 80);
			if not IsBlank(term) then
				words[#words + 1] = {
					lesson = raw.lesson, term = term,
					learnedAt = Num(raw.learnedAt), dueAt = Num(raw.dueAt), gap = Num(raw.gap),
					seen = Num(raw.seen), known = Num(raw.known), last = Num(raw.last),
				};
			end
		end
		i = i + 1;
	end
	return words;
end

local function AddCourse(def)
	if type(def) ~= "table" then
		return false, Problem(L["A course file is malformed."]);
	end
	if def.format ~= 1 then
		if Num(def.format) == nil then
			return false, Problem(L["A course file is malformed."]);
		end
		return false, Problem((L["The course \"%s\" needs a newer version of Skrongle (format %s)."]):format(
			Shown(def.id, MAX_COURSE_ID), IntText(def.format)));
	end
	local id = def.id;
	if type(id) ~= "string" or #id > MAX_COURSE_ID or not id:find("^[a-z0-9%-]+$") then
		return false, Problem(L["A course has an invalid id."]);
	end
	local replaces = courses[id] ~= nil and courses[id].source == "bundled" and def.source == "site";
	if courses[id] and not replaces then
		return false, Problem((L["The course \"%s\" is installed twice. The second copy was ignored."]):format(id));
	end

	-- A new table: nothing of def is kept.
	local course = { id = id };
	course.title = Optional(def.title, 120) or id;
	-- The writing systems of the title and, as lessons arrive, of the first 50
	-- vocabulary entries (AddLesson). The panel warns about the ones the game
	-- cannot display.
	course.scripts = Text.Scripts(def.title);
	course.subject = Optional(def.subject, 120) or course.title;
	course.terms = Label(def.terms);
	course.meanings = Label(def.meanings);
	course.chars = Strings(def.chars, 24, 8);
	if #course.chars == 0 then
		-- The export lists none: the ones its two languages are written with.
		course.chars = Text.LanguageChars(course.terms.lang, course.meanings.lang);
	end
	course.source = def.source == "site" and "site" or "bundled";
	course.version = Optional(def.version, 32);
	course.exportedAt = Num(def.exportedAt);

	course.ack = {};
	if type(def.ack) == "table" then
		for install, seq in pairs(def.ack) do
			if type(install) == "string" and Num(seq) then
				course.ack[install] = seq;
			end
		end
	end

	local rules = type(def.rules) == "table" and def.rules or {};
	course.rules = { passPct = Num(rules.passPct) or 70, minAnswers = Num(rules.minAnswers) or 3 };
	local goal = type(def.goal) == "table" and def.goal or {};
	course.goal = { points = Num(goal.points) or 0, of = Num(goal.of) or 20, streakDays = Num(goal.streakDays) or 0 };
	course.resumeLesson = IsId(def.resumeLesson, MAX_LESSON_ID) and def.resumeLesson or nil;

	local titles = {};
	course.units = CopyUnits(def.units, titles);
	-- Its units are levels (A1, A2, ...), not chapters that build on each
	-- other: a learner may start at a later one (UI/Start.lua).
	course.levels = Bool(def.levels);
	course.placement = CopyPlacement(def.placement, course.units);
	course.words = CopyWords(def.words);
	course.lessons = {};
	course.lessonOrder = {};

	courses[id] = course;
	if replaces then
		-- The bundled copy and its lessons go; the course keeps its place in the list.
		overLimit[id] = nil;
		ns.Debug.loadMs[id] = nil;
	else
		order[#order + 1] = id;
	end
	unitTitles[id] = titles;
	questionIndex[id] = { questions = {}, lessons = {}, upTo = 0 };
	scriptScans[id] = 0;
	return true;
end

-- Adds the time since `started` (a ns.Stopwatch reading) to what loading the
-- course has cost so far, for "/skrongle debug". Only for a course that exists:
-- the id is then a checked one, and a broken file cannot grow the table.
local function Timed(courseId, started)
	local stopped = started and ns.Stopwatch();
	if stopped and courseId ~= nil and courses[courseId] then
		local loadMs = ns.Debug.loadMs;
		loadMs[courseId] = (loadMs[courseId] or 0) + (stopped - started);
	end
end

-- Returns true, or false and the reason. Never raises.
function Skrongle.RegisterCourse(def)
	local started = ns.Stopwatch();
	local ok, result, reason = pcall(AddCourse, def);
	if not ok then
		return false, Problem(L["A course file is malformed."]);
	end
	if result == true then
		Timed(def.id, started);
	end
	return result, reason;
end

-- Registering a lesson -----------------------------------------------------------------

local function CopyProgress(raw)
	local progress = {};
	if type(raw) ~= "table" then
		return progress;
	end
	progress.seen = Bool(raw.seen);
	progress.passed = Bool(raw.passed);
	progress.skipped = Bool(raw.skipped);
	progress.passedAt = Num(raw.passedAt);
	progress.bestPct = Num(raw.bestPct);
	progress.mastery = Num(raw.mastery);
	progress.streak = Num(raw.streak);
	progress.tested = Num(raw.tested);
	progress.correct = Num(raw.correct);
	progress.last = Num(raw.last);
	return progress;
end

-- Adds the scripts of the lesson's vocabulary to course.scripts until 50
-- entries of the course have been looked at. Reads the raw, untrusted list:
-- nothing of it is kept.
local function ScanScripts(course, vocabulary)
	local scanned = scriptScans[course.id] or 0;
	if scanned >= SCRIPT_SCAN_WORDS or type(vocabulary) ~= "table" then
		return;
	end
	local i = 1;
	while scanned < SCRIPT_SCAN_WORDS do
		local entry = rawget(vocabulary, i);
		if entry == nil then
			break;
		end
		if type(entry) == "table" then
			Text.Scripts(rawget(entry, "term"), course.scripts);
			Text.Scripts(rawget(entry, "meaning"), course.scripts);
		end
		scanned = scanned + 1;
		i = i + 1;
	end
	scriptScans[course.id] = scanned;
end

local function AddLesson(courseId, def)
	local course = type(courseId) == "string" and courses[courseId] or nil;
	if not course then
		return false, Problem((L["A lesson was found for a course that is not installed (\"%s\")."]):format(
			Shown(courseId, MAX_COURSE_ID)));
	end
	if type(def) ~= "table" or not IsId(def.id, MAX_LESSON_ID) then
		return false, Problem((L["The course \"%s\" has a lesson with no id."]):format(courseId));
	end
	local id = def.id;
	if course.lessons[id] then
		return false, Problem((L["The lesson \"%s\" appears twice in \"%s\"."]):format(Shown(id, MAX_LESSON_ID), courseId));
	end
	if #course.lessonOrder >= MAX_LESSONS then
		local reason = (L["The course \"%s\" has more than 1,000 lessons. The extra lessons were ignored."]):format(courseId);
		if not overLimit[courseId] then
			overLimit[courseId] = true;
			Problem(reason);
		end
		return false, reason;
	end

	-- The header. The big lists stay in _raw until the lesson is first used.
	course.lessons[id] = {
		id = id,
		slug = Clean(def.slug, MAX_LESSON_ID),
		title = Optional(def.title, 120) or Clean(id, MAX_LESSON_ID),
		summary = Clean(def.summary, 300),
		focus = Clean(def.focus, 300),
		progress = CopyProgress(def.progress),
		dropped = 0,
		_raw = def,
	};
	course.lessonOrder[#course.lessonOrder + 1] = id;
	ScanScripts(course, def.vocabulary);
	return true;
end

-- Returns true, or false and the reason. Never raises.
function Skrongle.RegisterLesson(courseId, def)
	local started = ns.Stopwatch();
	local ok, result, reason = pcall(AddLesson, courseId, def);
	if not ok then
		return false, Problem(L["A course file is malformed."]);
	end
	if result == true then
		Timed(courseId, started);
	end
	return result, reason;
end

-- Preparing a lesson -------------------------------------------------------------------
-- Each Make* function returns the cleaned entry, or nil to drop it.

local function MakeSection(raw)
	local section = { title = Clean(raw.title, 120), text = Clean(raw.text, 4000) };
	if IsBlank(section.title) and IsBlank(section.text) then
		return nil;
	end
	return section;
end

local function MakeWord(raw, seen)
	local entry = { term = Clean(raw.term, 80), meaning = Clean(raw.meaning, 200) };
	if IsBlank(entry.term) or IsBlank(entry.meaning) or seen[entry.term] then
		return nil;
	end
	entry.example = Optional(raw.example, 300);
	entry.exampleMeaning = Optional(raw.exampleMeaning, 300);
	seen[entry.term] = true;
	return entry;
end

local function MakeQuestion(raw, seen)
	-- Unknown activities are skipped without a problem line.
	if not IsId(raw.id, MAX_QUESTION_ID) or seen[raw.id] or type(raw.activity) ~= "string" or not ACTIVITIES[raw.activity] then
		return nil;
	end
	local question = {
		id = raw.id, activity = raw.activity,
		prompt = Clean(raw.prompt, 400), answer = Clean(raw.answer, 200),
		options = Strings(raw.options, 8, 200),
	};
	if IsBlank(question.prompt) or IsBlank(question.answer) then
		return nil;
	end
	if question.activity == "choice.pick.text" then
		if #question.options < 2 then
			return nil;
		end
		local wanted, found = Text.Normalize(question.answer), false;
		for i = 1, #question.options do
			if Text.Normalize(question.options[i]) == wanted then
				found = true;
				break;
			end
		end
		if not found then
			return nil;
		end
	elseif question.activity == "claim.pick.text" then
		local answer = Text.Normalize(question.answer);
		if answer ~= "true" and answer ~= "false" then
			return nil;
		end
		question.answer = answer;
		question.options = { "true", "false" };
	end
	question.accepted = Strings(raw.accepted, 20, 200);
	question.explanation = Clean(raw.explanation, 600);
	question.hints = Strings(raw.hints, 5, 300);
	question.teaches = Strings(raw.teaches, 20, 80);
	question.tolerance = Num(raw.tolerance);
	question.unit = Optional(raw.unit, 30);
	seen[question.id] = true;
	return question;
end

local function MakeBite(raw)
	local bite = {
		title = Clean(raw.title, 120), emoji = Clean(raw.emoji, 16), rule = Clean(raw.rule, 400),
		example = Clean(raw.example, 300), exampleMeaning = Clean(raw.exampleMeaning, 300),
	};
	if IsBlank(bite.rule) then
		return nil;
	end
	return bite;
end

-- The whole sort is dropped if any rule fails.
local function MakeSort(raw)
	local bucketCount = Count(raw.buckets, 4);
	local buckets = Strings(raw.buckets, 4, 60);
	if bucketCount < 2 or bucketCount > 4 or #buckets ~= bucketCount then
		return nil;
	end
	local itemCount = Count(raw.items, 10);
	if itemCount < 3 or itemCount > 10 then
		return nil;
	end
	local items = {};
	for i = 1, itemCount do
		local rawItem = raw.items[i];
		if type(rawItem) ~= "table" then
			return nil;
		end
		local text, bucket = Clean(rawItem.text, 200), Num(rawItem.bucket);
		if IsBlank(text) or not bucket or bucket ~= math.floor(bucket) or bucket < 1 or bucket > bucketCount then
			return nil;
		end
		items[i] = { text = text, bucket = bucket };
	end
	return { title = Clean(raw.title, 120), why = Clean(raw.why, 400), buckets = buckets, items = items };
end

-- Kept only when the wrong word is exactly one of the sentence's words.
local function MakeSpot(raw)
	local spot = {
		sentence = Clean(raw.sentence, 300), wrong = Clean(raw.wrong, 80),
		fix = Clean(raw.fix, 80), why = Clean(raw.why, 400),
	};
	local wanted = Text.Normalize(spot.wrong);
	if wanted == "" or IsBlank(spot.fix) then
		return nil;
	end
	local hits = 0;
	local words = Text.Words(spot.sentence);
	for i = 1, #words do
		if Text.Normalize(words[i]) == wanted then
			hits = hits + 1;
		end
	end
	if hits ~= 1 then
		return nil;
	end
	return spot;
end

local function MakeBuild(raw)
	local build = { text = Clean(raw.text, 300), meaning = Clean(raw.meaning, 300) };
	local wordCount = #Text.Words(build.text);
	if wordCount < 2 or wordCount > 12 then
		return nil;
	end
	build.distractors = Strings(raw.distractors, 6, 60);
	return build;
end

-- Cleans one list of a lesson. Entries that fail their rules, and entries
-- past maxCount, are counted in lesson.dropped.
local function Collect(lesson, list, maxCount, Make)
	local out = {};
	if type(list) ~= "table" then
		return out;
	end
	local seen = {};
	local i = 1;
	while list[i] ~= nil do
		local made = nil;
		if #out < maxCount and type(list[i]) == "table" then
			made = Make(list[i], seen);
		end
		if made then
			out[#out + 1] = made;
		else
			lesson.dropped = lesson.dropped + 1;
		end
		i = i + 1;
	end
	return out;
end

local function Fill(lesson, raw)
	lesson.sections = Collect(lesson, raw.sections, 12, MakeSection);
	lesson.vocabulary = Collect(lesson, raw.vocabulary, 200, MakeWord);
	lesson.quiz = Collect(lesson, raw.quiz, 60, MakeQuestion);
	lesson.bites = Collect(lesson, raw.bites, 6, MakeBite);
	lesson.sorts = Collect(lesson, raw.sorts, 4, MakeSort);
	lesson.spots = Collect(lesson, raw.spots, 6, MakeSpot);
	lesson.builds = Collect(lesson, raw.builds, 6, MakeBuild);
end

-- Idempotent. A lesson whose data cannot be read ends up with empty lists.
local function Prepare(courseId, lesson)
	local raw = lesson._raw;
	if raw == nil then
		return lesson;
	end
	lesson._raw = nil;
	lesson.dropped = 0;
	local started = ns.Stopwatch();
	if not pcall(Fill, lesson, raw) then
		for i = 1, #LIST_NAMES do
			lesson[LIST_NAMES[i]] = {};
		end
		Problem((L["The lesson \"%s\" in \"%s\" could not be read."]):format(Shown(lesson.id, MAX_LESSON_ID),
			Shown(courseId, MAX_COURSE_ID)));
	end
	-- The slowest clean-up of one lesson: it happens in one go, in one frame.
	local stopped = started and ns.Stopwatch();
	if stopped and stopped - started > ns.Debug.prepareMaxMs then
		ns.Debug.prepareMaxMs = stopped - started;
	end
	return lesson;
end

-- Lookups ------------------------------------------------------------------------------

function Course.Get(courseId)
	if courseId == nil then
		return nil;
	end
	return courses[courseId];
end

-- Courses in registration order.
function Course.List()
	local list = {};
	for i = 1, #order do
		list[i] = courses[order[i]];
	end
	return list;
end

-- The course the player chose; failing that the demo; failing that the first one.
function Course.Active()
	local settings = ns.db and ns.db.settings;
	local wanted = type(settings) == "table" and settings.activeCourse or nil;
	return Course.Get(wanted) or courses.demo or Course.Get(order[1]);
end

function Course.SetActive(courseId)
	local settings = ns.db and ns.db.settings;
	if type(settings) ~= "table" or not Course.Get(courseId) then
		return false;
	end
	settings.activeCourse = courseId;
	return true;
end

-- Lesson headers in learning order: the lessons the units list, then the
-- rest in registration order. Does not prepare them.
function Course.Lessons(courseId)
	local list = {};
	local course = Course.Get(courseId);
	if not course then
		return list;
	end
	local used = {};
	local function Add(lessonId)
		if course.lessons[lessonId] and not used[lessonId] then
			used[lessonId] = true;
			list[#list + 1] = course.lessons[lessonId];
		end
	end
	for i = 1, #course.units do
		local ids = course.units[i].lessons;
		for j = 1, #ids do
			Add(ids[j]);
		end
	end
	for i = 1, #course.lessonOrder do
		Add(course.lessonOrder[i]);
	end
	return list;
end

-- The prepared lesson, or nil.
function Course.Lesson(courseId, lessonId)
	local course = Course.Get(courseId);
	local lesson = course and lessonId ~= nil and course.lessons[lessonId] or nil;
	if not lesson then
		return nil;
	end
	return Prepare(courseId, lesson);
end

-- Returns question, lesson; or nil. Lessons are prepared one by one, only as
-- far as needed to find the id, and what was found is remembered.
function Course.Question(courseId, questionId)
	local course = Course.Get(courseId);
	if not course or type(questionId) ~= "string" then
		return nil;
	end
	local index = questionIndex[courseId];
	while index.questions[questionId] == nil and index.upTo < #course.lessonOrder do
		index.upTo = index.upTo + 1;
		local lesson = Prepare(courseId, course.lessons[course.lessonOrder[index.upTo]]);
		for i = 1, #lesson.quiz do
			local question = lesson.quiz[i];
			if index.questions[question.id] == nil then
				index.questions[question.id] = question;
				index.lessons[question.id] = lesson;
			end
		end
	end
	if index.questions[questionId] == nil then
		return nil;
	end
	return index.questions[questionId], index.lessons[questionId];
end

-- The vocabulary entry of a lesson with that term, or nil.
function Course.Word(courseId, lessonId, term)
	local lesson = Course.Lesson(courseId, lessonId);
	if not lesson or term == nil then
		return nil;
	end
	local byTerm = vocabularyIndex[lesson];
	if not byTerm then
		byTerm = {};
		for i = 1, #lesson.vocabulary do
			byTerm[lesson.vocabulary[i].term] = lesson.vocabulary[i];
		end
		vocabularyIndex[lesson] = byTerm;
	end
	return byTerm[term];
end

-- The title of the unit that lists the lesson, or "".
function Course.UnitOf(courseId, lessonId)
	local titles = courseId ~= nil and unitTitles[courseId] or nil;
	return titles and lessonId ~= nil and titles[lessonId] or "";
end

-- Reporting ----------------------------------------------------------------------------

ns.On("PLAYER_LOGIN", function()
	local problems = Course.problems;
	for i = 1, math.min(#problems, 3) do
		ns.Print(problems[i]);
	end
	if #problems > 3 then
		ns.Print((L["…and %d more."]):format(#problems - 3));
	end
end);
