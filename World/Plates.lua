-- Plates.lua: a vocabulary term under each enemy's nameplate.
--
-- Every enemy nameplate gets one of the learner's words under it. While that
-- enemy is the target, the label also shows what the word means. This is
-- passive exposure: nothing is asked, graded or journalled, and nothing is
-- shown on corpses (the label goes when the nameplate goes).
--
-- This file runs in combat, on a client that hides unit data from addons
-- ("secret values"). The rules it keeps:
--   * Everything is keyed by unit token ("nameplate3"). A unit's name is never
--     read. Its GUID is used only when the client says it is readable.
--   * Every value that comes back from a Unit* call or off a nameplate is
--     checked with issecretvalue before it is compared, indexed or tested.
--   * Only frames this file created are changed. A label is parented and
--     anchored to the base nameplate; the game's own unit frame on the plate
--     is never read or written.
--   * No per-frame work: everything happens on events.
--
--   ns.Plates.Refresh()            drops every label and labels the plates on screen again
--   ns.Plates.Count() -> inUse, made

local addonName, ns = ...

local Plates = {};
ns.Plates = Plates;

local ACCENT = "|cffffd100";     -- the theme's accent colour (the game's gold), for the meaning
local WORD_BYTES = 60;           -- longest term or meaning shown, in bytes
local REBUILD_SECONDS = 300;     -- the word list is rebuilt at most this often
local GUID_CAP = 200;            -- remembered enemies; the memory is emptied when full
local MAX_TOKENS = 40;           -- nameplate1 .. nameplate40, swept on a rebuild
local DEFAULT_MAX = 8;

-- True: a label is a child of its nameplate, so it scales and hides with it.
-- If the game reports "action blocked" for Skrongle in combat, set this to
-- false: labels then stay children of UIParent and are only anchored to the
-- plate. It also turns itself off if the client refuses the parenting.
local parentToPlate = true;

local function IsSecret(value)
	return issecretvalue ~= nil and issecretvalue(value) == true;
end

-- A unit token the client handed us, as a plain string, or nil.
local function Token(unit)
	if IsSecret(unit) or type(unit) ~= "string" then
		return nil;
	end
	return unit;
end

local function Settings()
	local db = ns.db;
	local settings = type(db) == "table" and db.settings or nil;
	if type(settings) ~= "table" then
		return nil;
	end
	return settings;
end

-- Choosing words -------------------------------------------------------------------------

local words, cursor, builtAt = {}, 0, 0;

-- The next word of the list, going round, so neighbouring enemies differ.
local function NextWord()
	local now = ns.Now();
	if #words == 0 or now - builtAt > REBUILD_SECONDS then
		local course = ns.Course.Active();
		words = course and ns.Picker.PlateWords(course.id, now) or {};
		cursor, builtAt = 0, now;
	end
	if #words == 0 then
		return nil;
	end
	cursor = cursor % #words + 1;
	return words[cursor];
end

-- Label text -----------------------------------------------------------------------------

-- Course text is already sanitised (pipes doubled). Cut it without leaving
-- half of a doubled pipe at the end.
local function Short(s)
	local t = ns.Text.Truncate(s, WORD_BYTES);
	local pipes = #t:match("|*$");
	if pipes % 2 == 1 then
		t = t:sub(1, -2);
	end
	return t;
end

local function IsTarget(unit)
	local ok, same = pcall(UnitIsUnit, unit, "target");
	return ok and not IsSecret(same) and same == true;
end

local function LabelText(word, targeted)
	local term = Short(word.term);
	if not targeted or type(word.meaning) ~= "string" or word.meaning == "" then
		return term;
	end
	return term .. "  =  " .. ACCENT .. Short(word.meaning) .. "|r";
end

local function TextScale()
	local settings = Settings();
	local scale = settings and settings.textScale;
	if type(scale) ~= "number" or scale ~= scale then
		return 1;
	end
	return math.max(0.8, math.min(1.6, scale));
end

-- Labels ---------------------------------------------------------------------------------

local byUnit = {};               -- unit token -> { label =, word =, targeted = }
local free = {};                 -- labels not in use
local shown = 0;                 -- number of entries in byUnit
local byGuid, guidCount = {}, 0; -- readable GUID -> word, so an enemy keeps its word

local function NewLabel()
	local frame = CreateFrame("Frame", nil, UIParent);
	frame:SetSize(200, 18);
	local text = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge");
	text:SetPoint("CENTER");
	text:SetShadowOffset(1, -1);
	return { frame = frame, text = text };
end

-- Writes the entry's text if its target state changed (or always, with force).
local function UpdateText(unit, entry, force)
	local targeted = IsTarget(unit);
	if force or entry.targeted ~= targeted then
		entry.targeted = targeted;
		entry.label.text:SetText(LabelText(entry.word, targeted));
	end
end

