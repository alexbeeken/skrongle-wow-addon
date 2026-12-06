-- Build.lua: the renderer for "build the sentence" (item kind "build").
--
-- At the top is the answer strip, under it the bank of word tiles. Pressing a
-- tile in the bank moves it to the end of the strip; pressing a tile in the
-- strip sends it back to its place in the bank. "Check" grades what is in the
-- strip. Nothing is dragged, so it all works with the controller cursor; after
-- every press the cursor is put on the tile the player most likely wants next.
--
-- The item comes from ns.Items.Build: item.data is the lesson's build
-- ({ text, meaning, distractors }) and item.tiles the words of the sentence
-- plus the distractors, shuffled. Grading is ns.Items.CheckBuild.

local addonName, ns = ...

local L = ns.L;

local Theme = ns.Theme;

local GAP = 4;                   -- between two tiles on a line
local PAD = 7;                   -- between a word and the edge of its tile
local STRIP_PAD = 5;             -- between the strip's edge and its tiles
local STRIP_LINES = 2;           -- the strip is at least this many lines high
local SECTION_GAP = 8;           -- caption to strip, strip to bank
local CHECK_WIDTH, CHECK_HEIGHT = 140, 26;

-- Tile height and the step from one line of tiles to the next. The first that
-- fits the window is used: a long sentence over an NPC window gets the
-- smaller tiles.
local SIZES = {
	{ height = 26, step = 30 },
	{ height = 22, step = 25 },
	{ height = 20, step = 22 },
};

-- Bank button -> the tile it holds; strip button -> its place in the strip.
local tileOf = setmetatable({}, { __mode = "k" });
local slotOf = setmetatable({}, { __mode = "k" });

local Build = {};

local function Filled(text)
	return type(text) == "string" and text:find("%S") ~= nil;
end

-- Lays buttons[1..count] out left to right from (left, -top) of parent,
-- starting a new line `step` lower when the next button would pass `width`.
-- Returns the number of lines. With top == nil it only counts them.
local function Flow(parent, buttons, widths, count, width, step, left, top, centre)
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
			local shift = centre and math.max(0, math.floor((width - lineWidth[lineOf[i]]) / 2)) or 0;
			buttons[i]:ClearAllPoints();
			buttons[i]:SetPoint("TOPLEFT", parent, "TOPLEFT", left + xOf[i] + shift, -(top + (lineOf[i] - 1) * step));
		end
	end
	return count > 0 and line or 0;
end

local Place, Return;             -- defined below; the buttons call them

-- Strip button number `slot`, made the first time the strip is that long.
local function StripButton(view, slot)
	local button = view.stripButtons[slot];
	if not button then
		button = Theme.Option(view.strip, ("SkrongleBuildPlaced%d"):format(slot), 40, 26);
		slotOf[button] = slot;
		button:SetScript("OnClick", function(self)
			Return(view, slotOf[self]);
		end);
		view.stripButtons[slot] = button;
	end
	return button;
end

-- Bank button number `tile`, made the first time a sentence has that many tiles.
local function BankButton(view, tile)
	local button = view.bankButtons[tile];
	if not button then
		button = Theme.Option(view.bank, ("SkrongleBuildTile%d"):format(tile), 40, 26);
		tileOf[button] = tile;
		button:SetScript("OnClick", function(self)
			Place(view, tileOf[self]);
		end);
		view.bankButtons[tile] = button;
	end
	return button;
end

-- Draws the strip from view.placed and sets the Check button to match.
local function LayStrip(view)
	local placed = view.placed;
	local count = #placed;
	for slot = 1, count do
		local button = StripButton(view, slot);
		button:SetHeight(view.size.height);
		button:SetText(view.tiles[placed[slot]]);
		view.stripWidths[slot] = Theme.FitButton(button, PAD, nil, view.innerWidth);
		button:Enable();
		button:Show();
	end
	for slot = count + 1, #view.stripButtons do
		view.stripButtons[slot]:Hide();
	end
	Flow(view.strip, view.stripButtons, view.stripWidths, count, view.innerWidth, view.size.step,
		STRIP_PAD, STRIP_PAD, false);
	view.hint:SetShown(count == 0);
	view.check:SetEnabled(count > 0);
end

-- Moves tile number `tile` from the bank to the end of the strip.
function Place(view, tile)
	if not view.finish or not tile or view.inStrip[tile] then
		return;
	end
	view.inStrip[tile] = true;
	table.insert(view.placed, tile);
	view.bankButtons[tile]:Hide();
	LayStrip(view);

	-- The cursor goes to the next tile still in the bank (after this one, else
	-- before it), or to Check when the bank is empty.
	local nextButton = view.check;
	for step = 1, view.count - 1 do
		local other = (tile - 1 + step) % view.count + 1;
		if not view.inStrip[other] then
			nextButton = view.bankButtons[other];
			break;
		end
	end
	ns.Window.Focus(nextButton);
end

-- Sends the tile at place `slot` of the strip back to the bank.
function Return(view, slot)
	local tile = slot and view.placed[slot];
	if not view.finish or not tile then
		return;
	end
	table.remove(view.placed, slot);
	view.inStrip[tile] = nil;
	view.bankButtons[tile]:Show();
	LayStrip(view);

	-- The cursor stays in the strip, on the tile that moved into this place or
	-- the one before it; with the strip empty it follows the tile to the bank.
	local count = #view.placed;
	if count == 0 then
		ns.Window.Focus(view.bankButtons[tile]);
	else
		ns.Window.Focus(view.stripButtons[math.min(slot, count)]);
	end
