---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

---@enum G_RLF.Expansion
G_RLF.Expansion = {
	CLASSIC = 0,
	TBC = 1,
	WOTLK = 2,
	CATA = 3,
	MOP = 4,
	WOD = 5,
	LEGION = 6,
	BFA = 7,
	SL = 8,
	DF = 9,
	TWW = 10,
}

---@enum G_RLF.DisableBossBanner
G_RLF.DisableBossBanner = {
	ENABLED = 0,
	FULLY_DISABLE = 1,
	DISABLE_LOOT = 2,
	DISABLE_MY_LOOT = 3,
	DISABLE_GROUP_LOOT = 4,
}

---@enum G_RLF.FontFlags
G_RLF.FontFlags = {
	NONE = "",
	OUTLINE = "OUTLINE",
	THICKOUTLINE = "THICKOUTLINE",
	MONOCHROME = "MONOCHROME",
	--- Renders the font through the Slug library (GPU glyph rendering, crisp
	--- at any scale).  Client feature added in 12.0.0.  Only reachable through
	--- SetFont, so it has no effect on the font-object path; gated at runtime
	--- on G_RLF.supportsSlug because the flag token is not in the UI source.
	---
	--- Never stored in the saved font flags -- G_RLF:FontFlagsToString derives
	--- it, riding along with an outline the way Blizzard's own *_Outlined font
	--- families do (Blizzard_Fonts_Shared/Shared/GameFonts.xml:317).  The user
	--- opts out per frame with styling.disableSlug.
	SLUG = "SLUG",
}

--- Which addon (if any) skins the row icon button.  AUTO defers to whichever
--- supported skinning addon is loaded; every other value is an explicit
--- override.  Exactly one skinner ever runs -- see G_RLF.IconSkinResolver.
---@enum G_RLF.IconSkin
G_RLF.IconSkin = {
	AUTO = "AUTO",
	NONE = "NONE",
	SQUARE = "SQUARE",
	MASQUE = "MASQUE",
	ELVUI = "ELVUI",
	ELLESMERE = "ELLESMERE",
}

---@enum G_RLF.ItemQualEnum
G_RLF.ItemQualEnum = {}

if GetExpansionLevel() >= G_RLF.Expansion.BFA then
	G_RLF.ItemQualEnum = Enum.ItemQuality
else
	G_RLF.ItemQualEnum = {
		Poor = 0,
		Common = 1,
		Uncommon = 2,
		Rare = 3,
		Epic = 4,
		Legendary = 5,
		Artifact = 6,
		Heirloom = 7,
		WoWToken = 8,
	}
end

---@enum G_RLF.LogEventSource
G_RLF.LogEventSource = {
	ADDON = addonName,
	WOWEVENT = "WOWEVENT",
}

---@enum G_RLF.LogLevel
G_RLF.LogLevel = {
	debug = "DEBUG",
	info = "INFO",
	warn = "WARN",
	error = "ERROR",
}

---@enum G_RLF.FeatureModule
G_RLF.FeatureModule = {
	ItemLoot = "ItemLoot",
	PartyLoot = "PartyLoot",
	Currency = "Currency",
	Money = "Money",
	Experience = "Experience",
	Reputation = "Reputation",
	Profession = "Professions",
	TravelPoints = "TravelPoints",
	Transmog = "Transmog",
	LootRolls = "LootRolls",
	Summaries = "Summaries",
	QuestObjectives = "QuestObjectives",
	Discoveries = "Discoveries",
}

--- Maps a loot element's .type (a FeatureModule value) to the key of its settings in
--- db.global.frames[id].features.
---@type table<string, string>
G_RLF.FeatureKeyForType = {
	[G_RLF.FeatureModule.ItemLoot] = "itemLoot",
	[G_RLF.FeatureModule.PartyLoot] = "partyLoot",
	[G_RLF.FeatureModule.Currency] = "currency",
	[G_RLF.FeatureModule.Money] = "money",
	[G_RLF.FeatureModule.Experience] = "experience",
	[G_RLF.FeatureModule.Reputation] = "reputation",
	[G_RLF.FeatureModule.Profession] = "profession",
	[G_RLF.FeatureModule.TravelPoints] = "travelPoints",
	[G_RLF.FeatureModule.Transmog] = "transmog",
	[G_RLF.FeatureModule.LootRolls] = "lootRolls",
	[G_RLF.FeatureModule.Summaries] = "summaries",
	[G_RLF.FeatureModule.QuestObjectives] = "questObjectives",
	[G_RLF.FeatureModule.Discoveries] = "discoveries",
}

