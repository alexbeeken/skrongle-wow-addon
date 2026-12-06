-- Theme.lua: the look of Skrongle's windows, and the small widgets they share.
--
-- The look is the game's own. A window is drawn from the same art the game
-- draws its windows from (the metal frame with a title bar, the rock behind
-- it, the red buttons, the tooltip border), taken by name from the client, so
-- whatever art this client ships for those names is what the player sees.
-- The names, sizes and offsets come from the client's UI source (the
-- "forever" branch of Gethe/wow-ui-source): Blizzard_SharedXML/Mainline/
-- NineSliceLayouts.lua with Camelot/NineSliceLayoutOverrides.lua,
-- Mainline/SharedUIPanelTemplates.xml, SecureUIPanelTemplates.xml and
-- Shared/Dialog/DialogTemplates.xml. No template is inherited: a template
-- writes fields onto the frame (see the rules below), so the pieces are put
-- together here, texture by texture.
--
-- Atlas art is used only when the client knows the atlas. A window or an
-- answer tile whose atlases are missing is drawn flat instead (a dark fill
-- and thin edges), so nothing is ever invisible.
--
--   Theme.color.<name>                     { r, g, b, a }  (gold, accent, text, muted, right, wrong; and the
--                                          estimated colours of the art: panel, dialog, inset, tile, button, bar)
--   Theme.Color(name)                      -> r, g, b, a   (for SetTextColor, SetColorTexture, SetVertexColor)
--   Theme.Panel(frame, style)              the window art. style nil: metal frame, title bar, rock.
--                                          "dialog": the border of the game's small dialogs, no title bar.
--   Theme.TITLE_HEIGHT                     the height of the title bar; keep content below it
--   Theme.Title(frame, text)               -> FontString   the text in the title bar
--   Theme.CloseButton(parent, name, anchor)-> Button       the red X, placed at the top right of anchor (or parent)
--   Theme.Inset(frame)                     the sunken marble pane the game puts lists and text in
--   Theme.Button(parent, name, w, h)       -> Button       the game's red button: for actions (default 280 x 30)
--   Theme.Option(parent, name, w, h)       -> Button       a dark tile with the tooltip border: for answers,
--                                          word tiles and anything that is chosen rather than done
--   Theme.ArrowButton(parent, name, dir)   -> Button       the page arrows; dir is "prev" or "next"
--   Theme.FitButton(button, pad, min, max) sizes a button to its text (word tiles)
--   Theme.SetSelected(button, on)          an option: gold border and a lit face. A red button: nothing.
--   Theme.SetVerdict(button, verdict)      "right" | "wrong" | nil: icon at the left edge and a coloured border
--   Theme.SetVerdictIcon(texture, verdict) the same icon on any texture
--   Theme.Label(parent, fontObject, width) -> FontString   (word wrap on, centred)
--   Theme.Bar(parent, width, height)       -> Frame, Texture   a status bar and its fill (set the fill's width)
--   Theme.Divider(parent)                  -> Texture      a faint 1 px rule; anchor it yourself
--   Theme.Dots(parent)                     -> Frame        a row of progress squares
--   Theme.SetDots(dots, index, total)      fills it; hidden when total is nil or 1
--   Theme.Tone(tone, text)                 -> string       "good" | "warn" | "bad": a mark in front and a colour
--   Theme.Font(role)                       -> font name    "title" | "prompt" | "body" | "small" | "plate"
--   Theme.ClampScale(value)                -> number       a text size: 0.8 to 1.6, in tenths
--   Theme.TextScale()                      -> number       the player's text size
--   Theme.ApplyScale()                     makes the text size take effect on everything that is built
--   Theme.OnScale(fn)                      fn() runs whenever ApplyScale does
--   Theme.Contrast(r1, g1, b1, r2, g2, b2) -> number       contrast ratio of two colours, 1 to 21
--   Theme.Backgrounds()                    -> { name = { r, g, b } }   what text is drawn on
--   Theme.TEXT_ON                          which text colours are used on which background
--
-- Text size. The player's size (settings.textScale) is applied by scaling the
-- frame that holds the text (SetScale), never by giving a font a new height:
-- SetFont needs a font file, and one file would replace the game's font
-- family, which is what draws Cyrillic, Korean and Chinese. Scaling the frame
-- also makes buttons and panels grow with their text.
--
-- Rules for anything built on this file:
--   * Right and wrong are always shown by an icon as well as a colour, and a
--     wrong button's text is struck through.
--   * Every text colour reaches a contrast of 4.5 to 1 on the backgrounds it
--     is used on (Theme.TEXT_ON; tests/spec/locale_spec.lua checks it). The
--     backgrounds are the game's art, which an addon cannot read, so their
--     colours here are estimates of that art.
--   * Text uses only the game's own font objects (Theme.FONTS), so Cyrillic,
--     Korean and Chinese course text renders through the game's font families.
--     Never call SetFont with a font file path.
--   * No field is ever written onto a frame, not even our own: the game's
--     controller code reads fields from windows it handles, and a field
--     written by an addon would taint it. State lives in the weak tables below.
--     This is also why no Blizzard template is inherited.
--   * Buttons are plain Button frames with an OnClick script. The controller
--     cursor finds every Button and EditBox under the exercise window by
--     itself; see UI/Window.lua for how to steer it. Theme.Button sets
--     OnMouseDown, OnMouseUp, OnEnable, OnDisable and OnShow on its buttons
--     (the pressed and greyed faces); do not replace those.

local addonName, ns = ...

local Theme = {};
ns.Theme = Theme;

-- gold, text, muted, right and wrong are text colours (gold and white are the
-- game's own two). The others say roughly what colour a piece of the game's
-- art is: they are used for the contrast check, and as the fill when the art
-- is missing.
Theme.color = {
	panel   = { 0.15, 0.14, 0.13, 1 },     -- the rock behind a window
	dialog  = { 0.09, 0.09, 0.09, 1 },     -- behind a small dialog
	inset   = { 0.10, 0.10, 0.11, 1 },     -- the marble of an inset pane
	tile    = { 0.05, 0.05, 0.08, 1 },     -- the face of an option (the tooltip's dark centre)
	button  = { 0.50, 0.07, 0.05, 1 },     -- the face of a red button
	bar     = { 0.00, 0.50, 0.10, 1 },     -- the fill of a status bar
	accent  = { 1.00, 0.82, 0.00, 1 },     -- selection: the game's gold
	gold    = { 1.00, 0.82, 0.00, 1 },     -- titles and headings (the game's NORMAL_FONT_COLOR)
	text    = { 1.00, 1.00, 1.00, 1 },     -- body text (HIGHLIGHT_FONT_COLOR)
	muted   = { 0.70, 0.70, 0.70, 1 },
	right   = { 0.10, 1.00, 0.10, 1 },     -- GREEN_FONT_COLOR
	wrong   = { 1.00, 0.30, 0.25, 1 },     -- lighter than RED_FONT_COLOR, which is too dark to read on rock
};

-- How strongly white is laid over every other lesson row, and what the
-- highlight adds to a red button under the mouse (an estimate of the art).
Theme.SHADE_ALPHA = 0.05;
Theme.BUTTON_HOVER = { 0.25, 0.12, 0.10 };

-- The text colours used on each background of Theme.Backgrounds.
local TEXT_COLOURS = { "text", "muted", "gold", "accent", "right", "wrong" };
Theme.TEXT_ON = {
	panel = TEXT_COLOURS, inset = TEXT_COLOURS, shade = TEXT_COLOURS,
	dialog = { "text", "muted", "gold" },
	tile = { "text", "muted" },
	button = { "gold", "text" }, buttonHover = { "text" },
	bar = { "text" },
};

-- The font object of each kind of text. All are the game's own font families.
local FONT_ROLES = {
	title = "GameFontNormalLarge", prompt = "GameFontHighlightLarge", body = "GameFontHighlight",
	small = "GameFontHighlightSmall", plate = "GameFontHighlightLarge",
};

local SCALE_MIN, SCALE_MAX = 0.8, 1.6;

-- Texture files for the two verdicts.
Theme.icon = {
	right = "Interface\\RaidFrame\\ReadyCheck-Ready",
	wrong = "Interface\\RaidFrame\\ReadyCheck-NotReady",
};

-- The same marks as atlas names (the ones this client's own ready check uses).
-- Used when the client knows them; otherwise the files above.
Theme.atlas = {
	right = "UI-LFG-ReadyMark",
	wrong = "UI-LFG-DeclineMark",
};

-- The only font objects labels may inherit.
Theme.FONTS = {
	GameFontNormal = true, GameFontNormalLarge = true, GameFontHighlightLarge = true, GameFontHighlight = true,
	GameFontHighlightSmall = true, GameFontDisableSmall = true,
};

-- The game's texture files used here. Each is named in the client's own XML.
local FILE = {
	rock = "Interface\\FrameGeneral\\UI-Background-Rock",
	marble = "Interface\\FrameGeneral\\UI-Background-Marble",
	dialog = "Interface\\DialogFrame\\UI-DialogBox-Background",
	buttonUp = "Interface\\Buttons\\UI-Panel-Button-Up",
	buttonDown = "Interface\\Buttons\\UI-Panel-Button-Down",
	buttonDisabled = "Interface\\Buttons\\UI-Panel-Button-Disabled",
	buttonHighlight = "Interface\\Buttons\\UI-Panel-Button-Highlight",
	optionHighlight = "Interface\\QuestFrame\\UI-QuestTitleHighlight",
	statusBar = "Interface\\TargetingFrame\\UI-StatusBar",
	closeUp = "Interface\\Buttons\\UI-Panel-MinimizeButton-Up",
	closeDown = "Interface\\Buttons\\UI-Panel-MinimizeButton-Down",
	closeHighlight = "Interface\\Buttons\\UI-Panel-MinimizeButton-Highlight",
	arrowHighlight = "Interface\\Buttons\\UI-Common-MouseHilight",
};

-- The border of each kind of frame: the atlas of every piece and where its
-- corners sit, as the game's NineSliceLayouts has them. "panel" is
-- ButtonFrameTemplateNoPortrait with this client's own offsets applied
-- (Camelot/NineSliceLayoutOverrides.lua), "dialog" is Dialog, "inset" is
-- InsetFrameTemplate and "tile" is the tooltip's border, drawn with 8 px
-- corners so that it also fits a 24 px button.
local LAYOUTS = {
	panel = {
		TopLeftCorner = { atlas = "UI-Frame-Metal-CornerTopLeft", x = -8, y = 16 },
		TopRightCorner = { atlas = "UI-Frame-Metal-CornerTopRight", x = 2, y = 16 },
		BottomLeftCorner = { atlas = "UI-Frame-Metal-CornerBottomLeft", x = -8, y = -8 },
		BottomRightCorner = { atlas = "UI-Frame-Metal-CornerBottomRight", x = 2, y = -8 },
		TopEdge = { atlas = "_UI-Frame-Metal-EdgeTop" },
		BottomEdge = { atlas = "_UI-Frame-Metal-EdgeBottom" },
		LeftEdge = { atlas = "!UI-Frame-Metal-EdgeLeft" },
		RightEdge = { atlas = "!UI-Frame-Metal-EdgeRight" },
	},
	dialog = {
		TopLeftCorner = { atlas = "UI-Frame-DiamondMetal-CornerTopLeft" },
		TopRightCorner = { atlas = "UI-Frame-DiamondMetal-CornerTopRight" },
		BottomLeftCorner = { atlas = "UI-Frame-DiamondMetal-CornerBottomLeft" },
		BottomRightCorner = { atlas = "UI-Frame-DiamondMetal-CornerBottomRight" },
		TopEdge = { atlas = "_UI-Frame-DiamondMetal-EdgeTop" },
		BottomEdge = { atlas = "_UI-Frame-DiamondMetal-EdgeBottom" },
		LeftEdge = { atlas = "!UI-Frame-DiamondMetal-EdgeLeft" },
		RightEdge = { atlas = "!UI-Frame-DiamondMetal-EdgeRight" },
	},
	inset = {
		TopLeftCorner = { atlas = "UI-Frame-InnerTopLeft" },
		TopRightCorner = { atlas = "UI-Frame-InnerTopRight" },
		BottomLeftCorner = { atlas = "UI-Frame-InnerBotLeftCorner", y = -1 },
		BottomRightCorner = { atlas = "UI-Frame-InnerBotRight", y = -1 },
		TopEdge = { atlas = "_UI-Frame-InnerTopTile" },
		BottomEdge = { atlas = "_UI-Frame-InnerBotTile" },
		LeftEdge = { atlas = "!UI-Frame-InnerLeftTile" },
		RightEdge = { atlas = "!UI-Frame-InnerRightTile" },
	},
	tile = {
		size = 8,
		TopLeftCorner = { atlas = "Tooltip-NineSlice-CornerTopLeft" },
		TopRightCorner = { atlas = "Tooltip-NineSlice-CornerTopRight" },
		BottomLeftCorner = { atlas = "Tooltip-NineSlice-CornerBottomLeft" },
		BottomRightCorner = { atlas = "Tooltip-NineSlice-CornerBottomRight" },
		TopEdge = { atlas = "_Tooltip-NineSlice-EdgeTop" },
		BottomEdge = { atlas = "_Tooltip-NineSlice-EdgeBottom" },
		LeftEdge = { atlas = "!Tooltip-NineSlice-EdgeLeft" },
		RightEdge = { atlas = "!Tooltip-NineSlice-EdgeRight" },
		Center = { atlas = "Tooltip-NineSlice-Center" },
	},
};
local CORNERS = {
	{ key = "TopLeftCorner", point = "TOPLEFT" }, { key = "TopRightCorner", point = "TOPRIGHT" },
	{ key = "BottomLeftCorner", point = "BOTTOMLEFT" }, { key = "BottomRightCorner", point = "BOTTOMRIGHT" },
};
-- An edge runs from `point` on the far side of one corner to `far` on the near side of another.
local EDGES = {
	{ key = "TopEdge", point = "TOPLEFT", far = "TOPRIGHT", from = "TopLeftCorner", to = "TopRightCorner", flat = true },
	{ key = "BottomEdge", point = "BOTTOMLEFT", far = "BOTTOMRIGHT", from = "BottomLeftCorner", to = "BottomRightCorner",
		flat = true },
	{ key = "LeftEdge", point = "TOPLEFT", far = "BOTTOMLEFT", from = "TopLeftCorner", to = "BottomLeftCorner" },
	{ key = "RightEdge", point = "TOPRIGHT", far = "BOTTOMRIGHT", from = "TopRightCorner", to = "BottomRightCorner" },
};

Theme.TITLE_HEIGHT = 21;
local STREAKS_ATLAS = "_UI-Frame-TopTileStreaks";
local CLOSE_ATLAS = { normal = "RedButton-Exit", pushed = "RedButton-exit-pressed", disabled = "RedButton-Exit-Disabled",
	highlight = "RedButton-Highlight" };
local CLOSE_SIZE = 28;           -- this client's size for the X (Camelot/SharedUIPanelTemplates.lua)
local ARROW_SIZE = 28;

local BUTTON_WIDTH, BUTTON_HEIGHT = 280, 30;
local TEXT_INSET = 8;            -- between a button's edge and its text
local ICON_SIZE = 16;
local DOT_COUNT, DOT_SIZE, DOT_GAP = 20, 8, 4;
-- The three parts of the red button's art: left cap, middle, right cap, as
-- UIPanelButtonNoTooltipTemplate cuts them (all three are 0 to 0.6875 high).
local FACE_COORDS = { { 0, 0.09375 }, { 0.09375, 0.53125 }, { 0.53125, 0.625 } };
local FACE_BOTTOM, CAP_WIDTH = 0.6875, 12;

-- Per-frame state. Weak keys: a frame that goes away takes its entry with it.
-- button -> { kind, face, border, edges, icon, label, inset, selected, verdict, strike }
local buttons = setmetatable({}, { __mode = "k" });
local dotRows = setmetatable({}, { __mode = "k" });   -- dots frame -> array of textures

function Theme.Color(name)
	local color = Theme.color[name] or Theme.color.text;
	return color[1], color[2], color[3], color[4];
end

-- Art ----------------------------------------------------------------------------------

-- What the client says about an atlas, or nil when it does not know it.
local function AtlasInfo(atlas)
	if type(C_Texture) ~= "table" or type(C_Texture.GetAtlasInfo) ~= "function" then
		return nil;
	end
	local ok, info = pcall(C_Texture.GetAtlasInfo, atlas);
	if ok and type(info) == "table" then
		return info;
	end
	return nil;
end

function Theme.HasAtlas(atlas)
	return AtlasInfo(atlas) ~= nil;
end

-- Fills a texture with one of the game's files, repeated.
local function Tile(texture, file)
	texture:SetHorizTile(true);
	texture:SetVertTile(true);
	texture:SetTexture(file, "REPEAT", "REPEAT");
end

-- Draws a border of LAYOUTS on `frame`, as the game's NineSliceUtil does:
-- four corners, then an edge between each two. Returns the pieces by name, or
-- nil (having made nothing) when the client lacks one of the atlases.
local function Slice(frame, layout, layer)
	local infos = {};
	for key, piece in pairs(layout) do
		if type(piece) == "table" then
			infos[key] = AtlasInfo(piece.atlas);
			if not infos[key] then
				return nil;
			end
		end
	end
	local size = layout.size;
	local pieces = {};
	local function Make(key, drawLayer)
		local texture = frame:CreateTexture(nil, drawLayer);
		texture:SetHorizTile(infos[key].tilesHorizontally and true or false);
		texture:SetVertTile(infos[key].tilesVertically and true or false);
		texture:SetAtlas(layout[key].atlas, size == nil);
		pieces[key] = texture;
		return texture, layout[key];
	end
	if layout.Center then
		local inset = math.floor(size / 3);
		local center = Make("Center", "BACKGROUND");
		center:SetPoint("TOPLEFT", inset, -inset);
		center:SetPoint("BOTTOMRIGHT", -inset, inset);
	end
	for i = 1, #CORNERS do
		local corner = CORNERS[i];
		local texture, piece = Make(corner.key, layer);
		texture:SetPoint(corner.point, frame, corner.point, piece.x or 0, piece.y or 0);
		if size then
			texture:SetSize(size, size);
		end
	end
	for i = 1, #EDGES do
		local edge = EDGES[i];
		local texture = Make(edge.key, layer);
		texture:SetPoint(edge.point, pieces[edge.from], edge.far, 0, 0);
		texture:SetPoint(edge.far, pieces[edge.to], edge.point, 0, 0);
		if size and edge.flat then
			texture:SetHeight(size);
		elseif size then
			texture:SetWidth(size);
		end
	end
	return pieces;
end

-- Flat borders -------------------------------------------------------------------------
-- What is drawn where the client has no art for a border.

-- Four edge textures just inside the frame: { top, bottom, left, right }.
local function MakeEdges(frame, layer)
	local edges = {};
	for i = 1, 4 do
		edges[i] = frame:CreateTexture(nil, layer);
	end
	edges[1]:SetPoint("TOPLEFT");
	edges[1]:SetPoint("TOPRIGHT");
	edges[2]:SetPoint("BOTTOMLEFT");
	edges[2]:SetPoint("BOTTOMRIGHT");
	edges[3]:SetPoint("TOPLEFT");
	edges[3]:SetPoint("BOTTOMLEFT");
	edges[4]:SetPoint("TOPRIGHT");
	edges[4]:SetPoint("BOTTOMRIGHT");
	return edges;
end

local function StyleEdges(edges, colorName, thickness, alpha)
	local r, g, b, a = Theme.Color(colorName);
	for i = 1, 4 do
		edges[i]:SetColorTexture(r, g, b, alpha or a);
	end
	edges[1]:SetHeight(thickness);
	edges[2]:SetHeight(thickness);
	edges[3]:SetWidth(thickness);
	edges[4]:SetWidth(thickness);
end

-- Windows ------------------------------------------------------------------------------

-- Gives `frame` the art of a game window. style nil: the metal frame with a
-- title bar over rock (the game's DefaultPanelTemplate); the top
-- Theme.TITLE_HEIGHT pixels are the title bar. style "dialog": the border and
-- backdrop of the game's small dialogs (DialogBorderTemplate), about 11 px
-- thick, with no title bar. Returns true when the game's art was used, false
-- when the client lacks it and the window is flat.
function Theme.Panel(frame, style)
	local dialog = style == "dialog";
	local fill = frame:CreateTexture(nil, "BACKGROUND");
	if not Slice(frame, dialog and LAYOUTS.dialog or LAYOUTS.panel, "ARTWORK") then
		fill:SetAllPoints();
		fill:SetColorTexture(Theme.Color(dialog and "dialog" or "panel"));
		StyleEdges(MakeEdges(frame, "BORDER"), "accent", 1);
		return false;
	end
	if dialog then
		fill:SetPoint("TOPLEFT", 7, -7);
		fill:SetPoint("BOTTOMRIGHT", -7, 7);
		Tile(fill, FILE.dialog);
		return true;
	end
	fill:SetPoint("TOPLEFT", 6, -Theme.TITLE_HEIGHT);
	fill:SetPoint("BOTTOMRIGHT", -2, 2);
	Tile(fill, FILE.rock);
	-- The light that falls on the rock under the title bar.
	if AtlasInfo(STREAKS_ATLAS) then
		local streaks = frame:CreateTexture(nil, "BORDER");
		streaks:SetHorizTile(true);
		streaks:SetAtlas(STREAKS_ATLAS, true);
		streaks:SetPoint("TOPLEFT", 6, -Theme.TITLE_HEIGHT);
		streaks:SetPoint("TOPRIGHT", -2, -Theme.TITLE_HEIGHT);
	end
	return true;
end

-- The text in a window's title bar: the game's gold, one line, centred.
function Theme.Title(frame, text)
	local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal");
	title:SetPoint("TOPLEFT", frame, "TOPLEFT", 30, -6);
	title:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -30, -6);
	title:SetJustifyH("CENTER");
	title:SetWordWrap(false);
	title:SetMaxLines(1);
	title:SetText(text or "");
	return title;
end

-- The red X of a game window, at the top right corner of `anchor` (default:
-- parent). Give it an OnClick script. A name holding "CloseButton" is pressed
-- by the controller's B.
function Theme.CloseButton(parent, globalName, anchor)
	local button = CreateFrame("Button", globalName, parent);
	if AtlasInfo(CLOSE_ATLAS.normal) and type(button.SetNormalAtlas) == "function" then
		button:SetSize(CLOSE_SIZE, CLOSE_SIZE);
		button:SetPoint("TOPRIGHT", anchor or parent, "TOPRIGHT", 0, 3);
		button:SetNormalAtlas(CLOSE_ATLAS.normal);
		button:SetPushedAtlas(CLOSE_ATLAS.pushed);
		button:SetDisabledAtlas(CLOSE_ATLAS.disabled);
		button:SetHighlightAtlas(CLOSE_ATLAS.highlight, "ADD");
	else
		button:SetSize(32, 32);
		button:SetPoint("TOPRIGHT", anchor or parent, "TOPRIGHT", 4, 5);
		button:SetNormalTexture(FILE.closeUp);
		button:SetPushedTexture(FILE.closeDown);
		button:SetHighlightTexture(FILE.closeHighlight, "ADD");
	end
	return button;
end

-- Makes `frame` a sunken pane: marble with the game's inner border
-- (InsetFrameTemplate). Lists and long text sit in one.
function Theme.Inset(frame)
	local fill = frame:CreateTexture(nil, "BACKGROUND");
	fill:SetAllPoints();
	if Slice(frame, LAYOUTS.inset, "BORDER") then
		Tile(fill, FILE.marble);
	else
		fill:SetColorTexture(Theme.Color("inset"));
		StyleEdges(MakeEdges(frame, "BORDER"), "muted", 1, 0.4);
	end
end

-- A status bar: a dark trough with a thin edge, and a fill of the game's
-- status bar texture. Returns the bar and its fill; the fill is anchored at
-- the left, so give it a width (and hide it at 0).
function Theme.Bar(parent, width, height)
	local bar = CreateFrame("Frame", nil, parent);
	bar:SetSize(width, height);
	local back = bar:CreateTexture(nil, "BACKGROUND");
	back:SetAllPoints();
	back:SetColorTexture(0, 0, 0, 0.6);
	local fill = bar:CreateTexture(nil, "BORDER");
	fill:SetPoint("TOPLEFT");
	fill:SetPoint("BOTTOMLEFT");
	fill:SetTexture(FILE.statusBar);
	fill:SetVertexColor(Theme.Color("bar"));
	StyleEdges(MakeEdges(bar, "ARTWORK"), "muted", 1, 0.5);
	return bar, fill;
end

-- A faint rule between two parts of a window.
function Theme.Divider(parent)
	local divider = parent:CreateTexture(nil, "ARTWORK");
	divider:SetHeight(1);
	divider:SetColorTexture(1, 1, 1, 0.15);
	return divider;
end

-- Verdict icons ------------------------------------------------------------------------

-- Puts the right or wrong mark on a texture and shows it; nil hides it.
function Theme.SetVerdictIcon(texture, verdict)
	if verdict ~= "right" and verdict ~= "wrong" then
		texture:Hide();
		return;
	end
	local atlas = Theme.atlas[verdict];
	if AtlasInfo(atlas) then
		texture:SetAtlas(atlas);
	else
		texture:SetTexture(Theme.icon[verdict]);
	end
	texture:Show();
end

-- Buttons ------------------------------------------------------------------------------

-- A font object by name when the client has it, else the name itself.
local function Font(name)
	local object = _G[name];
	if object ~= nil then
		return object;
	end
	return name;
end

local function MakeIcon(button)
	local icon = button:CreateTexture(nil, "OVERLAY");
	icon:SetSize(ICON_SIZE, ICON_SIZE);
	icon:SetPoint("LEFT", 6, 0);
	icon:Hide();
	return icon;
end

-- The state of a button. One this file did not create gets flat edges and a
-- verdict icon the first time they are needed, so SetSelected and SetVerdict
-- work on it too.
local function State(button)
	local state = buttons[button];
	if not state then
		state = { kind = "plain", edges = MakeEdges(button, "BORDER"), icon = MakeIcon(button), selected = false };
		StyleEdges(state.edges, "muted", 1);
		buttons[button] = state;
	end
	return state;
end

-- The border says what a button is: chosen (gold), right or wrong. A red
-- button has no border of its own: one is drawn over it for a verdict only.
local function RefreshBorder(button, state)
	local colorName = state.verdict or (state.selected and "accent") or nil;
	if state.border then
		local r, g, b = 1, 1, 1;
		if colorName then
			r, g, b = Theme.Color(colorName);
		end
		for i = 1, #state.border do
			state.border[i]:SetVertexColor(r, g, b, 1);
		end
	elseif state.edges then
		StyleEdges(state.edges, colorName or "muted", colorName and 2 or 1);
	elseif state.kind == "action" then
		if state.verdict and not state.verdictEdges then
			state.verdictEdges = MakeEdges(button, "OVERLAY");
		end
		if state.verdictEdges then
			if state.verdict then
				StyleEdges(state.verdictEdges, state.verdict, 2);
			end
			for i = 1, 4 do
				state.verdictEdges[i]:SetShown(state.verdict ~= nil);
			end
		end
	end
	if state.kind == "option" then
		-- A chosen tile is also lit, so it differs from the others in more than colour.
		if state.selected and not state.verdict then
			button:LockHighlight();
		else
			button:UnlockHighlight();
		end
	end
end

-- Keeps the text inside the button: two lines on a tall button, one on a
-- short one, cut with "..." past that.
local function FitLabel(state, width, height)
	state.label:SetWidth(math.max(1, width - 2 * state.inset));
	state.label:SetMaxLines(height >= 30 and 2 or 1);
end

-- What Button and Option share: the frame, its fonts and its text.
local function NewButton(kind, parent, globalName, width, height, normalFont)
	width, height = width or BUTTON_WIDTH, height or BUTTON_HEIGHT;
	local button = CreateFrame("Button", globalName, parent);
	button:SetSize(width, height);
	button:SetNormalFontObject(Font(normalFont));
	button:SetHighlightFontObject(Font("GameFontHighlight"));
	button:SetDisabledFontObject(Font("GameFontDisable"));

	local state = { kind = kind, icon = MakeIcon(button), selected = false, inset = TEXT_INSET };
	buttons[button] = state;
	-- The button makes its text object when it first gets text.
	button:SetText(" ");   -- L-ok (only makes the text object)
	local label = button:GetFontString();
	if label then
		label:SetJustifyH("CENTER");
		label:SetWordWrap(true);
		state.label = label;
		FitLabel(state, width, height);
		button:SetScript("OnSizeChanged", function(self, newWidth, newHeight)
			FitLabel(state, newWidth or self:GetWidth(), newHeight or self:GetHeight());
		end);
	end
	button:SetText("");
	return button, state;
end

local function SetFace(state, file)
	for i = 1, 3 do
		state.face[i]:SetTexture(file);
	end
end

-- The game's red button, for something the player does: Continue, Leave,
-- Check, Start. Gold text that turns white under the mouse and grey when the
-- button is disabled. SetText, Enable, Disable and an OnClick script work as
-- on any Button. globalName may be nil; a name is needed only where the game
-- looks for one (a name holding "CloseButton" is pressed by the controller's B).
function Theme.Button(parent, globalName, width, height)
	local button, state = NewButton("action", parent, globalName, width, height, "GameFontNormal");
	button:SetPushedTextOffset(1, -1);

	-- Left cap, middle, right cap: the caps keep their width, the middle stretches.
	state.face = {};
	for i = 1, 3 do
		local part = button:CreateTexture(nil, "BACKGROUND");
		part:SetTexCoord(FACE_COORDS[i][1], FACE_COORDS[i][2], 0, FACE_BOTTOM);
		state.face[i] = part;
	end
	local left, middle, right = state.face[1], state.face[2], state.face[3];
	left:SetWidth(CAP_WIDTH);
	left:SetPoint("TOPLEFT");
	left:SetPoint("BOTTOMLEFT");
	right:SetWidth(CAP_WIDTH);
	right:SetPoint("TOPRIGHT");
	right:SetPoint("BOTTOMRIGHT");
	middle:SetPoint("TOPLEFT", left, "TOPRIGHT");
	middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT");
	SetFace(state, FILE.buttonUp);

	local hover = button:CreateTexture(nil, "HIGHLIGHT");
	hover:SetAllPoints();
	hover:SetTexture(FILE.buttonHighlight);
	hover:SetTexCoord(0, FACE_COORDS[3][2], 0, FACE_BOTTOM);
	hover:SetBlendMode("ADD");
	pcall(button.SetHighlightTexture, button, hover, "ADD");

	-- The pressed and the greyed face, as UIPanelButton_OnMouseDown and its
	-- siblings do it for the game's own buttons.
	local function Rest(self)
		SetFace(state, self:IsEnabled() and FILE.buttonUp or FILE.buttonDisabled);
	end
	button:SetScript("OnMouseDown", function(self)
		if self:IsEnabled() then
			SetFace(state, FILE.buttonDown);
		end
	end);
	button:SetScript("OnMouseUp", Rest);
	button:SetScript("OnEnable", Rest);
	button:SetScript("OnDisable", Rest);
	button:SetScript("OnShow", Rest);
	return button;
end

-- A dark tile with the tooltip's border, for something the player chooses:
-- an answer, a word tile, a course. White text. The border is light grey,
-- gold when the tile is selected, green or red after a verdict. Used like
-- Theme.Button.
function Theme.Option(parent, globalName, width, height)
	local button, state = NewButton("option", parent, globalName, width, height, "GameFontHighlight");
	button:SetPushedTextOffset(0, -1);

	local pieces = Slice(button, LAYOUTS.tile, "BORDER");
	if pieces then
		state.border = {};
		for i = 1, #CORNERS do
			state.border[#state.border + 1] = pieces[CORNERS[i].key];
		end
		for i = 1, #EDGES do
			state.border[#state.border + 1] = pieces[EDGES[i].key];
		end
	else
		local fill = button:CreateTexture(nil, "BACKGROUND");
		fill:SetAllPoints();
		fill:SetColorTexture(Theme.Color("tile"));
		state.edges = MakeEdges(button, "BORDER");
		StyleEdges(state.edges, "muted", 1);
	end

	-- The glow the game lays over a line of a list under the mouse.
	local hover = button:CreateTexture(nil, "HIGHLIGHT");
	hover:SetPoint("TOPLEFT", 3, -3);
	hover:SetPoint("BOTTOMRIGHT", -3, 3);
	hover:SetTexture(FILE.optionHighlight);
	hover:SetBlendMode("ADD");
	pcall(button.SetHighlightTexture, button, hover, "ADD");
	return button;
end

-- One of the game's two page arrows; direction is "prev" or "next".
function Theme.ArrowButton(parent, globalName, direction)
	local button = CreateFrame("Button", globalName, parent);
	local file = "Interface\\Buttons\\UI-SpellbookIcon-" .. (direction == "prev" and "PrevPage" or "NextPage");
	button:SetSize(ARROW_SIZE, ARROW_SIZE);
	button:SetNormalTexture(file .. "-Up");
	button:SetPushedTexture(file .. "-Down");
	button:SetDisabledTexture(file .. "-Disabled");
	button:SetHighlightTexture(FILE.arrowHighlight, "ADD");
	return button;
end

-- Sizes a button to its text plus `padding` on each side (default 7), within
-- minWidth and maxWidth when given. Set the text first. Returns the width.
function Theme.FitButton(button, padding, minWidth, maxWidth)
	padding = padding or 7;
	local state = buttons[button];
	local label = state and state.label or button:GetFontString();
	local textWidth = 0;
	if label then
		-- The label may have been cut to the button's old width; ask for the
		-- width the text wants.
		if type(label.GetUnboundedStringWidth) == "function" then
			textWidth = label:GetUnboundedStringWidth() or 0;
		else
			textWidth = label:GetStringWidth() or 0;
		end
	end
	local width = math.ceil(textWidth) + 2 * padding;
	if minWidth and width < minWidth then
		width = minWidth;
	end
	if maxWidth and width > maxWidth then
		width = maxWidth;
	end
	if state and state.label then
		-- From now on the text may use the button up to 1 px from its border.
		state.inset = 1;
		FitLabel(state, width, button:GetHeight() or BUTTON_HEIGHT);
	end
	button:SetWidth(width);
	return width;
end

-- A line through the text of a wrong button, so a wrong choice differs from a
-- right one in more than its icon and colour. Made the first time it is needed.
local function Strike(button, state, on)
	local label = state.label or button:GetFontString();
	if not on or not label then
		if state.strike then
			state.strike:Hide();
		end
		return;
	end
	if not state.strike then
		state.strike = button:CreateTexture(nil, "OVERLAY");
		state.strike:SetHeight(1);
		state.strike:SetColorTexture(Theme.Color("wrong"));
	end
	local width = math.min(label:GetStringWidth() or 0, math.max(1, (button:GetWidth() or 0) - 2 * (state.inset or 0)));
	state.strike:ClearAllPoints();
	state.strike:SetPoint("CENTER", label, "CENTER", 0, 0);
	state.strike:SetWidth(math.max(1, width));
	state.strike:Show();
end

-- The chosen one of a group of options: a gold border and a lit face. A red
-- button shows nothing; the game has no such state for it.
function Theme.SetSelected(button, on)
	local state = State(button);
	state.selected = on and true or false;
	RefreshBorder(button, state);
end

-- verdict: "right", "wrong" or nil. An icon at the left edge, the border in
-- the verdict's colour and, for "wrong", a line through the text; nil takes
-- them away again.
function Theme.SetVerdict(button, verdict)
	if verdict ~= "right" and verdict ~= "wrong" then
		verdict = nil;
	end
	local state = State(button);
	state.verdict = verdict;
	Theme.SetVerdictIcon(state.icon, verdict);
	RefreshBorder(button, state);
	Strike(button, state, verdict == "wrong");
end

-- Labels -------------------------------------------------------------------------------

-- A FontString that inherits one of the fonts in Theme.FONTS (any other name
-- becomes GameFontHighlight), wraps, and is centred. width may be nil.
function Theme.Label(parent, fontObject, width)
	if not Theme.FONTS[fontObject] then
		fontObject = "GameFontHighlight";
	end
	local label = parent:CreateFontString(nil, "OVERLAY", fontObject);
	if width then
		label:SetWidth(width);
	end
	label:SetWordWrap(true);
	label:SetJustifyH("CENTER");
	return label;
end

-- Progress dots ------------------------------------------------------------------------

-- A row of up to 20 small squares: where the player is in a lesson.
function Theme.Dots(parent)
	local dots = CreateFrame("Frame", nil, parent);
	dots:SetSize(DOT_SIZE, DOT_SIZE);
	dots:Hide();
	dotRows[dots] = {};
	return dots;
end

-- index of total: squares before index are done (gold), index is the
-- current one (white), the rest are still to come (muted, faint). Hidden when
-- total is nil or 1. A longer run is drawn to scale on 20 squares.
function Theme.SetDots(dots, index, total)
	local row = dotRows[dots];
	if not row then
		return;
	end
	if type(total) ~= "number" or total <= 1 or type(index) ~= "number" then
		dots:Hide();
		return;
	end
	total = math.floor(total);
	index = math.max(1, math.min(math.floor(index), total));
	if total > DOT_COUNT then
		index = math.max(1, math.ceil(index * DOT_COUNT / total));
		total = DOT_COUNT;
	end
	for i = 1, total do
		local dot = row[i];
		if not dot then
			dot = dots:CreateTexture(nil, "ARTWORK");
			dot:SetSize(DOT_SIZE, DOT_SIZE);
			dot:SetPoint("LEFT", (i - 1) * (DOT_SIZE + DOT_GAP), 0);
			row[i] = dot;
		end
		if i < index then
			dot:SetColorTexture(Theme.Color("accent"));
		elseif i == index then
			dot:SetColorTexture(Theme.Color("text"));
		else
			local r, g, b = Theme.Color("muted");
			dot:SetColorTexture(r, g, b, 0.4);
		end
		dot:Show();
	end
	for i = total + 1, #row do
		row[i]:Hide();
	end
	dots:SetSize(total * DOT_SIZE + (total - 1) * DOT_GAP, DOT_SIZE);
	dots:Show();
end

-- Tone ---------------------------------------------------------------------------------

-- The marks are pictures and "!": the game's fonts are not known to have a
-- tick or a cross character, and a missing character shows as nothing at all.
local TONES = {
	good = { color = "right", mark = "|T" .. Theme.icon.right .. ":0|t " },
	bad  = { color = "wrong", mark = "|T" .. Theme.icon.wrong .. ":0|t " },
	warn = { color = "gold",  mark = "! " },
};

local function Hex(value)
	value = math.max(0, math.min(1, tonumber(value) or 0));
	return ("%02x"):format(math.floor(value * 255 + 0.5));
end

-- `text` with the tone's mark in front and in the tone's colour: "good" a
-- tick, "bad" a cross, "warn" an exclamation mark. Never colour alone. Any
-- other tone returns the text as it is. `text` must be safe for SetText.
function Theme.Tone(tone, text)
	text = tostring(text or "");
	local look = TONES[tone];
	if not look then
		return text;
	end
	local r, g, b = Theme.Color(look.color);
	return look.mark .. "|cff" .. Hex(r) .. Hex(g) .. Hex(b) .. text .. "|r";
end

-- Fonts and text size ------------------------------------------------------------------

-- The name of the game's font object for a kind of text: "title", "prompt",
-- "body", "small" or "plate" (anything else is "body").
function Theme.Font(role)
	return FONT_ROLES[role] or FONT_ROLES.body;
end

-- A text size inside 0.8 .. 1.6, on a tenth. Not a number: 1.
function Theme.ClampScale(value)
	value = tonumber(value);
	if value == nil or value ~= value then
		return 1;
	end
	value = math.max(SCALE_MIN, math.min(SCALE_MAX, value));
	-- A half goes up even when the product falls just short of it (1.15 * 10).
	return math.floor(value * 10 + 0.5 + 1e-6) / 10;
end

function Theme.TextScale()
	local settings = ns.db and ns.db.settings;
	return Theme.ClampScale(type(settings) == "table" and settings.textScale or 1);
end

local scaleListeners = {};

-- Puts the saved text size inside its range. False before the saved variable exists.
local function Normalise()
	local settings = ns.db and ns.db.settings;
	if type(settings) ~= "table" then
		return false;
	end
	settings.textScale = Theme.ClampScale(settings.textScale);
	return true;
end

-- fn() runs whenever the text size is applied: for a frame of yours that is
-- on screen and has to follow the setting at once.
function Theme.OnScale(fn)
	if type(fn) == "function" then
		scaleListeners[#scaleListeners + 1] = fn;
	end
end

-- Puts the saved text size inside its range and makes everything on screen
-- follow it. Called when the setting changes (UI/Settings.lua). The exercise
-- window reads the size each time it opens.
function Theme.ApplyScale()
	if not Normalise() then
		return;
	end
	if ns.Plates then
		ns.Plates.Refresh();
	end
	if ns.Panel then
		ns.Panel.Refresh();
	end
	if ns.Setup then
		ns.Setup.Refresh();
	end
	for i = 1, #scaleListeners do
		scaleListeners[i]();
	end
end

-- At login nothing is built yet and every frame reads the size when it is
-- first shown, so putting the saved value in range is all there is to do.
ns.On("PLAYER_LOGIN", function()
	Normalise();
end);

-- Contrast -----------------------------------------------------------------------------

local function Linear(channel)
	if channel <= 0.03928 then
		return channel / 12.92;
	end
	return ((channel + 0.055) / 1.055) ^ 2.4;
end

local function Luminance(r, g, b)
	return 0.2126 * Linear(r) + 0.7152 * Linear(g) + 0.0722 * Linear(b);
end

-- The contrast ratio of two colours (WCAG 2): 1 for the same colour, 21 for
-- black on white. 4.5 is the least for text.
function Theme.Contrast(r1, g1, b1, r2, g2, b2)
	local first, second = Luminance(r1, g1, b1), Luminance(r2, g2, b2);
	if first < second then
		first, second = second, first;
	end
	return (first + 0.05) / (second + 0.05);
end

local function Over(top, bottom, alpha)
	return { bottom[1] + (top[1] - bottom[1]) * alpha, bottom[2] + (top[2] - bottom[2]) * alpha,
		bottom[3] + (top[3] - bottom[3]) * alpha };
end

-- Every background text is drawn on. The plain ones are estimates of the
-- game's art (Theme.color); the others are worked out from them: a shaded
-- lesson row is the inset with a little white over it, and a red button
-- under the mouse has its highlight added.
function Theme.Backgrounds()
	local c = Theme.color;
	local function Plain(color)
		return { color[1], color[2], color[3] };
	end
	local hovered = {};
	for i = 1, 3 do
		hovered[i] = math.min(1, c.button[i] + Theme.BUTTON_HOVER[i]);
	end
	return {
		panel = Plain(c.panel), dialog = Plain(c.dialog), inset = Plain(c.inset), tile = Plain(c.tile),
		button = Plain(c.button), bar = Plain(c.bar),
		buttonHover = hovered,
		shade = Over({ 1, 1, 1 }, c.inset, Theme.SHADE_ALPHA),
	};
end
