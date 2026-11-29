---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

--- A "minimum item quality" control for AceConfig: one block per quality in the quality's
--- own color, with the chosen quality and every better one lit and the worse ones dimmed,
--- so "Epic and better" reads as a range. Use it on a `range` option:
---   { type = "range", min = 0, max = 5, step = 1, dialogControl = "RLF_QualitySlider",
---     width = "full" }
--- It speaks the Slider widget's protocol (SetSliderValues, SetValue, OnValueChanged,
--- OnMouseUp), so the option's get/set work unchanged.

local Type, Version = "RLF_QualitySlider", 1

local AceGUI = LibStub and LibStub("AceGUI-3.0", true)
if not AceGUI or (AceGUI:GetWidgetVersion(Type) or 0) >= Version then
	return
end

local SEGMENT_HEIGHT = 24
local LABEL_HEIGHT = 18
local GAP = 2
local LIT_ALPHA = 0.9
local DIM_ALPHA = 0.22
local HOVER_BONUS = 0.15
local WHITE = "Interface\\Buttons\\WHITE8x8"

local QUALITY_NAME_KEYS = {
	[0] = "Poor",
	[1] = "Common",
	[2] = "Uncommon",
	[3] = "Rare",
	[4] = "Epic",
	[5] = "Legendary",
	[6] = "Artifact",
	[7] = "Heirloom",
}

--- The quality's color as the player sees it (their overrides included).
local function qualityColor(quality)
	if ns.WoWAPI and ns.WoWAPI.ItemLoot and ns.WoWAPI.ItemLoot.GetItemQualityColor then
		local r, g, b = ns.WoWAPI.ItemLoot.GetItemQualityColor(quality)
		if r then
			return r, g, b
		end
	end
	return 1, 1, 1
end

local function qualityName(quality)
	local key = QUALITY_NAME_KEYS[quality]
	return (key and ns.L and ns.L[key]) or tostring(quality)
end

local function Layout(self)
	local count = self.count or 0
	if count == 0 then
		return
	end
	local width = self.frame:GetWidth()
	local segmentWidth = (width - GAP * (count - 1)) / count
	for index = 1, count do
		local segment = self.segments[index]
		segment:ClearAllPoints()
		segment:SetPoint("TOPLEFT", self.frame, "TOPLEFT", (index - 1) * (segmentWidth + GAP), -LABEL_HEIGHT)
		segment:SetSize(math.max(segmentWidth, 1), SEGMENT_HEIGHT)
	end
end

--- Repaint every block: lit from the chosen quality up, dim below it.
local function Refresh(self)
	for index = 1, self.count or 0 do
		local segment = self.segments[index]
		local quality = segment.quality
		local r, g, b = qualityColor(quality)
		local lit = self.value ~= nil and quality >= self.value
		local alpha = lit and LIT_ALPHA or DIM_ALPHA
		if segment.hovered and not self.disabled then
			alpha = math.min(alpha + HOVER_BONUS, 1)
		end
		segment.bg:SetVertexColor(r, g, b, alpha)
		segment.text:SetText(qualityName(quality))
		if lit then
			segment.text:SetTextColor(1, 1, 1)
		else
			segment.text:SetTextColor(0.6, 0.6, 0.6)
		end
		-- The chosen block gets a bar under it so the cut-off is unmistakable.
		if quality == self.value then
			segment.marker:SetColorTexture(1, 1, 1, 1)
			segment.marker:Show()
		else
			segment.marker:Hide()
		end
	end
	local alpha = self.disabled and 0.5 or 1
	self.frame:SetAlpha(alpha)
end

--- One block per quality in min..max. The widget owns its blocks for life (AceGUI pools the
--- widget), so they are reused, with the spare ones hidden.
local function BuildSegments(self)
	local count = 0
	for quality = self.min, self.max, self.step do
		count = count + 1
		local segment = self.segments[count]
		if not segment then
			segment = CreateFrame("Button", nil, self.frame)
			segment.bg = segment:CreateTexture(nil, "BACKGROUND")
			segment.bg:SetTexture(WHITE)
			segment.bg:SetAllPoints()
			segment.text = segment:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			segment.text:SetPoint("CENTER")
			segment.marker = segment:CreateTexture(nil, "OVERLAY")
			segment.marker:SetPoint("BOTTOMLEFT", segment, "BOTTOMLEFT", 0, -3)
			segment.marker:SetPoint("BOTTOMRIGHT", segment, "BOTTOMRIGHT", 0, -3)
			segment.marker:SetHeight(2)
			segment:SetScript("OnClick", function()
				if not self.disabled then
					self:Select(segment.quality)
				end
			end)
			segment:SetScript("OnEnter", function()
				segment.hovered = true
				Refresh(self)
				self:Fire("OnEnter")
			end)
			segment:SetScript("OnLeave", function()
				segment.hovered = false
				Refresh(self)
				self:Fire("OnLeave")
			end)
			self.segments[count] = segment
		end
		segment.quality = quality
		segment.hovered = false
		segment:EnableMouse(not self.disabled)
		segment:Show()
	end
	for index = count + 1, #self.segments do
		self.segments[index]:Hide()
	end
	self.count = count
	Layout(self)
end

local methods = {
	OnAcquire = function(self)
		self:SetHeight(LABEL_HEIGHT + SEGMENT_HEIGHT + 8)
		self:SetDisabled(false)
		self.min, self.max, self.step = 0, 5, 1
		self.value = nil
		self:SetLabel("")
		BuildSegments(self)
		Refresh(self)
	end,

	OnRelease = function(self)
		self:SetDisabled(false)
		self.value = nil
	end,

	OnWidthSet = function(self)
		Layout(self)
	end,

	SetLabel = function(self, text)
		self.label:SetText(text or "")
	end,

	--- The Slider protocol: the bounds and step of the choices.
	SetSliderValues = function(self, min, max, step)
		self.min, self.max, self.step = min or 0, max or 5, (step and step > 0) and step or 1
		BuildSegments(self)
		Refresh(self)
	end,

	SetIsPercent = function() end,

	SetValue = function(self, value)
		self.value = value
		Refresh(self)
	end,

	GetValue = function(self)
		return self.value
	end,

	--- A click: record the choice and tell AceConfig, which stores it and refreshes.
	Select = function(self, quality)
		self.value = quality
		Refresh(self)
		self:Fire("OnValueChanged", quality)
		self:Fire("OnMouseUp", quality)
	end,

	SetDisabled = function(self, disabled)
		self.disabled = disabled and true or false
		for _, segment in ipairs(self.segments or {}) do
			segment:EnableMouse(not self.disabled)
		end
		if self.label then
			if self.disabled then
				self.label:SetTextColor(0.5, 0.5, 0.5)
			else
				self.label:SetTextColor(1, 0.82, 0)
			end
		end
		if self.segments then
			Refresh(self)
		end
	end,
}

local function Constructor()
	local frame = CreateFrame("Frame", nil, UIParent)
	frame:Hide()

	local label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	label:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
	label:SetJustifyH("LEFT")

	local widget = {
		frame = frame,
		label = label,
		segments = {},
		min = 0,
		max = 5,
		step = 1,
		type = Type,
	}
	for name, method in pairs(methods) do
		widget[name] = method
	end
	frame.obj = widget
	return AceGUI:RegisterAsWidget(widget)
end

AceGUI:RegisterWidgetType(Type, Constructor, Version)
