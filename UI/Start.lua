-- Start.lua: where to start a course. A learner who knows the beginning picks
-- a level, or any lesson, to start at, or takes the placement test and lets
-- it choose. The rules are in Core/Progress.lua ("Where the learner starts")
-- and Core/Placement.lua.
--
--   ns.Start.Show() -> boolean   "/skrongle start" and the panel's hint: the window, for the active course
--   ns.Start.Hide()
--   ns.Start.IsShown() -> boolean
--
-- Shared with UI/Setup.lua, whose last step is the same chooser:
--   ns.Start.Attach(parent, host) -> view
--     Builds the chooser in `parent` (412 x 256). host = {
--       hide = function() end,          -- the placement test begins: get out of its way
--       show = function() end,          -- it is over (finished, left, or cut short by a fight)
--       changed = function(button) end, -- the buttons changed; `button` is where a controller should be
--     }
--     view.Refresh()          redraws for the active course
--     view.First() -> button  where the controller cursor should start
--     view.Reset()            back to the first view, and forgets the test result line
--
-- A choice takes effect when it is made. It only moves the start: nothing is
-- marked passed, and nothing the learner has done is lost.

local addonName, ns = ...

local L = ns.L;

local Start = {};
ns.Start = Start;

local Theme = ns.Theme;

local INNER, BODY_HEIGHT = 412, 256;
local WIDTH, HEIGHT = 460, 372;
local LIST_TOP = 62;             -- from the top of the chooser to the first tile
local TILE_HEIGHT, TILE_PITCH = 30, 34;
local LEVEL_ROWS, LEVEL_COLUMNS = 4, 2;
local LEVEL_WIDTH = 202;
local LESSON_ROWS = 5;
local BUTTON_HEIGHT = 22;

local counter = 0;               -- choosers built so far: every button needs a name of its own

local function Whole(number)
	return ("%d"):format(math.floor((tonumber(number) or 0) + 0.0001));
end

local function Plural(count, one, many)
	count = math.floor((tonumber(count) or 0) + 0.0001);
	return ("%d %s"):format(count, count == 1 and one or many);
end

-- "A2 · Regular preterite", or the title alone for a lesson no unit lists.
local function LessonName(courseId, header)
	local unit = ns.Course.UnitOf(courseId, header.id);
	if unit == "" then
		return header.title;
	end
	return ("%s  ·  %s"):format(unit, header.title);   -- L-ok (layout only)
end

-- The start moved: everything that shows lessons, totals or words follows.
local function Moved()
	ns.Panel.Refresh();
	if ns.Status then
		ns.Status.Refresh();
	end
	if ns.Plates then
		ns.Plates.Refresh();
	end
end

-- The placement test ---------------------------------------------------------------------

