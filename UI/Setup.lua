-- Setup.lua: the first-run setup. Three steps, shown once, a few seconds
-- after the first login: how much Skrongle should ask, which course, and a
-- sample question.
--
--   ns.Setup.Show()       "/skrongle setup": shows it again, from step 1
--   ns.Setup.IsShown() -> boolean
--
-- A choice takes effect when it is made (through ns.Settings.Set, so the
-- settings page and everything else follow). "Skip setup", Escape and the
-- controller's B end the setup and keep whatever was chosen so far; on a
-- fresh install that is the defaults. Either way settings.setupDone becomes
-- true and the setup never comes back by itself.
--
-- The setup is never on screen during a fight: it waits for the fight to end,
-- and hides for the length of one that starts while it is open. While the
-- sample question is up the setup steps aside and returns after it.
--
-- No account, plan or web address is mentioned here (spec #31, rule 7).

local addonName, ns = ...

local L = ns.L;

local Setup = {};
ns.Setup = Setup;

local Theme = ns.Theme;

local WIDTH, HEIGHT = 460, 360;
local INNER = 412;
local STEPS = 3;
local LOGIN_DELAY = 3;           -- seconds after login
local WINDOW_POLL = 0.25;        -- seconds between looks at the sample question
local COURSE_ROWS = 4;
local GATES = { "gates.trainer", "gates.auction", "gates.quest", "gates.flight" };

local PACES = {
	{ id = "casual", title = L["Casual"],
		text = L["Words on enemy nameplates and a lesson offer when you fly. NPCs never make you wait."] },
	{ id = "committed", title = L["Committed"],
		text = L["All of that, and a question before trainers, the auction house, quest turn-ins and flights."] },
};

local frame, popup;
local stepText, dots, backButton, nextButton, skipButton;
local bodies = {};               -- [step] = Frame
local paceButtons = {};          -- [i] = Button, in PACES order
local courseButtons = {};        -- [i] = Button
local courseIds = {};            -- [i] = the course the button stands for
local coursePrev, courseNext, coursePageText, courseEmpty;
local tryButton;
local step = 1;
local coursePage = 1;
local waiting = false;           -- to come (back) on screen when the fight or the sample is over
local tried = false;

local function Whole(number)
	return ("%d"):format(math.floor((tonumber(number) or 0) + 0.0001));
end

local function Saved()
	return ns.db and ns.db.settings;
end

-- Step 1: pace ---------------------------------------------------------------------------

local function ChoosePace(id)
	local settings = Saved();
	settings.pace = id;
	for i = 1, #GATES do
		ns.Settings.Set(GATES[i], id == "committed");
	end
end

-- A wide tile with a title and a line or two under it.
local function ChoiceButton(parent, name, title, text)
	local button = Theme.Option(parent, name, INNER, 78);
	local heading = Theme.Label(button, "GameFontHighlightLarge", INNER - 32);
	heading:SetPoint("TOPLEFT", 16, -12);
	heading:SetJustifyH("LEFT");
	heading:SetMaxLines(1);
	heading:SetText(title);
	local detail = Theme.Label(button, "GameFontHighlightSmall", INNER - 32);
	detail:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -6);
	detail:SetJustifyH("LEFT");
	detail:SetMaxLines(3);
	detail:SetTextColor(Theme.Color("muted"));
	detail:SetText(text);
	return button;
end

local function BuildPace(body)
	local prompt = Theme.Label(body, "GameFontHighlight", INNER);
	prompt:SetPoint("TOP", 0, 0);
	prompt:SetText(L["How much should Skrongle ask of you?"]);
	for i = 1, #PACES do
		local pace = PACES[i];
		local button = ChoiceButton(body, ("SkrongleSetupPace%d"):format(i), pace.title, pace.text);
		button:SetPoint("TOP", 0, -(28 + (i - 1) * 88));
		button:SetScript("OnClick", function()
			ChoosePace(pace.id);
			Setup.Refresh();
			popup.Aim(nextButton);
		end);
		paceButtons[i] = button;
	end
