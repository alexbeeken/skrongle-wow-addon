-- Picker.lua: what to ask next.
--
-- NPC gates, review rounds and nameplates all come here for "the next thing
-- to ask". The picker only ever offers material from lessons the learner has
-- been taught (seen, and not skipped), puts words that are due first, favours
-- lessons that are fading, and varies the kind of exercise. An exercise
-- answered right ns.Progress.RIGHT_MAX times is retired and never offered. The
-- items themselves are built by ns.Items.
--
-- Pure and read-only: saved data is read without creating records, and all
-- randomness goes through ns.Random at the moment of use.

local addonName, ns = ...

local Items = ns.Items;

local Picker = {};
ns.Picker = Picker;

local DAY = 86400;
local SEP = "\031";              -- between lesson id and term in a word key
local BASE_WEIGHT = 8;
local UNTESTED_BONUS = 15;
local MIN_WEIGHT = 0.5;
local WORD_KINDS = { "flashcard", "wordpick", "match" };

-- The kinds that suit a quick prompt at an NPC. flashcard is left out on
-- purpose: it is self-graded and would let a player wave a gate through.
Picker.QUICK = { choice = true, claim = true, text = true, number = true, wordpick = true };

-- Reading saved data without creating anything --------------------------------------------

local function Num(value)
	if type(value) == "number" and value == value then
		return value;
	end
	return nil;
end

local function State(courseId)
	local db = ns.db;
	local courses = type(db) == "table" and db.courses or nil;
	local state = type(courses) == "table" and courseId ~= nil and courses[courseId] or nil;
	if type(state) ~= "table" then
		return nil;
	end
	return state;
end

local function LessonRecord(courseId, lessonId)
	local state = State(courseId);
	local rec = state and type(state.lessons) == "table" and state.lessons[lessonId] or nil;
	if type(rec) ~= "table" then
		return nil;
	end
	return rec;
end

local function IsSeen(courseId, lessonId)
	local rec = LessonRecord(courseId, lessonId);
	return rec ~= nil and rec.seen == true;
end

local function IndexText(index)
	return ("%d"):format(index);
end

local function Options(opts)
	if type(opts) ~= "table" then
		opts = {};
	end
	return {
		allow = type(opts.allow) == "table" and opts.allow or nil,
		avoid = type(opts.avoid) == "table" and opts.avoid or nil,
		now = Num(opts.now) or ns.Now(),
		-- tally.retired is set when a retired exercise was passed over.
		tally = type(opts.tally) == "table" and opts.tally or nil,
	};
end

-- Pool and weights -----------------------------------------------------------------------

