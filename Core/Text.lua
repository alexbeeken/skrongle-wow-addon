-- Text.lua: the string helpers everything else uses.
--
-- Three jobs: making course text safe to display (Sanitize, Unescape, Truncate),
-- comparing answers (Normalize, Lower, StripAccents, Words) and turning the
-- small Markdown subset a course pack carries into display text
-- (RenderMarkdown, Plain, FirstParagraph). Scripts and UnsupportedScripts say
-- which writing systems a text uses.
--
-- Everything here is pure. Strings are UTF-8 byte strings; Lua 5.1 knows
-- nothing about Unicode, so multi-byte characters are handled as explicit
-- byte sequences. This file must stay UTF-8 without a byte-order mark.

local addonName, ns = ...

local Text = {};
ns.Text = Text;

local HEADING_COLOUR = "|cffffd200";
local BOLD_COLOUR = "|cffffffff";
local ELLIPSIS = "…";
local CELL_SEPARATOR = " · ";

-- Basics -------------------------------------------------------------------------------

function Text.Trim(s)
	return (s:gsub("^%s+", ""):gsub("%s+$", ""));
end

-- At most maxBytes bytes of s, never cutting inside a UTF-8 character.
function Text.Truncate(s, maxBytes)
	if #s <= maxBytes then
		return s;
	end
	if maxBytes < 1 then
		return "";
	end
	local cut = math.floor(maxBytes);
	-- Bytes 128..191 are continuation bytes: step back until the next byte starts a character.
	while cut > 0 do
		local nextByte = s:byte(cut + 1);
		if nextByte < 128 or nextByte > 191 then
			break;
		end
		cut = cut - 1;
	end
	return s:sub(1, cut);
end

-- Returns a string that is safe to hand to SetText. Applied exactly once, by
-- Core/Course.lua, when a course or lesson is registered. Never call it on
-- text read from ns.Course: a second pass would double the escaped pipes.
function Text.Sanitize(s, maxBytes)
	if type(s) ~= "string" then
		return "";
	end
	s = s:gsub("\r\n", "\n"):gsub("\r", "\n"):gsub("\t", " ");
	s = s:gsub("[%z\1-\9\11-\31\127]", "");
	s = Text.Truncate(s, maxBytes or 2000);
	-- Pipes last, after the cut, so a pair is never split.
	return (s:gsub("|", "||"));
end

-- The original text of a sanitised string (for data sent back to the site).
function Text.Unescape(s)
	return (s:gsub("||", "|"));
end

