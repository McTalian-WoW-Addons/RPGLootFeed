local assert = require("luassert")
local busted = require("busted")
local before_each = busted.before_each
local describe = busted.describe
local it = busted.it

describe("LootSender.IsMe (issue #665)", function()
	local LootSender, api
	local MY_GUID = "Player-1234-ABCD1234"

	before_each(function()
		local ns = {}
		LootSender = assert(loadfile("RPGLootFeed/utils/LootSender.lua"))("TestAddon", ns)
		api = {
			UnitName = function()
				return "Mychar"
			end,
			GetUnitName = function()
				return "Mychar"
			end,
			GetPlayerGuid = function()
				return MY_GUID
			end,
		}
	end)

	it("accepts the player's own line: name and guid agree", function()
		local me, reason = LootSender.IsMe(api, "Mychar", MY_GUID)
		assert.is_true(me)
		assert.equal("guid matches", reason)
	end)

	it("rejects a same-name character on another realm, even though the name matches", function()
		-- The event's name loses its realm part, so the name alone cannot tell them apart.
		local me, reason = LootSender.IsMe(api, "Mychar-OtherRealm", "Player-9999-DEADBEEF")
		assert.is_false(me)
		assert.equal("guid differs although the name matches", reason)
	end)

	it("rejects another player when both name and guid differ", function()
		local me = LootSender.IsMe(api, "Someone", "Player-9999-DEADBEEF")
		assert.is_false(me)
	end)

	it("accepts a matching guid even when the name is not recognized", function()
		-- A name format the addon does not know (a renamed character, a new locale).
		assert.is_true(LootSender.IsMe(api, "Strangename", MY_GUID))
	end)

	it("trusts the name when the event carries no guid", function()
		local me, reason = LootSender.IsMe(api, "Mychar-Realm", nil)
		assert.is_true(me)
		assert.equal("name matches, no guid to compare", reason)
		assert.is_true(LootSender.IsMe(api, "Mychar", ""))
	end)

	it("trusts the name when the client cannot give the player's guid", function()
		api.GetPlayerGuid = function()
			return nil
		end
		assert.is_true(LootSender.IsMe(api, "Mychar", "Player-9999-DEADBEEF"))
	end)

	it("rejects an unknown name when there is no guid either", function()
		local me, reason = LootSender.IsMe(api, "Someone", nil)
		assert.is_false(me)
		assert.equal("name differs, no guid to compare", reason)
	end)

	it("matches a Forever 'First Last' sender by the full display name", function()
		api.UnitName = function()
			return "First"
		end
		api.GetUnitName = function()
			return "First Last"
		end
		assert.is_true(LootSender.IsMe(api, "First Last", nil))
	end)

	it("does not match when the sender is empty", function()
		assert.is_false(LootSender.IsMe(api, nil, nil))
		assert.is_false(LootSender.IsMe(api, "", ""))
	end)
end)