-- The prepared lessons the learner has been taught, in course order.
-- With orFirst, a learner who has been taught nothing yet gets the first
-- lesson of the course that is not skipped. That is for the words on
-- nameplates only, which show a word with its meaning: they introduce, and
-- may start before a finished lesson. Nothing that asks a question may pass
-- orFirst: every question is a review of something taught (Picker.Next never
-- does). As soon as one lesson is taught, the pool is the taught lessons only.
function Picker.Pool(courseId, orFirst)
	local pool = {};
	local headers = ns.Course.Lessons(courseId);
	for i = 1, #headers do
		local lessonId = headers[i].id;
		if IsSeen(courseId, lessonId) and not ns.Progress.IsSkipped(courseId, lessonId) then
			local lesson = ns.Course.Lesson(courseId, lessonId);
			if lesson then
				pool[#pool + 1] = lesson;
			end
		end
	end
	if #pool == 0 and orFirst then
		for i = 1, #headers do
			local lessonId = headers[i].id;
			if not ns.Progress.IsSkipped(courseId, lessonId) then
				local lesson = ns.Course.Lesson(courseId, lessonId);
				if lesson then
					pool[1] = lesson;
					break;
				end
			end
		end
	end
	return pool;
end

-- How strongly a lesson asks for practice: the site's recommended-practice
-- weight without its unit and prerequisite factors.
function Picker.Weight(courseId, lessonId, now)
	local weight = (100 - ns.Progress.Mastery(courseId, lessonId, now)) + BASE_WEIGHT;
	local rec = LessonRecord(courseId, lessonId);
	if (rec and Num(rec.tested) or 0) == 0 then
		weight = weight + UNTESTED_BONUS;
	end
	return math.max(MIN_WEIGHT, weight);
end

-- Candidates -----------------------------------------------------------------------------

-- What one lesson could ask, as cheap descriptors { kind, key, question, index }:
-- quiz questions in lesson order, then sorts, spots and builds by index.
function Picker.Candidates(courseId, lesson, opts, allowRecent)
	local list = {};
	if type(lesson) ~= "table" or type(lesson.id) ~= "string" then
		return list;
	end
	opts = Options(opts);
	local allow, avoidKey, now = opts.allow, opts.avoid and opts.avoid.key or nil, opts.now;
	local state = State(courseId);
	local recent = state and type(state.recent) == "table" and state.recent or {};

	local function Add(kind, key, question, index)
		if (allow and allow[kind] ~= true) or key == avoidKey then
			return;
		end
		if ns.Progress.IsRetired(courseId, key) then
			if opts.tally then
				opts.tally.retired = true;
			end
			return;
		end
		list[#list + 1] = { kind = kind, key = key, question = question, index = index };
	end

	local quiz = type(lesson.quiz) == "table" and lesson.quiz or {};
	for i = 1, #quiz do
		local question = quiz[i];
		local kind = type(question) == "table" and type(question.id) == "string" and Items.QUESTION_KINDS[question.activity] or nil;
		if kind then
			local at = Num(recent[question.id]);
			if allowRecent or not (at and now - at < DAY) then
				Add(kind, "q:" .. question.id, question, nil);
			end
		end
	end
	local games = { { "sort", "sorts" }, { "spot", "spots" }, { "build", "builds" } };
	for g = 1, #games do
		local kind, entries = games[g][1], lesson[games[g][2]];
		if type(entries) == "table" then
			for i = 1, #entries do
				Add(kind, kind .. ":" .. lesson.id .. ":" .. IndexText(i), nil, i);
			end
		end
	end
	return list;
end

-- Next -----------------------------------------------------------------------------------

-- One of the allowed word kinds for the word, at random; a kind that cannot
-- be built from this lesson is dropped and another is tried.
local function WordItem(courseId, lesson, entry, opts)
	local kinds = {};
	for i = 1, #WORD_KINDS do
		if not opts.allow or opts.allow[WORD_KINDS[i]] == true then
			kinds[#kinds + 1] = WORD_KINDS[i];
		end
	end
	while #kinds > 0 do
		local at = ns.Random(#kinds);
		local kind = kinds[at];
		local item;
		if kind == "flashcard" then
			item = Items.Flashcard(courseId, lesson, entry);
		elseif kind == "wordpick" then
			item = Items.WordPick(courseId, lesson, entry, nil);
		else
			item = Items.Match(courseId, lesson, entry);
		end
		if item then
			return item;
		end
		table.remove(kinds, at);
	end
	return nil;
end

-- An exercise for the longest-overdue word of a taught lesson that is not
-- retired, or nil.
local function WordTurn(courseId, pool, opts)
	local inPool = {};
	for i = 1, #pool do
		inPool[pool[i].id] = pool[i];
	end
	local due = ns.Progress.DueWords(courseId, opts.now);
	for i = 1, #due do
		local lesson = inPool[due[i].lesson];
		local entry = lesson and ns.Course.Word(courseId, lesson.id, due[i].term) or nil;
		if entry then
			local item = WordItem(courseId, lesson, entry, opts);
			if item and not ns.Progress.IsRetired(courseId, item.key) then
				return item;
			end
			if item and opts.tally then
				opts.tally.retired = true;
			end
		end
	end
	return nil;
end

local function BuildCandidate(courseId, lesson, d)
	if d.question then
		return Items.Question(courseId, lesson, d.question);
	elseif d.kind == "sort" then
		return Items.Sort(courseId, lesson, d.index);
	elseif d.kind == "spot" then
		return Items.Spot(courseId, lesson, d.index);
	elseif d.kind == "build" then
		return Items.Build(courseId, lesson, d.index);
	end
	return nil;
end

-- A question or game from a lesson chosen by weight. A lesson that has
-- nothing to give is set aside and another is drawn.
local function LessonItem(courseId, pool, opts, allowRecent)
	local remaining = {};
	for i = 1, #pool do
		remaining[i] = pool[i];
	end
	while #remaining > 0 do
		local weights, total = {}, 0;
		for i = 1, #remaining do
			weights[i] = math.floor(Picker.Weight(courseId, remaining[i].id, opts.now) * 100 + 0.5);
			total = total + weights[i];
		end
		local r = ns.Random(total);
		local chosen = #remaining;
		for i = 1, #remaining do
			if r <= weights[i] then
				chosen = i;
				break;
			end
			r = r - weights[i];
		end
		local lesson = remaining[chosen];

		local candidates = Picker.Candidates(courseId, lesson, opts, allowRecent);
		-- Variety: not the same kind twice in a row when there is a choice.
		if opts.avoid then
			local different = {};
			for i = 1, #candidates do
				if candidates[i].kind ~= opts.avoid.kind then
					different[#different + 1] = candidates[i];
				end
			end
			if #different > 0 then
				candidates = different;
			end
		end
		while #candidates > 0 do
			local at = ns.Random(#candidates);
			local item = BuildCandidate(courseId, lesson, candidates[at]);
			if item then
				return item;
			end
			table.remove(candidates, at);
		end
		table.remove(remaining, chosen);
	end
	return nil;
end

-- Returns an item, or nil and "no-course", "nothing-seen" (no lesson has
-- been taught yet: there is nothing to review), "all-answered" (there were
-- exercises, and every one of them is retired) or "nothing-to-ask".
-- opts: nil or { allow = set of kinds, avoid = the previous item, now = time }.
function Picker.Next(courseId, opts)
	if not ns.Course.Get(courseId) then
		return nil, "no-course";
	end
	local pool = Picker.Pool(courseId);
	if #pool == 0 then
		return nil, "nothing-seen";
	end
	opts = Options(opts);
	opts.tally = {};

	-- Word exercises and the others take turns.
	local wordsLater = opts.avoid ~= nil and Items.WORD_KINDS[opts.avoid.kind] == true;
	local item = nil;
	if not wordsLater then
		item = WordTurn(courseId, pool, opts);
	end
	item = item or LessonItem(courseId, pool, opts, false);
	if not item and wordsLater then
		item = WordTurn(courseId, pool, opts);
	end
	-- Last resort: questions answered right in the last day.
	item = item or LessonItem(courseId, pool, opts, true);
	if not item then
		return nil, opts.tally.retired and "all-answered" or "nothing-to-ask";
	end
	return item;
end

-- Lessons to repeat ---------------------------------------------------------------------

-- The header of the first lesson in learning order that has been taught but
-- not passed (and is not skipped), or nil. This is read from saved progress,
-- so it is the same after a /reload or on another day.
function Picker.RetryLesson(courseId)
	local course = ns.Course.Get(courseId);
	if not course then
		return nil;
	end
	local headers = ns.Course.Lessons(courseId);
	for i = 1, #headers do
		local id = headers[i].id;
		local rec = LessonRecord(courseId, id);
		if rec ~= nil and rec.seen == true and rec.passed ~= true and not ns.Progress.IsSkipped(courseId, id) then
			return headers[i];
		end
	end
	return nil;
end

-- New lessons ----------------------------------------------------------------------------

local function IsNew(courseId, lessonId)
	return not IsSeen(courseId, lessonId) and not ns.Progress.IsSkipped(courseId, lessonId);
end

-- The header of the lesson to teach next, or nil: the one the site says to
-- resume if it is still new, otherwise the first new lesson in course order.
function Picker.NextNewLesson(courseId)
	local course = ns.Course.Get(courseId);
	if not course then
		return nil;
	end
	local resume = course.resumeLesson ~= nil and course.lessons[course.resumeLesson] or nil;
	if resume and IsNew(courseId, resume.id) then
		return resume;
	end
	local headers = ns.Course.Lessons(courseId);
	for i = 1, #headers do
		if IsNew(courseId, headers[i].id) then
			return headers[i];
		end
	end
	return nil;
end

-- Nameplate words ------------------------------------------------------------------------

-- Words for nameplate labels as { lesson, term, meaning }: due collected
-- words (longest overdue first), then other collected words (by key), then
-- the uncollected vocabulary of taught lessons. Only words of taught lessons
-- are listed, or of the first lesson while none has been taught. This may
-- prepare every taught lesson; the caller caches it.
function Picker.PlateWords(courseId, now)
	local list = {};
	local pool = Picker.Pool(courseId, true);
	if #pool == 0 then
		return list;
	end
	now = Num(now) or ns.Now();
	local inPool = {};
	for i = 1, #pool do
		inPool[pool[i].id] = true;
	end
	local listed = {};
	local function Add(lessonId, term)
		local key = lessonId .. SEP .. term;
		local entry = not listed[key] and inPool[lessonId] and ns.Course.Word(courseId, lessonId, term) or nil;
		if entry then
			listed[key] = true;
			list[#list + 1] = { lesson = lessonId, term = entry.term, meaning = entry.meaning };
		end
	end

	local due = ns.Progress.DueWords(courseId, now);
	for i = 1, #due do
		Add(due[i].lesson, due[i].term);
	end

	local state = State(courseId);
	local keys = {};
	if state and type(state.words) == "table" then
		for key, rec in pairs(state.words) do
			if type(key) == "string" and type(rec) == "table" then
				keys[#keys + 1] = key;
			end
		end
	end
	table.sort(keys);
	for i = 1, #keys do
		local lessonId, term = keys[i]:match("^(.-)" .. SEP .. "(.*)$");
		if lessonId then
			Add(lessonId, term);
		end
	end

	for i = 1, #pool do
		local vocabulary = pool[i].vocabulary;
		for j = 1, #vocabulary do
			Add(pool[i].id, vocabulary[j].term);
		end
	end
	return list;
end
