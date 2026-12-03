---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

G_RLF.ConfigHandlers = {}

local ConfigOptions = {}

---@class CachedFactionDetails
---@field repType RepType
---@field rank integer|string|nil
---@field standing integer
---@field rankStandingMin integer?
---@field rankStandingMax integer?

---@class RLF_DB
G_RLF.defaults = {
	---@class RLF_DBProfile
	profile = {},
	---@class RLF_DBLocale
	locale = {},
	---@class RLF_DBChar
	char = {
		migrationVersion = 0,
	},
	---@class RLF_DBGlobal
	global = {
		lastVersionLoaded = "v1.0.0",
		logger = {},
		migrationVersion = 0,
		notifications = {},
		guid = nil,
		--- Per-frame configuration table. Keyed by integer frame ID.
		--- Populated at startup by migration v8; see docs/multi-frame-design.md.
		--- The "**" wildcard provides inherited defaults for ALL frame IDs
		--- (including explicitly-written ones like frame 1). This ensures
		--- that new config keys added in future versions are automatically
		--- available without a migration. New frames default to all features
		--- disabled per Q13 in the design doc.
		---@type table<integer, RLF_FrameConfig>
		frames = {
			[G_RLF.Frames.MAIN] = {
				name = G_RLF.L["Main"],
				positioning = {
					relativePoint = "UIParent",
					anchorPoint = "BOTTOMLEFT",
					xOffset = 720,
					yOffset = 375,
					frameStrata = "MEDIUM",
				},
				sizing = {
					feedWidth = 330,
					maxRows = 10,
					rowHeight = 22,
					padding = 2,
					iconSize = 18,
				},
				styling = {
					enabledSecondaryRowText = false,
					secondaryRowTextInline = false,
					textAlignment = "LEFT",
					growUp = true,
					rowBackgroundType = 1, -- GRADIENT
					rowBackgroundTexture = "Solid",
					rowBackgroundTextureColor = { 0, 0, 0, 1 },
					rowBackgroundGradientStart = { 0.1, 0.1, 0.1, 0.8 },
					rowBackgroundGradientEnd = { 0.1, 0.1, 0.1, 0 },
					backdropInsets = { left = 0, right = 0, top = 0, bottom = 0 },
					enableRowBorder = false,
					rowBorderSize = 1,
					rowBorderColor = { 0, 0, 0, 1 },
					rowBorderClassColors = false,
					rowBorderTexture = "None",
					iconSkin = "AUTO",
					enableIconQualityBorder = true,
					useFontObjects = false,
					font = "GameFontNormalSmall",
					fontFace = "Friz Quadrata TT",
					fontSize = 10,
					secondaryFontSize = 8,
					enableTopLeftIconText = true,
					topLeftIconFontSize = 6,
					topLeftIconTextColor = { 1, 1, 1, 1 },
					topLeftIconTextUseQualityColor = true,
					fontFlags = {
						[""] = true, -- NONE
						["OUTLINE"] = false,
						["THICKOUTLINE"] = false,
						["MONOCHROME"] = false,
						-- No SLUG entry: G_RLF:FontFlagsToString derives it from
						-- the outline flags and disableSlug.
					},
					disableSlug = false,
					fontShadowColor = { 0, 0, 0, 1 },
					fontShadowOffsetX = 1,
					fontShadowOffsetY = -1,
					rowTextSpacing = 0,
				},
				animations = {
					enter = {
						type = "fade",
						duration = 0.3,
						slide = {
							direction = "left",
						},
					},
					exit = {
						disable = false,
						type = "fade",
						duration = 1,
						fadeOutDelay = 5,
					},
					hover = {
						enabled = true,
						alpha = 0.25,
						baseDuration = 0.3,
					},
					update = {
						disableHighlight = false,
						duration = 0.2,
						loop = false,
					},
					reposition = {
						duration = 0.2,
					},
					timerBar = {
						enabled = false,
						height = 2,
						yOffset = 0,
						color = { 0.5, 0.5, 0.5 },
						alpha = 0.7,
						drainDirection = "REVERSE",
					},
				},
				-- Each module adds its entry through G_RLF.ModuleSettings:Register.
				features = {},
			},
			["**"] = {
				name = "",
				interactions = {
					override = false,
					tooltips = true,
					itemClicks = true,
					rightClickDismiss = true,
					pinOnHover = true,
					rollButtons = true,
				},
				positioning = {
					relativePoint = "UIParent",
					anchorPoint = "BOTTOMLEFT",
					xOffset = 720,
					yOffset = 375,
					frameStrata = "MEDIUM",
				},
				sizing = {
					feedWidth = 330,
					maxRows = 10,
					rowHeight = 22,
					padding = 2,
					iconSize = 18,
				},
				styling = {
					enabledSecondaryRowText = false,
					secondaryRowTextInline = false,
					textAlignment = "LEFT",
					growUp = true,
					rowBackgroundType = 1, -- GRADIENT
					rowBackgroundTexture = "Solid",
					rowBackgroundTextureColor = { 0, 0, 0, 1 },
					rowBackgroundGradientStart = { 0.1, 0.1, 0.1, 0.8 },
					rowBackgroundGradientEnd = { 0.1, 0.1, 0.1, 0 },
					backdropInsets = { left = 0, right = 0, top = 0, bottom = 0 },
					enableRowBorder = false,
					rowBorderSize = 1,
					rowBorderColor = { 0, 0, 0, 1 },
					rowBorderClassColors = false,
					rowBorderTexture = "None",
					iconSkin = "AUTO",
					enableIconQualityBorder = true,
					useFontObjects = false,
					font = "GameFontNormalSmall",
					fontFace = "Friz Quadrata TT",
					fontSize = 10,
					secondaryFontSize = 8,
					enableTopLeftIconText = true,
					topLeftIconFontSize = 6,
					topLeftIconTextColor = { 1, 1, 1, 1 },
					topLeftIconTextUseQualityColor = true,
					fontFlags = {
						[""] = true, -- NONE
						["OUTLINE"] = false,
						["THICKOUTLINE"] = false,
						["MONOCHROME"] = false,
						-- No SLUG entry: G_RLF:FontFlagsToString derives it from
						-- the outline flags and disableSlug.
					},
					disableSlug = false,
					fontShadowColor = { 0, 0, 0, 1 },
					fontShadowOffsetX = 1,
					fontShadowOffsetY = -1,
					rowTextSpacing = 0,
				},
				animations = {
					enter = {
						type = "fade",
						duration = 0.3,
						slide = {
							direction = "left",
						},
					},
					exit = {
						disable = false,
						type = "fade",
						duration = 1,
						fadeOutDelay = 5,
					},
					hover = {
						enabled = true,
						alpha = 0.25,
						baseDuration = 0.3,
					},
					update = {
						disableHighlight = false,
						duration = 0.2,
						loop = false,
					},
					reposition = {
						duration = 0.2,
					},
					timerBar = {
						enabled = false,
						height = 2,
						yOffset = 0,
						color = { 0.5, 0.5, 0.5 },
						alpha = 0.7,
						drainDirection = "REVERSE",
					},
				},
				-- Each module adds its entry through G_RLF.ModuleSettings:Register.
				features = {},
			},
		},
		--- Monotonically increasing counter for the next frame ID.
		--- Never decremented or reused after a frame is deleted.
		nextFrameId = 2,
	},
}

G_RLF.options = {
	name = addonName,
	handler = ConfigOptions,
	type = "group",
	childGroups = "tree",
	args = {},
}