end

local function FillPace()
	local pace = Saved().pace;
	for i = 1, #PACES do
		Theme.SetSelected(paceButtons[i], PACES[i].id == pace);
	end
end

-- Step 2: course -------------------------------------------------------------------------

local function CoursePages(count)
	return math.max(1, math.ceil(count / COURSE_ROWS));
end

local function BuildCourse(body)
	local prompt = Theme.Label(body, "GameFontHighlight", INNER);
	prompt:SetPoint("TOP", 0, 0);
	prompt:SetText(L["Which course do you want to study?"]);
	for i = 1, COURSE_ROWS do
		local index = i;
		local button = Theme.Option(body, ("SkrongleSetupCourse%d"):format(i), INNER, 30);
		button:SetPoint("TOP", 0, -(28 + (i - 1) * 34));
		button:SetScript("OnClick", function()
			if courseIds[index] then
				ns.Settings.Set("activeCourse", courseIds[index]);
				Setup.Refresh();
				popup.Aim(nextButton);
			end
		end);
		courseButtons[i] = button;
	end
	courseEmpty = Theme.Label(body, "GameFontHighlight", INNER);
	courseEmpty:SetPoint("TOP", 0, -60);
	courseEmpty:SetTextColor(Theme.Color("muted"));
	courseEmpty:SetText(L["No course is installed."]);

	-- Only with more courses than fit.
	local pagerTop = -(28 + COURSE_ROWS * 34 + 4);
	coursePrev = Theme.ArrowButton(body, "SkrongleSetupCoursePrevButton", "prev");
	coursePrev:SetPoint("TOPRIGHT", body, "TOP", -60, pagerTop + 3);
	coursePrev:SetScript("OnClick", function()
		coursePage = coursePage - 1;
		Setup.Refresh();
		popup.Update(courseNext);
	end);
	courseNext = Theme.ArrowButton(body, "SkrongleSetupCourseNextButton", "next");
	courseNext:SetPoint("TOPLEFT", body, "TOP", 60, pagerTop + 3);
	courseNext:SetScript("OnClick", function()
		coursePage = coursePage + 1;
		Setup.Refresh();
		popup.Update(coursePrev);
	end);
	coursePageText = Theme.Label(body, "GameFontHighlightSmall", 110);
	coursePageText:SetPoint("TOP", body, "TOP", 0, pagerTop - 5);
	coursePageText:SetTextColor(Theme.Color("muted"));
	coursePageText:SetMaxLines(1);

	local note = Theme.Label(body, "GameFontHighlightSmall", INNER);
	note:SetPoint("BOTTOM", 0, 0);
	note:SetMaxLines(2);
	note:SetTextColor(Theme.Color("muted"));
	note:SetText(L["More courses appear here after you import them. Type /skrongle import for how."]);
end

