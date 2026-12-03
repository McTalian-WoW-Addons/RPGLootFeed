---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

--- What LootRolls owns in SavedVariables. Loads before LootRolls.lua, which
--- takes the handle.
G_RLF.ModuleSettings:Register({
	key = "lootRolls",
	--- No defaults of its own on the Main frame: it inherits the ones new frames get.
	mainFrameInherits = true,
	frameDefaults = {
		showRollButtons = true,
		buttonSize = 18,
		buttonGap = 4,
		buttonPadding = 8,
		resultsDisplaySeconds = 60,
		showWaitingCount = true,
		showLeader = true,
		showRollNumbers = true,
		compactWinners = false,
		useClassColors = true,
		winColor = { 0, 1, 0, 1 },
		mutedColor = { 0.6903, 0.6903, 0.6903, 1 },
		showTimerBar = true,
		showRollTooltip = true,
		condenseRollTooltip = true,
	},
})

return {}
