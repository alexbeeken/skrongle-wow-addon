-- Gate.lua: NPC gates. Before a trainer, the auction house, a quest turn-in
-- or a flight map can be used, the player answers one review question.
--
--   gate (settings.gates.<key>)   asked when                               window
--   trainer                       TRAINER_SHOW                             ClassTrainerFrame
--   auction                       AUCTION_HOUSE_SHOW                       AuctionHouseFrame (AuctionFrame)
--   quest                         QUEST_PROGRESS (only when the quest      QuestFrame
--                                 can be completed), QUEST_COMPLETE
--   flight                        TAXIMAP_OPENED                           TaxiFrame (FlightMapFrame)
--
-- Each gate is its own switch and all are off until the player turns them on.
-- There is no battlemaster gate: on this client a battlemaster opens no window.
-- Merchants, banks, mail and gossip are left alone on purpose.
--
--   ns.Gate.ShouldAsk(key, settings, state, now, inCombat) -> boolean   (pure)
--   ns.Gate.Release()   closes any gate question without an answer; the NPC window stays usable
--
-- The game opens the NPC window itself and an addon cannot stop that, so the
-- question is laid over it (ns.Window.Open with a target). That blocks the
-- mouse. The controller cursor does not use the mouse: it jumps between a
-- window's buttons and presses them directly. So while the question is up the
-- NPC window is marked "ignored" for controller navigation, through the game's
-- own function for it, and unmarked after.
--
-- A gate must never trap the player:
--   * Nothing is asked in combat. If combat starts mid-question the exercise
--     window closes itself; the NPC window is then left open and usable.
--   * Leave (the button, Escape, the controller's B) always closes the
--     question and the NPC window with it.
--   * When there is nothing to ask, or anything here fails, there is no gate.
--   * The marks can only be changed out of combat. One that could not be
--     removed because a fight started is removed when the fight ends, and a
--     watch removes any mark whose question is no longer on screen.
--
-- The NPC windows are never hidden, moved, reparented or written to. Leaving
-- closes them the way their own close button does.

local addonName, ns = ...

local L = ns.L;

local Gate = {};
ns.Gate = Gate;

-- A turn-in is two windows, "Continue" then "Complete Quest". One answer
-- covers both: a quest passed this recently is not asked again.
local QUEST_PASS_SECONDS = 120;
local RETRY_SECONDS = 0.2;       -- one more look when the window was not up yet
local WATCH_SECONDS = 0.5;       -- between looks for a mark left behind
local HEADER = L["Answer to continue"];

-- Every close call runs inside pcall: a function this client lacks is an
-- error there and nothing more.
local GATES = {
	trainer = {
		key = "trainer",
		frames = { "ClassTrainerFrame" },
		close = function() CloseTrainer(); end,
	},
	auction = {
		key = "auction",
		frames = { "AuctionHouseFrame", "AuctionFrame" },
		close = function() C_AuctionHouse.CloseAuctionHouse(); end,
	},
	quest = {
		key = "quest",
		frames = { "QuestFrame" },
		close = function() CloseQuest(); end,
	},
	flight = {
		key = "flight",
		frames = { "TaxiFrame", "FlightMapFrame" },
		close = function() CloseTaxiMap(); end,
	},
};

-- This session only; never saved.
local state = { lastPass = {}, questPass = nil };
local asking;                    -- { key, window } while a gate question is on screen
local lastItem;                  -- the previous gate item, so the next one differs
local toldEmpty = false;         -- the "no questions yet" line was printed
local fighting = false;          -- between PLAYER_REGEN_DISABLED and PLAYER_REGEN_ENABLED
local watching = false;

local Ask, Sweep;

-- Deciding -------------------------------------------------------------------------------

function Gate.ShouldAsk(key, settings, gateState, now, inCombat)
	if inCombat or key == nil or not GATES[key] then
		return false;
	end
	if type(settings) ~= "table" or not settings.enabled or settings.questions == false then
		return false;
	end
	if type(settings.gates) ~= "table" or not settings.gates[key] then
		return false;
	end
	local cooldown = tonumber(settings.gateCooldown) or 0;
	if cooldown > 0 and type(now) == "number" then
		local passes = type(gateState) == "table" and gateState.lastPass or nil;
		local last = type(passes) == "table" and passes[key] or nil;
		if type(last) == "number" and now - last < cooldown * 60 then
			return false;
		end
	end
	return true;
end

-- Also true during an encounter, a challenge-mode dungeon and a PvP match.
local function InFight()
	return fighting or ns.Restricted();
end

-- On a client without secret values nothing is secret.
local function IsSecret(value)
	return issecretvalue ~= nil and issecretvalue(value) == true;
end

local function QuestId()
	if type(GetQuestID) ~= "function" then
		return nil;
	end
	local ok, id = pcall(GetQuestID);
	if ok and not IsSecret(id) and type(id) == "number" then
		return id;
	end
	return nil;
end

local function QuestCovered(questId, now)
	local pass = state.questPass;
	return pass ~= nil and questId ~= nil and pass.id == questId
		and now - pass.at >= 0 and now - pass.at < QUEST_PASS_SECONDS;
end

-- Controller navigation marks ------------------------------------------------------------

local marked = {};               -- window -> true while it is marked ignored

local function StartWatch()
	if watching or not (asking or next(marked)) then
		return;
	end
	watching = true;
	C_Timer.After(WATCH_SECONDS, function()
		watching = false;
		Sweep();
		StartWatch();
	end);
end

local function Mark(window)
	if marked[window] or type(SmartNavigation_MarkFrameIgnored) ~= "function" or ns.InCombat() then
		return;
	end
	if pcall(SmartNavigation_MarkFrameIgnored, window) then
		marked[window] = true;
		StartWatch();
	end
end

-- The game sets this field itself; reading it back tells whether a clear took.
local function StillIgnored(window)
	local ok, ignored = pcall(function()
		return window.smartNavigationIgnored == true or window.smartNavigationIgnoredDontPropagate == true;
	end);
	return ok and ignored;
end

-- Refused in combat: the mark then stays listed and is removed when the
-- fight ends (PLAYER_REGEN_ENABLED) or by the watch.
local function Unmark(window)
	if not marked[window] then
		return;
	end
	if ns.InCombat() or type(SmartNavigation_ClearIgnoreStatus) ~= "function" then
		StartWatch();
		return;
	end
	pcall(SmartNavigation_ClearIgnoreStatus, window);
	if StillIgnored(window) then
		StartWatch();
		return;
	end
	marked[window] = nil;
end

local function UnmarkAll()
	for window in pairs(marked) do
		Unmark(window);
	end
end

-- Windows --------------------------------------------------------------------------------

local function IsVisible(window)
	local ok, visible = pcall(function() return window:IsVisible(); end);
	return ok and visible == true;
end

local function VisibleWindow(gate)
	for _, name in ipairs(gate.frames) do
		local window = _G[name];
		if type(window) == "table" and type(window.IsVisible) == "function" and IsVisible(window) then
			return window;
		end
	end
	return nil;
end

local function CloseWindow(gate, window)
	if InFight() or not IsVisible(window) then
		return;
	end
	pcall(gate.close);
	if IsVisible(window) and not InFight() then
		pcall(HideUIPanel, window);
	end
end

-- True while our question is the one on screen over `window`.
local function Guarding(window)
	return asking ~= nil and asking.window == window
		and ns.Window.IsOpen() and ns.Window.Target() == window;
end

-- Lets through whatever is being guarded, without an answer.
function Gate.Release()
	local was = asking;
	asking = nil;
	if was and ns.Window.IsOpen() and ns.Window.Target() == was.window then
		pcall(ns.Window.Close);
	end
	UnmarkAll();
end

-- Removes what a question left behind when it went away without telling us
-- (another module took the exercise window, or the gate was switched off).
Sweep = function()
	if asking then
		local settings = ns.db and ns.db.settings;
		local on = type(settings) == "table" and settings.enabled and settings.questions ~= false
			and type(settings.gates) == "table" and settings.gates[asking.key];
		if not on then
			Gate.Release();
		elseif not Guarding(asking.window) then
			asking = nil;
		end
	end
	for window in pairs(marked) do
		if not Guarding(window) then
			Unmark(window);
		end
	end
end;

-- Errors ---------------------------------------------------------------------------------

local function Report(problem)
	local handler = type(geterrorhandler) == "function" and geterrorhandler() or nil;
	if type(handler) == "function" then
		pcall(handler, problem);
	end
end

-- Runs fn. If it fails the gate gets out of the way, and the error still
-- reaches the game's error display.
local function Safely(fn, ...)
	local ok, problem = pcall(fn, ...);
	if not ok then
		pcall(Gate.Release);
		Report(problem);
	end
end

-- Asking ---------------------------------------------------------------------------------

-- The quick kinds that have a renderer. Never flashcard: it is self-graded
-- and would let the player wave a gate through.
local function Allowed()
	local allow = {};
	for kind, on in pairs(ns.Picker.QUICK) do
		if on and ns.Window.HasRenderer(kind) then
			allow[kind] = true;
		end
	end
	return allow;
end

-- The player left: Leave, Escape, the NPC window closed, or combat began.
local function Left(gate, window)
	if asking and asking.window == window then
		asking = nil;
	end
	Unmark(window);
	if InFight() then
		return;
	end
	-- A fight that is just starting may not count as one yet at this moment.
	-- One frame later it does, and then the NPC window is left alone.
	C_Timer.After(0, function()
		Safely(CloseWindow, gate, window);
	end);
end

local function Answered(gate, window, ask, result)
	if type(result) == "table" and result.correct == true then
		if asking and asking.window == window then
			asking = nil;
		end
		-- Before the exercise window closes, so the controller cursor comes
		-- back to an NPC window it can use.
		Unmark(window);
		local now = ns.Now();
		state.lastPass[gate.key] = now;
		if gate.key == "quest" and ask.questId ~= nil then
			state.questPass = { id = ask.questId, at = now };
		end
		return;
	end
	-- Wrong: another question, until one is right or the player leaves.
	local item = ns.Picker.Next(ask.course, { allow = ask.allow, avoid = ask.item, first = true })
		or ns.Picker.Next(ask.course, { allow = ask.allow, first = true });
	if not (item and Ask(gate, window, ask, item)) then
		-- Nothing left to ask, or the window refused: no gate.
		if asking and asking.window == window then
			asking = nil;
		end
		Unmark(window);
	end
end

-- ask = { course = id, allow = set of kinds, questId = number or nil, item = the one on screen }
Ask = function(gate, window, ask, item)
	ask.item = item;
	lastItem = item;
	Mark(window);
	asking = { key = gate.key, window = window };
	local ok, opened = pcall(ns.Window.Open, {
		target = window,
		item = item,
		header = HEADER,
		onDone = function(result)
			Safely(Answered, gate, window, ask, result);
		end,
		onLeave = function()
			Safely(Left, gate, window);
		end,
	});
	if ok and opened == true then
		StartWatch();
		return true;
	end
	asking = nil;
	Unmark(window);
	if not ok then
		pcall(ns.Window.Close);
		Report(opened);
	end
	return false;
end

-- Returns "retry" when the NPC window is not on screen (yet).
local function Guard(key)
	local gate = GATES[key];
	local settings = ns.db and ns.db.settings;
	local now = ns.Now();
	if not gate or not Gate.ShouldAsk(key, settings, state, now, InFight()) then
		return nil;
	end
	local questId = nil;
	if key == "quest" then
		questId = QuestId();
		if QuestCovered(questId, now) then
			return nil;
		end
	end
	local window = VisibleWindow(gate);
	if not window then
		return "retry";
	end
	if Guarding(window) then
		return nil;
	end

	local course = ns.Course.Active();
	if not course then
		return nil;
	end
	local allow = Allowed();
	local item = ns.Picker.Next(course.id, { allow = allow, avoid = lastItem, first = true });
	if not item then
		if not toldEmpty then
			toldEmpty = true;
			ns.Print(L["no questions yet. Type /skrongle lesson to learn your first lesson."]);
		end
		return nil;
	end

	-- The exercise window is busy with something else: that makes way.
	if ns.Window.IsOpen() then
		if asking then
			Gate.Release();
		end
		if ns.Lesson and type(ns.Lesson.IsRunning) == "function" and ns.Lesson.IsRunning() then
			ns.Lesson.Pause();               -- keeps the lesson, to resume later
		end
		if ns.Window.IsOpen() then
			ns.Window.Close();
		end
	end
	Ask(gate, window, { course = course.id, allow = allow, questId = questId }, item);
	return nil;
end

-- The game's own handler for the event opens the window, and it may run after
-- this one, so the check waits a frame.
local function GuardSoon(key)
	C_Timer.After(0, function()
		local ok, outcome = pcall(Guard, key);
		if not ok then
			pcall(Gate.Release);
			Report(outcome);
		elseif outcome == "retry" then
			C_Timer.After(RETRY_SECONDS, function()
				Safely(Guard, key);
			end);
		end
	end);
end

-- Events ---------------------------------------------------------------------------------

ns.On("TRAINER_SHOW", function()
	GuardSoon("trainer");
end);

ns.On("AUCTION_HOUSE_SHOW", function()
	GuardSoon("auction");
end);

-- The "Continue" window also shows for a quest that cannot be finished yet.
-- That one is free: there is nothing to turn in.
ns.On("QUEST_PROGRESS", function()
	if type(IsQuestCompletable) ~= "function" then
		return;
	end
	local ok, completable = pcall(IsQuestCompletable);
	if ok and not IsSecret(completable) and completable then
		GuardSoon("quest");
	end
end);

ns.On("QUEST_COMPLETE", function()
	GuardSoon("quest");
end);

ns.On("TAXIMAP_OPENED", function()
	GuardSoon("flight");
end);

-- The exercise window closes itself when a fight starts (its handler runs
-- before this one) and reopens nothing; here only the marks are tidied.
ns.On("PLAYER_REGEN_DISABLED", function()
	fighting = true;
end);

ns.On("PLAYER_REGEN_ENABLED", function()
	fighting = false;
	Safely(Sweep);
end);
