-- Journal.lua: the one door through which the learner's activity is recorded.
--
-- The UI calls Journal.Answer, Seen, Run, Review and Card when something
-- happens. Each applies the change to local progress (ns.Progress) and, for a
-- course that came from skrongle.com, appends an event to ns.db.journal (spec
-- #31, section 6). The companion tool reads that list from the saved-variables
-- file and uploads it; the site answers through the next course export, whose
-- `ack` says how far it got. At login Reconcile rebuilds local progress from a
-- newer export and drops the events the site has accepted.
--
-- Only this file writes ns.db.journal and ns.db.seq. Events hold nothing but
-- strings, numbers and booleans.

local addonName, ns = ...

local Journal = {};
ns.Journal = Journal;

Journal.CAP = 5000;      -- events kept at most; past this, new ones are dropped
Journal.WARN = 4500;     -- the panel starts warning here

local MAX_ANSWER_BYTES = 200;

local callbacks = {};

-- Small helpers ------------------------------------------------------------------------

local function Num(value)
	if type(value) == "number" and value == value then
		return value;
	end
	return nil;
end

-- The saved variable once it is loaded, with the two fields this file owns
-- in a usable shape (the file may have been edited by hand).
local function Db()
	local db = ns.db;
	if type(db) ~= "table" then
		return nil;
	end
	if type(db.journal) ~= "table" then
		db.journal = {};
	end
	if Num(db.seq) == nil then
		db.seq = 0;
	end
	return db;
end

local function Changed()
	for i = 1, #callbacks do
		pcall(callbacks[i]);
	end
end

-- Highest seq of this install that the site has accepted for the course.
local function Ack(course, db)
	local ack = type(course.ack) == "table" and db.installId ~= nil and course.ack[db.installId] or nil;
	return Num(ack) or 0;
end

-- True when the saved variable is loaded and the course has that lesson.
-- Anything else is not recorded: progress would not change and the site
-- would reject the event.
local function Usable(courseId, lessonId)
	return Db() ~= nil and type(lessonId) == "string" and ns.Course.Lesson(courseId, lessonId) ~= nil;
end

-- Appending ----------------------------------------------------------------------------

-- Stores the event if the course is journalled and there is room. True if stored.
local function Append(courseId, event, now)
	local db = Db();
	local course = ns.Course.Get(courseId);
	if not db or not course or course.source ~= "site" then
		return false;
	end
	if #db.journal >= Journal.CAP then
		return false;
	end
	-- seq only ever grows, also across an emptied journal.
	db.seq = db.seq + 1;
	event.seq = db.seq;
	event.at = now;
	event.course = courseId;
	table.insert(db.journal, event);
	return true;
end

-- Recording ----------------------------------------------------------------------------

-- One answered exercise. `question` is the question table of a quiz question,
-- nil for a sort, spot or build; `activity` is the question's activity or
-- "sprint.sort", "sprint.spot", "sprint.build". Returns the newly collected terms.
function Journal.Answer(courseId, lessonId, question, activity, given, correct)
	local collected = {};
	if Usable(courseId, lessonId) then
		local now = ns.Now();
		if type(question) ~= "table" then
			question = nil;
		end
		if type(activity) ~= "string" then
			activity = question and type(question.activity) == "string" and question.activity or "";
		end
		correct = correct == true;
		collected = ns.Progress.RecordAnswer(courseId, lessonId, question, correct, now, ns.Progress.PointsFor(activity));
		Append(courseId, {
			kind = "answer", lesson = lessonId,
			q = question and type(question.id) == "string" and question.id or nil,
			activity = activity,
			answer = ns.Text.Truncate(ns.Text.Unescape(tostring(given or "")), MAX_ANSWER_BYTES),
			correct = correct,
		}, now);
	end
	Changed();
	return collected;
end

-- The learner was taught the lesson. Returns true when this passed it. A
-- lesson that was already seen is not recorded again.
function Journal.Seen(courseId, lessonId)
	local passedNow = false;
	if Usable(courseId, lessonId) then
		local state = ns.db.courses and ns.db.courses[courseId];
		local rec = type(state) == "table" and type(state.lessons) == "table" and state.lessons[lessonId] or nil;
		if not (type(rec) == "table" and rec.seen) then
			local now = ns.Now();
			passedNow = ns.Progress.MarkSeen(courseId, lessonId, now);
			Append(courseId, { kind = "seen", lesson = lessonId }, now);
		end
	end
	Changed();
	return passedNow;
end

-- One finished run of a lesson's exercises. Returns passedNow, pct. A run
-- with nothing answered is ignored.
function Journal.Run(courseId, lessonId, answered, correct)
	local passedNow, pct = false, 0;
	answered = Num(answered) or 0;
	correct = Num(correct) or 0;
	if answered > 0 and Usable(courseId, lessonId) then
		local now = ns.Now();
		passedNow, pct = ns.Progress.RecordRun(courseId, lessonId, answered, correct, now);
		Append(courseId, { kind = "run", lesson = lessonId, answered = answered, correct = correct }, now);
	end
	Changed();
	return passedNow, pct;
end

-- One reviewed word (flashcard, word pick, one pair of a match). `points` is
-- optional; pair matching passes 0 for every pair after the first.
function Journal.Review(courseId, lessonId, term, known, points)
	if type(term) == "string" and Usable(courseId, lessonId) then
		local now = ns.Now();
		known = known == true;
		ns.Progress.ReviewWord(courseId, lessonId, term, known, now, points);
		Append(courseId, { kind = "review", lesson = lessonId, term = ns.Text.Unescape(term), known = known }, now);
	end
	Changed();
end

-- A teaching card was read: effort points only. The site has nothing to
-- replay for it, so there is no event.
function Journal.Card(courseId)
	if Db() and ns.Course.Get(courseId) then
		ns.Progress.AddPoints(courseId, ns.Progress.POINTS.card, ns.Now());
	end
	Changed();
end

-- Status -------------------------------------------------------------------------------

-- Stored events of that course, or of all courses when courseId is nil.
function Journal.Count(courseId)
	local db = Db();
	if not db then
		return 0;
	end
	if courseId == nil then
		return #db.journal;
	end
	local count = 0;
	for i = 1, #db.journal do
		local e = db.journal[i];
		if type(e) == "table" and e.course == courseId then
			count = count + 1;
		end
	end
	return count;
end

-- Returns level, count: "full" at the cap, "warn" close to it, else "ok".
function Journal.Status()
	local count = Journal.Count();
	if count >= Journal.CAP then
		return "full", count;
	elseif count >= Journal.WARN then
		return "warn", count;
	end
	return "ok", count;
end

-- Stored events of that course the site has not accepted yet. 0 for a
-- bundled or unknown course.
function Journal.Pending(courseId)
	local db = Db();
	local course = ns.Course.Get(courseId);
	if not db or not course or course.source ~= "site" then
		return 0;
	end
	local ack = Ack(course, db);
	local count = 0;
	for i = 1, #db.journal do
		local e = db.journal[i];
		if type(e) == "table" and e.course == courseId and (Num(e.seq) or 0) > ack then
			count = count + 1;
		end
	end
	return count;
end

-- Registers fn to be called after every recording call and after Reconcile
-- and Forget.
function Journal.OnChange(fn)
	if type(fn) == "function" then
		callbacks[#callbacks + 1] = fn;
	end
end

-- Drops every stored event of that course. seq is not reset.
function Journal.Forget(courseId)
	local db = Db();
	if db and courseId ~= nil then
		local kept = {};
		for i = 1, #db.journal do
			local e = db.journal[i];
			if not (type(e) == "table" and e.course == courseId) then
				kept[#kept + 1] = e;
			end
		end
		db.journal = kept;
	end
	Changed();
end

-- Reconciling at login -----------------------------------------------------------------

-- The event in the form Progress replays: course strings in memory have
-- their pipes doubled, events carry the original text.
local function ForReplay(e)
	if e.kind ~= "review" or type(e.term) ~= "string" or not e.term:find("|", 1, true) then
		return e;
	end
	local copy = {};
	for key, value in pairs(e) do
		copy[key] = value;
	end
	copy.term = e.term:gsub("|", "||");
	return copy;
end

-- For every site course: rebuild local progress when the pack is a different
-- export (replaying the events the site has not accepted), then drop the
-- events it has accepted. Events of courses that are not installed stay: the
-- course may come back. Also lifts ns.db.seq to the highest number in use
-- (see below). Calling it twice changes nothing the second time.
function Journal.Reconcile()
	local db = Db();
	if not db then
		return;
	end
	local courses = ns.Course.List();

	-- The counter never falls behind a number that is already taken. A saved
	-- file restored from an older backup keeps its install id but has a lower
	-- seq than the site has accepted: without this, new events would get
	-- numbers at or below the ack, be taken for accepted at the next login and
	-- be dropped without ever reaching the site. The same holds for a stored
	-- event numbered above the counter (a file edited by hand). A fresh install
	-- has a new id, so no ack names it and nothing changes.
	local floor = db.seq;
	for i = 1, #db.journal do
		local e = db.journal[i];
		local seq = type(e) == "table" and Num(e.seq) or nil;
		if seq and seq > floor then
			floor = seq;
		end
	end

	-- course id -> acknowledged seq, for the site courses that are installed
	local acks = {};
	for i = 1, #courses do
		local course = courses[i];
		if course.source == "site" then
			local ack = Ack(course, db);
			acks[course.id] = ack;
			if ack > floor then
				floor = ack;
			end
			if ns.Progress.NeedsRebuild(course) then
				local events = {};
				for j = 1, #db.journal do
					local e = db.journal[j];
					if type(e) == "table" and e.course == course.id and (Num(e.seq) or 0) > ack then
						events[#events + 1] = ForReplay(e);
					end
				end
				ns.Progress.Rebuild(course, events);
			end
		end
	end

	local kept = {};
	for i = 1, #db.journal do
		local e = db.journal[i];
		local ack = type(e) == "table" and e.course ~= nil and acks[e.course] or nil;
		local seq = type(e) == "table" and Num(e.seq) or nil;
		if not (ack and seq and seq <= ack) then
			kept[#kept + 1] = e;
		end
	end
	db.journal = kept;
	db.seq = floor;

	local now = ns.Now();
	for i = 1, #courses do
		ns.Progress.PruneRecent(courses[i].id, now);
	end
	Changed();
end

ns.On("PLAYER_LOGIN", Journal.Reconcile);
