---@type string, table
local _, ns = ...

---@class G_RLF
local G_RLF = ns

--- A window with some text already selected, for copying into a bug report. It closes itself when
--- the player copies (Ctrl+C, or Cmd+C on a Mac), like an export window. Nothing forces a copy, so
--- Escape or the close button works too. The text is kept as given even if typed over.
---@class RLF_CopyBox
local CopyBox = {}

--- The text without color codes, links and textures, as it should land in a pasted report.
---@param text string
---@return string
function CopyBox.Plain(text)
	text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
	text = text:gsub("|H.-|h(.-)|h", "%1"):gsub("|T.-|t", ""):gsub("|A.-|a", "")
	return text
end

--- Is this key press the copy shortcut?
---@param key string
---@return boolean
local function isCopyKey(key)
	if key ~= "C" then
		return false
	end
	return (IsControlKeyDown() or (IsMetaKeyDown and IsMetaKeyDown())) and true or false
end

--- AceGUI recycles edit boxes, so the key hook is installed once per edit box and does nothing
--- unless a copy box is currently using it.
---@param editBox EditBox
local function installCopyHook(editBox)
	if editBox._rlfCopyHooked then
		return
	end
	editBox._rlfCopyHooked = true
	editBox:HookScript("OnKeyDown", function(self, key)
		local close = self._rlfCopyClose
		if close and isCopyKey(key) then
			-- After this frame, so the copy itself has happened.
			RunNextFrame(close)
		end
	end)
end

--- Open the window with the text selected. A copy box already open is replaced.
---@param title string
---@param text string
---@param instructions string
function CopyBox:Show(title, text, instructions)
	if self.frame then
		self.frame:Hide()
	end
	local gui = LibStub("AceGUI-3.0") --[[@as AceGUI-3.0]]
	local frame = gui:Create("Frame")
	frame:SetTitle(title)
	frame:SetLayout("Fill")
	frame:SetWidth(640)
	frame:SetHeight(420)
	frame:EnableResize(false)

	local box = gui:Create("MultiLineEditBox")
	box:SetLabel(instructions)
	box:DisableButton(true)
	box:SetFullWidth(true)
	box:SetFullHeight(true)
	box:SetText(text)
	frame:AddChild(box)

	local editBox = box.editBox
	local function close()
		if self.frame == frame then
			frame:Hide()
		end
	end
	if editBox then
		installCopyHook(editBox)
		editBox._rlfCopyClose = close
	end
	-- Typing over the text puts it back, so what is copied is what was shown.
	box:SetCallback("OnTextChanged", function(_, _, value)
		if value ~= text then
			box:SetText(text)
			if editBox then
				editBox:HighlightText()
			end
		end
	end)
	frame:SetCallback("OnClose", function(widget)
		if editBox then
			editBox._rlfCopyClose = nil
		end
		if self.frame == widget then
			self.frame = nil
		end
		gui:Release(widget)
	end)

	self.frame = frame
	frame:Show()
	RunNextFrame(function()
		if editBox and self.frame == frame then
			box:SetFocus()
			editBox:HighlightText()
		end
	end)
end

--- Is a copy box open?
---@return boolean
function CopyBox:IsShown()
	return self.frame ~= nil
end

G_RLF.CopyBox = CopyBox

return CopyBox
