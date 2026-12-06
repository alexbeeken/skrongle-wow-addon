-- Sync.lua: what the player is told about their answers reaching skrongle.com.
--
-- The addon cannot send anything. Answers to a course from skrongle.com are
-- kept in ns.db.journal (Core/Journal.lua); the game writes that to disk only
-- at /reload, logout or quit; a program outside the game then sends it and
-- fetches the course again, and that newer course says how far the site got
-- (course.ack). The addon reads it at the next /reload or login. This file
-- turns that state into lines of text. It changes nothing.
--
--   ns.Sync.Status(courseId) -> {
--       syncable = boolean,      the course came from skrongle.com
--       pending = n,             stored answers the site has not confirmed
--       acked = n,               highest answer number the site has confirmed for this install (0: none)
--       exportedAt = t or nil,   when the course was fetched from the site
--       ageDays = n or nil,      whole days since then (never below 0)
--       journalSize = n,         stored answers of all courses
--       level = "ok" | "warn" | "full",   ns.Journal.Status()
--   }
--     An unknown course gives syncable = false and zeros.
--   ns.Sync.Lines(courseId) -> array of { text = string, tone = "normal" | "good" | "warn" | "bad" }
--     Empty for an unknown course.
--   ns.Sync.Comma(n) -> string   a whole number with commas: "4,500"
--
-- At login, after the journal is reconciled, one line is printed when the
-- answer log is nearly full or full and a course from the site is installed.

local addonName, ns = ...

local L = ns.L;

local Sync = {};
ns.Sync = Sync;

local DAY = 86400;
local STALE_DAYS = 7;            -- from here on the player is told to fetch the course again

local function Whole(number)
	number = tonumber(number) or 0;
	if number ~= number then
		number = 0;
	end
	return math.floor(number + 0.0001);
end

function Sync.Comma(number)
	local digits = ("%d"):format(Whole(number));
	local sign, rest = digits:match("^(%-?)(%d+)$");
	local grouped = rest:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "");
	return sign .. grouped;
end

local function Count(number, one, many)
	number = Whole(number);
	return ("%s %s"):format(Sync.Comma(number), number == 1 and one or many);
end

function Sync.Status(courseId)
	local level, size = ns.Journal.Status();
	local status = { syncable = false, pending = 0, acked = 0, exportedAt = nil, ageDays = nil,
		journalSize = size, level = level };
	local course = ns.Course.Get(courseId);
	local db = ns.db;
	if not course or type(db) ~= "table" then
		return status;
	end
	status.syncable = course.source == "site";
	status.pending = ns.Journal.Pending(courseId);
	local acked = type(course.ack) == "table" and db.installId ~= nil and course.ack[db.installId] or nil;
	if type(acked) == "number" and acked == acked then
		status.acked = acked;
	end
	local exportedAt = course.exportedAt;
	if type(exportedAt) == "number" and exportedAt == exportedAt then
		status.exportedAt = exportedAt;
		-- A clock set back must not give "-1 days ago".
		status.ageDays = math.max(0, math.floor((ns.Now() - exportedAt) / DAY));
	end
	return status;
end

-- The line about a nearly full or full answer log, or nil.
local function LevelLine(status)
	if status.level == "warn" then
		return { text = (L["The answer log is nearly full (%s of %s). Sync soon."]):format(
			Sync.Comma(status.journalSize), Sync.Comma(ns.Journal.CAP)), tone = "warn" };
	elseif status.level == "full" then
		return { text = L["The answer log is full. New answers are not being saved for sync until you sync."], tone = "bad" };
	end
	return nil;
end

function Sync.Lines(courseId)
	local lines = {};
	if ns.Course.Get(courseId) == nil then
		return lines;
	end
	local status = Sync.Status(courseId);
	if not status.syncable then
		lines[1] = { text = L["This course lives on this computer only."], tone = "normal" };
		return lines;
	end

	if status.pending == 0 then
		lines[#lines + 1] = { text = L["Everything here has reached skrongle.com."], tone = "good" };
	else
		lines[#lines + 1] = { text = (L["%s waiting to sync."]):format(Count(status.pending, L["answer"], L["answers"])),
			tone = "normal" };
	end

	local age = status.ageDays;
	if age == 0 then
		lines[#lines + 1] = { text = L["Course updated today."], tone = "normal" };
	elseif age ~= nil and age < STALE_DAYS then
		lines[#lines + 1] = { text = (L["Course updated %s ago."]):format(Count(age, L["day"], L["days"])), tone = "normal" };
	elseif age ~= nil then
		lines[#lines + 1] = { text = (L["Course updated %s ago. Export it from skrongle.com and import it again to refresh it."]):format(
			Count(age, L["day"], L["days"])), tone = "warn" };
	end

	lines[#lines + 1] = LevelLine(status);
	return lines;
end

-- Registered after Core/Journal.lua's handler, so the journal has already
-- dropped what the site confirmed.
ns.On("PLAYER_LOGIN", function()
	if type(ns.db) ~= "table" then
		return;
	end
	local courses = ns.Course.List();
	for i = 1, #courses do
		if courses[i].source == "site" then
			local line = LevelLine(Sync.Status(courses[i].id));
			if line then
				ns.Print(line.text);
			end
			return;
		end
	end
end);
