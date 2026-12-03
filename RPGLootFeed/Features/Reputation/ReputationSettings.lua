---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

--- What Reputation owns in SavedVariables. Loads before Reputation.lua, which
--- takes the handle.
G_RLF.ModuleSettings:Register({
	key = "reputation",
	mainFrameEnabled = true,
	keepUntilDismissed = true,
	frameDefaults = {
		defaultRepColor = { 0.5, 0.5, 1 },
		secondaryTextAlpha = 0.7,
		enableRepLevel = true,
		repLevelColor = { 0.5, 0.5, 1, 1 },
		repLevelTextWrapChar = 5, -- ANGLE
		enableIcon = true,
		repIconTexture = "",
	},
	--- Standing caches and faction name maps. The names are the SavedVariables keys.
	state = {
		global = {
			warbandFactions = {
				count = 0,
				---@type table<number, CachedFactionDetails>
				cachedFactionDetailsById = {},
			},
		},
		char = {
			repFactions = {
				count = 0,
				---@type table<number, CachedFactionDetails>
				cachedFactionDetailsById = {},
			},
		},
		locale = {
			factionMap = {},
			accountWideFactionMap = {},
		},
	},
})

return {}
