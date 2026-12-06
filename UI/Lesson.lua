-- Lesson.lua: runs a lesson session (Core/Session.lua) in the exercise window.
--
-- A lesson is a list of steps: teaching cards for its rules and its words,
-- and exercises on what the cards before them taught (the order is decided
-- in Core/Session.lua).
-- This file shows them one after another, and when the last one is answered
-- it marks the lesson seen, records the run (which may pass the lesson) and
-- shows a summary. Leaving at any step pauses: the session stays in the
-- saved variable at ns.db.courses[courseId].session, so it survives a
-- /reload, and continues at the same step.
--
--   ns.Lesson.Start(courseId, lessonId) -> boolean   start from step 1 (replaces a paused session of that course)
--   ns.Lesson.Resume(courseId) -> boolean            continue the paused session of that course
--   ns.Lesson.HasPaused(courseId) -> session or nil  nil if none or stale (a stale session is deleted)
--   ns.Lesson.Pause()                                close the window, keep the session; prints nothing
--                                                    (unless that ends the lesson: then its outcome)
--   ns.Lesson.IsRunning() -> boolean                 a lesson step is on screen
--   ns.Lesson.Command() -> boolean                   "/skrongle lesson"
--
-- The window records every answer itself; nothing is recorded here except
-- the two lesson-level facts, through ns.Journal.Seen and ns.Journal.Run.
--
-- A step whose kind has no renderer cannot be shown. It is passed over
-- without counting as an answer, so the lesson can still be finished.
--
-- No frames are made here: everything on screen belongs to UI/Window.lua.

local addonName, ns = ...

local L = ns.L;

local Lesson = {};
ns.Lesson = Lesson;

local PAUSED = L["lesson paused. /skrongle lesson to continue."];

-- The session whose step is on screen: { course = id, session = session }.
-- nil while nothing of a lesson is shown (also during the summary).
local running;

-- courseId -> the lesson last finished without passing, since login.
-- "/skrongle lesson" offers it again before any other. After a /reload this
-- is empty, and the lesson to repeat is read from saved progress instead
-- (ns.Picker.RetryLesson: the first lesson taught but not passed).
local retry = {};

local function Whole(number)
	return math.floor((tonumber(number) or 0) + 0.0001);
end

-- The saved state of a course without creating it.
local function Stored(courseId)
	local courses = ns.db and ns.db.courses;
	local state = type(courses) == "table" and courseId ~= nil and courses[courseId] or nil;
	return type(state) == "table" and state or nil;
end

local function Forget(courseId, session)
	local state = Stored(courseId);
	if state and (session == nil or state.session == session) then
		state.session = nil;
	end
end

local function Header(session)
	return (L["Lesson: %s"]):format(type(session.title) == "string" and session.title or "");
end

-- Finishing ----------------------------------------------------------------------------

-- The last step is behind us. `inWindow` false: the player is leaving, so
-- the outcome goes to chat instead of a summary card.
local function Finish(courseId, session, inWindow)
	running = nil;
	local course = ns.Course.Get(courseId);
	local lesson = course and ns.Course.Lesson(courseId, session.lesson) or nil;
	if not lesson then
		Forget(courseId, session);
		return false;
	end

	ns.Journal.Seen(courseId, lesson.id);
	local s = ns.Session.Summary(session, course, lesson);
	ns.Journal.Run(courseId, lesson.id, s.answered, s.correct);
	Forget(courseId, session);

	-- A lesson passed by an earlier run stays passed, whatever this run was.
	local state = Stored(courseId);
	local rec = state and type(state.lessons) == "table" and state.lessons[lesson.id] or nil;
	local passed = s.passed or (type(rec) == "table" and rec.passed == true);
	retry[courseId] = (not passed) and lesson.id or nil;

	local title, text;
	if passed then
		title = L["Lesson passed"];
		text = (L["%d of %d right (%d%%). Its questions will now come up at NPCs and its words on nameplates."]):format(
			Whole(s.correct), Whole(s.answered), Whole(s.pct));
	else
		title = L["Not passed yet"];
		text = (L["%d of %d right (%d%%). You need %d%% over at least %d answers. Try it again when you are ready."]):format(
			Whole(s.correct), Whole(s.answered), Whole(s.pct), Whole(course.rules and course.rules.passPct or 70),
			Whole(s.needed));
	end

	local opened = false;
	if inWindow and not ns.Restricted() then
		local card = ns.Items.Card(courseId, nil, 0, title, text);
		card.record = false;
		local ok, result = pcall(ns.Window.Open, { item = card, header = Header(session) });
		opened = ok and result == true;
	end
	if not opened then
		ns.Print(("%s. %s"):format(title, text));   -- L-ok (layout only)
	end
	return true;
end

-- Showing a step -----------------------------------------------------------------------

