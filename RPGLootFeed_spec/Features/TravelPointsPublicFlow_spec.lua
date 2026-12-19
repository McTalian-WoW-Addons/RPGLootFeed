--- TravelPoints through the real public stream, Core's consumer and the frame checks.
---@diagnostic disable: need-check-nil
local assert = require("luassert")
local busted = require("busted")
local stub = busted.stub
local before_each = busted.before_each
local after_each = busted.after_each
local describe = busted.describe
local it = busted.it

local travelPointsModule = require("RPGLootFeed_spec._mocks.Internal.travelPointsModule")
local fakeCallbackHandler = require("RPGLootFeed_spec._mocks.Libs.CallbackHandler")

describe("TravelPoints on the public stream", function()
	local ns, TravelPoints, sent, moduleStates, libStub, originalSecureCall

	local function load(path)
		return assert(loadfile("RPGLootFeed/" .. path))("TestAddon", ns)
	end

	before_each(function()
		sent, moduleStates = {}, {}
		libStub = stub(_G, "LibStub").returns(fakeCallbackHandler)
		originalSecureCall = _G.securecallfunction
		_G.securecallfunction = function(fn, ...)
			return fn(...)
		end

		ns, TravelPoints = travelPointsModule()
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
		load("Features/TravelPoints/TravelPointsRenderer.lua")
		TravelPoints.publicStream = ns.PublicStream
	end)

	after_each(function()
		libStub:revert()
		_G.securecallfunction = originalSecureCall
	end)

	--- Travel Points on two frames: the icon and one color on the first, no icon and another
	--- color on the second.
	local function twoFrames()
		local function settings(overrides)
			local base = {}
			for k, v in pairs(ns.db.global.travelPoints) do
				base[k] = v
			end
			for k, v in pairs(overrides) do
				base[k] = v
			end
			return base
		end
		ns.db.global.frames = {
			[1] = { features = { travelPoints = settings({}) } },
			[2] = { features = { travelPoints = settings({ enableIcon = false, textColor = { 0, 0, 1, 1 } }) } },
		}
	end

	local function gain()
		TravelPoints:PERKS_ACTIVITY_COMPLETED("PERKS_ACTIVITY_COMPLETED", 2)
	end

	it("enables the module for a subscriber", function()
		ns.PublicAPI.RegisterCallback({}, "TravelPoints", function() end)

		assert.same({ "travelPoints" }, moduleStates)
	end)

	it("hands a subscriber the event", function()
		local received = {}
		ns.PublicAPI.RegisterCallback({}, "TravelPoints", function(_, event)
			table.insert(received, event)
		end)

		gain()

		assert.equal(1, #received)
		assert.equal(20, received[1].quantity)
		assert.equal(30, received[1].travelPoints.progress)
	end)

	it("renders one gain with each frame's own settings", function()
		twoFrames()

		gain()
		local first, second = sent[1].ForFrame(1), sent[1].ForFrame(2)

		assert.equal("TRAVELPOINTS", first.key)
		assert.equal("Traveler's Log + 20", first.textFn(0))
		assert.equal(132278, first.icon)
		assert.is_nil(second.icon)
		assert.equal("    <101>30/150|r", first.secondaryTextFn(20))
		assert.equal("    <001>30/150|r", second.secondaryTextFn(20))
		assert.equal(1, first.r)
		assert.equal(0, second.r)
		assert.equal(1, second.b)
	end)

	it("merges a later gain into the row's total", function()
		gain()
		gain()
		local row = sent[2].ForFrame(1)

		assert.equal("Traveler's Log + 40", row.textFn(20))
	end)

	describe("options preview", function()
		before_each(function()
			load("Features/TravelPoints/TravelPointsSample.lua")
		end)

		local function preview(frameId)
			TravelPoints:GetSampleRows(frameId, ns.db.global.frames[frameId].features)
			return sent[#sent]
		end

		it("builds a row for its own frame, rendered with that frame's settings", function()
			twoFrames()

			local first, second = preview(1), preview(2)

			assert.equal(1, first.targetFrame)
			assert.equal(2, second.targetFrame)
			assert.is_true(first.isSampleRow)
			assert.equal("Travel Points", first.sampleTooltipText)
			assert.equal("sample_travel_points", first.key)
			assert.equal("Traveler's Log + 500", first.textFn(0))
			assert.equal("    <101>1250/2000|r", first.secondaryTextFn(500))
			assert.equal(132278, first.icon)
			assert.is_nil(second.icon)
		end)

		it("shows nothing on a frame without Travel Points", function()
			ns.db.global.frames[1].features.travelPoints.enabled = false

			TravelPoints:GetSampleRows(1, ns.db.global.frames[1].features)

			assert.same({}, sent)
		end)
	end)
end)
