---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

--- Build the sample row for the Money feature in the options preview. It is rendered like a
--- looted row, with the previewed frame's settings, so the two cannot drift apart.
---@param frame integer Frame ID
---@param features table Per-frame feature config
function G_RLF.Money:GetSampleRows(frame, features)
	if not features.money or not features.money.enabled then
		return
	end
	if not self:IsEnabled() then
		return
	end
	local event = self:BuildEvent(12345, 1234567) --[[@as RLF_PublicLootEvent]]
	event.key = "sample_money_loot"
	-- The frame's own element: it goes only to that frame, and plays no sound.
	local element = G_RLF.PublicEventRows:BuildElement(event).ForFrame(frame)
	element.targetFrame = frame
	element.isSampleRow = true
	element.sampleTooltipText = G_RLF.L["Money"]
	element:Show()
end

return {}
