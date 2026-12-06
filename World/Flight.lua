-- Flight.lua: lessons on flight paths.
--
-- When the player takes a flight path, a small offer appears at the top of
-- the screen: continue the paused lesson, learn the next new lesson, or review
-- what has been learned. The lesson runs in the exercise window (UI/Lesson.lua)
-- during the flight and is paused on landing, to be offered again on the next
-- flight. The game cannot say how long a flight takes, so every flight is
-- timed and the time is kept per route in ns.db.flights.
--
--   ns.Flight.RecordDuration(flights, route, seconds)     pure
--   ns.Flight.DurationText(flights, route) -> string|nil  pure
--   ns.Flight.IsFlying() -> boolean
--   ns.Flight.ShowOffer() -> boolean                      "/skrongle flight": the offer, on the ground too
--   ns.Flight.HideOffer()                                 takes a flight offer off the screen
--   ns.Flight.ShowNotice(notice) -> boolean               a notice in the same frame (World/Gate.lua)
--   ns.Flight.HideNotice()                                takes a notice off the screen
--
-- Settings read: ns.db.settings.enabled and ns.db.settings.flightOffers.
--
-- How a flight is noticed. Both flight maps of this client (TaxiFrame and
-- FlightMapFrame) start a flight by calling the global TakeTaxiNode(slot).
-- That function is post-hooked (hooksecurefunc; nothing of the game's is
-- replaced), and then UnitOnTaxi("player") is polled: true means take-off,
-- false again means landing. The taxi functions are not in the client's
-- generated API documentation, so every call to them is inside pcall and a
-- failure only means "route unknown": the lesson is still offered, the flight
-- is just not timed.
--
-- The offer is a frame of our own. Nothing is written onto it; its state is
-- in the locals below.
--
-- The same frame shows a NOTICE for another module: a title, a line, and one
-- or two buttons. The NPC gates use it to say that there is nothing left to
-- ask and to offer a lesson. A notice is not a flight offer: it does not
-- depend on the flightOffers setting, and it follows the same rules otherwise
-- (never in combat, never over an open exercise, gone after 20 seconds). One
-- thing is on screen at a time; the later one replaces the earlier.

local addonName, ns = ...

local L = ns.L;

local Flight = {};
ns.Flight = Flight;

local MIN_SECONDS, MAX_SECONDS = 5, 1800;      -- flights outside this are not remembered
local WATCH_INTERVAL, WATCH_TICKS = 0.5, 20;   -- waiting for take-off: 10 seconds
local LANDING_INTERVAL = 1;
local OFFER_SECONDS = 20;                      -- the offer goes away by itself
local NAME_BYTES = 80;                         -- longest node name kept
local SUMMARY_BYTES = 60;
local REVIEW_ITEMS = 10;
local WIDTH, HEIGHT = 340, 112;   -- the dialog border takes about 11 px on every side
local BUTTON_WIDTH, BUTTON_HEIGHT = 130, 22;
local BUTTON_GAP = 12;
local NOTICE_BUTTON_WIDTH = 170;  -- a notice's button says more: "Take your first lesson"

-- Durations (pure) ---------------------------------------------------------------------

-- Remembers how long `route` took: the first time as measured, later the
-- mean of what was known and the new time.
function Flight.RecordDuration(flights, route, seconds)
	if type(flights) ~= "table" or type(route) ~= "string" or route == "" or type(seconds) ~= "number" then
		return;
	end
	if seconds ~= seconds or seconds < MIN_SECONDS or seconds > MAX_SECONDS then
		return;
	end
	local known = flights[route];
	if type(known) == "number" and known == known then
		flights[route] = math.floor((known + seconds) / 2 + 0.5);
	else
		flights[route] = math.floor(seconds + 0.5);
	end
end

-- "about 3 minutes", or nil for a route never flown.
function Flight.DurationText(flights, route)
	local seconds = type(flights) == "table" and route ~= nil and flights[route] or nil;
	if type(seconds) ~= "number" or seconds ~= seconds or seconds <= 0 then
		return nil;
	end
	if seconds < 90 then
		return L["about 1 minute"];
	end
	return (L["about %d minutes"]):format(math.floor(seconds / 60 + 0.5));
end

-- The game -----------------------------------------------------------------------------

local function IsSecret(value)
	return issecretvalue ~= nil and issecretvalue(value) == true;
end

function Flight.IsFlying()
	if type(UnitOnTaxi) ~= "function" then
		return false;
	end
	local ok, onTaxi = pcall(UnitOnTaxi, "player");
	if not ok or IsSecret(onTaxi) then
		return false;
	end
	return onTaxi and true or false;
