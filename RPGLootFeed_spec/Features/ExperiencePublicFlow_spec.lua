--- Experience through the real public stream, Core's consumer and the frame checks.
---@diagnostic disable: need-check-nil
local assert = require("luassert")
local busted = require("busted")
local stub = busted.stub
local before_each = busted.before_each
local after_each = busted.after_each
local describe = busted.describe
local it = busted.it

local experienceModule = require("RPGLootFeed_spec._mocks.Internal.experienceModule")
local fakeCallbackHandler = require("RPGLootFeed_spec._mocks.Libs.CallbackHandler")

describe("Experience on the public stream", function()
	local ns, Xp, sent, moduleStates, libStub, originalSecureCall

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

		ns, Xp = experienceModule()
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
		load("Features/Experience/ExperienceRenderer.lua")
		Xp.publicStream = ns.PublicStream
		Xp:PLAYER_ENTERING_WORLD("PLAYER_ENTERING_WORLD")
	end)

	after_each(function()
		libStub:revert()
		_G.securecallfunction = originalSecureCall
	end)

	local function gain(current, level)
		Xp.xpApi.UnitXP = function()
			return current
		end
		Xp.xpApi.UnitLevel = function()
			return level or 2
		end
		Xp:PLAYER_XP_UPDATE("PLAYER_XP_UPDATE", "player")
	end

	--- Experience on two frames: the level and icon on the first, neither on the second,
	--- which also uses another color.
	local function twoFrames()
		local function settings(overrides)
			local base = {}
			for k, v in pairs(ns.db.global.experience) do
				base[k] = v
			end
			for k, v in pairs(overrides) do
				base[k] = v
			end
			return base
		end
		ns.db.global.frames = {
			[1] = { features = { experience = settings({}) } },
			[2] = {
				features = {
					experience = settings({
						enableIcon = false,
						showCurrentLevel = false,
						experienceTextColor = { 0, 0, 1, 1 },
					}),
				},
			},
		}
	end

	it("enables the module for a subscriber", function()
		ns.PublicAPI.RegisterCallback({}, "Experience", function() end)

		assert.same({ "experience" }, moduleStates)
	end)

	it("hands a subscriber the event", function()
		local received = {}
		ns.PublicAPI.RegisterCallback({}, "Experience", function(_, event)
			table.insert(received, event)
		end)

		gain(30)

		assert.equal(1, #received)
		assert.equal(20, received[1].quantity)
		assert.equal(30, received[1].experience.current)
		assert.equal(2, received[1].experience.level)
	end)

	it("renders one gain with each frame's own settings", function()
		twoFrames()

		gain(30)
		local first, second = sent[1].ForFrame(1), sent[1].ForFrame(2)

		assert.equal("EXPERIENCE", first.key)
		assert.equal("<101>20 XP|r", first.textFn(0))
		assert.equal("<001>20 XP|r", second.textFn(0))
		assert.equal(894556, first.icon)
		assert.is_nil(second.icon)
		assert.equal(2, (first.itemCountFn()))
		assert.is_nil(second.itemCountFn())
		assert.equal("    <101>60.00%|r", first.secondaryTextFn(20))
	end)

	it("merges a later gain into the row's total, with the latest progress", function()
		gain(20)
		gain(30)
		local row = sent[2].ForFrame(1)

		assert.equal("<101>30 XP|r", row.textFn(20))
		assert.equal("    <101>60.00%|r", row.secondaryTextFn(30))
	end)

	describe("options preview", function()
		before_each(function()
			load("Features/Experience/ExperienceSample.lua")
		end)

		local function preview(frameId)
			Xp:GetSampleRows(frameId, ns.db.global.frames[frameId].features)
			return sent[#sent]
		end

		it("builds a row for its own frame, rendered with that frame's settings", function()
			twoFrames()

			local first, second = preview(1), preview(2)

			assert.equal(1, first.targetFrame)
			assert.equal(2, second.targetFrame)
			assert.is_true(first.isSampleRow)
			assert.equal("Experience", first.sampleTooltipText)
			assert.equal("sample_xp", first.key)
			assert.equal("<101>1500 XP|r", first.textFn(0))
			assert.equal("    <101>42.00%|r", first.secondaryTextFn(1500))
			assert.equal(894556, first.icon)
			assert.is_nil(second.icon)
			assert.equal(80, (first.itemCountFn()))
			assert.is_nil(second.itemCountFn())
		end)

		it("shows nothing on a frame without Experience", function()
			ns.db.global.frames[1].features.experience.enabled = false

			Xp:GetSampleRows(1, ns.db.global.frames[1].features)

			assert.same({}, sent)
		end)
	end)
end)
