-- Grade.lua: checks answers, and builds the answer tiles a controller player
-- picks from instead of typing.
--
--   Grade.Text(question, given)        -> correct, note     typed answers (spec #31, section 7)
--   Grade.Choice(question, given)      -> correct           pick one, true or false
--   Grade.ParseNumber(text, unit)      -> number or nil
--   Grade.Number(question, given)      -> correct           typed numbers, also "2;3" lists
--   Grade.TextTiles(lesson, question)  -> array of strings, or nil
--   Grade.NumberTiles(lesson, question)-> array of strings, or nil
--
-- `question` is a prepared quiz question from ns.Course (fields answer,
-- accepted, tolerance, unit). Pure: no WoW API, randomness only through
-- ns.Items.Shuffle.

local addonName, ns = ...

local L = ns.L;

local Grade = {};
ns.Grade = Grade;

local ACCENT_NOTE = L["Check the accents."];
local MAX_TILES, MIN_TILES = 6, 3;
local TERM_LENGTH_SPAN = 3;      -- a vocabulary term may differ this much in length from the answer
local EPSILON = 1e-9;
local MINUS = "\226\136\146";    -- U+2212, the minus sign a phone keyboard types

local TEXT_ACTIVITY = "text-answer.type.text";
local NUMBER_ACTIVITY = "quantity.type.text";

-- Text ---------------------------------------------------------------------------------

-- The normalised answer and accepted answers of a question.
local function Targets(question)
	local targets = {};
	if type(question) ~= "table" then
		return targets;
	end
	if type(question.answer) == "string" then
		targets[#targets + 1] = ns.Text.Normalize(question.answer);
	end
	if type(question.accepted) == "table" then
		for i = 1, #question.accepted do
			if type(question.accepted[i]) == "string" then
				targets[#targets + 1] = ns.Text.Normalize(question.accepted[i]);
			end
		end
	end
	return targets;
end

-- Right when the normalised answer equals the answer or an accepted answer.
-- A wrong answer that differs only by accents is still wrong, with a note.
function Grade.Text(question, given)
	if type(given) ~= "string" or ns.Text.Trim(given) == "" then
		return false, nil;
	end
	local mine = ns.Text.Normalize(given);
	local targets = Targets(question);
	for i = 1, #targets do
		if targets[i] == mine then
			return true, nil;
		end
	end
	local plain = ns.Text.StripAccents(mine);
	for i = 1, #targets do
		if ns.Text.StripAccents(targets[i]) == plain then
			return false, ACCENT_NOTE;
		end
	end
	return false, nil;
end

function Grade.Choice(question, given)
	if type(question) ~= "table" or type(question.answer) ~= "string" or type(given) ~= "string" then
		return false;
	end
	return ns.Text.Normalize(given) == ns.Text.Normalize(question.answer);
end

-- Numbers ------------------------------------------------------------------------------

local function Finite(n)
	if type(n) ~= "number" or n ~= n or n == math.huge or n == -math.huge then
		return nil;
	end
	return n;
end

-- Reads "12", "-0.5", ".5", "3/4", "75%", "2^10", "x = 4", "5 cm" (with unit
-- "cm"). nil for anything else.
function Grade.ParseNumber(text, unit)
	if type(text) == "number" then
		return Finite(text);
	end
	if type(text) ~= "string" then
		return nil;
	end
	text = ns.Text.Trim(text):gsub(MINUS, "-"):gsub("%s+", "");
	if type(unit) == "string" then
		unit = unit:gsub("%s+", "");
		if unit ~= "" and #text >= #unit and ns.Text.Lower(text:sub(-#unit)) == ns.Text.Lower(unit) then
			text = text:sub(1, #text - #unit);
		end
	end
	if text:find("^%a=") then
		text = text:sub(3);
	end
	if text:find("^%-?%d+%.?%d*$") or text:find("^%-?%.%d+$") then
		return Finite(tonumber(text));
	end
	local top, bottom = text:match("^(%-?%d+)/(%d+)$");
	if top then
		top, bottom = tonumber(top), tonumber(bottom);
		if not top or not bottom or bottom == 0 then
			return nil;
		end
		return Finite(top / bottom);
	end
	local percent = text:match("^(%-?%d+%.?%d*)%%$");
	if percent then
		percent = tonumber(percent);
		return percent and Finite(percent / 100) or nil;
	end
	local base, power = text:match("^(%-?%d+%.?%d*)%^(%d+)$");
	if base then
		base, power = tonumber(base), tonumber(power);
		if not base or not power then
			return nil;
		end
		return Finite(base ^ power);
	end
	return nil;
end

-- The numbers of "2; 3", sorted; nil when a part is not a number. Blank parts
-- (a trailing ";") are skipped.
local function ParseList(text, unit)
	local numbers = {};
	for part in (text .. ";"):gmatch("([^;]*);") do
		if part:find("%S") then
			local n = Grade.ParseNumber(part, unit);
			if not n then
				return nil;
			end
			numbers[#numbers + 1] = n;
		end
	end
	table.sort(numbers);
	return numbers;
end

function Grade.Number(question, given)
	if type(question) ~= "table" or type(question.answer) ~= "string" or type(given) ~= "string" then
		return false;
	end
	local tolerance = (type(question.tolerance) == "number" and question.tolerance > 0 and question.tolerance or 0) + EPSILON;
	if question.answer:find(";", 1, true) then
		local wanted = ParseList(question.answer, question.unit);
		local mine = ParseList(given, question.unit);
		if not wanted or not mine or #wanted == 0 or #wanted ~= #mine then
			return false;
		end
		for i = 1, #wanted do
			if math.abs(wanted[i] - mine[i]) > tolerance then
				return false;
			end
		end
		return true;
	end
	local wanted = Grade.ParseNumber(question.answer, question.unit);
	local mine = Grade.ParseNumber(given, question.unit);
	if not wanted or not mine then
		return false;
	end
	return math.abs(wanted - mine) <= tolerance;
end

-- Tiles --------------------------------------------------------------------------------

-- Collects up to six strings, skipping one whose normal form is already there.
local function Bank()
	local tiles, taken = {}, {};
	local function Add(candidate)
		if #tiles >= MAX_TILES or type(candidate) ~= "string" then
			return;
		end
		local form = ns.Text.Normalize(candidate);
		if form == "" or taken[form] then
			return;
		end
		taken[form] = true;
		tiles[#tiles + 1] = candidate;
	end
	return tiles, Add;
end

-- The answer without its accents, or nil when it has none. StripAccents only
-- knows lowercase letters, so an answer in capitals is lowered first.
local function Unaccented(answer)
	local plain = ns.Text.StripAccents(answer);
	if plain ~= answer then
		return plain;
	end
	local lower = ns.Text.Lower(answer);
	plain = ns.Text.StripAccents(lower);
	if plain ~= lower then
		return plain;
	end
	return nil;
end

-- Answer tiles for a typed answer: the answer, the answer without accents,
-- then answers of the lesson's other typed questions (shortest first) and
-- vocabulary terms of about the same length. A tile other than the first two
-- is never one that would be graded right. Shuffled. nil when fewer than three
-- can be found (the renderer then shows the text box).
function Grade.TextTiles(lesson, question)
	if type(question) ~= "table" or type(question.answer) ~= "string" or question.answer == "" then
		return nil;
	end
	local answer = question.answer;
	local tiles, Add = Bank();
	Add(answer);
	Add(Unaccented(answer));

	local quiz = type(lesson) == "table" and type(lesson.quiz) == "table" and lesson.quiz or {};
	local others = {};
	for i = 1, #quiz do
		local other = quiz[i];
		if type(other) == "table" and other ~= question and other.id ~= question.id
			and other.activity == TEXT_ACTIVITY and type(other.answer) == "string" then
			others[#others + 1] = { text = other.answer, at = i };
		end
	end
	-- Shortest first; quiz order among equals (table.sort alone is not stable).
	table.sort(others, function(a, b)
		if #a.text ~= #b.text then
			return #a.text < #b.text;
		end
		return a.at < b.at;
	end);
	for i = 1, #others do
		if not Grade.Text(question, others[i].text) then
			Add(others[i].text);
		end
	end

	local vocabulary = type(lesson) == "table" and type(lesson.vocabulary) == "table" and lesson.vocabulary or {};
	for i = 1, #vocabulary do
		local term = type(vocabulary[i]) == "table" and vocabulary[i].term or nil;
		if type(term) == "string" and math.abs(#term - #answer) <= TERM_LENGTH_SPAN
			and not Grade.Text(question, term) then
			Add(term);
		end
	end

	if #tiles < MIN_TILES then
		return nil;
	end
	return ns.Items.Shuffle(tiles);
end

-- A number as tile text: whole numbers without a decimal point, others as %g
-- (with more digits when %g would round the value away).
local function NumberText(n)
	if n == 0 then
		return "0";
	end
	if n == math.floor(n) and math.abs(n) < 1e15 then
		return ("%.0f"):format(n);
	end
	local text = ("%g"):format(n);
	if tonumber(text) ~= n then
		text = ("%.14g"):format(n);
	end
	return text;
end

-- Answer tiles for a typed number: the answer n, then n + 1, n - 1, -n,
-- n * 10, n * 2 and the answers of the lesson's other number questions. A tile
-- other than the first is never one that would be graded right (a tolerance
-- can make n + 1 right). Shuffled. nil for a list answer ("2;3"), an answer
-- that is not a number, or fewer than three tiles.
function Grade.NumberTiles(lesson, question)
	if type(question) ~= "table" or type(question.answer) ~= "string" or question.answer:find(";", 1, true) then
		return nil;
	end
	local n = Grade.ParseNumber(question.answer, question.unit);
	if not n then
		return nil;
	end
	local first = NumberText(n);
	-- The right tile must be graded right, or the question cannot be answered.
	if not Grade.Number(question, first) then
		return nil;
	end
	local tiles, taken = { first }, { [first] = true };
	local function Add(value)
		if #tiles >= MAX_TILES or not Finite(value) then
			return;
		end
		local text = NumberText(value);
		if taken[text] or Grade.Number(question, text) then
			return;
		end
		taken[text] = true;
		tiles[#tiles + 1] = text;
	end
	Add(n + 1);
	Add(n - 1);
	if n ~= 0 then
		Add(-n);
	end
	Add(n * 10);
	Add(n * 2);

	local quiz = type(lesson) == "table" and type(lesson.quiz) == "table" and lesson.quiz or {};
	for i = 1, #quiz do
		local other = quiz[i];
		if type(other) == "table" and other ~= question and other.id ~= question.id
			and other.activity == NUMBER_ACTIVITY and type(other.answer) == "string"
			and not other.answer:find(";", 1, true) then
			Add(Grade.ParseNumber(other.answer, other.unit));
		end
	end

	if #tiles < MIN_TILES then
		return nil;
	end
	return ns.Items.Shuffle(tiles);
end
