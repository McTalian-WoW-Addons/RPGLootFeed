local nsMocks = require("RPGLootFeed_spec._mocks.Internal.addonNamespace")
local assert = require("luassert")
local busted = require("busted")
local setup = busted.setup
local describe = busted.describe
local it = busted.it

describe("Enums", function()
	local ns

	setup(function()
		ns = nsMocks:unitLoadedAfter(nsMocks.LoadSections.UtilsList)
		assert(loadfile("RPGLootFeed/utils/Enums.lua"))("TestAddon", ns)
	end)

	describe("IsObsoleteItemClassName", function()
		it("flags the classic client's obsolete class names", function()
			assert.is_true(ns.IsObsoleteItemClassName("Jewelry (OBSOLETE)"))
			assert.is_true(ns.IsObsoleteItemClassName("Generic (OBSOLETE)"))
		end)

		it("flags a translated or full-width parenthesised name", function()
			assert.is_true(ns.IsObsoleteItemClassName("Schmuck (VERALTET)"))
			assert.is_true(ns.IsObsoleteItemClassName("珠宝\239\188\136废弃）"))
		end)

		it("does not flag a real class", function()
			for _, name in ipairs({ "Consumable", "Armor", "Trade Goods", "Item Enhancement", "Battle Pets" }) do
				assert.is_false(ns.IsObsoleteItemClassName(name), name)
			end
		end)

		it("treats a missing name as not obsolete", function()
			assert.is_false(ns.IsObsoleteItemClassName(nil))
		end)
	end)

	it("defines Expansion enum", function()
		assert.is_not_nil(ns.Expansion)
	end)

	it("defines DisableBossBanner enum", function()
		assert.is_not_nil(ns.DisableBossBanner)
	end)

	it("defines FontFlags enum", function()
		assert.is_not_nil(ns.FontFlags)
	end)

	it("includes the SLUG font flag", function()
		assert.are.equal("SLUG", ns.FontFlags.SLUG)
	end)

	it("defines ItemQualEnum enum", function()
		assert.is_not_nil(ns.ItemQualEnum)
	end)

	it("defines LogEventSource enum", function()
		assert.is_not_nil(ns.LogEventSource)
	end)

	it("defines LogLevel enum", function()
		assert.is_not_nil(ns.LogLevel)
	end)

	it("defines FeatureModule enum", function()
		assert.is_not_nil(ns.FeatureModule)
	end)

	it("defines PricesEnum enum", function()
		assert.is_not_nil(ns.PricesEnum)
	end)

	it("defines EnterAnimationType enum", function()
		assert.is_not_nil(ns.EnterAnimationType)
	end)

	it("defines ExitAnimationType enum", function()
		assert.is_not_nil(ns.ExitAnimationType)
	end)

	it("defines SlideDirection enum", function()
		assert.is_not_nil(ns.SlideDirection)
	end)

	it("defines WrapCharEnum enum", function()
		assert.is_not_nil(ns.WrapCharEnum)
	end)

	it("defines GameSounds enum", function()
		assert.is_not_nil(ns.GameSounds)
	end)

	it("defines DefaultIcons enum", function()
		assert.is_not_nil(ns.DefaultIcons)
	end)

	it("defines Frames enum", function()
		assert.is_not_nil(ns.Frames)
	end)

	it("defines TertiaryStats enum", function()
		assert.is_not_nil(ns.TertiaryStats)
	end)

	describe("DefaultIcons.REPUTATION", function()
		-- 236681 (achievement_reputation_01, the handshake icon) predates achievements and is
		-- absent from TBC Anniversary, which renders a missing texture as a solid green square.
		-- 135026 (the guild tabard) ships on every flavor, including TBC Anniversary.
		it("uses the handshake icon on flavors other than TBC Classic", function()
			local repNs = nsMocks:unitLoadedAfter(nsMocks.LoadSections.UtilsList)
			repNs.IsTBCClassic = function()
				return false
			end
			assert(loadfile("RPGLootFeed/utils/Enums.lua"))("TestAddon", repNs)
			assert.are.equal(236681, repNs.DefaultIcons.REPUTATION)
		end)

		it("uses the guild tabard icon on TBC Classic", function()
			local repNs = nsMocks:unitLoadedAfter(nsMocks.LoadSections.UtilsList)
			repNs.IsTBCClassic = function()
				return true
			end
			assert(loadfile("RPGLootFeed/utils/Enums.lua"))("TestAddon", repNs)
			assert.are.equal(135026, repNs.DefaultIcons.REPUTATION)
		end)
	end)
	describe("FeatureKeyForType", function()
		it("names the settings key of every feature, so a row can find its feature's settings", function()
			local mapNs = nsMocks:unitLoadedAfter(nsMocks.LoadSections.UtilsList)
			assert(loadfile("RPGLootFeed/utils/Enums.lua"))("TestAddon", mapNs)
			for name, featureType in pairs(mapNs.FeatureModule) do
				assert.is_string(mapNs.FeatureKeyForType[featureType], name .. " has no settings key")
			end
			assert.equal("currency", mapNs.FeatureKeyForType[mapNs.FeatureModule.Currency])
			assert.equal("profession", mapNs.FeatureKeyForType[mapNs.FeatureModule.Profession])
		end)
	end)

	describe("highlight indicator icons", function()
		it("lists every curated icon once, with an atlas", function()
			local seen = {}
			for _, icon in ipairs(ns.HighlightIconChoices) do
				assert.is_string(icon.key)
				assert.is_string(icon.atlas)
				assert.is_nil(seen[icon.key], icon.key .. " is listed twice")
				seen[icon.key] = true
			end
		end)

		it("never uses the default choice's name for a curated icon", function()
			for _, icon in ipairs(ns.HighlightIconChoices) do
				assert.not_equal(ns.HIGHLIGHT_ICON_DEFAULT, icon.key)
			end
		end)

		it("returns the picked icon's atlas", function()
			assert.equal("dungeonskull", ns.HighlightIndicatorAtlasFor("mounts", "skull"))
		end)

		it("falls back to the reason's own atlas for the default, nothing, or a retired choice", function()
			local own = ns.HighlightIndicatorAtlases.mounts
			assert.equal(own, ns.HighlightIndicatorAtlasFor("mounts", ns.HIGHLIGHT_ICON_DEFAULT))
			assert.equal(own, ns.HighlightIndicatorAtlasFor("mounts", nil))
			assert.equal(own, ns.HighlightIndicatorAtlasFor("mounts", "retired-icon"))
		end)

		it("defaults every highlight reason to its own icon", function()
			local icons = ns.DefaultItemHighlightIcons()
			for key in pairs(ns.DefaultItemHighlightColors()) do
				assert.equal(ns.HIGHLIGHT_ICON_DEFAULT, icons[key], key)
			end
		end)
	end)
end)
