--- An ItemLoot module on a minimal namespace, for the module, renderer and flow specs.
---@diagnostic disable: need-check-nil
local assert = require("luassert")
local busted = require("busted")
local spy = busted.spy
local useModuleSettings = require("RPGLootFeed_spec._mocks.Internal.moduleSettings")

--- Build a minimal ItemInfo-like stub with sensible defaults.
--- @param overrides? table
local function makeItemInfo(overrides)
	local base = {
		itemId = 18803,
		itemName = "Finkle's Lava Dredger",
		itemQuality = 2,
		itemTexture = 123456,
		sellPrice = 10000,
		itemLevel = 60,
		itemEquipLoc = "",
		itemLink = "|cffa335ee|Hitem:18803::::::::60:::::|h[Finkle's Lava Dredger]|h|r",
		IsMount = function()
			return false
		end,
		IsLegendary = function()
			return false
		end,
		IsEligibleEquipment = function()
			return false
		end,
		IsUnusableType = function()
			return false
		end,
		IsEquippableItem = function()
			return false
		end,
		IsQuestItem = function()
			return false
		end,
		IsQuestClassItem = function()
			return false
		end,
		StartsQuest = function()
			return false
		end,
		IsAppearanceCollected = function()
			return true
		end,
		IsKeystone = function()
			return false
		end,
		HasItemRollBonus = function()
			return false
		end,
		GetDisplayQuality = function()
			return 4
		end,
		GetEquipmentTypeText = function()
			return nil
		end,
		GetItemRollText = function()
			return ""
		end,
		GetUpgradeText = function()
			return ""
		end,
	}
	if overrides then
		for k, v in pairs(overrides) do
			base[k] = v
		end
	end
	return base
end

