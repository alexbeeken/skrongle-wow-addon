-- Spot.lua: the renderer for "spot the mistake" (item kind "spot").
--
-- A sentence with one wrong word is laid out as a row of word buttons that
-- wraps inside the window. The player presses the word they think is wrong.
-- The wrong word then gets the accent border, a wrongly pressed word gets the
-- wrong mark, and the window shows "wrong -> fix" and the reason.
--
-- The item comes from ns.Items.Spot: item.data is the lesson's spot
-- ({ sentence, wrong, fix, why }), item.words the sentence split into words
-- (24 at most) and item.wrongIndex the place of the wrong one.

local addonName, ns = ...

local L = ns.L;

local Theme = ns.Theme;

local WORD_HEIGHT = 26;
local LINE_STEP = 30;            -- from the top of one line of words to the next
local GAP = 4;                   -- between two words on a line
local PAD = 7;                   -- between a word and the edge of its button
local MARKED_PAD = 25;           -- the same on a button showing a verdict icon
local CAPTION_HEIGHT = 30;

-- Word button -> its place in the sentence.
local indexOf = setmetatable({}, { __mode = "k" });

local Spot = {};

-- Lays buttons[1..count] out left to right from (0, -top) of parent, starting
-- a new line when the next button would pass `width`; every line is centred.
-- Returns the number of lines. With top == nil it only counts them.
local function Flow(parent, buttons, widths, count, width, top)
	local lineOf, xOf, lineWidth = {}, {}, {};
	local line, x = 1, 0;
	for i = 1, count do
		local w = widths[i];
		if x > 0 and x + w > width then
			line = line + 1;
			x = 0;
		end
		lineOf[i], xOf[i] = line, x;
		lineWidth[line] = x + w;
		x = x + w + GAP;
	end
	if top then
		for i = 1, count do
			local shift = math.max(0, math.floor((width - lineWidth[lineOf[i]]) / 2));
			buttons[i]:ClearAllPoints();
			buttons[i]:SetPoint("TOPLEFT", parent, "TOPLEFT", xOf[i] + shift, -(top + (lineOf[i] - 1) * LINE_STEP));
		end
	end
	return count > 0 and line or 0;
end

-- The player pressed word number `index`.
local function Press(view, index)
	local finish = view.finish;
	if not finish or not index then
		return;
	end
	view.finish = nil;
	local item = view.item;
	local data = item.data;
	for i = 1, view.count do
		view.buttons[i]:Disable();
	end
	local correct = index == item.wrongIndex;
	if not correct then
		-- Make room for the icon beside the word, then lay the sentence out again.
		local button = view.buttons[index];
		Theme.SetVerdict(button, "wrong");
		view.widths[index] = Theme.FitButton(button, MARKED_PAD, nil, view.width);
		Flow(view.frame, view.buttons, view.widths, view.count, view.width, view.top);
	end
	if view.buttons[item.wrongIndex] then
		Theme.SetSelected(view.buttons[item.wrongIndex], true);
	end
	local note;
	if type(data.wrong) == "string" and type(data.fix) == "string" and data.fix ~= "" then
		-- "->" and not an arrow character: the game's Latin font has none, and a
		-- character a font lacks is drawn as nothing at all.
		note = ("%s -> %s"):format(data.wrong, data.fix);
	end
	finish({ correct = correct, answer = item.words[index], note = note });
end

-- Word button number `index`, made the first time a sentence is that long.
local function WordButton(view, index)
	local button = view.buttons[index];
	if not button then
		button = Theme.Option(view.frame, ("SkrongleSpotWord%d"):format(index), 40, WORD_HEIGHT);
		indexOf[button] = index;
		button:SetScript("OnClick", function(self)
			Press(view, indexOf[self]);
		end);
		view.buttons[index] = button;
	end
	return button;
end

function Spot.Build(parent)
	local view = { buttons = {}, widths = {}, count = 0 };
	view.frame = CreateFrame("Frame", nil, parent);
	view.frame:SetAllPoints(parent);
	view.frame:Hide();

	view.caption = Theme.Label(view.frame, "GameFontHighlight");
	view.caption:SetTextColor(Theme.Color("muted"));
	view.caption:SetMaxLines(1);
	view.caption:SetPoint("TOP", view.frame, "TOP", 0, -6);
	view.caption:SetText(L["Tap the word that is wrong"]);
	return view;
end

function Spot.Show(view, item, finish, ctx)
	local words = item.words;
	local count = #words;
	view.item = item;
	view.count = count;
	view.width = ctx.width;
	view.caption:SetWidth(ctx.width - 16);

	for i = 1, count do
		local button = WordButton(view, i);
		Theme.SetVerdict(button, nil);
		Theme.SetSelected(button, false);
		button:SetText(words[i]);
		view.widths[i] = Theme.FitButton(button, PAD, nil, ctx.width);
		button:Enable();
		button:Show();
	end
	for i = count + 1, #view.buttons do
		view.buttons[i]:Hide();
	end

	-- A short sentence sits a little below the caption rather than against it.
	local lines = Flow(view.frame, view.buttons, view.widths, count, ctx.width, nil);
	local spare = ctx.height - CAPTION_HEIGHT - lines * LINE_STEP;
	view.top = CAPTION_HEIGHT + math.max(4, math.min(40, math.floor(spare / 3)));
	Flow(view.frame, view.buttons, view.widths, count, ctx.width, view.top);

	view.finish = finish;
	view.frame:Show();
end

function Spot.Hide(view)
	view.finish = nil;
	view.frame:Hide();
end

ns.Window.RegisterRenderer("spot", Spot);

-- For "/skrongle test spot": the first spot of the first lesson that has a
-- usable one.
ns.Window.RegisterSample("spot", function(course)
	local headers = ns.Course.Lessons(course.id);
	for i = 1, #headers do
		local lesson = ns.Course.Lesson(course.id, headers[i].id);
		local item = lesson and ns.Items.Spot(course.id, lesson, 1) or nil;
		if item then
			return item;
		end
	end
	return nil;
end);
