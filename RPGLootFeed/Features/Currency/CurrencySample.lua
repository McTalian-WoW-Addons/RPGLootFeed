---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

local SAMPLE_CURRENCY_LINK = "|cff00aaff|Hcurrency:2|h[Sample Currency]|h|r"

--- Build the sample row for the Currency feature in the options preview. It is rendered like a
--- looted row, with the previewed frame's settings, so the two cannot drift apart.
---@param frame integer Frame ID
---@param features table Per-frame feature config
function G_RLF.Currency:GetSampleRows(frame, features)
	if not features.currency or not features.currency.enabled then
		return
	end
	if not self:IsEnabled() then
		return
	end

	---@type RLF_PublicLootEvent
	local event = {
		type = G_RLF.FeatureModule.Currency,
		key = "sample_currency",
		quantity = 50,
		isPlayer = true,
		source = "CURRENCY_DISPLAY_UPDATE",
		id = 2,
		link = SAMPLE_CURRENCY_LINK,
		quality = G_RLF.ItemQualEnum.Rare,
		icon = G_RLF.DefaultIcons.MONEY,
		-- No filter facts: a frame previews its settings even if it filters out the sample.
		filter = {},
		currency = { total = 1500, max = 3000, totalEarned = 0 },
	}
	-- The frame's own element: it goes only to that frame.
	local element = G_RLF.PublicEventRows:BuildElement(event).ForFrame(frame)
	element.targetFrame = frame
	element.isSampleRow = true
	element.sampleTooltipText = G_RLF.L["Currency"]
	element:Show()
end

return {}