local function Release(unit)
	local entry = byUnit[unit];
	if not entry then
		return;
	end
	byUnit[unit] = nil;
	shown = shown - 1;
	local frame = entry.label.frame;
	frame:Hide();
	frame:ClearAllPoints();
	if pcall(frame.SetParent, frame, UIParent) then
		free[#free + 1] = entry.label;
	else
		-- The client would not give the frame back: leave it hidden, never
		-- reuse it, and stop parenting labels to plates.
		parentToPlate = false;
	end
end

local function ReleaseAll()
	local units = {};
	for unit in pairs(byUnit) do
		units[#units + 1] = unit;
	end
	for i = 1, #units do
		Release(units[i]);
	end
end

-- Puts the label under the plate. False when the client refuses the anchor.
local function Attach(label, plate)
	local frame = label.frame;
	if parentToPlate and not pcall(frame.SetParent, frame, plate) then
		parentToPlate = false;
	end
	frame:ClearAllPoints();
	return (pcall(frame.SetPoint, frame, "TOP", plate, "BOTTOM", 0, -2));
end

-- The word for this enemy: the one it had before when the client lets us
-- recognise it, otherwise the next of the list. A secret GUID is never
-- compared, concatenated or used as a key.
local function WordFor(unit)
	local ok, guid = pcall(UnitGUID, unit);   -- secret-checked
	local readable = ok and not IsSecret(guid) and type(guid) == "string";
	if readable and byGuid[guid] then
		return byGuid[guid];
	end
	local word = NextWord();
	if word and readable then
		if guidCount >= GUID_CAP then
			byGuid, guidCount = {}, 0;
		end
		byGuid[guid] = word;
		guidCount = guidCount + 1;
	end
	return word;
end

-- A nameplate appeared for unit (a token such as "nameplate3"). With
-- keepExisting, a unit that already has a label is left alone.
local function Add(unit, keepExisting)
	unit = Token(unit);
	if not unit then
		return;
	end
	if byUnit[unit] then
		if keepExisting then
			return;
		end
		Release(unit);              -- a removal we never heard about
	end

	local settings = Settings();
	if not settings or not settings.enabled or not settings.plates then
		return;
	end
	local inInstance = IsInInstance();
	if inInstance and not settings.platesInInstances then
		return;
	end
	local max = type(settings.plateMax) == "number" and settings.plateMax or DEFAULT_MAX;
	if shown >= max then
		return;
	end

	-- Forbidden plates come back nil for addons.
	local found, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit);
	if not found or IsSecret(plate) or plate == nil then
		return;
	end
	-- The method is looked up inside the pcall too: on a plate the client
	-- will not let an addon touch, even that can fail.
	local asked, forbidden = pcall(function() return plate:IsForbidden(); end);
	if not asked or IsSecret(forbidden) or forbidden then
		return;
	end

	-- Enemies only: friendly units and critters we cannot attack get no label.
	local ok, canAttack = pcall(UnitCanAttack, "player", unit);
	if not ok or IsSecret(canAttack) or canAttack ~= true then
		return;
	end
	local okDead, dead = pcall(UnitIsDead, unit);
	if okDead and not IsSecret(dead) and dead == true then
		return;
	end

	local word = WordFor(unit);
	if not word then
		return;
	end

	local label = table.remove(free) or NewLabel();
	if not Attach(label, plate) then
		label.frame:Hide();
		if pcall(label.frame.SetParent, label.frame, UIParent) then
			free[#free + 1] = label;
		end
		return;
	end
	label.frame:SetScale(TextScale());
	local entry = { label = label, word = word };
	byUnit[unit] = entry;
	shown = shown + 1;
	UpdateText(unit, entry, true);
	label.frame:Show();
end

-- Drops every label and labels the plates on screen again: after a zone
-- change or /reload, and when a setting or the active course changes.
local function Rebuild()
	ReleaseAll();
	words, cursor, builtAt = {}, 0, 0;
	byGuid, guidCount = {}, 0;
	if type(C_NamePlate) ~= "table" then
		return;
	end
	local ok, plates = pcall(C_NamePlate.GetNamePlates);
	if ok and type(plates) == "table" then
		for _, plate in pairs(plates) do
			-- Reading the token off the plate is inside pcall: a plate the
			-- client will not let us look at must not stop the sweep.
			local read, token = pcall(function() return plate.namePlateUnitToken; end);
			if read then
				Add(token, true);
			end
		end
	end
	-- The same by token, in case a plate does not carry its token. A token
	-- with no plate is dropped by Add.
	for i = 1, MAX_TOKENS do
		Add(("nameplate%d"):format(i), true);
	end
end

-- Called by the settings UI and by anything that changes the active course.
function Plates.Refresh()
	Rebuild();
end

-- How many labels are on nameplates now, and how many label frames exist
-- (in use or waiting to be reused). For "/skrongle debug".
function Plates.Count()
	return shown, shown + #free;
end

-- Events ---------------------------------------------------------------------------------

if type(C_NamePlate) == "table" and C_NamePlate.GetNamePlateForUnit then
	ns.On("NAME_PLATE_UNIT_ADDED", function(unit)
		Add(unit, false);
	end);

	ns.On("NAME_PLATE_UNIT_REMOVED", function(unit)
		unit = Token(unit);
		if unit then
			Release(unit);
		end
	end);

	ns.On("PLAYER_TARGET_CHANGED", function()
		for unit, entry in pairs(byUnit) do
			UpdateText(unit, entry, false);
		end
	end);

	ns.On("PLAYER_ENTERING_WORLD", Rebuild);
end
