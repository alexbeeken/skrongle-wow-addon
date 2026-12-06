-- Session.lua: builds and steps one lesson session.
--
-- A session is the list of exercises that teach one lesson: a few teaching
-- cards, then rule games, quiz questions and vocabulary in the order
-- skrongle.com's Sprint mode uses. UI/Lesson.lua shows the steps one by one
-- in the exercise window; this file only decides what the steps are, counts
-- the answers and says whether the run passes.
--
-- A session is plain data (strings, numbers, booleans, arrays) because a
-- paused one is kept in the saved variable, at ns.db.courses[id].session.
-- Every step is an item exactly as ns.Items built it. After a /reload the
-- steps are copies of the lesson's tables rather than the tables themselves;
-- nothing here or in the window depends on them being the same tables.
--
-- Pure: no frames and no game API. The time comes from ns.Now, the shuffling
-- inside ns.Items from ns.Random.

local addonName, ns = ...

local Session = {};
ns.Session = Session;

-- The order of a Sprint: B a teaching card, G a rule game, L listening,
-- Q a quiz question, V vocabulary.
local PATTERN = { "B", "G", "L", "Q", "V", "G", "Q", "L", "B", "G", "Q", "L", "G", "V", "Q", "L", "B", "G" };
local MAX_CARDS, MAX_QUESTIONS, CARD_CHARS = 3, 4, 200;

-- Where a slot looks, in order. The addon has no listening exercise, so L
-- starts at what the site falls back to. A card is never replaced.
local CHAIN = {
	B = { "B" },
	G = { "G", "Q" },
	Q = { "Q", "G" },
	V = { "V", "Q", "G" },
	L = { "V", "Q", "G" },
};

