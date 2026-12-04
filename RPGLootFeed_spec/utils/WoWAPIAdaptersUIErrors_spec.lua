local nsMocks = require("RPGLootFeed_spec._mocks.Internal.addonNamespace")
local assert = require("luassert")
local busted = require("busted")
local before_each = busted.before_each
local after_each = busted.after_each
local describe = busted.describe
local it = busted.it

describe("WoWAPI.UIErrors message names", function()
	local api, realGetGameMessageInfo

	before_each(function()
		realGetGameMessageInfo = _G.GetGameMessageInfo
		local ns = nsMocks:unitLoadedAfter(nsMocks.LoadSections.All)
		assert(loadfile("RPGLootFeed/utils/WoWAPIAdapters.lua"))("TestAddon", ns)
		api = ns.WoWAPI.UIErrors
		_G.GetGameMessageInfo = function(index)
			if index == 297 then
				return "ERR_QUEST_ADD_KILL_SII", 1, 2
			elseif index == 396 then
				return "ERR_ZONE_EXPLORED"
			elseif index > 1000 then
				error("bad index")
			end
		end
	end)

	after_each(function()
		_G.GetGameMessageInfo = realGetGameMessageInfo
	end)

	it("returns the game's name for a message type", function()
		assert.equal("ERR_QUEST_ADD_KILL_SII", api.GetMessageName(297))
	end)

	it("returns nothing for an unknown, invalid or missing type", function()
		assert.is_nil(api.GetMessageName(5))
		assert.is_nil(api.GetMessageName(5000))
		assert.is_nil(api.GetMessageName(nil))
		assert.is_nil(api.GetMessageName("297"))
	end)

	it("returns nothing on a client without the lookup", function()
		_G.GetGameMessageInfo = nil
		assert.is_nil(api.GetMessageName(297))
	end)

	it("finds this client's numbers for a set of names", function()
		assert.same({ 297, 396 }, api.FindMessageTypes({ ERR_QUEST_ADD_KILL_SII = true, ERR_ZONE_EXPLORED = true }))
		assert.same({}, api.FindMessageTypes({ ERR_NOT_A_MESSAGE = true }))
	end)
end)
