---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

--- What PartyLoot owns in SavedVariables. Loads before PartyLoot.lua, which
--- takes the handle.
G_RLF.ModuleSettings:Register({
	key = "partyLoot",
	frameDefaults = {
		--- Lowest item quality Party Loot shows (0 Poor .. 5 Legendary); anything
		--- better always shows.
		minQuality = 0,
		--- Replaces minQuality while in a raid / any other instance, when enabled.
		raidOverride = { enabled = true, minQuality = 4 },
		instanceOverride = { enabled = true, minQuality = 4 },
		hideServerNames = false,
		alwaysShowCraftingMaterials = false,
		ignoreItemIds = {},
		enableIcon = true,
		enablePartyAvatar = true,
	},
})

return {}
