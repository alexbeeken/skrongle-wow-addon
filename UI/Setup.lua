-- Setup.lua: the introduction. Four steps, shown by itself once, a few
-- seconds after the first login with the addon: how Skrongle works and where
-- things are, how much it should ask, which course to study, and where to
-- start it (a level, a lesson, or the placement test: UI/Start.lua), with a
-- button that starts the first lesson.
--
--   ns.Setup.Show()       "/skrongle setup": shows it again, from step 1
--   ns.Setup.Hide()
--   ns.Setup.Refresh()    redraws; does nothing before it was first shown
--   ns.Setup.IsShown() -> boolean
--
-- Only once. settings.setupDone becomes true the moment the introduction is
-- on screen, not when the player is through with it: a /reload, a crash or
-- closing it half way never brings it back at a later login. Until it has
-- been on screen (a login that ends during the fight it was waiting for), it
-- is still owed and the next login shows it.
--
-- A choice takes effect when it is made (through ns.Settings.Set, so the
-- settings page and everything else follow). "Skip", "Later", the X, Escape
-- and the controller's B close the introduction and keep whatever was chosen
-- so far; on a fresh install that is the defaults. The lesson button closes
-- it and starts the lesson, as "/skrongle lesson" does.
--
-- The introduction is never on screen during a fight: it waits for the fight
-- to end, and hides for the length of one that starts while it is open. It
-- also waits while a question or a lesson is on screen.
--
-- No account, plan or web address is mentioned here (spec #31, rule 7).

local addonName, ns = ...

local L = ns.L;

local Setup = {};
ns.Setup = Setup;

local Theme = ns.Theme;

local WIDTH, HEIGHT = 460, 400;
local INNER = 412;
local BODY_HEIGHT = 256;
local STEPS = 4;
local LOGIN_DELAY = 3;           -- seconds after login
local WAIT_POLL = 0.25;          -- seconds between looks while it may not be on screen
local COURSE_ROWS = 4;
local GATES = ns.Settings.GATE_KEYS;

-- Step 1 is these, one under the other: a gold heading and a few lines.
-- luacheck: push ignore 631
local ABOUT = {
	{ title = L["Lessons"],
		text = L["You learn by taking lessons. A lesson teaches first and then asks. Start one from the Skrongle badge on the minimap, from the offer that appears when you take a flight path, or by typing /skrongle lesson."] },
	{ title = L["While you play"],
		text = L["What you have learned comes back as questions when you talk to NPCs, if you turn that on in the next step, and as words under enemy nameplates."] },
	{ title = L["Where things are"],
		text = L["Click the badge for your status and the lesson button. Right-click it, or type /skrongle, for the panel with the list of lessons. Every setting is in the game's Settings window, under AddOns, Skrongle."] },
};
-- luacheck: pop

local PACES = {
	{ id = "casual", title = L["Casual"],
		text = L["Words on enemy nameplates and a lesson offer when you fly. NPCs never make you wait."] },
	{ id = "committed", title = L["Committed"],
		text = L["All of that, and a question before vendors, trainers, the auction house, flight masters and other NPCs."] },
};

local frame, popup;
local stepText, dots, backButton, nextButton, lessonButton, skipButton;
local bodies = {};               -- [step] = Frame
local paceButtons = {};          -- [i] = Button, in PACES order
local courseButtons = {};        -- [i] = Button
local courseIds = {};            -- [i] = the course the button stands for
local coursePrev, courseNext, coursePageText, courseEmpty;
local startView;                 -- step 4: the chooser of UI/Start.lua
local step = 1;
local coursePage = 1;
local waiting = false;           -- to come (back) on screen when the fight or the question is over

local function Whole(number)
	return ("%d"):format(math.floor((tonumber(number) or 0) + 0.0001));
end

local function Saved()
	return ns.db and ns.db.settings;
end

-- Step 1: how it works -------------------------------------------------------------------

local function BuildAbout(body)
	local above;
	for i = 1, #ABOUT do
		local heading = Theme.Label(body, "GameFontNormal", INNER);
		if above then
			heading:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -12);
		else
			heading:SetPoint("TOPLEFT", 0, 0);
		end
		heading:SetJustifyH("LEFT");
		heading:SetMaxLines(1);
		heading:SetTextColor(Theme.Color("gold"));
		heading:SetText(ABOUT[i].title);
		local text = Theme.Label(body, "GameFontHighlight", INNER);
		text:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -4);
		text:SetJustifyH("LEFT");
		text:SetMaxLines(5);
		text:SetText(ABOUT[i].text);
		above = text;
	end
end

-- Step 2: pace ---------------------------------------------------------------------------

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

-- Step 3: course -------------------------------------------------------------------------

local function CoursePages(count)
	return math.max(1, math.ceil(count / COURSE_ROWS));
end

local function BuildCourse(body)
	local prompt = Theme.Label(body, "GameFontHighlight", INNER);
	prompt:SetPoint("TOP", 0, 0);
	prompt:SetText(L["Choose a course to study."]);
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

-- What the lesson button would do for the active course, as the status
-- window words it. On a first run that is the learner's first lesson (not
-- always the first of the course: they may start further in); after
-- "/skrongle setup" on a course already begun it may be another.
local function LessonLabel()
	local course = ns.Course.Active();
	local summary = course and ns.Summary.Course(course.id, ns.Now()) or nil;
	if not summary then
		return L["Start your first lesson"], false;
	elseif summary.resume then
		return L["Continue lesson"], true;
	elseif summary.retryLesson then
		return L["Repeat lesson"], true;
	elseif not summary.nextLesson then
		return L["All lessons taught"], false;
	end
	if summary.lessonsSeen == 0 then
		return L["Start your first lesson"], true;
	end
	return L["Next lesson"], true;