-- The kinds that count in a run (spec #31, section 7). Vocabulary exercises
-- and cards do not.
local COUNTED = { choice = true, claim = true, text = true, number = true, sort = true, spot = true, build = true };

local function List(value)
	return type(value) == "table" and value or {};
end

-- Queues -------------------------------------------------------------------------------

-- Up to three teaching cards: the lesson's bites, or without bites the
-- start of its first sections.
local function Cards(course, lesson)
	local cards = {};
	local bites = List(lesson.bites);
	for i = 1, math.min(#bites, MAX_CARDS) do
		local bite = bites[i];
		if type(bite) == "table" then
			cards[#cards + 1] = ns.Items.Card(course.id, lesson, i, bite.title, bite.rule, bite.example, bite.exampleMeaning);
		end
	end
	if #bites > 0 then
		return cards;
	end
	local sections = List(lesson.sections);
	for i = 1, math.min(#sections, MAX_CARDS) do
		local section = sections[i];
		if type(section) == "table" then
			cards[#cards + 1] = ns.Items.Card(course.id, lesson, i, section.title,
				ns.Text.FirstParagraph(ns.Text.Plain(section.text), CARD_CHARS));
		end
	end
	return cards;
end

local function Games(course, lesson)
	local Items = ns.Items;
	local games = {};
	local builders = { Items.Sort, Items.Spot, Items.Build, Items.Spot, Items.Sort, Items.Build };
	local indexes = { 1, 1, 1, 2, 2, 2 };
	for i = 1, #builders do
		local item = builders[i](course.id, lesson, indexes[i]);
		if item then
			games[#games + 1] = item;
		end
	end
	return games;
end

-- Up to four questions: those not answered right lately first, in lesson
-- order, then the rest starting with the one answered right longest ago.
local function Questions(course, lesson, recent)
	local quiz = List(lesson.quiz);
	recent = List(recent);
	local fresh, old = {}, {};
	for i = 1, #quiz do
		local question = quiz[i];
		if type(question) == "table" then
			local at = recent[question.id];
			if type(at) == "number" then
				old[#old + 1] = { question = question, at = at, index = i };
			else
				fresh[#fresh + 1] = question;
			end
		end
	end
	table.sort(old, function(a, b)
		if a.at ~= b.at then
			return a.at < b.at;
		end
		return a.index < b.index;
	end);
	for i = 1, #old do
		fresh[#fresh + 1] = old[i].question;
	end

	-- A question that makes no item (an activity the addon does not know)
	-- does not use up one of the four places.
	local questions = {};
	for i = 1, #fresh do
		if #questions >= MAX_QUESTIONS then
			break;
		end
		local item = ns.Items.Question(course.id, lesson, fresh[i]);
		if item then
			questions[#questions + 1] = item;
		end
	end
	return questions;
end

local function Vocabulary(course, lesson)
	local words = {};
	local vocabulary = List(lesson.vocabulary);
	if #vocabulary == 0 then
		return words;
	end
	local pick = ns.Items.WordPick(course.id, lesson, vocabulary[1], "term");
	if pick then
		words[#words + 1] = pick;
	end
	local match = ns.Items.Match(course.id, lesson, nil);
	if match then
		words[#words + 1] = match;
	end
	return words;
end

-- Building -----------------------------------------------------------------------------

-- `lesson` is a prepared lesson (ns.Course.Lesson); `recent` is
-- ns.Progress.Course(course.id).recent or nil. Returns nil without a course
-- or a lesson.
function Session.Build(course, lesson, recent)
	if type(course) ~= "table" or type(lesson) ~= "table" or type(lesson.id) ~= "string" then
		return nil;
	end
	local queues = {
		B = Cards(course, lesson),
		G = Games(course, lesson),
		Q = Questions(course, lesson, recent),
		V = Vocabulary(course, lesson),
	};
	local taken = { B = 0, G = 0, Q = 0, V = 0 };

	local steps = {};
	for i = 1, #PATTERN do
		local chain = CHAIN[PATTERN[i]];
		for j = 1, #chain do
			local name = chain[j];
			local item = queues[name][taken[name] + 1];
			if item then
				taken[name] = taken[name] + 1;
				steps[#steps + 1] = item;
				break;
			end
		end
	end

	return {
		course = course.id, lesson = lesson.id, title = lesson.title,
		version = course.version,
		steps = steps,
		index = 1,
		answered = 0, correct = 0,
		startedAt = ns.Now(),
	};
end

-- Stepping -----------------------------------------------------------------------------

-- The step to show next, or nil when the session is done.
function Session.Current(session)
	if type(session) ~= "table" or type(session.steps) ~= "table" then
		return nil;
	end
	local item = session.steps[session.index];
	if type(item) ~= "table" then
		return nil;
	end
	return item;
end

function Session.IsDone(session)
	return Session.Current(session) == nil;
end

-- The current step was answered: count it if its kind counts, and move on.
-- `result` is what the window handed over (nil counts as not right).
function Session.Advance(session, result)
	local item = Session.Current(session);
	if not item then
		return;
	end
	if COUNTED[item.kind] then
		session.answered = (tonumber(session.answered) or 0) + 1;
		if type(result) == "table" and result.correct == true then
			session.correct = (tonumber(session.correct) or 0) + 1;
		end
	end
	session.index = session.index + 1;
end

-- Moves past the current step without counting it. For a step that cannot be
-- shown (no renderer for its kind): it was never asked, so it is not an answer.
function Session.Skip(session)
	if Session.Current(session) then
		session.index = session.index + 1;
	end
end

-- Outcome ------------------------------------------------------------------------------

-- Returns { answered, correct, pct, needed, passed } for the run so far.
-- The pass rule itself is ns.Progress.RunPasses.
function Session.Summary(session, course, lesson)
	local summary = { answered = 0, correct = 0, pct = 0, needed = 0, passed = false };
	if type(session) ~= "table" or type(course) ~= "table" or type(lesson) ~= "table" then
		return summary;
	end
	summary.answered = tonumber(session.answered) or 0;
	summary.correct = tonumber(session.correct) or 0;
	local quizCount = #List(lesson.quiz);
	local rules = List(course.rules);
	summary.needed = math.min(tonumber(rules.minAnswers) or 3, quizCount);
	local passes, pct = ns.Progress.RunPasses(course.id, lesson.id, summary.answered, summary.correct);
	summary.pct = pct or 0;
	summary.passed = quizCount == 0 or passes == true;
	return summary;
end

-- True when a stored session can no longer be continued: the course or the
-- lesson is gone, the course is a different export, or the table is not a
-- session (saved data may have been edited by hand).
function Session.IsStale(session, course)
	if type(session) ~= "table" or type(course) ~= "table" then
		return true;
	end
	if type(session.steps) ~= "table" or type(session.index) ~= "number" or session.index < 1
		or session.index ~= math.floor(session.index) then
		return true;
	end
	if session.course ~= course.id or type(session.lesson) ~= "string" then
		return true;
	end
	if type(course.lessons) ~= "table" or course.lessons[session.lesson] == nil then
		return true;
	end
	return session.version ~= course.version;
end
