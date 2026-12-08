-- Progress.lua: what the learner has done, by the same rules skrongle.com uses.
--
-- Which lessons are seen and passed, how fresh each lesson is (mastery, which
-- fades with time), which words are collected and when they are due, and the
-- daily goal with its streak. Between syncs the addon and the site must agree,
-- so every formula here is the site's (spec #31, section 7; the site's
-- mastery.rs, progress.rs, vocab.rs, earnings.rs).
--
-- All state lives in ns.db.courses[courseId]. This file is pure: the time
-- always comes in as `now` (unix seconds; ns.Now() only when it is nil) and
-- days are cut with ns.DayStart. Nothing here raises on a missing course,
-- lesson or word.

local addonName, ns = ...

local Progress = {};
ns.Progress = Progress;

local DAY = 86400;
local SEP = "\031";                      -- between lesson id and term in a word key
local LADDER = { 1, 3, 7, 16, 35, 75, 150 };   -- days until a word is due again
local RECENT_KEPT = 2 * DAY;

local MASTERED_AT = 80;
local WEAK_BELOW = 50;
local DECAY_GRACE_DAYS = 3;
local DECAY_PER_DAY = 0.015;
local DECAY_FLOOR = 0.4;

local DEFAULT_GOAL = 20;

-- Effort points for the daily goal.
Progress.POINTS = { quiz = 1.0, game = 0.6, word = 0.3, card = 0.3 };

-- Small helpers ------------------------------------------------------------------------

local function Num(value, fallback)
	if type(value) == "number" and value == value then
		return value;
	end
	return fallback;
end

local function At(now)
	return Num(now) or ns.Now();
end

local function Courses()
	local db = ns.db;
	if type(db) ~= "table" then
		return nil;
	end
	if type(db.courses) ~= "table" then
		db.courses = {};
	end
	return db.courses;
end

-- The state of a course without creating it.
local function Peek(courseId)
	local all = Courses();
	local state = all and courseId ~= nil and all[courseId] or nil;
	if type(state) ~= "table" then
		return nil;
	end
	return state;
end

-- The lesson record without creating it.
local function PeekLesson(courseId, lessonId)
	local state = Peek(courseId);
	local rec = state and lessonId ~= nil and type(state.lessons) == "table" and state.lessons[lessonId] or nil;
	if type(rec) ~= "table" then
		return nil;
	end
	return rec;
end

-- The header of a lesson (no preparing), or nil.
local function Header(courseId, lessonId)
	local course = ns.Course.Get(courseId);
	if not course or lessonId == nil then
		return nil;
	end
	return course.lessons[lessonId];
end

local function Rules(courseId)
	local course = ns.Course.Get(courseId);
	local rules = course and course.rules or nil;
	return Num(rules and rules.passPct, 70), Num(rules and rules.minAnswers, 3);
end

-- State access -------------------------------------------------------------------------

-- The state table of a course, made on first use. nil before the saved
-- variable is loaded or without a usable id.
function Progress.Course(courseId)
	local all = Courses();
	if not all or type(courseId) ~= "string" then
		return nil;
	end
	local state = all[courseId];
	if type(state) ~= "table" then
		state = {};
		all[courseId] = state;
	end
	-- Saved data may have been edited by hand: every part must be a table.
	if type(state.lessons) ~= "table" then state.lessons = {}; end
	if type(state.words) ~= "table" then state.words = {}; end
	if type(state.recent) ~= "table" then state.recent = {}; end
	if type(state.goal) ~= "table" then state.goal = {}; end
	local goal = state.goal;
	goal.day = Num(goal.day, 0);
	goal.points = Num(goal.points, 0);
	goal.streak = Num(goal.streak, 0);
	return state;
end

-- Exercises answered right often enough -------------------------------------------------
-- state.right[item key] counts the right answers to one exercise, on this
-- computer. At RIGHT_MAX the exercise is retired: ns.Picker does not offer it
-- again at NPCs or in reviews. A lesson still shows its own exercises. The
-- counts go only when the progress of the course is erased.

