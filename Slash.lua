-- Slash commands: /skrongle and /sk.
--
-- The command word may be typed in any case. What follows it keeps its case,
-- because course ids are exact.

local addonName, ns = ...

local L = ns.L;

local RESET_SECONDS = 30;

-- The reset waiting to be confirmed: { course = id, at = time }.
local resetAsked;

local function Trim(text)
	return (text:gsub("^%s+", ""):gsub("%s+$", ""));
end

local function Whole(number)
	return ("%d"):format(math.floor((tonumber(number) or 0) + 0.0001));
end

local function Plural(count, one, many)
	count = math.floor((tonumber(count) or 0) + 0.0001);
	return ("%d %s"):format(count, count == 1 and one or many);
end

local HELP = {
	L["/skrongle - open or close the Skrongle panel"],
	L["/skrongle lesson - continue your paused lesson, or start the next one"],
	L["/skrongle on - questions and nameplate words on"],
	L["/skrongle off - no questions, no nameplate words"],
	L["/skrongle course - list your courses"],
	L["/skrongle course <id> - study that course"],
	L["/skrongle status - open the status window: progress, statistics and the on and off switches"],
	L["/skrongle stats - your progress in a line"],
	L["/skrongle sync - whether your answers have reached skrongle.com"],
	L["/skrongle settings - open the settings page"],
	L["/skrongle set - list every setting; /skrongle set <name> <value> changes one"],
	L["/skrongle setup - show the introduction again"],
	L["/skrongle start - choose the level or lesson you start at, or take the placement test"],
	L["/skrongle import - how to bring in a course from skrongle.com; /skrongle import paste opens the box to paste it into"],
	L["/skrongle test - show an exercise from your course now (nothing is recorded)"],
	L["/skrongle test <kind> - show one kind of exercise, for example: /skrongle test card"],
	L["/skrongle flight - show the lesson offer you get on a flight path"],
	L["/skrongle reset - erase your progress in the active course on this computer"],
	L["/skrongle debug - print version, timings and sizes, to paste into a bug report"],
};

-- A course id for chat. Ids are keys and are not sanitised when a course is
-- registered, so a "|" in one is doubled here before it is printed.
local function Id(id)
	return ns.Text.Sanitize(tostring(id), 64);
end

local function PrintHelp()
	ns.Print(L["commands:"]);
	for i = 1, #HELP do
		print("  " .. HELP[i]);   -- L-ok (layout only)
	end
end

-- on, off --------------------------------------------------------------------------------

-- ns.Print puts the addon's name in front: "Skrongle: on."
local function SetEnabled(on)
	ns.Settings.Set("enabled", on);
	if on then
		ns.Print(L["on."]);
	else
		ns.Print(L["off. No questions, no nameplate words."]);
	end
end

-- course ---------------------------------------------------------------------------------

local function Courses(id)
	if id == "" then
		local courses = ns.Course.List();
		local active = ns.Course.Active();
		if #courses == 0 then
			ns.Print(L["no course is installed."]);
			return;
		end
		ns.Print(L["courses:"]);
		for i = 1, #courses do
			local course = courses[i];
			print(("  %s - %s%s"):format(Id(course.id), course.title,   -- L-ok (layout only)
				(active and active.id == course.id) and L["  (active)"] or ""));
		end
		return;
	end
	if not ns.Course.Get(id) or not ns.Settings.Set("activeCourse", id) then
		ns.Print(L["No course with that id. Type /skrongle course to list them."]);
		return;
	end
	ns.Print((L["Now studying %s."]):format(ns.Course.Get(id).title));
end

-- stats ----------------------------------------------------------------------------------

local function Stats()
	local course = ns.Course.Active();
	local s = course and ns.Summary.Course(course.id, ns.Now()) or nil;
	if not s then
		ns.Print(L["no course is installed."]);
		return;
	end
	ns.Print((L["%s: %s of %s passed, %s collected (%s due), today %s / %s, streak %s."]):format(
		s.title, Whole(s.lessonsPassed), Plural(s.lessonsTotal, L["lesson"], L["lessons"]),
		Plural(s.wordsCollected, L["word"], L["words"]), Whole(s.wordsDue),
		Whole(s.goalPoints), Whole(s.goalOf), Plural(s.streak, L["day"], L["days"])));
end

-- sync -----------------------------------------------------------------------------------
-- The lines of the panel's sync area, in chat.

local function SyncCommand()
	local course = ns.Course.Active();
	if not course then
		ns.Print(L["no course is installed."]);
		return;
	end
	local lines = ns.Sync.Lines(course.id);
	for i = 1, #lines do
		ns.Print(lines[i].text);
	end
	if ns.Sync.Status(course.id).pending > 0 then
		ns.Print(L["Type /reload to save now."]);
	end
end

-- set ------------------------------------------------------------------------------------

local TRUE = { on = true, ["true"] = true, yes = true, ["1"] = true };
local FALSE = { off = true, ["false"] = true, no = true, ["0"] = true };

