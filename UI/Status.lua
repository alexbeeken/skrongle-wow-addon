-- Status.lua: the status window and the badge on the minimap that opens it.
--
--   ns.Status.Show() -> boolean   "/skrongle status" and a click on the badge
--   ns.Status.Hide()
--   ns.Status.Toggle()
--   ns.Status.IsShown() -> boolean
--   ns.Status.Refresh()           redraws; does nothing while hidden
--   ns.Status.State() -> "working" | "off" | "no-course"
--   ns.Status.Lines(summary, answers) -> array of strings   the statistics, as the window lists them
--
--   ns.Badge.Refresh()            builds the badge when it can, then shows its state
--   ns.Badge.button               the Button, or nil before it is built
--
-- The badge is the Skrongle logo on the rim of the minimap. With a tick at
-- its corner the addon is loaded and working; grey and without the tick it is
-- switched off or has no course. Never by colour alone. A click opens the
-- status window, a right click the main panel, and it can be dragged along
-- the rim. "/skrongle set badge off" hides it.
--
-- The window shows how the active course is going and has three switches:
-- everything, the questions at NPCs, and the lessons on flights. Under them
-- a button starts the next lesson (or continues or repeats one) on the spot,
-- as "/skrongle lesson" does. The window may be open in combat: nothing in it
-- is protected; the lesson button then only says that lessons wait.

local addonName, ns = ...

local L = ns.L;

local Status = {};
ns.Status = Status;
local Badge = {};
ns.Badge = Badge;

local Theme = ns.Theme;

local LOGO = "Interface\\AddOns\\Skrongle\\Art\\logo";

local WIDTH, HEIGHT = 440, 440;
local INNER = 392;
local LEFT = (WIDTH - INNER) / 2;
local BAR_HEIGHT = 14;
local STAT_LINES = 4;
local LINE_HEIGHT = 18;
local SWITCH_HEIGHT = 28;
local SWITCH_BUTTON = 96;
local GATE_KEYS = ns.Settings.GATE_KEYS;

local BADGE_SIZE = 26;
local BADGE_MARK = 13;
local BADGE_GAP = 4;             -- between the rim of the minimap and the badge
local DEFAULT_ANGLE = 215;       -- degrees, anticlockwise from east: lower left

local frame, popup;
local stateLine, courseLine, bar, barFill, barText, closeButton, panelButton, lessonButton;
local statLines, switches = {}, {};

-- Numbers ----------------------------------------------------------------------------------

local function Whole(number)
	return ns.Sync.Comma(math.floor((tonumber(number) or 0) + 0.0001));
end

local function Plural(count, one, many)
	count = math.floor((tonumber(count) or 0) + 0.0001);
	return ("%s %s"):format(Whole(count), count == 1 and one or many);
end

local function Settings()
	local settings = ns.db and ns.db.settings;
	return type(settings) == "table" and settings or nil;
end

local function Summarize()
	local course = ns.Course.Active();
	return course and ns.Summary.Course(course.id, ns.Now()) or nil;
end

function Status.State()
	local settings = Settings();
	if not settings or not ns.Course.Active() then
		return "no-course";
	end
	return settings.enabled and "working" or "off";
end

local STATE_TEXT = {
	working = { tone = "good", text = L["Skrongle is loaded and working."] },
	off = { tone = "warn", text = L["Skrongle is switched off. Nothing is asked."] },
	["no-course"] = { tone = "warn", text = L["Skrongle is loaded, but no course is installed."] },
};

