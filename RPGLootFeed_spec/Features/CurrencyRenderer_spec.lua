---@diagnostic disable: need-check-nil
local assert = require("luassert")
local busted = require("busted")
local before_each = busted.before_each
local describe = busted.describe
local it = busted.it

local currencyModule = require("RPGLootFeed_spec._mocks.Internal.currencyModule")

local LINK = "|c12345678|Hcurrency:123|h[Test Currency]|h|r"

describe("CurrencyRenderer", function()
	---@type table, RLF_Currency, table
	local ns, Currency, seen
	local config, frameConfig

	before_each(function()
		ns, Currency, seen = currencyModule()
		config = ns.db.global.currency
		frameConfig = { features = { currency = config } }
	end)

	local function event(info, quantity, displayQuantity)
		local currencyInfo =
			{ currencyID = 123, iconFileID = 123456, quantity = 5, quality = 2, maxQuantity = 0, totalEarned = 0 }
		for k, v in pairs(info or {}) do
			currencyInfo[k] = v
		end
		return Currency:BuildEvent(LINK, currencyInfo, quantity or 2, "CURRENCY_DISPLAY_UPDATE", displayQuantity)
	end

	local function render(e, total, link)
		return seen.renderers.Currency.Render(e, { total = total or 0, link = link }, frameConfig)
	end

	it("registers for Currency events, accumulating", function()
		assert.equal(ns.CurrencyRenderer, seen.renderers.Currency)
		assert.is_nil(ns.CurrencyRenderer.mergeMode)
	end)

	it("shows the link, the amount, the icon and the quality", function()
		local display = render(event())

		assert.equal(LINK, display.text)
		assert.equal("x2", display.amountText)
		assert.equal(123456, display.icon)
		assert.equal(2, display.quality)
		assert.equal("", display.secondaryText)
		assert.is_nil(display.color)
		assert.is_nil(display.onClick)
		assert.is_nil(display.sound)
	end)

	it("shows the row's stored link on a merged row", function()
		assert.equal("[First]", render(event(), 3, "[First]").text)
	end)

	it("adds the row's total to the amount", function()
		assert.equal("x7", render(event(), 5).amountText)
		assert.equal("x-3", render(event(nil, -3)).amountText)
	end)

	it("hides an amount of one unless asked to show it", function()
		assert.equal("", render(event(nil, 1)).amountText)

		ns.db.global.misc.showOneQuantity = true

		assert.equal("x1", render(event(nil, 1)).amountText)
	end)

	describe("an amount shown differently from the change", function()
		it("is shown for a new row", function()
			assert.equal("x20", render(event(nil, 2, 20)).amountText)
		end)

		it("scales the row's total when merged events share the ratio", function()
			-- The row holds 2 raw, shown as 20; three more raw is shown as 30.
			assert.equal("x50", render(event(nil, 3, 30), 2).amountText)
		end)

		it("scales the whole total by the latest event's ratio when they differ", function()
			assert.equal("x15", render(event(nil, 3, 9), 2).amountText)
		end)

		it("is left unscaled for an event with no change", function()
			local e = event(nil, 2, 20)
			e.quantity = 0

			assert.equal("x4", render(e, 4).amountText)
		end)
	end)

	it("drops the icon when the frame or Core turns icons off", function()
		config.enableIcon = false
		assert.is_nil(render(event()).icon)

		config.enableIcon = true
		ns.db.global.misc.hideAllIcons = true
		assert.is_nil(render(event()).icon)
	end)

	describe("cap line", function()
		local function cap(info)
			return render(event(info)).secondaryText
		end

		it("shows what has been earned toward the cap", function()
			assert.equal("    <100>10 / 100|r", cap({ maxQuantity = 100, totalEarned = 10 }))
		end)

		it("shows what is held when nothing counts as earned", function()
			assert.equal("    <100>5 / 100|r", cap({ maxQuantity = 100 }))
		end)

		for _, case in ipairs({
			{ "uses the lowest color under the lower threshold", 24, "<100>" },
			{ "uses the middle color at the lower threshold", 25, "<110>" },
			{ "uses the middle color under the upper threshold", 74, "<110>" },
			{ "uses the upper color at the upper threshold", 75, "<010>" },
		}) do
			it(case[1], function()
				assert.equal(
					"    " .. case[3] .. case[2] .. " / 100|r",
					cap({ maxQuantity = 100, totalEarned = case[2] })
				)
			end)
		end

		it("is empty without a cap", function()
			assert.equal("", cap({ maxQuantity = 0 }))
		end)

		it("is empty for a frame with no Currency settings", function()
			local e = event({ maxQuantity = 100 })

			assert.equal("", seen.renderers.Currency.Render(e, { total = 0 }, nil).secondaryText)
		end)
	end)

	describe("account-wide honor", function()
		local HONOR_LINK = "|c12345678|Hcurrency:1901|h[Honor]|h|r"
		local function honor()
			return Currency:BuildEvent(
				HONOR_LINK,
				{ currencyID = 1901, name = "Honor", quantity = 9000, maxQuantity = 0, totalEarned = 0 },
				10,
				"CURRENCY_DISPLAY_UPDATE"
			)
		end

		it("reads as lifetime honor", function()
			assert.equal("|c12345678|Hcurrency:1901|h[Lifetime Honor]|h|r", render(honor()).text)
		end)

		it("shows the honor level's progress, always in the lowest color", function()
			Currency.currencyApi.GetUnitHonor = function()
				return 499
			end

			assert.equal("    <100>499 / 500|r", render(honor()).secondaryText)
		end)

		it("counts the honor level beside the row", function()
			assert.equal(5, (seen.renderers.Currency.ItemCount(honor(), { total = 0 }, frameConfig)))
		end)
	end)

	describe("Ethereal Strands", function()
		it("hints at the cloak tree and opens it on click", function()
			local opened = 0
			Currency.currencyApi.GenericTraitToggle = function()
				opened = opened + 1
			end

			local display = render(event({ currencyID = 3278, maxQuantity = 100 }))
			display.onClick()

			assert.equal("    <100>5 / 100|r    (Open Cloak Tree)", display.secondaryText)
			assert.equal(1, opened)
		end)

		it("shows no hint without a cap line", function()
			assert.equal("", render(event({ currencyID = 3278 })).secondaryText)
		end)
	end)

	describe("amount held", function()
		local function count()
			return seen.renderers.Currency.ItemCount(event(), { total = 0 }, frameConfig)
		end

		it("uses the frame's color and wrap character", function()
			local held, options = count()

			assert.equal(5, held)
			assert.same({ color = "<0.50.50.5>", wrapChar = 2 }, options)
		end)

		it("is absent when the frame turns it off", function()
			config.currencyTotalTextEnabled = false

			assert.is_nil(count())
		end)
	end)
end)
