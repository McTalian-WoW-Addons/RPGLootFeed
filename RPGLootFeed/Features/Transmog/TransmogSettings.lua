---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

--- What Transmog owns in SavedVariables. Loads before Transmog.lua, which
--- takes the handle.
G_RLF.ModuleSettings:Register({
	key = "transmog",
	mainFrameEnabled = true,
	frameDefaults = {
		enableTransmogEffect = true,
		enableBlizzardTransmogSound = true,
		enableIcon = true,
	},
})

return {}