end

-- A node name from the game as a safe, plain string, or nil.
local function NodeName(value)
	if IsSecret(value) or type(value) ~= "string" then
		return nil;
	end
	local name = ns.Text.Trim(ns.Text.Sanitize(value, NAME_BYTES));
	if name == "" then
		return nil;
	end
	return name;
end

-- Calls a global taxi function that may not exist. Returns its first result,
-- or nil when it is missing, fails or returns a secret.
local function Taxi(fn, ...)
	if type(fn) ~= "function" then
		return nil;
	end
	local ok, value = pcall(fn, ...);
	if not ok or IsSecret(value) then
		return nil;
	end
	return value;
end

-- Origin and destination names from the functions the old taxi map uses.
local function NamesFromSlots(index)
	local to = NodeName(Taxi(TaxiNodeName, index));
	local from;
	local count = Taxi(NumTaxiNodes);
	if type(count) == "number" then
		for i = 1, math.min(count, 500) do
			if Taxi(TaxiNodeGetType, i) == "CURRENT" then
				from = NodeName(Taxi(TaxiNodeName, i));
				break;
			end
		end
	end
	return from, to;
end

-- The same from the list the newer flight map draws its pins from.
local function NamesFromMap(index)
	if type(C_TaxiMap) ~= "table" then
		return nil, nil;
	end
	local mapID = Taxi(GetTaxiMapID);
	local nodes = type(mapID) == "number" and Taxi(C_TaxiMap.GetAllTaxiNodes, mapID) or nil;
	if type(nodes) ~= "table" then
		return nil, nil;
	end
	local current = type(Enum) == "table" and type(Enum.FlightPathState) == "table" and Enum.FlightPathState.Current or 0;
	local from, to;
	for i = 1, #nodes do
		local node = nodes[i];
		if type(node) == "table" and not IsSecret(node.state) and not IsSecret(node.slotIndex) then
			if node.state == current then
				from = from or NodeName(node.name);
			end
			if node.slotIndex == index then
				to = to or NodeName(node.name);
			end
		end
	end
	return from, to;
end

-- "From>To" while a flight map is open, or nil when either name is unknown.
-- Never raises.
local function RouteTo(index)
	local ok, from, to = pcall(NamesFromSlots, index);
	if not ok then
		from, to = nil, nil;
	end
	if not (from and to) then
		local okMap, mapFrom, mapTo = pcall(NamesFromMap, index);
		if okMap then
			from, to = from or mapFrom, to or mapTo;
		end
	end
	if from and to then
		return from .. ">" .. to;
	end
	return nil;
end

local function Settings()
	local settings = ns.db and ns.db.settings;
	return type(settings) == "table" and settings or nil;
end

local function Whole(number)
	return math.floor((tonumber(number) or 0) + 0.0001);
end

-- Flight state -------------------------------------------------------------------------

local hooked = false;
local watchTicker;               -- waiting for take-off after a node was clicked
local landingTicker;             -- in the air, waiting for the landing
local flying = false;            -- between OnTakeoff and OnLanding
local flightRoute;               -- the route of the flight in the air, or nil

local function Cancel(ticker)
	if ticker then
		pcall(ticker.Cancel, ticker);
	end
end

-- Returns a ticker or nil when the client has none.
local function Ticker(seconds, fn, iterations)
	if type(C_Timer) ~= "table" or type(C_Timer.NewTicker) ~= "function" then
		return nil;
	end
	local ok, ticker = pcall(C_Timer.NewTicker, seconds, fn, iterations);
	return ok and ticker or nil;
end

-- The offer ----------------------------------------------------------------------------

local frame, line1, line2, startButton, closeButton;
local offer;                     -- what is on screen while the frame is up: { action = fn, notice = true or nil }
local offerToken = 0;            -- makes the 20 second timer of an older offer harmless
local focusHeld = false;         -- the controller focus manager knows about the frame

-- Controller focus, as in UI/Window.lua: asked for the way the game's own
-- popups do. The calls are refused in combat, so a hide that happens in
-- combat is finished when combat ends.
local function FocusManager()
	local manager = type(GamepadMode) == "table" and GamepadMode.FrameControlsManager;
	if type(manager) == "table" and type(manager.HandlePopupShown) == "function"
		and type(manager.HandlePopupHide) == "function" then
		return manager;
	end
	return nil;
end

