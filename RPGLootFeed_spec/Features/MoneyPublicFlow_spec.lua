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

	--- Money on two frames: coins with no sound on the first, plain text accountant mode with
	--- the sound override on the second.
	local function twoFrames()
		ns.db.global.frames = {
			[1] = { features = { money = { enabled = true, enableIcon = true } } },
			[2] = {
				features = {
					money = {
						enabled = true,
						plainTextMoney = true,
						accountantMode = true,
						overrideMoneyLootSound = true,
						moneyLootSound = "second.ogg",
					},
				},
			},
		}
	end

	it("renders one published change with each frame's own settings", function()
		twoFrames()

		gain(12345)
		local first, second = sent[1].ForFrame(1), sent[1].ForFrame(2)

		assert.equal("", first.textFn())
		assert.same({ 1, 23, 45 }, { first.coinDataFn(0) })
		assert.is_not_nil(first.icon)
		assert.equal("1g 23s 45c", second.textFn())
		assert.is_nil(second.coinDataFn(0))
		assert.is_nil(second.icon)
		-- Spending afterwards, merged into the rows holding 12345.
		Money.startingMoney = 20000
		Money.moneyApi.GetMoney = function()
			return 0
		end
		Money:PLAYER_MONEY("PLAYER_MONEY")
		assert.equal("-", sent[2].ForFrame(1).textFn(12345))
		assert.equal("(76s 55c", sent[2].ForFrame(2).textFn(12345))
		assert.equal(")", sent[2].ForFrame(2).amountTextFn(12345))
	end)

	it("keeps spending off an only-income frame alone", function()
		twoFrames()
		ns.db.global.frames[1].features.money.onlyIncome = true
		Money.startingMoney = 100
		Money.moneyApi.GetMoney = function()
			return 0
		end

		Money:PLAYER_MONEY("PLAYER_MONEY")

		local function frame(id)
			return setmetatable({ frameType = id }, { __index = _G.LootDisplayFrameMixin })
		end
		assert.is_false(frame(1):PassesPerFrameFilters(sent[1]))
		assert.is_true(frame(2):PassesPerFrameFilters(sent[1]))
	end)

	it("plays the override of an accepting frame, once", function()
		twoFrames()

		gain(12345)
		assert.same({}, played)
		sent[1].onAccepted({ sent[1].ForFrame(1), sent[1].ForFrame(2) })

		assert.same({ "second.ogg" }, played)
	end)

	describe("options preview", function()
		before_each(function()
			ns.L = { Money = "Money" }
			load("Features/Money/MoneySample.lua")
		end)

		local function preview(frameId)
			Money:GetSampleRows(frameId, ns.db.global.frames[frameId].features)
			return sent[#sent]
		end

		it("builds a row for its own frame, rendered with that frame's settings", function()
			twoFrames()

			local first, second = preview(1), preview(2)

			assert.equal(1, first.targetFrame)
			assert.equal(2, second.targetFrame)
			assert.is_true(first.isSampleRow)
			assert.equal("Money", first.sampleTooltipText)
			assert.equal("", first.textFn())
			assert.same({ 1, 23, 45 }, { first.coinDataFn(0) })
			assert.is_not_nil(first.icon)
			assert.equal("1g 23s 45c", second.textFn())
			assert.is_nil(second.coinDataFn(0))
			assert.is_nil(second.icon)
		end)

		it("writes the wallet total as plain text, with no coins (#745)", function()
			twoFrames()
			ns.db.global.frames[2].features.money.showMoneyTotal = true

			local row = preview(2)

			assert.equal("123g 45s 67c", row.secondaryTextFn(row.quantity))
			assert.is_nil(row.secondaryCoinDataFn(0))
		end)

		it("plays no sound", function()
			twoFrames()

			local row = preview(2)

			assert.is_nil(row.onAccepted)
			assert.is_nil(row.ForFrame)
		end)

		it("shows nothing on a frame without Money", function()
			ns.db.global.frames[1].features.money.enabled = false

			Money:GetSampleRows(1, ns.db.global.frames[1].features)

			assert.same({}, sent)
		end)
	end)

	it("gives spending no sound to play", function()
		Money.startingMoney = 100
		Money.moneyApi.GetMoney = function()
			return 0
		end

		Money:PLAYER_MONEY("PLAYER_MONEY")

		ns.db.global.frames[1].features.money.moneyLootSound = "coin.ogg"
		ns.db.global.frames[1].features.money.overrideMoneyLootSound = true
		sent[1].onAccepted({ sent[1].ForFrame(1) })

		assert.same({}, played)
	end)
end)
