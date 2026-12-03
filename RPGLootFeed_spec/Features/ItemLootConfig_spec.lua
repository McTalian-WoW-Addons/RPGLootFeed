local nsMocks = require("RPGLootFeed_spec._mocks.Internal.addonNamespace")
local assert = require("luassert")
local busted = require("busted")
local describe = busted.describe
local it = busted.it
local setup = busted.setup
local before_each = busted.before_each

-- Feature defaults (ns.defaults.global.frames["**"].features.itemLoot) are
-- already covered end-to-end by RPGLootFeed_spec/config/DefaultsSnapshot_spec.lua.
-- This spec covers what that one can't: that ItemLoot.BuildConfigArgs (the
-- options-panel builder, moved from a standalone G_RLF.BuildItemLootArgs
-- function, defined in the old config/Features/ItemConfig.lua, to a method
-- on the ItemLoot module during the Features/ co-location refactor) still
-- returns a valid AceConfig options group when invoked the way
-- FeatureRegistry actually calls it: featureModule:BuildConfigArgs(frameId, order).
local useModuleSettings = require("RPGLootFeed_spec._mocks.Internal.moduleSettings")

describe("ItemLootConfig module", function()
	local ns

	setup(function()
		ns = nsMocks:unitLoadedAfter(nsMocks.LoadSections.ConfigFeaturePartyLoot)
		assert(loadfile("RPGLootFeed/config/common/common.lua"))("TestAddon", ns)

		-- ItemLootConfig.lua reads G_RLF.AuctionIntegrations lazily (inside
		-- values()/hidden() closures we don't invoke here), but declare it so
		-- the shape matches production in case future edits touch it eagerly.
		ns.AuctionIntegrations = { numActiveIntegrations = 0, activeIntegrations = {} }

		-- BuildConfigArgs asks the ItemLoot adapter for localized item class names
		-- while it builds the Item Type Durations group. Armor (4) stands in for a
		-- class this client has; Glyph (16) for one it does not.
		ns.WoWAPI = {
			ItemLoot = {
				GetItemClassName = function(classID)
					if classID == 16 then
						return nil
					end
					return "Class" .. classID
				end,
			},
		}

		-- In production, ItemLoot.lua runs before ItemLootConfig.lua (see
		-- Features/ItemLoot/ItemLoot.xml) and G_RLF.FeatureBase:new() sets
		-- G_RLF.ItemLoot to the module table as a side effect. ItemLootConfig.lua
		-- then attaches BuildConfigArgs as a method on that same table. Recreate
		-- just that hand-off here so the config file loads exactly as it does
		-- in-game, without dragging in all of ItemLoot.lua's runtime DI.
		ns.ItemLoot = { moduleName = "ItemLoot" }
		assert(loadfile("RPGLootFeed/config/DbAccessors.lua"))("TestAddon", ns)
		ns.ItemLoot._settings = useModuleSettings(ns, "ItemLoot", "itemLoot")
		assert(loadfile("RPGLootFeed/Features/ItemLoot/ItemLootConfig.lua"))("TestAddon", ns)
	end)

	it("should export BuildConfigArgs as a method on the ItemLoot module", function()
		assert.is_function(ns.ItemLoot.BuildConfigArgs)
	end)

	it("should return a valid options group from BuildConfigArgs", function()
		ns.db = {
			global = {
				frames = { [1] = { features = { itemLoot = ns.defaults.global.frames["**"].features.itemLoot } } },
				interactions = {},
			},
		}
		local group = ns.ItemLoot:BuildConfigArgs(1, 5)
		assert.is_table(group)
		assert.equal("group", group.type)
		assert.equal(5, group.order)
		assert.is_not_nil(group.name)
		assert.is_table(group.args)
		assert.is_table(group.args.enableItemLoot)
		assert.equal("toggle", group.args.enableItemLoot.type)
		assert.equal("tree", group.childGroups)
		assert.is_nil(group.args.itemLootOptions)
		assert.is_table(group.args.itemQualityFilter)
		assert.is_table(group.args.itemHighlights)
		assert.is_table(group.args.itemSounds)
	end)

	it("should set up an enabled/duration toggle pair for every item quality", function()
		ns.db = {
			global = {
				frames = { [1] = { features = { itemLoot = ns.defaults.global.frames["**"].features.itemLoot } } },
				interactions = {},
			},
		}
		local group = ns.ItemLoot:BuildConfigArgs(1, 5)
		local qualityArgs = group.args.itemQualityFilter.args
		for _, key in ipairs({
			"poor",
			"common",
			"uncommon",
			"rare",
			"epic",
			"legendary",
			"artifact",
			"heirloom",
			"wowToken",
		}) do
			assert.is_table(qualityArgs[key .. "Enabled"], "missing " .. key .. "Enabled")
			assert.is_table(qualityArgs[key .. "Duration"], "missing " .. key .. "Duration")
		end
	end)

	describe("combined price icons option (issue #615)", function()
		local group, option, itemLootCfg

		local function find(tbl, key)
			if type(tbl) ~= "table" then
				return nil
			end
			if tbl[key] ~= nil and type(tbl[key]) == "table" and tbl[key].type then
				return tbl[key]
			end
			for _, child in pairs(tbl) do
				local found = find(child, key)
				if found then
					return found
				end
			end
		end

		before_each(function()
			itemLootCfg = {}
			for k, v in pairs(ns.defaults.global.frames["**"].features.itemLoot) do
				itemLootCfg[k] = v
			end
			itemLootCfg.enabled = true
			ns.db = {
				global = { frames = { [1] = { features = { itemLoot = itemLootCfg } } }, interactions = {} },
			}
			group = ns.ItemLoot:BuildConfigArgs(1, 5)
			option = find(group.args, "combinedPriceIcons")
		end)

		it("defaults to off", function()
			assert.is_false(ns.defaults.global.frames["**"].features.itemLoot.combinedPriceIcons)
		end)

		it("exists as a toggle on the Item Loot page", function()
			assert.is_table(option)
			assert.equal("toggle", option.type)
		end)

		it("reads and writes the setting", function()
			assert.is_false(option.get())
			option.set(nil, true)
			assert.is_true(itemLootCfg.combinedPriceIcons)
		end)

		it("is only available for the two combined price modes", function()
			local modes = ns.PricesEnum
			itemLootCfg.pricesForSellableItems = modes.Vendor
			assert.is_true(option.disabled())
			itemLootCfg.pricesForSellableItems = modes.AH
			assert.is_true(option.disabled())
			itemLootCfg.pricesForSellableItems = modes.VendorAH
			assert.is_false(option.disabled())
			itemLootCfg.pricesForSellableItems = modes.AHVendor
			assert.is_false(option.disabled())
		end)

		it("is unavailable while Item Loot is disabled", function()
			itemLootCfg.pricesForSellableItems = ns.PricesEnum.VendorAH
			itemLootCfg.enabled = false
			assert.is_true(option.disabled())
		end)
	end)

	describe("tree layout", function()
		local group, itemLootCfg

		before_each(function()
			itemLootCfg = {}
			for k, v in pairs(ns.defaults.global.frames["**"].features.itemLoot) do
				itemLootCfg[k] = v
			end
			itemLootCfg.enabled = true
			ns.db = {
				global = { frames = { [1] = { features = { itemLoot = itemLootCfg } } }, interactions = {} },
			}
			group = ns.ItemLoot:BuildConfigArgs(1, 5)
		end)

		it("shows each section as its own page in the tree", function()
			assert.equal("tree", group.childGroups)
			for _, key in ipairs({
				"itemCountText",
				"itemSecondaryTextOptions",
				"itemQualityFilter",
				"itemTypeDurations",
				"itemHighlights",
				"itemSounds",
				"itemStyleOverrides",
				"itemDenyList",
			}) do
				local section = group.args[key]
				assert.is_table(section, key .. " is missing")
				assert.equal("group", section.type)
				assert.is_not_true(section.inline, key .. " should not be inline")
			end
		end)

		it("keeps the enable toggle and general controls on the group's own page", function()
			assert.equal("toggle", group.args.enableItemLoot.type)
			assert.equal("toggle", group.args.showIcon.type)
			assert.is_true(group.args.showIcon.order > group.args.enableItemLoot.order)
		end)

		it("greys out every section while Item Loot is disabled", function()
			itemLootCfg.enabled = false
			for _, key in ipairs({ "itemHighlights", "itemSounds", "itemQualityFilter", "itemDenyList" }) do
				assert.is_true(group.args[key].disabled(), key .. " should be disabled")
			end
			itemLootCfg.enabled = true
			assert.is_false(group.args.itemHighlights.disabled())
		end)
	end)

	it("explains on the quality filter that a non-zero duration overrides the show duration", function()
		ns.db = {
			global = {
				frames = { [1] = { features = { itemLoot = ns.defaults.global.frames["**"].features.itemLoot } } },
				interactions = {},
			},
		}
		local description = ns.ItemLoot:BuildConfigArgs(1, 5).args.itemQualityFilter.args.durationDescription
		assert.is_table(description)
		assert.equal("description", description.type)
		assert.is_truthy(description.name:find("override", 1, true))
	end)

	describe("item highlight colors (issue #670)", function()
		local highlightArgs, itemLootCfg

		before_each(function()
			itemLootCfg = {}
			for k, v in pairs(ns.defaults.global.frames["**"].features.itemLoot) do
				itemLootCfg[k] = v
			end
			itemLootCfg.enabled = true
			ns.db = {
				global = { frames = { [1] = { features = { itemLoot = itemLootCfg } } }, interactions = {} },
			}
			highlightArgs = ns.ItemLoot:BuildConfigArgs(1, 5).args.itemHighlights.args
		end)

		it("gives every highlight reason its own default color", function()
			local seen = {}
			for key, color in pairs(ns.DefaultItemHighlightColors()) do
				assert.is_not_nil(itemLootCfg.itemHighlights[key], key .. " is not a highlight reason")
				local id = table.concat(color, ",")
				assert.is_nil(seen[id], key .. " reuses another reason's color")
				seen[id] = true
			end
		end)

		for arg, key in pairs({
			highlightMountColor = "mounts",
			highlightLegendaryColor = "legendary",
			highlightBetterThanEquippedColor = "betterThanEquipped",
			hasTertiaryOrSocketColor = "hasTertiaryOrSocket",
			highlightQuestColor = "quest",
			highlightQuestStarterColor = "questStarter",
			highlightTransmogColor = "transmog",
		}) do
			it("has a color picker for " .. key, function()
				local option = highlightArgs[arg]
				assert.is_table(option)
				assert.equal("color", option.type)

				option.set(nil, 0.1, 0.2, 0.3)
				assert.same({ 0.1, 0.2, 0.3 }, itemLootCfg.itemHighlightColors[key])
				local r, g, b = option.get()
				assert.same({ 0.1, 0.2, 0.3 }, { r, g, b })
			end)

			it("disables the " .. key .. " picker while its highlight is off", function()
				itemLootCfg.itemHighlights[key] = true
				assert.is_false(highlightArgs[arg].disabled())
				itemLootCfg.itemHighlights[key] = false
				assert.is_true(highlightArgs[arg].disabled())
			end)
		end
	end)

	describe("item highlight styles (issue #670)", function()
		local highlightArgs, itemLootCfg

		before_each(function()
			itemLootCfg = {}
			for k, v in pairs(ns.defaults.global.frames["**"].features.itemLoot) do
				itemLootCfg[k] = v
			end
			itemLootCfg.enabled = true
			ns.db = {
				global = { frames = { [1] = { features = { itemLoot = itemLootCfg } } }, interactions = {} },
			}
			highlightArgs = ns.ItemLoot:BuildConfigArgs(1, 5).args.itemHighlights.args
		end)

		it("defaults every reason to the icon glow, so nothing changes for existing profiles", function()
			for key in pairs(ns.DefaultItemHighlightColors()) do
				assert.equal(ns.HighlightStyle.GLOW, itemLootCfg.itemHighlightStyles[key], key)
			end
		end)

		for arg, key in pairs({
			highlightMountStyle = "mounts",
			highlightLegendaryStyle = "legendary",
			highlightBetterThanEquippedStyle = "betterThanEquipped",
			hasTertiaryOrSocketStyle = "hasTertiaryOrSocket",
			highlightQuestStyle = "quest",
			highlightQuestStarterStyle = "questStarter",
			highlightTransmogStyle = "transmog",
		}) do
			it("has a style dropdown for " .. key, function()
				local option = highlightArgs[arg]
				assert.is_table(option)
				assert.equal("select", option.type)
				for _, style in pairs(ns.HighlightStyle) do
					assert.is_not_nil(option.values()[style], style .. " has no label")
				end

				option.set(nil, ns.HighlightStyle.ROW_TINT)
				assert.equal(ns.HighlightStyle.ROW_TINT, itemLootCfg.itemHighlightStyles[key])
				assert.equal(ns.HighlightStyle.ROW_TINT, option.get())
			end)

			it("disables the " .. key .. " style while its highlight is off", function()
				itemLootCfg.itemHighlights[key] = true
				assert.is_false(highlightArgs[arg].disabled())
				itemLootCfg.itemHighlights[key] = false
				assert.is_true(highlightArgs[arg].disabled())
			end)
		end
	end)

	describe("item highlight corners (issue #670)", function()
		local highlightArgs, itemLootCfg

		before_each(function()
			itemLootCfg = {}
			for k, v in pairs(ns.defaults.global.frames["**"].features.itemLoot) do
				itemLootCfg[k] = v
			end
			itemLootCfg.enabled = true
			ns.db = {
				global = { frames = { [1] = { features = { itemLoot = itemLootCfg } } }, interactions = {} },
			}
			highlightArgs = ns.ItemLoot:BuildConfigArgs(1, 5).args.itemHighlights.args
		end)

		it("defaults every reason to the top-right corner", function()
			for key in pairs(ns.DefaultItemHighlightColors()) do
				assert.equal(ns.HighlightCorner.TOPRIGHT, itemLootCfg.itemHighlightCorners[key], key)
			end
		end)

		it("defaults every reason to its own icon", function()
			for key in pairs(ns.DefaultItemHighlightColors()) do
				assert.equal(ns.HIGHLIGHT_ICON_DEFAULT, itemLootCfg.itemHighlightIcons[key], key)
			end
		end)

		it("lists each curated icon once, with a name, after the default", function()
			local values = highlightArgs.highlightMountIcon.values()
			local sorting = highlightArgs.highlightMountIcon.sorting()
			assert.equal(ns.HIGHLIGHT_ICON_DEFAULT, sorting[1])
			assert.equal(#ns.HighlightIconChoices + 1, #sorting)
			for _, icon in ipairs(ns.HighlightIconChoices) do
				assert.is_string(values[icon.key], icon.key)
				assert.is_string(icon.atlas, icon.key)
			end
		end)

		for arg, key in pairs({
			highlightMountIcon = "mounts",
			highlightLegendaryIcon = "legendary",
			highlightBetterThanEquippedIcon = "betterThanEquipped",
			hasTertiaryOrSocketIcon = "hasTertiaryOrSocket",
			highlightQuestIcon = "quest",
			highlightQuestStarterIcon = "questStarter",
			highlightTransmogIcon = "transmog",
		}) do
			it("has an icon dropdown for " .. key .. ", shown only for the indicator style", function()
				local option = highlightArgs[arg]
				assert.equal("select", option.type)
				option.set(nil, "star")
				assert.equal("star", itemLootCfg.itemHighlightIcons[key])
				assert.equal("star", option.get())
				itemLootCfg.itemHighlightStyles[key] = ns.HighlightStyle.GLOW
				assert.is_true(option.hidden())
				itemLootCfg.itemHighlightStyles[key] = ns.HighlightStyle.INDICATOR
				assert.is_false(option.hidden())
			end)
		end

		it("has an atlas for every highlight reason", function()
			for key in pairs(ns.DefaultItemHighlightColors()) do
				assert.is_string(ns.HighlightIndicatorAtlases[key], key)
			end
		end)

		it("never offers the top-left corner, which carries the item level", function()
			local values = highlightArgs.highlightMountCorner.values()
			assert.is_nil(values.TOPLEFT)
			assert.is_not_nil(values.TOPRIGHT)
		end)

		for arg, key in pairs({
			highlightMountCorner = "mounts",
			highlightLegendaryCorner = "legendary",
			highlightBetterThanEquippedCorner = "betterThanEquipped",
			hasTertiaryOrSocketCorner = "hasTertiaryOrSocket",
			highlightQuestCorner = "quest",
			highlightQuestStarterCorner = "questStarter",
			highlightTransmogCorner = "transmog",
		}) do
			it("has a corner dropdown for " .. key, function()
				local option = highlightArgs[arg]
				assert.equal("select", option.type)
				option.set(nil, ns.HighlightCorner.BOTTOMLEFT)
				assert.equal(ns.HighlightCorner.BOTTOMLEFT, itemLootCfg.itemHighlightCorners[key])
				assert.equal(ns.HighlightCorner.BOTTOMLEFT, option.get())
			end)

			it("shows the " .. key .. " corner only for the indicator style", function()
				itemLootCfg.itemHighlightStyles[key] = ns.HighlightStyle.GLOW
				assert.is_true(highlightArgs[arg].hidden())
				itemLootCfg.itemHighlightStyles[key] = ns.HighlightStyle.INDICATOR
				assert.is_false(highlightArgs[arg].hidden())
			end)
		end
	end)

	describe("junk coin option", function()
		local args, itemLootCfg

		before_each(function()
			itemLootCfg = {}
			for k, v in pairs(ns.defaults.global.frames["**"].features.itemLoot) do
				itemLootCfg[k] = v
			end
			itemLootCfg.enabled = true
			itemLootCfg.junkIndicator = { enabled = false, corner = "BOTTOMRIGHT" }
			ns.db = {
				global = {
					frames = { [1] = { features = { itemLoot = itemLootCfg } } },
					interactions = {},
					misc = { hideAllIcons = false },
				},
			}
			ns.LootDisplay = { RefreshSampleRowsIfShown = function() end }
			args = ns.ItemLoot:BuildConfigArgs(1, 5).args
		end)

		it("has a toggle that reads and writes the setting", function()
			assert.equal("toggle", args.junkIndicator.type)
			args.junkIndicator.set(nil, true)
			assert.is_true(itemLootCfg.junkIndicator.enabled)
			assert.is_true(args.junkIndicator.get())
		end)

		it("has a corner dropdown without the top left, which carries the item level", function()
			assert.equal("select", args.junkIndicatorCorner.type)
			local values = args.junkIndicatorCorner.values()
			assert.is_nil(values.TOPLEFT)
			assert.is_not_nil(values.BOTTOMRIGHT)
			args.junkIndicatorCorner.set(nil, ns.HighlightCorner.TOPRIGHT)
			assert.equal(ns.HighlightCorner.TOPRIGHT, itemLootCfg.junkIndicator.corner)
		end)

		it("greys the corner out until the coin is turned on", function()
			assert.is_true(args.junkIndicatorCorner.disabled())
			itemLootCfg.junkIndicator.enabled = true
			assert.is_false(args.junkIndicatorCorner.disabled())
		end)

		it("is unavailable when icons are hidden everywhere", function()
			ns.db.global.misc.hideAllIcons = true
			assert.is_true(args.junkIndicator.disabled())
		end)
	end)

	describe("item type durations option (issue #415)", function()
		local group, typeArgs, itemLootCfg

		before_each(function()
			itemLootCfg = {}
			for k, v in pairs(ns.defaults.global.frames["**"].features.itemLoot) do
				itemLootCfg[k] = v
			end
			itemLootCfg.itemTypeSettings = ns.DefaultItemTypeSettings()
			ns.db = {
				global = { frames = { [1] = { features = { itemLoot = itemLootCfg } } }, interactions = {} },
			}
			group = ns.ItemLoot:BuildConfigArgs(1, 5)
			typeArgs = group.args.itemTypeDurations.args
		end)

		it("has a duration range for every item class", function()
			for _, classID in ipairs(ns.ItemDurationClasses) do
				assert.is_table(typeArgs["class" .. classID], "missing class " .. classID)
				assert.equal("range", typeArgs["class" .. classID].type)
			end
		end)

		it("defaults every item class to 0 (no override)", function()
			for _, classID in ipairs(ns.ItemDurationClasses) do
				assert.equal(0, ns.defaults.global.frames["**"].features.itemLoot.itemTypeSettings[classID].duration)
			end
		end)

		it("reads and writes a class's duration", function()
			assert.equal(0, typeArgs.class4.get())
			typeArgs.class4.set(nil, 12)
			assert.equal(12, itemLootCfg.itemTypeSettings[4].duration)
			assert.equal(12, typeArgs.class4.get())
		end)

		it("hides classes the client has no name for", function()
			assert.is_false(typeArgs.class4.hidden())
			assert.is_true(typeArgs.class16.hidden())
		end)

		it("hides the obsolete classes that classic clients still list", function()
			local original = ns.WoWAPI.ItemLoot.GetItemClassName
			ns.WoWAPI.ItemLoot.GetItemClassName = function(classID)
				if classID == 3 then
					return "Jewelry (OBSOLETE)"
				elseif classID == 8 then
					return "Generic (OBSOLETE)"
				end
				return "Class" .. classID
			end
			local rebuilt = ns.ItemLoot:BuildConfigArgs(1, 5).args.itemTypeDurations.args
			assert.is_true(rebuilt.class3.hidden())
			assert.is_true(rebuilt.class8.hidden())
			assert.is_false(rebuilt.class4.hidden())
			ns.WoWAPI.ItemLoot.GetItemClassName = original
		end)

		it("names a class when the options render, even if the client could not name it at build time", function()
			local original = ns.WoWAPI.ItemLoot.GetItemClassName
			local available = false
			ns.WoWAPI.ItemLoot.GetItemClassName = function(classID)
				return available and ("Late" .. classID) or nil
			end
			local lateGroup = ns.ItemLoot:BuildConfigArgs(1, 5)
			local late = lateGroup.args.itemTypeDurations.args.class4

			assert.is_true(late.hidden())

			available = true

			assert.is_false(late.hidden())
			assert.is_truthy(late.name():find("Late4", 1, true))
			assert.is_truthy(late.desc():find("Late4", 1, true))

			ns.WoWAPI.ItemLoot.GetItemClassName = original
		end)

		it("resets every item type duration", function()
			typeArgs.class4.set(nil, 12)
			typeArgs.class0.set(nil, 5)
			typeArgs.resetItemTypeDurations.func()
			assert.equal(0, itemLootCfg.itemTypeSettings[4].duration)
			assert.equal(0, itemLootCfg.itemTypeSettings[0].duration)
		end)
	end)
end)