local function TakeFocus()
	local manager = FocusManager();
	if not (manager and not focusHeld and ns.IsGamepadMode() and not ns.InCombat()) then
		return;
	end
	focusHeld = pcall(manager.HandlePopupShown, manager, frame);
	local cursor = SmartNavigation;
	if focusHeld and type(cursor) == "table" and type(cursor.RefreshButtonGroups) == "function"
		and type(cursor.SetTargetButtonForFrame) == "function" then
		pcall(cursor.RefreshButtonGroups, cursor, frame);
		pcall(cursor.SetTargetButtonForFrame, cursor, frame, startButton:IsShown() and startButton or closeButton);
	end
end

local function GiveUpFocus()
	local manager = FocusManager();
	if focusHeld and not ns.InCombat() then
		if manager then
			pcall(manager.HandlePopupHide, manager, frame);
		end
		focusHeld = false;
	end
end

local function HideOffer()
	offer = nil;
	offerToken = offerToken + 1;
	if frame then
		frame:Hide();
		GiveUpFocus();
	end
end

local function BuildFrame()
	frame = CreateFrame("Frame", "SkrongleFlightOffer", UIParent);
	frame:SetSize(WIDTH, HEIGHT);
	frame:SetPoint("TOP", UIParent, "TOP", 0, -140);
	frame:SetFrameStrata("MEDIUM");
	frame:EnableMouse(true);         -- clicks on the panel do not fall through to the world
	frame:Hide();
	ns.Theme.Panel(frame, "dialog");

	line1 = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal");
	line1:SetPoint("TOP", frame, "TOP", 0, -18);
	line1:SetWidth(WIDTH - 40);
	line1:SetWordWrap(false);
	line1:SetMaxLines(1);
	line1:SetJustifyH("CENTER");
	line1:SetTextColor(ns.Theme.Color("gold"));

	line2 = ns.Theme.Label(frame, "GameFontHighlightSmall", WIDTH - 40);
	line2:SetPoint("TOP", frame, "TOP", 0, -36);
	line2:SetMaxLines(2);
	line2:SetTextColor(ns.Theme.Color("muted"));

	-- The buttons are placed by Layout, every time the frame is shown.
	startButton = ns.Theme.Button(frame, "SkrongleFlightOfferStartButton", BUTTON_WIDTH, BUTTON_HEIGHT);
	startButton:SetScript("OnClick", function()
		local action = offer and offer.action;
		HideOffer();
		if action and not ns.Restricted() then
			action();
		end
	end);

	-- The controller's B button presses a button with "CloseButton" in its name.
	closeButton = ns.Theme.Button(frame, "SkrongleFlightOfferCloseButton", BUTTON_WIDTH, BUTTON_HEIGHT);
	closeButton:SetScript("OnClick", HideOffer);
end

-- The two buttons side by side in the middle of the frame, or the close
-- button alone when nothing is offered. A wider start button takes its room
-- from the close button.
local function Layout(chosen)
	local closeWidth = BUTTON_WIDTH;
	closeButton:ClearAllPoints();
	if chosen.button then
		local startWidth = chosen.buttonWidth or BUTTON_WIDTH;
		closeWidth = math.min(BUTTON_WIDTH, WIDTH - 40 - BUTTON_GAP - startWidth);
		local left = -(startWidth + BUTTON_GAP + closeWidth) / 2;
		startButton:SetWidth(startWidth);
		startButton:ClearAllPoints();
		startButton:SetPoint("BOTTOMLEFT", frame, "BOTTOM", left, 18);
		startButton:SetText(chosen.button);
		startButton:Show();
		closeButton:SetPoint("BOTTOMLEFT", frame, "BOTTOM", left + startWidth + BUTTON_GAP, 18);
	else
		startButton:Hide();
		closeButton:SetPoint("BOTTOM", frame, "BOTTOM", 0, 18);
	end
	closeButton:SetWidth(closeWidth);
	closeButton:SetText(chosen.close or L["Not now"]);
end

-- A review round ------------------------------------------------------------------------

-- Up to ten items from the picker, one after another. Nothing is stored: a
-- round that is left is over. A round begun in the air ends with the question
-- that is on screen at landing.
local function StartReview(courseId)
	local inFlight = flying;
	local count, previous = 0, nil;
	local function Step()
		if count >= REVIEW_ITEMS or ns.Restricted() or (inFlight and not flying) then
			return false;
		end
		local item = ns.Picker.Next(courseId, { avoid = previous });
		if not item then
			return false;
		end
		count = count + 1;
		previous = item;
		return ns.Window.Open({
			item = item,
			header = L["Review"],
			progress = { index = count, total = REVIEW_ITEMS },
			onDone = function() Step(); end,      -- opens the next item; if it does not, the window closes
			onLeave = function() end,
		});
	end
	return Step();
