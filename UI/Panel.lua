-- Panel.lua: the main panel. The course, today's goal, the three things to
-- do (lesson, review, settings), the lesson list with the button for where
-- the course is started, and the sync line.
--
--   ns.Panel.Toggle()    "/skrongle" and the minimap's addon list
--   ns.Panel.Show()
--   ns.Panel.Hide()
--   ns.Panel.IsShown() -> boolean
--   ns.Panel.Refresh()   redraws from ns.Summary.Course; does nothing while hidden
--   ns.Panel.StatLine(summary) -> string   "Lessons 3 / 24   ·   Words due 5   ·   Streak 4 days"
--   ns.Panel.ScriptWarning(course) -> string or nil   the line shown under the title for a course
--                                                     in a script the game cannot display
--
-- The sync area at the bottom (see "Sync area" below):
--   ns.Panel.syncArea    Frame, 480 x 84, below the divider: the heading, the lines of
--                        ns.Sync.Lines and the "Save progress now" button.
--   ns.Panel.syncLine    FontString of the first of those lines.
--
-- Shared with UI/Setup.lua:
--   ns.Panel.Popup(frame, onEscape, firstButton) -> popup
--     Escape and the controller for a window of ours. See "Popups" below.
--   ns.Panel.Scale(width, height) -> number   the player's text size, kept on screen
--
-- The panel may be open in combat: nothing in it is protected. Its Lesson and
-- Review buttons are off during a fight, because no question is shown then.
-- Starting a lesson or a review, or opening the settings, hides the panel so
-- the two windows do not sit on top of each other; after a review it returns.
--
-- Nothing is written onto a frame (UI/Theme.lua). UISpecialFrames is not
-- touched: Escape is handled by the panel's own OnKeyDown.

local addonName, ns = ...

local L = ns.L;

local Panel = {};
ns.Panel = Panel;

local Theme = ns.Theme;

local WIDTH, HEIGHT = 520, 596;
local MARGIN, INNER = 20, 480;
local ROWS, ROW_HEIGHT = 12, 24;
local BUTTON_WIDTH, BUTTON_HEIGHT = 150, 22;
local BAR_HEIGHT = 14;
local MARK = 14;                 -- the tick and the star
local MIN_SCALE, MAX_SCALE = 0.8, 1.6;

-- Distances from the top of the panel.
local TOP = { title = 28, stats = 50, bar = 74, actions = 102, hint = 138, list = 160, pager = 456, divider = 489,
	sync = 498 };
-- A course in a script the game cannot lay out gets a warning under the
-- title; everything below moves down and the panel grows by that much.
local WARN_TOP, WARN_SHIFT = 47, 28;
local SCRIPT_NAMES = { arabic = L["Arabic"], hebrew = L["Hebrew"], thai = L["Thai"], devanagari = L["Devanagari"] };
local SYNC_HEIGHT = 84;
local SYNC_LINES = 3;            -- ns.Sync.Lines gives three at most
local SYNC_BUTTON_HEIGHT = 22;
local SYNC_TEXT_TOP = 30;        -- first line, from the top of the area
local SYNC_GAP = 3;              -- between lines
local SYNC_MARK = 12;            -- the tick of a "good" line
local SYNC_INDENT = SYNC_MARK + 4;

-- How a line of ns.Sync.Lines is shown. Never by colour alone: a good line
-- has the theme's tick in front of it (a picture: the game's fonts are not
-- known to have a tick character), a warning "! " and an error "!! ".
local SYNC_TONES = {
	normal = { color = "muted", mark = "" },
	good   = { color = "right", mark = "", tick = true },
	warn   = { color = "gold",  mark = "! " },
	bad    = { color = "wrong", mark = "!! " },
};

local SAVE_TEXT = L["Save progress now"];
local CONFIRM_TEXT = L["This reloads the interface so the game writes your answers to disk. It takes a few seconds."];
-- What the reload achieves. Nothing outside the game sends answers on yet (docs/guide.md).
-- luacheck: push ignore 631
local CONFIRM_NOTE =
	L["Afterwards your answers are safe in the saved file on this computer. A tool that sends them on to the site is being worked on."];
-- luacheck: pop
local SAVE_TIP = L["Reloads the interface. The game writes your answers to disk only then, or when you log out."];
local COMBAT_TIP = L["Not available in combat."];

-- The word beside each lesson, and its colour. The mark at the left of the
-- row differs in shape as well, so nothing is told by colour alone.
local STATES = {
	new      = { word = L["New"],      color = "muted" },
	seen     = { word = L["Started"],  color = "text" },
	passed   = { word = L["Passed"],   color = "right" },
	mastered = { word = L["Mastered"], color = "gold" },
	practise = { word = L["Practise"], color = "wrong" },
	skipped  = { word = L["Skipped"],  color = "muted" },
};

-- The star of a mastered lesson, when the client has it; otherwise a gold tick.
local STAR_ATLAS = "auctionhouse-icon-favorite";

local frame, popup;
local courseText, statsText, barFill, barText, hintText, emptyText, warnText;
local shifting = {};             -- [i] = { region, { point, ... } }: what moves down for the warning
local shift = 0;                 -- how far it is moved down now
local lessonButton, reviewButton, settingsButton, closeButton;
local prevButton, nextButton, pageText, startButton;
local rows = {};                 -- [i] = { frame, shade, strip, mark, title, state, mastery }
local pages = { {} };            -- [page] = array of summary rows
local page = 1;
local fighting = false;          -- between the two combat events
local lastReview;                -- the last review item, so the next one differs
local syncArea, syncHeading, saveButton, reloadButton, cancelButton, confirmText, confirmNote;
local syncLines = {};            -- [i] = { text, mark }
local confirming;                -- id of the course whose "Reload / Cancel" question is up, or nil
local BuildSync, FillSync;       -- defined under "Sync area"

