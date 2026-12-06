-- Choice.lua: the renderer for "pick one" questions (item kind "choice") and
-- true-or-false questions (item kind "claim").
--
-- The prompt at the top, then one red button per option (up to six), numbered
-- so the digit keys choose them. A claim shows the two buttons True and False.
-- Grading is ns.Grade.Choice. The renderer contract is at the top of
-- UI/Window.lua.

local addonName, ns = ...

local L = ns.L;

local Theme = ns.Theme;

local MAX_BUTTONS = 6;
local TOP_PAD, PROMPT_GAP = 4, 10;
local LINE_HEIGHT = 18;          -- one line of the prompt font, generously
local MIN_PROMPT_LINES, MAX_PROMPT_LINES = 2, 4;

-- What a claim offers: the value that is graded and the text on the button.
local CLAIM_VALUES = { "true", "false" };
local CLAIM_LABELS = { L["True"], L["False"] };

local function IndexText(index)
	return ("%d"):format(index);
end

local Choice = {};

-- The player chose button `index`.
local function Pick(view, index)
	local finish, item = view.finish, view.item;
	local value = view.values[index];
	if not finish or value == nil then
		return false;
	end
	view.finish = nil;

	local question = type(item.data) == "table" and item.data or {};
	local correct = ns.Grade.Choice(question, value);
	for i = 1, MAX_BUTTONS do
		local button = view.buttons[i];
		button:Disable();
		if view.values[i] ~= nil and ns.Grade.Choice(question, view.values[i]) then
			Theme.SetVerdict(button, "right");
		elseif i == index then
			Theme.SetVerdict(button, "wrong");
		end
	end
	finish({ correct = correct, answer = value });
	return true;
end

function Choice.Build(parent)
	local view = { buttons = {}, values = {} };
	view.frame = CreateFrame("Frame", nil, parent);
	view.frame:SetAllPoints(parent);
	view.frame:Hide();

	view.prompt = Theme.Label(view.frame, "GameFontHighlightLarge");
	view.prompt:SetTextColor(Theme.Color("text"));
	view.prompt:SetPoint("TOP", view.frame, "TOP", 0, -TOP_PAD);

	for i = 1, MAX_BUTTONS do
		local index = i;
		local button = Theme.Button(view.frame, "SkrongleChoice" .. IndexText(i));
		button:SetScript("OnClick", function()
			Pick(view, index);
		end);
		button:Hide();
		view.buttons[i] = button;
	end
	return view;
end

function Choice.Show(view, item, finish, ctx)
	local question = type(item.data) == "table" and item.data or {};
	local values, labels;
	if item.kind == "claim" then
		values, labels = CLAIM_VALUES, CLAIM_LABELS;
	else
		values = type(item.options) == "table" and item.options or {};
		labels = values;
	end
	local count = 0;
	for i = 1, MAX_BUTTONS do
		if type(values[i]) ~= "string" then
			break;
		end
		count = i;
	end

	-- Six options would not fit the small window at full height.
	local height, gap = 30, 6;
	if ctx.compact then
		height, gap = 26, 6;
		if count > 4 then
			height, gap = 22, 4;
		end
	end
	-- The prompt gets the lines the buttons leave.
	local block = count * height + math.max(0, count - 1) * gap;
	local lines = math.floor((ctx.height - TOP_PAD - PROMPT_GAP - block) / LINE_HEIGHT);
	lines = math.max(MIN_PROMPT_LINES, math.min(MAX_PROMPT_LINES, lines));

	view.prompt:SetWidth(ctx.width - 8);
	view.prompt:SetMaxLines(lines);
	view.prompt:SetText(type(question.prompt) == "string" and question.prompt or "");

	for i = 1, MAX_BUTTONS do
		local button = view.buttons[i];
		view.values[i] = i <= count and values[i] or nil;
		Theme.SetVerdict(button, nil);
		Theme.SetSelected(button, false);
		button:Enable();
		if i <= count then
			button:SetSize(ctx.width, height);
			button:ClearAllPoints();
			if i == 1 then
				button:SetPoint("TOP", view.prompt, "BOTTOM", 0, -PROMPT_GAP);
			else
				button:SetPoint("TOP", view.buttons[i - 1], "BOTTOM", 0, -gap);
			end
			button:SetText(IndexText(i) .. ". " .. labels[i]);
			button:Show();
		else
			button:Hide();
		end
	end

	view.item = item;
	view.finish = finish;
	view.frame:Show();
	-- The controller cursor starts on the first option and walks down the column.
	ns.Window.Focus(view.buttons[1]);
end

function Choice.Hide(view)
	view.finish = nil;
	view.item = nil;
	view.frame:Hide();
end

-- Digits 1 to 6 choose the option with that number.
function Choice.Key(view, key)
	local index = tonumber(key);
	if not index or index < 1 or index > MAX_BUTTONS then
		return false;
	end
	return Pick(view, index);
end

ns.Window.RegisterRenderer("choice", Choice);
ns.Window.RegisterRenderer("claim", Choice);

-- For "/skrongle test choice" and "/skrongle test claim": the first quiz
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

ns.Window.RegisterSample("choice", Sample("choice"));
ns.Window.RegisterSample("claim", Sample("claim"));
