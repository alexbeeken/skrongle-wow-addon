-- Summary.lua: the numbers and the lesson list the main panel shows.
--
--   ns.Summary.Course(courseId, now) -> table, or nil for an unknown course
--     {
--       id = string, title = string, source = "site" | "bundled",
--       lessonsTotal = n, lessonsSeen = n, lessonsPassed = n,   -- the total leaves out the skipped lessons
--       lessonsSkipped = n,      -- before the lesson the learner starts at, and never studied
--       wordsDue = n, wordsCollected = n,
--       goalPoints = n,          -- may be fractional; floor it for display
--       goalOf = n, streak = n,
--       resume = { lesson = id, title = string, index = n, total = n } or nil,   -- a paused lesson
--       nextLesson = { id = id, title = string } or nil,                          -- the next new lesson
--       retryLesson = { id = id, title = string } or nil,                         -- taught, not passed yet
--       unsynced = n,            -- ns.Journal.Pending: 0 for a bundled course
--       rows = { { unit = "A1" }, { lesson = id, title = string, state = <state>, mastery = 0..100 }, ... },
--     }
--   ns.Summary.State(courseId, lessonId, now) -> "new" | "seen" | "passed" | "mastered" | "practise" | "skipped"
--
-- rows lists the lessons in learning order, with a unit row before the first
-- lesson of each unit. Lessons no unit lists come last, under "More lessons"
-- when the course has units at all.
--
-- Pure and read-only: nothing is created in the saved variable.

local addonName, ns = ...

local L = ns.L;

local Summary = {};
ns.Summary = Summary;

Summary.OTHER_UNIT = L["More lessons"];

-- The saved state of a course without creating it.
local function Stored(courseId)
	local courses = ns.db and ns.db.courses;
	local state = type(courses) == "table" and courses[courseId] or nil;
	return type(state) == "table" and state or nil;
end

local function Record(courseId, lessonId)
	local state = Stored(courseId);
	local rec = state and type(state.lessons) == "table" and state.lessons[lessonId] or nil;
	return type(rec) == "table" and rec or nil;
end

function Summary.State(courseId, lessonId, now)
	if ns.Progress.IsSkipped(courseId, lessonId) then
		return "skipped";
	end
	local rec = Record(courseId, lessonId);
	if not rec or not rec.seen then
		return "new";
	end
	local passed = rec.passed == true;
	local mastery = ns.Progress.MasteryState(courseId, lessonId, now);
	if passed and mastery == "mastered" then
		return "mastered";
	elseif mastery == "needs-practice" then
		return "practise";
	elseif passed then
		return "passed";
	end
	return "seen";
end

-- The paused lesson of the course as the panel shows it, or nil.
local function Resume(course)
	local state = Stored(course.id);
	local session = state and state.session;
	if session == nil or ns.Session.IsStale(session, course) then
		return nil;
	end
	local total = #session.steps;
	local header = course.lessons[session.lesson];
	local title = type(session.title) == "string" and session.title or header.title;
	return { lesson = session.lesson, title = title, index = math.min(session.index, math.max(total, 1)), total = total };
end

local function Rows(course, now)
	local rows = {};
	local headers = ns.Course.Lessons(course.id);
	local unit = nil;           -- the unit the last row belongs to
	local anyUnit = false;
	for i = 1, #headers do
		local header = headers[i];
		local title = ns.Course.UnitOf(course.id, header.id);
		if title == "" and anyUnit then
			title = Summary.OTHER_UNIT;
		end
		if title ~= "" and title ~= unit then
			rows[#rows + 1] = { unit = title };
			anyUnit = true;
		end
		unit = title;
		rows[#rows + 1] = {
			lesson = header.id,
			title = header.title,
			state = Summary.State(course.id, header.id, now),
			mastery = math.floor(ns.Progress.Mastery(course.id, header.id, now) + 0.5),
		};
	end
	return rows;
end

function Summary.Course(courseId, now)
	local course = ns.Course.Get(courseId);
	if not course then
		return nil;
	end
	if now == nil then
		now = ns.Now();
	end
	local counts = ns.Progress.Summary(courseId, now);
	local points, of, streak = ns.Progress.Goal(courseId, now);
	local nextHeader = ns.Picker.NextNewLesson(courseId);
	local retryHeader = ns.Picker.RetryLesson(courseId);
	return {
		id = course.id,
		title = course.title,
		source = course.source,
		-- As on the site, the totals leave the skipped lessons out.
		lessonsTotal = counts.lessons - counts.skipped,
		lessonsSkipped = counts.skipped,
		lessonsSeen = counts.seen,
		lessonsPassed = counts.passed,
		wordsDue = #ns.Progress.DueWords(courseId, now),
		wordsCollected = counts.collected,
		goalPoints = points,
		goalOf = of,
		streak = streak,
		resume = Resume(course),
		nextLesson = nextHeader and { id = nextHeader.id, title = nextHeader.title } or nil,
		retryLesson = retryHeader and { id = retryHeader.id, title = retryHeader.title } or nil,
		unsynced = ns.Journal.Pending(courseId),
		rows = Rows(course, now),
	};
end
