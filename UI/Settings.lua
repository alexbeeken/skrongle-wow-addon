-- Settings.lua: Skrongle's page in the game's own Settings window (AddOns
-- tab), and the one place a setting is changed from.
--
--   ns.Settings.LIST                 the settings, in page order (see DEFS below)
--   ns.Settings.GATE_KEYS            the keys of the "Ask at ..." switches, one a kind of NPC
--   ns.Settings.Find(name) -> def    by key ("gates.trainer") or short name ("trainer")
--   ns.Settings.Get(key) -> value
--   ns.Settings.Set(key, value) -> boolean   stores it (numbers are snapped to their steps),
--                                            tells the page, then runs Changed
--   ns.Settings.Changed(key)         makes a changed setting take effect now
--   ns.Settings.Open() -> boolean    opens the page
--
-- The page ends with two buttons: "Reset progress", which after a yes
-- erases the progress of the active course on this computer (ns.EraseProgress,
-- Slash.lua), and "Instructions on importing courses", which opens UI/Guide.lua.
--   ns.Settings.categoryID           the page's id; nil when the page could not be made
--
-- Everything is stored in ns.db.settings. The active course is the one
-- exception to "stored directly": it is read with ns.Course.Active and
-- changed with ns.Course.SetActive.
--
-- The page uses the game's own controls, which the controller can work:
-- checkboxes are pressed, sliders and the course list are stepped with left
-- and right. Should the game's Settings functions be missing or fail, one
-- line says so at login and every setting stays reachable through
-- "/skrongle set" (Slash.lua).

local addonName, ns = ...

local L = ns.L;

local S = {};
ns.Settings = S;

-- key: where the value lives under ns.db.settings ("gates.trainer" is
-- settings.gates.trainer). name: what "/skrongle set" calls it.
local DEFS = {
	{ key = "enabled", name = "enabled", kind = "boolean", default = true,
		label = L["Enable Skrongle"], tooltip = L["Turn every prompt and nameplate word on or off."] },
	{ key = "activeCourse", name = "course", kind = "course", default = "demo",
		label = L["Active course"], tooltip = L["The course questions come from."] },
	{ key = "questions", name = "questions", kind = "boolean", default = true,
		label = L["Ask questions at NPCs"], tooltip = L["The switch over the kinds of NPC below. Off asks at none of them."] },
	{ key = "gates.trainer", name = "trainer", kind = "boolean", default = false,
		label = L["Ask at trainers"], tooltip = L["Answer a question before using a class trainer or a profession trainer."] },
	{ key = "gates.auction", name = "auction", kind = "boolean", default = false,
		label = L["Ask at the auction house"], tooltip = L["Answer a question before using the auction house."] },
	{ key = "gates.quest", name = "quest", kind = "boolean", default = false,
		label = L["Ask at quest turn-ins"], tooltip = L["Answer a question before handing in a quest."] },
	{ key = "gates.flight", name = "flight", kind = "boolean", default = false,
		label = L["Ask at flight masters"], tooltip = L["Answer a question before choosing a flight."] },
	{ key = "gates.merchant", name = "merchant", kind = "boolean", default = false,
		label = L["Ask at vendors"], tooltip = L["Answer a question before buying, selling or repairing."] },
	{ key = "gates.battlemaster", name = "battlemaster", kind = "boolean", default = false,
		label = L["Ask at battlemasters"], tooltip = L["Answer a question before queueing at a battlemaster."] },
	{ key = "gates.bank", name = "bank", kind = "boolean", default = false,
		label = L["Ask at bankers"], tooltip = L["Answer a question before using your bank."] },
	{ key = "gates.other", name = "other", kind = "boolean", default = false,
		label = L["Ask at other NPCs"], tooltip = L["Answer a question before talking to any other NPC, such as an innkeeper, a guard or a stable master."] },
	{ key = "gateCooldown", name = "cooldown", kind = "number", default = 0, min = 0, max = 60, step = 1,
		zero = L["Every time"],
		label = L["Minutes between questions at NPCs"],
		tooltip = L["0 asks every time. Otherwise, after you complete the questions at one NPC, no NPC asks again for this many minutes."] },
	{ key = "gateCount", name = "count", kind = "number", default = 1, min = 1, max = 10, step = 1,
		label = L["Number of questions"], tooltip = L["How many questions an NPC asks in a row before you can use it."] },
	{ key = "gateCorrect", name = "correct", kind = "boolean", default = true,
		label = L["Require correct answer"],
		tooltip = L["On: only a right answer counts, and a wrong one brings another question. Off: any answer counts."] },
	{ key = "flightOffers", name = "flightoffers", kind = "boolean", default = true,
		label = L["Offer lessons on flights"], tooltip = L["Offer your next lesson when a flight starts."] },
	{ key = "plates", name = "plates", kind = "boolean", default = true,
		label = L["Words on enemy nameplates"], tooltip = L["Show a word under each enemy and its meaning when you target it."] },
	{ key = "platesInInstances", name = "instances", kind = "boolean", default = false,
		label = L["Also in dungeons and raids"], tooltip = L["Show nameplate words inside instances."] },
	{ key = "plateMax", name = "platemax", kind = "number", default = 8, min = 1, max = 20, step = 1,
		label = L["Most nameplate words at once"], tooltip = L["How many enemies can carry a word at the same time."] },
	{ key = "badge", name = "badge", kind = "boolean", default = true,
		label = L["Badge on the minimap"], tooltip = L["Show the Skrongle badge on the minimap. A click opens your status."] },
	-- Stored as 0.8 to 1.6; the page and "/skrongle set" show it in percent.
	{ key = "textScale", name = "textsize", kind = "number", default = 1.0, min = 0.8, max = 1.6, step = 0.1, percent = true,
		label = L["Text size"], tooltip = L["The size of Skrongle's windows and nameplate words."] },
};
S.LIST = DEFS;

