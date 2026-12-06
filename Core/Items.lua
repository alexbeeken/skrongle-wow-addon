-- Items.lua: the only place that builds exercise items.
--
-- An item is a plain table describing one exercise (spec #31, section 12):
--   { kind, course, lesson, key, record = true, data, ...extras for the kind }
-- The picker, lesson sessions and the test samples all get their items here,
-- so every renderer sees the same shape. Nothing else builds or changes an
-- item, except that a caller may set record = false.
--
-- Every builder returns a new item, or nil when the source data cannot make a
-- valid exercise. `lesson` is always a prepared lesson from ns.Course.Lesson.
-- Course text is already sanitised; it is never sanitised again here.
--
-- Pure: all randomness goes through ns.Random at the moment of use, and
-- nothing is written to saved data.

local addonName, ns = ...

local Items = {};
ns.Items = Items;

local MAX_OPTIONS = 6;        -- choice
local MAX_PICKS = 4;          -- wordpick
local MIN_PAIRS, MAX_PAIRS = 3, 5;
local MAX_SPOT_WORDS = 24;
local MIN_BUILD_WORDS, MAX_BUILD_WORDS = 2, 12;

-- Most words one teaching card introduces: what UI/Exercises/Card.lua has
-- room for in the small window.
Items.MAX_CARD_WORDS = 3;

-- Quiz activity -> item kind. Any other activity makes no item.
Items.QUESTION_KINDS = {
	["choice.pick.text"] = "choice",
	["claim.pick.text"] = "claim",
	["text-answer.type.text"] = "text",
	["quantity.type.text"] = "number",
};

-- The kinds that practise one vocabulary word.
Items.WORD_KINDS = { flashcard = true, wordpick = true, match = true };

-- Small helpers ------------------------------------------------------------------------

local function IsLesson(lesson)
	return type(lesson) == "table" and type(lesson.id) == "string";
end

-- An index as key text. Numbers are never joined with `..`: Lua 5.3 would
-- write a float as "2.0".
local function IndexText(index)
	if type(index) == "number" then
		return ("%d"):format(math.floor(index));
	end
	return tostring(index);
end

local function New(kind, courseId, lesson, key)
	return { kind = kind, course = courseId, lesson = lesson and lesson.id or nil, key = key, record = true };
end

local function IsEntry(entry)
	return type(entry) == "table" and type(entry.term) == "string" and type(entry.meaning) == "string";
end

local function WordKey(lesson, entry)
	return "w:" .. lesson.id .. ":" .. entry.term;
end

-- The other entries of `pool`, or without a pool of the lesson's vocabulary,
-- in a shuffled order.
local function Others(lesson, entry, pool)
	local others = {};
	local vocabulary = type(pool) == "table" and pool or (type(lesson.vocabulary) == "table" and lesson.vocabulary or {});
	for i = 1, #vocabulary do
		local other = vocabulary[i];
		if IsEntry(other) and other ~= entry and other.term ~= entry.term then
			others[#others + 1] = other;
		end
	end
	return Items.Shuffle(others);
end

-- lesson[listName][index], or nil.
local function Entry(lesson, listName, index)
	if not IsLesson(lesson) or type(lesson[listName]) ~= "table" or index == nil then
		return nil;
	end
	local entry = lesson[listName][index];
	if type(entry) ~= "table" then
		return nil;
	end
	return entry;
end

-- Shuffling and words ------------------------------------------------------------------

-- Fisher-Yates, in place. Returns the same array.
function Items.Shuffle(list)
	for i = #list, 2, -1 do
		local j = ns.Random(i);
		list[i], list[j] = list[j], list[i];
	end
	return list;
end

-- Split on whitespace; punctuation stays attached to its word.
function Items.Words(sentence)
	if type(sentence) ~= "string" then
		return {};
	end
	return ns.Text.Words(sentence);
end

-- A word as it is compared: no punctuation at its ends, lowercase.
function Items.Bare(word)
	return ns.Text.Normalize(word);
end

-- Quiz questions -----------------------------------------------------------------------

-- A copy of the question's options: at most six, always holding the answer,
-- shuffled. nil when the answer is not among them.
local function ChoiceOptions(question)
	local source = type(question.options) == "table" and question.options or {};
	local wanted = ns.Text.Normalize(question.answer);
	local answerAt = nil;
	for i = 1, #source do
		if ns.Text.Normalize(source[i]) == wanted then
			answerAt = i;
			break;
		end
	end
	if not answerAt then
		return nil;
	end
	local options = {};
	for i = 1, math.min(#source, MAX_OPTIONS) do
		options[i] = source[i];
	end
	if answerAt > MAX_OPTIONS then
		options[MAX_OPTIONS] = source[answerAt];
	end
	if #options < 2 then
		return nil;
	end
	return Items.Shuffle(options);
end

function Items.Question(courseId, lesson, question)
	if not IsLesson(lesson) or type(question) ~= "table" or type(question.id) ~= "string" then
		return nil;
	end
	local kind = Items.QUESTION_KINDS[question.activity];
	if not kind then
		return nil;
	end
	local item = New(kind, courseId, lesson, "q:" .. question.id);
	item.data = question;
	if kind == "choice" then
		item.options = ChoiceOptions(question);
		if not item.options then
			return nil;
		end
	end
	return item;
end

-- Word exercises -----------------------------------------------------------------------

function Items.Flashcard(courseId, lesson, entry)
	if not IsLesson(lesson) or not IsEntry(entry) then
		return nil;
	end
	local item = New("flashcard", courseId, lesson, WordKey(lesson, entry));
	item.data = entry;
	return item;
end

-- direction "term": the term is shown and the options are meanings.
-- direction "meaning": the reverse. nil: chosen at random.
-- `pool`, when given, is the list of entries the wrong options are taken
-- from instead of the whole vocabulary: a lesson session passes the words it
-- has introduced so far.
function Items.WordPick(courseId, lesson, entry, direction, pool)
	if not IsLesson(lesson) or not IsEntry(entry) then
		return nil;
	end
	if direction == nil then
		direction = ns.Random(2) == 1 and "term" or "meaning";
	end
	if direction ~= "term" and direction ~= "meaning" then
		return nil;
	end
	local side = direction == "term" and "meaning" or "term";

	local answer = entry[side];
	local options = { answer };
	local taken = { [ns.Text.Normalize(answer)] = true };
	local others = Others(lesson, entry, pool);
	for i = 1, #others do
		if #options >= MAX_PICKS then
			break;
		end
		local shown = others[i][side];
		local bare = ns.Text.Normalize(shown);
		if not taken[bare] then
			taken[bare] = true;
			options[#options + 1] = shown;
		end
	end
	if #options < 2 then
		return nil;
	end

	local item = New("wordpick", courseId, lesson, WordKey(lesson, entry));
	item.data = entry;
	item.direction = direction;
	item.options = Items.Shuffle(options);
	item.answer = answer;
	return item;
end

-- Pair matching around `entry` (or the lesson's first word when it is nil).
-- `pool`, when given, is the list of entries the other pairs are taken from,
-- first come first, instead of the whole vocabulary in a shuffled order.
function Items.Match(courseId, lesson, entry, pool)
	if not IsLesson(lesson) then
		return nil;
	end
	if entry == nil then
		entry = type(lesson.vocabulary) == "table" and lesson.vocabulary[1] or nil;
	end
	if not IsEntry(entry) then
		return nil;
	end

	-- No two pairs may look alike on either side, or the exercise has two
	-- right answers.
	local chosen = { entry };
	local terms = { [ns.Text.Normalize(entry.term)] = true };
	local meanings = { [ns.Text.Normalize(entry.meaning)] = true };
	local others;
	if type(pool) == "table" then
		others = {};
		for i = 1, #pool do
			if IsEntry(pool[i]) and pool[i].term ~= entry.term then
				others[#others + 1] = pool[i];
			end
		end
	else
		others = Others(lesson, entry);
	end
	for i = 1, #others do
		if #chosen >= MAX_PAIRS then
			break;
		end
		local term, meaning = ns.Text.Normalize(others[i].term), ns.Text.Normalize(others[i].meaning);
		if not terms[term] and not meanings[meaning] then
			terms[term] = true;
			meanings[meaning] = true;
			chosen[#chosen + 1] = others[i];
		end
	end
	if #chosen < MIN_PAIRS then
		return nil;
	end

	if type(pool) == "table" then
		-- The pool's order says which words to take, not where they stand.
		Items.Shuffle(chosen);
	end

	local item = New("match", courseId, lesson, "m:" .. lesson.id);
	item.pairs = chosen;
	return item;
end

-- Games --------------------------------------------------------------------------------

function Items.Sort(courseId, lesson, index)
	local sort = Entry(lesson, "sorts", index);
	if not sort or type(sort.buckets) ~= "table" or type(sort.items) ~= "table" then
		return nil;
	end
	local bucketCount, itemCount = #sort.buckets, #sort.items;
	if bucketCount < 2 or bucketCount > 4 or itemCount < 3 or itemCount > 10 then
		return nil;
	end
	local order = {};
	for i = 1, itemCount do
		local entry = sort.items[i];
		local bucket = type(entry) == "table" and entry.bucket or nil;
		if type(bucket) ~= "number" or bucket ~= math.floor(bucket) or bucket < 1 or bucket > bucketCount then
			return nil;
		end
		order[i] = i;
	end
	local item = New("sort", courseId, lesson, "sort:" .. lesson.id .. ":" .. IndexText(index));
	item.data = sort;
	item.order = Items.Shuffle(order);
	return item;
end

function Items.Spot(courseId, lesson, index)
	local spot = Entry(lesson, "spots", index);
	if not spot or type(spot.sentence) ~= "string" or type(spot.wrong) ~= "string" then
		return nil;
	end
	local words = Items.Words(spot.sentence);
	if #words > MAX_SPOT_WORDS then
		return nil;
	end
	local wanted = Items.Bare(spot.wrong);
	local wrongIndex, hits = nil, 0;
	for i = 1, #words do
		if Items.Bare(words[i]) == wanted then
			wrongIndex = i;
			hits = hits + 1;
		end
	end
	if hits ~= 1 then
		return nil;
	end
	local item = New("spot", courseId, lesson, "spot:" .. lesson.id .. ":" .. IndexText(index));
	item.data = spot;
	item.words = words;
	item.wrongIndex = wrongIndex;
	return item;
end

function Items.Build(courseId, lesson, index)
	local build = Entry(lesson, "builds", index);
	if not build or type(build.text) ~= "string" then
		return nil;
	end
	local words = Items.Words(build.text);
	if #words < MIN_BUILD_WORDS or #words > MAX_BUILD_WORDS then
		return nil;
	end
	local tiles = {};
	for i = 1, #words do
		tiles[i] = words[i];
	end
	if type(build.distractors) == "table" then
		for i = 1, #build.distractors do
			if type(build.distractors[i]) == "string" then
				tiles[#tiles + 1] = build.distractors[i];
			end
		end
	end
	Items.Shuffle(tiles);

	-- Never hand over the tiles already in the solved order.
	local solved = true;
	for i = 1, #words do
		if tiles[i] ~= words[i] then
			solved = false;
			break;
		end
	end
	if solved then
		tiles[1], tiles[2] = tiles[2], tiles[1];
	end

	local item = New("build", courseId, lesson, "build:" .. lesson.id .. ":" .. IndexText(index));
	item.data = build;
	item.tiles = tiles;
	return item;
end

-- Are the placed tiles the sentence? `placed` is an array of tile strings.
function Items.CheckBuild(buildData, placed)
	if type(buildData) ~= "table" or type(buildData.text) ~= "string" or type(placed) ~= "table" then
		return false;
	end
	return ns.Text.Normalize(table.concat(placed, " ")) == ns.Text.Normalize(buildData.text);
end

-- Teaching cards -----------------------------------------------------------------------

-- `lesson` may be nil for a card that belongs to no lesson (a summary).
function Items.Card(courseId, lesson, index, title, text, example, exampleMeaning)
	if not IsLesson(lesson) then
		lesson = nil;
	end
	local item = New("card", courseId, lesson, "card:" .. (lesson and lesson.id or "") .. ":" .. IndexText(index));
	item.title = title;
	item.text = text;
	item.example = example;
	item.exampleMeaning = exampleMeaning;
	return item;
end

-- A card that introduces vocabulary: up to Items.MAX_CARD_WORDS entries of
-- the lesson, each shown with its meaning and its example. `index` tells the
-- word cards of a lesson apart. nil when no entry can be shown.
function Items.WordCard(courseId, lesson, index, entries)
	if not IsLesson(lesson) or type(entries) ~= "table" then
		return nil;
	end
	local words = {};
	for i = 1, #entries do
		if #words >= Items.MAX_CARD_WORDS then
			break;
		end
		if IsEntry(entries[i]) then
			words[#words + 1] = entries[i];
		end
	end
	if #words == 0 then
		return nil;
	end
	local item = New("card", courseId, lesson, "card:" .. lesson.id .. ":w" .. IndexText(index));
	item.words = words;
	return item;
end