-- Text ---------------------------------------------------------------------------------

local function Whole(number)
	return ("%d"):format(math.floor((tonumber(number) or 0) + 0.0001));
end

local function Plural(count, one, many)
	count = math.floor((tonumber(count) or 0) + 0.0001);
	return ("%d %s"):format(count, count == 1 and one or many);
end

-- Capitals, including the accented letters of Latin-1 (string.upper only
-- knows a to z).
local function Upper(text)
	return (text:upper():gsub("\195([\160-\182\184-\190])", function(byte)
		return "\195" .. string.char(byte:byte() - 32);
	end));
end

function Panel.StatLine(summary)
	if type(summary) ~= "table" then
		return L["No course is installed."];
	end
	return (L["Lessons %s / %s   ·   Words due %s   ·   Streak %s"]):format(
		Whole(summary.lessonsPassed), Whole(summary.lessonsTotal), Whole(summary.wordsDue),
		Plural(summary.streak, L["day"], L["days"]));
end

-- "This course uses a script the game cannot display correctly (Arabic).
-- Words may look wrong.", or nil for a course the game can display.
function Panel.ScriptWarning(course)
	local names = ns.Text.UnsupportedScripts(type(course) == "table" and course.scripts or nil);
	if #names == 0 then
		return nil;
	end
	for i = 1, #names do
		names[i] = SCRIPT_NAMES[names[i]] or names[i];
	end
	return (L["This course uses a script the game cannot display correctly (%s). Words may look wrong."]):format(
		table.concat(names, ", "));
end

-- Lessons and reviews are also off during an encounter, a challenge-mode
-- dungeon and a PvP match (ns.Restricted).
local function InCombat()
	return fighting or ns.Restricted();
end

-- Popups -------------------------------------------------------------------------------
-- What a window of ours needs besides its looks: Escape closes it, and the
-- controller can walk its buttons.
--
--   popup = Panel.Popup(frame, onEscape, firstButton)
--     onEscape()               runs when Escape is pressed (hide the frame in it)
--     firstButton() -> button  where the controller cursor should start
--   popup.Shown()              call after showing the frame
--   popup.Hidden()             call after hiding it
--   popup.Update(button)       the buttons changed. The cursor stays where it is when that
--                              button can still be pressed; otherwise it goes to `button`,
--                              or to firstButton().
--   popup.Aim(button)          puts the cursor on `button`
--
-- Keyboard. A frame with the keyboard on swallows every key unless it passes
-- them on, and the call that passes them on is refused in combat. So the
-- keyboard is on only out of combat: during a fight Escape does not close the
-- window (its close button does), and no key of the player is ever eaten.
--
-- Controller. Focus is asked for the way the game's own popups do
-- (UI/Window.lua does the same). Those calls are refused in combat too: a
-- window opened during a fight gets the cursor when the fight ends, and one
-- hidden during a fight hands the focus back then.

local function FocusManager()
	local manager = type(GamepadMode) == "table" and GamepadMode.FrameControlsManager;
	if type(manager) == "table" and type(manager.HandlePopupShown) == "function"
		and type(manager.HandlePopupHide) == "function" then
		return manager;
	end
	return nil;
end

local function Cursor()
	local cursor = SmartNavigation;
	if type(cursor) == "table" and type(cursor.RefreshButtonGroups) == "function"
		and type(cursor.SetTargetButtonForFrame) == "function" then
		return cursor;
	end
	return nil;
end

local function Pressable(button)
	return button ~= nil and button:IsVisible() and button:IsEnabled();
end