local byKey, byName = {}, {};
S.GATE_KEYS = {};
for i = 1, #DEFS do
	byKey[DEFS[i].key] = DEFS[i];
	byName[DEFS[i].name] = DEFS[i];
	if DEFS[i].key:find("^gates%.") then
		S.GATE_KEYS[#S.GATE_KEYS + 1] = DEFS[i].key;
	end
end

-- Which settings redraw the nameplate words.
local PLATE_KEYS = { enabled = true, activeCourse = true, plates = true, platesInInstances = true, plateMax = true,
	textScale = true };

local variables = {};          -- key -> the name the game's Settings system knows it by
local telling = false;         -- the page is being told about a change we made ourselves

function S.Find(name)
	if type(name) ~= "string" then
		return nil;
	end
	return byKey[name] or byName[name:lower()];
end

-- Reading and writing ------------------------------------------------------------------

-- The table that holds the value, and the field in it.
local function Slot(def)
	local settings = ns.db and ns.db.settings;
	if type(settings) ~= "table" then
		return nil;
	end
	local group, field = def.key:match("^(%w+)%.(%w+)$");
	if not group then
		return settings, def.key;
	end
	if type(settings[group]) ~= "table" then
		settings[group] = {};
	end
	return settings[group], field;
end

-- Far more than the error of a division, far less than anything typed.
local HALF_SLACK = 1e-6;

-- A number inside the setting's range and on one of its steps.
local function Snap(def, value)
	value = tonumber(value);
	if value == nil or value ~= value then
		return def.default;
	end
	value = math.max(def.min, math.min(def.max, value));
	-- Half a step goes up. The division leaves 4.4999999999999996 for 125% of
	-- text size (1.25 over steps of 0.1), so the half is taken a little early.
	local steps = math.floor((value - def.min) / def.step + 0.5 + HALF_SLACK);
	-- Through tenths, so 0.8 + 3 * 0.1 is stored as 1.1 and not 1.1000000000000001.
	return math.floor((def.min + steps * def.step) * 10 + 0.5) / 10;
end

function S.Get(key)
	local def = S.Find(key);
	if not def then
		return nil;
	end
	if def.kind == "course" then
		local course = ns.Course.Active();
		return course and course.id or def.default;
	end
	local tbl, field = Slot(def);
	local value = tbl and tbl[field];
	if def.kind == "boolean" then
		if type(value) ~= "boolean" then
			return def.default;
		end
		return value;
	end
	return Snap(def, value == nil and def.default or value);
end

-- Stores the value as its kind wants it. False when it cannot be stored.
local function Store(def, value)
	if def.kind == "course" then
		return ns.Course.SetActive(value);
	end
	local tbl, field = Slot(def);
	if not tbl then
		return false;
	end
	if def.kind == "boolean" then
		tbl[field] = value and true or false;
	else
		tbl[field] = Snap(def, value);
	end
	return true;
end

function S.Set(key, value)
	local def = S.Find(key);
	if not def or not Store(def, value) then
		return false;
	end
	-- The page, if it exists, shows the old value until it is told.
	local variable = variables[def.key];
	if variable and type(Settings) == "table" and type(Settings.NotifyUpdate) == "function" then
		telling = true;
		pcall(Settings.NotifyUpdate, variable);
		telling = false;
	end
	S.Changed(def.key);
	return true;
end

-- Taking effect ------------------------------------------------------------------------

function S.Changed(key)
	local def = S.Find(key);
	if not def or not ns.db then
		return;
	end
	key = def.key;
	-- A slider of the page writes the number as it comes.
	if def.kind == "number" then
		local tbl, field = Slot(def);
		if tbl then
			tbl[field] = Snap(def, tbl[field]);
		end
	end
	if key == "questions" and not ns.db.settings.questions and ns.Gate then
		ns.Gate.Release();
	end
	if ns.Badge then
		ns.Badge.Refresh();
	end
	if ns.Status and key ~= "textScale" then
		ns.Status.Refresh();
	end
	if key == "enabled" and not ns.db.settings.enabled then
		if ns.Gate then
			ns.Gate.Release();
		end
		if ns.Lesson and ns.Lesson.IsRunning() then
			ns.Lesson.Pause();
		end
		if ns.Window then
			ns.Window.Close();
		end
	end
	-- A flight offer on screen does not outlive the switch it depends on.
	if (key == "enabled" or key == "flightOffers") and ns.Flight and type(ns.Flight.HideOffer) == "function"
		and not (ns.db.settings.enabled and ns.db.settings.flightOffers) then
		ns.Flight.HideOffer();
	end
	if key == "textScale" and ns.Theme then
		-- Redraws the nameplate words, the panel, the setup and the flight offer.
		ns.Theme.ApplyScale();
		return;
	end
	if PLATE_KEYS[key] and ns.Plates then
		ns.Plates.Refresh();
	end
	if ns.Panel then
		ns.Panel.Refresh();
	end
end

-- The page -----------------------------------------------------------------------------

local NEEDED = { "RegisterVerticalLayoutCategory", "RegisterAddOnSetting", "RegisterProxySetting", "CreateCheckbox",
	"CreateSlider", "CreateSliderOptions", "CreateDropdown", "CreateControlTextContainer", "RegisterAddOnCategory",
	"OpenToCategory" };

local function Variable(def)
	return "SKRONGLE_" .. def.key:gsub("%.", "_"):upper();
end

local function Watch(setting, def)
	setting:SetValueChangedCallback(function()
		if not telling then
			S.Changed(def.key);
		end
	end);
end

local function AddCheckbox(category, def)
	local tbl, field = Slot(def);
	local setting = Settings.RegisterAddOnSetting(category, Variable(def), field, tbl, "boolean", def.label, def.default);
	Watch(setting, def);
	Settings.CreateCheckbox(category, setting, def.tooltip);
end

-- The value is shown beside the slider. The label ids come from the game's
-- slider; without them the slider still works, it just shows no number.
local function ShowValue(options, format)
	local mixin = MinimalSliderWithSteppersMixin;
	local right = type(mixin) == "table" and type(mixin.Label) == "table" and mixin.Label.Right or nil;
	if right ~= nil and type(options.SetLabelFormatter) == "function" then
		options:SetLabelFormatter(right, format);
	end
end

local function AddSlider(category, def)
	local setting, options;
	if def.percent then
		-- Whole percent, so the slider counts in whole numbers.
		local low, high, step = math.floor(def.min * 100 + 0.5), math.floor(def.max * 100 + 0.5),
			math.floor(def.step * 100 + 0.5);
		setting = Settings.RegisterProxySetting(category, Variable(def), "number", def.label,
			math.floor(def.default * 100 + 0.5),
			function()
				return math.floor(S.Get(def.key) * 100 + 0.5);
			end,
			function(value)
				Store(def, (tonumber(value) or 100) / 100);
			end);
		options = Settings.CreateSliderOptions(low, high, step);
		ShowValue(options, function(value)
			return ("%d%%"):format(math.floor((tonumber(value) or 0) + 0.5));
		end);
	else
		local tbl, field = Slot(def);
		tbl[field] = Snap(def, tbl[field] == nil and def.default or tbl[field]);
		setting = Settings.RegisterAddOnSetting(category, Variable(def), field, tbl, "number", def.label, def.default);
		options = Settings.CreateSliderOptions(def.min, def.max, def.step);
		ShowValue(options, function(value)
			local whole = math.floor((tonumber(value) or 0) + 0.5);
			if whole == 0 and def.zero then
				return def.zero;
			end
			return ("%d"):format(whole);
		end);
	end
	Watch(setting, def);
	Settings.CreateSlider(category, setting, options, def.tooltip);
end

local function AddCourseList(category, def)
	local setting = Settings.RegisterProxySetting(category, Variable(def), "string", def.label, def.default,
		function()
			return S.Get(def.key);
		end,
		function(value)
			Store(def, value);
		end);
	Watch(setting, def);
	Settings.CreateDropdown(category, setting, function()
		local container = Settings.CreateControlTextContainer();
		local courses = ns.Course.List();
		for i = 1, #courses do
			container:Add(courses[i].id, courses[i].title);
		end
		return container:GetData();
	end, def.tooltip);
end

-- A row at the end of the page with a button. The page works without it: a
-- client that lacks the game's button row, or refuses it, just has no such
-- row, and the slash command does the same ("/skrongle import", "/skrongle reset").
local function AddButton(layout, label, text, tooltip, onClick)
	if type(layout) ~= "table" or type(layout.AddInitializer) ~= "function"
		or type(CreateSettingsButtonInitializer) ~= "function" then
		return false;
	end
	return (pcall(function()
		layout:AddInitializer(CreateSettingsButtonInitializer(label, text, onClick, tooltip, true));
	end));
end

-- Asks, in one of the game's own yes-or-no dialogs, whether to erase the
-- progress of the active course. Where the game has no such dialog, or it
-- will not open, the chat command is pointed to instead.
local RESET_DIALOG = "SKRONGLE_RESET_PROGRESS";

local function AskReset()
	local course = ns.Course.Active();
	if not course then
		ns.Print(L["no course is installed."]);
		return;
	end
	local shown = false;
	if type(StaticPopupDialogs) == "table" and type(StaticPopup_Show) == "function" then
		pcall(function()
			if not StaticPopupDialogs[RESET_DIALOG] then
				StaticPopupDialogs[RESET_DIALOG] = {
					text = L["Erase your progress in %s on this computer? Questions you have answered right three times will be asked again."],
					button1 = L["Erase"], button2 = L["Cancel"],
					OnAccept = function(_, courseId)
						ns.EraseProgress(courseId);
					end,
					timeout = 0, whileDead = true, hideOnEscape = true, showAlert = true, preferredIndex = 3,
				};
			end
			-- The fourth argument is handed to OnAccept.
			shown = StaticPopup_Show(RESET_DIALOG, course.title, nil, course.id) ~= nil;
		end);
	end
	if not shown then
		ns.Print(L["type /skrongle reset to erase your progress."]);
	end
end

local function Register()
	if type(Settings) ~= "table" then
		error("no Settings", 0);   -- L-ok (caught at login, never shown)
	end
	for i = 1, #NEEDED do
		if type(Settings[NEEDED[i]]) ~= "function" then
			error("no Settings." .. NEEDED[i], 0);   -- L-ok (caught at login, never shown)
		end
	end
	local category, layout = Settings.RegisterVerticalLayoutCategory("Skrongle");   -- L-ok (the addon's name)
	for i = 1, #DEFS do
		local def = DEFS[i];
		if def.kind == "boolean" then
			AddCheckbox(category, def);
		elseif def.kind == "number" then
			AddSlider(category, def);
		else
			AddCourseList(category, def);
		end
		variables[def.key] = Variable(def);
	end
	AddButton(layout, L["Reset progress"], L["Reset"],
		L["Erase your progress in the active course on this computer. Questions you have answered right three times are asked again."],
		AskReset);
	AddButton(layout, L["Instructions on importing courses"], L["Show"],
		L["How to bring a course from skrongle.com into the game."],
		function()
			ns.Guide.Show();
		end);
	Settings.RegisterAddOnCategory(category);
	return category:GetID();
end

function S.Open()
	if ns.InCombat() then
		ns.Print(L["the settings open when you are out of combat."]);
		return false;
	end
	if S.categoryID == nil or type(Settings) ~= "table" or type(Settings.OpenToCategory) ~= "function" then
		ns.Print(L["settings page unavailable, use /skrongle set"]);
		return false;
	end
	if not pcall(Settings.OpenToCategory, S.categoryID) then
		ns.Print(L["settings page unavailable, use /skrongle set"]);
		return false;
	end
	return true;
end

ns.On("PLAYER_LOGIN", function()
	if not ns.db then
		return;
	end
	local ok, id = pcall(Register);
	if ok and id ~= nil then
		S.categoryID = id;
	else
		variables = {};
		ns.Print(L["settings page unavailable, use /skrongle set"]);
	end
end);
