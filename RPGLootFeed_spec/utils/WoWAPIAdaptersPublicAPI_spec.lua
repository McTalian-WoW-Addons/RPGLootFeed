local nsMocks = require("RPGLootFeed_spec._mocks.Internal.addonNamespace")
local assert = require("luassert")
local busted = require("busted")
local after_each = busted.after_each
local before_each = busted.before_each
local describe = busted.describe
local it = busted.it

describe("WoWAPI.PublicAPI.IsSecretValue", function()
	local ns, original

	before_each(function()
		original = _G.issecretvalue
		ns = nsMocks:unitLoadedAfter(nsMocks.LoadSections.All)
		ns.WoWAPI = nil
		assert(loadfile("RPGLootFeed/utils/WoWAPIAdapters.lua"))("TestAddon", ns)
	end)

	after_each(function()
		_G.issecretvalue = original
	end)

	it("asks issecretvalue", function()
		_G.issecretvalue = function(value)
			return value == "hidden"
		end
		assert.is_true(ns.WoWAPI.PublicAPI.IsSecretValue("hidden"))
		assert.is_false(ns.WoWAPI.PublicAPI.IsSecretValue("plain"))
	end)

	it("is false on a client without issecretvalue", function()
		_G.issecretvalue = nil
		assert.is_false(ns.WoWAPI.PublicAPI.IsSecretValue("anything"))
	end)
end)