--- Item classes that can have their own display duration, in the order they are
--- listed in the options (Enum.ItemClass values: Consumable, Container, Weapon,
--- Gem, Armor, Reagent, Tradegoods, ItemEnhancement, Recipe, Questitem, Key,
--- Miscellaneous, Glyph, Battlepet, Profession). Classes a client does not have
--- are simply not shown in the options.
G_RLF.ItemDurationClasses = { 0, 1, 2, 3, 4, 5, 7, 8, 9, 12, 13, 15, 16, 17, 19 }

--- Is this the name of an item class the game keeps only for old data? Classic clients
--- list classes such as Jewelry and Generic as "(OBSOLETE)" (translated on other
--- locales), and no item uses them. Real class names never contain parentheses, so a
--- parenthesised name, or one that says obsolete, is treated as one.
---@param name string?
---@return boolean
function G_RLF.IsObsoleteItemClassName(name)
	if not name then
		return false
	end
	if name:lower():find("obsolete", 1, true) then
		return true
	end
	return name:find("(", 1, true) ~= nil or name:find("\239\188\136", 1, true) ~= nil
end

--- A fresh per-frame table of item type durations, 0 (no override) for every class.
---@return table<number, { duration: number }>
function G_RLF.DefaultItemTypeSettings()
	local settings = {}
	for _, classID in ipairs(G_RLF.ItemDurationClasses) do
		settings[classID] = { duration = 0 }
	end
	return settings
end

--- Glow color per item highlight reason (the itemHighlights keys), so a highlighted
--- row says why it is highlighted. Returns a fresh table each call for AceDB defaults.
---@return table<string, number[]>
function G_RLF.DefaultItemHighlightColors()
	return {
		mounts = { 0.64, 0.21, 0.93 },
		legendary = { 1, 0.5, 0 },
		betterThanEquipped = { 0.12, 1, 0 },
		hasTertiaryOrSocket = { 0, 0.8, 1 },
		quest = { 1, 0.82, 0 },
		questStarter = { 1, 1, 0.35 },
		transmog = { 1, 0.4, 0.8 },
	}
end

--- How a highlighted row shows its highlight reason. GLOW is the animated icon glow
--- every highlight used before styles existed, so it is the default for every reason.
---@enum G_RLF.HighlightStyle
G_RLF.HighlightStyle = {
	GLOW = "glow",
	ICON_BORDER = "iconBorder",
	ROW_TINT = "rowTint",
	INDICATOR = "indicator",
	NONE = "none",
}

--- Which corner of the row icon a corner indicator sits in. The top-left corner is not
--- offered: it carries the item level on equippable items.
---@enum G_RLF.HighlightCorner
G_RLF.HighlightCorner = {
	TOPRIGHT = "TOPRIGHT",
	BOTTOMLEFT = "BOTTOMLEFT",
	BOTTOMRIGHT = "BOTTOMRIGHT",
}

