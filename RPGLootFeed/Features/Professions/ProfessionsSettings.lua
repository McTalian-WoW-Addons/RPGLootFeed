---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

--- What Professions owns in SavedVariables. Loads before Professions.lua, which
--- takes the handle.
G_RLF.ModuleSettings:Register({
	key = "profession",
	mainFrameEnabled = true,
	keepUntilDismissed = true,
	frameDefaults = {
		showSkillChange = true,
		skillColor = { 0.333, 0.333, 1.0, 1.0 },
		skillTextWrapChar = 3, -- BRACKET
		enableIcon = true,
	},
})

return {}