function Panel.Popup(owner, onEscape, firstButton)
	local self = {};
	local held = false;          -- the focus manager knows about the frame

	local function Keyboard()
		if ns.InCombat() then
			owner:EnableKeyboard(false);
			return;
		end
		owner:EnableKeyboard(true);
		-- Should the client refuse after all, better no Escape than eaten keys.
		if not pcall(owner.SetPropagateKeyboardInput, owner, true) then
			owner:EnableKeyboard(false);
		end
	end

	local function Take()
		local manager = FocusManager();
		if manager and not held and ns.IsGamepadMode() and not ns.InCombat() then
			held = pcall(manager.HandlePopupShown, manager, owner);
		end
	end

	local function GiveUp()
		local manager = FocusManager();
		if manager and held and not ns.InCombat() then
			pcall(manager.HandlePopupHide, manager, owner);
			held = false;
		end
	end

	-- The button the cursor is on, when it is one of this window's and can be pressed.
	local function Standing(cursor)
		if type(cursor.GetCurrentButton) ~= "function" then
			return nil;
		end
		local ok, button = pcall(cursor.GetCurrentButton, cursor);
		if not ok or type(button) ~= "table" then
			return nil;
		end
		local good = pcall(function()
			local parent, depth = button, 0;
			while parent ~= nil and parent ~= owner and depth < 8 do
				parent, depth = parent:GetParent(), depth + 1;
			end
			if parent ~= owner or not Pressable(button) then
				error("not ours", 0);   -- L-ok (caught two lines below, never shown)
			end
		end);
		return good and button or nil;
	end

	local function Point(button, keep)
		if not held or not owner:IsShown() or ns.InCombat() or not ns.IsGamepadMode() then
			return;
		end
		local cursor = Cursor();
		if not cursor then
			return;
		end
		pcall(cursor.RefreshButtonGroups, cursor, owner);
		if keep and Standing(cursor) then
			return;
		end
		if not Pressable(button) then
			button = type(firstButton) == "function" and firstButton() or nil;
		end
		if Pressable(button) then
			pcall(cursor.SetTargetButtonForFrame, cursor, owner, button);
		end
	end

	function self.Aim(button)
		Point(button, false);
	end

	function self.Update(button)
		Point(button, true);
	end

	function self.Shown()
		Keyboard();
		Take();
		Point(nil, false);
	end

	function self.Hidden()
		GiveUp();
	end

	owner:SetScript("OnKeyDown", function(_, key)   -- audit-ok: owner is a frame of ours (the panel, the setup)
		if ns.InCombat() then
			owner:EnableKeyboard(false);
			return;
		end
		local handled = key == "ESCAPE";
		if not pcall(owner.SetPropagateKeyboardInput, owner, not handled) then
			owner:EnableKeyboard(false);
			return;
		end
		if handled then
			onEscape();
			-- Back to passing keys on before anything can show the frame again.
			C_Timer.After(0, function()
				if not ns.InCombat() then
					pcall(owner.SetPropagateKeyboardInput, owner, true);
				end
			end);
		end
	end);

	ns.On("PLAYER_REGEN_DISABLED", function()
		if owner:IsShown() then
			owner:EnableKeyboard(false);
		end
	end);

	ns.On("PLAYER_REGEN_ENABLED", function()
		if owner:IsShown() then
			Keyboard();
			Take();
			Point(nil, true);
		elseif held then
			GiveUp();
		end
	end);

	return self;
end

-- The player's text size for a window of that size, never larger than the screen.
function Panel.Scale(width, height)
	local settings = ns.db and ns.db.settings;
	local scale = type(settings) == "table" and tonumber(settings.textScale) or 1;
	if scale ~= scale then
		scale = 1;
	end
	scale = math.max(MIN_SCALE, math.min(MAX_SCALE, scale));
	local screenWidth, screenHeight = UIParent:GetWidth(), UIParent:GetHeight();
	if type(screenWidth) == "number" and type(screenHeight) == "number" and screenWidth > 0 and screenHeight > 0 then
		scale = math.min(scale, (screenWidth - 40) / width, (screenHeight - 40) / height);
	end
	return math.max(0.5, scale);
end

-- Lesson rows --------------------------------------------------------------------------

local function HasAtlas(atlas)
	if type(C_Texture) ~= "table" or type(C_Texture.GetAtlasInfo) ~= "function" then
		return false;
	end
	local ok, info = pcall(C_Texture.GetAtlasInfo, atlas);
	return ok and info ~= nil;
end

-- The mark at the left of a lesson row. Each state has its own shape:
-- a small dot (new), a square (started), a tick (passed), a star (mastered),
-- a red square (practise), a dash (skipped).
local function SetMark(mark, state)
	mark:SetVertexColor(1, 1, 1, 1);
	if state == "passed" then
		mark:SetSize(MARK, MARK);
		Theme.SetVerdictIcon(mark, "right");
	elseif state == "mastered" then
		mark:SetSize(MARK, MARK);
		if HasAtlas(STAR_ATLAS) then
			mark:SetAtlas(STAR_ATLAS);
		else
			Theme.SetVerdictIcon(mark, "right");
			mark:SetVertexColor(Theme.Color("gold"));
		end
	elseif state == "seen" then
		mark:SetSize(8, 8);
		mark:SetColorTexture(Theme.Color("text"));
	elseif state == "practise" then
		mark:SetSize(8, 8);
		mark:SetColorTexture(Theme.Color("wrong"));
	elseif state == "skipped" then
		mark:SetSize(8, 2);
		mark:SetColorTexture(Theme.Color("muted"));
	else
		mark:SetSize(4, 4);
		mark:SetColorTexture(Theme.Color("muted"));
	end
	mark:Show();
end

local function LeftLabel(parent, font, width)
	local label = Theme.Label(parent, font, width);
	label:SetJustifyH("LEFT");
	label:SetWordWrap(false);
	label:SetMaxLines(1);
	return label;
end

local function BuildRow(parent, index)
	local row = { frame = CreateFrame("Frame", nil, parent) };
	row.frame:SetSize(INNER, ROW_HEIGHT);
	row.frame:SetPoint("TOPLEFT", 0, -(index - 1) * ROW_HEIGHT);

	-- Every other row is a shade lighter, so the eye can follow a line across.
	row.shade = row.frame:CreateTexture(nil, "BACKGROUND");
	row.shade:SetAllPoints();
	row.shade:SetColorTexture(1, 1, 1, Theme.SHADE_ALPHA);

	-- The lesson the Lesson button would open.
	row.strip = row.frame:CreateTexture(nil, "ARTWORK");
	row.strip:SetSize(2, ROW_HEIGHT - 8);
	row.strip:SetPoint("LEFT", 0, 0);
	row.strip:SetColorTexture(Theme.Color("accent"));

	row.mark = row.frame:CreateTexture(nil, "ARTWORK");
	row.mark:SetPoint("CENTER", row.frame, "LEFT", 16, 0);

	row.title = LeftLabel(row.frame, "GameFontHighlight", 290);
	row.title:SetPoint("LEFT", 32, 0);

	row.mastery = LeftLabel(row.frame, "GameFontHighlight", 44);
	row.mastery:SetJustifyH("RIGHT");
	row.mastery:SetPoint("RIGHT", -8, 0);

	row.state = LeftLabel(row.frame, "GameFontHighlightSmall", 86);
	row.state:SetJustifyH("RIGHT");
	row.state:SetPoint("RIGHT", row.mastery, "LEFT", -6, 0);

	-- A unit row: its title in small capitals over a thin line.
	row.unit = LeftLabel(row.frame, "GameFontHighlightSmall", INNER - 8);
	row.unit:SetTextColor(Theme.Color("gold"));
	row.unit:SetPoint("BOTTOMLEFT", 4, 5);
	row.rule = Theme.Divider(row.frame);
	row.rule:SetPoint("BOTTOMLEFT", 0, 1);
	row.rule:SetPoint("BOTTOMRIGHT", 0, 1);
	return row;