local function FillCourse()
	local courses = ns.Course.List();
	local active = ns.Course.Active();
	local pageCount = CoursePages(#courses);
	coursePage = math.max(1, math.min(pageCount, coursePage));
	for i = 1, COURSE_ROWS do
		local course = courses[(coursePage - 1) * COURSE_ROWS + i];
		local button = courseButtons[i];
		courseIds[i] = course and course.id or nil;
		if course then
			local count = #ns.Course.Lessons(course.id);
			local noun = count == 1 and L["lesson"] or L["lessons"];
			button:SetText(("%s  ·  %s %s"):format(course.title, Whole(count), noun));   -- L-ok (layout only)
			Theme.SetSelected(button, active ~= nil and active.id == course.id);
			button:Show();
		else
			button:Hide();
		end
	end
	courseEmpty:SetShown(#courses == 0);
	local many = pageCount > 1;
	coursePrev:SetShown(many);
	courseNext:SetShown(many);
	coursePageText:SetShown(many);
	coursePrev:SetEnabled(coursePage > 1);
	courseNext:SetEnabled(coursePage < pageCount);
	coursePageText:SetText((L["Page %s of %s"]):format(Whole(coursePage), Whole(pageCount)));
end

-- The page of the course list that shows the active course.
local function ActiveCoursePage()
	local courses = ns.Course.List();
	local active = ns.Course.Active();
	for i = 1, #courses do
		if active and courses[i].id == active.id then
			return math.ceil(i / COURSE_ROWS);
		end
	end
	return 1;
end

-- The button of the chosen course, if it is on this page.
local function ActiveCourseButton()
	local active = ns.Course.Active();
	for i = 1, COURSE_ROWS do
		if active and courseIds[i] == active.id then
			return courseButtons[i];
		end
	end
	return courseButtons[1];
end

-- Step 3: try it -------------------------------------------------------------------------

local Appear;                    -- defined below

-- Looks again every quarter second until the setup may be on screen.
local function Wait()
	if waiting then
		return;
	end
	waiting = true;
	local function Look()
		if not waiting then
			return;
		end
		if ns.InCombat() or ns.Window.IsOpen() then
			C_Timer.After(WINDOW_POLL, Look);
			return;
		end
		waiting = false;
		Appear();
	end
	C_Timer.After(WINDOW_POLL, Look);
end

local function Try()
	if ns.InCombat() then
		return;
	end
	-- The sample takes the middle of the screen: step aside until it is done.
	Setup.Hide();
	if ns.Window.Test() then
		tried = true;
		Wait();
	else
		Appear();
	end
end

local function BuildTry(body)
	local prompt = Theme.Label(body, "GameFontHighlight", INNER);
	prompt:SetPoint("TOP", 0, 0);
	prompt:SetText(L["Here is what a question looks like."]);
	tryButton = Theme.Button(body, "SkrongleSetupTryButton", 200, 24);
	tryButton:SetPoint("TOP", 0, -44);
	tryButton:SetText(L["Try one"]);
	tryButton:SetScript("OnClick", Try);
	local quiet = Theme.Label(body, "GameFontHighlightSmall", INNER);
	quiet:SetPoint("TOP", tryButton, "BOTTOM", 0, -10);
	quiet:SetTextColor(Theme.Color("muted"));
	quiet:SetText(L["Nothing you answer here is recorded."]);
	local note = Theme.Label(body, "GameFontHighlightSmall", INNER);
	note:SetPoint("BOTTOM", 0, 0);
	note:SetMaxLines(3);
	note:SetTextColor(Theme.Color("muted"));
	-- luacheck: push ignore 631
	note:SetText(L["Open Skrongle any time from the addon list by the minimap, or by typing /skrongle. Everything you chose here can be changed in its settings."]);
	-- luacheck: pop
end

-- The frame ------------------------------------------------------------------------------

local function Finish(openPanel)
	local settings = Saved();
	if settings then
		settings.setupDone = true;
	end
	waiting = false;
	Setup.Hide();
	if openPanel then
		ns.Panel.Show();
	end
end

local function Go(to)
	step = math.max(1, math.min(STEPS, to));
	if step == 2 then
		coursePage = ActiveCoursePage();
	end
	Setup.Refresh();
	if step == 1 then
		popup.Aim(Saved().pace == "committed" and paceButtons[2] or paceButtons[1]);
	elseif step == 2 then
		popup.Aim(ActiveCourseButton());
	else
		popup.Aim(tried and nextButton or tryButton);
	end
end

local function Build()
	frame = CreateFrame("Frame", "SkrongleSetup", UIParent);
	frame:SetSize(WIDTH, HEIGHT);
	frame:SetPoint("CENTER", UIParent, "CENTER", 0, 40);
	frame:SetFrameStrata("HIGH");
	frame:SetToplevel(true);
	frame:SetClampedToScreen(true);
	frame:EnableMouse(true);
	frame:Hide();
	Theme.Panel(frame);
	Theme.Title(frame, L["Welcome to Skrongle"]);

	stepText = Theme.Label(frame, "GameFontHighlightSmall", INNER);
	stepText:SetPoint("TOP", 0, -36);
	stepText:SetTextColor(Theme.Color("muted"));
	stepText:SetMaxLines(1);
	dots = Theme.Dots(frame);
	dots:SetPoint("TOP", 0, -56);

	local builders = { BuildPace, BuildCourse, BuildTry };
	for i = 1, STEPS do
		local body = CreateFrame("Frame", nil, frame);
		body:SetSize(INNER, 216);
		body:SetPoint("TOP", 0, -84);
		body:Hide();
		builders[i](body);
		bodies[i] = body;
	end

	-- The controller's B button presses a button with "CloseButton" in its name.
	local function Skip()
		Finish(false);
		ns.Print(L["setup skipped. Type /skrongle to open Skrongle."]);
	end
	skipButton = Theme.Button(frame, "SkrongleSetupCloseButton", 110, 22);
	skipButton:SetPoint("BOTTOMLEFT", 24, 20);
	skipButton:SetText(L["Skip setup"]);
	skipButton:SetScript("OnClick", Skip);
	-- The X of every game window does the same.
	local exitButton = Theme.CloseButton(frame, "SkrongleSetupExitButton");
	exitButton:SetScript("OnClick", Skip);

	nextButton = Theme.Button(frame, "SkrongleSetupNextButton", 110, 22);
	nextButton:SetPoint("BOTTOMRIGHT", -24, 20);
	nextButton:SetScript("OnClick", function()
		if step >= STEPS then
			Finish(true);
		else
			Go(step + 1);
		end
	end);

	backButton = Theme.Button(frame, "SkrongleSetupBackButton", 90, 22);
	backButton:SetPoint("RIGHT", nextButton, "LEFT", -10, 0);
	backButton:SetText(L["Back"]);
	backButton:SetScript("OnClick", function()
		Go(step - 1);
	end);

	popup = ns.Panel.Popup(frame, Skip, function()
		return nextButton;
	end);
end

-- Public ---------------------------------------------------------------------------------

function Setup.IsShown()
	return frame ~= nil and frame:IsShown();
end

function Setup.Refresh()
	if not frame then
		return;
	end
	frame:SetScale(ns.Panel.Scale(WIDTH, HEIGHT));
	stepText:SetText((L["Step %s of %s"]):format(Whole(step), Whole(STEPS)));
	Theme.SetDots(dots, step, STEPS);
	for i = 1, STEPS do
		bodies[i]:SetShown(i == step);
	end
	if step == 1 then
		FillPace();
	elseif step == 2 then
		FillCourse();
	end
	backButton:SetShown(step > 1);
	nextButton:SetText(step >= STEPS and L["Finish"] or L["Next"]);
	if popup and frame:IsShown() then
		popup.Update();
	end
end

function Setup.Hide()
	if frame and frame:IsShown() then
		frame:Hide();
		popup.Hidden();
	end
end

-- Puts the setup on screen at the step it was on; waits when it may not be.
Appear = function()
	if not ns.db then
		return;
	end
	if ns.InCombat() or ns.Window.IsOpen() then
		Wait();
		return;
	end
	if not frame then
		Build();
	end
	if not frame:IsShown() then
		frame:Show();
		frame:Raise();
		popup.Shown();
	end
	Go(step);
end;

function Setup.Show()
	step, tried = 1, false;
	Appear();
end

-- Events ---------------------------------------------------------------------------------

ns.On("PLAYER_LOGIN", function()
	local settings = Saved();
	if type(settings) ~= "table" or settings.setupDone then
		return;
	end
	C_Timer.After(LOGIN_DELAY, function()
		if not settings.setupDone then
			Setup.Show();
		end
	end);
end);

-- Not during a fight: step aside, and come back when it is over.
ns.On("PLAYER_REGEN_DISABLED", function()
	if Setup.IsShown() then
		Setup.Hide();
		Wait();
	end
end);
