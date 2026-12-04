---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

--- What Money owns in SavedVariables. Loads before Money.lua, which
--- takes the handle.
G_RLF.ModuleSettings:Register({
	key = "money",
	mainFrameEnabled = true,
	keepUntilDismissed = true,
	frameDefaults = {
		showMoneyTotal = true,
		moneyTotalColor = { 0.333, 0.333, 1.0, 1.0 },
		moneyTextWrapChar = 6, -- BAR
		abbreviateTotal = true,
		accountantMode = false,
		onlyIncome = false,
		overrideMoneyLootSound = false,
		moneyLootSound = "",
		enableIcon = true,
		plainTextMoney = false,
		plainTextMoneyColored = false,
	},
})

return {}