-- Shows the session's current step, or finishes when none is left. Returns
-- false when the step could not be opened (combat); the session is kept.
local function Show(courseId, session)
	local item = ns.Session.Current(session);
	while item and not ns.Window.HasRenderer(item.kind) do
		ns.Session.Skip(session);
		item = ns.Session.Current(session);
	end
	if not item then
		return Finish(courseId, session, true);
	end

	local run = { course = courseId, session = session };
	running = run;
	local ok, opened = pcall(ns.Window.Open, {
		item = item,
		header = Header(session),
		progress = { index = session.index, total = #session.steps },
		onDone = function(result)
			if running ~= run then
				return;
			end
			ns.Session.Advance(session, result);
			-- Combat can begin between two steps. The window then closes by
			-- itself after this returns, without calling onLeave.
			if not Show(courseId, session) and Stored(courseId) and Stored(courseId).session == session then
				ns.Print(PAUSED);
			end
		end,
		onLeave = function(result)
			if running ~= run then
				return;
			end
			running = nil;
			-- Left on the feedback screen: the answer is recorded already,
			-- so the step counts and is not asked again.
			if result ~= nil then
				ns.Session.Advance(session, result);
				if ns.Session.IsDone(session) then
					Finish(courseId, session, false);
					return;
				end
			end
			ns.Print(PAUSED);
		end,
	});
	if ok and opened then
		return true;
	end
	if running == run then
		running = nil;
	end
	if not ok then
		error(opened, 0);
	end
	return false;
end

-- Public -------------------------------------------------------------------------------

-- True while a step of a lesson is on screen.
function Lesson.IsRunning()
	if running and not ns.Window.IsOpen() then
		-- The window was closed by someone else (ns.Window.Close).
		running = nil;
	end
	return running ~= nil;
end

-- The paused session of the course, or nil. Also returns the session while
-- it is on screen; ask IsRunning for that.
function Lesson.HasPaused(courseId)
	local state = Stored(courseId);
	if not state or state.session == nil then
		return nil;
	end
	if ns.Session.IsStale(state.session, ns.Course.Get(courseId)) then
		if not (running and running.session == state.session) then
			state.session = nil;
		end
		return nil;
	end
	return state.session;
end

-- Starts the lesson from its first step. A paused session of the same course
-- is replaced. False in combat, before login, or for an unknown lesson.
function Lesson.Start(courseId, lessonId)
	if ns.Restricted() then
		ns.Print(L["not during combat."]);
		return false;
	end
	local course = ns.Course.Get(courseId);
	local lesson = course and ns.Course.Lesson(courseId, lessonId) or nil;
	local state = lesson and ns.Progress.Course(courseId) or nil;
	if not state then
		return false;
	end
	local session = ns.Session.Build(course, lesson, state.recent);
	if not session then
		return false;
	end
	state.session = session;
	return Show(courseId, session);
end

-- Continues the paused session of the course at the step it stopped on.
function Lesson.Resume(courseId)
	if ns.Restricted() then
		ns.Print(L["not during combat."]);
		return false;
	end
	local session = Lesson.HasPaused(courseId);
	if not session then
		return false;
	end
	if Lesson.IsRunning() and running.session == session then
		return true;
	end
	return Show(courseId, session);
end

-- Closes the window and keeps the session. Says nothing in chat.
-- If the player is looking at the feedback of an answer at that moment, the
-- answer is recorded already: the step counts and is not asked again, as when
-- they leave on the feedback screen. If it was the last step, the lesson is
-- finished and its outcome goes to chat.
function Lesson.Pause()
	if not Lesson.IsRunning() then
		return;
	end
	local run = running;
	local result = ns.Window.Result(ns.Session.Current(run.session));
	running = nil;
	ns.Window.Close();
	if result ~= nil then
		ns.Session.Advance(run.session, result);
		if ns.Session.IsDone(run.session) then
			Finish(run.course, run.session, false);
		end
	end
end

-- "/skrongle lesson": continue the paused lesson, else repeat a lesson that
-- was finished without passing (the one just finished first, otherwise the
-- first such lesson of the course), else start the next new lesson.
function Lesson.Command()
	if ns.Restricted() then
		ns.Print(L["not during combat."]);
		return false;
	end
	local course = ns.Course.Active();
	if not course or not ns.db then
		ns.Print(L["no course is installed."]);
		return false;
	end
	if Lesson.IsRunning() then
		return true;
	end
	if Lesson.HasPaused(course.id) then
		return Lesson.Resume(course.id);
	end
	local again = retry[course.id];
	if not (again and ns.Course.Lesson(course.id, again)) then
		local header = ns.Picker.RetryLesson(course.id);
		again = header and header.id or nil;
	end
	if again and ns.Course.Lesson(course.id, again) then
		return Lesson.Start(course.id, again);
	end
	local header = ns.Picker.NextNewLesson(course.id);
	if not header then
		ns.Print(L["every lesson in this course has been taught."]);
		return false;
	end
	return Lesson.Start(course.id, header.id);
end