end

local function Check(view)
	local finish = view.finish;
	if not finish or #view.placed == 0 then
		return;
	end
	view.finish = nil;
	local words = {};
	for slot = 1, #view.placed do
		words[slot] = view.tiles[view.placed[slot]];
		view.stripButtons[slot]:Disable();
	end
	for tile = 1, view.count do
		view.bankButtons[tile]:Disable();
	end
	view.check:Disable();
	finish({ correct = ns.Items.CheckBuild(view.data, words), answer = table.concat(words, " ") });
end

function Build.Build(parent)
	local view = { stripButtons = {}, bankButtons = {}, stripWidths = {}, bankWidths = {},
		placed = {}, inStrip = {}, count = 0, size = SIZES[1] };
	view.frame = CreateFrame("Frame", nil, parent);
	view.frame:SetAllPoints(parent);
	view.frame:Hide();

	view.caption = Theme.Label(view.frame, "GameFontHighlight");
	view.caption:SetTextColor(Theme.Color("text"));
	view.caption:SetMaxLines(2);
	view.caption:SetPoint("TOP", view.frame, "TOP", 0, -4);

	-- The answer strip: a darker box. A plain frame; only its tiles are pressed.
	view.strip = CreateFrame("Frame", nil, view.frame);
	view.strip:SetPoint("TOP", view.caption, "BOTTOM", 0, -SECTION_GAP);
	local fill = view.strip:CreateTexture(nil, "BACKGROUND");
	fill:SetAllPoints();
	fill:SetColorTexture(0, 0, 0, 0.4);
	view.hint = Theme.Label(view.strip, "GameFontHighlightSmall");
	view.hint:SetTextColor(Theme.Color("muted"));
	view.hint:SetMaxLines(1);
	view.hint:SetPoint("CENTER");
	view.hint:SetText(L["Choose the words below"]);

	view.bank = CreateFrame("Frame", nil, view.frame);
	view.bank:SetPoint("TOP", view.strip, "BOTTOM", 0, -SECTION_GAP);

	view.check = Theme.Button(view.frame, "SkrongleBuildCheckButton", CHECK_WIDTH, CHECK_HEIGHT);
	view.check:SetPoint("BOTTOM", view.frame, "BOTTOM", 0, 4);
	view.check:SetText(L["Check"]);
	view.check:SetScript("OnClick", function()
		Check(view);
	end);
	return view;
end

function Build.Show(view, item, finish, ctx)
	local data = item.data;
	local tiles = item.tiles;
	local count = #tiles;
	local innerWidth = ctx.width - 2 * STRIP_PAD;

	view.data, view.tiles, view.count = data, tiles, count;
	view.innerWidth = innerWidth;
	view.placed, view.inStrip = {}, {};

	view.caption:SetWidth(ctx.width - 16);
	view.caption:SetText(Filled(data.meaning) and (L["Build: %s"]):format(data.meaning) or L["Put the words in order"]);
	view.hint:SetWidth(innerWidth);

	-- A tile is never wider than the strip, so it fits there as well as in the bank.
	for tile = 1, count do
		local button = BankButton(view, tile);
		button:SetText(tiles[tile]);
		view.bankWidths[tile] = Theme.FitButton(button, PAD, nil, innerWidth);
		button:Enable();
		button:Show();
	end
	for tile = count + 1, #view.bankButtons do
		view.bankButtons[tile]:Hide();
	end

	-- The strip is high enough for every tile at once, so nothing the player
	-- places can spill out of it. Take the largest tiles that leave room.
	local captionHeight = view.caption:GetStringHeight();
	if type(captionHeight) ~= "number" or captionHeight <= 0 then
		captionHeight = 14;
	end
	local size, stripHeight, bankHeight;
	for i = 1, #SIZES do
		size = SIZES[i];
		local spare = size.step - size.height;
		local stripLines = math.max(STRIP_LINES,
			Flow(nil, nil, view.bankWidths, count, innerWidth, size.step));
		local bankLines = Flow(nil, nil, view.bankWidths, count, ctx.width, size.step);
		stripHeight = stripLines * size.step - spare + 2 * STRIP_PAD;
		bankHeight = bankLines * size.step - spare;
		local needed = 4 + captionHeight + SECTION_GAP + stripHeight + SECTION_GAP + bankHeight
			+ SECTION_GAP + CHECK_HEIGHT + 4;
		if needed <= ctx.height then
			break;
		end
	end
	view.size = size;
	view.strip:SetSize(ctx.width, stripHeight);
	view.bank:SetSize(ctx.width, bankHeight);
	for tile = 1, count do
		view.bankButtons[tile]:SetHeight(size.height);
	end
	-- Tiles keep their place in the bank; a placed tile leaves a gap to return to.
	Flow(view.bank, view.bankButtons, view.bankWidths, count, ctx.width, size.step, 0, 0, true);

	view.finish = finish;
	LayStrip(view);
	view.frame:Show();
end

function Build.Hide(view)
	view.finish = nil;
	view.frame:Hide();
end

ns.Window.RegisterRenderer("build", Build);

-- For "/skrongle test build": the first build of the first lesson that has a
-- usable one.
ns.Window.RegisterSample("build", function(course)
	local headers = ns.Course.Lessons(course.id);
	for i = 1, #headers do
		local lesson = ns.Course.Lesson(course.id, headers[i].id);
		local item = lesson and ns.Items.Build(course.id, lesson, 1) or nil;
		if item then
			return item;
		end
	end
	return nil;
end);