--- The atlas each highlight reason shows as a corner indicator. Every one is present on
--- Retail, WoW Forever, Classic Era, TBC Anniversary and MoP Classic (checked against each
--- build's atlas data); a row still falls back to the glow if a client reports one missing.
---@type table<string, string>
G_RLF.HighlightIndicatorAtlases = {
	mounts = "hud-microbutton-mounts-up",
	legendary = "questlegendary",
	betterThanEquipped = "bags-greenarrow",
	hasTertiaryOrSocket = "socket-prismatic-closed",
	-- Blizzard's golden quest objective marker: an item you need for a quest.
	quest = "questobjective",
	-- The "!" that marks something that offers a quest: an item that starts one.
	questStarter = "QuestNormal",
	transmog = "transmog-icon-checkmark",
}

--- Icons a player can pick instead of a reason's own corner indicator icon, in the order they are
--- listed. Every atlas is present on Retail, WoW Forever, Classic Era, TBC Anniversary and MoP
--- Classic (checked against each build's atlas data). The config names each one by its key.
---@type { key: string, atlas: string }[]
G_RLF.HighlightIconChoices = {
	{ key = "checkGreen", atlas = "common-icon-checkmark" },
	{ key = "checkYellow", atlas = "common-icon-checkmark-yellow" },
	{ key = "exclamation", atlas = "npe_exclamationpoint" },
	{ key = "skull", atlas = "dungeonskull" },
	{ key = "star", atlas = "recipetoast-icon-star" },
	{ key = "arrowGreen", atlas = "loottoast-arrow-green" },
	{ key = "flags", atlas = "crossedflags" },
	{ key = "swords", atlas = "combat_swords-icon" },
	{ key = "bag", atlas = "paragonreputation_bag" },
	{ key = "gem", atlas = "plunderstorm-new-dot-sm" },
	{ key = "coin", atlas = "coin-icon" },
}

--- The choice that keeps a reason's own icon from `HighlightIndicatorAtlases`.
G_RLF.HIGHLIGHT_ICON_DEFAULT = "default"

--- The atlas a corner indicator shows: the player's pick for the reason, or the reason's own icon
--- when none is picked or the pick is no longer in the list.
---@param reason string An itemHighlights key
---@param choice? string The stored icon choice for the reason
---@return string?
function G_RLF.HighlightIndicatorAtlasFor(reason, choice)
	for _, icon in ipairs(G_RLF.HighlightIconChoices) do
		if icon.key == choice then
			return icon.atlas
		end
	end
	return G_RLF.HighlightIndicatorAtlases[reason]
end

--- The coin Blizzard draws on junk in the bags; present on every shipped flavor.
G_RLF.JUNK_COIN_ATLAS = "bags-junkcoin"

--- Indicator corner per item highlight reason. Returns a fresh table each call for AceDB
--- defaults.
---@return table<string, string>
function G_RLF.DefaultItemHighlightCorners()
	local corners = {}
	for key in pairs(G_RLF.DefaultItemHighlightColors()) do
		corners[key] = G_RLF.HighlightCorner.TOPRIGHT
	end
	return corners
end

--- Indicator icon choice per item highlight reason; every reason starts on its own icon. Returns a
--- fresh table each call for AceDB defaults.
---@return table<string, string>
function G_RLF.DefaultItemHighlightIcons()
	local icons = {}
	for key in pairs(G_RLF.DefaultItemHighlightColors()) do
		icons[key] = G_RLF.HIGHLIGHT_ICON_DEFAULT
	end
	return icons
end

--- Highlight style per item highlight reason (the itemHighlights keys). Returns a fresh
--- table each call for AceDB defaults.
---@return table<string, string>
function G_RLF.DefaultItemHighlightStyles()
	local styles = {}
	for key in pairs(G_RLF.DefaultItemHighlightColors()) do
		styles[key] = G_RLF.HighlightStyle.GLOW
	end
	return styles
end

---@enum G_RLF.BlizzModule
G_RLF.BlizzModule = {
	BossBanner = "BossBanner",
	LootToasts = "LootToasts",
	MoneyAlerts = "MoneyAlerts",
	LootHistory = "LootHistory",
	LootRollFrames = "LootRollFrames",
	QuestObjectiveText = "QuestObjectiveText",
	DiscoveryText = "DiscoveryText",
}

---@enum G_RLF.SupportModule
G_RLF.SupportModule = {
	Communications = "Communications",
	Logger = "Logger",
	LootDisplay = "LootDisplay",
	Notifications = "Notifications",
	OpenContainers = "OpenContainers",
	TestMode = "TestMode",
}

---@enum G_RLF.PricesEnum
G_RLF.PricesEnum = {
	None = "none",
	Vendor = "vendor",
	AH = "ah",
	VendorAH = "vendor_ah",
	AHVendor = "ah_vendor",
	Highest = "highest",
}

---@enum G_RLF.EnterAnimationType
G_RLF.EnterAnimationType = {
	NONE = "none",
	FADE = "fade",
	SLIDE = "slide",
}

---@enum G_RLF.ExitAnimationType
G_RLF.ExitAnimationType = {
	NONE = "none",
	FADE = "fade",
}

---@enum G_RLF.SlideDirection
G_RLF.SlideDirection = {
	UP = "up",
	DOWN = "down",
	LEFT = "left",
	RIGHT = "right",
}

---@enum G_RLF.WrapCharEnum
G_RLF.WrapCharEnum = {
	DEFAULT = 0,
	SPACE = 1,
	PARENTHESIS = 2,
	BRACKET = 3,
	BRACE = 4,
	ANGLE = 5,
	BAR = 6,
}

---@enum G_RLF.GameSounds
G_RLF.GameSounds = {
	LOOT_SMALL_COIN = 567428,
	-- The game plays this one for larger amounts of money.
	LOOT_LARGE_COIN = 567413,
}

--- Every sound the game can play when money is looted. The override has to silence all of
--- them: muting only the small one leaves the large one audible for bigger amounts.
---@type number[]
G_RLF.MoneyLootGameSounds = {
	G_RLF.GameSounds.LOOT_SMALL_COIN,
	G_RLF.GameSounds.LOOT_LARGE_COIN,
}

---@enum G_RLF.DefaultIcons
G_RLF.DefaultIcons = {
	MONEY = 133785,
	-- Stacked-coin family by the same artist as MONEY (gold); confirmed present
	-- on all four shipped flavors. Used to pick the icon by denomination of the
	-- accumulated total instead of always showing gold coins.
	MONEY_SILVER = 133787,
	MONEY_COPPER = 133789,
	-- 236681 (the handshake icon used everywhere else) predates achievements and is absent
	-- from TBC Anniversary (2.5.6 ships no Achievement_* icons at all); it renders as a
	-- solid green square there. 135026 (guild tabard) ships on every flavor including TBC.
	REPUTATION = G_RLF:IsTBCClassic() and 135026 or 236681,
	XP = 894556,
	PROFESSION = 133740,
	TRAVELPOINTS = 4635200,
	TRANSMOG = 3889767,
	-- INV_Misc_Bag_08; present on every shipped flavor.
	BAG_SPACE = 133633,
	-- Interface\GossipFrame\ActiveQuestIcon, the "?" of a quest in progress.
	QUEST_OBJECTIVE = 132048,
	-- INV_Misc_Map_01, for a discovered area.
	DISCOVERY = 134269,
}

G_RLF.RowBackground = {
	NONE = 0,
	GRADIENT = 1,
	TEXTURED = 2,
}

---@enum G_RLF.TextAlignment
G_RLF.TextAlignment = {
	LEFT = "LEFT",
	CENTER = "CENTER",
	RIGHT = "RIGHT",
}

---@enum G_RLF.Frames
--- Integer frame IDs.  ID 1 (MAIN) is always present and cannot be deleted.
--- Additional frames are created dynamically; IDs increment monotonically and
--- are never reused after deletion.
G_RLF.Frames = {
	MAIN = 1,
}

---@enum G_RLF.TertiaryStats
G_RLF.TertiaryStats = {
	None = 0,
	Speed = 1,
	Leech = 2,
	Avoid = 3,
	Indestructible = 4,
}

G_RLF.NotificationKeys = {
	VERSION = "RLF_NewVersion",
	WELCOME = "RLF_Welcome",
}

G_RLF.CommMessagePrefixes = {
	VERSION = "RLF_Version",
}

G_RLF.CommsMessages = {
	VERSION = G_RLF.CommMessagePrefixes.VERSION .. " %s",
}

G_RLF.VersionCompare = {
	OLDER = -1,
	SAME = 0,
	NEWER = 1,
}

-- ── Register DI entries for shared enums/constants ──────────────────────────
if G_RLF.DI then
	G_RLF.DI:Register("DefaultIcons", G_RLF.DefaultIcons)
	G_RLF.DI:Register("ItemQualEnum", G_RLF.ItemQualEnum)
end
