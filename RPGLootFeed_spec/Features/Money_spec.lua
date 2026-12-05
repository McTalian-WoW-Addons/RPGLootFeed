---@diagnostic disable: need-check-nil
local assert = require("luassert")
local busted = require("busted")
local before_each = busted.before_each
local describe = busted.describe
local it = busted.it
local stub = busted.stub

local moneyModule = require("RPGLootFeed_spec._mocks.Internal.moneyModule")

describe("Money", function()
	---@type table, RLF_Money, table
	local ns, Money, seen

	before_each(function()
		ns, Money, seen = moneyModule()
	end)

	describe("module lifecycle", function()
		local enabled, disabled

		local function initialize(shown, subscribed)
			ns.DbAccessor.IsFeatureNeededByAnyFrame = function()
				return shown
			end
			seen.subscribed = subscribed
			Money:OnInitialize()
		end

		before_each(function()
			enabled = stub(Money, "Enable")
			disabled = stub(Money, "Disable")
		end)

		it("is enabled while a frame shows it", function()
			initialize(true, false)
			assert.stub(enabled).was.called(1)
			assert.stub(disabled).was.not_called()
		end)

		it("is enabled for a public subscriber alone", function()
			initialize(false, true)
			assert.stub(enabled).was.called(1)
		end)

		it("is disabled with neither", function()
			initialize(false, false)
			assert.stub(disabled).was.called(1)
			assert.stub(enabled).was.not_called()
		end)
	end)

	describe("BuildEvent", function()
		it("describes a change in the player's money", function()
			assert.same({
				type = "Money",
				key = "MONEY_LOOT",
				quantity = -50000,
				isPlayer = true,
				source = "PLAYER_MONEY",
				money = { total = 950000 },
			}, Money:BuildEvent(-50000, 950000))
		end)

		it("reads the wallet when the total is not given", function()
			assert.equal(1500000, Money:BuildEvent(1).money.total)
		end)

		it("is nil without a change", function()
			assert.is_nil(Money:BuildEvent(0))
			assert.is_nil(Money:BuildEvent(nil))
		end)
	end)

	describe("muting the game's coin sound while looting", function()
		before_each(function()
			ns.db.global.money.overrideMoneyLootSound = true
		end)

		it("mutes when a loot window is about to open and when it opens", function()
			Money:LOOT_READY()
			Money:LOOT_OPENED()
			assert.same({ "begin", "begin" }, seen.muteCalls)
		end)

		it("does not touch the game's sound when the override is off", function()
			ns.db.global.money.overrideMoneyLootSound = false
			Money:LOOT_READY()
			Money:LOOT_OPENED()
			assert.same({}, seen.muteCalls)
		end)

		it("mutes when only a second frame has the override on", function()
			ns.db.global.money.overrideMoneyLootSound = false
			ns.db.global.frames[2] = { features = { money = { enabled = true, overrideMoneyLootSound = true } } }

			Money:LOOT_OPENED()

			assert.same({ "begin" }, seen.muteCalls)
		end)

		it("ignores the override of a frame that does not show Money", function()
			ns.db.global.money.overrideMoneyLootSound = false
			ns.db.global.frames[2] = { features = { money = { enabled = false, overrideMoneyLootSound = true } } }

			Money:LOOT_OPENED()

			assert.same({}, seen.muteCalls)
		end)

		it("does not touch the game's sound when no frame shows Money", function()
			ns.db.global.money.enabled = false
			seen.subscribed = true

			Money:LOOT_READY()
			Money:LOOT_OPENED()

			assert.same({}, seen.muteCalls)
		end)

		it("gives the sound back (after its tail) when the loot window closes", function()
			Money:LOOT_CLOSED()
			assert.same({ "end" }, seen.muteCalls)
		end)

		it("releases the mute when the module is disabled", function()
			Money:OnEnable()
			Money:OnDisable()
			assert.same({ "release" }, seen.muteCalls)
		end)

		it("listens for the loot window events when enabled", function()
			local registered = {}
			Money.RegisterEvent = function(_, event)
				registered[event] = true
			end
			Money:OnEnable()
			assert.is_true(registered.LOOT_OPENED)
			assert.is_true(registered.LOOT_CLOSED)
			assert.is_true(registered.LOOT_READY)
		end)

		it("skips LOOT_READY on a client that does not have it", function()
			local registered = {}
			Money.RegisterEvent = function(_, event)
				registered[event] = true
			end
			Money.moneyApi.IsValidEvent = function(event)
				return event ~= "LOOT_READY"
			end
			Money:OnEnable()
			assert.is_nil(registered.LOOT_READY)
			assert.is_true(registered.LOOT_OPENED)
		end)
	end)

	describe("PLAYER_MONEY", function()
		local function change(from, to)
			Money.startingMoney = from
			Money.moneyApi.GetMoney = function()
				return to
			end
			Money:PLAYER_MONEY("PLAYER_MONEY")
		end

		it("tracks the starting money on PLAYER_ENTERING_WORLD", function()
			Money.moneyApi.GetMoney = function()
				return 2000000
			end
			Money:PLAYER_ENTERING_WORLD("PLAYER_ENTERING_WORLD")
			assert.equal(2000000, Money.startingMoney)
		end)

		it("publishes income", function()
			change(1000000, 1050000)

			assert.equal(1, #seen.published)
			assert.equal(50000, seen.published[1].quantity)
			assert.equal(1050000, seen.published[1].money.total)
			assert.equal(1050000, Money.startingMoney)
		end)

		it("publishes spending", function()
			change(1000000, 950000)

			assert.equal(-50000, seen.published[1].quantity)
		end)

		it("publishes spending even with only income on: frames filter it", function()
			ns.db.global.money.onlyIncome = true

			change(1000000, 950000)

			assert.equal(-50000, seen.published[1].quantity)
		end)

		it("publishes nothing without a change", function()
			change(1000000, 1000000)

			assert.equal(0, #seen.published)
		end)

		it("plays no sound itself: Core plays it if a frame shows the row", function()
			ns.db.global.money.overrideMoneyLootSound = true
			ns.db.global.money.moneyLootSound = "Interface\\Sounds\\Custom.ogg"
			local played = 0
			Money.soundService.PlaySound = function()
				played = played + 1
			end

			change(1000000, 1050000)

			assert.equal(0, played)
		end)
	end)
end)
