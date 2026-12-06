-- Guide.lua: the in-game instructions for bringing a course in from
-- skrongle.com. Four pages of text, turned with Back and Next. On the last
-- page Next becomes "Paste a course" and opens UI/Import.lua.
--
--   ns.Guide.Show() -> boolean   "/skrongle import" and the button on the settings page
--   ns.Guide.Hide()
--   ns.Guide.IsShown() -> boolean
--
-- The window sits above the game's Settings window, which is where it is
-- usually opened from. It is never on screen during a fight: it does not open
-- in one and closes when one starts.
--
-- The text says what the site is and how a course gets from it into the game.
-- It names no plan or price (spec #31, rule 7). It does say that the site has
-- a waiting list and whom to write to about it: the owner asked for that line.
-- The long form is docs/guide.md.

local addonName, ns = ...

local L = ns.L;

local Guide = {};
ns.Guide = Guide;

local Theme = ns.Theme;

local WIDTH, HEIGHT = 460, 400;
local INNER = 412;
local BODY_HEIGHT = 256;
local PARAGRAPH_GAP = 10;

-- luacheck: push ignore 631
local PAGES = {
	{ title = L["What skrongle.com is"], text = {
		L["skrongle.com is a website for studying. It has ready-made courses and lets you write your own on any subject. It teaches a course in short lessons and brings each word back for review."],
		L["This addon plays the same courses. The built-in course works without the site."],
		L["skrongle.com has a waiting list for new accounts. To be moved to the front of the line, send this addon's author a message on CurseForge."],
	} },
	{ title = L["Get your course out"], text = {
		L["A course leaves the site as one file of text, called an export. It holds the lessons and, if you ask for it, your progress."],
		L["The easiest way is an AI chat connected to Skrongle. On the site, open Courses and choose Connect your AI chat, then ask the chat to export your course with your progress."],
		L["You can also download the export yourself with a token from your profile. The steps for both ways are on the addon's page:"],
		"github.com/alexbeeken/skrongle-wow-addon",   -- L-ok (an address)
	} },
	{ title = L["Keep it in step"], text = {
		L["The game cannot reach the site, so nothing moves by itself. To get new lessons or your progress from the site, export the course again and import it again. Answers you gave in the game are kept."],
		L["Answers you give in the game stay on this computer for now. A tool that sends them to the site is being worked on."],
		L["Questions that need drawing, audio or notation stay on the site. The rest of the course comes across."],
	} },
	{ title = L["Bring it into the game"], text = {
		L["1. Open the export and copy all of its text."],
		L["2. Press Paste a course below, click the box and paste."],
		L["3. Press Import, then Reload."],
		L["4. Choose the course under Active course in the settings, or type /skrongle course <id>."],
		L["A very large course is slow to paste. The addon's page describes another way for those."],
	} },
};
-- luacheck: pop

local frame, popup, body;
local pageText, dots, heading, backButton, nextButton, closeButton;
local lines = {};                -- [i] = FontString, reused from page to page
local page = 1;

local function Whole(number)
	return ("%d"):format(math.floor((tonumber(number) or 0) + 0.0001));
end

-- The height the label has with its text, or a guess when the client gives none.
local function Height(label)
	local height = label:GetStringHeight();
	if type(height) ~= "number" or height <= 0 then
		return 14;
	end
	return height;
end

local function Line(index)
	local label = lines[index];
	if not label then
		label = Theme.Label(body, "GameFontHighlight", INNER);
		label:SetJustifyH("LEFT");
		label:SetTextColor(Theme.Color("text"));
		lines[index] = label;
	end
	return label;
end

local function Go(to)
	page = math.max(1, math.min(#PAGES, to));
	Guide.Refresh();
	popup.Aim(nextButton);
end

local function Build()
	frame = CreateFrame("Frame", "SkrongleGuide", UIParent);
	frame:SetSize(WIDTH, HEIGHT);
	frame:SetPoint("CENTER", UIParent, "CENTER", 0, 40);
	frame:SetFrameStrata("DIALOG");
	frame:SetToplevel(true);
	frame:SetClampedToScreen(true);
	frame:EnableMouse(true);
	frame:Hide();
	Theme.Panel(frame);
	Theme.Title(frame, L["Importing courses"]);

	pageText = Theme.Label(frame, "GameFontHighlightSmall", INNER);
	pageText:SetPoint("TOP", 0, -36);
	pageText:SetTextColor(Theme.Color("muted"));
	pageText:SetMaxLines(1);
	dots = Theme.Dots(frame);
	dots:SetPoint("TOP", 0, -56);

	body = CreateFrame("Frame", nil, frame);
	body:SetSize(INNER, BODY_HEIGHT);
	body:SetPoint("TOP", 0, -78);

	heading = Theme.Label(body, "GameFontNormalLarge", INNER);
	heading:SetPoint("TOPLEFT", 0, 0);
	heading:SetJustifyH("LEFT");
	heading:SetMaxLines(1);
	heading:SetTextColor(Theme.Color("accent"));

	-- The controller's B button presses a button with "CloseButton" in its name.
	closeButton = Theme.Button(frame, "SkrongleGuideCloseButton", 110, 22);
	closeButton:SetPoint("BOTTOMLEFT", 24, 20);
	closeButton:SetText(L["Close"]);
	closeButton:SetScript("OnClick", Guide.Hide);
	local exitButton = Theme.CloseButton(frame, "SkrongleGuideExitButton");
	exitButton:SetScript("OnClick", Guide.Hide);

	nextButton = Theme.Button(frame, "SkrongleGuideNextButton", 110, 22);
	nextButton:SetPoint("BOTTOMRIGHT", -24, 20);
	nextButton:SetText(L["Next"]);
	nextButton:SetScript("OnClick", function()
		if page < #PAGES then
			Go(page + 1);
		else
			Guide.Hide();
			ns.ImportWindow.Show();
		end
	end);

	backButton = Theme.Button(frame, "SkrongleGuideBackButton", 90, 22);
	backButton:SetPoint("RIGHT", nextButton, "LEFT", -10, 0);
	backButton:SetText(L["Back"]);
	backButton:SetScript("OnClick", function()
		Go(page - 1);
	end);

	popup = ns.Panel.Popup(frame, Guide.Hide, function()
		return nextButton;
	end);
end

function Guide.IsShown()
	return frame ~= nil and frame:IsShown();
end

function Guide.Refresh()
	if not frame then
		return;
	end
	frame:SetScale(ns.Panel.Scale(WIDTH, HEIGHT));
	local entry = PAGES[page];
	pageText:SetText((L["Page %s of %s"]):format(Whole(page), Whole(#PAGES)));
	Theme.SetDots(dots, page, #PAGES);
	heading:SetText(entry.title);

	local top = Height(heading) + PARAGRAPH_GAP + 2;
	for i = 1, #entry.text do
		local label = Line(i);
		label:SetText(entry.text[i]);
		label:ClearAllPoints();
		label:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -top);
		label:Show();
		top = top + Height(label) + PARAGRAPH_GAP;
	end
	for i = #entry.text + 1, #lines do
		lines[i]:Hide();
	end

	backButton:SetShown(page > 1);
	nextButton:SetText(page < #PAGES and L["Next"] or L["Paste a course"]);
	if popup and frame:IsShown() then
		popup.Update();
	end
end

function Guide.Hide()
	if frame and frame:IsShown() then
		frame:Hide();
		popup.Hidden();
	end
end

function Guide.Show()
	if ns.InCombat() then
		ns.Print(L["the instructions open when you are out of combat."]);
		return false;
	end
	if not frame then
		Build();
	end
	page = 1;
	if not frame:IsShown() then
		frame:Show();
		frame:Raise();
		popup.Shown();
	end
	Go(page);
	return true;
end

ns.On("PLAYER_REGEN_DISABLED", function()
	Guide.Hide();
end);

ns.Theme.OnScale(function()
	Guide.Refresh();
end);
