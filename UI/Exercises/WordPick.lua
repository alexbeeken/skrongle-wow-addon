-- WordPick.lua: the renderer for "pick the meaning of a word" (item kind "wordpick").
--
-- One vocabulary word is shown with up to four options. Direction "term"
-- shows the term and offers meanings; direction "meaning" shows the meaning
-- and offers terms. The item comes from ns.Items.WordPick; nothing is built
-- here. The renderer contract is at the top of UI/Window.lua.

local addonName, ns = ...

local L = ns.L;

local Theme = ns.Theme;

local MAX_BUTTONS = 4;
local BUTTON_GAP = 6;
local CAPTIONS = { term = L["What does this mean?"], meaning = L["Which word means this?"] };

local function IndexText(index)
	return ("%d"):format(index);
end

local WordPick = {};

-- The player chose option `index`.
local function Pick(view, index)
	local finish, item = view.finish, view.item;
	local picked = view.options[index];
	if not finish or picked == nil then
		return false;
	end
	view.finish = nil;

	local wanted = ns.Text.Normalize(item.answer);
	local correct = ns.Text.Normalize(picked) == wanted;
	for i = 1, MAX_BUTTONS do
		local button = view.buttons[i];
		button:Disable();
		if view.options[i] ~= nil and ns.Text.Normalize(view.options[i]) == wanted then
			Theme.SetVerdict(button, "right");
		elseif i == index then
			Theme.SetVerdict(button, "wrong");
		end
	end
	finish({ correct = correct, answer = picked });
	return true;
end

function WordPick.Build(parent)
	local view = { buttons = {}, options = {} };
	view.frame = CreateFrame("Frame", nil, parent);
	view.frame:SetAllPoints(parent);
	view.frame:Hide();

	view.caption = Theme.Label(view.frame, "GameFontHighlightSmall");
	view.caption:SetTextColor(Theme.Color("muted"));
	view.caption:SetMaxLines(1);
	view.caption:SetPoint("TOP", view.frame, "TOP", 0, -6);

	view.prompt = Theme.Label(view.frame, "GameFontNormalLarge");
	view.prompt:SetTextColor(Theme.Color("text"));
	view.prompt:SetPoint("TOP", view.caption, "BOTTOM", 0, -8);

	for i = 1, MAX_BUTTONS do
		local index = i;
		local button = Theme.Option(view.frame, "SkrongleWordPick" .. IndexText(i));
		button:SetScript("OnClick", function()
			Pick(view, index);
		end);
		button:Hide();
		view.buttons[i] = button;
	end
	return view;
end

function WordPick.Show(view, item, finish, ctx)
	local data = type(item.data) == "table" and item.data or {};
	local direction = item.direction == "meaning" and "meaning" or "term";
	local options = type(item.options) == "table" and item.options or {};
	local height = ctx.compact and 26 or 30;

	view.caption:SetWidth(ctx.width);
	view.caption:SetText(CAPTIONS[direction]);
	view.prompt:SetWidth(ctx.width - 16);
	view.prompt:SetMaxLines(ctx.compact and 2 or 3);
	view.prompt:SetText(data[direction] or "");

	for i = 1, MAX_BUTTONS do
		local button = view.buttons[i];
		local option = options[i];
		view.options[i] = type(option) == "string" and option or nil;
		Theme.SetVerdict(button, nil);
		Theme.SetSelected(button, false);
		button:Enable();
		if view.options[i] then
			button:SetSize(ctx.width, height);
			button:ClearAllPoints();
			if i == 1 then
				button:SetPoint("TOP", view.prompt, "BOTTOM", 0, -14);
			else
				button:SetPoint("TOP", view.buttons[i - 1], "BOTTOM", 0, -BUTTON_GAP);
			end
			button:SetText(IndexText(i) .. ". " .. option);
			button:Show();
		else
			button:Hide();
		end
	end

	view.item = item;
	view.finish = finish;
	view.frame:Show();
	ns.Window.Focus(view.buttons[1]);
end

function WordPick.Hide(view)
	view.finish = nil;
	view.item = nil;
	view.frame:Hide();
end

-- Digits 1 to 4 choose the option with that number.
function WordPick.Key(view, key)
	local index = tonumber(key);
	if not index or index < 1 or index > MAX_BUTTONS then
		return false;
	end
	return Pick(view, index);
end

ns.Window.RegisterRenderer("wordpick", WordPick);

-- For "/skrongle test wordpick": the first word of the first lesson that has
-- enough words to offer a choice.
ns.Window.RegisterSample("wordpick", function(course)
	local headers = ns.Course.Lessons(course.id);
	for i = 1, #headers do
		local lesson = ns.Course.Lesson(course.id, headers[i].id);
		local vocabulary = lesson and type(lesson.vocabulary) == "table" and lesson.vocabulary or {};
		for j = 1, #vocabulary do
			local item = ns.Items.WordPick(course.id, lesson, vocabulary[j]);
			if item then
				return item;
			end
		end
	end
	return nil;
end);
