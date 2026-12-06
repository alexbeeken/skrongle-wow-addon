-- UI/Import.lua: the window where an export from skrongle.com is pasted.
--
--   ns.ImportWindow.Show() -> boolean   "/skrongle import paste" and the last page of UI/Guide.lua
--   ns.ImportWindow.Hide()
--   ns.ImportWindow.IsShown() -> boolean
--
-- An export can be a few megabytes. An edit box that had to hold and draw that
-- much text would stall the game, so the box keeps almost nothing: the game
-- hands a paste over one character at a time (OnChar), all within one frame,
-- and those are collected here and joined on the next frame. The box itself
-- is emptied again. What was collected goes to ns.Import.FromText when the
-- player presses Import.
--
-- A stored course is used from the next time the interface loads, so a
-- successful import ends with a Reload button. Like the guide, the window is
-- never on screen during a fight.

local addonName, ns = ...

local L = ns.L;

local ImportWindow = {};
ns.ImportWindow = ImportWindow;

local Theme = ns.Theme;

local WIDTH, HEIGHT = 460, 300;
local INNER = 412;
local BOX_BYTES = 2000;          -- what the box itself may hold; the paste is kept in `pasted`

local frame, popup;
local intro, editBox, status, importButton, reloadButton, closeButton;

local buffer, count, collecting = {}, 0, false;
local pasted = "";               -- the text collected so far
local imported = false;          -- an import succeeded; Reload is offered

local function Whole(number)
	return ns.Sync.Comma(number);
end

local function SetStatus(text, tone)
	status:SetText(text);
	status:SetTextColor(Theme.Color(tone or "text"));
end

local function Refresh()
	if not frame then
		return;
	end
	frame:SetScale(ns.Panel.Scale(WIDTH, HEIGHT));
	importButton:SetShown(not imported);
	importButton:SetEnabled(pasted ~= "");
	reloadButton:SetShown(imported);
	if popup and frame:IsShown() then
		popup.Update();
	end
end

-- The frame after a paste: join what arrived and empty the box.
local function Collected()
	collecting = false;
	pasted = pasted .. table.concat(buffer, "", 1, count);
	buffer, count = {}, 0;
	if editBox then
		editBox:SetText("");
		editBox:ClearFocus();
	end
	if frame and frame:IsShown() then
		imported = false;
		SetStatus((L["Pasted: %s characters. Press Import."]):format(Whole(#pasted)));
		Refresh();
		popup.Aim(importButton);
	end
end

local function OnChar(_, character)
	if not collecting then
		collecting = true;
		C_Timer.After(0, Collected);
	end
	count = count + 1;
	buffer[count] = character;
end

local function Clear()
	buffer, count, pasted, imported = {}, 0, "", false;
	if editBox then
		editBox:SetText("");
	end
end

local function DoImport()
	if pasted == "" then
		return;
	end
	local stats, problem = ns.Import.FromText(pasted);
	pasted = "";
	if not stats then
		SetStatus(problem, "wrong");
		Refresh();
		popup.Aim(closeButton);
		return;
	end
	imported = true;
	local text = (L["Imported \"%s\": %s lessons, %s questions."]):format(stats.title, Whole(stats.lessons), Whole(stats.questions));
	if stats.skipped > 0 then
		text = text .. " " .. (L["%s questions that need drawing, audio or notation were left out."]):format(Whole(stats.skipped));
	end
	text = text .. " " .. L["Press Reload to load it, then choose it with /skrongle course."];
	SetStatus(text, "right");
	Refresh();
	popup.Aim(reloadButton);
end

local function Reload()
	if ns.InCombat() or type(ReloadUI) ~= "function" then
		return;
	end
	ReloadUI();
end

local function Build()
	frame = CreateFrame("Frame", "SkrongleImport", UIParent);
	frame:SetSize(WIDTH, HEIGHT);
	frame:SetPoint("CENTER", UIParent, "CENTER", 0, 40);
	frame:SetFrameStrata("DIALOG");
	frame:SetToplevel(true);
	frame:SetClampedToScreen(true);
	frame:EnableMouse(true);
	frame:Hide();
	Theme.Panel(frame);
	Theme.Title(frame, L["Import a course"]);

	intro = Theme.Label(frame, "GameFontHighlight", INNER);
	intro:SetPoint("TOP", 0, -44);
	intro:SetJustifyH("LEFT");
	intro:SetTextColor(Theme.Color("text"));
	intro:SetText(L["Copy the whole text of your skrongle.com export. Click the box below and paste it (Ctrl+V, or Cmd+V on a Mac). A large course can take a few seconds."]);

	editBox = CreateFrame("EditBox", "SkrongleImportEditBox", frame, "InputBoxTemplate");
	editBox:SetAutoFocus(false);
	editBox:SetMaxBytes(BOX_BYTES);
	editBox:SetSize(INNER - 10, 24);
	editBox:SetPoint("TOP", 2, -112);
	editBox:SetScript("OnChar", OnChar);
	editBox:SetScript("OnEscapePressed", function(self)
		self:ClearFocus();
	end);
	editBox:SetScript("OnEnterPressed", function(self)
		self:ClearFocus();
	end);

	status = Theme.Label(frame, "GameFontHighlight", INNER);
	status:SetPoint("TOP", 0, -150);
	status:SetJustifyH("LEFT");

	-- The controller's B button presses a button with "CloseButton" in its name.
	closeButton = Theme.Button(frame, "SkrongleImportCloseButton", 110, 22);
	closeButton:SetPoint("BOTTOMLEFT", 24, 20);
	closeButton:SetText(L["Close"]);
	closeButton:SetScript("OnClick", ImportWindow.Hide);
	local exitButton = Theme.CloseButton(frame, "SkrongleImportExitButton");
	exitButton:SetScript("OnClick", ImportWindow.Hide);

	importButton = Theme.Button(frame, "SkrongleImportButton", 110, 22);
	importButton:SetPoint("BOTTOMRIGHT", -24, 20);
	importButton:SetText(L["Import"]);
	importButton:SetScript("OnClick", DoImport);

	reloadButton = Theme.Button(frame, "SkrongleImportReloadButton", 110, 22);
	reloadButton:SetPoint("BOTTOMRIGHT", -24, 20);
	reloadButton:SetText(L["Reload"]);
	reloadButton:SetScript("OnClick", Reload);

	popup = ns.Panel.Popup(frame, ImportWindow.Hide, function()
		return (imported and reloadButton) or (pasted ~= "" and importButton) or closeButton;
	end);
end

function ImportWindow.IsShown()
	return frame ~= nil and frame:IsShown();
end

function ImportWindow.Hide()
	if frame and frame:IsShown() then
		if editBox then
			editBox:ClearFocus();
		end
		frame:Hide();
		popup.Hidden();
	end
end

function ImportWindow.Show()
	if ns.InCombat() then
		ns.Print(L["the import window opens when you are out of combat."]);
		return false;
	end
	if not frame then
		Build();
	end
	Clear();
	SetStatus(L["Nothing pasted yet."], "muted");
	if not frame:IsShown() then
		frame:Show();
		frame:Raise();
		popup.Shown();
	end
	Refresh();
	return true;
end

ns.On("PLAYER_REGEN_DISABLED", function()
	ImportWindow.Hide();
end);

ns.Theme.OnScale(function()
	Refresh();
end);
