local nsMocks = require("RPGLootFeed_spec._mocks.Internal.addonNamespace")
local assert = require("luassert")
local busted = require("busted")
local after_each = busted.after_each
local before_each = busted.before_each
local describe = busted.describe
local it = busted.it

describe("WoWAPI.ItemLoot.GetItemQualityColor", function()
	local ns, originalColorManager, originalCItem

	before_each(function()
		originalColorManager, originalCItem = _G.ColorManager, _G.C_Item
		ns = nsMocks:unitLoadedAfter(nsMocks.LoadSections.All)
		ns.WoWAPI = nil
		assert(loadfile("RPGLootFeed/utils/WoWAPIAdapters.lua"))("TestAddon", ns)
	end)

	after_each(function()
		_G.ColorManager, _G.C_Item = originalColorManager, originalCItem
	end)

	it("uses the player's overridden color from ColorManager", function()
		_G.ColorManager = {
			GetColorDataForItemQuality = function(quality)
				return { r = 0.9, g = 0.8, b = 0.7 }
			end,
		}
		_G.C_Item = {
			GetItemQualityColor = function()
				return 0.1, 0.2, 0.3, "ff0a0a0a"
			end,
		}
		local r, g, b = ns.WoWAPI.ItemLoot.GetItemQualityColor(4)
		assert.same({ 0.9, 0.8, 0.7 }, { r, g, b })
	end)

	it("falls back to C_Item when the client has no ColorManager", function()
		_G.ColorManager = nil
		_G.C_Item = {
			GetItemQualityColor = function()
				return 0.1, 0.2, 0.3, "ff0a0a0a"
			end,
		}
		local r, g, b = ns.WoWAPI.ItemLoot.GetItemQualityColor(4)
		assert.same({ 0.1, 0.2, 0.3 }, { r, g, b })
	end)

	it("falls back to C_Item for a quality ColorManager has no data for", function()
		_G.ColorManager = {
			GetColorDataForItemQuality = function()
				return nil
			end,
		}
		_G.C_Item = {
			GetItemQualityColor = function()
				return 0.1, 0.2, 0.3, "ff0a0a0a"
			end,
		}
		local r, g, b = ns.WoWAPI.ItemLoot.GetItemQualityColor(9)
		assert.same({ 0.1, 0.2, 0.3 }, { r, g, b })
	end)
end)
