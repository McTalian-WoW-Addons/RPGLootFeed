---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

--- Build the sample row for the Discoveries feature in the options preview.
---@param frame integer Frame ID
---@param features table Per-frame feature config
function G_RLF.Discoveries:GetSampleRows(frame, features)
	if not features.discoveries or not features.discoveries.enabled then
		return
	end
	if not self:IsEnabled() then
		return
	end
	local payload = self:BuildPayload(G_RLF.L["Sample Discovery"])
	payload.key = "sample_discovery"
	payload.targetFrame = frame
	payload.isSampleRow = true
	payload.sampleTooltipText = G_RLF.L["Discoveries"]
	G_RLF.LootElementBase:fromPayload(payload):Show()
end

return {}
