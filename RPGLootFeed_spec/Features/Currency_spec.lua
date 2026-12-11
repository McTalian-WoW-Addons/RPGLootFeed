---@diagnostic disable: need-check-nil
local assert = require("luassert")
local match = require("luassert.match")
local busted = require("busted")
local before_each = busted.before_each
local describe = busted.describe
local it = busted.it
local spy = busted.spy
local stub = busted.stub

local currencyModule = require("RPGLootFeed_spec._mocks.Internal.currencyModule")

describe("Currency Module", function()
	local _ = match._
	---@type RLF_Currency, table
	local CurrencyModule, ns, sendMessageSpy

	local published

	before_each(function()
		local seen
		ns, CurrencyModule, seen = currencyModule()
		published = seen.published
		sendMessageSpy = spy.new(function() end)
		CurrencyModule.publicStream = {
			Publish = function(_, event)
				sendMessageSpy(event)
				table.insert(published, event)
				return true
			end,
		}
	end)

	-- ── Lifecycle ──────────────────────────────────────────────────────────────

	describe("Lifecycle event handlers", function()
		it("OnInitialize enables when any frame needs currency and expansion >= WOTLK", function()
			ns.DbAccessor.IsFeatureNeededByAnyFrame = function()
				return true
			end
			CurrencyModule.currencyApi.GetExpansionLevel = function()
				return 3 -- WOTLK
			end
			local spyEnable = spy.on(CurrencyModule, "Enable")
			local spyDisable = spy.on(CurrencyModule, "Disable")
			CurrencyModule:OnInitialize()
			assert.spy(spyEnable).was.called(1)
			assert.spy(spyDisable).was_not.called()
		end)

		it("OnInitialize disables when no frame needs currency", function()
			ns.DbAccessor.IsFeatureNeededByAnyFrame = function()
				return false
			end
			CurrencyModule.currencyApi.GetExpansionLevel = function()
				return 3
			end
			local spyEnable = spy.on(CurrencyModule, "Enable")
			local spyDisable = spy.on(CurrencyModule, "Disable")
			CurrencyModule:OnInitialize()
			assert.spy(spyEnable).was_not.called()
			assert.spy(spyDisable).was.called(1)
		end)

		it("OnInitialize disables when expansion < WOTLK", function()
			ns.DbAccessor.IsFeatureNeededByAnyFrame = function()
				return true
			end
			CurrencyModule.currencyApi.GetExpansionLevel = function()
				return 2 -- TBC
			end
			local spyEnable = spy.on(CurrencyModule, "Enable")
			local spyDisable = spy.on(CurrencyModule, "Disable")
			CurrencyModule:OnInitialize()
			assert.spy(spyEnable).was_not.called()
			assert.spy(spyDisable).was.called(1)
		end)

		it("OnInitialize enables on WoW Forever despite expansion 0", function()
			CurrencyModule.isRetail = function()
				return true
			end
			CurrencyModule.isForever = function()
				return true
			end
			ns.DbAccessor.IsFeatureNeededByAnyFrame = function()
				return true
			end
			CurrencyModule.currencyApi.GetExpansionLevel = function()
				return 0
			end
			local spyEnable = spy.on(CurrencyModule, "Enable")
			local spyDisable = spy.on(CurrencyModule, "Disable")
			CurrencyModule:OnInitialize()
			assert.spy(spyEnable).was.called(1)
			assert.spy(spyDisable).was_not.called()
		end)

		it("OnEnable registers only CURRENCY_DISPLAY_UPDATE on WoW Forever", function()
			CurrencyModule.isRetail = function()
				return true
			end
			CurrencyModule.isForever = function()
				return true
			end
			CurrencyModule.currencyApi.GetExpansionLevel = function()
				return 0
			end
			local spyReg = spy.on(CurrencyModule, "RegisterEvent")
			CurrencyModule:OnEnable()
			assert.spy(spyReg).was.called(1)
			assert.spy(spyReg).was.called_with(_, "CURRENCY_DISPLAY_UPDATE")
		end)

		it("OnDisable unregisters only CURRENCY_DISPLAY_UPDATE on WoW Forever", function()
			CurrencyModule.isRetail = function()
				return true
			end
			CurrencyModule.isForever = function()
				return true
			end
			CurrencyModule.currencyApi.GetExpansionLevel = function()
				return 0
			end
			local spyUnreg = spy.on(CurrencyModule, "UnregisterEvent")
			CurrencyModule:OnDisable()
			assert.spy(spyUnreg).was.called(1)
			assert.spy(spyUnreg).was.called_with(_, "CURRENCY_DISPLAY_UPDATE")
		end)

		it("OnEnable registers CURRENCY_DISPLAY_UPDATE + PERKS_PROGRAM for Retail >= BFA", function()
			CurrencyModule.isRetail = function()
				return true
			end
			CurrencyModule.currencyApi.GetExpansionLevel = function()
				return 8 -- BFA
			end
			local spyReg = spy.on(CurrencyModule, "RegisterEvent")
			CurrencyModule:OnEnable()
			assert.spy(spyReg).was.called(2)
			assert.spy(spyReg).was.called_with(_, "CURRENCY_DISPLAY_UPDATE")
			assert.spy(spyReg).was.called_with(_, "PERKS_PROGRAM_CURRENCY_AWARDED")
		end)

		it("OnEnable registers only CHAT_MSG_CURRENCY for Classic >= WOTLK", function()
			CurrencyModule.isRetail = function()
				return false
			end
			CurrencyModule.currencyApi.GetExpansionLevel = function()
				return 3 -- WOTLK
			end
			local spyReg = spy.on(CurrencyModule, "RegisterEvent")
			CurrencyModule:OnEnable()
			assert.spy(spyReg).was.called(1)
			assert.spy(spyReg).was.called_with(_, "CHAT_MSG_CURRENCY")
		end)

		it("OnEnable does not register events for TBC (below WOTLK)", function()
			CurrencyModule.currencyApi.GetExpansionLevel = function()
				return 2 -- TBC
			end
			local spyReg = spy.on(CurrencyModule, "RegisterEvent")
			CurrencyModule:OnEnable()
			assert.spy(spyReg).was_not.called()
		end)

		it("OnDisable unregisters all three events for Retail >= BFA", function()
			CurrencyModule.isRetail = function()
				return true
			end
			CurrencyModule.currencyApi.GetExpansionLevel = function()
				return 8
			end
			local spyUnreg = spy.on(CurrencyModule, "UnregisterEvent")
			CurrencyModule:OnDisable()
			assert.spy(spyUnreg).was.called(3)
			assert.spy(spyUnreg).was.called_with(_, "CURRENCY_DISPLAY_UPDATE")
			assert.spy(spyUnreg).was.called_with(_, "PERKS_PROGRAM_CURRENCY_AWARDED")
			assert.spy(spyUnreg).was.called_with(_, "PERKS_PROGRAM_CURRENCY_REFRESH")
		end)

		it("OnDisable unregisters only CHAT_MSG_CURRENCY for Classic >= WOTLK", function()
			CurrencyModule.isRetail = function()
				return false
			end
			CurrencyModule.currencyApi.GetExpansionLevel = function()
				return 3
			end
			local spyUnreg = spy.on(CurrencyModule, "UnregisterEvent")
			CurrencyModule:OnDisable()
			assert.spy(spyUnreg).was.called(1)
			assert.spy(spyUnreg).was.called_with(_, "CHAT_MSG_CURRENCY")
		end)

		it("OnDisable does not unregister events when expansion < WOTLK", function()
			CurrencyModule.currencyApi.GetExpansionLevel = function()
				return 2
			end
			local spyUnreg = spy.on(CurrencyModule, "UnregisterEvent")
			CurrencyModule:OnDisable()
			assert.spy(spyUnreg).was_not.called()
		end)
	end)

	-- ── CURRENCY_DISPLAY_UPDATE / Process ──────────────────────────────────────

	it("does not show loot if the currency type is nil", function()
		CurrencyModule:CURRENCY_DISPLAY_UPDATE("CURRENCY_DISPLAY_UPDATE", nil)
		assert.spy(sendMessageSpy).was_not.called()
	end)

	it("does not show loot if quantityChange is nil", function()
		CurrencyModule:CURRENCY_DISPLAY_UPDATE("CURRENCY_DISPLAY_UPDATE", 123, nil, nil)
		assert.spy(sendMessageSpy).was_not.called()
	end)

	it("does not show loot if quantityChange is 0", function()
		CurrencyModule:CURRENCY_DISPLAY_UPDATE("CURRENCY_DISPLAY_UPDATE", 123, nil, 0)
		assert.spy(sendMessageSpy).was_not.called()
	end)

	it("does not show loot if currency info is nil", function()
		CurrencyModule.currencyApi.GetCurrencyInfo = function()
			return nil
		end
		CurrencyModule:CURRENCY_DISPLAY_UPDATE("CURRENCY_DISPLAY_UPDATE", 123, 1, 1)
		assert.spy(sendMessageSpy).was_not.called()
	end)

	it("does not show loot if currency info has empty description", function()
		CurrencyModule.currencyApi.GetCurrencyInfo = function()
			return { currencyID = 123, description = "", iconFileID = 123456 }
		end
		CurrencyModule:CURRENCY_DISPLAY_UPDATE("CURRENCY_DISPLAY_UPDATE", 123, 5, 2)
		assert.spy(sendMessageSpy).was_not.called()
	end)

	it("does not show loot if currency info has nil iconFileID", function()
		CurrencyModule.currencyApi.GetCurrencyInfo = function()
			return { currencyID = 123, description = "Some currency", iconFileID = nil }
		end
		CurrencyModule:CURRENCY_DISPLAY_UPDATE("CURRENCY_DISPLAY_UPDATE", 123, 5, 2)
		assert.spy(sendMessageSpy).was_not.called()
	end)

	it("does not show hidden currencies", function()
		ns.hiddenCurrencies = { [123] = true }
		CurrencyModule:CURRENCY_DISPLAY_UPDATE("CURRENCY_DISPLAY_UPDATE", 123, 5, 2)
		assert.spy(sendMessageSpy).was_not.called()
	end)

	it("does not show if currency link is nil", function()
		CurrencyModule.currencyApi.GetCurrencyLinkFromLib = function()
			return nil
		end
		CurrencyModule:CURRENCY_DISPLAY_UPDATE("CURRENCY_DISPLAY_UPDATE", 123, 5, 2)
		assert.spy(sendMessageSpy).was_not.called()
	end)

	it("shows loot when currency info is valid", function()
		local info = {
			currencyID = 123,
			description = "An awesome currency",
			iconFileID = 123456,
			quantity = 5,
			quality = 2,
			maxQuantity = 0,
			totalEarned = 0,
		}
		local basicInfo = { displayAmount = 2 }
		local link = "|c12345678|Hcurrency:123|h[Best Coin]|h|r"
		CurrencyModule.currencyApi.GetCurrencyInfo = function()
			return info
		end
		CurrencyModule.currencyApi.GetBasicCurrencyInfo = function()
			return basicInfo
		end
		CurrencyModule.currencyApi.GetCurrencyLinkFromLib = function()
			return link
		end

		local spyBuildEvent = spy.on(CurrencyModule, "BuildEvent")
		CurrencyModule:CURRENCY_DISPLAY_UPDATE("CURRENCY_DISPLAY_UPDATE", 123, 5, 2)
		assert.spy(spyBuildEvent).was.called_with(CurrencyModule, link, info, 2, "CURRENCY_DISPLAY_UPDATE", 2)
		assert.spy(sendMessageSpy).was.called(1)
	end)

	it("falls back to GetCurrencyLinkFromGlobal when HasGetCurrencyLinkAPI returns false", function()
		CurrencyModule.currencyApi.HasGetCurrencyLinkAPI = function()
			return false
		end
		local fallbackLink = "|c12345678|Hcurrency:123|h[Fallback]|h|r"
		CurrencyModule.currencyApi.GetCurrencyLinkFromGlobal = function()
			return fallbackLink
		end
		local spyBuildEvent = spy.on(CurrencyModule, "BuildEvent")
		CurrencyModule:CURRENCY_DISPLAY_UPDATE("CURRENCY_DISPLAY_UPDATE", 123, 5, 2)
		assert.spy(spyBuildEvent).was.called_with(CurrencyModule, fallbackLink, _, 2, _, 2)
		assert.spy(sendMessageSpy).was.called(1)
	end)

	-- ── PERKS ──────────────────────────────────────────────────────────────────

	it("shows Trader's Tender currency via PERKS events", function()
		local info = {
			currencyID = 3008,
			description = "Trader's Tender",
			iconFileID = 123456,
			quantity = 5,
			quality = 2,
			maxQuantity = 0,
			totalEarned = 0,
		}
		local basicInfo = { displayAmount = 5 }
		local link = "|c12345678|Hcurrency:3008|h[Trader's Tender]|h|r"
		CurrencyModule.currencyApi.GetCurrencyInfo = function()
			return info
		end
		CurrencyModule.currencyApi.GetBasicCurrencyInfo = function()
			return basicInfo
		end
		CurrencyModule.currencyApi.GetCurrencyLinkFromLib = function()
			return link
		end

		local spyBuildEvent = spy.on(CurrencyModule, "BuildEvent")
		CurrencyModule:PERKS_PROGRAM_CURRENCY_AWARDED("PERKS_PROGRAM_CURRENCY_AWARDED", 5)
		CurrencyModule:PERKS_PROGRAM_CURRENCY_REFRESH("PERKS_PROGRAM_CURRENCY_REFRESH", 10, 15)

		assert.spy(spyBuildEvent).was.called_with(CurrencyModule, link, info, 5, "PERKS_PROGRAM_CURRENCY_REFRESH", 5)
		assert.spy(sendMessageSpy).was.called(1)
	end)

	it("does not show for Traders Tender when quantityChange is 0", function()
		CurrencyModule:PERKS_PROGRAM_CURRENCY_AWARDED("PERKS_PROGRAM_CURRENCY_AWARDED", 5)
		CurrencyModule:PERKS_PROGRAM_CURRENCY_REFRESH("PERKS_PROGRAM_CURRENCY_REFRESH", 10, 10)
		assert.spy(sendMessageSpy).was_not.called()
	end)

	-- ── Classic CHAT_MSG_CURRENCY parsing ──────────────────────────────────────

	describe("Classic chat message parsing", function()
		-- Helper to set up WOTLK Classic currency parsing in before_each
		local currencyLink = "|cffffffff|Hcurrency:241:0|h[Champion's Seal]|h|r"

		before_each(function()
			-- Switch to Classic WOTLK expansion (< BFA) to activate the
			-- CHAT_MSG_CURRENCY code path and classic pattern computation.
			CurrencyModule.currencyApi.GetExpansionLevel = function()
				return 3 -- WOTLK
			end
			CurrencyModule.currencyApi.GetCurrencyGainedMultiplePattern = function()
				return "You receive currency: %s x%d."
			end
			CurrencyModule.currencyApi.GetCurrencyGainedMultipleBonusPattern = function()
				return "You receive currency: %s x%d. (Bonus Objective)"
			end
			CurrencyModule.currencyApi.GetCurrencyLinkFromGlobal = function()
				return currencyLink
			end
			-- Call OnInitialize to pre-compute classicCurrencyPatterns from the
			-- adapter-provided locale strings (pure Lua string work, no WoW API).
			ns.DbAccessor.IsFeatureNeededByAnyFrame = function()
				return true
			end
			CurrencyModule:OnInitialize()
		end)

		describe("ParseCurrencyChangeMessage", function()
			it("defaults to 1 when no quantity in CURRENCY_GAINED message", function()
				local qty = CurrencyModule:ParseCurrencyChangeMessage(
					"You receive currency: |cffffffff|Hcurrency:241:0|h[Champion's Seal]|h|r."
				)
				assert.equals(1, qty)
			end)

			it("extracts quantity from CURRENCY_GAINED_MULTIPLE pattern", function()
				local qty = CurrencyModule:ParseCurrencyChangeMessage(
					"You receive currency: |cffffffff|Hcurrency:241:0|h[Champion's Seal]|h|r x5."
				)
				assert.equals(5, qty)
			end)

			it("extracts quantity from CURRENCY_GAINED_MULTIPLE_BONUS pattern", function()
				local qty = CurrencyModule:ParseCurrencyChangeMessage(
					"You receive currency: |cffffffff|Hcurrency:241:0|h[Champion's Seal]|h|r x5. (Bonus Objective)"
				)
				assert.equals(5, qty)
			end)
		end)

		describe("CHAT_MSG_CURRENCY", function()
			local currencyInfo

			before_each(function()
				currencyInfo = {
					currencyID = 241,
					quantity = 0,
					iconFileID = 133784,
					quality = 1,
				}
				CurrencyModule.currencyApi.GetCurrencyInfo = function()
					return currencyInfo
				end
			end)

			it("does not show when no currency link found in message", function()
				ns.ExtractCurrencyID = function()
					return nil
				end
				CurrencyModule:CHAT_MSG_CURRENCY("CHAT_MSG_CURRENCY", "Some random message")
				assert.spy(sendMessageSpy).was_not.called()
			end)

			it("does not show when ExtractCurrencyID returns 0", function()
				ns.ExtractCurrencyID = function()
					return 0
				end
				CurrencyModule:CHAT_MSG_CURRENCY("CHAT_MSG_CURRENCY", "You receive currency: " .. currencyLink .. ".")
				assert.spy(sendMessageSpy).was_not.called()
			end)

			it("does not show hidden currencies", function()
				ns.hiddenCurrencies = { [241] = true }
				CurrencyModule:CHAT_MSG_CURRENCY("CHAT_MSG_CURRENCY", "You receive currency: " .. currencyLink .. ".")
				assert.spy(sendMessageSpy).was_not.called()
			end)

			it("does not show when currency info is nil", function()
				CurrencyModule.currencyApi.GetCurrencyInfo = function()
					return nil
				end
				CurrencyModule:CHAT_MSG_CURRENCY("CHAT_MSG_CURRENCY", "You receive currency: " .. currencyLink .. ".")
				assert.spy(sendMessageSpy).was_not.called()
			end)

			it("does not show when BuildEvent returns nil", function()
				stub(CurrencyModule, "BuildEvent").returns(nil)
				CurrencyModule:CHAT_MSG_CURRENCY("CHAT_MSG_CURRENCY", "You receive currency: " .. currencyLink .. ".")
				assert.spy(sendMessageSpy).was_not.called()
			end)

			it("shows currency when parsing succeeds", function()
				local spyBuildEvent = spy.on(CurrencyModule, "BuildEvent")
				CurrencyModule:CHAT_MSG_CURRENCY("CHAT_MSG_CURRENCY", "You receive currency: " .. currencyLink .. ".")
				assert
					.spy(spyBuildEvent).was
					.called_with(CurrencyModule, currencyLink, currencyInfo, 1, "CHAT_MSG_CURRENCY")
				assert.spy(sendMessageSpy).was.called(1)
			end)

			it("overrides zero quantity from currency info with parsed quantityChange", function()
				local spyBuildEvent = spy.on(CurrencyModule, "BuildEvent")
				CurrencyModule:CHAT_MSG_CURRENCY(
					"CHAT_MSG_CURRENCY",
					"You receive currency: " .. currencyLink .. " x3."
				)
				local expectedCurrencyInfo = {
					currencyID = 241,
					quantity = 3, -- patched from quantityChange
					iconFileID = 133784,
					quality = 1,
				}
				assert
					.spy(spyBuildEvent).was
					.called_with(CurrencyModule, currencyLink, expectedCurrencyInfo, 3, "CHAT_MSG_CURRENCY")
				assert.spy(sendMessageSpy).was.called(1)
			end)

			it("overrides zero currencyID with extracted ID", function()
				currencyInfo.currencyID = 0
				CurrencyModule:CHAT_MSG_CURRENCY("CHAT_MSG_CURRENCY", "You receive currency: " .. currencyLink .. ".")
				-- The code patches currencyID from 0 → 241 in-place; check after the call.
				assert.equals(241, currencyInfo.currencyID)
				assert.spy(sendMessageSpy).was.called(1)
			end)

			it("ignores secrets-value messages", function()
				CurrencyModule.currencyApi.IssecretValue = function()
					return true
				end
				CurrencyModule:CHAT_MSG_CURRENCY("CHAT_MSG_CURRENCY", "secretmsg")
				assert.spy(sendMessageSpy).was_not.called()
				assert.spy(ns.LogWarn).was.called(1)
			end)
		end)
	end)

	-- ── ruRU localization ──────────────────────────────────────────────────────

	describe("ruRU localization", function()
		local ruCurrencyLink = "|cffffffff|Hcurrency:241:0|h[Печать чемпиона]|h|r"
		local currencyInfo

		before_each(function()
			CurrencyModule.currencyApi.GetExpansionLevel = function()
				return 3 -- WOTLK
			end
			CurrencyModule.currencyApi.GetCurrencyGainedMultiplePattern = function()
				return "Вы получаете валюту – %s, %d шт."
			end
			CurrencyModule.currencyApi.GetCurrencyGainedMultipleBonusPattern = function()
				return "Вы получаете валюту – %s, %d шт. (дополнительные задачи)"
			end
			CurrencyModule.currencyApi.GetCurrencyLinkFromGlobal = function()
				return ruCurrencyLink
			end
			currencyInfo = {
				currencyID = 241,
				quantity = 0,
				iconFileID = 133784,
				quality = 1,
			}
			CurrencyModule.currencyApi.GetCurrencyInfo = function()
				return currencyInfo
			end
			ns.DbAccessor.IsFeatureNeededByAnyFrame = function()
				return true
			end
			CurrencyModule:OnInitialize()
		end)

		describe("ParseCurrencyChangeMessage", function()
			it("defaults to 1 when no quantity in Russian message", function()
				local qty =
					CurrencyModule:ParseCurrencyChangeMessage("Какое-то случайное сообщение")
				assert.equals(1, qty) -- returns 1 as default
			end)

			it("extracts quantity from Russian CURRENCY_GAINED_MULTIPLE", function()
				local qty = CurrencyModule:ParseCurrencyChangeMessage(
					"Вы получаете валюту – |cffffffff|Hcurrency:241:0|h[Печать чемпиона]|h|r, 5 шт."
				)
				assert.equals(5, qty)
			end)

			it("extracts quantity from Russian CURRENCY_GAINED_MULTIPLE_BONUS", function()
				local qty = CurrencyModule:ParseCurrencyChangeMessage(
					"Вы получаете валюту – |cffffffff|Hcurrency:241:0|h[Печать чемпиона]|h|r, 5 шт. (дополнительные задачи)"
				)
				assert.equals(5, qty)
			end)
		end)

		describe("CHAT_MSG_CURRENCY", function()
			it("does not show when Russian message has no currency link", function()
				ns.ExtractCurrencyID = function()
					return nil
				end
				CurrencyModule:CHAT_MSG_CURRENCY(
					"CHAT_MSG_CURRENCY",
					"Какое-то случайное сообщение"
				)
				assert.spy(sendMessageSpy).was_not.called()
			end)

			it("shows currency when parsing Russian message succeeds", function()
				local spyBuildEvent = spy.on(CurrencyModule, "BuildEvent")
				CurrencyModule:CHAT_MSG_CURRENCY(
					"CHAT_MSG_CURRENCY",
					"Вы получаете валюту – " .. ruCurrencyLink .. "."
				)
				assert
					.spy(spyBuildEvent).was
					.called_with(CurrencyModule, ruCurrencyLink, currencyInfo, 1, "CHAT_MSG_CURRENCY")
				assert.spy(sendMessageSpy).was.called(1)
			end)

			it("handles Russian multiple quantity", function()
				local spyBuildEvent = spy.on(CurrencyModule, "BuildEvent")
				CurrencyModule:CHAT_MSG_CURRENCY(
					"CHAT_MSG_CURRENCY",
					"Вы получаете валюту – " .. ruCurrencyLink .. ", 3 шт."
				)
				local expectedCurrencyInfo = {
					currencyID = 241,
					quantity = 3,
					iconFileID = 133784,
					quality = 1,
				}
				assert
					.spy(spyBuildEvent).was
					.called_with(CurrencyModule, ruCurrencyLink, expectedCurrencyInfo, 3, "CHAT_MSG_CURRENCY")
				assert.spy(sendMessageSpy).was.called(1)
			end)

			it("handles Russian bonus objective quantity", function()
				local spyBuildEvent = spy.on(CurrencyModule, "BuildEvent")
				CurrencyModule:CHAT_MSG_CURRENCY(
					"CHAT_MSG_CURRENCY",
					"Вы получаете валюту – "
						.. ruCurrencyLink
						.. ", 5 шт. (дополнительные задачи)"
				)
				assert.spy(spyBuildEvent).was.called_with(CurrencyModule, ruCurrencyLink, _, 5, "CHAT_MSG_CURRENCY")
				assert.spy(sendMessageSpy).was.called(1)
			end)

			it("uses the amount parsed from the chat message", function()
				-- Regression: Russian Classic sometimes returns displayAmount=0 from
				-- the API even though the chat message contains the real amount.
				local bigCurrencyInfo = {
					currencyID = 395,
					quantity = 2540,
					iconFileID = 133784,
					quality = 1,
					name = "Очки справедливости",
				}
				CurrencyModule.currencyApi.GetCurrencyInfo = function()
					return bigCurrencyInfo
				end
				ns.ExtractCurrencyID = function()
					return 395
				end
				CurrencyModule.currencyApi.GetCurrencyLinkFromGlobal = function()
					return "|cffffffff|Hcurrency:395:0|h[Очки справедливости]|h|r"
				end
				local parseStub = stub(CurrencyModule, "ParseCurrencyChangeMessage").returns(83)

				local spyBuildEvent = spy.on(CurrencyModule, "BuildEvent")
				CurrencyModule:CHAT_MSG_CURRENCY(
					"CHAT_MSG_CURRENCY",
					"Вы получаете валюту – [Очки справедливости], 83 шт."
				)
				assert.spy(spyBuildEvent).was.called_with(CurrencyModule, _, bigCurrencyInfo, 83, "CHAT_MSG_CURRENCY")
				assert.spy(sendMessageSpy).was.called(1)
				parseStub:revert()
			end)
		end)
	end)

	-- ── BuildEvent ─────────────────────────────────────────────────────────────

	describe("BuildEvent", function()
		local LINK = "|c12345678|Hcurrency:123|h[Test Currency]|h|r"
		local function makeInfo(overrides)
			local base = {
				currencyID = 123,
				description = "An awesome currency",
				iconFileID = 123456,
				quantity = 5,
				quality = 2,
				maxQuantity = 100,
				totalEarned = 40,
			}
			for k, v in pairs(overrides or {}) do
				base[k] = v
			end
			return base
		end

		local function build(overrides, quantity, displayQuantity)
			return CurrencyModule:BuildEvent(
				LINK,
				makeInfo(overrides),
				quantity or 2,
				"CURRENCY_DISPLAY_UPDATE",
				displayQuantity
			)
		end

		it("carries the currency's facts and no presentation", function()
			assert.same({
				type = "Currency",
				key = "CURRENCY_123",
				quantity = 2,
				isPlayer = true,
				source = "CURRENCY_DISPLAY_UPDATE",
				id = 123,
				link = LINK,
				quality = 2,
				icon = 123456,
				filter = { currencyId = 123 },
				currency = { total = 5, max = 100, totalEarned = 40 },
			}, build())
		end)

		it("keeps a spend negative", function()
			assert.equal(-3, build(nil, -3).quantity)
		end)

		it("carries the amount to show only where it differs from the change", function()
			assert.is_nil(build(nil, 2, 2).currency.displayQuantity)
			assert.equal(20, build(nil, 2, 20).currency.displayQuantity)
		end)

		it("adds the honor level and its progress for account-wide honor", function()
			local event = build({ currencyID = 1901 })

			assert.same(
				{ total = 5, max = 100, totalEarned = 40, honorLevel = 5, honorMax = 500, honor = 100 },
				event.currency
			)
			assert.equal(LINK, event.link)
		end)

		it("returns nil without a link, info or an amount", function()
			assert.is_nil(CurrencyModule:BuildEvent(nil, makeInfo(), 1, "CURRENCY_DISPLAY_UPDATE"))
			assert.is_nil(CurrencyModule:BuildEvent(LINK, nil, 1, "CURRENCY_DISPLAY_UPDATE"))
			assert.is_nil(build(nil, 0))
		end)
	end)

	it("publishes nothing when the game has no basic info for the currency", function()
		CurrencyModule.currencyApi.GetBasicCurrencyInfo = function()
			return nil
		end
		CurrencyModule:CURRENCY_DISPLAY_UPDATE("CURRENCY_DISPLAY_UPDATE", 123, 5, 2)
		assert.spy(sendMessageSpy).was_not.called()
	end)
end)
