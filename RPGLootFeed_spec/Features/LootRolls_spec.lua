---@diagnostic disable: need-check-nil
local assert = require("luassert")
local match = require("luassert.match")
local busted = require("busted")
local after_each = busted.after_each
local before_each = busted.before_each
local describe = busted.describe
local it = busted.it
local spy = busted.spy
local stub = busted.stub

local useModuleSettings = require("RPGLootFeed_spec._mocks.Internal.moduleSettings")

describe("LootRolls Module", function()
	local _ = match._
	---@type RLF_LootRolls, table
	local LootRolls, ns

	--- Builds a mock frame satisfying the {row = ..., frame = ...} surface
	--- FindRollRows/ReleaseRollRows expect from G_RLF.LootDisplay:GetAllFrames().
	---@param rowsByKey table<string, table> key -> mock row
	local function makeFrame(rowsByKey)
		return {
			GetRow = function(_, key)
				return rowsByKey[key]
			end,
			ReleaseRow = function() end,
		}
	end

	--- Builds a mock row satisfying the surface LootRolls.lua calls on it.
	local function makeRow()
		local row = {
			OnCancelRoll = function() end,
			OnRollResolved = function() end,
			OnMainSpecNeedRoll = function() end,
			OnRollWon = function() end,
			OnPlayerRolled = function() end,
			SetRollResults = function() end,
		}
		for name in pairs(row) do
			stub(row, name)
		end
		return row
	end

	--- G_RLF.LootDisplay:GetAllFrames() returns pairs(lootFrames) — a live
	--- iterator triple, not a plain list — so mocks must match that shape.
	---@param frames table[]
	local function framesFrom(frames)
		return function()
			return pairs(frames)
		end
	end

	local tickers, originalCTimer

	before_each(function()
		tickers = {}
		originalCTimer = _G.C_Timer
		_G.C_Timer = {
			NewTicker = function(interval, fn)
				local ticker = { interval = interval, fn = fn, Cancel = function() end }
				stub(ticker, "Cancel")
				table.insert(tickers, ticker)
				return ticker
			end,
			After = function() end,
		}

		-- Referenced at call time (not module-load time) by
		-- classicRollTypeToState, so before_each is early enough.
		_G.LOOT_ROLL_TYPE_PASS = 0
		_G.LOOT_ROLL_TYPE_NEED = 1
		_G.LOOT_ROLL_TYPE_GREED = 2
		_G.LOOT_ROLL_TYPE_DISENCHANT = 3

		ns = {
			FeatureModule = { LootRolls = "LootRolls" },
			LogEventSource = { WOWEVENT = "WOWEVENT" },
			IsRetail = function()
				return true
			end,
			HasModernLootHistoryAPI = function()
				return true
			end,
			DbAccessor = {
				IsFeatureNeededByAnyFrame = function()
					return true
				end,
			},
			LootDisplay = {
				GetAllFrames = framesFrom({}),
			},
			LootElementBase = {
				fromPayload = function(_, payload)
					local element = { payload = payload, Show = function() end }
					stub(element, "Show")
					return element
				end,
			},
			-- Placeholder so `G_RLF.WoWAPI.LootRolls` doesn't index nil at
			-- module-load time; tests override LootRolls._adapter directly
			-- after loading, same as ItemLoot_spec does for its own adapter.
			WoWAPI = { LootRolls = {} },
			LogDebug = spy.new(function() end),
			LogInfo = spy.new(function() end),
			LogWarn = spy.new(function() end),
			LogError = spy.new(function() end),
		}

		-- Mock FeatureBase — same minimal stub ItemLoot_spec.lua uses, so
		-- LootRolls tests are independent of AceAddon/AceEvent/AceBucket
		-- plumbing. Event handlers are invoked directly in these tests
		-- rather than through RegisterEvent dispatch.
		ns.FeatureBase = {
			new = function(_, name, depsOrMixin, ...)
				local deps = {}
				if type(depsOrMixin) == "table" then
					deps = depsOrMixin
				end

				local module = {
					moduleName = name,
					Enable = function() end,
					Disable = function() end,
					IsEnabled = function()
						return true
					end,
					RegisterEvent = function() end,
					UnregisterEvent = function() end,
					RegisterBucketEvent = function() end,
					UnregisterBucket = function() end,
				}

				if deps.logging then
					module.LogDebug = function(self, msg, src, typ, ...)
						(ns.LogDebug or function() end)(msg, src or "TestAddon", typ or self.moduleName, ...)
					end
					module.LogInfo = function(self, msg, src, typ, ...)
						(ns.LogInfo or function() end)(msg, src or "TestAddon", typ or self.moduleName, ...)
					end
					module.LogWarn = function(self, msg, src, typ, ...)
						(ns.LogWarn or function() end)(msg, src or "TestAddon", typ or self.moduleName, ...)
					end
					module.LogError = function(self, msg, src, typ, ...)
						(ns.LogError or function() end)(msg, src or "TestAddon", typ or self.moduleName, ...)
					end
				end

				return module
			end,
		}

		useModuleSettings(ns, "LootRolls", "lootRolls")
		LootRolls = assert(loadfile("RPGLootFeed/Features/LootRolls/LootRolls.lua"))("TestAddon", ns)

		-- Per-test adapter overrides: reset to defaults each test, mirroring
		-- ItemLoot_spec.lua's ItemLoot.itemLootApi pattern.
		LootRolls._adapter = {
			GetLootRollItemInfo = function()
				return nil
			end,
			GetLootRollItemLink = function()
				return nil
			end,
			GetLootRollTimeLeft = function()
				return nil
			end,
			GetActiveLootRollIDs = function()
				return {}
			end,
			RollOnLoot = function() end,
			GetLootRollDuration = function()
				return 60
			end,
			GetItemInfoInstant = function()
				return nil
			end,
			GetAllEncounterInfos = function()
				return nil
			end,
			GetSortedDropsForEncounter = function()
				return nil
			end,
			GetSortedInfoForDrop = function()
				return nil
			end,
			GetNumItems = function()
				return 0
			end,
			GetItem = function()
				return nil
			end,
			GetPlayerInfo = function()
				return nil
			end,
			IsValidEvent = function()
				return true
			end,
		}
	end)

	after_each(function()
		_G.C_Timer = originalCTimer
	end)

	describe("event registration on clients with fewer events", function()
		local registered

		before_each(function()
			registered = {}
			LootRolls.RegisterEvent = function(_, event)
				table.insert(registered, event)
			end
			LootRolls._HookRollOnLoot = function() end
			ns.HasModernLootHistoryAPI = function()
				return true
			end
			_G.C_Timer = { After = function() end }
		end)

		local function has(event)
			for _, e in ipairs(registered) do
				if e == event then
					return true
				end
			end
			return false
		end

		it("registers the Retail-only events where the client has them", function()
			LootRolls:OnEnable()
			assert.is_true(has("CANCEL_ALL_LOOT_ROLLS"))
			assert.is_true(has("MAIN_SPEC_NEED_ROLL"))
		end)

		it("skips the Retail-only events on a client that lacks them, and still registers the rest", function()
			LootRolls._adapter.IsValidEvent = function(event)
				return event ~= "CANCEL_ALL_LOOT_ROLLS" and event ~= "MAIN_SPEC_NEED_ROLL"
			end
			LootRolls:OnEnable()
			assert.is_false(has("CANCEL_ALL_LOOT_ROLLS"))
			assert.is_false(has("MAIN_SPEC_NEED_ROLL"))
			assert.is_true(has("START_LOOT_ROLL"))
			assert.is_true(has("LOOT_ROLLS_COMPLETE"))
			assert.is_true(has("LOOT_ITEM_ROLL_WON"))
			assert.is_true(has("LOOT_HISTORY_UPDATE_DROP"))
		end)

		it("does not let a registration that throws stop the events after it", function()
			LootRolls.RegisterEvent = function(_, event)
				if event == "CANCEL_ALL_LOOT_ROLLS" then
					error("Attempt to register unknown event")
				end
				table.insert(registered, event)
			end
			assert.has_no.errors(function()
				LootRolls:OnEnable()
			end)
			assert.is_true(has("LOOT_ITEM_ROLL_WON"))
		end)
	end)

	describe("START_LOOT_ROLL", function()
		it("tracks the roll and shows a LootRolls element", function()
			LootRolls._adapter.GetLootRollItemInfo = function()
				return 12345, "Finkle's Lava Dredger", 1, 4 -- texture, name, count, quality
			end
			LootRolls._adapter.GetLootRollItemLink = function()
				return "|cffa335ee|Hitem:18803::::::::60:::::|h[Finkle's Lava Dredger]|h|r"
			end
			LootRolls._adapter.GetItemInfoInstant = function()
				return 18803
			end

			LootRolls:START_LOOT_ROLL("START_LOOT_ROLL", 555, 60, 999)

			assert.is_not_nil(LootRolls._activeRolls[555])
			assert.are.equal("LootRoll_555", LootRolls._activeRolls[555].key)
			assert.are.equal(999, LootRolls._activeRolls[555].lootHandle)
			assert.are.equal(18803, LootRolls._activeRolls[555].itemID)
			assert.is_true(LootRolls._lootHandleMap[999][555])
		end)

		it("restarts the history poll after the previous loot batch stopped it", function()
			LootRolls._adapter.GetLootRollItemInfo = function()
				return 12345, "Finkle's Lava Dredger", 1, 4
			end
			LootRolls._adapter.GetLootRollItemLink = function()
				return "itemlink"
			end

			-- First boss: roll starts, then its row is released.
			LootRolls:START_LOOT_ROLL("START_LOOT_ROLL", 1, 60000, 10)
			assert.are.equal(1, #tickers)
			LootRolls:_UntrackRoll(1)
			assert.stub(tickers[1].Cancel).was.called(1)
			assert.is_nil(LootRolls._pollTicker)

			-- Second boss: polling must come back.
			LootRolls:START_LOOT_ROLL("START_LOOT_ROLL", 2, 60000, 11)
			assert.are.equal(2, #tickers)
			assert.are.equal(tickers[2], LootRolls._pollTicker)
		end)

		it("does not stack tickers for concurrent rolls", function()
			LootRolls._adapter.GetLootRollItemInfo = function()
				return 12345, "Finkle's Lava Dredger", 1, 4
			end
			LootRolls._adapter.GetLootRollItemLink = function()
				return "itemlink"
			end

			LootRolls:START_LOOT_ROLL("START_LOOT_ROLL", 1, 60000, 10)
			LootRolls:START_LOOT_ROLL("START_LOOT_ROLL", 2, 60000, 10)

			assert.are.equal(1, #tickers)
		end)

		it("does nothing when the item has no name (not yet cached)", function()
			LootRolls._adapter.GetLootRollItemInfo = function()
				return nil, nil, nil, nil
			end

			LootRolls:START_LOOT_ROLL("START_LOOT_ROLL", 555, 60, 999)

			assert.is_nil(LootRolls._activeRolls)
		end)

		it("does nothing when the item link isn't available yet", function()
			LootRolls._adapter.GetLootRollItemInfo = function()
				return 12345, "Finkle's Lava Dredger", 1, 4
			end
			LootRolls._adapter.GetLootRollItemLink = function()
				return nil
			end

			LootRolls:START_LOOT_ROLL("START_LOOT_ROLL", 555, 60, 999)

			assert.is_nil(LootRolls._activeRolls)
		end)
	end)

	describe("ReplayActiveRolls", function()
		it("replays each pending roll through START_LOOT_ROLL with the correct argument order", function()
			LootRolls._adapter.GetActiveLootRollIDs = function()
				return { 555 }
			end
			LootRolls._adapter.GetLootRollDuration = function()
				return 42
			end
			LootRolls._adapter.GetLootRollItemInfo = spy.new(function()
				return 12345, "Finkle's Lava Dredger", 1, 4 -- texture, name, count, quality
			end)
			LootRolls._adapter.GetLootRollItemLink = function()
				return "|cffa335ee|Hitem:18803::::::::60:::::|h[Finkle's Lava Dredger]|h|r"
			end
			LootRolls._adapter.GetItemInfoInstant = function()
				return 18803
			end
			local capturedPayload
			ns.LootElementBase.fromPayload = function(_, payload)
				capturedPayload = payload
				local element = { payload = payload, Show = function() end }
				stub(element, "Show")
				return element
			end

			LootRolls:ReplayActiveRolls()

			-- If eventName is dropped, rollID (555) lands in the eventName slot
			-- and duration (42) lands in the rollID slot, so GetLootRollItemInfo
			-- would be called with 42 instead of 555, and the real duration (42)
			-- would never reach rollTime/rollDuration.
			assert.spy(LootRolls._adapter.GetLootRollItemInfo).was.called_with(555)
			assert.is_not_nil(LootRolls._activeRolls[555])
			assert.is_nil(LootRolls._activeRolls[42])
			assert.are.equal(42, capturedPayload.rollDuration)
		end)
	end)

	describe("FindRollRows / ReleaseRollRows", function()
		it("finds only rows whose key matches the rollID", function()
			local matchingRow = makeRow()
			local otherRow = makeRow()
			ns.LootDisplay.GetAllFrames = framesFrom({
				makeFrame({ ["LootRoll_555"] = matchingRow }),
				makeFrame({ ["LootRoll_999"] = otherRow }),
			})

			local results = LootRolls:FindRollRows(555)

			assert.are.equal(1, #results)
			assert.are.equal(matchingRow, results[1].row)
		end)

		it("cancels and releases every matching row", function()
			local row = makeRow()
			local frame = makeFrame({ ["LootRoll_555"] = row })
			stub(frame, "ReleaseRow")
			ns.LootDisplay.GetAllFrames = framesFrom({ frame })

			LootRolls:ReleaseRollRows(555)

			assert.stub(row.OnCancelRoll).was.called(1)
			assert.stub(frame.ReleaseRow).was.called_with(frame, row)
		end)
	end)

	describe("IsRollOpen", function()
		it("is true while the roll is among the active roll IDs", function()
			LootRolls._adapter.GetActiveLootRollIDs = function()
				return { 11, 555 }
			end
			assert.is_true(LootRolls:IsRollOpen(555))
		end)

		it("is false once the roll is no longer active", function()
			LootRolls._adapter.GetActiveLootRollIDs = function()
				return { 11 }
			end
			assert.is_false(LootRolls:IsRollOpen(555))
		end)

		it("is nil when the client cannot say", function()
			LootRolls._adapter.GetActiveLootRollIDs = function()
				return nil
			end
			assert.is_nil(LootRolls:IsRollOpen(555))
		end)
	end)

	describe("OnPlayerRolled", function()
		local override

		before_each(function()
			override = { MarkRolled = function() end }
			stub(override, "MarkRolled")
			ns.BlizzModule = { LootRollFrames = "LootRollFrames" }
			ns.RLF = {
				GetModule = function(_, name)
					if name == "LootRollFrames" then
						return override
					end
				end,
			}
		end)

		it("puts each live row for the roll into its rolled state", function()
			local row = makeRow()
			local otherRow = makeRow()
			ns.LootDisplay.GetAllFrames = framesFrom({
				makeFrame({ ["LootRoll_555"] = row }),
				makeFrame({ ["LootRoll_999"] = otherRow }),
			})

			LootRolls:OnPlayerRolled(555, 2)

			assert.stub(row.OnPlayerRolled).was.called_with(row, 2)
			assert.stub(otherRow.OnPlayerRolled).was_not.called()
		end)

		it("tells the Blizzard frame override so it never reveals that roll's frame", function()
			LootRolls:OnPlayerRolled(555, 2)

			assert.stub(override.MarkRolled).was.called_with(override, 555)
		end)

		it("works when the override module is not loaded", function()
			ns.RLF.GetModule = function() end

			assert.has_no.errors(function()
				LootRolls:OnPlayerRolled(555, 2)
			end)
		end)
	end)

	describe("_HookRollOnLoot", function()
		local hooked, originalHook, originalRoll

		before_each(function()
			hooked = {}
			originalHook, originalRoll = _G.hooksecurefunc, _G.RollOnLoot
			_G.RollOnLoot = function() end
			_G.hooksecurefunc = function(name, fn)
				hooked[#hooked + 1] = { name = name, fn = fn }
			end
		end)

		after_each(function()
			_G.hooksecurefunc, _G.RollOnLoot = originalHook, originalRoll
		end)

		it("hooks RollOnLoot once", function()
			LootRolls:_HookRollOnLoot()
			LootRolls:_HookRollOnLoot()

			assert.are.equal(1, #hooked)
			assert.are.equal("RollOnLoot", hooked[1].name)
		end)

		it("reports the player's roll while the module is enabled", function()
			stub(LootRolls, "OnPlayerRolled")
			LootRolls:_HookRollOnLoot()

			hooked[1].fn(555, 1)

			assert.stub(LootRolls.OnPlayerRolled).was.called_with(LootRolls, 555, 1)
		end)

		it("ignores rolls while the module is disabled", function()
			stub(LootRolls, "OnPlayerRolled")
			LootRolls.IsEnabled = function()
				return false
			end
			LootRolls:_HookRollOnLoot()

			hooked[1].fn(555, 1)

			assert.stub(LootRolls.OnPlayerRolled).was_not.called()
		end)

		it("does nothing on a client without hooksecurefunc", function()
			_G.hooksecurefunc = nil

			assert.has_no.errors(function()
				LootRolls:_HookRollOnLoot()
			end)
		end)
	end)

	describe("CANCEL_LOOT_ROLL", function()
		it("cancels only the matching roll's rows", function()
			local targetRow = makeRow()
			local otherRow = makeRow()
			ns.LootDisplay.GetAllFrames = framesFrom({
				makeFrame({ ["LootRoll_555"] = targetRow, ["LootRoll_999"] = otherRow }),
			})

			LootRolls:CANCEL_LOOT_ROLL("CANCEL_LOOT_ROLL", 555)

			assert.stub(targetRow.OnCancelRoll).was.called(1)
			assert.stub(otherRow.OnCancelRoll).was_not.called()
		end)
	end)

	describe("CANCEL_ALL_LOOT_ROLLS", function()
		it("releases every active roll and clears tracking", function()
			local row1, row2 = makeRow(), makeRow()
			ns.LootDisplay.GetAllFrames = framesFrom({
				makeFrame({ ["LootRoll_1"] = row1, ["LootRoll_2"] = row2 }),
			})
			LootRolls._activeRolls = { [1] = { key = "LootRoll_1" }, [2] = { key = "LootRoll_2" } }
			LootRolls._lootHandleMap = { [777] = { [1] = true, [2] = true } }

			LootRolls:CANCEL_ALL_LOOT_ROLLS("CANCEL_ALL_LOOT_ROLLS")

			assert.stub(row1.OnCancelRoll).was.called(1)
			assert.stub(row2.OnCancelRoll).was.called(1)
			assert.are.same({}, LootRolls._activeRolls)
			assert.are.same({}, LootRolls._lootHandleMap)
		end)

		it("does nothing when there are no active rolls", function()
			assert.has_no.errors(function()
				LootRolls:CANCEL_ALL_LOOT_ROLLS("CANCEL_ALL_LOOT_ROLLS")
			end)
		end)
	end)

	describe("MAIN_SPEC_NEED_ROLL", function()
		it("forwards the roll result to matching rows only", function()
			local targetRow = makeRow()
			local otherRow = makeRow()
			ns.LootDisplay.GetAllFrames = framesFrom({
				makeFrame({ ["LootRoll_555"] = targetRow, ["LootRoll_999"] = otherRow }),
			})

			LootRolls:MAIN_SPEC_NEED_ROLL("MAIN_SPEC_NEED_ROLL", 555, 42, true)

			assert.stub(targetRow.OnMainSpecNeedRoll).was.called_with(targetRow, 42, true)
			assert.stub(otherRow.OnMainSpecNeedRoll).was_not.called()
		end)
	end)

	describe("LOOT_ROLLS_COMPLETE", function()
		it("cancels and resolves every row grouped under the lootHandle", function()
			local row1, row2 = makeRow(), makeRow()
			ns.LootDisplay.GetAllFrames = framesFrom({
				makeFrame({ ["LootRoll_1"] = row1, ["LootRoll_2"] = row2 }),
			})
			LootRolls._lootHandleMap = { [777] = { [1] = true, [2] = true } }

			LootRolls:LOOT_ROLLS_COMPLETE("LOOT_ROLLS_COMPLETE", 777)

			assert.stub(row1.OnCancelRoll).was.called(1)
			assert.stub(row1.OnRollResolved).was.called(1)
			assert.stub(row2.OnCancelRoll).was.called(1)
			assert.stub(row2.OnRollResolved).was.called(1)
		end)

		it("does nothing for an untracked lootHandle", function()
			assert.has_no.errors(function()
				LootRolls:LOOT_ROLLS_COMPLETE("LOOT_ROLLS_COMPLETE", 12345)
			end)
		end)
	end)

	describe("LOOT_ITEM_ROLL_WON", function()
		it("notifies only rows whose tracked item matches the won item", function()
			local wonRow = makeRow()
			local otherRow = makeRow()
			ns.LootDisplay.GetAllFrames = framesFrom({
				makeFrame({ ["LootRoll_1"] = wonRow, ["LootRoll_2"] = otherRow }),
			})
			LootRolls._activeRolls = {
				[1] = { key = "LootRoll_1", itemID = 18803 },
				[2] = { key = "LootRoll_2", itemID = 99999 },
			}
			LootRolls._adapter.GetItemInfoInstant = function()
				return 18803
			end

			LootRolls:LOOT_ITEM_ROLL_WON("LOOT_ITEM_ROLL_WON", "itemlink", 1, 1, 88, false)

			assert.stub(wonRow.OnRollWon).was.called_with(wonRow, 1, 88, false)
			assert.stub(otherRow.OnRollWon).was_not.called()
		end)

		it(
			"marks only one roll won when two concurrent rolls share the same itemID (Blizzard's event carries no rollID)",
			function()
				local row1 = makeRow()
				local row2 = makeRow()
				ns.LootDisplay.GetAllFrames = framesFrom({
					makeFrame({ ["LootRoll_1"] = row1, ["LootRoll_2"] = row2 }),
				})
				LootRolls._activeRolls = {
					[1] = { key = "LootRoll_1", itemID = 18803 },
					[2] = { key = "LootRoll_2", itemID = 18803 },
				}
				LootRolls._adapter.GetItemInfoInstant = function()
					return 18803
				end

				LootRolls:LOOT_ITEM_ROLL_WON("LOOT_ITEM_ROLL_WON", "itemlink", 1, 1, 88, false)

				local totalCalls = #row1.OnRollWon.calls + #row2.OnRollWon.calls
				assert.are.equal(1, totalCalls)
			end
		)
	end)

	describe("PollLootHistory", function()
		it("pushes the first unclaimed matching drop to the row", function()
			local row = makeRow()
			ns.LootDisplay.GetAllFrames = framesFrom({ makeFrame({ ["LootRoll_1"] = row }) })
			LootRolls._activeRolls = { [1] = { key = "LootRoll_1", itemLink = "itemlink" } }
			LootRolls._adapter.GetItemInfoInstant = function()
				return 18803
			end
			LootRolls._adapter.GetAllEncounterInfos = function()
				return { { encounterID = 42 } }
			end
			local matchingDrop = { lootListID = 7, itemHyperlink = "itemlink" }
			LootRolls._adapter.GetSortedDropsForEncounter = function()
				return { matchingDrop }
			end

			LootRolls:PollLootHistory()

			assert.stub(row.SetRollResults).was.called_with(row, matchingDrop)
			assert.are.equal(1, LootRolls._historyMatchMap[42][7])
		end)

		it("matches Forever drops that name the identifier lootListKey", function()
			local row = makeRow()
			ns.LootDisplay.GetAllFrames = framesFrom({ makeFrame({ ["LootRoll_1"] = row }) })
			LootRolls._activeRolls = { [1] = { key = "LootRoll_1", itemLink = "itemlink" } }
			LootRolls._adapter.GetItemInfoInstant = function()
				return 18803
			end
			LootRolls._adapter.GetAllEncounterInfos = function()
				return { { encounterID = 0 } }
			end
			local forever = { lootListKey = 5, itemHyperlink = "itemlink" }
			LootRolls._adapter.GetSortedDropsForEncounter = function()
				return { forever }
			end

			assert.has_no.errors(function()
				LootRolls:PollLootHistory()
			end)

			assert.stub(row.SetRollResults).was.called_with(row, forever)
			assert.are.equal(1, LootRolls._historyMatchMap[0][5])
		end)

		it("ignores drops that carry no identifier instead of erroring", function()
			local row = makeRow()
			ns.LootDisplay.GetAllFrames = framesFrom({ makeFrame({ ["LootRoll_1"] = row }) })
			LootRolls._activeRolls = { [1] = { key = "LootRoll_1", itemLink = "itemlink" } }
			LootRolls._adapter.GetItemInfoInstant = function()
				return 18803
			end
			LootRolls._adapter.GetAllEncounterInfos = function()
				return { { encounterID = 42 } }
			end
			LootRolls._adapter.GetSortedDropsForEncounter = function()
				return { { itemHyperlink = "itemlink" } }
			end

			assert.has_no.errors(function()
				LootRolls:PollLootHistory()
			end)
			assert.stub(row.SetRollResults).was_not.called()
		end)

		it("skips a drop that's already claimed by another roll", function()
			local row1 = makeRow()
			ns.LootDisplay.GetAllFrames = framesFrom({ makeFrame({ ["LootRoll_1"] = row1 }) })
			LootRolls._activeRolls = { [1] = { key = "LootRoll_1", itemLink = "itemlink" } }
			LootRolls._historyMatchMap = { [42] = { [7] = 999 } } -- claimed by a different rollID
			LootRolls._adapter.GetItemInfoInstant = function()
				return 18803
			end
			LootRolls._adapter.GetAllEncounterInfos = function()
				return { { encounterID = 42 } }
			end
			LootRolls._adapter.GetSortedDropsForEncounter = function()
				return { { lootListID = 7, itemHyperlink = "itemlink" } }
			end

			LootRolls:PollLootHistory()

			assert.stub(row1.SetRollResults).was_not.called()
		end)

		it("never re-claims an earlier boss's drop after its roll was untracked", function()
			LootRolls._adapter.GetItemInfoInstant = function()
				return 18803
			end
			LootRolls._adapter.GetAllEncounterInfos = function()
				return { { encounterID = 42 } }
			end
			LootRolls._adapter.GetSortedDropsForEncounter = function()
				return { { lootListID = 7, itemHyperlink = "itemlink" } }
			end

			LootRolls._activeRolls = { [1] = { key = "LootRoll_1", itemLink = "itemlink" } }
			LootRolls:PollLootHistory()
			LootRolls:_UntrackRoll(1)

			-- Same item drops again later; the old, finished drop is the only
			-- history entry so far and must not be handed to the new roll.
			local row2 = makeRow()
			ns.LootDisplay.GetAllFrames = framesFrom({ makeFrame({ ["LootRoll_2"] = row2 }) })
			LootRolls._activeRolls = { [2] = { key = "LootRoll_2", itemLink = "itemlink" } }
			LootRolls:PollLootHistory()

			assert.stub(row2.SetRollResults).was_not.called()
		end)

		it("prefers the newest matching drop across encounters", function()
			local row = makeRow()
			ns.LootDisplay.GetAllFrames = framesFrom({ makeFrame({ ["LootRoll_1"] = row }) })
			LootRolls._activeRolls = { [1] = { key = "LootRoll_1", itemLink = "itemlink" } }
			LootRolls._adapter.GetItemInfoInstant = function()
				return 18803
			end
			LootRolls._adapter.GetAllEncounterInfos = function()
				return { { encounterID = 41 }, { encounterID = 42 } }
			end
			local oldDrop = { lootListID = 3, itemHyperlink = "itemlink", startTime = 100 }
			local newDrop = { lootListID = 7, itemHyperlink = "itemlink", startTime = 500 }
			LootRolls._adapter.GetSortedDropsForEncounter = function(encounterID)
				return { encounterID == 41 and oldDrop or newDrop }
			end

			LootRolls:PollLootHistory()

			assert.stub(row.SetRollResults).was.called_with(row, newDrop)
		end)
	end)

	describe("HandleHistoryDropUpdate", function()
		it("pushes the updated drop to the matching row", function()
			local row = makeRow()
			ns.LootDisplay.GetAllFrames = framesFrom({ makeFrame({ ["LootRoll_1"] = row }) })
			LootRolls._historyMatchMap = { [42] = { [7] = 1 } }
			local dropInfo = { lootListID = 7 }
			LootRolls._adapter.GetSortedInfoForDrop = function()
				return dropInfo
			end

			LootRolls:HandleHistoryDropUpdate(42, 7)

			assert.stub(row.SetRollResults).was.called_with(row, dropInfo)
		end)

		it(
			"also reports a self win, translating the EncounterLootDropRollState into OnRollWon's LOOT_ROLL_TYPE_* numbering",
			function()
				local row = makeRow()
				ns.LootDisplay.GetAllFrames = framesFrom({ makeFrame({ ["LootRoll_1"] = row }) })
				LootRolls._historyMatchMap = { [42] = { [7] = 1 } }
				LootRolls._adapter.GetSortedInfoForDrop = function()
					-- state = 0 is NeedMainSpec (EncounterLootDropRollState), not
					-- rollType 0 (LOOT_ROLL_TYPE_PASS) — these are different enums.
					return { lootListID = 7, winner = { isSelf = true, state = 0, roll = 99 } }
				end

				LootRolls:HandleHistoryDropUpdate(42, 7)

				assert.stub(row.OnRollWon).was.called_with(row, 1, 99, false) -- 1 == LOOT_ROLL_TYPE_NEED
			end
		)

		it("maps Greed and Transmog winner states to their own LOOT_ROLL_TYPE_* values, not each other's", function()
			local row = makeRow()
			ns.LootDisplay.GetAllFrames = framesFrom({ makeFrame({ ["LootRoll_1"] = row }) })
			LootRolls._historyMatchMap = { [42] = { [7] = 1 } }

			LootRolls._adapter.GetSortedInfoForDrop = function()
				return { lootListID = 7, winner = { isSelf = true, state = 3, roll = 77 } } -- Greed
			end
			LootRolls:HandleHistoryDropUpdate(42, 7)
			assert.stub(row.OnRollWon).was.called_with(row, 2, 77, false) -- 2 == LOOT_ROLL_TYPE_GREED

			row.OnRollWon:clear()
			LootRolls._adapter.GetSortedInfoForDrop = function()
				return { lootListID = 7, winner = { isSelf = true, state = 2, roll = 66 } } -- Transmog
			end
			LootRolls:HandleHistoryDropUpdate(42, 7)
			assert.stub(row.OnRollWon).was.called_with(row, 4, 66, false) -- 4 == Transmogrification
		end)

		it("does nothing for an untracked encounter/lootListID pair", function()
			assert.has_no.errors(function()
				LootRolls:HandleHistoryDropUpdate(42, 7)
			end)
		end)

		it("matches an unmatched drop immediately instead of waiting for the poll", function()
			local row = makeRow()
			ns.LootDisplay.GetAllFrames = framesFrom({ makeFrame({ ["LootRoll_1"] = row }) })
			LootRolls._activeRolls = { [1] = { key = "LootRoll_1", itemLink = "itemlink" } }
			LootRolls._adapter.GetItemInfoInstant = function()
				return 18803
			end
			LootRolls._adapter.GetAllEncounterInfos = function()
				return { { encounterID = 42 } }
			end
			local drop = { lootListID = 7, itemHyperlink = "itemlink" }
			LootRolls._adapter.GetSortedDropsForEncounter = function()
				return { drop }
			end

			LootRolls:LOOT_HISTORY_UPDATE_DROP("LOOT_HISTORY_UPDATE_DROP", 42, 7)

			assert.stub(row.SetRollResults).was.called_with(row, drop)
			assert.are.equal(1, LootRolls._historyMatchMap[42][7])
		end)
	end)

	-- Classic Era, TBC Anniversary, and MoP Classic all share the same
	-- older, index-based C_LootHistory shape (GetNumItems/GetItem/
	-- GetPlayerInfo) — verified against wow-ui-source's classic_era,
	-- classic_anniversary, and classic branches. GetItem(itemIdx) returns
	-- rollID directly, so unlike the Retail path above, no claim-tracking
	-- is needed to correlate a drop back to a tracked roll.
	describe("_BuildClassicDropInfoFromHistory", function()
		it("maps each player's roll to the addon's state convention", function()
			LootRolls._adapter.GetItem = function()
				return 555, "itemlink", 3, false, nil
			end
			LootRolls._adapter.GetPlayerInfo = function(_, playerIdx)
				if playerIdx == 1 then
					return "Alice", "WARRIOR", _G.LOOT_ROLL_TYPE_NEED, 88, false, false
				elseif playerIdx == 2 then
					return "Bob", "MAGE", nil, nil, false, false -- hasn't rolled yet
				else
					return "Carl", "PRIEST", _G.LOOT_ROLL_TYPE_GREED, 42, false, false
				end
			end

			local rollID, dropInfo = LootRolls:_BuildClassicDropInfoFromHistory(1)

			assert.are.equal(555, rollID)
			assert.are.equal(0, dropInfo.rollInfos[1].state) -- Need
			assert.are.equal(4, dropInfo.rollInfos[2].state) -- waiting
			assert.are.equal(3, dropInfo.rollInfos[3].state) -- Greed
		end)

		it("maps Disenchant rolls to the addon-internal state 6", function()
			LootRolls._adapter.GetItem = function()
				return 555, "itemlink", 1, false, nil
			end
			LootRolls._adapter.GetPlayerInfo = function()
				return "Dave", "ROGUE", _G.LOOT_ROLL_TYPE_DISENCHANT, 55, false, false
			end

			local _, dropInfo = LootRolls:_BuildClassicDropInfoFromHistory(1)

			assert.are.equal(6, dropInfo.rollInfos[1].state)
		end)

		it("builds a winner with both the mapped state and the raw rollType", function()
			LootRolls._adapter.GetItem = function()
				return 555, "itemlink", 1, true, 1 -- winnerIdx = 1
			end
			LootRolls._adapter.GetPlayerInfo = function()
				return "Alice", "WARRIOR", _G.LOOT_ROLL_TYPE_NEED, 88, true, true
			end

			local _, dropInfo = LootRolls:_BuildClassicDropInfoFromHistory(1)

			-- .state is the addon's rollInfo convention (SetRollResults);
			-- .rollType is the raw LOOT_ROLL_TYPE_* value (OnRollWon) — the
			-- two use different numbering, so both need to be right.
			assert.are.equal(0, dropInfo.winner.state)
			assert.are.equal(_G.LOOT_ROLL_TYPE_NEED, dropInfo.winner.rollType)
			assert.is_true(dropInfo.winner.isSelf)
		end)

		it("computes currentLeader as the highest roller while still in progress", function()
			LootRolls._adapter.GetItem = function()
				return 555, "itemlink", 2, false, nil
			end
			LootRolls._adapter.GetPlayerInfo = function(_, playerIdx)
				if playerIdx == 1 then
					return "Alice", "WARRIOR", _G.LOOT_ROLL_TYPE_NEED, 50, false, false
				end
				return "Bob", "MAGE", _G.LOOT_ROLL_TYPE_NEED, 90, false, false
			end

			local _, dropInfo = LootRolls:_BuildClassicDropInfoFromHistory(1)

			assert.are.equal("Bob", dropInfo.currentLeader.playerName)
			assert.are.equal(90, dropInfo.currentLeader.roll)
		end)

		it("returns nil when the item doesn't exist", function()
			LootRolls._adapter.GetItem = function()
				return nil
			end

			local rollID, dropInfo = LootRolls:_BuildClassicDropInfoFromHistory(1)

			assert.is_nil(rollID)
			assert.is_nil(dropInfo)
		end)
	end)

	describe("PollClassicLootHistory", function()
		it("pushes results only for items matching a tracked rollID", function()
			local trackedRow = makeRow()
			local otherRow = makeRow()
			ns.LootDisplay.GetAllFrames = framesFrom({
				makeFrame({ ["LootRoll_555"] = trackedRow, ["LootRoll_999"] = otherRow }),
			})
			LootRolls._activeRolls = { [555] = { key = "LootRoll_555" } }
			LootRolls._adapter.GetNumItems = function()
				return 2
			end
			LootRolls._adapter.GetItem = function(itemIdx)
				if itemIdx == 1 then
					return 555, "itemlink1", 1, false, nil
				end
				return 999, "itemlink2", 1, false, nil
			end
			LootRolls._adapter.GetPlayerInfo = function()
				return "Alice", "WARRIOR", nil, nil, false, false
			end

			LootRolls:PollClassicLootHistory()

			assert.stub(trackedRow.SetRollResults).was.called(1)
			assert.stub(otherRow.SetRollResults).was_not.called()
		end)

		it("does nothing when there are no active rolls", function()
			assert.has_no.errors(function()
				LootRolls:PollClassicLootHistory()
			end)
		end)
	end)

	describe("LOOT_HISTORY_ROLL_CHANGED", function()
		it("pushes updated results for a tracked roll", function()
			local row = makeRow()
			ns.LootDisplay.GetAllFrames = framesFrom({ makeFrame({ ["LootRoll_555"] = row }) })
			LootRolls._activeRolls = { [555] = { key = "LootRoll_555" } }
			LootRolls._adapter.GetItem = function()
				return 555, "itemlink", 1, false, nil
			end
			LootRolls._adapter.GetPlayerInfo = function()
				return "Alice", "WARRIOR", nil, nil, false, false
			end

			LootRolls:LOOT_HISTORY_ROLL_CHANGED("LOOT_HISTORY_ROLL_CHANGED", 1, 1)

			assert.stub(row.SetRollResults).was.called(1)
		end)

		it("ignores changes for an untracked roll", function()
			local row = makeRow()
			ns.LootDisplay.GetAllFrames = framesFrom({ makeFrame({ ["LootRoll_555"] = row }) })
			LootRolls._activeRolls = { [999] = { key = "LootRoll_999" } }
			LootRolls._adapter.GetItem = function()
				return 555, "itemlink", 1, false, nil
			end

			LootRolls:LOOT_HISTORY_ROLL_CHANGED("LOOT_HISTORY_ROLL_CHANGED", 1, 1)

			assert.stub(row.SetRollResults).was_not.called()
		end)

		it("calls OnRollWon with the raw rollType when the local player wins", function()
			local row = makeRow()
			ns.LootDisplay.GetAllFrames = framesFrom({ makeFrame({ ["LootRoll_555"] = row }) })
			LootRolls._activeRolls = { [555] = { key = "LootRoll_555" } }
			LootRolls._adapter.GetItem = function()
				return 555, "itemlink", 1, true, 1
			end
			LootRolls._adapter.GetPlayerInfo = function()
				return "Alice", "WARRIOR", _G.LOOT_ROLL_TYPE_NEED, 88, true, true
			end

			LootRolls:LOOT_HISTORY_ROLL_CHANGED("LOOT_HISTORY_ROLL_CHANGED", 1, 1)

			assert.stub(row.OnRollWon).was.called_with(row, _G.LOOT_ROLL_TYPE_NEED, 88, false)
		end)
	end)

	describe("LOOT_HISTORY_ROLL_COMPLETE", function()
		it("triggers a re-poll that reaches matching rows", function()
			local row = makeRow()
			ns.LootDisplay.GetAllFrames = framesFrom({ makeFrame({ ["LootRoll_555"] = row }) })
			LootRolls._activeRolls = { [555] = { key = "LootRoll_555" } }
			LootRolls._adapter.GetNumItems = function()
				return 1
			end
			LootRolls._adapter.GetItem = function()
				return 555, "itemlink", 1, true, nil
			end
			LootRolls._adapter.GetPlayerInfo = function()
				return "Alice", "WARRIOR", _G.LOOT_ROLL_TYPE_PASS, nil, false, false
			end

			LootRolls:LOOT_HISTORY_ROLL_COMPLETE("LOOT_HISTORY_ROLL_COMPLETE")

			assert.stub(row.SetRollResults).was.called(1)
		end)
	end)
end)