local function Shown(def)
	local value = ns.Settings.Get(def.key);
	if def.kind == "boolean" then
		return value and "on" or "off";   -- L-ok (the words "/skrongle set" takes, as typed)
	elseif def.kind == "course" then
		return Id(value);
	elseif def.percent then
		return Whole(value * 100 + 0.5) .. "%";
	end
	if def.zero and value < 0.5 then
		return def.zero;
	end
	return Whole(value + 0.5);
end

local function Range(def)
	if def.kind == "boolean" then
		return L["on or off"];
	elseif def.kind == "course" then
		return L["a course id"];
	elseif def.percent then
		return (L["%s to %s"]):format(Whole(def.min * 100 + 0.5), Whole(def.max * 100 + 0.5));
	end
	return (L["%s to %s"]):format(Whole(def.min), Whole(def.max));
end

local function SetCommand(argument)
	local name, value = argument:match("^(%S*)%s*(.-)$");
	local list = ns.Settings.LIST;
	if name == "" then
		ns.Print(L["settings (change one with /skrongle set <name> <value>):"]);
		for i = 1, #list do
			local def = list[i];
			print(("  %s = %s  -  %s (%s)"):format(def.name, Shown(def), def.label, Range(def)));   -- L-ok (layout only)
		end
		return;
	end
	local def = ns.Settings.Find(name);
	if not def then
		ns.Print(L["No setting with that name. Type /skrongle set to list them."]);
		return;
	end
	local ok = false;
	if def.kind == "boolean" then
		local word = value:lower();
		if TRUE[word] or FALSE[word] then
			ok = ns.Settings.Set(def.key, TRUE[word] == true);
		end
	elseif def.kind == "course" then
		ok = ns.Course.Get(value) ~= nil and ns.Settings.Set(def.key, value);
	else
		local number = tonumber((value:gsub("%%$", "")));
		if number and number == number then
			-- Text size is typed in percent.
			ok = ns.Settings.Set(def.key, def.percent and number / 100 or number);
		end
	end
	if ok then
		ns.Print(("%s = %s"):format(def.name, Shown(def)));   -- L-ok (layout only)
	else
		ns.Print((L["%s takes %s."]):format(def.name, Range(def)));
	end
end

-- reset ----------------------------------------------------------------------------------
-- Local only: what skrongle.com already holds cannot be taken back from here.

-- Erases the progress of the course on this computer and says so. Also the
-- counts of right answers, so retired questions are asked again.
-- For "/skrongle reset confirm" and the Reset button of the settings page.
function ns.EraseProgress(courseId)
	local course = ns.Course.Get(courseId);
	if not course or not ns.db or type(ns.db.courses) ~= "table" then
		return false;
	end
	-- A lesson on screen belongs to the progress that is going away.
	if ns.Lesson and ns.Lesson.IsRunning() then
		ns.Window.Close();
	end
	ns.db.courses[course.id] = nil;
	ns.Journal.Forget(course.id);
	if ns.Plates then
		ns.Plates.Refresh();
	end
	if ns.Panel then
		ns.Panel.Refresh();
	end
	if ns.Status then
		ns.Status.Refresh();
	end
	ns.Print(L["Progress erased."]);
	if course.source == "site" then
		ns.Print(L["Progress already on skrongle.com is not touched: it returns the next time the course is loaded or imported."]);
	end
	return true;
end

local function Reset(argument)
	local course = ns.Course.Active();
	if not course then
		ns.Print(L["no course is installed."]);
		return;
	end
	local fromSite = course.source == "site";
	if argument:lower() ~= "confirm" then
		resetAsked = { course = course.id, at = ns.Now() };
		ns.Print((L["This erases your progress in %s on this computer. Type /skrongle reset confirm within %s seconds."]):format(
			course.title, Whole(RESET_SECONDS)));
		if fromSite then
			ns.Print(L["Progress already on skrongle.com is not touched: it returns the next time the course is loaded or imported."]);
		end
		return;
	end
	local asked = resetAsked;
	resetAsked = nil;
	if not asked or asked.course ~= course.id or ns.Now() - asked.at > RESET_SECONDS or ns.Now() < asked.at then
		ns.Print(L["Nothing was erased. Type /skrongle reset first, then /skrongle reset confirm within 30 seconds."]);
		return;
	end
	ns.EraseProgress(course.id);
end

-- debug ---------------------------------------------------------------------------------
-- What a bug report needs, and nothing that identifies the player: no
-- character or realm name, and only the first four characters of the install id.

local function Ms(value)
	if type(value) ~= "number" or value ~= value then
		return nil;
	end
	return ("%.1f"):format(value);
end

local function Version()
	local read = type(C_AddOns) == "table" and C_AddOns.GetAddOnMetadata or GetAddOnMetadata;
	if type(read) == "function" then
		local ok, version = pcall(read, addonName, "Version");
		if ok and type(version) == "string" and version ~= "" then
			return ns.Text.Sanitize(version, 40);
		end
	end
	return "?";
end

