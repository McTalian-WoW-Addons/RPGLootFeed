---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

--- Build the sample row for the Quest Objectives feature in the options preview.
---@param frame integer Frame ID
---@param features table Per-frame feature config
function G_RLF.QuestObjectives:GetSampleRows(frame, features)
	if not features.questObjectives or not features.questObjectives.enabled then
		return
	end
	if not self:IsEnabled() then
		return
	end
	local payload = self:BuildPayload(G_RLF.L["Sample Quest Objective"])
	payload.key = "sample_quest_objective"
	payload.targetFrame = frame
	payload.isSampleRow = true
	payload.sampleTooltipText = G_RLF.L["Quest Objectives"]
	G_RLF.LootElementBase:fromPayload(payload):Show()
end

return {}
