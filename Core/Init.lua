-- Skrongle: study anything while you play.
--
-- Init.lua is loaded first. It sets up what every other file leans on: the
-- chat print helper, the clock and dice that tests replace, the combat and
-- controller checks, the event bus, and the saved variable (ns.db).
--
-- This is the one Core/ file allowed to touch the game: it wires the real
-- time, math.random and date, and owns the event frame.

local addonName, ns = ...

-- The one public global table. Later files add functions to it.
Skrongle = Skrongle or {};

local PREFIX = "|cff40c8a0Skrongle|r:";
function ns.Print(...)
	print(PREFIX, ...);
end

-- Clock and dice ---------------------------------------------------------------------
-- Always call these through ns at the moment of use (never `local Now = ns.Now`):
-- tests replace them.

ns.Now = function() return time(); end
ns.Random = function(n) return math.random(n); end
ns.DayStart = function(t) local d = date("*t", t); d.hour, d.min, d.sec = 0, 0, 0; return time(d); end

-- Game state ---------------------------------------------------------------------------

local function IsSecret(value)
	return issecretvalue ~= nil and issecretvalue(value) == true;
end

-- True when the client says the restriction of that name (a key of
-- Enum.AddOnRestrictionType) is in force. False when it cannot say.
local function RestrictionActive(name)
	local check = C_RestrictedActions and C_RestrictedActions.IsAddOnRestrictionActive;
	local kinds = Enum and Enum.AddOnRestrictionType;
	if type(check) ~= "function" or type(kinds) ~= "table" or kinds[name] == nil then
		return false;
	end
	local ok, active = pcall(check, kinds[name]);
	return ok and not IsSecret(active) and active == true;
end

-- True while protected frames are locked: the game refuses some calls then
-- (SetPropagateKeyboardInput, the controller focus calls, opening the settings).
-- Either sign of a fight counts; the two are not promised to change together.
function ns.InCombat()
	if InCombatLockdown() then
		return true;
	end
	return RestrictionActive("Combat");
end

-- The restrictions under which Skrongle shows nothing new: no question, no
-- gate, no flight offer (spec #31, section 2).
local QUIET_RESTRICTIONS = { "Combat", "Encounter", "ChallengeMode", "PvPMatch" };

-- True in combat, during an instance encounter, in an unfinished challenge-mode
-- dungeon and in an unfinished PvP match.
function ns.Restricted()
	if ns.InCombat() then
		return true;
	end
	for i = 1, #QUIET_RESTRICTIONS do
		if RestrictionActive(QUIET_RESTRICTIONS[i]) then
			return true;
		end
	end
	return false;
end

-- For the payload of ADDON_RESTRICTION_STATE_CHANGED: true when one of the
-- quiet restrictions is starting. (During that event IsAddOnRestrictionActive
-- still answers false, so the payload is all there is to go by.)
function ns.RestrictionStarts(kind, state)
	local kinds = Enum and Enum.AddOnRestrictionType;
	if type(kinds) ~= "table" or IsSecret(kind) or IsSecret(state) or type(kind) ~= "number" then
		return false;
	end
	local states = Enum.AddOnRestrictionState;
	local inactive = type(states) == "table" and states.Inactive or 0;
	if state == inactive then
		return false;
	end
	for i = 1, #QUIET_RESTRICTIONS do
		if kinds[QUIET_RESTRICTIONS[i]] == kind then
			return true;
		end
	end
	return false;
end

function ns.IsGamepadMode()
	if type(InputUtil) ~= "table" or type(InputUtil.IsGamepadUIEnabled) ~= "function" then
		return false;
	end
	local ok, enabled = pcall(InputUtil.IsGamepadUIEnabled);
	return ok and enabled == true;
end

-- Event bus ----------------------------------------------------------------------------

-- Timings for "/skrongle debug", in milliseconds. Nothing here is saved.
--   loadMs[courseId]   registering the course and its lessons (Core/Course.lua)
--   prepareMaxMs       the slowest single lesson clean-up so far (Core/Course.lua)
--   loginMs            every PLAYER_LOGIN handler together (rebuild, journal replay, settings page)
ns.Debug = { loadMs = {}, prepareMaxMs = 0, loginMs = nil };

-- A millisecond stopwatch reading, or nil on a client without one.
function ns.Stopwatch()
	if type(debugprofilestop) ~= "function" then
		return nil;
	end
	local ok, value = pcall(debugprofilestop);
	if ok and type(value) == "number" then
		return value;
	end
	return nil;
end

local eventFrame = CreateFrame("Frame");
local handlers = {};

-- Every handler of the event runs, also after one of them has failed: an
-- error in one module must not keep the others from seeing a login or the
-- end of a fight. The error is not hidden. It goes to the game's error
-- display; where there is none (the tests) the first one is raised again
-- after the last handler.
local function Dispatch(list, ...)
	local firstProblem;
	for i = 1, #list do
		local ok, problem = pcall(list[i], ...);
		if not ok then
			local handler = type(geterrorhandler) == "function" and geterrorhandler() or nil;
			if type(handler) == "function" then
				pcall(handler, problem);
			elseif firstProblem == nil then
				firstProblem = problem;
			end
		end
	end
	if firstProblem ~= nil then
		error(firstProblem, 0);
	end
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
	local list = handlers[event];
	if not list then
		return;
	end
	if event ~= "PLAYER_LOGIN" then
		Dispatch(list, ...);
		return;
	end
	local started = ns.Stopwatch();
	local ok, problem = pcall(Dispatch, list, ...);
	local stopped = ns.Stopwatch();
	if started and stopped then
		ns.Debug.loginMs = stopped - started;
	end
	if not ok then
		error(problem, 0);
	end
end);