local function ResultCard(courseId, result)
	local lines = {};
	for i = 1, #result.parts do
		local part = result.parts[i];
		lines[#lines + 1] = (L["%s: %s of %s right."]):format(part.title, Whole(part.right), Whole(part.of));
	end
	lines[#lines + 1] = "";
	if result.first then
		lines[#lines + 1] = L["You start at the beginning of the course."];
	else
		-- luacheck: push ignore 631
		lines[#lines + 1] = (L["The lessons before %s are skipped. Nothing is marked as passed, and you can choose another start at any time."]):format(result.title);
		-- luacheck: pop
	end
	local title = result.first and L["Start at the beginning"] or (L["Start at %s"]):format(result.title);
	local card = ns.Items.Card(courseId, nil, 0, title, table.concat(lines, "\n"));
	if card then
		card.record = false;
	end
	return card;
end

-- Runs the test for the course in the exercise window. Returns false when it
-- could not begin (a fight, or nothing to ask).
local function RunTest(view, courseId)
	if ns.Restricted() then
		ns.Print(L["not during combat."]);
		return false;
	end
	local test = ns.Placement.Build(courseId);
	if not test then
		ns.Print(L["this course has no placement test."]);
		return false;
	end
	local host = view.host;
	-- Back to the chooser once the exercise window has gone.
	local function Back()
		C_Timer.After(0, host.show);
	end
	local Step;
	Step = function()
		local item, index, total = ns.Placement.Current(test);
		if not item then
			local result = ns.Placement.Result(test);
			ns.Progress.SetStart(courseId, (not result.first) and result.lesson or nil);
			view.result = result.first and L["Placement test: start at the beginning."]
				or (L["Placement test: start at %s."]):format(result.title);
			view.mode = nil;
			Moved();
			local card = ResultCard(courseId, result);
			return card ~= nil and ns.Window.Open({ item = card, header = L["Placement test"], onDone = Back, onLeave = Back });
		end
		return ns.Window.Open({
			item = item,
			header = L["Placement test"],
			progress = { index = index, total = total },
			onDone = function(result)
				ns.Placement.Answer(test, type(result) == "table" and result.correct == true);
				-- A fight can begin between two questions: the window then
				-- closes by itself and the test is over, with nothing changed.
				if not Step() then
					Back();
				end
			end,
			onLeave = function()
				ns.Print(L["placement test stopped. Nothing was changed."]);
				Back();
			end,
		});
	end;
	host.hide();
	if not Step() then
		host.show();
		return false;
	end
	return true;
end

-- The chooser ----------------------------------------------------------------------------

local function Choose(view, lessonId, button)
	local course = ns.Course.Active();
	if not course then
		return;
	end
	local first = ns.Course.Lessons(course.id)[1];
	ns.Progress.SetStart(course.id, (first and first.id ~= lessonId) and lessonId or nil);
	view.result = nil;
	Moved();
	view.Refresh();
	view.host.changed(button);
end

function Start.Attach(parent, host)
	counter = counter + 1;
	local prefix = ("SkrongleStart%d"):format(counter);
	local view = { host = host };
	local levelButtons, lessonButtons = {}, {};
	local levelLessons, lessonIds = {}, {};      -- what each button stands for
	local page = 1;

	local prompt = Theme.Label(parent, "GameFontHighlight", INNER);
	prompt:SetPoint("TOP", 0, 0);
	prompt:SetMaxLines(1);
	prompt:SetText(L["Where do you want to start?"]);
	local status = Theme.Label(parent, "GameFontHighlightSmall", INNER);
	status:SetPoint("TOP", 0, -22);
	status:SetMaxLines(2);
	status:SetTextColor(Theme.Color("muted"));
	-- In place of the tiles when there is nothing to choose.
	local none = Theme.Label(parent, "GameFontHighlight", INNER - 40);
	none:SetPoint("TOP", 0, -(LIST_TOP + 30));
	none:SetMaxLines(4);
	none:SetTextColor(Theme.Color("muted"));

	for i = 1, LEVEL_ROWS * LEVEL_COLUMNS do
		local index = i;
		local column, row = (i - 1) % LEVEL_COLUMNS, math.floor((i - 1) / LEVEL_COLUMNS);
		local button = Theme.Option(parent, ("%sLevel%d"):format(prefix, i), LEVEL_WIDTH, TILE_HEIGHT);
		button:SetPoint("TOPLEFT", column * (INNER - LEVEL_WIDTH), -(LIST_TOP + row * TILE_PITCH));
		button:SetScript("OnClick", function()
			if levelLessons[index] then
				Choose(view, levelLessons[index], button);
			end
		end);
		levelButtons[i] = button;
	end
	for i = 1, LESSON_ROWS do
		local index = i;
		local button = Theme.Option(parent, ("%sLesson%d"):format(prefix, i), INNER, TILE_HEIGHT);
		button:SetPoint("TOPLEFT", 0, -(LIST_TOP + (i - 1) * TILE_PITCH));
		button:SetScript("OnClick", function()
			if lessonIds[index] then
				Choose(view, lessonIds[index], button);
			end
		end);
		lessonButtons[i] = button;
	end

	local testButton = Theme.Button(parent, prefix .. "TestButton", 190, BUTTON_HEIGHT);
	testButton:SetPoint("BOTTOMLEFT", 0, 0);
	testButton:SetText(L["Take the placement test"]);
	testButton:SetScript("OnClick", function()
		local course = ns.Course.Active();
		if course then
			RunTest(view, course.id);
		end
	end);
	-- From the levels to the list of lessons and back.
	local modeButton = Theme.Button(parent, prefix .. "ModeButton", 130, BUTTON_HEIGHT);
	modeButton:SetPoint("BOTTOMRIGHT", 0, 0);
	local prevButton = Theme.ArrowButton(parent, prefix .. "PrevButton", "prev");
	prevButton:SetPoint("BOTTOMLEFT", 0, -3);
	local pageText = Theme.Label(parent, "GameFontHighlightSmall", 110);
	pageText:SetPoint("LEFT", prevButton, "RIGHT", 4, 0);
	pageText:SetTextColor(Theme.Color("muted"));
	pageText:SetMaxLines(1);
	local nextButton = Theme.ArrowButton(parent, prefix .. "NextButton", "next");
	nextButton:SetPoint("LEFT", pageText, "RIGHT", 4, 0);
	prevButton:SetScript("OnClick", function()
		page = page - 1;
		view.Refresh();
		host.changed(nextButton);
	end);
	nextButton:SetScript("OnClick", function()
		page = page + 1;
		view.Refresh();
		host.changed(prevButton);
	end);

	-- The page of the lesson list that shows the lesson.
	local function PageOf(headers, lessonId)
		for i = 1, #headers do
			if headers[i].id == lessonId then
				return math.ceil(i / LESSON_ROWS);
			end
		end
		return 1;
	end

	modeButton:SetScript("OnClick", function()
		local course = ns.Course.Active();
		if view.mode == "lessons" then
			view.mode = "levels";
		else
			view.mode = "lessons";
			local headers = course and ns.Course.Lessons(course.id) or {};
			page = PageOf(headers, course and ns.Progress.Start(course.id) or nil);
		end
		view.Refresh();
		host.changed(view.First());
	end);

	local function StatusText(course, headers, start)
		if not ns.Placement.CanChoose(course.id) then
			return "";
		end
		local text;
		if start == nil then
			text = L["You start at the beginning."];
		else
			local skipped = ns.Progress.Summary(course.id, ns.Now()).skipped;
			text = (L["You start at: %s. Skipped before it: %s."]):format(LessonName(course.id, course.lessons[start]),
				Plural(skipped, L["lesson"], L["lessons"]));
		end
		if view.result then
			text = view.result .. "\n" .. text;
		end
		return text;
	end

	function view.Reset()
		view.mode, view.result = nil, nil;
	end

	function view.First()
		if view.shown == "levels" then
			for i = 1, #levelButtons do
				if levelButtons[i]:IsShown() then
					return levelButtons[i];
				end
			end
		elseif view.shown == "lessons" then
			return lessonButtons[1];
		end
		return nil;
	end

	function view.Refresh()
		local course = ns.Course.Active();
		local can = course ~= nil and ns.Placement.CanChoose(course.id);
		local levels = can and ns.Placement.HasLevels(course.id);
		local mode = nil;
		if can then
			mode = (levels and view.mode ~= "lessons") and "levels" or "lessons";
		end
		view.shown = mode;
		local headers = course and ns.Course.Lessons(course.id) or {};
		local start = course and ns.Progress.Start(course.id) or nil;
		local chosen = start or (headers[1] and headers[1].id) or nil;

		status:SetText(course and StatusText(course, headers, start) or "");
		none:SetShown(not can);
		if not course then
			none:SetText(L["No course is installed."]);
		elseif course.source == "site" then
			none:SetText(L["This course comes from skrongle.com. Choose its level there, then bring the course in again."]);
		elseif not can then
			none:SetText(L["This course starts at its first lesson."]);
		end

		local units = mode == "levels" and ns.Placement.Units(course.id) or {};
		for i = 1, #levelButtons do
			local unit, button = units[i], levelButtons[i];
			levelLessons[i] = unit and unit.lessons[1].id or nil;
			if unit then
				local detail = i == 1 and L["from the beginning"] or Plural(#unit.lessons, L["lesson"], L["lessons"]);
				button:SetText(("%s  ·  %s"):format(unit.title, detail));   -- L-ok (layout only)
				Theme.SetSelected(button, levelLessons[i] == chosen);
			end
			button:SetShown(unit ~= nil);
		end

		local pageCount = math.max(1, math.ceil(#headers / LESSON_ROWS));
		page = math.max(1, math.min(pageCount, page));
		for i = 1, LESSON_ROWS do
			local header = mode == "lessons" and headers[(page - 1) * LESSON_ROWS + i] or nil;
			local button = lessonButtons[i];
			lessonIds[i] = header and header.id or nil;
			if header then
				button:SetText(LessonName(course.id, header));
				Theme.SetSelected(button, header.id == chosen);
			end
			button:SetShown(header ~= nil);
		end

		local paged = mode == "lessons";
		prevButton:SetShown(paged);
		nextButton:SetShown(paged);
		pageText:SetShown(paged);
		prevButton:SetEnabled(page > 1);
		nextButton:SetEnabled(page < pageCount);
		pageText:SetText((L["Page %s of %s"]):format(Whole(page), Whole(pageCount)));
		testButton:SetShown(mode == "levels" and ns.Placement.HasTest(course.id));
		modeButton:SetShown(levels == true);
		modeButton:SetText(mode == "lessons" and L["Levels"] or L["Pick a lesson"]);
	end

	return view;
end

-- The window -----------------------------------------------------------------------------

local frame, popup, view, courseLine, doneButton;

local function Build()
	frame = CreateFrame("Frame", "SkrongleStart", UIParent);
	frame:SetSize(WIDTH, HEIGHT);
	frame:SetPoint("CENTER", UIParent, "CENTER", 0, 40);
	frame:SetFrameStrata("HIGH");
	frame:SetToplevel(true);
	frame:SetClampedToScreen(true);
	frame:EnableMouse(true);
	frame:Hide();
	Theme.Panel(frame);
	Theme.Title(frame, L["Where to start"]);

	courseLine = Theme.Label(frame, "GameFontNormal", INNER);
	courseLine:SetPoint("TOP", 0, -38);
	courseLine:SetMaxLines(1);
	courseLine:SetTextColor(Theme.Color("gold"));

	local body = CreateFrame("Frame", nil, frame);
	body:SetSize(INNER, BODY_HEIGHT);
	body:SetPoint("TOP", 0, -62);

	-- The controller's B button presses a button with "CloseButton" in its name.
	doneButton = Theme.Button(frame, "SkrongleStartCloseButton", 110, BUTTON_HEIGHT);
	doneButton:SetPoint("BOTTOMRIGHT", -24, 20);
	doneButton:SetText(L["Done"]);
	doneButton:SetScript("OnClick", Start.Hide);
	local exitButton = Theme.CloseButton(frame, "SkrongleStartExitButton");
	exitButton:SetScript("OnClick", Start.Hide);

	view = Start.Attach(body, {
		hide = Start.Hide,
		show = function()
			if not ns.Window.IsOpen() then
				Start.Show(true);
			end
		end,
		changed = function(button)
			if popup and frame:IsShown() then
				popup.Update(button);
			end
		end,
	});
	popup = ns.Panel.Popup(frame, Start.Hide, function()
		return view.First() or doneButton;
	end);
end

function Start.IsShown()
	return frame ~= nil and frame:IsShown();
end

function Start.Hide()
	if frame and frame:IsShown() then
		frame:Hide();
		popup.Hidden();
	end
end

-- `keep`: coming back from the placement test, with its result line.
function Start.Show(keep)
	if not ns.db then
		return false;
	end
	if not frame then
		Build();
	end
	if keep ~= true then
		view.Reset();
	end
	local course = ns.Course.Active();
	frame:SetScale(ns.Panel.Scale(WIDTH, HEIGHT));
	courseLine:SetText(course and course.title or "");
	view.Refresh();
	if not frame:IsShown() then
		frame:Show();
		frame:Raise();
		popup.Shown();
	end
	popup.Update(view.First() or doneButton);
	return true;
end
