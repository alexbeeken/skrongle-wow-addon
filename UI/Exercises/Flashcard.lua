-- Flashcard.lua: the renderer for a self-graded flashcard (item kind "flashcard").
--
-- The term is shown alone. "Show answer" reveals the meaning (and the example
-- with its meaning when the word has one); the player then says whether they
-- knew it. The player is the judge, so the result is silent: the window
-- records the review and moves on without "Correct" or "Not quite".
-- The item comes from ns.Items.Flashcard. The renderer contract is at the top
-- of UI/Window.lua.

local addonName, ns = ...

local L = ns.L;

local Theme = ns.Theme;

local SHOW_WIDTH, BUTTON_HEIGHT = 160, 28;
local GRADE_WIDTH, GRADE_GAP = 140, 12;
local BOTTOM = 8;

local function Filled(text)
	return type(text) == "string" and text:find("%S") ~= nil;
end

local Flashcard = {};

-- Shows the answer and swaps "Show answer" for the two grading buttons.
local function Reveal(view)
	if not view.finish or view.revealed then
		return false;
	end
	view.revealed = true;
	view.meaning:Show();
	view.example:SetShown(view.hasExample);
	view.exampleMeaning:SetShown(view.hasExampleMeaning);
	view.showButton:Hide();
	view.knewButton:Show();
	view.missedButton:Show();
	-- The cursor was on the button that has just gone.
	ns.Window.Focus(view.knewButton);
	return true;
end

local function Grade(view, known)
	local finish = view.finish;
	if not finish or not view.revealed then
		return false;
	end
	view.finish = nil;
	view.knewButton:Disable();
	view.missedButton:Disable();
	Theme.SetSelected(known and view.knewButton or view.missedButton, true);
	finish({ correct = known, silent = true });
	return true;
end

function Flashcard.Build(parent)
	local view = {};
	view.frame = CreateFrame("Frame", nil, parent);
	view.frame:SetAllPoints(parent);
	view.frame:Hide();

	view.term = Theme.Label(view.frame, "GameFontNormalLarge");
	view.term:SetTextColor(Theme.Color("text"));
	view.term:SetPoint("TOP", view.frame, "TOP", 0, -20);

	view.meaning = Theme.Label(view.frame, "GameFontHighlightLarge");
	view.meaning:SetTextColor(Theme.Color("accent"));
	view.meaning:SetPoint("TOP", view.term, "BOTTOM", 0, -14);

	view.example = Theme.Label(view.frame, "GameFontHighlight");
	view.example:SetTextColor(Theme.Color("muted"));
	view.example:SetPoint("TOP", view.meaning, "BOTTOM", 0, -16);

	view.exampleMeaning = Theme.Label(view.frame, "GameFontHighlightSmall");
	view.exampleMeaning:SetTextColor(Theme.Color("muted"));
	view.exampleMeaning:SetPoint("TOP", view.example, "BOTTOM", 0, -4);

	view.showButton = Theme.Button(view.frame, "SkrongleFlashcardShowButton", SHOW_WIDTH, BUTTON_HEIGHT);
	view.showButton:SetPoint("BOTTOM", view.frame, "BOTTOM", 0, BOTTOM);
	view.showButton:SetText(L["Show answer"]);
	view.showButton:SetScript("OnClick", function()
		Reveal(view);
	end);

	-- Side by side, where "Show answer" was.
	view.knewButton = Theme.Option(view.frame, "SkrongleFlashcardKnewButton", GRADE_WIDTH, BUTTON_HEIGHT);
	view.knewButton:SetPoint("BOTTOMRIGHT", view.frame, "BOTTOM", -GRADE_GAP / 2, BOTTOM);
	view.knewButton:SetText(L["Knew it"]);
	view.knewButton:SetScript("OnClick", function()
		Grade(view, true);
	end);

	view.missedButton = Theme.Option(view.frame, "SkrongleFlashcardMissedButton", GRADE_WIDTH, BUTTON_HEIGHT);
	view.missedButton:SetPoint("BOTTOMLEFT", view.frame, "BOTTOM", GRADE_GAP / 2, BOTTOM);
	view.missedButton:SetText(L["Didn't know"]);
	view.missedButton:SetScript("OnClick", function()
		Grade(view, false);
	end);
	return view;
end

function Flashcard.Show(view, item, finish, ctx)
	local data = type(item.data) == "table" and item.data or {};
	local width = ctx.width - 16;

	view.term:SetWidth(width);
	view.term:SetMaxLines(ctx.compact and 2 or 3);
	view.term:SetText(data.term or "");
	view.meaning:SetWidth(width);
	view.meaning:SetMaxLines(ctx.compact and 2 or 3);
	view.meaning:SetText(data.meaning or "");
	view.example:SetWidth(width);
	view.example:SetMaxLines(ctx.compact and 2 or 3);
	view.exampleMeaning:SetWidth(width);
	view.exampleMeaning:SetMaxLines(2);

	-- A meaning without its example says nothing.
	view.hasExample = Filled(data.example);
	view.hasExampleMeaning = view.hasExample and Filled(data.exampleMeaning);
	view.example:SetText(view.hasExample and data.example or "");
	view.exampleMeaning:SetText(view.hasExampleMeaning and data.exampleMeaning or "");

	-- The grading buttons must fit side by side in the narrow window too.
	local gradeWidth = math.min(GRADE_WIDTH, (ctx.width - GRADE_GAP) / 2);
	view.knewButton:SetSize(gradeWidth, BUTTON_HEIGHT);
	view.missedButton:SetSize(gradeWidth, BUTTON_HEIGHT);

	view.revealed = false;
	view.meaning:Hide();
	view.example:Hide();
	view.exampleMeaning:Hide();
	Theme.SetSelected(view.knewButton, false);
	Theme.SetSelected(view.missedButton, false);
	view.knewButton:Enable();
	view.missedButton:Enable();
	view.knewButton:Hide();
	view.missedButton:Hide();
	view.showButton:Show();

	view.finish = finish;
	view.frame:Show();
	ns.Window.Focus(view.showButton);
end

function Flashcard.Hide(view)
	view.finish = nil;
	view.frame:Hide();
end

-- 1: Show answer, then Knew it. 2: Didn't know, once the answer is shown.
function Flashcard.Key(view, key)
	if key == "1" then
		if view.revealed then
			return Grade(view, true);
		end
		return Reveal(view);
	elseif key == "2" then
		return Grade(view, false);
	end
	return false;
end

ns.Window.RegisterRenderer("flashcard", Flashcard);

-- For "/skrongle test flashcard": the first word of the first lesson that has one.
ns.Window.RegisterSample("flashcard", function(course)
	local headers = ns.Course.Lessons(course.id);
	for i = 1, #headers do
		local lesson = ns.Course.Lesson(course.id, headers[i].id);
		local vocabulary = lesson and type(lesson.vocabulary) == "table" and lesson.vocabulary or {};
		for j = 1, #vocabulary do
			local item = ns.Items.Flashcard(course.id, lesson, vocabulary[j]);
			if item then
				return item;
			end
		end
	end
	return nil;
end);
