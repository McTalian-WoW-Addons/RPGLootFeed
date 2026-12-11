---@diagnostic disable: undefined-field, need-check-nil
local assert = require("luassert")
local busted = require("busted")
local before_each = busted.before_each
local describe = busted.describe
local it = busted.it

local experienceModule = require("RPGLootFeed_spec._mocks.Internal.experienceModule")

describe("Experience module", function()
	---@type table, RLF_Experience, table
	local ns, Xp, seen

	before_each(function()
		ns, Xp, seen = experienceModule()
		Xp:PLAYER_ENTERING_WORLD("PLAYER_ENTERING_WORLD")
	end)

	describe("PLAYER_XP_UPDATE", function()
		it("publishes nothing for another unit", function()
			Xp:PLAYER_XP_UPDATE("PLAYER_XP_UPDATE", "target")

			assert.same({}, seen.published)
		end)

		it("publishes nothing when the delta is 0", function()
			Xp:PLAYER_XP_UPDATE("PLAYER_XP_UPDATE", "player")

			assert.same({}, seen.published)
		end)

		it("publishes the gain with the player's progress", function()
			Xp.xpApi.UnitXP = function()
				return 30
			end

			Xp:PLAYER_XP_UPDATE("PLAYER_XP_UPDATE", "player")

			assert.equal(1, #seen.published)
			assert.equal(20, seen.published[1].quantity)
			assert.same({ current = 30, max = 50, level = 2 }, seen.published[1].experience)
		end)

		it("publishes what carried over a level up", function()
			-- Level 2 to 3: 40 left on the old level, 10 into the new one.
			Xp.xpApi.UnitLevel = function()
				return 3
			end
			Xp.xpApi.UnitXPMax = function()
				return 100
			end

			Xp:PLAYER_XP_UPDATE("PLAYER_XP_UPDATE", "player")

			assert.equal(50, seen.published[1].quantity)
			assert.same({ current = 10, max = 100, level = 3 }, seen.published[1].experience)
		end)

		it("publishes nothing without a level", function()
			Xp.xpApi.UnitLevel = function()
				return nil
			end

			Xp:PLAYER_XP_UPDATE("PLAYER_XP_UPDATE", "player")

			assert.same({}, seen.published)
		end)
	end)

	describe("BuildEvent", function()
		it("builds the event for a gain", function()
			local event = Xp:BuildEvent(1500)

			assert.equal("Experience", event.type)
			assert.equal("EXPERIENCE", event.key)
			assert.equal(1500, event.quantity)
			assert.is_true(event.isPlayer)
			assert.equal("PLAYER_XP_UPDATE", event.source)
			assert.same({ current = 10, max = 50, level = 2 }, event.experience)
		end)

		it("returns nil for a zero or missing amount", function()
			assert.is_nil(Xp:BuildEvent(0))
			assert.is_nil(Xp:BuildEvent(nil))
		end)
	end)

	it("publishes events to subscribers", function()
		local registration = ns.FeatureRegistry.features.experience
		assert.is_true(registration.publishesEvents)
	end)
end)
