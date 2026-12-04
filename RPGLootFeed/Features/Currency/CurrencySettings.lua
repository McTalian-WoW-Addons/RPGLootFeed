---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

--- What Currency owns in SavedVariables. Loads before Currency.lua, which
--- takes the handle.
G_RLF.ModuleSettings:Register({
	key = "currency",
	mainFrameEnabled = true,
	keepUntilDismissed = true,
	frameDefaults = {
		currencyTotalTextEnabled = true,
		currencyTotalTextColor = { 0.737, 0.737, 0.737, 1 },
		currencyTotalTextWrapChar = 2, -- PARENTHESIS
		lowerThreshold = 0.7,
		upperThreshold = 0.9,
		lowestColor = { 1, 1, 1, 1 },
		midColor = { 1, 0.608, 0, 1 },
		upperColor = { 1, 0, 0, 1 },
		ignoreCurrencyIds = {},
		enableIcon = true,
	},
})

return {}
