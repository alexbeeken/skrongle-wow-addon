-- Gate.lua: NPC gates. Before an NPC's window can be used, the player answers
-- a round of review questions.
--
-- The questions are review only: they come from the lessons the learner has
-- been taught and from nowhere else. Before the first lesson there is nothing
-- to ask, and a notice with a button to take that lesson is shown instead
-- (see "Nothing to ask" below).
--
--   gate           switch (settings.gates.<name>)   asked when                          window
--   trainer        trainer                          TRAINER_SHOW                        ClassTrainerFrame
--   auction        auction                          AUCTION_HOUSE_SHOW                  AuctionHouseFrame (AuctionFrame)
--   quest          quest                            QUEST_PROGRESS (only when the       QuestFrame
--                                                   quest can be completed),
--                                                   QUEST_COMPLETE
--   flight         flight                           TAXIMAP_OPENED                      TaxiFrame (FlightMapFrame)
--   merchant       merchant                         MERCHANT_SHOW                       MerchantFrame
--   battlemaster   battlemaster                     BATTLEFIELDS_SHOW                   PVEFrame (BattlefieldFrame)
--   bank           bank                             BANKFRAME_OPENED                    BankFrame
--   gossip         other                            GOSSIP_SHOW                         GossipFrame
--   stable         other                            PET_STABLE_SHOW                     StableFrame (PetStableFrame)
--
-- Class trainers and profession trainers share the trainer window, so one
-- switch covers both. Each switch is off until the player turns it on. A gate
-- whose event or window this client does not have asks nothing: a
-- battlemaster that opens no window is simply not gated. Mailboxes are not
-- NPCs and are left alone.
--
-- A ROUND is settings.gateCount questions in a row (1 to 10). With
-- settings.gateCorrect on, only a right answer counts toward the round and a
-- wrong one is followed by another question; with it off every answer counts.
-- When the round is complete the NPC window is free, and no NPC of any kind
-- asks again for settings.gateCooldown minutes (0: every time). The round, not
-- the single question, is what the minutes are counted from.
--
-- One NPC often opens two windows in a row (talk, then the shop; "Continue",
-- then "Complete Quest"). A round passed at an NPC covers that NPC's other
-- windows for a short while, so it is not asked twice.
--
--   ns.Gate.ShouldAsk(key, settings, state, now, blocked) -> boolean   (pure)
--   ns.Gate.Round(settings) -> count, strict                           (pure)
--   ns.Gate.Release()   closes any gate question without an answer; the NPC window stays usable.
--                       Also takes the "no more questions" notice away.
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
--   * Nothing is asked of a dead player or a ghost: the spirit healer and
--     whoever else stands between a corpse and the living are never gated.
--   * Leave (the button, Escape, the controller's B) always closes the
--     question and the NPC window with it.
--   * When there is nothing to ask, or anything here fails, there is no gate.
--   * The marks can only be changed out of combat. One that could not be
--     removed because a fight started is removed when the fight ends, and a
--     watch removes any mark whose question is no longer on screen.
--
-- Nothing to ask. A gate that is switched on and would have asked (not in a
-- fight, not dead, not within the minutes or the cover of a round just
-- passed) may find nothing to ask: no lesson has been taken yet, or every
-- question of the taught lessons has been answered right three times. Then
-- the NPC window is left alone and a small notice appears at the top of the
-- screen, in the frame of the flight offer (ns.Flight.ShowNotice): "You have
-- no more questions left. Complete a new lesson to get more questions.", with
-- a button that starts a lesson on the spot (ns.Lesson.Command) and one to
-- dismiss it. The lesson button reads "Take your first lesson" before any
-- lesson has been taken, and after that what the panel's lesson button reads;
-- when there is no lesson left to take there is only "Close". The notice
-- covers nothing, takes no clicks meant for the NPC window, goes away by
-- itself after 20 seconds and when a fight starts, and is not shown while an
-- exercise is on screen. It is shown at most once in NOTICE_SECONDS. The same
-- sentence goes to chat, once until a question has been asked again. A round
-- that runs out of questions part way ends with the chat line only.
--
-- The NPC windows are never hidden, moved, reparented or written to. Leaving
-- closes them the way their own close button does.

local addonName, ns = ...

local L = ns.L;

local Gate = {};
ns.Gate = Gate;

-- A turn-in is two windows, "Continue" then "Complete Quest". One round
-- covers both: a quest passed this recently is not asked again. The same
-- goes for the windows of one NPC.
local QUEST_PASS_SECONDS = 120;
local NPC_PASS_SECONDS = 120;
local MAX_ROUND = 10;
local RETRY_SECONDS = 0.2;       -- one more look when the window was not up yet
local WATCH_SECONDS = 0.5;       -- between looks for a mark left behind
local NOTICE_SECONDS = 120;      -- between two "no more questions" notices
local HEADER = L["Answer to continue"];

-- Every close call runs inside pcall: a function this client lacks is an
-- error there and nothing more.
-- `switch` is the field of settings.gates that turns the gate on. A window
-- that is still up after `close` is hidden the way the game hides a panel.
local GATES = {
	trainer = {
		key = "trainer", switch = "trainer",
		frames = { "ClassTrainerFrame" },
		close = function() CloseTrainer(); end,
	},
	auction = {
		key = "auction", switch = "auction",
		frames = { "AuctionHouseFrame", "AuctionFrame" },
		close = function() C_AuctionHouse.CloseAuctionHouse(); end,
	},
	quest = {
		key = "quest", switch = "quest",
		frames = { "QuestFrame" },
		close = function() CloseQuest(); end,
	},
	flight = {
		key = "flight", switch = "flight",
		frames = { "TaxiFrame", "FlightMapFrame" },
		close = function() CloseTaxiMap(); end,
	},
	merchant = {
		key = "merchant", switch = "merchant",
		frames = { "MerchantFrame" },
		close = function() CloseMerchant(); end,
	},
	battlemaster = {
		key = "battlemaster", switch = "battlemaster",
		frames = { "PVEFrame", "BattlefieldFrame" },
		close = function() end,
	},
	bank = {
		key = "bank", switch = "bank",
		frames = { "BankFrame" },
		close = function()
			if type(C_Bank) == "table" and type(C_Bank.CloseBankFrame) == "function" then
				C_Bank.CloseBankFrame();
			else
				CloseBankFrame();
			end
		end,
	},
	gossip = {
		key = "gossip", switch = "other",
		frames = { "GossipFrame" },
		close = function() C_GossipInfo.CloseGossip(); end,
	},
	stable = {
		key = "stable", switch = "other",
		frames = { "StableFrame", "PetStableFrame" },
		close = function()
			if type(C_StableInfo) == "table" and type(C_StableInfo.ClosePetStables) == "function" then
				C_StableInfo.ClosePetStables();
			else
				ClosePetStables();
			end
		end,
	},
};

-- This session only; never saved. lastPass is when the last round was
-- completed, at any NPC.
local state = { lastPass = nil, questPass = nil, npcPass = nil };
local asking;                    -- { key, window } while a gate question is on screen
local lastItem;                  -- the previous gate item, so the next one differs
local toldDone = false;          -- the "no more questions left" line was printed since the last question
local lastNotice;                -- when the "no more questions" notice was last shown, or nil
local fighting = false;          -- between PLAYER_REGEN_DISABLED and PLAYER_REGEN_ENABLED
local watching = false;

local Ask, Sweep;

-- Deciding -------------------------------------------------------------------------------

-- True when the gate's switch, the switch over all of them and the addon are on.
local function SwitchedOn(key, settings)
	local gate = key ~= nil and GATES[key] or nil;
	if not gate or type(settings) ~= "table" or not settings.enabled or settings.questions == false then
		return false;
	end
	return type(settings.gates) == "table" and settings.gates[gate.switch] == true;
end

-- `blocked`: a fight, or the player is dead. gateState.lastPass is the time
-- the last round was completed, or nil.
function Gate.ShouldAsk(key, settings, gateState, now, blocked)
	if blocked or not SwitchedOn(key, settings) then
		return false;
	end
	local cooldown = tonumber(settings.gateCooldown) or 0;
	if cooldown > 0 and type(now) == "number" then
		local last = type(gateState) == "table" and gateState.lastPass or nil;
		-- A clock set back mid-session (now < last) asks rather than waits.
		if type(last) == "number" and now >= last and now - last < cooldown * 60 then
			return false;
		end
	end
	return true;
end

-- How many questions make a round, and whether only right answers count.
function Gate.Round(settings)
	if type(settings) ~= "table" then
		return 1, true;
	end
	local count = tonumber(settings.gateCount) or 1;
	if count ~= count then
		count = 1;
	end
	count = math.max(1, math.min(MAX_ROUND, math.floor(count + 0.5)));
	return count, settings.gateCorrect ~= false;
end

-- Also true during an encounter, a challenge-mode dungeon and a PvP match.
local function InFight()
	return fighting or ns.Restricted();
end

-- On a client without secret values nothing is secret.
local function IsSecret(value)
	return issecretvalue ~= nil and issecretvalue(value) == true;
end

-- Dead or a ghost. When the game will not say, the player counts as alive.
local function Dead()
	if type(UnitIsDeadOrGhost) ~= "function" then
		return false;
	end
	local ok, dead = pcall(UnitIsDeadOrGhost, "player");
	return ok and not IsSecret(dead) and dead == true;
end

-- The NPC being talked to, or nil (a mailbox, or the game will not say).
local function NpcGuid()
	if type(UnitGUID) ~= "function" then
		return nil;
	end
	local ok, guid = pcall(UnitGUID, "npc");
	if ok and not IsSecret(guid) and type(guid) == "string" then
		return guid;
	end
	return nil;
end

local function NpcCovered(guid, now)
	local pass = state.npcPass;
	return pass ~= nil and guid ~= nil and pass.guid == guid
		and now - pass.at >= 0 and now - pass.at < NPC_PASS_SECONDS;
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

-- Lets through whatever is being guarded, without an answer, and takes the
-- "no more questions" notice away.
function Gate.Release()
	local was = asking;
	asking = nil;
	if was and ns.Window.IsOpen() and ns.Window.Target() == was.window then
		pcall(ns.Window.Close);
	end
	UnmarkAll();
	if ns.Flight and type(ns.Flight.HideNotice) == "function" then
		pcall(ns.Flight.HideNotice);
	end
end

-- Removes what a question left behind when it went away without telling us
-- (another module took the exercise window, or the gate was switched off).
Sweep = function()
	if asking then
		if not SwitchedOn(asking.key, ns.db and ns.db.settings) then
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

-- There is nothing to ask: no lesson has been taught yet, or every question
-- there is has been answered right often enough to be retired.
local function TellDone()
	if not toldDone then
		toldDone = true;
		ns.Print(L["you have no more questions left. Complete a new lesson to get more questions."]);
	end
end

-- What the notice's lesson button reads, or nil when ns.Lesson.Command would
-- find no lesson to take. In the order Command tries them, and in the words
-- of the panel's lesson button once a lesson has been taken.
local function LessonLabel(courseId)
	local summary = ns.Summary.Course(courseId);
	if not summary then
		return nil;
	end
	if summary.resume then
		return L["Continue lesson"];
	elseif summary.retryLesson then
		return L["Repeat lesson"];
	elseif summary.nextLesson then
		return (tonumber(summary.lessonsSeen) or 0) == 0 and L["Take your first lesson"] or L["Next lesson"];
	end
	return nil;
end

-- The chat line, and the notice with its lesson button. The NPC window is
-- not touched: the lesson opens by itself, beside it.
local function TellNothingToAsk(courseId)
	TellDone();
	local now = ns.Now();
	if lastNotice ~= nil and now >= lastNotice and now - lastNotice < NOTICE_SECONDS then
		return;
	end
	if not (ns.Flight and type(ns.Flight.ShowNotice) == "function") then
		return;
	end
	local ok, label = pcall(LessonLabel, courseId);
	if not ok then
		Report(label);
		label = nil;
	end
	local shown = ns.Flight.ShowNotice({
		title = L["Skrongle"],
		text = L["You have no more questions left. Complete a new lesson to get more questions."],
		button = label,
		action = function()
			ns.Lesson.Command();
		end,
	});
	if shown then
		lastNotice = now;
	end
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
	local right = type(result) == "table" and result.correct == true;
	if right or not ask.strict then
		ask.done = ask.done + 1;
	end
	if ask.done >= ask.need then
		-- The round is complete.
		if asking and asking.window == window then
			asking = nil;
		end
		-- Before the exercise window closes, so the controller cursor comes
		-- back to an NPC window it can use.
		Unmark(window);
		local now = ns.Now();
		state.lastPass = now;
		if gate.key == "quest" and ask.questId ~= nil then
			state.questPass = { id = ask.questId, at = now };
		end
		if ask.guid ~= nil then
			state.npcPass = { guid = ask.guid, at = now };
		end
		return;
	end
	-- The next question of the round, or another one after a wrong answer
	-- that did not count: until the round is complete or the player leaves.
	local item = ns.Picker.Next(ask.course, { allow = ask.allow, avoid = ask.item });
	if not item then
		item = ns.Picker.Next(ask.course, { allow = ask.allow });
	end
	if not item then
		TellDone();
	end
	if not (item and Ask(gate, window, ask, item)) then
		-- Nothing left to ask, or the window refused: no gate.
		if asking and asking.window == window then
			asking = nil;
		end
		Unmark(window);
	end
end

-- ask = { course = id, allow = set of kinds, questId = number or nil, guid = string or nil,
--         need = questions in the round, done = how many count so far, strict = only right answers count,
--         item = the one on screen }
Ask = function(gate, window, ask, item)
	ask.item = item;
	lastItem = item;
	Mark(window);
	asking = { key = gate.key, window = window };
	local ok, opened = pcall(ns.Window.Open, {
		target = window,
		item = item,
		header = HEADER,
		-- One dot a question; a round of one shows none.
		progress = ask.need > 1 and { index = math.min(ask.done + 1, ask.need), total = ask.need } or nil,
		onDone = function(result)
			Safely(Answered, gate, window, ask, result);
		end,
		onLeave = function()
			Safely(Left, gate, window);
		end,
	});
	if ok and opened == true then
		toldDone = false;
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
	if not gate or not Gate.ShouldAsk(key, settings, state, now, InFight() or Dead()) then
		return nil;
	end
	local questId = nil;
	if key == "quest" then
		questId = QuestId();
		if QuestCovered(questId, now) then
			return nil;
		end
	end
	local guid = NpcGuid();
	if NpcCovered(guid, now) then
		return nil;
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
	-- Only from lessons the learner has been taught: a question is a review.
	local item = ns.Picker.Next(course.id, { allow = allow, avoid = lastItem });
	if not item then
		-- The one asked last may be the only one left.
		item = ns.Picker.Next(course.id, { allow = allow });
	end
	if not item then
		-- No lesson taken yet, or every question retired: no gate, a notice.
		TellNothingToAsk(course.id);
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
	local need, strict = Gate.Round(settings);
	Ask(gate, window, { course = course.id, allow = allow, questId = questId, guid = guid,
		need = need, done = 0, strict = strict }, item);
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

ns.On("MERCHANT_SHOW", function()
	GuardSoon("merchant");
end);

ns.On("BATTLEFIELDS_SHOW", function()
	GuardSoon("battlemaster");
end);

ns.On("BANKFRAME_OPENED", function()
	GuardSoon("bank");
end);

ns.On("GOSSIP_SHOW", function()
	GuardSoon("gossip");
end);

ns.On("PET_STABLE_SHOW", function()
	GuardSoon("stable");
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