-- The statistics of a course, one string a line.
function Status.Lines(summary, answers)
	if type(summary) ~= "table" then
		return {};
	end
	answers = type(answers) == "table" and answers or { tested = 0, correct = 0 };
	local lines = {
		(L["Today: %s of %s points   ·   Streak: %s"]):format(Whole(summary.goalPoints), Whole(summary.goalOf),
			Plural(summary.streak, L["day"], L["days"])),
		(L["Words: %s collected   ·   %s due for review"]):format(Whole(summary.wordsCollected), Whole(summary.wordsDue)),
	};
	if answers.tested > 0 then
		lines[#lines + 1] = (L["Answers: %s given   ·   %s%% right"]):format(Whole(answers.tested),
			Whole(answers.correct * 100 / answers.tested));
	else
		lines[#lines + 1] = L["Answers: none yet"];
	end
	if summary.resume then
		lines[#lines + 1] = (L["Paused lesson: %s (%s of %s)"]):format(summary.resume.title, Whole(summary.resume.index),
			Whole(summary.resume.total));
	elseif summary.retryLesson then
		lines[#lines + 1] = (L["To repeat: %s"]):format(summary.retryLesson.title);
	elseif summary.nextLesson then
		lines[#lines + 1] = (L["Next lesson: %s"]):format(summary.nextLesson.title);
	else
		lines[#lines + 1] = L["Every lesson has been taken."];
	end
	return lines;
end

-- The switches -------------------------------------------------------------------------------

local function QuestionsOn(settings)
	if settings.questions == false or type(settings.gates) ~= "table" then
		return false;
	end
	for _, on in pairs(settings.gates) do
		if on then
			return true;
		end
	end
	return false;
end

-- Turning the questions on with no kind of NPC chosen chooses all of them.
local function SetQuestions(on)
	local settings = Settings();
	if not settings then
		return;
	end
	ns.Settings.Set("questions", on);
	if on and not QuestionsOn(settings) then
		for i = 1, #GATE_KEYS do
			ns.Settings.Set(GATE_KEYS[i], true);
		end
	end
end

-- label: the row; master: the switch everything depends on.
local SWITCHES = {
	{ label = L["Skrongle"], master = true,
		get = function(settings) return settings.enabled == true; end,
		set = function(on) ns.Settings.Set("enabled", on); end },
	{ label = L["Questions at NPCs"],
		get = QuestionsOn, set = SetQuestions },
	{ label = L["Lessons on flights"],
		get = function(settings) return settings.flightOffers == true; end,
		set = function(on) ns.Settings.Set("flightOffers", on); end },
};

local function FillSwitches()
	local settings = Settings();
	local master = settings ~= nil and settings.enabled == true;
	for i = 1, #SWITCHES do
		local def, row = SWITCHES[i], switches[i];
		local on = settings ~= nil and def.get(settings) == true;
		local counts = on and (def.master or master);
		row.on = on;
		row.state:SetText(counts and Theme.Tone("good", L["On"]) or L["Off"]);
		row.state:SetTextColor(Theme.Color(counts and "text" or "muted"));
		row.button:SetText(on and L["Turn off"] or L["Turn on"]);
		row.button:SetEnabled(settings ~= nil and (def.master or master));
	end
end

-- Window -------------------------------------------------------------------------------------

local function Fill()
	local state = Status.State();
	local look = STATE_TEXT[state];
	stateLine:SetText(Theme.Tone(look.tone, look.text));

	local summary = Summarize();
	if summary then
		local total = math.max(summary.lessonsTotal, 0);
		local passed = math.min(summary.lessonsPassed, total);
		local share = total > 0 and passed / total or 0;
		courseLine:SetText(summary.title);
		barFill:SetShown(share > 0);
		barFill:SetWidth(math.max(1, INNER * share));
		barText:SetText((L["%s of %s passed (%s%%)"]):format(Whole(passed), Plural(total, L["lesson"], L["lessons"]),
			Whole(share * 100 + 0.5)));
	else
		courseLine:SetText(L["No course is installed."]);
		barFill:Hide();
		barText:SetText("");
	end
	local lines = Status.Lines(summary, summary and ns.Progress.Answers(summary.id) or nil);
	for i = 1, STAT_LINES do
		statLines[i]:SetText(lines[i] or "");
	end
	FillSwitches();

	-- The same words as the panel's lesson button.
	if summary and summary.resume then
		lessonButton:SetText(L["Continue lesson"]);
	elseif summary and summary.retryLesson then
		lessonButton:SetText(L["Repeat lesson"]);
	elseif summary and not summary.nextLesson then
		lessonButton:SetText(L["All lessons taught"]);
	else
		lessonButton:SetText(L["Next lesson"]);
	end
	lessonButton:SetEnabled(summary ~= nil
		and (summary.resume ~= nil or summary.retryLesson ~= nil or summary.nextLesson ~= nil));
end

-- Starts, continues or repeats a lesson where the player stands. The window
-- makes way for the lesson and comes back when there was none to show.
local function TakeLesson()
	Status.Hide();
	ns.Lesson.Command();
	if not ns.Window.IsOpen() then
		Status.Show();
	end
end

local function Heading(text, top)
	local heading = Theme.Label(frame, "GameFontNormal", INNER);
	heading:SetPoint("TOPLEFT", LEFT, -top);
	heading:SetJustifyH("LEFT");
	heading:SetTextColor(Theme.Color("gold"));
	heading:SetText(text);
	return heading;
end

local function BuildSwitch(index, top)
	local def = SWITCHES[index];
	local row = {};
	local label = Theme.Label(frame, "GameFontHighlight", INNER - SWITCH_BUTTON - 80);
	label:SetPoint("TOPLEFT", LEFT, -top - 6);
	label:SetJustifyH("LEFT");
	label:SetWordWrap(false);
	label:SetText(def.label);
	row.state = Theme.Label(frame, "GameFontHighlight", 64);
	row.state:SetPoint("TOPRIGHT", -LEFT - SWITCH_BUTTON - 8, -top - 6);
	row.state:SetJustifyH("RIGHT");
	row.state:SetWordWrap(false);
	row.button = Theme.Button(frame, "SkrongleStatusSwitch" .. index, SWITCH_BUTTON, 22);
	row.button:SetPoint("TOPRIGHT", -LEFT, -top);
	row.button:SetScript("OnClick", function()
		def.set(not row.on);
		Status.Refresh();
		Badge.Refresh();
	end);
	switches[index] = row;
end

local function Build()
	frame = CreateFrame("Frame", "SkrongleStatus", UIParent);
	frame:SetSize(WIDTH, HEIGHT);
	frame:SetPoint("CENTER", UIParent, "CENTER", 0, 40);
	frame:SetFrameStrata("DIALOG");
	frame:SetToplevel(true);
	frame:SetClampedToScreen(true);
	frame:EnableMouse(true);
	frame:Hide();
	Theme.Panel(frame);
	Theme.Title(frame, L["Skrongle status"]);

	local logo = frame:CreateTexture(nil, "ARTWORK");
	logo:SetSize(28, 28);
	logo:SetPoint("TOPLEFT", LEFT, -38);
	logo:SetTexture(LOGO);

	stateLine = Theme.Label(frame, "GameFontHighlight", INNER - 38);
	stateLine:SetPoint("TOPLEFT", LEFT + 38, -45);
	stateLine:SetJustifyH("LEFT");
	stateLine:SetWordWrap(false);

	Heading(L["Your course"], 78);
	courseLine = Theme.Label(frame, "GameFontHighlight", INNER);
	courseLine:SetPoint("TOPLEFT", LEFT, -98);
	courseLine:SetJustifyH("LEFT");
	courseLine:SetWordWrap(false);

	bar, barFill = Theme.Bar(frame, INNER, BAR_HEIGHT);
	bar:SetPoint("TOPLEFT", LEFT, -120);
	barText = Theme.Label(bar, "GameFontHighlightSmall", INNER);
	barText:SetPoint("CENTER");
	barText:SetWordWrap(false);

	for i = 1, STAT_LINES do
		local line = Theme.Label(frame, "GameFontHighlight", INNER);
		line:SetPoint("TOPLEFT", LEFT, -144 - (i - 1) * LINE_HEIGHT);
		line:SetJustifyH("LEFT");
		line:SetWordWrap(false);
		statLines[i] = line;
	end

	local divider = Theme.Divider(frame);
	divider:SetPoint("TOPLEFT", LEFT, -226);
	divider:SetPoint("TOPRIGHT", -LEFT, -226);

	Heading(L["Switches"], 236);
	for i = 1, #SWITCHES do
		BuildSwitch(i, 258 + (i - 1) * SWITCH_HEIGHT);
	end

	lessonButton = Theme.Button(frame, "SkrongleStatusLessonButton", INNER, 28);
	lessonButton:SetPoint("TOPLEFT", LEFT, -350);
	lessonButton:SetScript("OnClick", TakeLesson);

	-- The controller's B button presses a button with "CloseButton" in its name.
	closeButton = Theme.Button(frame, "SkrongleStatusCloseButton", 110, 22);
	closeButton:SetPoint("BOTTOMLEFT", 24, 20);
	closeButton:SetText(L["Close"]);
	closeButton:SetScript("OnClick", Status.Hide);
	local exitButton = Theme.CloseButton(frame, "SkrongleStatusExitButton");
	exitButton:SetScript("OnClick", Status.Hide);

	panelButton = Theme.Button(frame, "SkrongleStatusPanelButton", 150, 22);
	panelButton:SetPoint("BOTTOMRIGHT", -24, 20);
	panelButton:SetText(L["Lessons and goal"]);
	panelButton:SetScript("OnClick", function()
		Status.Hide();
		ns.Panel.Show();
	end);

	popup = ns.Panel.Popup(frame, Status.Hide, function()
		return panelButton;
	end);
end

function Status.IsShown()
	return frame ~= nil and frame:IsShown();
end

function Status.Refresh()
	if not Status.IsShown() then
		return;
	end
	frame:SetScale(ns.Panel.Scale(WIDTH, HEIGHT));
	Fill();
	popup.Update();
end

function Status.Hide()
	if Status.IsShown() then
		frame:Hide();
		popup.Hidden();
	end
end

function Status.Show()
	if not ns.db then
		return false;
	end
	if not frame then
		Build();
	end
	if not frame:IsShown() then
		frame:Show();
		frame:Raise();
		popup.Shown();
	end
	Status.Refresh();
	return true;
end

function Status.Toggle()
	if Status.IsShown() then
		Status.Hide();
	else
		Status.Show();
	end
end

-- Badge --------------------------------------------------------------------------------------

local badge, badgeLogo, badgeMark;
local dragging = false;

local function Place()
	local settings = Settings();
	local angle = math.rad(settings and tonumber(settings.badgeAngle) or DEFAULT_ANGLE);
	local radius = (Minimap:GetWidth() or 140) / 2 + BADGE_GAP;
	badge:ClearAllPoints();
	badge:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius);
end

-- While the badge is dragged it follows the pointer round the rim.
local function Follow()
	if not dragging or not badge then
		return;
	end
	local settings = Settings();
	local centerX, centerY = Minimap:GetCenter();
	local scale = Minimap:GetEffectiveScale();
	if settings and centerX and centerY and scale and scale > 0 and type(GetCursorPosition) == "function" then
		local x, y = GetCursorPosition();
		local atan = math.atan2 or math.atan;
		settings.badgeAngle = math.floor(math.deg(atan(y / scale - centerY, x / scale - centerX)) + 0.5) % 360;
		Place();
	end
	C_Timer.After(0.02, Follow);
end

local function BadgeTip()
	if type(GameTooltip) ~= "table" then
		return;
	end
	pcall(function()
		GameTooltip:SetOwner(badge, "ANCHOR_LEFT");
		GameTooltip:SetText("Skrongle");   -- L-ok (the addon's name)
		local look = STATE_TEXT[Status.State()];
		local r, g, b = Theme.Color("text");
		GameTooltip:AddLine(Theme.Tone(look.tone, look.text), r, g, b);
		GameTooltip:AddLine(ns.Panel.StatLine(Summarize()), r, g, b);
		r, g, b = Theme.Color("muted");
		GameTooltip:AddLine(L["Click for your status. Right-click for lessons. Drag to move."], r, g, b);
		GameTooltip:Show();   -- audit-ok: the tooltip is not protected and is ours while we own it
	end);
end

local function BuildBadge()
	badge = CreateFrame("Button", "SkrongleBadge", Minimap);
	Badge.button = badge;
	badge:SetSize(BADGE_SIZE, BADGE_SIZE);
	badge:SetFrameStrata("MEDIUM");
	badge:SetFrameLevel(8);
	badge:RegisterForClicks("LeftButtonUp", "RightButtonUp");
	badge:RegisterForDrag("LeftButton");

	badgeLogo = badge:CreateTexture(nil, "ARTWORK");
	badgeLogo:SetAllPoints();
	badgeLogo:SetTexture(LOGO);

	local hover = badge:CreateTexture(nil, "HIGHLIGHT");
	hover:SetAllPoints();
	hover:SetTexture(LOGO);
	hover:SetBlendMode("ADD");
	hover:SetAlpha(0.35);

	-- The tick that says "working".
	badgeMark = badge:CreateTexture(nil, "OVERLAY");
	badgeMark:SetSize(BADGE_MARK, BADGE_MARK);
	badgeMark:SetPoint("BOTTOMRIGHT", 4, -3);
	badgeMark:SetTexture(Theme.icon.right);

	badge:SetScript("OnClick", function(_, mouseButton)
		if mouseButton == "RightButton" then
			ns.Panel.Toggle();
		else
			Status.Toggle();
		end
	end);
	badge:SetScript("OnDragStart", function()
		dragging = true;
		Follow();
	end);
	badge:SetScript("OnDragStop", function()
		dragging = false;
	end);
	badge:SetScript("OnEnter", BadgeTip);
	badge:SetScript("OnLeave", function()
		if type(GameTooltip) == "table" then
			pcall(GameTooltip.Hide, GameTooltip);
		end
	end);
end

function Badge.Refresh()
	local settings = Settings();
	if not settings or type(Minimap) ~= "table" then
		return;
	end
	if not badge then
		if settings.badge == false then
			return;
		end
		BuildBadge();
	end
	badge:SetShown(settings.badge ~= false);
	local working = Status.State() == "working";
	badgeLogo:SetDesaturated(not working);
	badgeLogo:SetAlpha(working and 1 or 0.7);
	badgeMark:SetShown(working);
	Place();
end

ns.On("PLAYER_LOGIN", function()
	Badge.Refresh();
end);

ns.Theme.OnScale(function()
	Status.Refresh();
end);