-- Registers fn for event. Unknown events are skipped, so one missing event
-- can't break the addon.
function ns.On(event, fn)
	if not handlers[event] then
		if not pcall(eventFrame.RegisterEvent, eventFrame, event) then
			return false;
		end
		handlers[event] = {};
	end
	table.insert(handlers[event], fn);
	return true;
end

-- Saved variable -----------------------------------------------------------------------
-- SkrongleDB is account-wide. Every other file reads and writes it through
-- ns.db, never through the global.

local CURRENT_SCHEMA = 1;

local DEFAULTS = {
	schema = 1,
	settings = {
		enabled = true, activeCourse = "demo", pace = "casual",
		gates = { trainer = false, auction = false, quest = false, flight = false,
			merchant = false, battlemaster = false, bank = false, other = false },
		gateCooldown = 0,            -- minutes between rounds at NPCs; 0 asks every time
		gateCount = 1,               -- questions in a round
		gateCorrect = true,          -- only a right answer counts toward the round
		plates = true, platesInInstances = false, plateMax = 8,
		flightOffers = true, textScale = 1.0, setupDone = false,
		questions = true,            -- the switch over all the gates (UI/Status.lua)
		badge = true, badgeAngle = 215,
	},
	seq = 0, journal = {}, courses = {}, flights = {},
	imports = {},   -- courses pasted in from skrongle.com exports (Core/Import.lua)
};

-- ns.Migrations[n] upgrades a saved table from schema n to n + 1.
ns.Migrations = {};

-- Copies every key of defaults that target lacks, recursing into tables.
local function FillDefaults(target, defaults)
	for key, value in pairs(defaults) do
		if type(value) == "table" then
			if type(target[key]) ~= "table" then target[key] = {}; end
			FillDefaults(target[key], value);
		elseif target[key] == nil then
			target[key] = value;
		end
	end
end

local function NewInstallId()
	local parts = {};
	for i = 1, 16 do
		parts[i] = ("%x"):format(ns.Random(16) - 1);
	end
	return table.concat(parts);
end

local function Migrate(db)
	if type(db.schema) ~= "number" then
		db.schema = nil;
	end
	if (db.schema or 1) > CURRENT_SCHEMA then
		-- Locale/enUS.lua loads after this file; ns.L is there by the time this runs.
		ns.Print(ns.L["Your saved data comes from a newer version of Skrongle. Update the addon."]);
		return;
	end
	while (db.schema or 1) < CURRENT_SCHEMA do
		ns.Migrations[db.schema or 1](db);
		db.schema = (db.schema or 1) + 1;
	end
end

-- 0.9.0-beta1 knew four kinds of NPC. A player who had all four switched on
-- asked for questions everywhere there were any, so the kinds added since
-- start switched on too. Runs once: afterwards the new switches exist.
local OLD_GATES = { "trainer", "auction", "quest", "flight" };
local NEW_GATES = { "merchant", "battlemaster", "bank", "other" };

local function CarryGates(db)
	local gates = type(db.settings) == "table" and db.settings.gates or nil;
	if type(gates) ~= "table" then
		return;
	end
	for i = 1, #NEW_GATES do
		if gates[NEW_GATES[i]] ~= nil then
			return;
		end
	end
	for i = 1, #OLD_GATES do
		if gates[OLD_GATES[i]] ~= true then
			return;
		end
	end
	for i = 1, #NEW_GATES do
		gates[NEW_GATES[i]] = true;
	end
end

ns.On("ADDON_LOADED", function(name)
	if name ~= addonName then
		return;
	end
	if type(SkrongleDB) ~= "table" then SkrongleDB = {}; end
	Migrate(SkrongleDB);
	CarryGates(SkrongleDB);
	FillDefaults(SkrongleDB, DEFAULTS);
	if type(SkrongleDB.installId) ~= "string" then
		SkrongleDB.installId = NewInstallId();
	end
	ns.db = SkrongleDB;
end);
