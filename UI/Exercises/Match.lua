-- Match.lua: the renderer for pair matching (item kind "match").
--
-- Terms stand in the left column in the order of item.pairs, meanings in the
-- right column, shuffled once when the item is shown. The player presses a
-- term, then its meaning. Nothing is dragged, so it works the same with a
-- mouse and with the controller cursor. A wrong pairing flashes and adds the
-- term to the misses; the item is finished when every pair is matched.
-- The item comes from ns.Items.Match. The renderer contract is at the top of
-- UI/Window.lua.
--
-- With a controller the cursor follows the work: pressing a term moves it to
-- the right column, and after a pairing it goes back to a term that is still
-- open.

local addonName, ns = ...

local L = ns.L;

local Theme = ns.Theme;

local MAX_PAIRS = 5;
local COLUMN_GAP = 12;
local BUTTON_HEIGHT, ROW_GAP = 28, 6;
local TOP = 30;                  -- from the top of the area to the first row
local FLASH = 0.6;               -- seconds a wrong pairing stays marked

local function IndexText(index)
	return ("%d"):format(index);
end

local Match = {};

-- A slot is one button and what it stands for:
--   { button, index, entry, matched, flash }
-- entry is the vocabulary entry (nil when the row is unused), flash the
-- number of the wrong pairing still shown on it.

-- The first open slot of a column, looking from `from` and wrapping round.
local function OpenSlot(slots, from)
	for step = 0, MAX_PAIRS - 1 do
		local slot = slots[(from - 1 + step) % MAX_PAIRS + 1];
		if slot.entry and not slot.matched then
			return slot;
		end
	end
	return nil;
end

local function Focus(slot)
	if slot then
		ns.Window.Focus(slot.button);
	end
end

local function ClearFlash(slot)
	if slot.flash then
		slot.flash = nil;
		if not slot.matched then
			Theme.SetVerdict(slot.button, nil);
		end
	end
end

local function Deselect(view)
	if view.selected then
		Theme.SetSelected(view.selected.button, false);
		view.selected = nil;
	end
end

local function PressLeft(view, slot)
	if not view.finish or not slot.entry or slot.matched then
		return;
	end
	Deselect(view);
	-- A term picked again while it still shows the last wrong pairing.
	ClearFlash(slot);
	view.selected = slot;
	Theme.SetSelected(slot.button, true);
	-- Its meaning is somewhere on the right; start level with the term.
	Focus(OpenSlot(view.right, slot.index));
end

local function PressRight(view, slot)
	local chosen = view.selected;
	if not view.finish or not slot.entry or slot.matched or not chosen then
		return;
	end
	Deselect(view);

	if chosen.entry == slot.entry then
		ClearFlash(chosen);
		ClearFlash(slot);
		chosen.matched, slot.matched = true, true;
		Theme.SetVerdict(chosen.button, "right");
		Theme.SetVerdict(slot.button, "right");
		chosen.button:Disable();
		slot.button:Disable();
		view.open = view.open - 1;
		if view.open > 0 then
			Focus(OpenSlot(view.left, chosen.index));
			return;
		end
		local finish, misses = view.finish, view.misses;
		view.finish = nil;
		finish({ correct = view.missCount == 0, answer = IndexText(view.missCount), misses = misses });
		return;
	end

	-- A wrong pairing: mark both for a moment, remember the term.
	local term = chosen.entry.term;
	if not view.misses[term] then
		view.misses[term] = true;
		view.missCount = view.missCount + 1;
	end
	view.flashes = view.flashes + 1;
	local flash, shownAt = view.flashes, view.shows;
	chosen.flash, slot.flash = flash, flash;
	Theme.SetVerdict(chosen.button, "wrong");
	Theme.SetVerdict(slot.button, "wrong");
	C_Timer.After(FLASH, function()
		-- Another item may be on screen by now, or the buttons may have been
		-- used again.
		if view.shows ~= shownAt then
			return;
		end
		if chosen.flash == flash then
			ClearFlash(chosen);
		end
		if slot.flash == flash then
			ClearFlash(slot);
		end
	end);
	Focus(chosen);
end

local function MakeColumn(view, side, press)
	local slots = {};
	for i = 1, MAX_PAIRS do
		local slot = { index = i };
		slot.button = Theme.Option(view.frame, "SkrongleMatch" .. side .. IndexText(i), 100, BUTTON_HEIGHT);
		slot.button:SetScript("OnClick", function()
			press(view, slot);
		end);
		slot.button:Hide();
		slots[i] = slot;
	end
	return slots;
end

function Match.Build(parent)
	local view = { shows = 0, flashes = 0, open = 0, missCount = 0, misses = {} };
	view.frame = CreateFrame("Frame", nil, parent);
	view.frame:SetAllPoints(parent);
	view.frame:Hide();

	view.caption = Theme.Label(view.frame, "GameFontHighlightSmall");
	view.caption:SetTextColor(Theme.Color("muted"));
	view.caption:SetMaxLines(1);
	view.caption:SetPoint("TOP", view.frame, "TOP", 0, -6);
	view.caption:SetText(L["Match the pairs"]);

	view.left = MakeColumn(view, "L", PressLeft);
	view.right = MakeColumn(view, "R", PressRight);
	return view;
end

-- Puts one slot in its row, or hides it when the row is unused.
local function Fill(view, slot, entry, text, point, width)
	local button = slot.button;
	slot.entry, slot.matched, slot.flash = entry, false, nil;
	Theme.SetVerdict(button, nil);
	Theme.SetSelected(button, false);
	button:Enable();
	if not entry then
		button:Hide();
		return;
	end
	button:SetSize(width, BUTTON_HEIGHT);
	button:ClearAllPoints();
	button:SetPoint(point, view.frame, point, 0, -(TOP + (slot.index - 1) * (BUTTON_HEIGHT + ROW_GAP)));
	button:SetText(text);
	button:Show();
end

function Match.Show(view, item, finish, ctx)
	local pairsList = type(item.pairs) == "table" and item.pairs or {};
	local count = math.min(#pairsList, MAX_PAIRS);
	local width = (ctx.width - COLUMN_GAP) / 2;

	-- The meanings in an order of their own; the item is left as it was.
	local shuffled = {};
	for i = 1, count do
		shuffled[i] = pairsList[i];
	end
	ns.Items.Shuffle(shuffled);

	view.shows = view.shows + 1;     -- timers of an earlier item now do nothing
	view.selected = nil;
	view.misses, view.missCount = {}, 0;
	view.open = count;
	view.caption:SetWidth(ctx.width);
	for i = 1, MAX_PAIRS do
		local term = i <= count and pairsList[i] or nil;
		local meaning = i <= count and shuffled[i] or nil;
		Fill(view, view.left[i], term, term and term.term, "TOPLEFT", width);
		Fill(view, view.right[i], meaning, meaning and meaning.meaning, "TOPRIGHT", width);
	end

	view.finish = finish;
	view.frame:Show();
	Focus(OpenSlot(view.left, 1));
end

function Match.Hide(view)
	view.finish = nil;
	view.selected = nil;
	view.shows = view.shows + 1;
	view.frame:Hide();
end

ns.Window.RegisterRenderer("match", Match);

-- For "/skrongle test match": the first lesson with enough words to pair.
ns.Window.RegisterSample("match", function(course)
	local headers = ns.Course.Lessons(course.id);
	for i = 1, #headers do
		local lesson = ns.Course.Lesson(course.id, headers[i].id);
		local item = lesson and ns.Items.Match(course.id, lesson) or nil;
		if item then
			return item;
		end
	end
	return nil;
end);