Progress.RIGHT_MAX = 3;

-- One more right answer to the exercise with this key. Returns the new count.
function Progress.CountRight(courseId, key)
	local state = type(key) == "string" and Progress.Course(courseId) or nil;
	if not state then
		return 0;
	end
	if type(state.right) ~= "table" then state.right = {}; end
	local count = Num(state.right[key], 0) + 1;
	state.right[key] = count;
	return count;
end

-- Read-only: creates nothing.
function Progress.RightCount(courseId, key)
	local state = Peek(courseId);
	local right = state and type(state.right) == "table" and state.right or nil;
	return right and key ~= nil and Num(right[key], 0) or 0;
end

function Progress.IsRetired(courseId, key)
	return Progress.RightCount(courseId, key) >= Progress.RIGHT_MAX;
end

-- The record of a lesson, made on first use.
function Progress.Lesson(courseId, lessonId)
	local state = type(lessonId) == "string" and Progress.Course(courseId) or nil;
	if not state then
		return nil;
	end
	local rec = state.lessons[lessonId];
	if type(rec) ~= "table" then
		rec = { seen = false, passed = false, mastery = 0, streak = 0, tested = 0, correct = 0 };
		state.lessons[lessonId] = rec;
	end
	return rec;
end

function Progress.WordKey(lessonId, term)
	return lessonId .. SEP .. term;
end

-- The record of a collected word, or nil. Does not create.
function Progress.Word(courseId, lessonId, term)
	local state = Peek(courseId);
	if not state or type(state.words) ~= "table" or type(lessonId) ~= "string" or type(term) ~= "string" then
		return nil;
	end
	local rec = state.words[Progress.WordKey(lessonId, term)];
	if type(rec) ~= "table" then
		return nil;
	end
	return rec;
end

-- The number of the local day that holds t.
function Progress.DayNumber(t)
	return math.floor(ns.DayStart(At(t)) / DAY);
end

-- Mastery ------------------------------------------------------------------------------

-- The score after fading: nothing for 3 days, then 1.5 % of the stored score
-- a day, never below 40 % of it.
function Progress.Effective(mastery, last, now)
	local score = Num(mastery, 0);
	last = Num(last);
	if last == nil then
		return score;
	end
	local days = math.max(0, At(now) - last) / DAY;
	if days <= DECAY_GRACE_DAYS then
		return score;
	end
	return score * math.max(DECAY_FLOOR, 1 - DECAY_PER_DAY * (days - DECAY_GRACE_DAYS));
end

-- Effective mastery of a lesson; 0 without a record. Does not create one.
function Progress.Mastery(courseId, lessonId, now)
	local rec = PeekLesson(courseId, lessonId);
	if not rec then
		return 0;
	end
	return Progress.Effective(rec.mastery, rec.last, now);
end

-- Where the learner starts ---------------------------------------------------------------
-- A learner who knows the beginning of a course may start further in, as on
-- skrongle.com (its "starting level"). The lessons before the starting lesson
-- are SKIPPED: nothing is passed and no score is given, they are only left
-- out of what is taught next, of reviews and of the totals. A skipped lesson
-- the learner studies anyway (sees it, or answers in it) is theirs from then
-- on, like any other lesson. Moving the start changes nothing else: passes,
-- mastery, words and the streak stay as they are, and moving it back brings
-- the skipped lessons back as new.
--
-- For a course from the site the starting level is the site's: its pack marks
-- the skipped lessons, and the game does not change it. For a built-in course
-- it is state.start, the id of the first lesson that is not skipped (nil: the
-- beginning).