--- A fresh namespace and ItemLoot module, with its renderer registered.
---@return table ns
---@return RLF_ItemLoot ItemLoot
---@return { published: table[], renderers: table<string, RLF_Renderer>, subscribed: boolean, sendMessageSpy: table }
local function load()
	local sendMessageSpy = spy.new(function() end)

	-- Build minimal ns from scratch – no nsMocks framework needed.
	-- Only fields actually referenced by ItemLoot.lua and LootElementBase.lua
	-- at load time or as G_RLF.X lookups in function bodies are included.
	-- G_RLF.db, G_RLF.equipSlotMap, G_RLF.AuctionIntegrations are intentionally
	-- present as runtime stubs but absent from the "captured as locals" block.
	local ItemLoot, ns
	local seen = { published = {}, renderers = {}, subscribed = false, sendMessageSpy = sendMessageSpy }
	ns = {
		-- Captured as locals by ItemLoot.lua at load time.
		ItemQualEnum = { Poor = 0, Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5 },
		FeatureModule = { ItemLoot = "ItemLoot" },
		Expansion = { CATA = 10, MOP = 11 },
		-- FeatureModule references replaced with string "ItemLoot"
		AtlasIconCoefficients = {},
		PricesEnum = {
			Vendor = "Vendor",
			AH = "AH",
			VendorAH = "VendorAH",
			AHVendor = "AHVendor",
			Highest = "Highest",
		},
		DbAccessor = {
			Styling = function(_, _)
				return { secondaryFontSize = 12 }
			end,
			IsFeatureNeededByAnyFrame = function()
				return true
			end,
			AnyFeatureConfig = function(_, featureKey)
				if featureKey == "itemLoot" then
					return ns.db.global.item
				end
				return nil
			end,
			Animations = function(_, frameId)
				return ns.db.global.animations
			end,
		},
		Frames = { MAIN = "MAIN" },
		-- Log methods for LootElementBase and FeatureBase logging injections
		LogDebug = spy.new(function() end),
		LogInfo = spy.new(function() end),
		LogWarn = spy.new(function() end),
		LogError = spy.new(function() end),
		RGBAToHexFormat = function()
			return "|cFFFFFFFF"
		end,
		SendMessage = sendMessageSpy,
		-- ItemInfo stub: default returns nil (item not in cache).
		-- Tests that exercise loot paths override ns.ItemInfo.new directly.
		ItemInfo = {
			new = function()
				return nil
			end,
		},
		TertiaryStats = { None = 0, Speed = 1 },
		HighlightStyle = { GLOW = "glow", INDICATOR = "indicator" },
		HighlightCorner = { TOPRIGHT = "TOPRIGHT", BOTTOMRIGHT = "BOTTOMRIGHT" },
		HighlightIndicatorAtlases = { mounts = "hud-microbutton-mounts-up", legendary = "questlegendary" },
		-- The real icon lookup, so the choice-to-atlas rules are the shipped ones.
		HighlightIndicatorAtlasFor = (function()
			local enums = require("RPGLootFeed_spec._mocks.Internal.addonNamespace"):unitLoadedAfter(
				require("RPGLootFeed_spec._mocks.Internal.addonNamespace").LoadSections.UtilsList
			)
			assert(loadfile("RPGLootFeed/utils/Enums.lua"))("TestAddon", enums)
			return enums.HighlightIndicatorAtlasFor
		end)(),
		-- Runtime lookups inside function bodies (not captured as locals).
		equipSlotMap = { INVTYPE_HEAD = 1, INVTYPE_CHEST = 5 },
		AuctionIntegrations = {
			activeIntegration = {
				GetAHPrice = function()
					return nil
				end,
			},
		},
		db = {
			global = {
				animations = { exit = { fadeOutDelay = 3 } },
				item = {
					enabled = true,
					enableIcon = true,
					itemQualitySettings = {
						[0] = { enabled = true, duration = 0 },
						[1] = { enabled = true, duration = 0 },
						[2] = { enabled = true, duration = 3 },
						[3] = { enabled = true, duration = 3 },
						[4] = { enabled = true, duration = 3 },
						[5] = { enabled = true, duration = 3 },
					},
					textStyleOverrides = {
						quest = { enabled = false, color = { 1, 0.82, 0, 1 } },
					},
					pricesForSellableItems = "Vendor",
					vendorIconTexture = "Interface/Icons/inv_misc_coin_01",
					auctionHouseIconTexture = "Interface/Icons/inv_misc_coin_02",
					sounds = {
						mounts = { enabled = false, sound = "" },
						legendary = { enabled = false, sound = "" },
						betterThanEquipped = { enabled = false, sound = "" },
						transmog = { enabled = false, sound = "" },
					},
					itemHighlights = {
						mounts = false,
						legendary = false,
						betterThanEquipped = false,
						quest = false,
						questStarter = false,
						hasTertiaryOrSocket = false,
						transmog = false,
					},
					itemHighlightColors = {
						mounts = { 0.64, 0.21, 0.93 },
						legendary = { 1, 0.5, 0 },
						hasTertiaryOrSocket = { 0, 0.8, 1 },
						quest = { 1, 0.82, 0 },
						questStarter = { 1, 1, 0.35 },
					},
					itemHighlightStyles = {
						mounts = "rowTint",
						legendary = "glow",
						quest = "glow",
						questStarter = "glow",
					},
					itemCountTextEnabled = false,
					itemCountTextColor = { 1, 1, 1, 1 },
					itemCountTextWrapChar = nil,
				},
				misc = {
					hideAllIcons = false,
					showOneQuantity = false,
				},
			},
		},
	}

	-- Load real LootElementBase so elements are fully constructed.
	assert(loadfile("RPGLootFeed/Features/_Internals/LootElementBase.lua"))("TestAddon", ns)
	assert(loadfile("RPGLootFeed/utils/LootSender.lua"))("TestAddon", ns)
	assert(loadfile("RPGLootFeed/utils/FeatureRegistry.lua"))("TestAddon", ns)
	assert.is_not_nil(ns.LootElementBase)

	-- Setup minimal DI container so FeatureBase mock resolves deps.
	ns.DI = {
		registry = {},
		Register = function(self, k, v)
			self.registry[k] = v
		end,
		Resolve = function(self, k)
			return self.registry[k]
		end,
	}
	ns.DI:Register("LootElementBase", ns.LootElementBase)
	ns.DI:Register("ItemQualEnum", ns.ItemQualEnum)
	ns.DI:Register("ItemInfo", ns.ItemInfo)
	ns.DI:Register("IsRetail", function()
		return false
	end)

	-- WoWAPI adapter injected via DI
	local defaultAdapter = {
		GetExpansionLevel = function()
			return 0
		end,
		UnitName = function()
			return "Player"
		end,
		GetUnitName = function()
			return "Player"
		end,
		UnitClass = function()
			return "Warrior", "WARRIOR"
		end,
		UnitLevel = function()
			return 60
		end,
		IssecretValue = function()
			return false
		end,
		GetPlayerGuid = function()
			return "Player-1234-ABCD1234"
		end,
		GetInventoryItemLink = function()
			return nil
		end,
		GetItemQualityColor = function()
			return 1, 1, 1
		end,
		GetCoinTextureString = function(p)
			return tostring(p)
		end,
		GetGoldAmountSymbol = function()
			return "g"
		end,
		GetSilverAmountSymbol = function()
			return "s"
		end,
		GetCopperAmountSymbol = function()
			return "c"
		end,
		CreateAtlasMarkup = function(icon)
			return "[" .. icon .. "]"
		end,
		HasAtlas = function()
			return false
		end,
		GetAHPrice = function()
			return nil
		end,
		GetItemInfo = function()
			return nil
		end,
		GetItemIDForItemInfo = function()
			return 18803
		end,
		GetItemCount = function()
			return 1
		end,
		GetItemStatDelta = function()
			return {}
		end,
	}
	ns.DI:Register("WoWAPI.ItemLoot", defaultAdapter)

	-- Mock FeatureBase – returns a minimal stub module so ItemLoot tests
	-- are completely independent of AceAddon plumbing.  The stub resolves
	-- DI dependencies and injects logging methods.
	ns.FeatureBase = {
		new = function(_, name, depsOrMixin, ...)
			local deps = {}
			local mixins = {}
			if type(depsOrMixin) == "table" then
				deps = depsOrMixin
				mixins = { ... }
			else
				mixins = { depsOrMixin, ... }
			end

			local module = {
				moduleName = name,
				Enable = function() end,
				Disable = function() end,
				IsEnabled = function()
					return true
				end,
				RegisterEvent = function() end,
				UnregisterEvent = function() end,
				RegisterBucketEvent = function() end,
				UnregisterBucket = function() end,
			}

			-- Resolve DI dependencies from ns.DI
			for fieldName, depName in pairs(deps.di or {}) do
				module[fieldName] = ns.DI and ns.DI:Resolve(depName)
			end

			-- Inject logging that delegates to ns logging spies
			if deps.logging then
				module.LogDebug = function(self, msg, src, typ, ...)
					(ns.LogDebug or function() end)(msg, src or "TestAddon", typ or self.moduleName, ...)
				end
				module.LogInfo = function(self, msg, src, typ, ...)
					(ns.LogInfo or function() end)(msg, src or "TestAddon", typ or self.moduleName, ...)
				end
				module.LogWarn = function(self, msg, src, typ, ...)
					(ns.LogWarn or function() end)(msg, src or "TestAddon", typ or self.moduleName, ...)
				end
				module.LogError = function(self, msg, src, typ, ...)
					(ns.LogError or function() end)(msg, src or "TestAddon", typ or self.moduleName, ...)
				end
			end

			return module
		end,
	}

	-- Load ItemLoot – all external dependency locals are captured from ns
	-- at load time via DI.
	useModuleSettings(ns, "ItemLoot", "itemLoot")
	ItemLoot = assert(loadfile("RPGLootFeed/Features/ItemLoot/ItemLoot.lua"))("TestAddon", ns)

	-- Per-test adapter overrides: reset to defaults each test.
	-- Tests override individual methods on this table as needed.
	ItemLoot.itemLootApi = {
		GetExpansionLevel = function()
			return 0
		end,
		UnitName = function()
			return "Player"
		end,
		GetUnitName = function()
			return "Player"
		end,
		UnitClass = function()
			return "Warrior", "WARRIOR"
		end,
		UnitLevel = function()
			return 60
		end,
		IssecretValue = function()
			return false
		end,
		GetPlayerGuid = function()
			return "Player-1234-ABCD1234"
		end,
		GetInventoryItemLink = function()
			return nil
		end,
		GetItemQualityColor = function()
			return 1, 1, 1
		end,
		GetCoinTextureString = function(p)
			return tostring(p)
		end,
		GetGoldAmountSymbol = function()
			return "g"
		end,
		GetSilverAmountSymbol = function()
			return "s"
		end,
		GetCopperAmountSymbol = function()
			return "c"
		end,
		CreateAtlasMarkup = function(icon)
			return "[" .. icon .. "]"
		end,
		HasAtlas = function()
			return false
		end,
		GetAHPrice = function()
			return nil
		end,
		GetItemInfo = function()
			return nil
		end,
		GetItemIDForItemInfo = function()
			return 18803
		end,
		GetItemCount = function()
			return 1
		end,
		GetItemStatDelta = function()
			return {}
		end,
	}

	-- FeatureBase puts each module on the namespace.
	ns.ItemLoot = ItemLoot
	ns.PublicAPI = {
		HasSubscribers = function()
			return seen.subscribed
		end,
		RegisterRenderer = function(eventType, renderer)
			seen.renderers[eventType] = renderer
			return true
		end,
	}
	ItemLoot.publicStream = {
		Publish = function(_, event)
			table.insert(seen.published, event)
			return true
		end,
	}
	assert(loadfile("RPGLootFeed/Features/ItemLoot/ItemLootRenderer.lua"))("TestAddon", ns)
	assert(loadfile("RPGLootFeed/Features/ItemLoot/Register.lua"))("TestAddon", ns)

	return ns, ItemLoot, seen
end

return { load = load, makeItemInfo = makeItemInfo }
