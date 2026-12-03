---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

--- What ItemLoot owns in SavedVariables. Loads before ItemLoot.lua, which
--- takes the handle.
G_RLF.ModuleSettings:Register({
	key = "itemLoot",
	mainFrameEnabled = true,
	frameDefaults = {
		itemCountTextEnabled = true,
		itemCountTextColor = { 0.737, 0.737, 0.737, 1 },
		itemCountTextWrapChar = 2, -- PARENTHESIS
		itemQualitySettings = {
			[0] = { enabled = true, duration = 0 },
			[1] = { enabled = true, duration = 0 },
			[2] = { enabled = true, duration = 0 },
			[3] = { enabled = true, duration = 0 },
			[4] = { enabled = true, duration = 0 },
			[5] = { enabled = true, duration = 0 },
			[6] = { enabled = true, duration = 0 },
			[7] = { enabled = true, duration = 0 },
			[8] = { enabled = true, duration = 0 },
		},
		--- Per item class display duration; 0 means use the quality duration.
		itemTypeSettings = G_RLF.DefaultItemTypeSettings(),
		itemHighlights = {
			boe = false,
			bop = false,
			quest = false,
			questStarter = false,
			transmog = false,
			mounts = true,
			legendary = true,
			betterThanEquipped = true,
			hasTertiaryOrSocket = true,
		},
		--- Glow color for each highlight reason.
		itemHighlightColors = G_RLF.DefaultItemHighlightColors(),
		--- How each highlight reason is shown (see G_RLF.HighlightStyle).
		itemHighlightStyles = G_RLF.DefaultItemHighlightStyles(),
		--- Which icon corner a reason's corner indicator uses.
		itemHighlightCorners = G_RLF.DefaultItemHighlightCorners(),
		--- Which icon a reason's corner indicator shows ("default" keeps the reason's own).
		itemHighlightIcons = G_RLF.DefaultItemHighlightIcons(),
		--- A junk coin on the icon of junk (poor quality) items, and of items the Vendor
		--- addon will sell.
		junkIndicator = { enabled = false, corner = G_RLF.HighlightCorner.BOTTOMRIGHT },
		auctionHouseSource = "None",
		pricesForSellableItems = "vendor",
		plainTextPrices = false,
		plainTextPricesColored = false,
		combinedPriceIcons = false,
		vendorIconTexture = "spellicon-256x256-selljunk",
		auctionHouseIconTexture = "auctioneer",
		sounds = {
			mounts = { enabled = false, sound = "" },
			legendary = { enabled = false, sound = "" },
			betterThanEquipped = { enabled = false, sound = "" },
			transmog = { enabled = false, sound = "" },
		},
		textStyleOverrides = {
			quest = { enabled = false, color = { 1, 1, 0, 1 } },
		},
		ignoreItemIds = {},
		enableIcon = true,
	},
})

return {}
