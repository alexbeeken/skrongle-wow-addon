-- Sort.lua: the renderer for "categorise" (item kind "sort").
--
-- The things to sort are shown one at a time in a box; under it is one button
-- per bucket. Pressing a bucket judges the thing in the box at once and the
-- next one appears. Nothing is dragged: the thing in the box is the selection,
-- so the whole exercise is "press a bucket" over and over, with the mouse, the
-- digit keys or the controller.
--
-- The item comes from ns.Items.Sort: item.data is the lesson's sort
-- ({ title, buckets, items = { { text, bucket } }, why }) and item.order is the
-- shuffled order to ask the items in. The window shows data.why afterwards.

local addonName, ns = ...

local L = ns.L;

local Theme = ns.Theme;

local MAX_BUCKETS = 4;
local BUCKET_HEIGHT, BUCKET_GAP = 34, 6;
local MIN_BUCKET_WIDTH = 90;     -- narrower than this and the buckets go two to a row
local RIGHT_DELAY = 0.4;         -- seconds the verdict stays after a right bucket
local WRONG_DELAY = 1.2;         -- and after a wrong one

-- Bucket button -> its number.
local bucketOf = setmetatable({}, { __mode = "k" });

local Sort = {};

-- The width the text of a button wants on one line.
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

local function ClearVerdicts(view)
	for i = 1, MAX_BUCKETS do
		Theme.SetVerdict(view.buckets[i], nil);
	end
end

-- Puts the current thing in the box.
local function ShowEntry(view)
	local entry = view.data.items[view.order[view.position]];
	local text = type(entry) == "table" and entry.text or nil;
	view.boxText:SetText(type(text) == "string" and text or "");
	view.counter:SetText((L["%d of %d"]):format(view.position, view.total));
end

-- The player chose bucket number `bucket` for the thing in the box.
local function Press(view, bucket)
	local finish = view.finish;
	if not finish or view.locked or bucket < 1 or bucket > view.bucketCount then
		return;
	end
	local entry = view.data.items[view.order[view.position]];
	local wanted = type(entry) == "table" and entry.bucket or nil;
	local delay;
	if bucket == wanted then
		view.right = view.right + 1;
		Theme.SetVerdict(view.buckets[bucket], "right");
		delay = RIGHT_DELAY;
	else
		view.wrong = view.wrong + 1;
		Theme.SetVerdict(view.buckets[bucket], "wrong");
		if view.buckets[wanted] then
			Theme.SetVerdict(view.buckets[wanted], "right");
		end
		delay = WRONG_DELAY;
	end

	if view.position >= view.total then
		-- The last verdict stays on the buckets under the window's feedback.
		view.finish = nil;
		for i = 1, MAX_BUCKETS do
			view.buckets[i]:Disable();
		end
		finish({ correct = view.wrong == 0, answer = ("%d/%d"):format(view.right, view.total) });
		return;
	end

	-- The buckets stay enabled while the verdict shows, so the controller
	-- cursor stays where it is; presses are ignored until the next thing.
	view.locked = true;
	local token = view.token;
	C_Timer.After(delay, function()
		if view.token ~= token then
			return;              -- hidden or showing another item by now
		end
		ClearVerdicts(view);
		view.position = view.position + 1;
		ShowEntry(view);
		view.locked = false;
	end);
end

