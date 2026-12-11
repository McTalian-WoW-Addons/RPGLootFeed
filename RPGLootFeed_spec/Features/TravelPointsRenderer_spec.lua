---@diagnostic disable: need-check-nil
local assert = require("luassert")
local busted = require("busted")
local before_each = busted.before_each
local describe = busted.describe
local it = busted.it

local travelPointsModule = require("RPGLootFeed_spec._mocks.Internal.travelPointsModule")

describe("TravelPointsRenderer", function()
	---@type table, RLF_TravelPoints, table
	local ns, TravelPoints, seen
	local config, frameConfig

	before_each(function()
		ns, TravelPoints, seen = travelPointsModule()
		TravelPoints:PERKS_ACTIVITY_COMPLETED("PERKS_ACTIVITY_COMPLETED", 2)
		config = ns.db.global.travelPoints
		frameConfig = { features = { travelPoints = config } }
	end)

	local function render(event, total)
		return seen.renderers.TravelPoints.Render(event, { total = total or 0 }, frameConfig)
	end

	it("registers for TravelPoints events, accumulating", function()
		assert.equal(ns.TravelPointsRenderer, seen.renderers.TravelPoints)
		assert.is_nil(ns.TravelPointsRenderer.mergeMode)
	end)

	it("shows the label and points, the progress, the icon and the frame's color", function()
		local display = render(seen.published[1])

		assert.equal("Traveler's Log + 20", display.text)
		assert.equal("    <101>30/150|r", display.secondaryText)
		assert.equal(132278, display.icon)
		assert.equal(1, display.quality)
		assert.same({ 1, 0, 1, 1 }, display.color)
	end)

	it("adds the row's total to the event's points", function()
		assert.equal("Traveler's Log + 70", render(seen.published[1], 50).text)
	end)

	it("shows no second line without progress", function()
		local event = TravelPoints:BuildEvent(5)
		event.travelPoints = { activityId = 3 }

		assert.equal("", render(event).secondaryText)
		event.travelPoints = nil
		assert.equal("", render(event).secondaryText)
	end)

	it("follows the frame's settings", function()
		config.textColor = { 0, 1, 0, 1 }
		config.enableIcon = false

		local display = render(seen.published[1])

		assert.equal("    <010>30/150|r", display.secondaryText)
		assert.same({ 0, 1, 0, 1 }, display.color)
		assert.is_nil(display.icon)
	end)

	it("hides every icon when the player asked for none", function()
		ns.db.global.misc.hideAllIcons = true

		assert.is_nil(render(seen.published[1]).icon)
	end)

	it("falls back to the default color without a setting", function()
		config.textColor = nil

		assert.same({ 1, 0.988, 0.498, 1 }, render(seen.published[1]).color)
	end)
end)
