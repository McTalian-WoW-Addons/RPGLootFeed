---@diagnostic disable: need-check-nil
local assert = require("luassert")
local busted = require("busted")
local before_each = busted.before_each
local describe = busted.describe
local it = busted.it

local moneyModule = require("RPGLootFeed_spec._mocks.Internal.moneyModule")

describe("MoneyRenderer", function()
	---@type table, RLF_Money, table
	local ns, Money, seen
	local config, frameConfig

	before_each(function()
		ns, Money, seen = moneyModule()
		config = ns.db.global.money
		frameConfig = { features = { money = config } }
	end)

	--- Render an event of `quantity` copper onto a row already holding `total`.
	local function render(quantity, total)
		local event = Money:BuildEvent(quantity)
		return seen.renderers.Money.Render(event, { total = total or 0 }, frameConfig)
	end

	it("registers for Money events, accumulating", function()
		assert.equal(ns.MoneyRenderer, seen.renderers.Money)
		assert.is_nil(ns.MoneyRenderer.mergeMode)
		assert.is_nil(ns.MoneyRenderer.ItemCount)
	end)

	it("draws an amount as coins, leaving the primary text empty", function()
		local display = render(50000, 25000)

		assert.equal("", display.text)
		assert.same({ gold = 7, silver = 50, copper = 0 }, display.coins)
		assert.equal("", display.amountText)
		assert.equal(0, display.quality)
		assert.is_nil(display.isLink)
	end)

	it("signs a negative amount and colors it red", function()
		local display = render(-50000)

		assert.equal("-", display.text)
		assert.same({ gold = 5, silver = 0, copper = 0 }, display.coins)
		assert.same({ 1, 0, 0, 1 }, display.color)
	end)

	it("colors by the row's new total, not the event's own sign", function()
		assert.same({ 1, 0, 0, 1 }, render(30000, -100000).color)
		assert.same({ 1, 1, 1, 1 }, render(-50000, 200000).color)
	end)

	describe("wallet total", function()
		local function wallet(copper)
			Money.moneyApi.GetMoney = function()
				return copper
			end
			return render(50000)
		end

		before_each(function()
			config.showMoneyTotal = true
		end)

		it("keeps the second line with a space and draws the wallet as coins", function()
			local display = wallet(1500000)

			assert.equal(" ", display.secondaryText)
			assert.same({ gold = 150, silver = 0, copper = 0 }, display.secondaryCoins)
		end)

		it("shows the total the event carries", function()
			local event = Money:BuildEvent(1, 12345)
			local display = seen.renderers.Money.Render(event, { total = 0 }, frameConfig)

			assert.same({ gold = 1, silver = 23, copper = 45 }, display.secondaryCoins)
		end)

		it("reads the wallet for an event without one", function()
			local event = Money:BuildEvent(1)
			event.money = nil

			assert.equal(150, seen.renderers.Money.Render(event, { total = 0 }, frameConfig).secondaryCoins.gold)
		end)

		it("is empty when the total is off", function()
			config.showMoneyTotal = false

			local display = wallet(1500000)

			assert.equal("", display.secondaryText)
			assert.is_nil(display.secondaryCoins)
		end)

		for _, case in ipairs({
			{ "drops silver and copper over 1000g", 15235678, { gold = 1523, silver = 0, copper = 0 } },
			{ "keeps full precision under 1000g", 9876543, { gold = 987, silver = 65, copper = 43 } },
			{ "keeps exactly 1000g", 10000000, { gold = 1000, silver = 0, copper = 0 } },
			{ "truncates 1000g 1c", 10000001, { gold = 1000, silver = 0, copper = 0 } },
		}) do
			it(case[1], function()
				config.abbreviateTotal = false

				assert.same(case[3], wallet(case[2]).secondaryCoins)
			end)
		end

		it("abbreviates gold from 1000g when asked", function()
			config.abbreviateTotal = true

			assert.equal("2.50K", wallet(25000000).secondaryCoins.goldText)
			assert.equal("25.00K", wallet(250000000).secondaryCoins.goldText)
			assert.equal("2.51K", wallet(25123456).secondaryCoins.goldText)
			assert.is_nil(wallet(9876543).secondaryCoins.goldText)
		end)

		it("does not abbreviate when off", function()
			config.abbreviateTotal = false

			assert.is_nil(wallet(25000000).secondaryCoins.goldText)
		end)
	end)

	describe("plain text", function()
		before_each(function()
			config.plainTextMoney = true
		end)

		it("writes the amount and draws no coins", function()
			local display = render(50000)

			assert.equal("5g 0s 0c", display.text)
			assert.is_nil(display.coins)
		end)

		it("writes the wallet total and draws no coins for it", function()
			local display = render(50000)

			assert.equal("150g 0s 0c", display.secondaryText)
			assert.is_nil(display.secondaryCoins)
		end)

		it("colors each denomination when asked", function()
			config.plainTextMoneyColored = true

			assert.equal("|cffffd7005g|r |cffc7c7cf0s|r |cffeda55f0c|r", render(50000).text)
		end)

		it("truncates and abbreviates the wallet total", function()
			config.abbreviateTotal = true
			Money.moneyApi.GetMoney = function()
				return 25123456
			end

			assert.equal("2.51Kg", render(50000).secondaryText)
		end)
	end)

	describe("accountant mode", function()
		before_each(function()
			config.accountantMode = true
		end)

		it("leaves a positive amount plain", function()
			local display = render(50000)

			assert.equal("", display.text)
			assert.equal("", display.amountText)
		end)

		it("wraps a negative amount in parentheses instead of a minus", function()
			local display = render(-50000)

			assert.equal("(", display.text)
			assert.equal(")", display.amountText)
			assert.same({ gold = 5, silver = 0, copper = 0 }, display.coins)
		end)

		it("drops the parentheses when the row's total turns positive", function()
			local display = render(-50000, 100000)

			assert.equal("", display.text)
			assert.equal("", display.amountText)
		end)

		it("puts a plain text amount inside them", function()
			config.plainTextMoney = true

			local display = render(-50000)

			assert.equal("(5g 0s 0c", display.text)
			assert.equal(")", display.amountText)
		end)
	end)

	describe("icon", function()
		for _, case in ipairs({
			{ "copper below the silver boundary", 99, 0, "MONEY_COPPER" },
			{ "silver at the silver boundary", 100, 0, "MONEY_SILVER" },
			{ "silver below the gold boundary", 9999, 0, "MONEY_SILVER" },
			{ "gold at the gold boundary", 10000, 0, "MONEY" },
			{ "silver as the running total crosses 100c", 60, 50, "MONEY_SILVER" },
			{ "gold as the running total crosses 1g", 9950, 100, "MONEY" },
			{ "the size of a loss, not its sign", -150, 200, "MONEY_COPPER" },
			{ "gold for a large loss", -15000, 0, "MONEY" },
		}) do
			it("is " .. case[1], function()
				assert.equal(ns.DefaultIcons[case[4]], render(case[2], case[3]).icon)
			end)
		end

		it("is absent when the feature turns icons off", function()
			config.enableIcon = false

			assert.is_nil(render(50000).icon)
		end)

		it("is absent when all icons are hidden", function()
			ns.db.global.misc.hideAllIcons = true

			assert.is_nil(render(50000).icon)
		end)
	end)

	describe("sound", function()
		before_each(function()
			config.overrideMoneyLootSound = true
			config.moneyLootSound = "Interface\\Sounds\\Custom.ogg"
		end)

		it("is the override for income", function()
			assert.equal("Interface\\Sounds\\Custom.ogg", render(50000).sound)
		end)

		it("is none for spending", function()
			assert.is_nil(render(-50000).sound)
		end)

		it("is none with the override off", function()
			config.overrideMoneyLootSound = false

			assert.is_nil(render(50000).sound)
		end)
	end)

	it("renders one event differently for two frames' settings", function()
		local plain = {
			features = {
				money = {
					accountantMode = true,
					plainTextMoney = true,
					showMoneyTotal = false,
					enableIcon = false,
					overrideMoneyLootSound = true,
					moneyLootSound = "coin.ogg",
				},
			},
		}
		local event = Money:BuildEvent(-50000)

		local coins = seen.renderers.Money.Render(event, { total = 0 }, frameConfig)
		local text = seen.renderers.Money.Render(event, { total = 0 }, plain)

		assert.equal("-", coins.text)
		assert.equal("", coins.amountText)
		assert.is_not_nil(coins.coins)
		assert.is_not_nil(coins.icon)
		assert.equal("(5g 0s 0c", text.text)
		assert.equal(")", text.amountText)
		assert.is_nil(text.coins)
		assert.is_nil(text.icon)
		assert.equal("", text.secondaryText)
	end)

	it("takes nothing from a frame other than the one it renders for", function()
		config.plainTextMoney = true

		local display = seen.renderers.Money.Render(Money:BuildEvent(50000), { total = 0 }, { features = {} })

		assert.is_not_nil(display.coins)
	end)
end)