function Sort.Build(parent)
	local view = { buckets = {}, token = {} };
	view.frame = CreateFrame("Frame", nil, parent);
	view.frame:SetAllPoints(parent);
	view.frame:Hide();

	view.title = Theme.Label(view.frame, "GameFontHighlightLarge");
	view.title:SetTextColor(Theme.Color("text"));
	view.title:SetMaxLines(2);
	view.title:SetPoint("TOP", view.frame, "TOP", 0, -4);

	view.counter = Theme.Label(view.frame, "GameFontHighlightSmall");
	view.counter:SetTextColor(Theme.Color("muted"));
	view.counter:SetMaxLines(1);
	view.counter:SetPoint("TOP", view.title, "BOTTOM", 0, -8);

	-- The darker box holding the thing to sort. A plain frame: nothing to press.
	view.box = CreateFrame("Frame", nil, view.frame);
	view.box:SetPoint("TOP", view.counter, "BOTTOM", 0, -4);
	local fill = view.box:CreateTexture(nil, "BACKGROUND");
	fill:SetAllPoints();
	fill:SetColorTexture(0, 0, 0, 0.4);
	view.boxText = Theme.Label(view.box, "GameFontHighlightLarge");
	view.boxText:SetTextColor(Theme.Color("text"));
	view.boxText:SetMaxLines(2);
	view.boxText:SetPoint("CENTER");

	for i = 1, MAX_BUCKETS do
		local button = Theme.Option(view.frame, ("SkrongleSortBucket%d"):format(i), 120, BUCKET_HEIGHT);
		bucketOf[button] = i;
		button:SetScript("OnClick", function(self)
			Press(view, bucketOf[self]);
		end);
		button:Hide();
		view.buckets[i] = button;
	end
	return view;
end

function Sort.Show(view, item, finish, ctx)
	local data = item.data;
	local buckets = data.buckets;
	local count = math.min(#buckets, MAX_BUCKETS);

	view.data, view.order = data, item.order;
	view.total = #item.order;
	view.bucketCount = count;
	view.position, view.right, view.wrong = 1, 0, 0;
	view.locked = false;
	view.token = {};
	view.finish = finish;

	view.title:SetWidth(ctx.width - 16);
	view.title:SetText(type(data.title) == "string" and data.title or "");

	local boxWidth = ctx.width - 40;
	view.box:SetSize(boxWidth, ctx.compact and 46 or 56);
	view.boxText:SetWidth(boxWidth - 16);

	for i = 1, MAX_BUCKETS do
		local button = view.buckets[i];
		Theme.SetVerdict(button, nil);
		if i <= count then
			button:SetText(("%d. %s"):format(i, buckets[i]));   -- L-ok (layout only)
			button:Enable();
			button:Show();
		else
			button:Hide();
		end
	end

	-- One row when the buckets fit side by side, else two to a row.
	local perRow = count;
	local width = ctx.width / perRow - BUCKET_GAP;
	local fits = width >= MIN_BUCKET_WIDTH;
	for i = 1, count do
		-- A bucket shows two lines of text at most.
		if TextWidth(view.buckets[i]) > 2 * (width - 16) then
			fits = false;
		end
	end
	if not fits and count > 2 then
		perRow = 2;
		width = ctx.width / perRow - BUCKET_GAP;
	end
	for i = 1, count do
		local button = view.buckets[i];
		local row = math.floor((i - 1) / perRow);
		local column = (i - 1) % perRow;
		-- A last row with one bucket in it is centred.
		local inRow = math.min(perRow, count - row * perRow);
		local x = (column - (inRow - 1) / 2) * (width + BUCKET_GAP);
		button:SetSize(width, BUCKET_HEIGHT);
		button:ClearAllPoints();
		button:SetPoint("TOP", view.box, "BOTTOM", x, -(12 + row * (BUCKET_HEIGHT + BUCKET_GAP)));
	end

	ShowEntry(view);
	view.frame:Show();
end

function Sort.Hide(view)
	view.finish = nil;
	view.token = {};                 -- a waiting timer finds the item gone
	view.locked = false;
	view.frame:Hide();
end

-- Digits press the bucket with that number. While a verdict is showing the
-- digit is swallowed, so it does not fall through to the action bar.
function Sort.Key(view, key)
	local bucket = tonumber(key);
	if not bucket or not view.finish or bucket < 1 or bucket > view.bucketCount then
		return false;
	end
	Press(view, bucket);
	return true;
end

ns.Window.RegisterRenderer("sort", Sort);

-- For "/skrongle test sort": the first sort of the first lesson that has a
-- usable one.
ns.Window.RegisterSample("sort", function(course)
	local headers = ns.Course.Lessons(course.id);
	for i = 1, #headers do
		local lesson = ns.Course.Lesson(course.id, headers[i].id);
		local item = lesson and ns.Items.Sort(course.id, lesson, 1) or nil;
		if item then
			return item;
		end
	end
	return nil;
end);
