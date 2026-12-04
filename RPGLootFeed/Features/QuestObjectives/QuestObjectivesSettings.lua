---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

--- What QuestObjectives owns in SavedVariables. Loads before QuestObjectives.lua, which
--- takes the handle.
--- Quest objective updates ("Boar Meat: 3/8") shown as rows. Beta, so off by default.
G_RLF.ModuleSettings:Register({
	key = "questObjectives",
	frameDefaults = {
		textColor = { 1, 0.82, 0, 1 },
		enableIcon = true,
		--- "Objective Complete." rows; Blizzard's text for it can be hidden without them.
		showCompleted = false,
	},
})

return {}
