-- Placement.lua: where a course may be started, and its placement test.
--
-- A learner who knows the beginning of a course may start further in
-- (ns.Progress.SetStart). This file says what there is to choose from, and
-- builds and marks the placement test, by skrongle.com's rules (its
-- "starting level" and placement.json).
--
--   ns.Placement.Units(courseId) -> { { title = string, lessons = { <header>, ... } }, ... }
--     The units of the course that have lessons, in order.
--   ns.Placement.CanChoose(courseId) -> boolean
--     The start of the course is chosen in the game and there is more than
--     one lesson to choose from.
--   ns.Placement.HasLevels(courseId) -> boolean
--     Also: its units are levels, and at least two of them have lessons.
--   ns.Placement.HasTest(courseId) -> boolean
--   ns.Placement.Build(courseId) -> test, or nil when nothing can be asked
--   ns.Placement.Current(test) -> item, index, total     nil when the test is over
--   ns.Placement.Answer(test, correct)
--   ns.Placement.Result(test) -> { title = <unit title>, lesson = <id of its first lesson>,
--                                  first = boolean,      -- it is the beginning of the course
--                                  parts = { { title = string, right = n, of = n }, ... } }
--
-- The test: every question is multiple choice (or true or false) and about
-- one level. A level with written questions is tested with those; every
-- other level draws `perUnit` of its own lessons' questions at random, anew
-- each time. A level with neither is not tested.
--
-- Marking: a level answered all right can be skipped; the first level with a
-- wrong answer is where to start. With every answer right it is the level
-- after the last one tested (or the last level). The levels are asked in
-- order, so the test ends with the first level that has a wrong answer:
-- nothing after it could change the result.
--
-- The items carry record = false: a placement test is never progress.
-- Nothing here touches saved data; randomness goes through ns.Random.

local addonName, ns = ...

local Placement = {};
ns.Placement = Placement;

local PICK = { ["choice.pick.text"] = true, ["claim.pick.text"] = true };

function Placement.Units(courseId)
	local units = {};
	local course = ns.Course.Get(courseId);
	if not course then
		return units;
	end
	local used = {};
	for i = 1, #course.units do
		local unit = { title = course.units[i].title, lessons = {} };
		local ids = course.units[i].lessons;
		for j = 1, #ids do
			local header = course.lessons[ids[j]];
			if header and not used[header.id] then
				used[header.id] = true;
				unit.lessons[#unit.lessons + 1] = header;
			end
		end
		if #unit.lessons > 0 then
			units[#units + 1] = unit;
		end
	end
	return units;
end

function Placement.CanChoose(courseId)
	return ns.Progress.CanSetStart(courseId) and #ns.Course.Lessons(courseId) > 1;
end

function Placement.HasLevels(courseId)
	local course = ns.Course.Get(courseId);
	return course ~= nil and course.levels == true and Placement.CanChoose(courseId) and #Placement.Units(courseId) >= 2;
end

function Placement.HasTest(courseId)
	local course = ns.Course.Get(courseId);
	return course ~= nil and course.placement ~= nil and Placement.HasLevels(courseId);
end

-- Building -----------------------------------------------------------------------------

local function Unrecorded(item)
	if item then
		item.record = false;
	end
	return item;
end

-- The written questions about the unit, as items.
local function Written(course, unit, unitIndex)
	local items = {};
	local list = course.placement.questions;
	for i = 1, #list do
		local q = list[i];
		if q.unit == unit.title then
			local question = {
				id = ("placement:%d:%d"):format(unitIndex, i), activity = "choice.pick.text",
				prompt = q.prompt, answer = q.answer, options = q.options,
			};
			items[#items + 1] = Unrecorded(ns.Items.Question(course.id, unit.lessons[1], question));
		end
	end
	return items;
end

-- `count` questions of the unit's lessons, at random: one from a lesson at a
-- time, the lessons in a shuffled order, so that few lessons are prepared
-- and the questions come from different ones.
local function Drawn(course, unit, count)
	local items = {};
	if count <= 0 then
		return items;
	end
	local order = {};
	for i = 1, #unit.lessons do
		order[i] = unit.lessons[i];
	end
	ns.Items.Shuffle(order);
	local used = {};
	local found = true;
	while #items < count and found do
		found = false;
		for i = 1, #order do
			local lesson = ns.Course.Lesson(course.id, order[i].id);
			local open = {};
			for j = 1, lesson and #lesson.quiz or 0 do
				local question = lesson.quiz[j];
				if PICK[question.activity] and not used[question.id] then
					open[#open + 1] = question;
				end
			end
			if #open > 0 then
				local question = open[ns.Random(#open)];
				used[question.id] = true;
				local item = Unrecorded(ns.Items.Question(course.id, lesson, question));
				if item then
					items[#items + 1] = item;
					found = true;
					if #items >= count then
						break;
					end
				end
			end
		end
	end
	return items;
end

function Placement.Build(courseId)
	if not Placement.HasTest(courseId) then
		return nil;
	end
	local course = ns.Course.Get(courseId);
	local units = Placement.Units(courseId);
	local test = { course = courseId, units = units, parts = {}, part = 1, at = 1, asked = 0, total = 0 };
	for i = 1, #units do
		local items = Written(course, units[i], i);
		if #items == 0 then
			items = Drawn(course, units[i], course.placement.perUnit);
		end
		if #items > 0 then
			test.parts[#test.parts + 1] = { unit = i, items = items, right = 0, wrong = 0 };
			test.total = test.total + #items;
		end
	end
	if #test.parts == 0 then
		return nil;
	end
	return test;
end

-- Taking -------------------------------------------------------------------------------

function Placement.Current(test)
	local part = type(test) == "table" and not test.over and test.parts[test.part] or nil;
	if not part then
		return nil;
	end
	return part.items[test.at], test.asked + 1, test.total;
end

function Placement.Answer(test, correct)
	local part = type(test) == "table" and not test.over and test.parts[test.part] or nil;
	if not part then
		return;
	end
	if correct == true then
		part.right = part.right + 1;
	else
		part.wrong = part.wrong + 1;
	end
	test.asked = test.asked + 1;
	test.at = test.at + 1;
	if test.at > #part.items then
		test.part, test.at = test.part + 1, 1;
		if part.wrong > 0 or test.part > #test.parts then
			test.over = true;
		end
	end
end

function Placement.Result(test)
	local units, parts = test.units, {};
	local place = nil;
	local last = 0;
	for i = 1, #test.parts do
		local part = test.parts[i];
		local answered = part.right + part.wrong;
		if answered > 0 then
			parts[#parts + 1] = { title = units[part.unit].title, right = part.right, of = answered };
			last = part.unit;
			if part.wrong > 0 and not place then
				place = part.unit;
			end
		end
	end
	if not place then
		place = math.min(#units, last + 1);
	end
	place = math.max(1, place);
	return { title = units[place].title, lesson = units[place].lessons[1].id, first = place == 1, parts = parts };
end
