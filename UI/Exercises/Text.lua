-- Text.lua: the renderer for typed answers (item kind "text") and typed
-- numbers (item kind "number").
--
-- Two ways to answer:
--   * Typing: a text box, the course's special characters under it, and a
--     Check button. Enter submits.
--   * Tiles: on a controller there is nothing to type with (the game has no
--     on-screen keyboard an addon can open), so the renderer offers up to six
--     answer tiles from ns.Grade.TextTiles / NumberTiles and the player picks
--     one. When no tiles can be made the text box is shown after all; the
--     cursor stands on it and it only takes the keyboard once pressed.
--
-- Grading is ns.Grade.Text / ns.Grade.Number. The renderer contract is at the
-- top of UI/Window.lua.

local addonName, ns = ...

local L = ns.L;

local Theme = ns.Theme;

local MAX_TILES = 6;
local TOP_PAD, BOTTOM_PAD = 4, 4;
local LINE_HEIGHT = 18;          -- one line of the prompt font, generously
local MIN_PROMPT_LINES, MAX_PROMPT_LINES = 2, 4;
local HINT_GAP, HINT_ROW = 6, 28;
local HINT_WIDTH, HINT_HEIGHT = 70, 20;
local INPUT_GAP, INPUT_HEIGHT, INPUT_MARGIN = 10, 24, 40;
local UNIT_GAP, UNIT_MAX = 6, 90;
local CHARS_GAP, CHARS_HEIGHT = 8, 24;
local CHECK_GAP, CHECK_WIDTH, CHECK_HEIGHT = 10, 120, 28;
local TILE_COLUMN_GAP = 6;
local TILE_TEXT_PAD = 20;        -- room a tile needs around its text

local function IndexText(index)
	return ("%d"):format(index);
end

local function Filled(text)
	return type(text) == "string" and text:find("%S") ~= nil;
end

local TextAnswer = {};

local function GradeAnswer(item, given)
	local question = type(item.data) == "table" and item.data or {};
	if item.kind == "number" then
		return ns.Grade.Number(question, given), nil;
	end
	return ns.Grade.Text(question, given);
end

-- Grades `given` and hands the result to the window. tileIndex: the tile that
-- was pressed, nil when the answer was typed. An empty answer does nothing.
local function Submit(view, given, tileIndex)
	local finish, item = view.finish, view.item;
	if not finish or not item or type(given) ~= "string" then
		return false;
	end
	given = ns.Text.Trim(given);
	if given == "" then
		return false;
	end
	view.finish = nil;

	local correct, note = GradeAnswer(item, given);
	-- Without focus the window gets Enter again, for Continue.
	view.editBox:ClearFocus();
	view.editBox:Disable();
	view.checkButton:Disable();
	for i = 1, MAX_TILES do
		local tile = view.tiles[i];
		tile:Disable();
		if view.values[i] ~= nil then
			if GradeAnswer(item, view.values[i]) then
				Theme.SetVerdict(tile, "right");
			elseif i == tileIndex then
				Theme.SetVerdict(tile, "wrong");
			end
		end
	end
	finish({ correct = correct == true, answer = given, note = note });
	return true;
end

-- Shows the first hint in place of the Hint button.
local function ShowHint(view)
	if not view.hint then
		return;
	end
	view.hintButton:Hide();
	view.hintText:SetText(view.hint);
	view.hintText:Show();
	-- The cursor stood on the button that has just gone.
	if not view.finish then
		-- Already answered: the window puts the cursor on Continue.
		ns.Window.RefreshButtons();
	elseif view.tileMode then
		ns.Window.Focus(view.tiles[1]);
	else
		ns.Window.Focus(view.editBox);
		if not view.gamepad then
			view.editBox:SetFocus();
		end
	end
end

