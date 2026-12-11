---@diagnostic disable: need-check-nil
local assert = require("luassert")
local busted = require("busted")
local before_each = busted.before_each
local describe = busted.describe
local it = busted.it

local experienceModule = require("RPGLootFeed_spec._mocks.Internal.experienceModule")

describe("ExperienceRenderer", function()
	---@type table, RLF_Experience, table
	local ns, Xp, seen
	local config, frameConfig

	before_each(function()
		ns, Xp, seen = experienceModule()
		Xp:PLAYER_ENTERING_WORLD("PLAYER_ENTERING_WORLD")
		config = ns.db.global.experience
		frameConfig = { features = { experience = config } }
	end)

	local function event(quantity, experience)
		local e = Xp:BuildEvent(quantity or 1500)
		if experience then
			e.experience = experience
		end
		return e
	end

	local function render(e, total)
		return seen.renderers.Experience.Render(e, { total = total or 0 }, frameConfig)
	end

	it("registers for Experience events, accumulating", function()
		assert.equal(ns.ExperienceRenderer, seen.renderers.Experience)
		assert.is_nil(ns.ExperienceRenderer.mergeMode)
	end)

	it("shows the amount in the frame's color, with the icon and an epic border", function()
		local display = render(event())

		assert.equal("<101>1500 XP|r", display.text)
		assert.equal(894556, display.icon)
		assert.equal(4, display.quality)
		assert.is_nil(display.amountText)
	end)

	it("adds the row's total to the event's amount", function()
		assert.equal("<101>2000 XP|r", render(event(500), 1500).text)
	end)

	it("shows progress through the level on the second line", function()
		assert.equal("    <101>20.00%|r", render(event(10, { current = 10, max = 50, level = 2 })).secondaryText)
	end)

	it("shows no second line without progress", function()
		assert.equal("", render(event(10, { level = 2 })).secondaryText)
		assert.equal("", render(event(10, { current = 1, max = 0, level = 2 })).secondaryText)
	end)

	it("follows the frame's settings", function()
		config.experienceTextColor = { 0, 1, 0, 1 }
		config.enableIcon = false

		local display = render(event())

		assert.equal("<010>1500 XP|r", display.text)
		assert.is_nil(display.icon)
	end)

	it("hides every icon when the player asked for none", function()
		ns.db.global.misc.hideAllIcons = true

		assert.is_nil(render(event()).icon)
	end)

	it("falls back to the default color without a setting", function()
		config.experienceTextColor = nil

		assert.equal("<101>1500 XP|r", render(event()).text)
	end)

	describe("ItemCount", function()
		local function itemCount(e)
			return seen.renderers.Experience.ItemCount(e, { total = 0 }, frameConfig)
		end

		it("is the player's level with the frame's color and wrap character", function()
			local level, options = itemCount(event())

			assert.equal(2, level)
			assert.same({ color = "<0.50.50.5>", wrapChar = 2 }, options)
		end)

		it("is nothing when the frame hides the level", function()
			config.showCurrentLevel = false

			assert.is_nil(itemCount(event()))
		end)

		it("falls back to the default color without a setting", function()
			config.currentLevelColor = nil

			local _, options = itemCount(event())

			assert.equal("<0.7490.7370.012>", options.color)
		end)
	end)
end)
