---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

--- Build sample rows for the Summaries feature in the options preview.
---@param frame integer Frame ID
---@param features table Per-frame feature config
function G_RLF.Summaries:GetSampleRows(frame, features)
	if not features.summaries or not features.summaries.enabled then
		return
	end
	if not self:IsEnabled() then
		return
	end
	local summariesDb = G_RLF.DbAccessor:Feature(frame, "summaries") or {}
	local junk = summariesDb.junk or {}
	local bags = summariesDb.bagSpace or {}
	if junk.enabled then
		local payload = self:BuildJunkPayload(14, 23510)
		payload.key = "sample_summary_junk"
		payload.isSampleRow = true
		payload.sampleTooltipText = G_RLF.L["Junk Summary"]
		G_RLF.LootElementBase:fromPayload(payload):Show()
	end
	if bags.enabled then
		local payload = self:BuildBagSpacePayload(self.BagLevel.URGENT, 12, 120)
		payload.key = "sample_summary_bag_space"
		payload.isSampleRow = true
		payload.sampleTooltipText = G_RLF.L["Bag Space"]
		G_RLF.LootElementBase:fromPayload(payload):Show()
	end
end

return {}
