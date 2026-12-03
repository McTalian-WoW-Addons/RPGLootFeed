---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

--- Options that make a submitted log easier to produce and less noisy: which noisy log
--- categories to record, how many entries to keep, and a button to open the log.
local Support = {}

---@class RLF_DBGlobal
G_RLF.defaults.global = G_RLF.defaults.global or {}

--- Log categories that can be turned off. A log message belongs to one when it starts with its
--- tag in square brackets, such as "[PIN] Row:OnEnter ...". `labelKey` and `descKey` are locale keys.
---@type { tag: string, labelKey: string, descKey: string }[]
Support.categories = {
	{ tag = "PIN", labelKey = "Log Row Hover and Pin Tracking", descKey = "LogRowHoverDesc" },
}

---@class RLF_ConfigLogging
G_RLF.defaults.global.logging = {
	--- How many entries release builds keep before the oldest are dropped.
	maxEntries = 100,
	--- Log categories (by tag) that are not recorded. Row hover tracking is off by default: it
	--- is the line type that floods a submitted log.
	hiddenCategories = { PIN = true },
}

--- The feeds that have a button to open the log showing only their entries, in the order listed.
--- `type` is the log entry type (a FeatureModule value); the label is the feed's name.
---@return { type: string, label: string }[]
local function feedLogButtons()
	local FeatureModule = G_RLF.FeatureModule
	return {
		{ type = FeatureModule.ItemLoot, label = G_RLF.L["Item Loot"] },
		{ type = FeatureModule.PartyLoot, label = G_RLF.L["Party Loot"] },
		{ type = FeatureModule.Currency, label = G_RLF.L["Currency"] },
		{ type = FeatureModule.Money, label = G_RLF.L["Money"] },
		{ type = FeatureModule.Experience, label = G_RLF.L["Experience"] },
		{ type = FeatureModule.Reputation, label = G_RLF.L["Reputation"] },
		{ type = FeatureModule.Profession, label = G_RLF.L["Professions"] },
		{ type = FeatureModule.TravelPoints, label = G_RLF.L["Travel Points"] },
		{ type = FeatureModule.Transmog, label = G_RLF.L["Transmog"] },
		{ type = FeatureModule.LootRolls, label = G_RLF.L["Loot Rolls"] },
		{ type = FeatureModule.Summaries, label = G_RLF.L["Summaries"] },
		{ type = FeatureModule.QuestObjectives, label = G_RLF.L["Quest Objectives"] },
		{ type = FeatureModule.Discoveries, label = G_RLF.L["Discoveries"] },
	}
end

local function logger()
	return G_RLF.RLF:GetModule(G_RLF.SupportModule.Logger)
end

local function buildFeedLogArgs()
	local feedArgs = {
		description = {
			type = "description",
			name = G_RLF.L["LogsByFeedDesc"],
			fontSize = "medium",
			order = 1,
		},
		allLogs = {
			type = "execute",
			name = G_RLF.L["All Logs"],
			desc = G_RLF.L["AllLogsDesc"],
			func = function()
				logger():ShowFiltered(nil)
			end,
			width = "normal",
			order = 2,
		},
	}
	for index, feed in ipairs(feedLogButtons()) do
		feedArgs["feed" .. feed.type] = {
			type = "execute",
			name = feed.label,
			desc = G_RLF.L["OpenFeedLogDesc"],
			func = function()
				logger():ShowFiltered({ [feed.type] = true })
			end,
			width = "normal",
			order = 2 + index,
		}
	end
	return feedArgs
end

local function loggingDb()
	return G_RLF.db.global.logging
end

local function buildCategoryToggles()
	local args = {}
	for index, category in ipairs(Support.categories) do
		args["category" .. category.tag] = {
			type = "toggle",
			name = G_RLF.L[category.labelKey],
			desc = G_RLF.L[category.descKey],
			width = "double",
			get = function()
				return not loggingDb().hiddenCategories[category.tag]
			end,
			set = function(_, value)
				-- Explicitly false, never nil: a default of true would show through a nil.
				loggingDb().hiddenCategories[category.tag] = not value
			end,
			order = 10 + index,
		}
	end
	return args
end

local args = {
	loggingHeader = {
		type = "header",
		name = G_RLF.L["Logging"],
		order = 1,
	},
	loggingDescription = {
		type = "description",
		name = G_RLF.L["LoggingDesc"],
		fontSize = "medium",
		order = 2,
	},
	openLog = {
		type = "execute",
		name = G_RLF.L["Open Log"],
		desc = G_RLF.L["OpenLogDesc"],
		func = function()
			local logger = G_RLF.RLF:GetModule(G_RLF.SupportModule.Logger)
			logger:Show()
		end,
		width = "normal",
		order = 3,
	},
	logsByFeed = {
		type = "group",
		inline = true,
		name = G_RLF.L["Logs by Feed"],
		args = buildFeedLogArgs(),
		order = 4,
	},
	maxEntries = {
		type = "range",
		name = G_RLF.L["Log Entries Kept"],
		desc = G_RLF.L["LogEntriesKeptDesc"],
		min = 100,
		max = 5000,
		step = 100,
		width = "double",
		get = function()
			return loggingDb().maxEntries
		end,
		set = function(_, value)
			loggingDb().maxEntries = value
		end,
		order = 5,
	},
	categoriesHeader = {
		type = "header",
		name = G_RLF.L["Log Categories"],
		order = 9,
	},
}
for key, option in pairs(buildCategoryToggles()) do
	args[key] = option
end

G_RLF.options.args.support = {
	type = "group",
	name = G_RLF.L["Support"],
	desc = G_RLF.L["SupportDesc"],
	order = 98,
	args = args,
}

G_RLF.Support = Support

return Support
