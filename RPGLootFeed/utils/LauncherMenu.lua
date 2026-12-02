---@type string, table
local _, ns = ...

---@class G_RLF
local G_RLF = ns

--- The launcher's right-click menu: a small pop-up of our own, not a Blizzard menu.
---
--- Opening a Blizzard menu from addon code runs Blizzard's menu and gamepad-binding code inside our
--- (tainted) call. On a gamepad, that code calls a protected function
--- (SetPreferredGamepadInteractTarget) as the menu opens or closes and is blocked, so spells stop
--- responding until a menu is closed. This menu never calls into Blizzard's menu code.
---@class RLF_LauncherMenu
local LauncherMenu = {}

---@class RLF_LauncherMenuEntry
---@field text string
---@field func fun()

local MIN_WIDTH = 160
local ROW_HEIGHT = 22
local PADDING = 8
local TITLE_HEIGHT = 24
local ROW_TEXT_INSET = 10

---@type Frame?
local frame
--- A transparent layer under the menu: a click anywhere else closes it.
---@type Frame?
local catcher
---@type table[]
local rows = {}

local function hide()
	if frame then
		frame:Hide()
	end
end

local function rowFor(index)
	local row = rows[index]
	if not row then
		row = CreateFrame("Button", nil, frame)
		row:SetHeight(ROW_HEIGHT)
		row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightLeft")
		row.label:SetPoint("LEFT", ROW_TEXT_INSET, 0)
		row.highlight = row:CreateTexture(nil, "HIGHLIGHT")
		row.highlight:SetAllPoints()
		row.highlight:SetColorTexture(1, 1, 1, 0.15)
		row:SetScript("OnClick", function(self)
			local entry = self.entry
			hide()
			if entry and entry.func then
				entry.func()
			end
		end)
		rows[index] = row
	end
	return row
end

local function build()
	catcher = CreateFrame("Frame", nil, UIParent)
	catcher:SetAllPoints(UIParent)
	catcher:SetFrameStrata("FULLSCREEN")
	catcher:EnableMouse(true)
	catcher:SetScript("OnMouseDown", hide)
	catcher:Hide()

	frame = CreateFrame("Frame", "RLFLauncherMenu", UIParent, "BackdropTemplate")
	frame:SetFrameStrata("FULLSCREEN_DIALOG")
	frame:SetToplevel(true)
	frame:EnableMouse(true)
	frame:SetBackdrop({
		bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
		edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
		edgeSize = 16,
		insets = { left = 4, right = 4, top = 4, bottom = 4 },
	})
	-- The backdrop is see-through, so give the menu a solid background.
	frame.fill = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
	frame.fill:SetPoint("TOPLEFT", 4, -4)
	frame.fill:SetPoint("BOTTOMRIGHT", -4, 4)
	frame.fill:SetColorTexture(0.05, 0.05, 0.05, 1)

	frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	frame.title:SetPoint("TOP", 0, -PADDING)

	-- Escape closes it; every other key goes on to the game.
	frame:EnableKeyboard(true)
	frame:SetScript("OnKeyDown", function(self, key)
		if key == "ESCAPE" then
			self:SetPropagateKeyboardInput(false)
			hide()
		else
			self:SetPropagateKeyboardInput(true)
		end
	end)
	frame:SetScript("OnHide", function()
		catcher:Hide()
	end)
	frame:Hide()
end

--- Hang the menu beside the region that was clicked, on the side facing the middle of the screen
--- (the way Blizzard's own context menu does with a gamepad). With no region it opens at the cursor.
---@param owner? Frame
local function place(owner)
	frame:ClearAllPoints()
	if owner and owner.GetCenter then
		local x, y = owner:GetCenter()
		local screenX, screenY = UIParent:GetCenter()
		if x and y and screenX and screenY then
			local onRight, onTop = x > screenX, y > screenY
			local side = onRight and "RIGHT" or "LEFT"
			frame:SetPoint((onTop and "TOP" or "BOTTOM") .. side, owner, (onTop and "BOTTOM" or "TOP") .. side)
			return
		end
	end
	local scale = UIParent:GetEffectiveScale()
	local cursorX, cursorY = GetCursorPosition()
	frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", cursorX / scale, cursorY / scale)
end

--- Open the menu. One already open is replaced.
---@param title string
---@param entries RLF_LauncherMenuEntry[]
---@param owner? Frame The region that was clicked; the menu opens beside it
function LauncherMenu:Show(title, entries, owner)
	if not frame then
		build()
	end
	frame.title:SetText(title)

	local width = MIN_WIDTH
	for index, entry in ipairs(entries) do
		local row = rowFor(index)
		row.entry = entry
		row.label:SetText(entry.text)
		width = math.max(width, row.label:GetStringWidth() + ROW_TEXT_INSET * 2 + PADDING * 2)
	end
	for index = #entries + 1, #rows do
		rows[index].entry = nil
		rows[index]:Hide()
	end

	frame:SetSize(width, TITLE_HEIGHT + #entries * ROW_HEIGHT + PADDING * 2)
	for index = 1, #entries do
		local row = rows[index]
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", frame, "TOPLEFT", PADDING, -(PADDING + TITLE_HEIGHT + (index - 1) * ROW_HEIGHT))
		row:SetWidth(width - PADDING * 2)
		row:Show()
	end

	place(owner)
	catcher:Show()
	frame:Show()
end

function LauncherMenu:Hide()
	hide()
end

---@return boolean
function LauncherMenu:IsShown()
	return frame ~= nil and frame:IsShown()
end

G_RLF.LauncherMenu = LauncherMenu

return LauncherMenu