function TextAnswer.Build(parent)
	local view = { tiles = {}, values = {} };
	view.frame = CreateFrame("Frame", nil, parent);
	view.frame:SetAllPoints(parent);
	view.frame:Hide();

	view.prompt = Theme.Label(view.frame, "GameFontHighlightLarge");
	view.prompt:SetTextColor(Theme.Color("text"));
	view.prompt:SetPoint("TOP", view.frame, "TOP", 0, -TOP_PAD);

	-- The Hint button and, once pressed, the hint in the same place.
	view.hintRow = CreateFrame("Frame", nil, view.frame);
	view.hintRow:SetPoint("TOP", view.prompt, "BOTTOM", 0, -HINT_GAP);
	view.hintButton = Theme.Button(view.hintRow, "SkrongleAnswerHintButton", HINT_WIDTH, HINT_HEIGHT);
	view.hintButton:SetPoint("TOP", view.hintRow, "TOP", 0, 0);
	local small = _G["GameFontHighlightSmall"] or "GameFontHighlightSmall";
	view.hintButton:SetNormalFontObject(small);
	view.hintButton:SetHighlightFontObject(small);
	view.hintButton:SetText(L["Hint"]);
	local hintLabel = view.hintButton:GetFontString();
	if hintLabel then
		hintLabel:SetTextColor(Theme.Color("muted"));
	end
	view.hintButton:SetScript("OnClick", function()
		ShowHint(view);
	end);
	view.hintText = Theme.Label(view.hintRow, "GameFontHighlightSmall");
	view.hintText:SetTextColor(Theme.Color("muted"));
	view.hintText:SetMaxLines(2);
	view.hintText:SetPoint("TOP", view.hintRow, "TOP", 0, 0);

	-- The text box with, for a number that has one, its unit to the right.
	view.inputRow = CreateFrame("Frame", nil, view.frame);
	view.editBox = CreateFrame("EditBox", "SkrongleAnswerEditBox", view.inputRow, "InputBoxTemplate");
	view.editBox:SetAutoFocus(false);
	view.editBox:SetMaxLetters(200);
	-- The template's left border reaches 5 px outside the box.
	view.editBox:SetPoint("LEFT", view.inputRow, "LEFT", 5, 0);
	view.editBox:SetScript("OnEnterPressed", function(self)
		Submit(view, self:GetText(), nil);
	end);
	view.editBox:SetScript("OnEscapePressed", function(self)
		self:ClearFocus();
	end);
	view.unit = Theme.Label(view.inputRow, "GameFontHighlight");
	view.unit:SetTextColor(Theme.Color("muted"));
	view.unit:SetWordWrap(false);
	view.unit:SetJustifyH("LEFT");
	view.unit:SetPoint("LEFT", view.editBox, "RIGHT", UNIT_GAP, 0);

	view.checkButton = Theme.Button(view.frame, "SkrongleAnswerCheckButton", CHECK_WIDTH, CHECK_HEIGHT);
	view.checkButton:SetText(L["Check"]);
	view.checkButton:SetScript("OnClick", function()
		Submit(view, view.editBox:GetText(), nil);
	end);

	view.tileArea = CreateFrame("Frame", nil, view.frame);
	for i = 1, MAX_TILES do
		local index = i;
		local tile = Theme.Option(view.tileArea, "SkrongleTile" .. IndexText(i));
		tile:SetScript("OnClick", function()
			local value = view.values[index];
			if value ~= nil then
				Submit(view, value, index);
			end
		end);
		tile:Hide();
		view.tiles[i] = tile;
	end
	return view;
end

-- The width a tile's text wants, whatever the tile's size is now.
local function TextWidth(button)
	local label = button:GetFontString();
	if not label then
		return 0;
	end
	if type(label.GetUnboundedStringWidth) == "function" then
		return label:GetUnboundedStringWidth() or 0;
	end
	return label:GetStringWidth() or 0;
end

