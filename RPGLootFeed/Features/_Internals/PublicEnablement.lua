---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

local PublicAPI = G_RLF.PublicAPI
local FeatureRegistry = G_RLF.FeatureRegistry

--- A subscriber can arrive, or leave, after the modules have initialized, so the modules
--- publishing that type are enabled or disabled again.
---@param eventType string An event type, or ALL_TYPES
G_RLF.PublicStream:SetSubscribersChangedHandler(function(eventType)
	-- Before Core opens the database nothing is initialized yet, and each module asks for
	-- subscribers when it is.
	if G_RLF.db == nil then
		return
	end
	for key, registration in pairs(FeatureRegistry.features) do
		local covered = eventType == PublicAPI.ALL_TYPES or registration.module.moduleName == eventType
		if covered and registration.publishesEvents then
			G_RLF.DbAccessor:UpdateFeatureModuleState(key)
		end
	end
end)

return {}
