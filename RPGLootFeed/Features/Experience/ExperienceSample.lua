---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

--- Build the sample row for the Experience feature in the options preview. It is rendered like
--- a looted row, with the previewed frame's settings, so the two cannot drift apart.
---@param frame integer Frame ID
---@param features table Per-frame feature config
function G_RLF.Experience:GetSampleRows(frame, features)
	if not features.experience or not features.experience.enabled then
		return
	end
	if not self:IsEnabled() then
		return
	end

	---@type RLF_PublicLootEvent
	local event = {
		type = G_RLF.FeatureModule.Experience,
		key = "sample_xp",
		quantity = 1500,
		isPlayer = true,
		source = "PLAYER_XP_UPDATE",
		experience = { current = 4200, max = 10000, level = 80 },
	}
	-- The frame's own element: it goes only to that frame.
	local element = G_RLF.PublicEventRows:BuildElement(event).ForFrame(frame)
	element.targetFrame = frame
	element.isSampleRow = true
	element.sampleTooltipText = G_RLF.L["Experience"]
	element:Show()
end

return {}
