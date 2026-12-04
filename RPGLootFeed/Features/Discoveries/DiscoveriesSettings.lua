---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

--- What Discoveries owns in SavedVariables. Loads before Discoveries.lua, which
--- takes the handle.
--- Zone discoveries ("Discovered: The Pillar of Ash") shown as rows. Beta, so off by default.
G_RLF.ModuleSettings:Register({
	key = "discoveries",
	frameDefaults = {
		textColor = { 0.4, 0.8, 1, 1 },
		enableIcon = true,
	},
})

return {}
