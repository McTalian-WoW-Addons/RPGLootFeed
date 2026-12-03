---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

local Features = {}

---@class RLF_DBGlobal
G_RLF.defaults.global = G_RLF.defaults.global or {}

---@class RLF_ConfigMisc
G_RLF.defaults.global.misc = {
	showOneQuantity = false,
	hideAllIcons = false,
	showBagBankCounts = false,
}

---@class RLF_ConfigLootHistory
G_RLF.defaults.global.lootHistory = {
	enabled = true,
	hideTab = false,
	historyLimit = 100,
	tabSize = 14,
	tabFreePosition = false,
	tabXOffset = 0,
	tabYOffset = 0,
	-- Scroll-wheel activation (issue #399)
	enableScrollWheelActivation = false,
	scrollWheelDoubleScrollMode = true,
	scrollWheelDoubleScrollThreshold = 500,
	-- 0 = auto-size to match loot frame dimensions; positive value overrides in pixels.
	scrollWheelTargetWidth = 0,
	scrollWheelTargetHeight = 0,
	-- Positioning: anchor point and pixel offsets relative to the main loot frame.
	scrollWheelTargetAnchor = "CENTER",
	scrollWheelTargetXOffset = 0,
	scrollWheelTargetYOffset = 0,
	-- Show a cyan border around the scroll-wheel detection area on hover (useful for positioning)
	showScrollTargetBorderOnHover = false,
}

--- Every frame can override the loot history settings above. A frame that does not override
--- (`override = false`) follows the global ones; one that does uses its own copy of the same
--- keys. Read them through `G_RLF.DbAccessor:LootHistory(frameId)`.
---@class RLF_ConfigFrameLootHistory: RLF_ConfigLootHistory
---@field override boolean
do
	local perFrame = { override = false }
	for key, value in pairs(G_RLF.defaults.global.lootHistory) do
		perFrame[key] = value
	end
	G_RLF.defaults.global.frames["**"].lootHistory = perFrame
end
---@class RLF_ConfigTooltips
G_RLF.defaults.global.tooltips = {
	hover = {
		enabled = true,
		onShift = false,
	},
}
---@class RLF_ConfigInteractions
---@field disableMouseInCombat boolean
---@field pinOnHover boolean
---@field disableAllInteraction boolean
---@field itemClicks boolean
---@field rightClickDismiss boolean
---@field rollButtons boolean
G_RLF.defaults.global.interactions = {
	disableMouseInCombat = true,
	pinOnHover = true,
	disableAllInteraction = false,
	itemClicks = true,
	rightClickDismiss = true,
	rollButtons = true,
}
---@class RLF_ConfigMinimap : LibDBIcon.button.DB
---@field hide boolean
---@field lock boolean
---@field minimapPos integer
G_RLF.defaults.global.minimap = {
	hide = true,
	lock = false,
	minimapPos = 220,
}

G_RLF.mainFeatureOrder = {
	ItemLoot = 1,
	PartyLoot = 2,
	Currency = 3,
	Money = 4,
	Experience = 5,
	Reputation = 6,
	Profession = 7,
	TravelPoints = 8,
	Transmog = 9,
	LootRolls = 10,
	Summaries = 11,
	QuestObjectives = 12,
	Discoveries = 13,
}

return Features
