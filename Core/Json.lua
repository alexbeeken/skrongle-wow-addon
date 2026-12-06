-- Json.lua: reads JSON text. The addon needs it for one thing: a course
-- exported from skrongle.com and pasted into the game (Core/Import.lua).
--
--   ns.Json.Decode(text) -> value            on success
--   ns.Json.Decode(text) -> nil, reason      when the text is not JSON; reason is a short code such
--                                            as "unfinished-string@120", for a bug report, not for the screen
--
-- Objects and arrays become tables, null becomes nil (so a null inside an
-- array leaves a hole; the export has none). The text may come from anywhere,
-- so nesting is capped and nothing in it is ever run.

local addonName, ns = ...

local Json = {};
ns.Json = Json;

local MAX_DEPTH = 64;

local find, sub, byte, char = string.find, string.sub, string.byte, string.char;
local floor = math.floor;

local ESCAPES = {
	['"'] = '"', ["\\"] = "\\", ["/"] = "/",
	b = "\b", f = "\f", n = "\n", r = "\r", t = "\t",
};

local function Fail(position, what)
	error(("%s@%d"):format(what, position), 0);
end

-- The UTF-8 bytes of a code point.
local function Utf8(code)
	if code < 0x80 then
		return char(code);
	elseif code < 0x800 then
		return char(0xC0 + floor(code / 0x40), 0x80 + code % 0x40);
	elseif code < 0x10000 then
		return char(0xE0 + floor(code / 0x1000), 0x80 + floor(code / 0x40) % 0x40, 0x80 + code % 0x40);
	end
	return char(0xF0 + floor(code / 0x40000), 0x80 + floor(code / 0x1000) % 0x40,
		0x80 + floor(code / 0x40) % 0x40, 0x80 + code % 0x40);
end

local function Hex4(text, at)
	local digits = sub(text, at, at + 3);
	if not find(digits, "^%x%x%x%x$") then
		Fail(at, "bad-unicode-escape");
	end
	return tonumber(digits, 16);
end

-- text[at] is the character after the opening quote. Returns the string and
-- the position after the closing quote.
local function String(text, at)
	local parts, count = nil, 0;
	local from = at;
	while true do
		local stop = find(text, '["\\]', from);
		if not stop then
			Fail(at, "unfinished-string");
		end
		if byte(text, stop) == 34 then
			local tail = sub(text, from, stop - 1);
			if not parts then
				return tail, stop + 1;
			end
			parts[count + 1] = tail;
			return table.concat(parts), stop + 1;
		end
		parts = parts or {};
		parts[count + 1] = sub(text, from, stop - 1);
		count = count + 1;
		local escape = sub(text, stop + 1, stop + 1);
		if escape == "u" then
			local code = Hex4(text, stop + 2);
			from = stop + 6;
			-- A pair of surrogates is one character.
			if code >= 0xD800 and code < 0xDC00 and sub(text, from, from + 1) == "\\u" then
				local low = Hex4(text, from + 2);
				if low >= 0xDC00 and low < 0xE000 then
					code = 0x10000 + (code - 0xD800) * 0x400 + (low - 0xDC00);
					from = from + 6;
				end
			end
			parts[count + 1] = Utf8(code);
		else
			local plain = ESCAPES[escape];
			if not plain then
				Fail(stop, "bad-escape");
			end
			parts[count + 1] = plain;
			from = stop + 2;
		end
		count = count + 1;
	end
end

local function Skip(text, at)
	local _, last = find(text, "^[ \n\r\t]*", at);
	return last + 1;
end

local Value;

local function Array(text, at, depth)
	local list, count = {}, 0;
	at = Skip(text, at);
	if byte(text, at) == 93 then
		return list, at + 1;
	end
	while true do
		local value;
		value, at = Value(text, at, depth);
		count = count + 1;
		list[count] = value;
		at = Skip(text, at);
		local next = byte(text, at);
		if next == 93 then
			return list, at + 1;
		elseif next ~= 44 then
			Fail(at, "expected-comma-or-bracket");
		end
		at = at + 1;
	end
end

local function Object(text, at, depth)
	local object = {};
	at = Skip(text, at);
	if byte(text, at) == 125 then
		return object, at + 1;
	end
	while true do
		at = Skip(text, at);
		if byte(text, at) ~= 34 then
			Fail(at, "expected-name");
		end
		local key;
		key, at = String(text, at + 1);
		at = Skip(text, at);
		if byte(text, at) ~= 58 then
			Fail(at, "expected-colon");
		end
		local value;
		value, at = Value(text, at + 1, depth);
		object[key] = value;
		at = Skip(text, at);
		local next = byte(text, at);
		if next == 125 then
			return object, at + 1;
		elseif next ~= 44 then
			Fail(at, "expected-comma-or-brace");
		end
		at = at + 1;
	end
end

Value = function(text, at, depth)
	if depth > MAX_DEPTH then
		Fail(at, "nested-too-deeply");
	end
	at = Skip(text, at);
	local first = byte(text, at);
	if first == 123 then
		return Object(text, at + 1, depth + 1);
	elseif first == 91 then
		return Array(text, at + 1, depth + 1);
	elseif first == 34 then
		return String(text, at + 1);
	elseif first == 116 and sub(text, at, at + 3) == "true" then
		return true, at + 4;
	elseif first == 102 and sub(text, at, at + 4) == "false" then
		return false, at + 5;
	elseif first == 110 and sub(text, at, at + 3) == "null" then
		return nil, at + 4;
	end
	local _, last = find(text, "^-?%d+%.?%d*[eE]?[+-]?%d*", at);
	local number = last and tonumber(sub(text, at, last)) or nil;
	if not number then
		Fail(at, "unexpected-text");
	end
	return number, last + 1;
end

function Json.Decode(text)
	if type(text) ~= "string" then
		return nil, "not-text";
	end
	local start = 1;
	if sub(text, 1, 3) == "\239\187\191" then   -- a byte order mark
		start = 4;
	end
	local ok, value, at = pcall(Value, text, start, 1);
	if not ok then
		return nil, tostring(value);
	end
	at = Skip(text, at);
	if at <= #text then
		return nil, ("unexpected-text@%d"):format(at);
	end
	if value == nil then
		return nil, "empty";
	end
	return value;
end