-- Memory the addon holds, in KB, or nil when the client will not say.
local function MemoryKB()
	if type(UpdateAddOnMemoryUsage) ~= "function" or type(GetAddOnMemoryUsage) ~= "function" then
		return nil;
	end
	local ok, kb = pcall(function()
		UpdateAddOnMemoryUsage();
		return GetAddOnMemoryUsage(addonName);
	end);
	if ok and not (issecretvalue ~= nil and issecretvalue(kb)) and type(kb) == "number" and kb == kb then
		return kb;
	end
	return nil;
end

local function Debug()
	local db = ns.db;
	if type(db) ~= "table" then
		ns.Print(L["not loaded yet."]);
		return;
	end
	local timings = ns.Debug;
	local install = type(db.installId) == "string" and db.installId:sub(1, 4):gsub("[^%w]", "?") or "?";
	ns.Print(L["debug:"]);
	print("  " .. (L["version %s, schema %s, install %s…"]):format(Version(), Whole(db.schema), install));   -- L-ok (layout only)
	local courses = ns.Course.List();
	local active = ns.Course.Active();
	if #courses == 0 then
		print("  " .. L["no course is installed."]);   -- L-ok (layout only)
	end
	for i = 1, #courses do
		local course = courses[i];
		local lessons = Plural(#ns.Course.Lessons(course.id), L["lesson"], L["lessons"]);
		local ms = Ms(timings.loadMs[course.id]);
		local line = ms and (L["course %s: %s, loaded in %s ms"]):format(Id(course.id), lessons, ms)
			or (L["course %s: %s, load time not measured"]):format(Id(course.id), lessons);
		print("  " .. line .. ((active and active.id == course.id) and L["  (active)"] or ""));   -- L-ok (layout only)
	end
	local login = Ms(timings.loginMs);
	print("  " .. (login and (L["login: %s ms"]):format(login) or L["login: not measured"]));   -- L-ok (layout only)
	print("  " .. (L["slowest lesson preparation: %s ms"]):format(Ms(timings.prepareMaxMs) or "0.0"));   -- L-ok (layout only)
	print("  " .. (L["journal: %s of %s events"]):format(Whole(ns.Journal.Count()), Whole(ns.Journal.CAP)));   -- L-ok (layout only)
	local inUse, made = 0, 0;
	if ns.Plates and type(ns.Plates.Count) == "function" then
		inUse, made = ns.Plates.Count();
	end
	print("  " .. (L["nameplate words in use: %s (%s made)"]):format(Whole(inUse), Whole(made)));   -- L-ok (layout only)
	local kb = MemoryKB();
	print("  " .. (kb and (L["memory: %s KB"]):format(Whole(kb + 0.5)) or L["memory: not available"]));   -- L-ok (layout only)
end

-- import ---------------------------------------------------------------------------------
-- "/skrongle import" shows the instructions, "paste" opens the window the
-- export is pasted into, "list" and "remove <id>" manage what was imported.

local function ImportCommand(argument)
	local action, id = argument:match("^(%S*)%s*(.-)$");
	action = action:lower();
	if action == "paste" then
		ns.ImportWindow.Show();
	elseif action == "list" then
		local list = ns.Import.List();
		if #list == 0 then
			ns.Print(L["no imported courses. Type /skrongle import for how to bring one in."]);
			return;
		end
		ns.Print(L["imported courses:"]);
		for i = 1, #list do
			print(("  %s - %s"):format(Id(list[i].id), list[i].title));   -- L-ok (layout only)
		end
	elseif action == "remove" then
		if ns.Import.Remove(id) then
			ns.Print((L["%s is removed. It is gone from the game the next time the interface loads (/reload)."]):format(Id(id)));
		else
			ns.Print(L["no imported course has that id. /skrongle import list shows them."]);
		end
	else
		ns.Guide.Show();
	end
end

-- The command ----------------------------------------------------------------------------

SLASH_SKRONGLE1 = "/skrongle";
SLASH_SKRONGLE2 = "/sk";
SlashCmdList["SKRONGLE"] = function(message)
	local command, argument = Trim(message or ""):match("^(%S*)%s*(.-)$");
	command = command:lower();
	if command == "" then
		ns.Panel.Toggle();
	elseif command == "lesson" then
		ns.Lesson.Command();
	elseif command == "test" then
		ns.Window.Test(argument ~= "" and argument:lower() or nil);
	elseif command == "on" then
		SetEnabled(true);
	elseif command == "off" then
		SetEnabled(false);
	elseif command == "course" then
		Courses(argument);
	elseif command == "stats" then
		Stats();
	elseif command == "sync" then
		SyncCommand();
	elseif command == "status" then
		ns.Status.Show();
	elseif command == "settings" then
		ns.Settings.Open();
	elseif command == "set" then
		SetCommand(argument);
	elseif command == "setup" then
		ns.Setup.Show();
	elseif command == "start" then
		ns.Start.Show();
	elseif command == "import" then
		ImportCommand(argument);
	elseif command == "flight" then
		ns.Flight.ShowOffer();
	elseif command == "reset" then
		Reset(argument);
	elseif command == "debug" then
		Debug();
	else
		PrintHelp();
	end
end;
