--- Currency through the real public stream, Core's consumer and the frame checks.
---@diagnostic disable: need-check-nil
local assert = require("luassert")
local busted = require("busted")
local stub = busted.stub
local before_each = busted.before_each
local after_each = busted.after_each
local describe = busted.describe
local it = busted.it

local currencyModule = require("RPGLootFeed_spec._mocks.Internal.currencyModule")
local fakeCallbackHandler = require("RPGLootFeed_spec._mocks.Libs.CallbackHandler")

describe("Currency on the public stream", function()
	local ns, Currency, sent, moduleStates, libStub, originalSecureCall, originalFrameMixin

	local function load(path)
		return assert(loadfile("RPGLootFeed/" .. path))("TestAddon", ns)
	end

	before_each(function()
		sent, moduleStates = {}, {}
		libStub = stub(_G, "LibStub").returns(fakeCallbackHandler)
		originalSecureCall = _G.securecallfunction
		originalFrameMixin = _G.LootDisplayFrameMixin
		_G.securecallfunction = function(fn, ...)
			return fn(...)
		end

		ns, Currency = currencyModule()
		ns.SendMessage = function(_, _, element)
			table.insert(sent, element)
		end
		ns.WoWAPI = {
			PublicAPI = {
				IsSecretValue = function()
					return false
				end,
				GetTime = function()
					return 1
				end,
			},
			ItemLoot = {},
		}
		ns.DbAccessor.UpdateFeatureModuleState = function(_, key)
			table.insert(moduleStates, key)
		end

		load("Features/_Internals/PublicAPI.lua")
		load("Features/_Internals/PublicRenderers.lua")
		load("Features/_Internals/PublicEventRows.lua")
		load("Features/_Internals/PublicEnablement.lua")
		load("Features/Currency/CurrencyRenderer.lua")
		load("LootDisplay/LootDisplayFrame/LootDisplayFrame.lua")
		Currency.publicStream = ns.PublicStream
		Currency.currencyApi.GetCurrencyInfo = function(id)
			return {
				currencyID = id,
				description = "A currency",
				iconFileID = 123456,
				quantity = 50,
				quality = 2,
				maxQuantity = 100,
				totalEarned = 80,
			}
		end
	end)

	after_each(function()
		libStub:revert()
		_G.securecallfunction = originalSecureCall
		_G.LootDisplayFrameMixin = originalFrameMixin
	end)

	local function gain(quantity)
		Currency:CURRENCY_DISPLAY_UPDATE("CURRENCY_DISPLAY_UPDATE", 123, 50, quantity)
	end

	local function frame(id)
		return setmetatable({ frameType = id }, { __index = _G.LootDisplayFrameMixin })
	end

	--- Currency on two frames: icon and held amount on the first, neither on the second,
	--- which also uses other colors.
	local function twoFrames()
		local function settings(overrides)
			local base = {}
			for k, v in pairs(ns.db.global.currency) do
				base[k] = v
			end
			for k, v in pairs(overrides) do
				base[k] = v
			end
			return base
		end
		ns.db.global.frames = {
			[1] = { features = { currency = settings({}) } },
			[2] = {
				features = {
					currency = settings({
						enableIcon = false,
						currencyTotalTextEnabled = false,
						upperColor = { 0, 0, 1, 1 },
					}),
				},
			},
		}
	end

	it("enables the module for a subscriber", function()
		ns.PublicAPI.RegisterCallback({}, "Currency", function() end)

		assert.same({ "currency" }, moduleStates)
	end)

	it("hands a subscriber the event", function()
		local received = {}
		ns.PublicAPI.RegisterCallback({}, "Currency", function(_, event)
			table.insert(received, event)
		end)

		gain(2)

		assert.equal(1, #received)
		assert.equal(2, received[1].quantity)
		assert.equal(123, received[1].id)
		assert.equal(50, received[1].currency.total)
	end)

	it("renders one gain with each frame's own settings", function()
		twoFrames()

		gain(2)
		local first, second = sent[1].ForFrame(1), sent[1].ForFrame(2)

		assert.equal("CURRENCY_123", first.key)
		assert.is_true(first.isLink)
		assert.equal("x2", first.amountTextFn(0))
		assert.equal(123456, first.icon)
		assert.is_nil(second.icon)
		assert.equal(50, (first.itemCountFn()))
		assert.is_nil(second.itemCountFn())
		assert.equal("    <010>80 / 100|r", first.secondaryTextFn(2))
		assert.equal("    <001>80 / 100|r", second.secondaryTextFn(2))
	end)

	it("merges a later gain into the row's total", function()
		gain(2)
		gain(3)
		local row = sent[2].ForFrame(1)

		assert.equal("x5", row.amountTextFn(2))
		assert.equal(50, (row.itemCountFn(5)))
	end)

	it("keeps a denied currency off that frame alone", function()
		twoFrames()
		ns.db.global.frames[1].features.currency.ignoreCurrencyIds = { 123 }

		gain(2)

		assert.is_false(frame(1):PassesPerFrameFilters(sent[1]))
		assert.is_true(frame(2):PassesPerFrameFilters(sent[1]))
	end)

	describe("options preview", function()
		before_each(function()
			load("Features/Currency/CurrencySample.lua")
		end)

		local function preview(frameId)
			Currency:GetSampleRows(frameId, ns.db.global.frames[frameId].features)
			return sent[#sent]
		end

		it("builds a row for its own frame, rendered with that frame's settings", function()
			twoFrames()

			local first, second = preview(1), preview(2)

			assert.equal(1, first.targetFrame)
			assert.equal(2, second.targetFrame)
			assert.is_true(first.isSampleRow)
			assert.equal("Currency", first.sampleTooltipText)
			assert.equal("sample_currency", first.key)
			assert.equal("x50", first.amountTextFn(0))
			assert.equal(132279, first.icon)
			assert.is_nil(second.icon)
			assert.equal(1500, (first.itemCountFn()))
			assert.is_nil(second.itemCountFn())
			assert.equal("    <110>1500 / 3000|r", first.secondaryTextFn(50))
		end)

		it("shows a sample the frame's deny list would filter", function()
			ns.db.global.frames[1].features.currency.ignoreCurrencyIds = { 2 }

			assert.is_true(frame(1):PassesPerFrameFilters(preview(1)))
		end)

		it("shows nothing on a frame without Currency", function()
			ns.db.global.frames[1].features.currency.enabled = false

			Currency:GetSampleRows(1, ns.db.global.frames[1].features)

			assert.same({}, sent)
		end)
	end)
end)
