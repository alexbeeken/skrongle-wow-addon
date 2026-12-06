-- Session.lua: builds and steps one lesson session.
--
-- A session is the list of steps that teach one lesson. Its rule is that
-- nothing is asked before it was taught in that same session; exercises are
-- for review:
--   * every bite of the lesson gets a teaching card (a lesson without bites
--     gets one card per section), and no sort, spot, build or quiz question
--     comes before the last of those cards;
--   * vocabulary is introduced on word cards, up to three words on a card,
--     and each word card is followed by a word exercise that uses only words
--     introduced so far, also for its wrong options;
--   * a quiz question is asked only after every term in its `teaches` list
--     has been on a card: on a word card when the term is a vocabulary entry,
--     otherwise in the text of a rule card.
-- The order: the rule cards, at most two in a row with a word round (a word
-- card and its exercise) between them, then game, word round, question, and
-- so on until nothing is left. See Session.Build.
--
-- UI/Lesson.lua shows the steps one by one in the exercise window; this file
-- only decides what the steps are, counts the answers and says whether the
-- run passes.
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

local MAX_QUESTIONS, CARD_CHARS = 4, 200;
-- A session is kept to about this many steps by introducing fewer words: a
-- lesson with more vocabulary than fits is only asked about the words it
-- did introduce. The rule cards are never cut.
local MAX_STEPS, MAX_WORD_CARDS = 25, 5;
-- Rule cards shown one after another before a word round breaks them up.
local CARDS_IN_A_ROW = 2;