-- courseId -> { course = <course table>, count = n, at = { [lessonId] = place in learning order } }.
-- Asked for every lesson of a course at a time, so the order is worked out
-- once and again only when the course has changed (lessons still arriving, or
-- the site's copy taking the place of the built-in one).
local positions = {};

local function Positions(courseId)
	local course = ns.Course.Get(courseId);
	local cached = positions[courseId];
	if cached and cached.course == course and cached.count == #course.lessonOrder then
		return cached.at;
	end
	local at = {};
	local headers = ns.Course.Lessons(courseId);
	for i = 1, #headers do
		at[headers[i].id] = i;
	end
	positions[courseId] = { course = course, count = #course.lessonOrder, at = at };
	return at;
end

-- True when the starting lesson of the course is chosen in the game.
function Progress.CanSetStart(courseId)
	local course = ns.Course.Get(courseId);
	return course ~= nil and course.source ~= "site";
end

-- The id of the lesson the learner starts at, or nil for the beginning (and
-- for a course whose start is not chosen here).
function Progress.Start(courseId)
	if not Progress.CanSetStart(courseId) then
		return nil;
	end
	local state = Peek(courseId);
	local start = state and state.start or nil;
	if type(start) ~= "string" or not Header(courseId, start) then
		return nil;
	end
	local headers = ns.Course.Lessons(courseId);
	if headers[1] and headers[1].id == start then
		return nil;
	end
	return start;
end

-- Starts the course at that lesson; nil, or its first lesson, for the
-- beginning. False when the start of this course is not chosen here or the
-- lesson is unknown.
function Progress.SetStart(courseId, lessonId)
	if not Progress.CanSetStart(courseId) or (lessonId ~= nil and not Header(courseId, lessonId)) then
		return false;
	end
	local headers = ns.Course.Lessons(courseId);
	if lessonId ~= nil and headers[1] and headers[1].id == lessonId then
		lessonId = nil;
	end
	if lessonId == nil and not Peek(courseId) then
		return true;
	end
	local state = Progress.Course(courseId);
	if not state then
		return false;
	end
	state.start = lessonId;
	return true;
end

-- The lesson is before the start and the learner has not studied it here
-- (seen it or answered in it).
function Progress.IsSkipped(courseId, lessonId)
	local header = Header(courseId, lessonId);
	if not header then
		return false;
	end
	local below;
	if Progress.CanSetStart(courseId) then
		local start = Progress.Start(courseId);
		if start == nil then
			return false;
		end
		local at = Positions(courseId);
		below = (at[lessonId] or 0) < (at[start] or 0);
	else
		below = type(header.progress) == "table" and header.progress.skipped == true;
	end
	if not below then
		return false;
	end
	local rec = PeekLesson(courseId, lessonId);
	if rec and (rec.seen or Num(rec.tested, 0) > 0) then
		return false;
	end
	return true;
end

-- "skipped", "untested", "mastered", "needs-practice" or "in-progress".
function Progress.MasteryState(courseId, lessonId, now)
	if Progress.IsSkipped(courseId, lessonId) then
		return "skipped";
	end
	local rec = PeekLesson(courseId, lessonId);
	local tested = rec and Num(rec.tested, 0) or 0;
	if tested == 0 then
		return "untested";
	end
	local stored = Num(rec.mastery, 0);
	local effective = Progress.Effective(stored, rec.last, now);
	if effective >= MASTERED_AT then
		return "mastered";
	end
	-- A low score from a few answers, all right, is a start and not a
	-- weakness: only a miss or fading makes it weak.
	if effective < WEAK_BELOW and (Num(rec.correct, 0) < tested or effective < stored) then
		return "needs-practice";
	end
	return "in-progress";
end

-- Lessons ------------------------------------------------------------------------------

-- What a run is worth: counted (enough answers to count), pct.
local function RunScore(courseId, lessonId, answered, correct)
	local lesson = ns.Course.Lesson(courseId, lessonId);
	answered = Num(answered, 0);
	correct = Num(correct, 0);
	if not lesson then
		return false, 0;
	end
	local _, minAnswers = Rules(courseId);
	local needed = math.min(minAnswers, #lesson.quiz);
	local pct = 0;
	if answered > 0 then
		pct = math.floor(math.max(0, math.min(correct, answered)) * 100 / answered);
	end
	return answered >= needed and answered > 0, pct;
end

-- Passes the lesson if both halves of the rule hold: seen, and a counted run
-- at the pass mark. True when this call passed it. A pass is never removed.
local function Settle(courseId, rec, now)
	if rec.passed then
		return false;
	end
	local passPct = Rules(courseId);
	local best = Num(rec.bestPct);
	if not rec.seen or best == nil or best < passPct then
		return false;
	end
	rec.passed = true;
	rec.passedAt = now;
	return true;
end

-- Would a run with these counts pass the lesson? Returns passes, pct.
function Progress.RunPasses(courseId, lessonId, answered, correct)
	local counted, pct = RunScore(courseId, lessonId, answered, correct);
	local passPct = Rules(courseId);
	return counted and pct >= passPct, pct;
end

-- The learner was taught the lesson. Returns true when this passed it.
function Progress.MarkSeen(courseId, lessonId, now)
	local lesson = ns.Course.Lesson(courseId, lessonId);
	local rec = lesson and Progress.Lesson(courseId, lessonId) or nil;
	if not rec then
		return false;
	end
	now = At(now);
	rec.seen = true;
	if rec.passed then
		return false;
	end
	-- A lesson with no questions needs nothing more: seeing it is a run with
	-- nothing to answer.
	local passPct = Rules(courseId);
	if #lesson.quiz == 0 and (Num(rec.bestPct) or -1) < passPct then
		rec.bestPct = 100;
	end
	return Settle(courseId, rec, now);
end

-- One finished run of the lesson's exercises. Returns passedNow, pct. A run
-- with too few answers changes nothing.
function Progress.RecordRun(courseId, lessonId, answered, correct, now)
	local counted, pct = RunScore(courseId, lessonId, answered, correct);
	local rec = ns.Course.Lesson(courseId, lessonId) and Progress.Lesson(courseId, lessonId) or nil;
	if not rec then
		return false, pct;
	end
	now = At(now);
	if not counted then
		return false, pct;
	end
	local best = Num(rec.bestPct);
	if best == nil or pct > best then
		rec.bestPct = pct;
	end
	return Settle(courseId, rec, now), pct;
end

-- Words a right answer to the question collects: the terms it says it
-- teaches, then every vocabulary term equal to an accepted answer.
local function TermsTaught(courseId, lessonId, question)
	local terms = {};
	if type(question.teaches) == "table" then
		for i = 1, #question.teaches do
			terms[#terms + 1] = question.teaches[i];
		end
	end
	local lesson = ns.Course.Lesson(courseId, lessonId);
	if not lesson then
		return terms;
	end
	local answers = {};
	if type(question.answer) == "string" then
		answers[ns.Text.Normalize(question.answer)] = true;
	end
	if type(question.accepted) == "table" then
		for i = 1, #question.accepted do
			if type(question.accepted[i]) == "string" then
				answers[ns.Text.Normalize(question.accepted[i])] = true;
			end
		end
	end
	for i = 1, #lesson.vocabulary do
		local term = lesson.vocabulary[i].term;
		if answers[ns.Text.Normalize(term)] then
			terms[#terms + 1] = term;
		end
	end
	return terms;
end

-- One answered exercise. `question` is a question table of the course, or nil
-- for an exercise that is not a quiz question. Returns the terms this answer
-- newly collected.
function Progress.RecordAnswer(courseId, lessonId, question, correct, now, points)
	local collected = {};
	local rec = ns.Course.Lesson(courseId, lessonId) and Progress.Lesson(courseId, lessonId) or nil;
	if not rec then
		return collected;
	end
	now = At(now);

	-- Start from the faded value, so a long break costs something real.
	local current = Progress.Effective(rec.mastery, rec.last, now);
	local streak = Num(rec.streak, 0);
	local mastery;
	if correct then
		-- The streak as it was before this answer.
		mastery = current + (100 - current) * (0.20 + 0.04 * math.min(streak, 5));
	else
		mastery = current * 0.65;
	end
	rec.mastery = math.max(0, math.min(100, mastery));
	rec.tested = Num(rec.tested, 0) + 1;
	if correct then
		rec.correct = Num(rec.correct, 0) + 1;
		rec.streak = streak + 1;
	else
		rec.streak = 0;
	end
	rec.last = now;

	if correct and type(question) == "table" then
		if type(question.id) == "string" then
			Progress.Course(courseId).recent[question.id] = now;
		end
		local terms = TermsTaught(courseId, lessonId, question);
		for i = 1, #terms do
			if Progress.CollectWord(courseId, lessonId, terms[i], now) then
				collected[#collected + 1] = terms[i];
			end
		end
	end

	Progress.AddPoints(courseId, Num(points, Progress.POINTS.quiz), now);
	return collected;
end

-- Points for an answer of that activity: the Sprint-style games earn less.
function Progress.PointsFor(activity)
	if type(activity) == "string" and activity:sub(1, 7) == "sprint." then
		return Progress.POINTS.game;
	end
	return Progress.POINTS.quiz;
end

-- Words --------------------------------------------------------------------------------

-- True if the word was newly collected. Only words of the lesson's
-- vocabulary can be collected.
function Progress.CollectWord(courseId, lessonId, term, now)
	if type(lessonId) ~= "string" or type(term) ~= "string" or not ns.Course.Word(courseId, lessonId, term) then
		return false;
	end
	local state = Progress.Course(courseId);
	if not state then
		return false;
	end
	local key = Progress.WordKey(lessonId, term);
	if state.words[key] ~= nil then
		return false;
	end
	now = At(now);
	state.words[key] = { learnedAt = now, dueAt = ns.DayStart(now) + DAY, gap = 1, seen = 0, known = 0 };
	return true;
end

-- One review of a word. `points` defaults to POINTS.word; pair matching
-- passes 0 for all but its first pair.
function Progress.ReviewWord(courseId, lessonId, term, known, now, points)
	now = At(now);
	local rec = Progress.Word(courseId, lessonId, term);
	if not rec then
		-- Reviewing an uncollected word as known collects it; as unknown it
		-- does nothing.
		if known then
			Progress.CollectWord(courseId, lessonId, term, now);
		end
		return;
	end
	rec.seen = Num(rec.seen, 0) + 1;
	if known then
		rec.known = Num(rec.known, 0) + 1;
	end
	rec.last = now;

	local today = ns.DayStart(now);
	local dueAt = Num(rec.dueAt);
	if not known then
		rec.gap, rec.dueAt = 1, today + DAY;
	elseif dueAt ~= nil and dueAt >= today + DAY then
		-- reviewed before it was due: the counts above are the only change
		rec.dueAt = dueAt;
	else
		local current = Num(rec.gap, 1);
		local gap = LADDER[#LADDER];
		for i = 1, #LADDER do
			if LADDER[i] > current then
				gap = LADDER[i];
				break;
			end
		end
		rec.gap, rec.dueAt = gap, today + gap * DAY;
	end
	Progress.AddPoints(courseId, Num(points, Progress.POINTS.word), now);
end

-- A word is due from the start of its due day.
function Progress.IsDue(rec, now)
	if type(rec) ~= "table" or Num(rec.dueAt) == nil then
		return false;
	end
	return rec.dueAt < ns.DayStart(At(now)) + DAY;
end

-- Every due word as { lesson = id, term = term, rec = rec }, longest overdue first.
function Progress.DueWords(courseId, now)
	local list = {};
	local state = Peek(courseId);
	if not state or type(state.words) ~= "table" then
		return list;
	end
	now = At(now);
	local keys = {};
	for key, rec in pairs(state.words) do
		if type(key) == "string" and Progress.IsDue(rec, now) then
			local lessonId, term = key:match("^(.-)" .. SEP .. "(.*)$");
			if lessonId then
				local entry = { lesson = lessonId, term = term, rec = rec };
				list[#list + 1] = entry;
				keys[entry] = key;
			end
		end
	end
	-- The site's order: due date, then when it was collected; the key makes it stable.
	table.sort(list, function(a, b)
		if a.rec.dueAt ~= b.rec.dueAt then
			return a.rec.dueAt < b.rec.dueAt;
		end
		local learnedA, learnedB = Num(a.rec.learnedAt, 0), Num(b.rec.learnedAt, 0);
		if learnedA ~= learnedB then
			return learnedA < learnedB;
		end
		return keys[a] < keys[b];
	end);
	return list;
end

-- Daily goal and streak ----------------------------------------------------------------

-- Adds effort points to the day that holds `now`. The streak grows on the
-- first activity of the day after the last active day and restarts at 1
-- after a gap.
function Progress.AddPoints(courseId, points, now)
	local state = Progress.Course(courseId);
	points = Num(points);
	if not state or points == nil then
		return;
	end
	local day = Progress.DayNumber(now);
	local goal = state.goal;
	if goal.day == day then
		goal.points = goal.points + points;
	elseif goal.day == day - 1 then
		goal.day, goal.points, goal.streak = day, points, goal.streak + 1;
	elseif goal.day < day - 1 then
		goal.day, goal.points, goal.streak = day, points, 1;
	end
	-- goal.day > day: an old event replayed after newer activity. Nothing to do.
end

-- Returns points, of, streak for the day that holds `now`.
function Progress.Goal(courseId, now)
	local course = ns.Course.Get(courseId);
	local of = Num(course and course.goal and course.goal.of, DEFAULT_GOAL);
	local state = Peek(courseId);
	local goal = state and state.goal;
	if type(goal) ~= "table" then
		return 0, of, 0;
	end
	local day = Progress.DayNumber(now);
	if goal.day == day then
		return Num(goal.points, 0), of, Num(goal.streak, 0);
	elseif Num(goal.day) ~= nil and goal.day == day - 1 then
		-- Nothing done yet today, but the streak is still alive.
		return 0, of, Num(goal.streak, 0);
	end
	return 0, of, 0;
end

-- Summary ------------------------------------------------------------------------------

-- The answers given in a course, over all its lessons: { tested, correct }.
function Progress.Answers(courseId)
	local answers = { tested = 0, correct = 0 };
	local headers = ns.Course.Lessons(courseId);
	for i = 1, #headers do
		local rec = PeekLesson(courseId, headers[i].id);
		if rec then
			local tested = math.max(0, Num(rec.tested, 0));
			answers.tested = answers.tested + tested;
			answers.correct = answers.correct + math.max(0, math.min(Num(rec.correct, 0), tested));
		end
	end
	return answers;
end

-- Counts for a course: { lessons, seen, passed, skipped, collected, due }.
function Progress.Summary(courseId, now)
	local summary = { lessons = 0, seen = 0, passed = 0, skipped = 0, collected = 0, due = 0 };
	now = At(now);
	local headers = ns.Course.Lessons(courseId);
	summary.lessons = #headers;
	for i = 1, #headers do
		local lessonId = headers[i].id;
		local rec = PeekLesson(courseId, lessonId);
		if rec and rec.seen then
			summary.seen = summary.seen + 1;
		end
		if rec and rec.passed then
			summary.passed = summary.passed + 1;
		end
		if Progress.IsSkipped(courseId, lessonId) then
			summary.skipped = summary.skipped + 1;
		end
	end
	local state = Peek(courseId);
	if state and type(state.words) == "table" then
		for _, rec in pairs(state.words) do
			summary.collected = summary.collected + 1;
			if Progress.IsDue(rec, now) then
				summary.due = summary.due + 1;
			end
		end
	end
	return summary;
end

-- Forgets which questions were answered right more than two days ago.
function Progress.PruneRecent(courseId, now)
	local state = Peek(courseId);
	if not state or type(state.recent) ~= "table" then
		return;
	end
	now = At(now);
	for questionId, at in pairs(state.recent) do
		if Num(at) == nil or now - at > RECENT_KEPT then
			state.recent[questionId] = nil;
		end
	end
end

-- Rebuilding from a course snapshot ----------------------------------------------------

-- True when the local state of a site course was not built from this pack.
function Progress.NeedsRebuild(course)
	if type(course) ~= "table" or course.source ~= "site" or not Courses() then
		return false;
	end
	local state = Peek(course.id);
	return state == nil or state.baseVersion ~= course.version;
end

-- Replaces the local state of a course with the snapshot in its pack, then
-- replays `events`: journal events of this course, in seq order.
function Progress.Rebuild(course, events)
	local state = type(course) == "table" and Progress.Course(course.id) or nil;
	if not state then
		return;
	end

	-- The pack's mastery is the stored score that pairs with `last` (before
	-- fading). Supplying it in that form is the converter's job.
	state.lessons = {};
	local headers = ns.Course.Lessons(course.id);
	for i = 1, #headers do
		local p = type(headers[i].progress) == "table" and headers[i].progress or {};
		state.lessons[headers[i].id] = {
			seen = p.seen == true, passed = p.passed == true, passedAt = p.passedAt, bestPct = p.bestPct,
			mastery = p.mastery or 0, streak = p.streak or 0, tested = p.tested or 0, correct = p.correct or 0,
			last = p.last,
		};
	end

	state.words = {};
	local words = type(course.words) == "table" and course.words or {};
	for i = 1, #words do
		local w = words[i];
		if type(w) == "table" and type(w.lesson) == "string" and type(w.term) == "string" then
			state.words[Progress.WordKey(w.lesson, w.term)] = {
				learnedAt = w.learnedAt or 0, dueAt = w.dueAt, gap = w.gap or 1,
				seen = w.seen or 0, known = w.known or 0, last = w.last,
			};
		end
	end

	local goal = type(course.goal) == "table" and course.goal or {};
	state.goal = {
		day = Progress.DayNumber(Num(course.exportedAt, 0)),
		points = Num(goal.points, 0), streak = Num(goal.streakDays, 0),
	};
	state.baseVersion = course.version;

	-- state.recent and state.right are kept. A paused session is kept while its lesson exists.
	if type(state.session) ~= "table" or not ns.Course.Lesson(course.id, state.session.lesson) then
		state.session = nil;
	end

	if type(events) == "table" then
		for i = 1, #events do
			Progress.ApplyEvent(events[i]);
		end
	end
end

-- Applies one journal event (spec #31, section 6) at the time it happened.
-- An event for a lesson the course no longer has is skipped.
function Progress.ApplyEvent(e)
	if type(e) ~= "table" or Num(e.at) == nil or not ns.Course.Lesson(e.course, e.lesson) then
		return;
	end
	if e.kind == "answer" then
		local question = e.q and ns.Course.Question(e.course, e.q) or nil;
		Progress.RecordAnswer(e.course, e.lesson, question, e.correct == true, e.at, Progress.PointsFor(e.activity or ""));
	elseif e.kind == "seen" then
		Progress.MarkSeen(e.course, e.lesson, e.at);
	elseif e.kind == "run" then
		Progress.RecordRun(e.course, e.lesson, e.answered or 0, e.correct or 0, e.at);
	elseif e.kind == "review" then
		Progress.ReviewWord(e.course, e.lesson, e.term, e.known == true, e.at);
	end
end