end

-- Waiting --------------------------------------------------------------------------------

local Appear;                    -- defined below

-- Step 4: where to start -----------------------------------------------------------------

local function BuildStart(body)
	startView = ns.Start.Attach(body, {
		-- The placement test takes the screen, and gives it back.
		hide = function()
			Setup.Hide();
		end,
		show = function()
			Appear();
		end,
		changed = function(button)
			-- The lesson button may read differently now.
			Setup.Refresh();
			if popup and frame:IsShown() then
				popup.Update(button);
			end
		end,
	});
end

-- Looks again every quarter second until the introduction may be on screen.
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
			C_Timer.After(WAIT_POLL, Look);
			return;
		end
		waiting = false;
		Appear();
	end
	C_Timer.After(WAIT_POLL, Look);
end

-- The frame ------------------------------------------------------------------------------

-- Closes the introduction for good: it does not come back after a fight.
local function Finish()
	local settings = Saved();
	if settings then
		settings.setupDone = true;
	end
	waiting = false;
	Setup.Hide();
end

-- The introduction makes way for the lesson, and comes back when there was
-- none to show (a restriction other than a fight: Lesson.Command says so).
local function TakeLesson()
	if ns.InCombat() then
		return;
	end
	Finish();
	if not ns.Lesson.Command() and not ns.Window.IsOpen() then
		Appear();
	end
end

local function Go(to)
	local was = step;
	step = math.max(1, math.min(STEPS, to));
	if step == 4 and was ~= 4 then
		-- Arriving, not coming back from the placement test.
		startView.Reset();
	end
	if step == 3 then
		coursePage = ActiveCoursePage();
	end
	Setup.Refresh();
	if step == 1 then
		popup.Aim(nextButton);
	elseif step == 2 then
		popup.Aim(Saved().pace == "committed" and paceButtons[2] or paceButtons[1]);
	elseif step == 3 then
		popup.Aim(ActiveCourseButton());
	else
		popup.Aim(lessonButton:IsEnabled() and lessonButton or startView.First() or skipButton);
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

	local builders = { BuildAbout, BuildPace, BuildCourse, BuildStart };
	for i = 1, STEPS do
		local body = CreateFrame("Frame", nil, frame);
		body:SetSize(INNER, BODY_HEIGHT);
		body:SetPoint("TOP", 0, -84);
		body:Hide();
		builders[i](body);
		bodies[i] = body;
	end

	-- The controller's B button presses a button with "CloseButton" in its name.
	-- It reads "Skip" on the first three steps and "Later" beside the lesson button.
	local function Skip()
		Finish();
		ns.Print(L["type /skrongle lesson when you want a lesson, or /skrongle setup to see the introduction again."]);
	end
	skipButton = Theme.Button(frame, "SkrongleSetupCloseButton", 90, 22);
	skipButton:SetPoint("BOTTOMLEFT", 24, 20);
	skipButton:SetScript("OnClick", Skip);
	-- The X of every game window does the same.
	local exitButton = Theme.CloseButton(frame, "SkrongleSetupExitButton");
	exitButton:SetScript("OnClick", Skip);

	nextButton = Theme.Button(frame, "SkrongleSetupNextButton", 110, 22);
	nextButton:SetPoint("BOTTOMRIGHT", -24, 20);
	nextButton:SetText(L["Next"]);
	nextButton:SetScript("OnClick", function()
		Go(step + 1);
	end);

	-- Takes the place of Next on the last step.
	lessonButton = Theme.Button(frame, "SkrongleSetupLessonButton", 190, 22);
	lessonButton:SetPoint("BOTTOMRIGHT", -24, 20);
	lessonButton:SetScript("OnClick", TakeLesson);

	-- To the left of whichever of the two is shown (Setup.Refresh).
	backButton = Theme.Button(frame, "SkrongleSetupBackButton", 90, 22);
	backButton:SetText(L["Back"]);
	backButton:SetScript("OnClick", function()
		Go(step - 1);
	end);

	popup = ns.Panel.Popup(frame, Skip, function()
		if step < STEPS then
			return nextButton;
		end
		return lessonButton:IsEnabled() and lessonButton or startView.First() or skipButton;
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
	local last = step >= STEPS;
	if step == 2 then
		FillPace();
	elseif step == 3 then
		FillCourse();
	elseif last then
		startView.Refresh();
		local text, can = LessonLabel();
		lessonButton:SetText(text);
		lessonButton:SetEnabled(can);
	end
	skipButton:SetText(last and L["Later"] or L["Skip"]);
	nextButton:SetShown(not last);
	lessonButton:SetShown(last);
	backButton:SetShown(step > 1);
	backButton:ClearAllPoints();
	backButton:SetPoint("RIGHT", last and lessonButton or nextButton, "LEFT", -10, 0);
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

-- Puts the introduction on screen at the step it was on; waits when it may
-- not be. Once it is there it has been shown: no login brings it again.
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
	Saved().setupDone = true;
	Go(step);
end;

function Setup.Show()
	step = 1;
	Appear();
end

-- Events ---------------------------------------------------------------------------------

-- The first login only: setupDone is saved with the settings.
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
