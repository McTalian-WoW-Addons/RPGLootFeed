---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

--- Build the sample row for the TravelPoints feature in the options preview. It is rendered
--- like a looted row, with the previewed frame's settings, so the two cannot drift apart.
---@param frame integer Frame ID
---@param features table Per-frame feature config
function G_RLF.TravelPoints:GetSampleRows(frame, features)
	if not features.travelPoints or not features.travelPoints.enabled then
		return
	end
	if not self:IsEnabled() then
		return
	end

	---@type RLF_PublicLootEvent
	local event = {
		type = G_RLF.FeatureModule.TravelPoints,
		key = "sample_travel_points",
		quantity = 500,
		isPlayer = true,
		source = "PERKS_ACTIVITY_COMPLETED",
		travelPoints = { progress = 1250, progressMax = 2000 },
	}
	-- The frame's own element: it goes only to that frame.
	local element = G_RLF.PublicEventRows:BuildElement(event).ForFrame(frame)
	element.targetFrame = frame
	element.isSampleRow = true
	element.sampleTooltipText = G_RLF.L["Travel Points"]
	element:Show()
end

return {}
