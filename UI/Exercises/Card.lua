-- Card.lua: the renderer for teaching cards (item kind "card").
--
-- A card teaches one thing: a title, the rule in a sentence or two, and when
-- the course has one an example with its meaning. Nothing is asked; "Got it"
-- moves on. It is also the smallest example of the renderer contract described
-- at the top of UI/Window.lua.

local addonName, ns = ...

local L = ns.L;

local Theme = ns.Theme;

local BUTTON_WIDTH, BUTTON_HEIGHT = 140, 28;

-- Most lines each part may take, so a long card never runs into the button.
local LINES = {
	standalone = { title = 2, text = 8, example = 3, meaning = 2 },
	compact = { title = 2, text = 6, example = 2, meaning = 1 },
};

local function Filled(text)
	return type(text) == "string" and text:find("%S") ~= nil;
end

local Card = {};

function Card.Build(parent)
	local view = {};
	view.frame = CreateFrame("Frame", nil, parent);
	view.frame:SetAllPoints(parent);
	view.frame:Hide();

	view.title = Theme.Label(view.frame, "GameFontNormalLarge");
	view.title:SetTextColor(Theme.Color("text"));
	view.text = Theme.Label(view.frame, "GameFontHighlight");
	view.text:SetTextColor(Theme.Color("text"));
	view.example = Theme.Label(view.frame, "GameFontHighlight");
	view.example:SetTextColor(Theme.Color("accent"));
	view.meaning = Theme.Label(view.frame, "GameFontHighlightSmall");
	view.meaning:SetTextColor(Theme.Color("muted"));

	view.button = Theme.Button(view.frame, "SkrongleCardNextButton", BUTTON_WIDTH, BUTTON_HEIGHT);
	view.button:SetPoint("BOTTOM", view.frame, "BOTTOM", 0, 6);
	view.button:SetText(L["Got it"]);
	view.button:SetScript("OnClick", function()
		local finish = view.finish;
		if finish then
			view.finish = nil;
			finish({ correct = nil });
		end
	end);
	return view;
end

function Card.Show(view, item, finish, ctx)
	local lines = ctx.compact and LINES.compact or LINES.standalone;
	local width = ctx.width - 16;
	local previous;

	-- Stacks the parts that have text from the top, each under the last.
	local function Place(label, text, maxLines, gap)
		if not Filled(text) then
			label:Hide();
			return;
		end
		label:SetWidth(width);
		label:SetMaxLines(maxLines);
		label:SetText(text);
		label:ClearAllPoints();
		if previous then
			label:SetPoint("TOP", previous, "BOTTOM", 0, -gap);
		else
			label:SetPoint("TOP", view.frame, "TOP", 0, -8);
		end
		label:Show();
		previous = label;
	end

	Place(view.title, item.title, lines.title, 0);
	Place(view.text, item.text, lines.text, 10);
	Place(view.example, item.example, lines.example, 12);
	-- A meaning without its example says nothing.
	Place(view.meaning, Filled(item.example) and item.exampleMeaning or nil, lines.meaning, 4);

	view.finish = finish;
	view.button:Enable();
	view.frame:Show();
	ns.Window.Focus(view.button);
end

function Card.Hide(view)
	view.finish = nil;
	view.frame:Hide();
end

ns.Window.RegisterRenderer("card", Card);

-- For "/skrongle test card": the first lesson that can make a card gives
-- its first bite or, having none, the opening of its first section.
ns.Window.RegisterSample("card", function(course)
	local headers = ns.Course.Lessons(course.id);
	for i = 1, #headers do
		local lesson = ns.Course.Lesson(course.id, headers[i].id);
		local bite = lesson and type(lesson.bites) == "table" and lesson.bites[1] or nil;
		if bite then
			return ns.Items.Card(course.id, lesson, 1, bite.title, bite.rule, bite.example, bite.exampleMeaning);
		end
		local section = lesson and type(lesson.sections) == "table" and lesson.sections[1] or nil;
		if section then
			return ns.Items.Card(course.id, lesson, 1, section.title,
				ns.Text.FirstParagraph(ns.Text.Plain(section.text), 200));
		end
	end
	return nil;
end);