end

-- What to offer --------------------------------------------------------------------------

local function Join(first, second)
	if first and first ~= "" and second then
		return first .. " · " .. second;
	end
	return (first ~= "" and first) or second or "";
end

-- Returns { line1, line2, button, action } or nil when there is nothing to offer.
local function Choose(route)
	local course = ns.db and ns.Course.Active() or nil;
	if not course then
		return nil;
	end
	local id = course.id;
	local duration = Flight.DurationText(ns.db.flights, route);
	local flightIs = duration and (L["flight is %s"]):format(duration) or nil;

	local paused = ns.Lesson.HasPaused(id);
	if paused then
		return {
			line1 = (L["Continue: %s"]):format(type(paused.title) == "string" and paused.title or ""),
			line2 = Join((L["Step %d of %d"]):format(Whole(paused.index), #paused.steps), flightIs),
			button = L["Continue"],
			action = function() ns.Lesson.Resume(id); end,
		};
	end

	local lesson = ns.Picker.NextNewLesson(id);
	if lesson then
		-- Course text is safe already; it is only shortened to one line here.
		local summary = type(lesson.summary) == "string" and lesson.summary or "";
		summary = ns.Text.Trim((summary:gsub("%s+", " ")));
		if #summary > SUMMARY_BYTES then
			-- A sanitised pipe is two characters; a cut must not leave one half.
			local cut = ns.Text.Truncate(summary, SUMMARY_BYTES);
			local pipes = #cut:match("|*$");
			if pipes % 2 == 1 then
				cut = cut:sub(1, -2);
			end
			summary = cut .. "...";
		end
		local lessonId = lesson.id;
		return {
			line1 = (L["Learn on the way: %s"]):format(lesson.title or ""),
			line2 = Join(summary, flightIs),
			button = L["Start"],
			action = function() ns.Lesson.Start(id, lessonId); end,
		};
	end

	if ns.Picker.Next(id) then
		local due = #ns.Progress.DueWords(id, ns.Now());
		local detail = L["Practise what you have learned"];
		if due == 1 then
			detail = L["1 word due"];
		elseif due > 1 then
			detail = (L["%d words due"]):format(due);
		end
		return {
			line1 = L["Review on the way"],
			line2 = detail,
			button = L["Start"],
			action = function() StartReview(id); end,
		};
	end
	return nil;
end

-- Puts `chosen` ({ line1, line2, button, action } and, for a notice, close,
-- buttonWidth and notice) on screen in place of whatever was there. False in
-- combat (and the other restrictions of ns.Restricted) and while an exercise
-- is on screen.
local function Present(chosen)
	if ns.Restricted() or not ns.db or ns.Window.IsOpen() then
		return false;
	end
	if not frame then
		BuildFrame();
	end
	offer = chosen;
	offerToken = offerToken + 1;
	local token = offerToken;
	-- The player's text size; the offer is small enough to fit at the largest.
	frame:SetScale(ns.Theme.TextScale());
	line1:SetText(chosen.line1);
	line2:SetText(chosen.line2);
	Layout(chosen);
	frame:Show();
	TakeFocus();
	C_Timer.After(OFFER_SECONDS, function()
		if offerToken == token then
			HideOffer();
		end
	end);
	return true;
end

-- Shows the offer for `route` (nil: route unknown). False when it may not be
-- shown (see Present) or when there is nothing to offer.
local function Show(route)
	if ns.Restricted() or not ns.db or ns.Window.IsOpen() then
		return false;
	end
	local ok, chosen = pcall(Choose, route);
	if not ok or not chosen then
		return false;
	end
	return Present(chosen);
end

-- "/skrongle flight": the offer as it would appear on a flight, wherever the
-- player is. Ignores the flightOffers setting; never shown in combat.
function Flight.ShowOffer()
	if ns.Restricted() then
		ns.Print(L["not during combat."]);
		return false;
	end
	if not Show(flightRoute) then
		if ns.Window.IsOpen() then
			ns.Print(L["close the exercise that is open first."]);
		else
			ns.Print(L["there is nothing to offer: no course, or nothing has been learned yet."]);
		end
		return false;
	end
	return true;
end

-- Takes a flight offer that is on screen away: the setting it depends on was
-- switched off (UI/Settings.lua). Does nothing when none is up; a notice stays.
function Flight.HideOffer()
	if offer and not offer.notice then
		HideOffer();
	end
end

-- A notice from another module, in the offer's frame:
--   notice = { title = string, text = string (two lines at most),
--              button = string or nil, action = function or nil }
-- With a button, pressing it takes the notice away and runs `action` (not in
-- combat), and the other button says "Not now". Without one there is only
-- "Close". Returns false, and shows nothing, in combat (ns.Restricted) and
-- while an exercise is on screen. A notice is not a window to answer: it
-- covers nothing, and goes away by itself like the offer.
function Flight.ShowNotice(notice)
	if type(notice) ~= "table" or type(notice.text) ~= "string" then
		return false;
	end
	local hasButton = type(notice.button) == "string" and type(notice.action) == "function";
	return Present({
		notice = true,
		line1 = type(notice.title) == "string" and notice.title or "",
		line2 = notice.text,
		button = hasButton and notice.button or nil,
		buttonWidth = NOTICE_BUTTON_WIDTH,
		action = hasButton and notice.action or nil,
		close = (not hasButton) and L["Close"] or nil,
	});
end

-- Does nothing when no notice is up; a flight offer stays.
function Flight.HideNotice()
	if offer and offer.notice then
		HideOffer();
	end
end

-- An offer on screen follows a change of the text size at once.
ns.Theme.OnScale(function()
	if frame and frame:IsShown() then
		frame:SetScale(ns.Theme.TextScale());
	end
end);

-- Take-off and landing -----------------------------------------------------------------

local function OnLanding(route, seconds)
	flying = false;
	flightRoute = nil;
	if ns.db then
		Flight.RecordDuration(ns.db.flights, route, seconds);
	end
	HideOffer();
	if not ns.Lesson.IsRunning() then
		return;
	end
	ns.Lesson.Pause();
	-- Pause may have ended the lesson (the last step was already answered);
	-- then the lesson has said so itself and nothing is paused.
	local course = ns.Course.Active();
	local paused = course and ns.Lesson.HasPaused(course.id) or nil;
	if paused then
		ns.Print((L["landed. Your lesson is paused at step %d of %d. It will be offered on your next flight, or type /skrongle lesson."])
			:format(Whole(paused.index), #paused.steps));
	end
end

local function OnTakeoff(route)
	if flying then
		return;
	end
	flying = true;
	flightRoute = route;
	local takeoff = GetTime();
	Cancel(landingTicker);
	landingTicker = Ticker(LANDING_INTERVAL, function()
		if Flight.IsFlying() then
			return;
		end
		Cancel(landingTicker);
		landingTicker = nil;
		OnLanding(route, GetTime() - takeoff);
	end);
	if not landingTicker then
		-- Without a ticker the landing would never be seen.
		flying, flightRoute = false, nil;
		return;
	end
	local settings = Settings();
	if settings and settings.enabled and settings.flightOffers and not ns.Restricted() then
		Show(route);
	end
end

-- Runs after the game's TakeTaxiNode. The flight may still be refused (not
-- enough money), so nothing happens until the player is seen on a taxi.
local function OnTakeNode(index)
	if flying then
		return;
	end
	local route = RouteTo(index);
	Cancel(watchTicker);
	local ticks = 0;
	watchTicker = Ticker(WATCH_INTERVAL, function()
		ticks = ticks + 1;
		if Flight.IsFlying() then
			Cancel(watchTicker);
			watchTicker = nil;
			OnTakeoff(route);
		elseif ticks >= WATCH_TICKS then
			Cancel(watchTicker);
			watchTicker = nil;
		end
	end, WATCH_TICKS);
end

-- Events -------------------------------------------------------------------------------

ns.On("PLAYER_LOGIN", function()
	if not hooked and type(TakeTaxiNode) == "function" and type(hooksecurefunc) == "function" then
		hooked = pcall(hooksecurefunc, "TakeTaxiNode", function(index)
			pcall(OnTakeNode, index);
		end);
	end
end);

-- A /reload or login in mid-air: the route is not known, so the flight is
-- not timed, but the lesson is still offered and paused on landing.
ns.On("PLAYER_ENTERING_WORLD", function()
	if not flying and Flight.IsFlying() then
		OnTakeoff(nil);
	end
end);

-- No offer in combat. The frame is ours and may be hidden; the controller
-- focus is handed back when combat ends.
ns.On("PLAYER_REGEN_DISABLED", function()
	if offer then
		HideOffer();
	end
end);

-- Nor when an encounter, a challenge-mode dungeon or a PvP match begins.
ns.On("ADDON_RESTRICTION_STATE_CHANGED", function(kind, state)
	if offer and ns.RestrictionStarts(kind, state) then
		HideOffer();
	end
end);

ns.On("PLAYER_REGEN_ENABLED", function()
	if frame and not offer then
		GiveUpFocus();
	end
end);
