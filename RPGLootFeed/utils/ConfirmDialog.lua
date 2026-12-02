---@type string, table
local _, ns = ...

---@class G_RLF
local G_RLF = ns

--- A yes/no dialog of our own, used instead of Blizzard's StaticPopup.
---
--- StaticPopup runs the dialog's callback inside its own click and hide path. A callback written by
--- an addon taints that path, so Blizzard's gamepad code (which updates the interact target as the
--- popup hides) is blocked from calling a protected function. BugGrabber shows it as
--- ADDON_ACTION_FORBIDDEN on SetPreferredGamepadInteractTarget, blamed on the addon, and the gamepad
--- stops casting until a reload. Here the callbacks run from our own buttons, outside that path.
---@class RLF_ConfirmDialog
local ConfirmDialog = {}

---@class RLF_ConfirmDialogOptions
---@field text string The question, already formatted
---@field acceptText string
---@field cancelText string
---@field onAccept? fun()
---@field onCancel? fun()

local DIALOG_WIDTH = 380
local TEXT_MARGIN = 20
local BUTTON_ROW_HEIGHT = 56
local BUTTON_HEIGHT = 26
local MIN_BUTTON_WIDTH = 120
--- Room around a button's text, so a long label stays inside its button.
local BUTTON_TEXT_PADDING = 40
local BUTTON_GAP = 12

---@type Frame?
local frame
---@type RLF_ConfirmDialogOptions?
local current

--- Close the dialog and run the callback for the choice, if it has one.
---@param accepted boolean
local function finish(accepted)
	local options = current
	current = nil
	if frame then
		frame:Hide()
	end
	if not options then
		return
	end
	local callback = accepted and options.onAccept or options.onCancel
	if callback then
		callback()
	end
end

local function build()
	frame = CreateFrame("Frame", "RLFConfirmDialog", UIParent, "BackdropTemplate")
	frame:SetWidth(DIALOG_WIDTH)
	frame:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
	frame:SetFrameStrata("FULLSCREEN_DIALOG")
	frame:SetToplevel(true)
	frame:EnableMouse(true)
	frame:SetBackdrop({
		bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
		edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
		edgeSize = 16,
		insets = { left = 4, right = 4, top = 4, bottom = 4 },
	})
	-- The dialog's own background is see-through, so the window behind it showed through the text.
	frame.fill = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
	frame.fill:SetPoint("TOPLEFT", 4, -4)
	frame.fill:SetPoint("BOTTOMRIGHT", -4, 4)
	frame.fill:SetColorTexture(0.05, 0.05, 0.05, 1)

	frame.label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	frame.label:SetPoint("TOP", 0, -TEXT_MARGIN)

	frame.accept = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	frame.accept:SetScript("OnClick", function()
		finish(true)
	end)

	frame.cancel = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	frame.cancel:SetScript("OnClick", function()
		finish(false)
	end)

	-- Escape cancels; every other key goes on to the game.
	frame:EnableKeyboard(true)
	frame:SetScript("OnKeyDown", function(self, key)
		if key == "ESCAPE" then
			self:SetPropagateKeyboardInput(false)
			finish(false)
		else
			self:SetPropagateKeyboardInput(true)
		end
	end)
	frame:Hide()
end

--- How wide a button must be for its label, never narrower than the minimum.
---@param button Button
---@return number
local function buttonWidth(button)
	local fontString = button:GetFontString()
	local textWidth = fontString and fontString:GetStringWidth() or 0
	return math.max(MIN_BUTTON_WIDTH, textWidth + BUTTON_TEXT_PADDING)
end

--- Ask the player to confirm. A dialog already waiting counts as cancelled.
---@param options RLF_ConfirmDialogOptions
function ConfirmDialog:Show(options)
	if not frame then
		build()
	end
	if current then
		finish(false)
	end
	current = options
	frame.accept:SetText(options.acceptText)
	frame.cancel:SetText(options.cancelText)

	-- Each button fits its label, and the dialog widens to hold both.
	local acceptWidth, cancelWidth = buttonWidth(frame.accept), buttonWidth(frame.cancel)
	local buttonsWidth = acceptWidth + BUTTON_GAP + cancelWidth
	local width = math.max(DIALOG_WIDTH, buttonsWidth + TEXT_MARGIN * 2)
	frame:SetWidth(width)
	-- The wrap width goes in before the text, so the height is measured for the wrapped text.
	frame.label:SetWidth(width - TEXT_MARGIN * 2)
	frame.label:SetText(options.text)
	frame:SetHeight(frame.label:GetStringHeight() + BUTTON_ROW_HEIGHT + TEXT_MARGIN)

	frame.accept:SetSize(acceptWidth, BUTTON_HEIGHT)
	frame.accept:ClearAllPoints()
	frame.accept:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", (width - buttonsWidth) / 2, 14)
	frame.cancel:SetSize(cancelWidth, BUTTON_HEIGHT)
	frame.cancel:ClearAllPoints()
	frame.cancel:SetPoint("LEFT", frame.accept, "RIGHT", BUTTON_GAP, 0)
	frame:Show()
end

--- Is a question waiting for an answer?
---@return boolean
function ConfirmDialog:IsShown()
	return current ~= nil
end

G_RLF.ConfirmDialog = ConfirmDialog

return ConfirmDialog