-- The kinds that count in a run (spec #31, section 7). Vocabulary exercises
-- and cards do not.
local COUNTED = { choice = true, claim = true, text = true, number = true, sort = true, spot = true, build = true };

local function List(value)
	return type(value) == "table" and value or {};
end

-- Queues -------------------------------------------------------------------------------

-- One teaching card for every bite of the lesson, or without bites one for
-- every section (the start of its text).
local function RuleCards(course, lesson)
	local cards = {};
	local bites = List(lesson.bites);
	for i = 1, #bites do
		local bite = bites[i];
		if type(bite) == "table" then
			cards[#cards + 1] = ns.Items.Card(course.id, lesson, i, bite.title, bite.rule, bite.example, bite.exampleMeaning);
		end
	end
	if #bites > 0 then
		return cards;
	end
	local sections = List(lesson.sections);
	for i = 1, #sections do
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

-- The lesson's usable vocabulary entries in lesson order, and the same
-- entries by term.
local function Vocabulary(lesson)
	local entries, known = {}, {};
	local vocabulary = List(lesson.vocabulary);
	for i = 1, #vocabulary do
		local entry = vocabulary[i];
		if type(entry) == "table" and type(entry.term) == "string" and type(entry.meaning) == "string"
			and not known[entry.term] then
			known[entry.term] = entry;
			entries[#entries + 1] = entry;
		end
	end
	return entries, known;
end

-- The quiz in the order it is offered: questions not answered right lately
-- first, in lesson order, then the rest starting with the one answered right
-- longest ago.
local function QuizOrder(lesson, recent)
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
	return fresh;
end

-- Up to four questions, and the terms they need: wanted[term] = true for
-- every term of their `teaches` lists that is in the vocabulary (`known`).
--
-- A question is taken only when the session can teach it: each of its terms
-- is a vocabulary entry or stands in the text of a rule card (`ruleText`,
-- lowercase), and the vocabulary entries together with the terms already
-- wanted are no more than `room` words. A question that makes no item (an
-- activity the addon does not know) does not use up one of the four places.
--
-- One exception keeps a lesson passable. When that leaves fewer answers that
-- count than a pass needs (`needed`, with `counted` games already there),
-- the questions passed over are taken after all, in the same order. The
-- bundled courses never need it: every term their questions teach is in the
-- lesson's vocabulary.
local function Questions(course, lesson, recent, known, ruleText, room, counted, needed)
	local order = QuizOrder(lesson, recent);
	local questions, wanted, wantedCount = {}, {}, 0;
	local passedOver = {};

	local function Take(question)
		local item = ns.Items.Question(course.id, lesson, question);
		if not item then
			return;
		end
		questions[#questions + 1] = item;
		local teaches = List(question.teaches);
		for i = 1, #teaches do
			if known[teaches[i]] and not wanted[teaches[i]] then
				wanted[teaches[i]] = true;
				wantedCount = wantedCount + 1;
			end
		end
	end

	for i = 1, #order do
		if #questions >= MAX_QUESTIONS then
			break;
		end
		local teaches = List(order[i].teaches);
		local teachable, added, new = true, {}, 0;
		for j = 1, #teaches do
			local term = teaches[j];
			if not known[term] then
				if not ruleText:find(ns.Text.Lower(term), 1, true) then
					teachable = false;
				end
			elseif not wanted[term] and not added[term] then
				added[term] = true;
				new = new + 1;
			end
		end
		if teachable and wantedCount + new <= room then
			Take(order[i]);
		else
			passedOver[#passedOver + 1] = order[i];
		end
	end

	for i = 1, #passedOver do
		if #questions >= MAX_QUESTIONS or counted + #questions >= needed then
			break;
		end
		Take(passedOver[i]);
	end
	return questions, wanted;
end

-- Everything the rule cards say, in lowercase, to look a term up in.
local CARD_FIELDS = { "title", "text", "example", "exampleMeaning" };

local function RuleText(cards)
	local parts = {};
	for i = 1, #cards do
		for j = 1, #CARD_FIELDS do
			local text = cards[i][CARD_FIELDS[j]];
			if type(text) == "string" then
				parts[#parts + 1] = text;
			end
		end
	end
	return ns.Text.Lower(table.concat(parts, "\n"));
end

-- The words the session introduces, in groups of at most three (one group
-- per word card), in lesson order: the wanted words, and as many others as
-- `room` allows. Group sizes are evened out (10 words make 3, 3, 2, 2).
local function WordGroups(entries, wanted, room)
	local free = room;
	for i = 1, #entries do
		if wanted[entries[i].term] then
			free = free - 1;
		end
	end
	local words = {};
	for i = 1, #entries do
		if wanted[entries[i].term] then
			words[#words + 1] = entries[i];
		elseif free > 0 then
			free = free - 1;
			words[#words + 1] = entries[i];
		end
	end

	local groups = {};
	local count = math.ceil(#words / ns.Items.MAX_CARD_WORDS);
	local at = 0;
	for i = 1, count do
		-- What is left, shared evenly over the groups still to fill.
		local size = math.ceil((#words - at) / (count - i + 1));
		local group = {};
		for j = 1, size do
			group[j] = words[at + j];
		end
		at = at + size;
		groups[i] = group;
	end
	return groups;
end

-- The exercise that follows the word card of `group`: a word pick after the
-- odd rounds, pair matching after the even ones, the other one when that
-- cannot be made, nil when neither can. It uses only `taught`, the entries
-- introduced so far (this group included, newest last). `asked` (term ->
-- true) says which words an exercise has used already; matching fills up
-- with the ones that were not.
local function Practice(course, lesson, round, group, taught, asked)
	local Items = ns.Items;

	local function Pick()
		local direction = round % 4 == 1 and "term" or "meaning";
		return Items.WordPick(course.id, lesson, group[1], direction, taught);
	end

	local function Match()
		local pool = {};
		for i = 2, #group do
			pool[#pool + 1] = group[i];
		end
		local earlier = #taught - #group;
		for i = earlier, 1, -1 do
			if not asked[taught[i].term] then
				pool[#pool + 1] = taught[i];
			end
		end
		for i = earlier, 1, -1 do
			if asked[taught[i].term] then
				pool[#pool + 1] = taught[i];
			end
		end
		return Items.Match(course.id, lesson, group[1], pool);
	end

	local item;
	if round % 2 == 1 then
		item = Pick() or Match();
	else
		item = Match() or Pick();
	end
	if not item then
		return nil;
	end
	if item.kind == "match" then
		for i = 1, #item.pairs do
			asked[item.pairs[i].term] = true;
		end
	else
		asked[item.data.term] = true;
	end
	return item;
end

-- Building -----------------------------------------------------------------------------

-- `lesson` is a prepared lesson (ns.Course.Lesson); `recent` is
-- ns.Progress.Course(course.id).recent or nil. Returns nil without a course
-- or a lesson.
function Session.Build(course, lesson, recent)
	if type(course) ~= "table" or type(lesson) ~= "table" or type(lesson.id) ~= "string" then
		return nil;
	end
	local cards = RuleCards(course, lesson);
	local games = Games(course, lesson);
	local entries, known = Vocabulary(lesson);

	-- How many word cards fit: each takes two steps, its exercise included.
	local quizCount = #List(lesson.quiz);
	local wordCards = math.floor((MAX_STEPS - #cards - #games - math.min(MAX_QUESTIONS, quizCount)) / 2);
	wordCards = math.max(1, math.min(MAX_WORD_CARDS, wordCards));
	local room = math.min(#entries, wordCards * ns.Items.MAX_CARD_WORDS);

	local needed = math.min(tonumber(List(course.rules).minAnswers) or 3, quizCount);
	local questions, wanted = Questions(course, lesson, recent, known, RuleText(cards), room, #games, needed);
	local groups = WordGroups(entries, wanted, room);

	local steps = {};
	local taught, introduced, asked = {}, {}, {};
	local round, gameAt = 0, 0;

	-- The next word card and the exercise on its words.
	local function WordRound()
		local group = groups[round + 1];
		if not group then
			return;
		end
		round = round + 1;
		steps[#steps + 1] = ns.Items.WordCard(course.id, lesson, round, group);
		for i = 1, #group do
			taught[#taught + 1] = group[i];
			introduced[group[i].term] = true;
		end
		steps[#steps + 1] = Practice(course, lesson, round, group, taught, asked);
	end

	-- The first question left whose terms have all been on a word card.
	local function Question()
		for i = 1, #questions do
			local teaches = List(questions[i].data.teaches);
			local ready = true;
			for j = 1, #teaches do
				if known[teaches[j]] and not introduced[teaches[j]] then
					ready = false;
					break;
				end
			end
			if ready then
				steps[#steps + 1] = table.remove(questions, i);
				return;
			end
		end
	end

	-- The rules first: nothing about them is asked before the last card.
	for i = 1, #cards do
		steps[#steps + 1] = cards[i];
		if i % CARDS_IN_A_ROW == 0 and i < #cards then
			WordRound();
		end
	end
	-- Then practice, with the remaining words introduced on the way. Once
	-- the word rounds are over every question left is ready, so each pass
	-- adds a step until all three queues are empty.
	while gameAt < #games or round < #groups or #questions > 0 do
		if gameAt < #games then
			gameAt = gameAt + 1;
			steps[#steps + 1] = games[gameAt];
		end
		WordRound();
		Question();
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
