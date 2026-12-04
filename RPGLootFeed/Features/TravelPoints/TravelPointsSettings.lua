---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

--- What TravelPoints owns in SavedVariables. Loads before TravelPoints.lua, which
--- takes the handle.
G_RLF.ModuleSettings:Register({
	key = "travelPoints",
	mainFrameEnabled = true,
	frameDefaults = {
		textColor = { 1, 0.988, 0.498, 1 },
		enableIcon = true,
	},
})

return {}
