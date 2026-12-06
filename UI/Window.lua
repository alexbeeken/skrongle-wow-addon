-- Window.lua: the exercise window. Every question, game and teaching card the
-- player sees is drawn in this one frame.
--
-- The window owns the frame around an exercise: the game's window art with
-- the course title in its title bar, the header line, progress dots, the
-- sunken pane the exercise is drawn in, the feedback after an answer ("Correct" / "Not quite", the
-- right answer, the explanation), the Continue and Leave buttons, the goal
-- line, recording, combat, Escape and the controller. What is inside the
-- frame is drawn by a RENDERER, one per exercise kind, each in its own file
-- under UI/Exercises/. Renderer files never need to change this one.
--
-- ============================================================================
-- FOR CALLERS (lesson sessions, gates, flights)
-- ============================================================================
--
--   ns.Window.Open(opts) -> boolean
--     opts = {
--       item     = <item from ns.Items>,        -- required
--       target   = frame or nil,                -- nil: standalone, centred. A frame: the window
--                                               --   covers it (an NPC window) and takes its clicks.
--       header   = string or nil,               -- small line under the course title
--       progress = { index = n, total = n },    -- progress dots; nil for none
--       onDone   = function(result) end,        -- the item was answered and the player moved on
--       onLeave  = function(result) end,        -- Leave, Escape, combat, or the target closed
--     }
--     Returns false and does nothing in combat (and during an encounter, a
--     challenge-mode dungeon or a PvP match: ns.Restricted), when opts.item
--     is nil, or when no renderer is registered for item.kind.
--     Open while open swaps the item in place, with no flicker; the earlier
--     onDone and onLeave are dropped. onDone may call Open for the next item;
--     if it does not, the window closes after onDone returns.
--     onLeave gets nil when the player left before answering, and the result
--     when they left on the feedback screen (the answer is already recorded
--     then). Nothing is recorded by leaving.
--
--   ns.Window.Close()            closes without running onDone or onLeave
--   ns.Window.IsOpen() -> boolean
--   ns.Window.Target() -> frame or nil
--   ns.Window.Result(item) -> result or nil
--     The recorded result of `item` while it is on screen and already
--     answered (its feedback is showing), else nil. For a caller about to
--     Close() the window itself: Close runs no callback, so without this the
--     caller cannot know the step was answered and would ask it again.
--   ns.Window.HasRenderer(kind) -> boolean
--
-- The window records the result itself, through ns.Record.Apply, unless
-- item.record == false. Callers and renderers never record.
--
-- ============================================================================
-- FOR RENDERERS (UI/Exercises/*.lua)
-- ============================================================================
--
--   ns.Window.RegisterRenderer(kind, renderer)
--     renderer = {
--       Build = function(parent) return view end,
--         Called once per renderer table, the first time it is needed (one
--         table registered for two kinds, say choice and claim, is built once
--         and shares its view). Create your frames
--         under `parent` (the renderer area) and return any table: your view.
--         Put everything in one frame of your own under parent and keep it in
--         the view (view.frame); store state in the view table, never as a
--         field on a frame.
--       Show = function(view, item, finish, ctx) end,
--         Fill and show. Call finish(result) exactly once, when the player
--         has answered; later calls are ignored. Lay out from ctx, every time:
--         the same view is used in both window sizes.
--       Hide = function(view) end,
--         Hide everything and clear EditBox focus (a focused EditBox that is
--         hidden eats the player's keys). Called before another item is
--         shown and whenever the window closes.
--       Key = function(view, key) return used end,   -- optional
--         Digits "1" to "6" pressed on the keyboard while the item is
--         unanswered. Return true when the key was used.
--     }
--     ctx = { width = number, height = number,   -- the renderer area: 400 x 300 standalone, 296 x 230 compact
--             compact = boolean,                 -- true over an NPC window
--             gamepad = boolean,                 -- the controller UI is on: no typing, offer tiles
--             course = <course table> }          -- ns.Course.Get(item.course); may be nil
--     result = { correct = true | false | nil,   -- nil: nothing was judged (cards)
--                answer = string or nil,         -- what the player gave
--                misses = table or nil,          -- match only: { [term] = true } for terms paired wrongly
--                note = string or nil,           -- an extra feedback line ("Check the accents.")
--                silent = true or nil }          -- record, but show no feedback (self-graded flashcards)
--
--   After finish(result) the window records the result and, unless correct is
--   nil or silent is set, shows the feedback: a verdict icon with "Correct"
--   or "Not quite"; when wrong, "Answer: ..." (item.data.answer for choice,
--   claim, text, number; item.answer for wordpick; item.data.text for build;
--   nothing for the other kinds); item.data.explanation or item.data.why;
--   and result.note. The renderer stays visible under it, so mark the right
--   and wrong buttons (ns.Theme.SetVerdict) and disable your buttons before
--   calling finish. Renderers draw no "Correct" text of their own.
--
--   Course text (prompts, options, explanations) is already safe for SetText.
--   Never pass it through ns.Text.Sanitize again.
--
-- Widgets: use ns.Theme so everything matches the game: Option for anything
-- the player chooses (an answer, a word tile), Button (the red one) for
-- anything the player does (Check, Show answer), and FitButton, Label,
-- SetSelected, SetVerdict, Color. Also here:
--
--   ns.Window.CharRow(parent, editBox, chars) -> Frame
--     A row of 24 x 24 buttons, one per special character of the course (at
--     most 12), each typing its character into editBox. Anchor the returned
--     frame yourself; it is hidden when chars is empty or nil. Safe to call
--     on every Show: one row is kept per editBox and refilled.
--
-- Controller. The game's controller cursor walks every Button and EditBox
-- under the window by itself (d-pad or stick moves, A presses, B presses
-- Leave). Two things help it:
--
--   ns.Window.Focus(button)
--     Puts the cursor on `button`. Call it in Show for the button the player
--     most likely wants; without it the cursor starts on the top-left enabled
--     button of the renderer. Does nothing without a controller.
--   ns.Window.RefreshButtons()
--     Call after creating or re-arranging buttons AFTER Show has returned
--     (for example tiles that appear when another is pressed), so the cursor
--     learns about them. Not needed for anything done inside Show.
--
--   Do not give a plain Frame an OnMouseDown or OnMouseUp script: the cursor
--   treats such a frame as a button. Use Button frames for anything pressable.
--
-- Trying a renderer in the game:
--
--   ns.Window.RegisterSample(kind, builder)   -- builder = function(course) return item or nil end
--     Build an item of your kind from the course, whether or not its lessons
--     have been seen: go through ns.Course.Lessons(course.id) in order, take
--     ns.Course.Lesson(course.id, header.id), and use the first lesson that
--     has what the kind needs.
--   ns.Window.Test(kind)                      -- "/skrongle test [kind]"; nil picks a kind at random
--
-- ============================================================================
--
-- Nothing is stored on the frames themselves (see UI/Theme.lua).

local addonName, ns = ...

local L = ns.L;

local Window = {};
ns.Window = Window;

local Theme = ns.Theme;

local RIGHT_DELAY = 0.9;         -- seconds "Correct" stays before moving on
local TARGET_CHECK = 0.1;        -- seconds between looks at the guarded window
local MIN_SCALE, MAX_SCALE = 0.8, 1.6;
local MIN_COMPACT_SCALE = 0.6;
local CHAR_SIZE, CHAR_GAP, MAX_CHARS = 24, 4, 12;
local CONTINUE_WIDTH, CONTINUE_HEIGHT = 140, 24;
local LEAVE_WIDTH, LEAVE_HEIGHT = 120, 22;
local PANE_SIDE, PANE_END = 4, 2;   -- how far the sunken pane reaches past the renderer area
local MAX_DETAIL_LINES = 4;      -- answer, explanation and note together

-- Distances are from the top of the content panel unless they say bottom.
-- The top 21 px of the window are its title bar (Theme.TITLE_HEIGHT).
local LAYOUT = {
	standalone = {
		width = 440, height = 500, areaWidth = 400, areaHeight = 300,
		header = 36, dots = 54, area = 72, verdict = 378, detail = 398,
		buttonsBottom = 24, statusBottom = 8,
	},
	compact = {
		width = 320, height = 400, areaWidth = 296, areaHeight = 230,
		header = 27, dots = 43, area = 56, verdict = 290, detail = 308,
		buttonsBottom = 22, statusBottom = 6,
	},
};

local ANSWER_FROM_DATA = { choice = true, claim = true, text = true, number = true };

local renderers = {};            -- kind -> renderer
local views = {};                -- renderer -> the view its Build returned
local samples = {};              -- kind -> builder
local sampleKinds = {};          -- kinds with a sample, in registration order

local frame, content, area, pane;
local titleText, headerText, dots, statusText;
local verdictIcon, verdictText, answerText, explainText, noteText;
local continueButton, leaveButton, exitButton;

-- The item on screen:
--   { opts, item, kind, renderer, view, finished, result, done }
local current;
local focusHeld = false;         -- the controller focus manager knows about the frame
local wantedFocus;               -- the button a renderer asked the cursor to start on
local charRows = setmetatable({}, { __mode = "k" });   -- editBox -> { frame, buttons, chars }

-- Controller focus ---------------------------------------------------------------------
-- The window asks for focus the same way the game's own popups do. These
-- calls are refused in combat, so a hide that happens in combat is finished
-- when combat ends.

local function FocusManager()
	local manager = type(GamepadMode) == "table" and GamepadMode.FrameControlsManager;
	if type(manager) == "table" and type(manager.HandlePopupShown) == "function"
		and type(manager.HandlePopupHide) == "function" then
		return manager;
	end
	return nil;
end

local function TakeFocus()
	local manager = FocusManager();
	if manager and not focusHeld and ns.IsGamepadMode() and not ns.InCombat() then
		focusHeld = pcall(manager.HandlePopupShown, manager, frame);
	end
end

local function GiveUpFocus()
	local manager = FocusManager();
	if manager and focusHeld and not ns.InCombat() then
		pcall(manager.HandlePopupHide, manager, frame);
		focusHeld = false;
	end
end

-- The game's controller cursor, when it is there and has what we call.
local function Cursor()
	local cursor = SmartNavigation;
	if type(cursor) == "table" and type(cursor.RefreshButtonGroups) == "function"
		and type(cursor.SetTargetButtonForFrame) == "function" then
		return cursor;
	end
	return nil;
end

-- The top-most, then left-most, enabled button or edit box under `parent`.
local function FirstButton(parent)
	local best, bestTop, bestLeft;
	local function Visit(region)
		local children = { region:GetChildren() };
		for i = 1, #children do
			local child = children[i];
			if child:IsVisible() then
				local isButton = child:IsObjectType("Button");
				if (isButton and child:IsEnabled()) or child:IsObjectType("EditBox") then
					local top, left = child:GetTop() or 0, child:GetLeft() or 0;
					if not best or top > bestTop + 1 or (math.abs(top - bestTop) <= 1 and left < bestLeft) then
						best, bestTop, bestLeft = child, top, left;
					end
				end
				Visit(child);
			end
		end
	end
	Visit(parent);
	return best;
end

-- Tells the cursor which buttons exist now and where to stand.
local function UpdateCursor()
	if not (frame and current and focusHeld) or ns.InCombat() or not ns.IsGamepadMode() then
		return;
	end
	local cursor = Cursor();
	if not cursor then
		return;
	end
	-- The cursor listed the window's buttons when it took focus; a renderer
	-- built since then is unknown to it.
	pcall(cursor.RefreshButtonGroups, cursor, frame);
	local button = wantedFocus;
	if not (button and button:IsVisible()) then
		button = nil;
		if current.finished and continueButton:IsVisible() then
			button = continueButton;
		end
		if not button then
			local ok, found = pcall(FirstButton, area);
			button = ok and found or nil;
		end
		button = button or leaveButton;
	end
	pcall(cursor.SetTargetButtonForFrame, cursor, frame, button);
end

function Window.Focus(button)
	wantedFocus = button;
	if current and current.shown then
		UpdateCursor();
	end
end

function Window.RefreshButtons()
	if current and current.shown then
		UpdateCursor();
	end
end

-- Text ---------------------------------------------------------------------------------

local function Whole(number)
	return ("%d"):format(math.floor((tonumber(number) or 0) + 0.0001));
end

local function ShowStatus()
	local item = current and current.item;
	local course = item and ns.Course.Get(item.course);
	if not course then
		statusText:SetText("");
		return;
	end
	local points, of, streak = ns.Progress.Goal(course.id, ns.Now());
	statusText:SetText((L["Goal %s / %s  ·  Streak %s"]):format(Whole(points), Whole(of), Whole(streak)));
end

-- The right answer to show after a wrong one, or nil.
local function AnswerOf(item)
	local data = type(item.data) == "table" and item.data or nil;
	local answer;
	if ANSWER_FROM_DATA[item.kind] then
		answer = data and data.answer;
		if item.kind == "claim" then
			answer = (answer == "true" and L["True"]) or (answer == "false" and L["False"]) or answer;
		end
	elseif item.kind == "wordpick" then
		answer = item.answer;
	elseif item.kind == "build" then
		answer = data and data.text;
	end
	if type(answer) == "string" and answer ~= "" then
		return answer;
	end
	return nil;
end

local function Filled(text)
	return type(text) == "string" and text:find("%S") ~= nil;
end

-- Feedback -----------------------------------------------------------------------------

local function HideFeedback()
	verdictIcon:Hide();
	verdictText:Hide();
	answerText:Hide();
	explainText:Hide();
	noteText:Hide();
	continueButton:Hide();
end

local function ShowFeedback(item, result)
	local layout = current.layout;
	local correct = result.correct == true;
	Theme.SetVerdictIcon(verdictIcon, correct and "right" or "wrong");
	verdictText:SetText(correct and L["Correct"] or L["Not quite"]);
	verdictText:SetTextColor(Theme.Color(correct and "right" or "wrong"));
	verdictText:Show();

	local data = type(item.data) == "table" and item.data or {};
	local answer = not correct and AnswerOf(item) or nil;
	local explanation = Filled(data.explanation) and data.explanation or (Filled(data.why) and data.why or nil);
	local note = Filled(result.note) and result.note or nil;

	-- Answer, explanation, note, top to bottom; the explanation gets the lines
	-- the other two leave, three at most.
	local lines = MAX_DETAIL_LINES - (answer and 1 or 0) - (note and 1 or 0);
	explainText:SetMaxLines(math.min(3, lines));
	local previous;
	local function Place(label, text)
		if not text then
			label:Hide();
			return;
		end
		label:SetText(text);
		label:ClearAllPoints();
		if previous then
			label:SetPoint("TOP", previous, "BOTTOM", 0, -2);
		else
			label:SetPoint("TOP", content, "TOP", 0, -layout.detail);
		end
		label:Show();
		previous = label;
	end
	Place(answerText, answer and (L["Answer: %s"]):format(answer) or nil);
	Place(explainText, explanation);
	Place(noteText, note);

	continueButton:Show();
end

-- Closing ------------------------------------------------------------------------------

local function HideRenderer(session)
	if session.view ~= nil and type(session.renderer.Hide) == "function" then
		session.renderer.Hide(session.view);
	end
end

local function CloseNow()
	local session = current;
	current = nil;
	wantedFocus = nil;
	if session then
		HideRenderer(session);
	end
	if frame then
		GiveUpFocus();
		frame:Hide();
	end
end

-- Hide, record nothing, tell the caller.
local function Leave()
	local session = current;
	if not session then
		return;
	end
	local onLeave = session.opts.onLeave;
	local result = session.finished and session.result or nil;
	CloseNow();
	if type(onLeave) == "function" then
		onLeave(result);
	end
end

-- The player has seen the feedback (or there was none): hand over.
local function Done(session)
	if current ~= session or not session.finished or session.done then
		return;
	end
	session.done = true;
	local onDone = session.opts.onDone;
	local ok, problem = true, nil;
	if type(onDone) == "function" then
		ok, problem = pcall(onDone, session.result);
	end
	-- onDone opens the next item or it does not; a window nobody refilled closes.
	if current == session then
		CloseNow();
	end
	if not ok then
		error(problem, 0);
	end
end

-- Runs fn after delay unless the item has changed or closed by then.
local function Later(delay, session, fn)
	C_Timer.After(delay, function()
		if current == session then
			fn(session);
		end
	end);
end

local function Finish(session, result)
	if current ~= session or session.finished then
		return;
	end
	if type(result) ~= "table" then
		result = {};
	end
	session.finished = true;
	session.result = result;
	wantedFocus = nil;
	if session.item.record ~= false then
		ns.Record.Apply(session.item, result);
	end
	ShowStatus();
	if result.correct == nil or result.silent then
		Done(session);
		return;
	end
	ShowFeedback(session.item, result);
	UpdateCursor();
	if result.correct == true then
		Later(RIGHT_DELAY, session, Done);
	end
end

-- Keyboard -----------------------------------------------------------------------------

local DIGITS = { ["1"] = true, ["2"] = true, ["3"] = true, ["4"] = true, ["5"] = true, ["6"] = true };

-- True when the key was used and must not reach the game.
local function HandleKey(key)
	local session = current;
	if not session then
		return false;
	end
	if key == "ESCAPE" then
		Leave();
		return true;
	end
	if key == "ENTER" or key == "SPACE" then
		if session.finished and not session.done and continueButton:IsShown() then
			Done(session);
			return true;
		end
		return false;
	end
	if DIGITS[key] and not session.finished and type(session.renderer.Key) == "function" then
		return session.renderer.Key(session.view, key) == true;
	end
	return false;
end

-- Frames -------------------------------------------------------------------------------

local function Build()
	frame = CreateFrame("Frame", "SkrongleWindow", UIParent);
	frame:SetFrameStrata("DIALOG");
	frame:SetToplevel(true);
	frame:EnableMouse(true);
	frame:EnableMouseWheel(true);
	frame:SetScript("OnMouseWheel", function() end);
	frame:Hide();
	Theme.Panel(frame);

	content = CreateFrame("Frame", nil, frame);
	content:SetPoint("CENTER");

	-- The course title stands in the title bar, at the game's size for it.
	titleText = Theme.Title(frame);
	-- The X of every game window. The Leave button below does the same and is
	-- the one the controller's B presses (its name holds "CloseButton").
	exitButton = Theme.CloseButton(frame, "SkrongleWindowExitButton");

	headerText = Theme.Label(content, "GameFontHighlightSmall");
	headerText:SetTextColor(Theme.Color("muted"));
	headerText:SetMaxLines(1);

	dots = Theme.Dots(content);

	-- The exercise is drawn in a sunken pane, like the text of a quest.
	pane = CreateFrame("Frame", nil, content);
	Theme.Inset(pane);
	area = CreateFrame("Frame", nil, content);

	verdictText = content:CreateFontString(nil, "OVERLAY", "GameFontHighlight");
	verdictText:SetWordWrap(false);
	verdictIcon = content:CreateTexture(nil, "OVERLAY");
	verdictIcon:SetSize(16, 16);
	verdictIcon:SetPoint("RIGHT", verdictText, "LEFT", -5, 0);

	answerText = Theme.Label(content, "GameFontHighlightSmall");
	answerText:SetTextColor(Theme.Color("text"));
	answerText:SetMaxLines(1);
	explainText = Theme.Label(content, "GameFontHighlightSmall");
	explainText:SetTextColor(Theme.Color("muted"));
	explainText:SetMaxLines(3);
	noteText = Theme.Label(content, "GameFontHighlightSmall");
	noteText:SetTextColor(Theme.Color("gold"));
	noteText:SetMaxLines(1);

	continueButton = Theme.Button(content, "SkrongleWindowContinueButton", CONTINUE_WIDTH, CONTINUE_HEIGHT);
	continueButton:SetText(L["Continue"]);
	continueButton:SetScript("OnClick", function()
		if current then
			Done(current);
		end
	end);

	-- The controller's B button presses a button with "CloseButton" in its name.
	leaveButton = Theme.Button(content, "SkrongleWindowCloseButton", LEAVE_WIDTH, LEAVE_HEIGHT);
	leaveButton:SetText(L["Leave"]);
	leaveButton:SetScript("OnClick", Leave);
	exitButton:SetScript("OnClick", Leave);

	statusText = Theme.Label(content, "GameFontDisableSmall");
	statusText:SetTextColor(Theme.Color("muted"));
	statusText:SetMaxLines(1);

	HideFeedback();

	-- Escape leaves, Enter or Space continues, digits go to the renderer.
	-- Everything else passes through, so the player can still move.
	frame:EnableKeyboard(true);
	frame:SetScript("OnKeyDown", function(self, key)
		if ns.InCombat() then
			return;
		end
		local handled = HandleKey(key);
		if not ns.InCombat() then
			self:SetPropagateKeyboardInput(not handled);
		end
	end);

	-- The guarded window can close under ours: the player walks away, presses
	-- Escape, or the NPC dies.
	local sinceCheck = 0;
	frame:SetScript("OnUpdate", function(_, elapsed)
		sinceCheck = sinceCheck + (elapsed or 0);
		if sinceCheck < TARGET_CHECK then
			return;
		end
		sinceCheck = 0;
		local target = current and current.opts.target;
		if target and not target:IsVisible() then
			Leave();
		end
	end);
end

-- The player's text size, kept inside what the layout can take.
local function TextScale()
	local settings = ns.db and ns.db.settings;
	local scale = type(settings) == "table" and tonumber(settings.textScale) or 1;
	if scale ~= scale then
		scale = 1;
	end
	return math.max(MIN_SCALE, math.min(MAX_SCALE, scale));
end

-- Sizes and places everything for one of the two shapes.
local function Arrange(target)
	local layout = target and LAYOUT.compact or LAYOUT.standalone;
	local scale = TextScale();

	frame:ClearAllPoints();
	if target then
		frame:SetAllPoints(target);
		-- Larger text must still fit inside the window we cover.
		local width, height = frame:GetWidth(), frame:GetHeight();
		if type(width) == "number" and type(height) == "number" and width > 0 and height > 0 then
			scale = math.min(scale, width / layout.width, height / layout.height);
			scale = math.max(MIN_COMPACT_SCALE, scale);
		end
	else
		frame:SetSize(layout.width * scale, layout.height * scale);
		frame:SetPoint("CENTER", UIParent, "CENTER", 0, 40);
	end

	content:SetScale(scale);
	content:SetSize(layout.width, layout.height);
	local side = (layout.width - layout.areaWidth) / 2;

	headerText:ClearAllPoints();
	headerText:SetPoint("TOP", content, "TOP", 0, -layout.header);
	headerText:SetWidth(layout.areaWidth);
	dots:ClearAllPoints();
	dots:SetPoint("TOP", content, "TOP", 0, -layout.dots);

	area:ClearAllPoints();
	area:SetPoint("TOP", content, "TOP", 0, -layout.area);
	area:SetSize(layout.areaWidth, layout.areaHeight);
	pane:ClearAllPoints();
	pane:SetPoint("TOPLEFT", area, "TOPLEFT", -PANE_SIDE, PANE_END);
	pane:SetPoint("BOTTOMRIGHT", area, "BOTTOMRIGHT", PANE_SIDE, -PANE_END);

	-- The icon hangs off the left of the text; shift the pair to look centred.
	verdictText:ClearAllPoints();
	verdictText:SetPoint("TOP", content, "TOP", 10, -layout.verdict);
	answerText:SetWidth(layout.areaWidth);
	explainText:SetWidth(layout.areaWidth);
	noteText:SetWidth(layout.areaWidth);

	leaveButton:ClearAllPoints();
	leaveButton:SetPoint("BOTTOMLEFT", content, "BOTTOMLEFT", side,
		layout.buttonsBottom + (CONTINUE_HEIGHT - LEAVE_HEIGHT) / 2);
	continueButton:ClearAllPoints();
	continueButton:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -side, layout.buttonsBottom);
	statusText:ClearAllPoints();
	statusText:SetPoint("BOTTOM", content, "BOTTOM", 0, layout.statusBottom);
	statusText:SetWidth(layout.areaWidth);

	return layout;
end

-- Public -------------------------------------------------------------------------------

function Window.RegisterRenderer(kind, renderer)
	if type(kind) ~= "string" or type(renderer) ~= "table"
		or type(renderer.Build) ~= "function" or type(renderer.Show) ~= "function" then
		return false;
	end
	renderers[kind] = renderer;
	return true;
end

function Window.HasRenderer(kind)
	return kind ~= nil and renderers[kind] ~= nil;
end

function Window.IsOpen()
	return current ~= nil;
end

function Window.Target()
	return current and current.opts.target or nil;
end

-- The recorded result of `item` while it is on screen, answered, and not yet
-- handed to onDone; nil otherwise.
function Window.Result(item)
	if current and item ~= nil and current.item == item and current.finished and not current.done then
		return current.result;
	end
	return nil;
end

-- Closes without running onDone or onLeave.
function Window.Close()
	if current then
		CloseNow();
	end
end

function Window.Open(opts)
	if type(opts) ~= "table" or type(opts.item) ~= "table" or ns.Restricted() then
		return false;
	end
	local item = opts.item;
	local renderer = renderers[item.kind];
	if not renderer then
		return false;
	end
	if not frame then
		Build();
	end
	-- Built before anything changes, so a renderer that fails to build leaves
	-- whatever was on screen as it was.
	local view = views[renderer];
	if view == nil then
		view = renderer.Build(area);
		if view == nil then
			view = {};
		end
		views[renderer] = view;
	end

	if current then
		HideRenderer(current);
	elseif focusHeld then
		-- Closed in combat and not yet handed back: start over cleanly.
		GiveUpFocus();
	end
	local course = ns.Course.Get(item.course);
	local layout = Arrange(opts.target);
	local session = { opts = opts, item = item, kind = item.kind, renderer = renderer, view = view, layout = layout };
	current = session;
	wantedFocus = nil;

	titleText:SetText(course and course.title or "Skrongle");   -- L-ok (the addon's name)
	headerText:SetText(type(opts.header) == "string" and opts.header or "");
	local progress = type(opts.progress) == "table" and opts.progress or nil;
	Theme.SetDots(dots, progress and progress.index, progress and progress.total);
	HideFeedback();
	ShowStatus();

	frame:Show();
	frame:Raise();
	local ctx = {
		width = layout.areaWidth, height = layout.areaHeight, compact = opts.target ~= nil,
		gamepad = ns.IsGamepadMode(), course = course,
	};
	renderer.Show(view, item, function(result)
		Finish(session, result);
	end, ctx);
	-- A renderer may finish at once; then the window has moved on or closed.
	if current == session then
		session.shown = true;
		TakeFocus();
		UpdateCursor();
	end
	return true;
end

-- Special characters -------------------------------------------------------------------

function Window.CharRow(parent, editBox, chars)
	local row = charRows[editBox];
	if not row then
		row = { frame = CreateFrame("Frame", nil, parent), buttons = {}, chars = {} };
		row.frame:SetSize(CHAR_SIZE, CHAR_SIZE);
		charRows[editBox] = row;
	end
	local count = 0;
	if type(chars) == "table" then
		for i = 1, #chars do
			if count >= MAX_CHARS then
				break;
			end
			if type(chars[i]) == "string" and chars[i] ~= "" then
				count = count + 1;
				local index = count;
				local button = row.buttons[index];
				if not button then
					button = Theme.Option(row.frame, nil, CHAR_SIZE, CHAR_SIZE);
					button:SetPoint("LEFT", (index - 1) * (CHAR_SIZE + CHAR_GAP), 0);
					button:SetScript("OnClick", function()
						local char = row.chars[index];
						if char then
							editBox:Insert(char);
							editBox:SetFocus();
						end
					end);
					row.buttons[index] = button;
				end
				row.chars[index] = chars[i];
				button:SetText(chars[i]);
				button:Show();
			end
		end
	end
	for i = count + 1, #row.buttons do
		row.chars[i] = nil;
		row.buttons[i]:Hide();
	end
	if count == 0 then
		row.frame:Hide();
	else
		row.frame:SetSize(count * CHAR_SIZE + (count - 1) * CHAR_GAP, CHAR_SIZE);
		row.frame:Show();
	end
	return row.frame;
end

-- /skrongle test -----------------------------------------------------------------------

function Window.RegisterSample(kind, builder)
	if type(kind) ~= "string" or type(builder) ~= "function" then
		return false;
	end
	if not samples[kind] then
		sampleKinds[#sampleKinds + 1] = kind;
	end
	samples[kind] = builder;
	return true;
end

local function Sample(kind, course)
	local builder = samples[kind];
	if not builder or not renderers[kind] then
		return nil;
	end
	local ok, item = pcall(builder, course);
	if ok and type(item) == "table" then
		return item;
	end
	return nil;
end

-- Shows one exercise of `kind` (nil: any kind the course can make) from the
-- active course, standalone. Nothing it shows is recorded.
function Window.Test(kind)
	if ns.Restricted() then
		ns.Print(L["not during combat."]);
		return false;
	end
	local course = ns.Course.Active();
	local item;
	if course and kind ~= nil then
		item = Sample(kind, course);
	elseif course then
		local kinds = {};
		for i = 1, #sampleKinds do
			kinds[i] = sampleKinds[i];
		end
		ns.Items.Shuffle(kinds);
		for i = 1, #kinds do
			item = Sample(kinds[i], course);
			if item then
				break;
			end
		end
	end
	if not item then
		ns.Print(L["this course has nothing of that kind."]);
		return false;
	end
	item.record = false;
	return Window.Open({ item = item, header = L["Test"] });
end

-- Events -------------------------------------------------------------------------------

-- No question in combat: close, record nothing, tell the caller.
ns.On("PLAYER_REGEN_DISABLED", function()
	if current then
		Leave();
	end
end);

-- The same when an encounter, a challenge-mode dungeon or a PvP match begins
-- without a fight having begun first.
ns.On("ADDON_RESTRICTION_STATE_CHANGED", function(kind, state)
	if current and ns.RestrictionStarts(kind, state) then
		Leave();
	end
end);

ns.On("PLAYER_REGEN_ENABLED", function()
	if frame and not current then
		GiveUpFocus();
	elseif current then
		TakeFocus();
		UpdateCursor();
	end
end);