end

local function FillRow(row, data, index, current)
	if not data then
		row.frame:Hide();
		return;
	end
	local isUnit = data.unit ~= nil;
	row.unit:SetShown(isUnit);
	row.rule:SetShown(isUnit);
	row.title:SetShown(not isUnit);
	row.state:SetShown(not isUnit);
	row.mastery:SetShown(not isUnit);
	if isUnit then
		row.unit:SetText(Upper(data.unit));
		row.shade:Hide();
		row.strip:Hide();
		row.mark:Hide();
	else
		local look = STATES[data.state] or STATES.new;
		row.title:SetText(data.title);
		row.title:SetTextColor(Theme.Color((data.state == "new" or data.state == "skipped") and "muted" or "text"));
		row.state:SetText(look.word);
		row.state:SetTextColor(Theme.Color(look.color));
		if data.state == "new" or data.state == "skipped" then
			row.mastery:SetText("");
		else
			row.mastery:SetText(Whole(data.mastery) .. "%");
		end
		row.mastery:SetTextColor(Theme.Color(look.color));
		SetMark(row.mark, data.state);
		row.shade:SetShown(index % 2 == 0);
		row.strip:SetShown(current ~= nil and data.lesson == current);
	end
	row.frame:Show();
end

-- Twelve rows to a page. A unit row is never the last row of a page: it
-- moves to the next one, with its lessons.
local function Paginate(list)
	local result = { {} };
	for i = 1, #list do
		local current = result[#result];
		local full = #current >= ROWS;
		local orphan = list[i].unit ~= nil and #current == ROWS - 1 and list[i + 1] ~= nil;
		if full or orphan then
			current = {};
			result[#result + 1] = current;
		end
		current[#current + 1] = list[i];
	end
	return result;
end

-- The page that shows the lesson, or nil.
local function PageOf(lessonId)
	if lessonId == nil then
		return nil;
	end
	for p = 1, #pages do
		for i = 1, #pages[p] do
			if pages[p][i].lesson == lessonId then
				return p;
			end
		end
	end
	return nil;
end

-- Sync area ----------------------------------------------------------------------------
-- Under the divider: the heading "Sync", the lines of ns.Sync.Lines, and for a
-- course from skrongle.com the button "Save progress now" at the top right.
--
-- The addon cannot send anything. All the button can do is reload the
-- interface, which makes the game write the saved file; a program outside the
-- game sends it on. The button asks first, in place: its spot is taken by
-- "Reload" and "Cancel" and the lines by the explanation. ReloadUI is called
-- straight from the Reload button's click. None of it works during a fight.

local function TipOwned()
	if type(GameTooltip) ~= "table" or not saveButton then
		return false;
	end
	local ok, owned = pcall(function()
		return GameTooltip:IsOwned(saveButton);
	end);
	return ok and owned == true;
end

local function ShowTip()
	if type(GameTooltip) ~= "table" then
		return;
	end
	pcall(function()
		local r, g, b = Theme.Color("text");
		GameTooltip:SetOwner(saveButton, "ANCHOR_RIGHT");
		if InCombat() then
			GameTooltip:SetText(COMBAT_TIP, r, g, b, 1, true);
		else
			GameTooltip:SetText(SAVE_TEXT);
			GameTooltip:AddLine(SAVE_TIP, r, g, b, true);
		end
		GameTooltip:Show();   -- audit-ok: the tooltip is not protected and is ours while we own it
	end);
end

local function HideTip()
	if TipOwned() then
		pcall(GameTooltip.Hide, GameTooltip);
	end
end

local function AskReload()
	local course = ns.Course.Active();
	if not course or InCombat() then
		return;
	end
	HideTip();
	confirming = course.id;
	Panel.Refresh();
	popup.Aim(reloadButton);
end

local function CancelReload()
	confirming = nil;
	Panel.Refresh();
	popup.Aim(saveButton);
end

local function Reload()
	if InCombat() or type(ReloadUI) ~= "function" then
		CancelReload();
		return;
	end
	ReloadUI();
end

function BuildSync()
	syncArea = CreateFrame("Frame", nil, frame);
	syncArea:SetSize(INNER, SYNC_HEIGHT);
	syncArea:SetPoint("TOPLEFT", MARGIN, -TOP.sync);

	-- On the middle line of the button beside it.
	syncHeading = LeftLabel(syncArea, "GameFontHighlight", 200);
	syncHeading:SetPoint("LEFT", syncArea, "TOPLEFT", 0, -SYNC_BUTTON_HEIGHT / 2);
	syncHeading:SetText(L["Sync"]);

	for i = 1, SYNC_LINES do
		local text = Theme.Label(syncArea, "GameFontHighlightSmall", INNER);
		text:SetJustifyH("LEFT");
		text:SetJustifyV("TOP");
		text:SetMaxLines(2);
		local mark = syncArea:CreateTexture(nil, "ARTWORK");
		mark:SetSize(SYNC_MARK, SYNC_MARK);
		mark:SetPoint("TOPRIGHT", text, "TOPLEFT", -4, 1);
		mark:Hide();
		syncLines[i] = { text = text, mark = mark };
	end

	saveButton = Theme.Button(syncArea, "SkronglePanelSaveButton", 176, SYNC_BUTTON_HEIGHT);
	saveButton:SetPoint("TOPRIGHT");
	saveButton:SetText(SAVE_TEXT);
	saveButton:SetScript("OnClick", AskReload);
	-- A greyed-out button still says why when pointed at.
	saveButton:SetMotionScriptsWhileDisabled(true);
	saveButton:SetScript("OnEnter", ShowTip);
	saveButton:SetScript("OnLeave", HideTip);
	saveButton:SetScript("OnHide", HideTip);

	-- The two answers stand where the button stood.
	cancelButton = Theme.Button(syncArea, "SkronglePanelCancelReloadButton", 84, SYNC_BUTTON_HEIGHT);
	cancelButton:SetPoint("TOPRIGHT");
	cancelButton:SetText(L["Cancel"]);
	cancelButton:SetScript("OnClick", CancelReload);
	reloadButton = Theme.Button(syncArea, "SkronglePanelReloadButton", 84, SYNC_BUTTON_HEIGHT);
	reloadButton:SetPoint("TOPRIGHT", cancelButton, "TOPLEFT", -8, 0);
	reloadButton:SetText(L["Reload"]);
	reloadButton:SetScript("OnClick", Reload);

	confirmText = Theme.Label(syncArea, "GameFontHighlightSmall", INNER);
	confirmText:SetJustifyH("LEFT");
	confirmText:SetJustifyV("TOP");
	confirmText:SetMaxLines(2);
	confirmText:SetPoint("TOPLEFT", 0, -SYNC_TEXT_TOP);
	confirmText:SetTextColor(Theme.Color("text"));
	confirmText:SetText(CONFIRM_TEXT);
	confirmNote = Theme.Label(syncArea, "GameFontHighlightSmall", INNER);
	confirmNote:SetJustifyH("LEFT");
	confirmNote:SetJustifyV("TOP");
	confirmNote:SetMaxLines(2);
	confirmNote:SetPoint("TOPLEFT", confirmText, "BOTTOMLEFT", 0, -SYNC_GAP);
	confirmNote:SetTextColor(Theme.Color("muted"));
	confirmNote:SetText(CONFIRM_NOTE);

	Panel.syncArea = syncArea;
	Panel.syncLine = syncLines[1].text;
end

-- courseId is nil when no course is installed.
function FillSync(courseId, combat)
	local lines = courseId ~= nil and ns.Sync.Lines(courseId) or {};
	local syncable = courseId ~= nil and ns.Sync.Status(courseId).syncable;
	-- The question does not outlive its course, and a fight takes it away.
	if not syncable or combat or confirming ~= courseId then
		confirming = nil;
	end
	local asking = confirming ~= nil;

	syncHeading:SetShown(#lines > 0);
	local previous, previousIndent = nil, 0;
	for i = 1, SYNC_LINES do
		local row, line = syncLines[i], lines[i];
		if line then
			local tone = SYNC_TONES[line.tone] or SYNC_TONES.normal;
			local indent = tone.tick and SYNC_INDENT or 0;
			row.text:ClearAllPoints();
			if previous then
				row.text:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", indent - previousIndent, -SYNC_GAP);
			else
				row.text:SetPoint("TOPLEFT", syncArea, "TOPLEFT", indent, -SYNC_TEXT_TOP);
			end
			row.text:SetWidth(INNER - indent);
			row.text:SetText(tone.mark .. line.text);
			row.text:SetTextColor(Theme.Color(tone.color));
			row.text:SetShown(not asking);
			Theme.SetVerdictIcon(row.mark, (tone.tick and not asking) and "right" or nil);
			previous, previousIndent = row.text, indent;
		else
			row.text:SetText("");
			row.text:Hide();
			row.mark:Hide();
		end
	end

	saveButton:SetShown(syncable and not asking);
	saveButton:SetEnabled(not combat);
	reloadButton:SetShown(asking);
	cancelButton:SetShown(asking);
	confirmText:SetShown(asking);
	confirmNote:SetShown(asking);
	-- Pointed at while a fight began or ended: the tooltip follows.
	if TipOwned() then
		ShowTip();
	end
end

-- Building -----------------------------------------------------------------------------

local function Review()
	local course = ns.Course.Active();
	if not course or InCombat() then
		return;
	end
	local item = ns.Picker.Next(course.id, { avoid = lastReview });
	if not item then
		Panel.Refresh();
		return;
	end
	lastReview = item;
	-- Back to the panel when the item is done or left, unless a fight began
	-- or something else took the exercise window meanwhile.
	local function Back()
		C_Timer.After(0, function()
			if not ns.Restricted() and not ns.Window.IsOpen() then
				Panel.Show();
			end
		end);
	end
	Panel.Hide();
	if not ns.Window.Open({ item = item, header = L["Review"], onDone = Back, onLeave = Back }) then
		Panel.Show();
	end
end

local function Lesson()
	if InCombat() then
		return;
	end
	Panel.Hide();
	ns.Lesson.Command();
	if not ns.Window.IsOpen() then
		Panel.Show();
	end
end

local function OpenSettings()
	if ns.Settings.Open() then
		Panel.Hide();
	end
end

local function Turn(by)
	page = math.max(1, math.min(#pages, page + by));
	Panel.Refresh();
	-- The button just pressed may have gone grey at the end of the list.
	if popup then
		popup.Update(by > 0 and prevButton or nextButton);
	end
end

local function Build()
	frame = CreateFrame("Frame", "SkronglePanel", UIParent);
	frame:SetSize(WIDTH, HEIGHT);
	frame:SetPoint("CENTER");
	frame:SetFrameStrata("HIGH");
	frame:SetToplevel(true);
	frame:SetMovable(true);
	frame:SetClampedToScreen(true);
	frame:EnableMouse(true);
	frame:Hide();
	Theme.Panel(frame);

	-- The title bar moves the panel. Drag scripts only: a frame with a
	-- mouse-down script would be a button to the controller cursor.
	local handle = CreateFrame("Frame", nil, frame);
	handle:SetPoint("TOPLEFT");
	handle:SetPoint("TOPRIGHT");
	handle:SetHeight(Theme.TITLE_HEIGHT);
	handle:EnableMouse(true);
	handle:RegisterForDrag("LeftButton");
	handle:SetScript("OnDragStart", function()
		frame:StartMoving();
	end);
	handle:SetScript("OnDragStop", function()
		frame:StopMovingOrSizing();
	end);

	Theme.Title(frame, "Skrongle");   -- L-ok (the addon's name)

	-- The course, as the heading under the title bar.
	courseText = LeftLabel(frame, "GameFontNormalLarge", INNER);
	courseText:SetPoint("TOPLEFT", frame, "TOPLEFT", MARGIN, -TOP.title);
	courseText:SetTextColor(Theme.Color("gold"));

	-- The controller's B button presses a button with "CloseButton" in its name.
	closeButton = Theme.CloseButton(handle, "SkronglePanelCloseButton", frame);
	closeButton:SetScript("OnClick", function()
		Panel.Hide();
	end);

	statsText = LeftLabel(frame, "GameFontHighlight", INNER);
	statsText:SetPoint("TOPLEFT", MARGIN, -TOP.stats);

	-- Today's goal.
	local bar;
	bar, barFill = Theme.Bar(frame, INNER, BAR_HEIGHT);
	bar:SetPoint("TOPLEFT", MARGIN, -TOP.bar);
	barText = Theme.Label(bar, "GameFontHighlightSmall", INNER);
	barText:SetPoint("CENTER");
	barText:SetMaxLines(1);

	lessonButton = Theme.Button(frame, "SkronglePanelLessonButton", BUTTON_WIDTH, BUTTON_HEIGHT);
	lessonButton:SetPoint("TOPLEFT", MARGIN, -TOP.actions);
	lessonButton:SetScript("OnClick", Lesson);
	reviewButton = Theme.Button(frame, "SkronglePanelReviewButton", BUTTON_WIDTH, BUTTON_HEIGHT);
	reviewButton:SetPoint("TOP", frame, "TOP", 0, -TOP.actions);
	reviewButton:SetText(L["Review"]);
	reviewButton:SetScript("OnClick", Review);
	settingsButton = Theme.Button(frame, "SkronglePanelSettingsButton", BUTTON_WIDTH, BUTTON_HEIGHT);
	settingsButton:SetPoint("TOPRIGHT", -MARGIN, -TOP.actions);
	settingsButton:SetText(L["Settings"]);
	settingsButton:SetScript("OnClick", OpenSettings);

	hintText = LeftLabel(frame, "GameFontHighlightSmall", INNER);
	hintText:SetPoint("TOPLEFT", MARGIN, -TOP.hint);
	hintText:SetTextColor(Theme.Color("muted"));

	-- The lessons stand in a sunken pane, like the lists of the game's own windows.
	local pane = CreateFrame("Frame", nil, frame);
	Theme.Inset(pane);
	local list = CreateFrame("Frame", nil, frame);
	list:SetSize(INNER, ROWS * ROW_HEIGHT);
	list:SetPoint("TOPLEFT", MARGIN, -TOP.list);
	pane:SetPoint("TOPLEFT", list, "TOPLEFT", -4, 3);
	pane:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", 4, -3);
	for i = 1, ROWS do
		rows[i] = BuildRow(list, i);
	end
	emptyText = Theme.Label(list, "GameFontHighlight", INNER - 80);
	emptyText:SetPoint("CENTER");
	emptyText:SetTextColor(Theme.Color("muted"));
	emptyText:Hide();

	prevButton = Theme.ArrowButton(frame, "SkronglePanelPrevButton", "prev");
	prevButton:SetPoint("TOPRIGHT", frame, "TOP", -70, -(TOP.pager - 2));
	prevButton:SetScript("OnClick", function()
		Turn(-1);
	end);
	nextButton = Theme.ArrowButton(frame, "SkronglePanelNextButton", "next");
	nextButton:SetPoint("TOPLEFT", frame, "TOP", 70, -(TOP.pager - 2));
	nextButton:SetScript("OnClick", function()
		Turn(1);
	end);
	pageText = Theme.Label(frame, "GameFontHighlightSmall", 130);
	pageText:SetPoint("TOP", frame, "TOP", 0, -(TOP.pager + 6));
	pageText:SetTextColor(Theme.Color("muted"));
	pageText:SetMaxLines(1);

	-- Beside the pager: the level or lesson the course is started at (UI/Start.lua).
	startButton = Theme.Button(frame, "SkronglePanelStartButton", 130, BUTTON_HEIGHT);
	startButton:SetPoint("TOPLEFT", MARGIN, -TOP.pager);
	startButton:SetText(L["Where to start"]);
	startButton:SetScript("OnClick", function()
		if ns.Start.Show() then
			Panel.Hide();
		end
	end);

	local divider = Theme.Divider(frame);
	divider:SetPoint("TOPLEFT", MARGIN, -TOP.divider);
	divider:SetPoint("TOPRIGHT", -MARGIN, -TOP.divider);

	BuildSync();

	warnText = Theme.Label(frame, "GameFontHighlightSmall", INNER);
	warnText:SetPoint("TOPLEFT", MARGIN, -WARN_TOP);
	warnText:SetJustifyH("LEFT");
	warnText:SetJustifyV("TOP");
	warnText:SetMaxLines(2);
	warnText:Hide();

	-- Everything under the title, with the anchors it was given above.
	shifting = {
		{ statsText, { "TOPLEFT", frame, "TOPLEFT", MARGIN, -TOP.stats } },
		{ bar, { "TOPLEFT", frame, "TOPLEFT", MARGIN, -TOP.bar } },
		{ lessonButton, { "TOPLEFT", frame, "TOPLEFT", MARGIN, -TOP.actions } },
		{ reviewButton, { "TOP", frame, "TOP", 0, -TOP.actions } },
		{ settingsButton, { "TOPRIGHT", frame, "TOPRIGHT", -MARGIN, -TOP.actions } },
		{ hintText, { "TOPLEFT", frame, "TOPLEFT", MARGIN, -TOP.hint } },
		{ list, { "TOPLEFT", frame, "TOPLEFT", MARGIN, -TOP.list } },
		{ prevButton, { "TOPRIGHT", frame, "TOP", -70, -TOP.pager } },
		{ nextButton, { "TOPLEFT", frame, "TOP", 70, -TOP.pager } },
		{ pageText, { "TOP", frame, "TOP", 0, -(TOP.pager + 6) } },
		{ startButton, { "TOPLEFT", frame, "TOPLEFT", MARGIN, -TOP.pager } },
		{ divider, { "TOPLEFT", frame, "TOPLEFT", MARGIN, -TOP.divider }, { "TOPRIGHT", frame, "TOPRIGHT", -MARGIN, -TOP.divider } },
		{ syncArea, { "TOPLEFT", frame, "TOPLEFT", MARGIN, -TOP.sync } },
	};

	popup = Panel.Popup(frame, Panel.Hide, function()
		if Pressable(lessonButton) then
			return lessonButton;
		elseif Pressable(reviewButton) then
			return reviewButton;
		end
		return settingsButton;
	end);
end

-- Filling ------------------------------------------------------------------------------

-- The line under the three buttons: the one thing worth knowing right now.
local function Hint(summary, combat)
	local settings = ns.db and ns.db.settings;
	if combat then
		return L["Lessons and reviews wait until you are out of combat."];
	elseif summary.resume then
		return (L["Paused: %s, step %s of %s"]):format(summary.resume.title, Whole(summary.resume.index),
			Whole(summary.resume.total));
	elseif type(settings) == "table" and not settings.enabled then
		return L["Skrongle is off: no questions, no nameplate words. Turn it on in Settings."];
	elseif summary.lessonsTotal == 0 then
		return "";
	elseif summary.lessonsSeen == 0 then
		return L["Take your first lesson. What it teaches comes back as reviews."];
	elseif summary.wordsDue > 0 then
		return (L["%s due for review."]):format(Plural(summary.wordsDue, L["word is"], L["words are"]));
	elseif summary.retryLesson then
		return (L["Not passed yet: %s. The Lesson button repeats it."]):format(summary.retryLesson.title);
	elseif not summary.nextLesson then
		return L["Every lesson has been taught. Reviews keep them fresh."];
	end
	return "";
end

local function FillEmpty(text)
	for i = 1, ROWS do
		rows[i].frame:Hide();
	end
	emptyText:SetText(text);
	emptyText:Show();
	prevButton:Hide();
	nextButton:Hide();
	pageText:Hide();
end

local function FillList(summary, current)
	pages = Paginate(summary.rows);
	page = math.max(1, math.min(#pages, page));
	if #summary.rows == 0 then
		FillEmpty(L["This course has no lessons yet."]);
		return;
	end
	emptyText:Hide();
	local shown = pages[page];
	for i = 1, ROWS do
		FillRow(rows[i], shown[i], i, current);
	end
	-- One page needs no arrows: fewer stops for the controller cursor.
	local many = #pages > 1;
	prevButton:SetShown(many);
	nextButton:SetShown(many);
	pageText:SetShown(many);
	prevButton:SetEnabled(page > 1);
	nextButton:SetEnabled(page < #pages);
	pageText:SetText((L["Page %s of %s"]):format(Whole(page), Whole(#pages)));
end

-- The lesson the Lesson button opens, as far as the panel can know it.
local function CurrentLesson(summary)
	if summary.resume then
		return summary.resume.lesson;
	elseif summary.retryLesson then
		return summary.retryLesson.id;
	end
	return summary.nextLesson and summary.nextLesson.id or nil;
end

local function Summarize()
	local course = ns.Course.Active();
	if not course or not ns.db then
		return nil;
	end
	return ns.Summary.Course(course.id, ns.Now());
end

-- Moves everything under the title down by `by` and makes the panel that
-- much taller. Does nothing when it is there already.
local function Shift(by)
	if by == shift then
		return;
	end
	shift = by;
	for i = 1, #shifting do
		local region = shifting[i][1];
		region:ClearAllPoints();
		for k = 2, #shifting[i] do
			local point = shifting[i][k];
			region:SetPoint(point[1], point[2], point[3], point[4], point[5] - by);
		end
	end
	frame:SetHeight(HEIGHT + by);
end

local function Fill(summary)
	local combat = InCombat();
	local warning = summary and Panel.ScriptWarning(ns.Course.Get(summary.id)) or nil;
	Shift(warning and WARN_SHIFT or 0);
	warnText:SetShown(warning ~= nil);
	-- Never by colour alone: Tone puts "! " in front.
	warnText:SetText(warning and Theme.Tone("warn", warning) or "");
	frame:SetScale(Panel.Scale(WIDTH, HEIGHT + shift));
	settingsButton:SetEnabled(true);
	startButton:SetShown(summary ~= nil);

	if not summary then
		courseText:SetText("");
		statsText:SetText(Panel.StatLine(nil));
		statsText:SetTextColor(Theme.Color("muted"));
		barFill:Hide();
		barText:SetText("");
		lessonButton:SetText(L["Next lesson"]);
		lessonButton:Disable();
		reviewButton:Disable();
		hintText:SetText("");
		pages, page = { {} }, 1;
		FillEmpty(L["No course is installed.\nReinstall Skrongle to get the built-in course back."]);
		FillSync(nil, combat);
		return;
	end

	courseText:SetText(summary.title);
	statsText:SetText(Panel.StatLine(summary));
	statsText:SetTextColor(Theme.Color("text"));

	local of = math.max(1, tonumber(summary.goalOf) or 20);
	local points = math.max(0, tonumber(summary.goalPoints) or 0);
	local share = math.min(1, points / of);
	barFill:SetWidth(math.max(1, INNER * share));
	barFill:SetShown(share > 0);
	barText:SetText((L["Today %s / %s"]):format(Whole(points), Whole(of)));

	if summary.resume then
		lessonButton:SetText(L["Continue lesson"]);
	elseif summary.retryLesson then
		lessonButton:SetText(L["Repeat lesson"]);
	elseif summary.nextLesson then
		lessonButton:SetText(L["Next lesson"]);
	else
		lessonButton:SetText(L["All lessons taught"]);
	end
	lessonButton:SetEnabled(not combat
		and (summary.resume ~= nil or summary.retryLesson ~= nil or summary.nextLesson ~= nil));

	-- Review is on when the picker has something to ask.
	local canReview = false;
	if not combat then
		local ok, item = pcall(ns.Picker.Next, summary.id, { avoid = lastReview });
		canReview = ok and item ~= nil;
	end
	reviewButton:SetEnabled(canReview);

	hintText:SetText(Hint(summary, combat));
	FillList(summary, CurrentLesson(summary));
	FillSync(summary.id, combat);
end

-- Public -------------------------------------------------------------------------------

function Panel.IsShown()
	return frame ~= nil and frame:IsShown();
end

function Panel.Refresh()
	if not Panel.IsShown() then
		return;
	end
	Fill(Summarize());
	popup.Update();
end

function Panel.Show()
	if not ns.db then
		return;
	end
	if not frame then
		Build();
	end
	if frame:IsShown() then
		Panel.Refresh();
		return;
	end
	local summary = Summarize();
	-- Open on the page of the lesson that is next.
	if summary then
		pages = Paginate(summary.rows);
		page = PageOf(CurrentLesson(summary)) or 1;
	end
	frame:Show();
	frame:Raise();
	Fill(summary);
	popup.Shown();
end

function Panel.Hide()
	if frame and frame:IsShown() then
		-- An unanswered "Reload / Cancel" does not wait for the next visit.
		confirming = nil;
		frame:Hide();
		popup.Hidden();
	end
end

function Panel.Toggle()
	if Panel.IsShown() then
		Panel.Hide();
	else
		Panel.Show();
	end
end

-- Events -------------------------------------------------------------------------------

-- After every answer, and after a reconcile or a reset.
ns.Journal.OnChange(function()
	Panel.Refresh();
end);

ns.On("PLAYER_REGEN_DISABLED", function()
	fighting = true;
	Panel.Refresh();
end);

ns.On("PLAYER_REGEN_ENABLED", function()
	fighting = false;
	Panel.Refresh();
	-- The game may lift its combat restrictions a moment after this event.
	if ns.InCombat() then
		C_Timer.After(0.5, Panel.Refresh);
	end
end);

-- The minimap's addon list ---------------------------------------------------------------
-- The TOC names these three functions (## AddonCompartmentFunc...), so they
-- have to be globals. The game calls them with the addon's name first.

function Skrongle_OnAddonCompartmentClick()
	Panel.Toggle();
end

function Skrongle_OnAddonCompartmentEnter(_, button)
	if type(GameTooltip) ~= "table" or button == nil then
		return;
	end
	pcall(function()
		GameTooltip:SetOwner(button, "ANCHOR_LEFT");
		GameTooltip:SetText("Skrongle");   -- L-ok (the addon's name)
		local r, g, b = Theme.Color("text");
		GameTooltip:AddLine(Panel.StatLine(Summarize()), r, g, b);
		GameTooltip:Show();   -- audit-ok: the tooltip is not protected and is ours while we own it
	end);
end

function Skrongle_OnAddonCompartmentLeave()
	if type(GameTooltip) == "table" then
		pcall(GameTooltip.Hide, GameTooltip);
	end
end
