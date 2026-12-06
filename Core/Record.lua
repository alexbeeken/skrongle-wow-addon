-- Record.lua: which ns.Journal calls an exercise result produces.
--
-- The exercise window hands every finished item to Record.Apply. The table of
-- "this kind of exercise is recorded like that" lives here, as plain data, so
-- it can be tested without a window (spec #31, section 12):
--
--   choice, claim, text, number   Journal.Answer with the question and its activity
--   sort, spot, build             Journal.Answer with no question, activity "sprint.<kind>"
--   wordpick, flashcard           one Journal.Review
--   match                         one Journal.Review per pair; the first pair
--                                 carries the effort points, the others 0
--   card                          Journal.Card
--
-- An item with record = false produces nothing.
--
-- Apply also counts a right answer toward retiring the exercise
-- (ns.Progress.CountRight): three right answers and it is not asked again.
--
-- Pure: nothing here touches saved data; ns.Journal and ns.Progress do.

local addonName, ns = ...

local Record = {};
ns.Record = Record;

local unpack = unpack or table.unpack;   -- luacheck: ignore 143 (Lua 5.3, in tests)

local QUIZ = { choice = true, claim = true, text = true, number = true };
local SPRINT = { sort = "sprint.sort", spot = "sprint.spot", build = "sprint.build" };
local WORD = { wordpick = true, flashcard = true };

-- Journal functions take at most six arguments. Steps are unpacked to this
-- length so a nil in the middle or at the end of args survives.
local MAX_ARGS = 6;

-- Returns an array of { fn = "Answer" | "Review" | "Card", args = { ... } }.
-- args may hold nils; read them by index, never with #.
function Record.Plan(item, result)
	local plan = {};
	if type(item) ~= "table" or item.record == false then
		return plan;
	end
	if type(result) ~= "table" then
		result = {};
	end
	local kind = item.kind;
	local correct = result.correct == true;

	if QUIZ[kind] then
		local question = type(item.data) == "table" and item.data or nil;
		plan[1] = { fn = "Answer", args = {
			item.course, item.lesson, question, question and question.activity or nil, result.answer, correct } };
	elseif SPRINT[kind] then
		plan[1] = { fn = "Answer", args = { item.course, item.lesson, nil, SPRINT[kind], result.answer or "", correct } };
	elseif WORD[kind] then
		local term = type(item.data) == "table" and item.data.term or nil;
		plan[1] = { fn = "Review", args = { item.course, item.lesson, term, correct } };
	elseif kind == "match" then
		local pairsList = type(item.pairs) == "table" and item.pairs or {};
		local misses = type(result.misses) == "table" and result.misses or {};
		for i = 1, #pairsList do
			local term = type(pairsList[i]) == "table" and pairsList[i].term or nil;
			local known = not (term ~= nil and misses[term]);
			-- One match exercise earns its points once: nil lets the journal
			-- use the normal amount, 0 adds nothing for the remaining pairs.
			local args = { item.course, item.lesson, term, known };
			if i > 1 then
				args[5] = 0;
			end
			plan[#plan + 1] = { fn = "Review", args = args };
		end
	elseif kind == "card" then
		plan[1] = { fn = "Card", args = { item.course } };
	end
	return plan;
end

-- Records the result through ns.Journal. Returns the plan it ran.
function Record.Apply(item, result)
	local plan = Record.Plan(item, result);
	for i = 1, #plan do
		local step = plan[i];
		ns.Journal[step.fn](unpack(step.args, 1, MAX_ARGS));
	end
	if #plan > 0 and item.kind ~= "card" and type(result) == "table" and result.correct == true then
		ns.Progress.CountRight(item.course, item.key);
	end
	return plan;
end
