---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

--- What Experience owns in SavedVariables. Loads before Experience.lua, which
--- takes the handle.
G_RLF.ModuleSettings:Register({
	key = "experience",
	mainFrameEnabled = true,
	keepUntilDismissed = true,
	frameDefaults = {
		experienceTextColor = { 1, 0, 1, 0.8 },
		showCurrentLevel = true,
		currentLevelColor = { 0.749, 0.737, 0.012, 1 },
		currentLevelTextWrapChar = 5, -- ANGLE
		enableIcon = true,
	},
})

return {}