-- Array of the whitespace-separated words of s.
function Text.Words(s)
	local words = {};
	for word in s:gmatch("%S+") do
		words[#words + 1] = word;
	end
	return words;
end

-- Comparing answers --------------------------------------------------------------------

-- Lua's lower only changes A-Z. Every accented capital we care about is the
-- two-byte sequence \195 + one byte.
local LOWER = {
	["À"] = "à", ["Á"] = "á", ["Â"] = "â", ["Ä"] = "ä", ["Ç"] = "ç", ["È"] = "è", ["É"] = "é", ["Ê"] = "ê", ["Ë"] = "ë",
	["Ì"] = "ì", ["Í"] = "í", ["Î"] = "î", ["Ï"] = "ï", ["Ñ"] = "ñ", ["Ò"] = "ò", ["Ó"] = "ó", ["Ô"] = "ô", ["Ö"] = "ö",
	["Ù"] = "ù", ["Ú"] = "ú", ["Û"] = "û", ["Ü"] = "ü",
};

function Text.Lower(s)
	-- gsub with a table leaves a match alone when the table has no entry for it.
	return (s:lower():gsub("\195[\128-\191]", LOWER));
end

local PLAIN_LETTER = {
	["á"] = "a", ["à"] = "a", ["ä"] = "a", ["â"] = "a",
	["é"] = "e", ["è"] = "e", ["ë"] = "e", ["ê"] = "e",
	["í"] = "i", ["ì"] = "i", ["ï"] = "i", ["î"] = "i",
	["ó"] = "o", ["ò"] = "o", ["ö"] = "o", ["ô"] = "o",
	["ú"] = "u", ["ù"] = "u", ["ü"] = "u", ["û"] = "u",
	["ñ"] = "n", ["ç"] = "c", ["ß"] = "s",
};

-- Expects text that is already lowercase.
function Text.StripAccents(s)
	return (s:gsub("\195[\128-\191]", PLAIN_LETTER));
end

-- Punctuation that does not count at either end of an answer. Several of
-- these are multi-byte, so a character class cannot be used.
local EDGE_TOKENS = { ".", "!", "¡", "?", "¿", ",", ";", ":", "\"", "'", "’", "‘", "«", "»" };

local function StripEdges(s)
	local changed = true;
	while changed do
		changed = false;
		local trimmed = Text.Trim(s);
		if trimmed ~= s then
			s = trimmed;
			changed = true;
		end
		for i = 1, #EDGE_TOKENS do
			local token = EDGE_TOKENS[i];
			local size = #token;
			if #s >= size and s:sub(1, size) == token then
				s = s:sub(size + 1);
				changed = true;
			end
			if #s >= size and s:sub(-size) == token then
				s = s:sub(1, -size - 1);
				changed = true;
			end
		end
	end
	return s;
end

-- The canonical form used to compare answers (spec section 7).
function Text.Normalize(s)
	if type(s) ~= "string" then
		return "";
	end
	s = StripEdges(s);
	s = s:gsub("%s+", " ");
	s = Text.Lower(s);
	s = s:gsub("’", "'"):gsub("‘", "'");
	return s;
end

-- Markdown-lite ------------------------------------------------------------------------
-- Input to these is already sanitised, so the only pipes in it are doubled pairs.

-- Calls fn(line) for every line of s and joins what it returns. A line for
-- which fn returns nil is dropped.
local function MapLines(s, fn)
	local out = {};
	for line in (s .. "\n"):gmatch("(.-)\n") do
		local mapped = fn(line);
		if mapped then
			out[#out + 1] = mapped;
		end
	end
	return table.concat(out, "\n");
end

-- A table row that survived conversion: "|| a || b ||" once sanitised.
-- Returns nil when the line is not a table row, false for a rule row
-- ("||---||", to be dropped), otherwise the cells joined with " · ".
local function TableRow(line)
	local trimmed = Text.Trim(line);
	if #trimmed < 4 or trimmed:sub(1, 2) ~= "||" or trimmed:sub(-2) ~= "||" then
		return nil;
	end
	if not trimmed:find("[^|%-: ]") then
		return false;
	end
	local cells = {};
	local from = 1;
	while true do
		local first, last = trimmed:find("||", from, true);
		local cell = Text.Trim(trimmed:sub(from, (first or 0) - 1));
		if cell ~= "" then
			cells[#cells + 1] = cell;
		end
		if not first then
			break;
		end
		from = last + 1;
	end
	return table.concat(cells, CELL_SEPARATOR);
end

-- Spans inside one line. bold is the replacement for **text**. Underscores
-- are left alone: prompts use ___ to mark a gap.
local function Inline(line, bold)
	line = line:gsub("!%[[^%]]*%]%([^%)]*%)", "");
	line = line:gsub("%*%*(.-)%*%*", bold);
	line = line:gsub("%*([^%*%s][^%*]-)%*", "%1");
	line = line:gsub("`(.-)`", "%1");
	line = line:gsub("%[([^%]]*)%]%([^%)]*%)", "%1");
	return line;
end

local function RenderLine(line)
	local heading = line:match("^#+ (.*)$");
	if heading then
		-- One colour for the whole heading: bold inside it is only unmarked.
		return HEADING_COLOUR .. Inline(heading, "%1") .. "|r";
	end
	local row = TableRow(line);
	if row == false then
		return nil;
	end
	return Inline(row or line:match("^> (.*)$") or line, BOLD_COLOUR .. "%1|r");
end

-- Display text for lesson teaching text.
function Text.RenderMarkdown(s)
	if type(s) ~= "string" then
		return "";
	end
	return MapLines(s, RenderLine);
end

local function PlainLine(line)
	local row = TableRow(line);
	if row == false then
		return nil;
	end
	line = row or line:match("^#+ (.*)$") or line:match("^> (.*)$") or line;
	return (Inline(line, "%1"):gsub("%*%*", ""):gsub("`", ""));
end

-- The same text with no markup and no colour codes, for places that must cut
-- text to a length.
function Text.Plain(s)
	if type(s) ~= "string" then
		return "";
	end
	return Text.Trim((MapLines(s, PlainLine):gsub("\n\n\n+", "\n\n")));
end

-- The text up to the first blank line. When that is longer than maxBytes it
-- is cut back to a space (or, with no space, to a character edge) and "…" is
-- appended. A doubled pipe is never split.
function Text.FirstParagraph(s, maxBytes)
	if type(s) ~= "string" then
		return "";
	end
	s = Text.Trim(s);
	local blank = s:find("\n[ \t]*\n");
	local paragraph = blank and Text.Trim(s:sub(1, blank - 1)) or s;
	if not maxBytes or #paragraph <= maxBytes then
		return paragraph;
	end
	local cut;
	local space = paragraph:sub(1, maxBytes):match("^.*()%s");
	if space then
		cut = paragraph:sub(1, space - 1):gsub("%s+$", "");
	end
	if not cut or cut == "" then
		cut = Text.Truncate(paragraph, maxBytes);
	end
	if #cut:match("|*$") % 2 == 1 then
		cut = cut:sub(1, -2);
	end
	return cut .. ELLIPSIS;
end

-- Scripts ------------------------------------------------------------------------------
-- Which writing systems a string uses, so the panel can warn about a course
-- the game cannot draw properly.

-- Code point ranges, each { first, last, script }. Latin counts letters only:
-- a space or a digit between two Cyrillic words does not make the text Latin.
local SCRIPT_RANGES = {
	{ 0x0041, 0x005A, "latin" }, { 0x0061, 0x007A, "latin" }, { 0x00AA, 0x00AA, "latin" }, { 0x00BA, 0x00BA, "latin" },
	{ 0x00C0, 0x00D6, "latin" }, { 0x00D8, 0x00F6, "latin" }, { 0x00F8, 0x024F, "latin" },
	{ 0x0370, 0x03FF, "greek" },
	{ 0x0400, 0x052F, "cyrillic" },
	{ 0x0590, 0x05FF, "hebrew" },
	{ 0x0600, 0x06FF, "arabic" }, { 0x0750, 0x077F, "arabic" }, { 0xFB50, 0xFDFF, "arabic" }, { 0xFE70, 0xFEFF, "arabic" },
	{ 0x0900, 0x097F, "devanagari" },
	{ 0x0E00, 0x0E7F, "thai" },
	{ 0x1100, 0x11FF, "hangul" }, { 0xAC00, 0xD7AF, "hangul" },
	{ 0x3040, 0x30FF, "kana" },
	{ 0x3400, 0x4DBF, "han" }, { 0x4E00, 0x9FFF, "han" },
};

-- Every script name Scripts can return, in the order they are listed to the player.
Text.SCRIPTS = { "latin", "greek", "cyrillic", "hangul", "kana", "han", "arabic", "hebrew", "thai", "devanagari" };

-- Scripts the client cannot lay out: it joins no letters and writes nothing
-- from right to left. A course in one of these still loads; the panel warns.
-- A script found not to render in the game (issue #1's font check) is added
-- here and gets the same warning.
Text.UNSUPPORTED_SCRIPTS = { arabic = true, hebrew = true, thai = true, devanagari = true };

local function ScriptOf(codePoint)
	for i = 1, #SCRIPT_RANGES do
		local range = SCRIPT_RANGES[i];
		if codePoint >= range[1] and codePoint <= range[2] then
			return range[3];
		end
	end
	return nil;
end

-- A set of script names, { latin = true, han = true }, for the characters of
-- a UTF-8 string. Bytes that are not valid UTF-8 are skipped. `into` (optional)
-- is a set to add to; it is returned.
function Text.Scripts(s, into)
	local found = type(into) == "table" and into or {};
	if type(s) ~= "string" then
		return found;
	end
	local i, length = 1, #s;
	while i <= length do
		local lead = s:byte(i);
		local codePoint, size;
		if lead < 0x80 then
			codePoint, size = lead, 1;
		elseif lead >= 0xC2 and lead <= 0xDF then
			codePoint, size = lead - 0xC0, 2;
		elseif lead >= 0xE0 and lead <= 0xEF then
			codePoint, size = lead - 0xE0, 3;
		elseif lead >= 0xF0 and lead <= 0xF4 then
			codePoint, size = lead - 0xF0, 4;
		end
		if not codePoint then
			-- A stray continuation byte or a byte UTF-8 never uses.
			i = i + 1;
		else
			local valid = i + size - 1 <= length;
			for k = 1, size - 1 do
				local byte = valid and s:byte(i + k) or nil;
				if not byte or byte < 0x80 or byte > 0xBF then
					valid = false;
					break;
				end
				codePoint = codePoint * 64 + (byte - 0x80);
			end
			if valid then
				local script = ScriptOf(codePoint);
				if script then
					found[script] = true;
				end
				i = i + size;
			else
				i = i + 1;
			end
		end
	end
	return found;
end

-- Special characters -------------------------------------------------------------------

-- The letters and marks of a language that a keyboard for another language
-- may lack, by the first part of its language tag. At most twelve each: that
-- is what the row of buttons under a typed answer holds.
local LANGUAGE_CHARS = {
	es = { "á", "é", "í", "ó", "ú", "ü", "ñ", "¿", "¡" },
	fr = { "à", "â", "ç", "é", "è", "ê", "ë", "î", "ï", "ô", "ù", "û" },
	de = { "ä", "ö", "ü", "ß" },
	pt = { "á", "à", "â", "ã", "ç", "é", "ê", "í", "ó", "ô", "õ", "ú" },
	it = { "à", "è", "é", "ì", "ò", "ù" },
	ca = { "à", "ç", "è", "é", "í", "ï", "ò", "ó", "ú", "ü" },
	nl = { "é", "ë", "ï", "ó", "ö", "ü" },
	sv = { "å", "ä", "ö" },
	fi = { "ä", "ö", "å" },
	da = { "æ", "ø", "å" },
	no = { "æ", "ø", "å" },
	nb = { "æ", "ø", "å" },
	nn = { "æ", "ø", "å" },
	pl = { "ą", "ć", "ę", "ł", "ń", "ó", "ś", "ź", "ż" },
	tr = { "ç", "ğ", "ı", "ö", "ş", "ü" },
	hu = { "á", "é", "í", "ó", "ö", "ő", "ú", "ü", "ű" },
};
local MAX_LANGUAGE_CHARS = 12;

-- The special characters of the languages named by the tags ("es", "pt-BR",
-- "FR"), those of the first language first, each character once, at most
-- twelve. Empty for English and for a language not listed. A new table.
function Text.LanguageChars(...)
	local out, seen = {}, {};
	for i = 1, select("#", ...) do
		local tag = select(i, ...);
		local chars = type(tag) == "string" and LANGUAGE_CHARS[(tag:match("^%a+") or ""):lower()] or nil;
		if chars then
			for j = 1, #chars do
				if not seen[chars[j]] and #out < MAX_LANGUAGE_CHARS then
					seen[chars[j]] = true;
					out[#out + 1] = chars[j];
				end
			end
		end
	end
	return out;
end

-- The names in `scripts` (a set from Text.Scripts) the game cannot display
-- correctly, in Text.SCRIPTS order. Empty when there are none.
function Text.UnsupportedScripts(scripts)
	local list = {};
	if type(scripts) ~= "table" then
		return list;
	end
	for i = 1, #Text.SCRIPTS do
		local name = Text.SCRIPTS[i];
		if scripts[name] and Text.UNSUPPORTED_SCRIPTS[name] then
			list[#list + 1] = name;
		end
	end
	return list;
end
