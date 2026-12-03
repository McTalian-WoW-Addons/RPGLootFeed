---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

---@class RLF_ConfigOpenContainers
---@field enabled boolean
---@field minFreeSlots number
---@field allowList table<number, boolean>
---@field blockList table<number, boolean>
---@field seeded boolean
---@field itemNames table<number, string>
---@field itemNamesLocale string?

--- What Open Containers owns in SavedVariables: account-wide settings, no
--- per-frame ones. Loads before OpenContainers.lua, which takes the handle.
G_RLF.ModuleSettings:Register({
	key = "openContainers",
	global = {
		key = "openContainers",
		--- Opt-in: disabled until the player turns it on.
		defaults = {
			enabled = false,
			minFreeSlots = 4,
			allowList = {},
			blockList = {},
			-- Lists are seeded from the base data once, on first load (not via AceDB
			-- defaults, which would resurrect entries the player removes).
			seeded = false,
			-- Item name cache (per locale) so the options page never shows bare IDs once seen.
			itemNames = {},
			itemNamesLocale = nil,
		},
	},
})

return {}