-- Fills and places the tiles under `above`. Returns the height they take.
-- Short tiles go two to a row; when one is too long for half the width they
-- are stacked in one column.
local function ShowTiles(view, tiles, unit, above, gapAbove, ctx)
	local count = math.min(#tiles, MAX_TILES);
	local half = math.floor((ctx.width - TILE_COLUMN_GAP) / 2);
	local columns = 2;
	for i = 1, count do
		local tile = view.tiles[i];
		view.values[i] = tiles[i];
		tile:SetText(unit and (tiles[i] .. " " .. unit) or tiles[i]);
		if TextWidth(tile) > half - TILE_TEXT_PAD then
			columns = 1;
		end
	end
	local rows = math.ceil(count / columns);
	local height, gap;
	if columns == 2 then
		height, gap = ctx.compact and 26 or 30, 6;
	elseif ctx.compact then
		height, gap = 26, 4;
		if count > 4 then
			height, gap = 20, 3;
		end
	else
		height, gap = 30, 6;
		if count > 4 then
			height, gap = 26, 4;
		end
	end
	local width = columns == 2 and half or ctx.width;
	local block = rows * height + (rows - 1) * gap;

	view.tileArea:ClearAllPoints();
	view.tileArea:SetPoint("TOP", above, "BOTTOM", 0, -gapAbove);
	view.tileArea:SetSize(ctx.width, block);
	view.tileArea:Show();
	for i = 1, count do
		local tile = view.tiles[i];
		local row = math.floor((i - 1) / columns);
		local column = (i - 1) % columns;
		tile:SetSize(width, height);
		tile:ClearAllPoints();
		tile:SetPoint("TOPLEFT", view.tileArea, "TOPLEFT", column * (width + TILE_COLUMN_GAP), -row * (height + gap));
		tile:Show();
	end
	return block;
end

function TextAnswer.Show(view, item, finish, ctx)
	local question = type(item.data) == "table" and item.data or {};
	local isNumber = item.kind == "number";
	local unit = isNumber and Filled(question.unit) and question.unit or nil;
	local hint = type(question.hints) == "table" and Filled(question.hints[1]) and question.hints[1] or nil;
	local chars = not isNumber and ctx.course and ctx.course.chars or nil;

	-- On a controller: tiles, when the lesson can make them.
	local tiles;
	if ctx.gamepad then
		local lesson = ns.Course.Lesson(item.course, item.lesson);
		if lesson then
			if isNumber then
				tiles = ns.Grade.NumberTiles(lesson, question);
			else
				tiles = ns.Grade.TextTiles(lesson, question);
			end
		end
		if type(tiles) ~= "table" or #tiles == 0 then
			tiles = nil;
		end
	end

	view.item = item;
	view.finish = finish;
	view.hint = hint;
	view.gamepad = ctx.gamepad == true;
	view.tileMode = tiles ~= nil;

	-- Everything back to how an unanswered question looks.
	view.editBox:Enable();
	view.editBox:SetText("");
	view.checkButton:Enable();
	for i = 1, MAX_TILES do
		local tile = view.tiles[i];
		view.values[i] = nil;
		Theme.SetVerdict(tile, nil);
		Theme.SetSelected(tile, false);
		tile:Enable();
		tile:Hide();
	end

	view.prompt:SetWidth(ctx.width - 8);
	view.prompt:SetText(type(question.prompt) == "string" and question.prompt or "");
	local above = view.prompt;
	local used = TOP_PAD + BOTTOM_PAD;

	if hint then
		view.hintRow:SetSize(ctx.width, HINT_ROW);
		view.hintText:SetWidth(ctx.width - 8);
		view.hintText:Hide();
		view.hintButton:Show();
		view.hintRow:Show();
		above = view.hintRow;
		used = used + HINT_GAP + HINT_ROW;
	else
		view.hintRow:Hide();
	end

	local row = ns.Window.CharRow(view.frame, view.editBox, not tiles and chars or nil);
	if tiles then
		view.inputRow:Hide();
		view.checkButton:Hide();
		used = used + INPUT_GAP + ShowTiles(view, tiles, unit, above, INPUT_GAP, ctx);
	else
		view.tileArea:Hide();

		local rowWidth = ctx.width - INPUT_MARGIN;
		local boxWidth = rowWidth;
		if unit then
			view.unit:SetText(unit);
			local unitWidth = math.min(UNIT_MAX, math.ceil(view.unit:GetStringWidth() or 0));
			view.unit:SetWidth(unitWidth);
			view.unit:Show();
			boxWidth = rowWidth - unitWidth - UNIT_GAP;
		else
			view.unit:Hide();
		end
		view.inputRow:ClearAllPoints();
		view.inputRow:SetPoint("TOP", above, "BOTTOM", 0, -INPUT_GAP);
		view.inputRow:SetSize(rowWidth, INPUT_HEIGHT);
		view.inputRow:Show();
		view.editBox:SetSize(boxWidth - 5, INPUT_HEIGHT);
		above = view.inputRow;
		used = used + INPUT_GAP + INPUT_HEIGHT;

		if row:IsShown() then
			-- Twelve characters are wider than the small window.
			local rowScale = math.min(1, ctx.width / math.max(1, row:GetWidth()));
			row:SetScale(rowScale);
			row:ClearAllPoints();
			row:SetPoint("TOP", above, "BOTTOM", 0, -CHARS_GAP / rowScale);
			above = row;
			used = used + CHARS_GAP + CHARS_HEIGHT;
		end

		view.checkButton:ClearAllPoints();
		view.checkButton:SetPoint("TOP", above, "BOTTOM", 0, -CHECK_GAP);
		view.checkButton:Show();
		used = used + CHECK_GAP + CHECK_HEIGHT;
	end

	-- The prompt gets the lines the rest leaves.
	local lines = math.floor((ctx.height - used) / LINE_HEIGHT);
	view.prompt:SetMaxLines(math.max(MIN_PROMPT_LINES, math.min(MAX_PROMPT_LINES, lines)));

	view.frame:Show();
	if tiles then
		-- The cursor starts on the first tile, not on Hint above it.
		ns.Window.Focus(view.tiles[1]);
	else
		ns.Window.Focus(view.editBox);
		if not ctx.gamepad then
			view.editBox:SetFocus();
		end
		-- On a controller the box takes the keyboard only when the player
		-- presses it: nothing they cannot type into holds their keys.
	end
end

function TextAnswer.Hide(view)
	view.finish = nil;
	view.item = nil;
	view.hint = nil;
	-- A focused text box that is hidden eats the player's keys.
	view.editBox:ClearFocus();
	view.frame:Hide();
end

ns.Window.RegisterRenderer("text", TextAnswer);
ns.Window.RegisterRenderer("number", TextAnswer);

-- For "/skrongle test text" and "/skrongle test number": the first quiz
-- question of that kind in the course.
local function Sample(kind)
	return function(course)
		local headers = ns.Course.Lessons(course.id);
		for i = 1, #headers do
			local lesson = ns.Course.Lesson(course.id, headers[i].id);
			local quiz = lesson and type(lesson.quiz) == "table" and lesson.quiz or {};
			for j = 1, #quiz do
				if ns.Items.QUESTION_KINDS[quiz[j].activity] == kind then
					local item = ns.Items.Question(course.id, lesson, quiz[j]);
					if item then
						return item;
					end
				end
			end
		end
		return nil;
	end;
end

ns.Window.RegisterSample("text", Sample("text"));
ns.Window.RegisterSample("number", Sample("number"));
