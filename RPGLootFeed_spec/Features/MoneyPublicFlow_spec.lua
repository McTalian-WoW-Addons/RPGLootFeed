--- Money through the real public stream, Core's consumer and the frame checks.
---@diagnostic disable: need-check-nil
local assert = require("luassert")
local busted = require("busted")
local stub = busted.stub
local before_each = busted.before_each
local after_each = busted.after_each
local describe = busted.describe
local it = busted.it

local moneyModule = require("RPGLootFeed_spec._mocks.Internal.moneyModule")
local fakeCallbackHandler = require("RPGLootFeed_spec._mocks.Libs.CallbackHandler")

describe("Money on the public stream", function()
	local ns, Money, seen, sent, played, moduleStates, libStub, originalSecureCall, originalFrameMixin

	local function load(path)
		return assert(loadfile("RPGLootFeed/" .. path))("TestAddon", ns)
	end

	before_each(function()
		sent, played, moduleStates = {}, {}, {}
		libStub = stub(_G, "LibStub").returns(fakeCallbackHandler)
		originalSecureCall = _G.securecallfunction
		originalFrameMixin = _G.LootDisplayFrameMixin
		_G.securecallfunction = function(fn, ...)
			return fn(...)
		end

		ns, Money, seen = moneyModule()
		ns.SendMessage = function(_, _, element)
			table.insert(sent, element)
		end
		ns.SoundService = {
			PlaySound = function(_, sound)
				table.insert(played, sound)
			end,
		}
		ns.WoWAPI.PublicAPI = {
			IsSecretValue = function()
				return false
			end,
			GetTime = function()
				return 1
			end,
		}
		ns.WoWAPI.ItemLoot = {}
		ns.DbAccessor.UpdateFeatureModuleState = function(_, key)
			table.insert(moduleStates, key)
		end
		-- No frame shows Money.
		ns.DbAccessor.IsFeatureNeededByAnyFrame = function()
			return false
		end
		ns.db.global.frames = { [1] = { features = { money = { enabled = false } } } }
		ns.db.global.money.overrideMoneyLootSound = true
		ns.db.global.money.moneyLootSound = "coin.ogg"

		load("Features/_Internals/PublicAPI.lua")
		load("Features/_Internals/PublicRenderers.lua")
		load("Features/_Internals/PublicEventRows.lua")
		load("Features/_Internals/PublicEnablement.lua")
		load("Features/Money/MoneyRenderer.lua")
		load("LootDisplay/LootDisplayFrame/LootDisplayFrame.lua")
		Money.publicStream = ns.PublicStream
	end)

	after_each(function()
		libStub:revert()
		_G.securecallfunction = originalSecureCall
		_G.LootDisplayFrameMixin = originalFrameMixin
	end)

	local function gain(copper)
		Money.startingMoney = 0
		Money.moneyApi.GetMoney = function()
			return copper
		end
		Money:PLAYER_MONEY("PLAYER_MONEY")
	end

	it("updates the module's state when a subscriber arrives and leaves", function()
		local owner = {}
		ns.PublicAPI.RegisterCallback(owner, "Money", function() end)
		ns.PublicAPI.UnregisterCallback(owner, "Money")

		assert.same({ "money", "money" }, moduleStates)
	end)

	it("covers publishing modules for an all-types subscriber, and no other type", function()
		ns.PublicAPI.RegisterCallback({}, "Experience", function() end)
		assert.same({}, moduleStates)

		ns.PublicAPI.RegisterCallback({}, ns.PublicAPI.ALL_TYPES, function() end)
		assert.same({ "money" }, moduleStates)
	end)

	it("waits for the database before updating modules", function()
		ns.db = nil

		ns.PublicAPI.RegisterCallback({}, "Money", function() end)

		assert.same({}, moduleStates)
	end)

	it("serves a subscriber with no frame: an event, no row, the game's coin sound left alone", function()
		local received = {}
		ns.PublicAPI.RegisterCallback({}, "Money", function(_, event)
			table.insert(received, event)
		end)
		assert.is_true(Money._settings:IsNeeded())

		Money:LOOT_OPENED()
		gain(12345)

		assert.equal(1, #received)
		assert.equal(12345, received[1].quantity)
		assert.equal(1, #sent)
		local frame = setmetatable({ frameType = 1 }, { __index = _G.LootDisplayFrameMixin })
		assert.is_false(frame:IsFeatureEnabled(sent[1]))
		assert.same({}, seen.muteCalls)
		assert.same({}, played)
	end)

	it("plays the override once a frame accepts the row", function()
		gain(12345)

		sent[1].onAccepted()

		assert.same({ "coin.ogg" }, played)
	end)

	it("gives spending no sound to play", function()
		Money.startingMoney = 100
		Money.moneyApi.GetMoney = function()
			return 0
		end

		Money:PLAYER_MONEY("PLAYER_MONEY")

		assert.is_nil(sent[1].onAccepted)
	end)
end)
