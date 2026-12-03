local assert = require("luassert")
local busted = require("busted")
local spy = busted.spy
local before_each = busted.before_each
local describe = busted.describe
local it = busted.it

local useModuleSettings = require("RPGLootFeed_spec._mocks.Internal.moduleSettings")

describe("Summaries module", function()
	local Summaries, ns, sendMessageSpy, summariesCfg, bags, registeredEvents, registeredMessages
	local vendorInstalled, vendorActions, timers

	--- Rows the module has asked the feed to show, oldest first.
	local function shownRows()
		local rows = {}
		for _, call in ipairs(sendMessageSpy.calls) do
			table.insert(rows, call.vals[3])
		end
		return rows
	end

	--- A bag: `slots` slots, items by slot, and the bag family (0 = general purpose).
	local function bag(slots, items, family)
		return { slots = slots, items = items or {}, family = family or 0 }
	end

	before_each(function()
		sendMessageSpy = spy.new(function() end)
		registeredEvents, registeredMessages = {}, {}
		summariesCfg = {
			enabled = true,
			enableIcon = true,
			duration = 10,
			junk = { enabled = true, showItemCount = true, useVendor = true },
			bagSpace = { enabled = true, percentWarn = 80, percentUrgent = 90, freeSlotsBelow = 5 },
		}
		bags = {}
		vendorInstalled, vendorActions, timers = false, {}, {}

		ns = {
			DefaultIcons = { MONEY = 133785, BAG_SPACE = 133633 },
			ItemQualEnum = { Poor = 0, Common = 1 },
			FeatureModule = { Summaries = "Summaries" },
			WoWAPI = { Summaries = {} },
			L = {
				JunkSummary = "Junk to sell",
				JunkSummaryWithCount = "Junk to sell: %d slots",
				JunkSummaryOneSlot = "Junk to sell: 1 slot",
				VendorSummary = "Vendor Items",
				VendorSummaryWithCount = "Vendor Items: %d",
				BagsFull = "Bags are full!",
				BagsPercentFull = "Bags are %d%% full",
				BagSlotsFree = "%d slots free",
			},
			LogDebug = function() end,
			LogInfo = function() end,
			LogWarn = function() end,
			RGBAToHexFormat = function()
				return "|cFFFFFFFF"
			end,
			SendMessage = sendMessageSpy,
			db = {
				global = {
					animations = { exit = { fadeOutDelay = 3 } },
					misc = { hideAllIcons = false },
				},
			},
			DbAccessor = {
				IsFeatureNeededByAnyFrame = function()
					return true
				end,
				AnyFeatureConfig = function()
					return summariesCfg
				end,
				Animations = function()
					return ns.db.global.animations
				end,
			},
			Frames = { MAIN = 1 },
		}
		assert(loadfile("RPGLootFeed/Features/_Internals/LootElementBase.lua"))("TestAddon", ns)
		assert(loadfile("RPGLootFeed/utils/FeatureRegistry.lua"))("TestAddon", ns)

		ns.DI = {
			registry = {},
			Register = function(self, k, v)
				self.registry[k] = v
			end,
			Resolve = function(self, k)
				return self.registry[k]
			end,
		}
		ns.DI:Register("LootElementBase", ns.LootElementBase)
		ns.DI:Register("DefaultIcons", ns.DefaultIcons)
		ns.DI:Register("ItemQualEnum", ns.ItemQualEnum)
		ns.DI:Register("WoWAPI.Summaries", {})

		ns.FeatureBase = {
			new = function(_, name, deps)
				local module
				module = {
					moduleName = name,
					Enable = function()
						module.enabledCalls = (module.enabledCalls or 0) + 1
					end,
					Disable = function()
						module.disabledCalls = (module.disabledCalls or 0) + 1
					end,
					IsEnabled = function()
						return true
					end,
					RegisterEvent = function(_, event)
						registeredEvents[event] = true
					end,
					UnregisterEvent = function(_, event)
						registeredEvents[event] = nil
					end,
					RegisterMessage = function(_, message, handler)
						registeredMessages[message] = handler
					end,
					UnregisterMessage = function(_, message)
						registeredMessages[message] = nil
					end,
				}
				for fieldName, depName in pairs(deps.di or {}) do
					module[fieldName] = ns.DI:Resolve(depName)
				end
				for _, level in ipairs({ "Debug", "Info", "Warn", "Error" }) do
					module["Log" .. level] = function() end
				end
				return module
			end,
		}

		useModuleSettings(ns, "Summaries", "summaries")
		Summaries = assert(loadfile("RPGLootFeed/Features/Summaries/Summaries.lua"))("TestAddon", ns)

		-- The bag adapter reads from the `bags` table each test fills in; bags are indexed from 0.
		Summaries.summariesApi = {
			GetLastBagIndex = function()
				return 4
			end,
			GetContainerNumSlots = function(index)
				return bags[index] and bags[index].slots or 0
			end,
			GetContainerNumFreeSlots = function(index)
				local contents = bags[index]
				if not contents then
					return 0, 0
				end
				local used = 0
				for _ in pairs(contents.items) do
					used = used + 1
				end
				return contents.slots - used, contents.family
			end,
			GetContainerItemInfo = function(index, slot)
				return bags[index] and bags[index].items[slot] or nil
			end,
			GetItemSellPrice = function(itemId)
				return ({ [100] = 50, [101] = 1234, [102] = 0, [200] = 300 })[itemId]
			end,
			After = function(seconds, fn)
				table.insert(timers, { seconds = seconds, fn = fn })
			end,
			IsVendorAvailable = function()
				return vendorInstalled
			end,
			-- What the Vendor addon says per "bag:slot": 0 nothing, 1 sell, 2 destroy.
			VendorEvaluateItem = function(index, slot)
				return vendorActions[index .. ":" .. slot] or 0
			end,
		}
	end)

	describe("ScanJunk", function()
		it("counts the slots junk fills, one per stack, and adds up what a vendor pays for every item", function()
			bags[0] = bag(16, {
				[1] = { itemID = 100, quality = 0, stackCount = 3 }, -- 3 x 50, one slot
				[2] = { itemID = 101, quality = 0, stackCount = 1 }, -- 1234
				[3] = { itemID = 100, quality = 2, stackCount = 5 }, -- not junk
			})
			bags[1] = bag(8, { [4] = { itemID = 100, quality = 0, stackCount = 2 } }) -- 2 x 50
			local slots, total = Summaries:ScanJunk()
			assert.equal(3, slots)
			assert.equal(150 + 1234 + 100, total)
		end)

		it("counts a junk stack as one slot however many items it holds", function()
			bags[0] = bag(16, { [1] = { itemID = 100, quality = 0, stackCount = 20 } })
			local slots, total = Summaries:ScanJunk()
			assert.equal(1, slots)
			assert.equal(20 * 50, total)
		end)

		it("counts a junk item with no known price as a slot worth nothing", function()
			bags[0] = bag(16, { [1] = { itemID = 999, quality = 0, stackCount = 2 } })
			local slots, total = Summaries:ScanJunk()
			assert.equal(1, slots)
			assert.equal(0, total)
		end)

		it("treats a missing stack count as one item", function()
			bags[0] = bag(16, { [1] = { itemID = 100, quality = 0 } })
			local slots, total = Summaries:ScanJunk()
			assert.equal(1, slots)
			assert.equal(50, total)
		end)

		it("finds nothing in empty bags", function()
			bags[0] = bag(16)
			local slots, total = Summaries:ScanJunk()
			assert.equal(0, slots)
			assert.equal(0, total)
		end)
	end)

	describe("junk summary row", function()
		it("has its own key and the junk look, and describes the bags as they are", function()
			local payload = Summaries:BuildJunkPayload(14, 23510)
			assert.equal("Summaries", payload.type)
			assert.equal("SUMMARY_JUNK", payload.key)
			assert.equal(ns.ItemQualEnum.Poor, payload.quality)
			assert.equal(ns.DefaultIcons.MONEY, payload.icon)
			assert.equal("Junk to sell: 14 slots", payload.textFn())
			-- A merged row passes in what it has built up; the row ignores it.
			assert.equal("Junk to sell: 14 slots", payload.textFn(500))
		end)

		it("splits the vendor total into gold, silver and copper", function()
			local gold, silver, copper = Summaries:BuildJunkPayload(14, 23510).coinDataFn()
			assert.same({ 2, 35, 10 }, { gold, silver, copper })
		end)

		it("says 'slot' for a single slot", function()
			assert.equal("Junk to sell: 1 slot", Summaries:BuildJunkPayload(1, 50).textFn())
		end)

		it("leaves the slot count out when asked", function()
			summariesCfg.junk.showItemCount = false
			assert.equal("Junk to sell", Summaries:BuildJunkPayload(14, 23510).textFn())
		end)

		it("has no icon when icons are off, in the feature or everywhere", function()
			summariesCfg.enableIcon = false
			assert.is_nil(Summaries:BuildJunkPayload(1, 1).icon)
			summariesCfg.enableIcon = true
			ns.db.global.misc.hideAllIcons = true
			assert.is_nil(Summaries:BuildJunkPayload(1, 1).icon)
		end)

		it("is shown on the next bag update after junk was looted, and only then", function()
			bags[0] = bag(16, { [1] = { itemID = 100, quality = 0, stackCount = 2 } })
			Summaries:BAG_UPDATE_DELAYED()
			assert.equal(0, #shownRows())

			Summaries:OnItemLooted("RLF_ITEM_LOOTED", 100, 0)
			Summaries:BAG_UPDATE_DELAYED()
			local rows = shownRows()
			assert.equal(1, #rows)
			assert.equal("SUMMARY_JUNK", rows[1].key)

			-- The pending flag is spent: another bag update does not repeat the row.
			Summaries:BAG_UPDATE_DELAYED()
			assert.equal(1, #shownRows())
		end)

		it("is shown by the recheck when the loot message comes after the bag update", function()
			bags[0] = bag(16, { [1] = { itemID = 100, quality = 0, stackCount = 2 } })
			Summaries:BAG_UPDATE_DELAYED()
			Summaries:OnItemLooted("RLF_ITEM_LOOTED", 100, 0)
			assert.equal(0, #shownRows())
			assert.equal(1, #timers)
			table.remove(timers).fn()
			assert.equal(1, #shownRows())
		end)

		it("is not started by an item that is not junk", function()
			bags[0] = bag(16, { [1] = { itemID = 100, quality = 0, stackCount = 2 } })
			Summaries:OnItemLooted("RLF_ITEM_LOOTED", 555, 3)
			Summaries:BAG_UPDATE_DELAYED()
			assert.equal(0, #shownRows())
		end)

		it("is not shown when the junk summary is turned off", function()
			summariesCfg.junk.enabled = false
			bags[0] = bag(16, { [1] = { itemID = 100, quality = 0, stackCount = 2 } })
			Summaries:OnItemLooted("RLF_ITEM_LOOTED", 100, 0)
			Summaries:BAG_UPDATE_DELAYED()
			assert.equal(0, #shownRows())
		end)

		it("is not shown when the junk has already left the bags", function()
			bags[0] = bag(16)
			Summaries:OnItemLooted("RLF_ITEM_LOOTED", 100, 0)
			Summaries:BAG_UPDATE_DELAYED()
			assert.equal(0, #shownRows())
		end)
	end)

	describe("how long the rows stay", function()
		it("asks the feed to show a junk summary for the set time", function()
			assert.equal(10, Summaries:BuildJunkPayload(3, 100).showForSeconds)
		end)

		it("asks the feed to show a bag space warning for the set time", function()
			assert.equal(10, Summaries:BuildBagSpacePayload(Summaries.BagLevel.WARN, 20, 100).showForSeconds)
		end)

		it("follows the setting", function()
			summariesCfg.duration = 25
			assert.equal(25, Summaries:BuildJunkPayload(3, 100).showForSeconds)
			assert.equal(25, Summaries:BuildBagSpacePayload(Summaries.BagLevel.WARN, 20, 100).showForSeconds)
		end)

		it("leaves it to the feed's normal show time when set to 0", function()
			summariesCfg.duration = 0
			assert.is_nil(Summaries:BuildJunkPayload(3, 100).showForSeconds)
			assert.is_nil(Summaries:BuildBagSpacePayload(Summaries.BagLevel.WARN, 20, 100).showForSeconds)
		end)

		it("reaches the row through the element", function()
			local element = ns.LootElementBase:fromPayload(Summaries:BuildJunkPayload(3, 100))
			assert.equal(10, element.showForSeconds)
		end)
	end)

	describe("ScanBagSpace", function()
		it("adds up free and total slots across the general bags", function()
			bags[0] = bag(16, { [1] = {}, [2] = {} }) -- 14 free
			bags[1] = bag(10, { [1] = {} }) -- 9 free
			local free, total = Summaries:ScanBagSpace()
			assert.equal(23, free)
			assert.equal(26, total)
		end)

		it("leaves out profession, quiver and other special bags", function()
			bags[0] = bag(16, { [1] = {} }) -- 15 free
			bags[1] = bag(20, {}, 8) -- a special bag: 20 free that do not count
			local free, total = Summaries:ScanBagSpace()
			assert.equal(15, free)
			assert.equal(16, total)
		end)

		it("skips bag positions with no bag", function()
			bags[0] = bag(16)
			bags[3] = bag(8)
			local free, total = Summaries:ScanBagSpace()
			assert.equal(24, free)
			assert.equal(24, total)
		end)
	end)

	describe("BagLevelFor", function()
		local Level
		local config

		before_each(function()
			Level = Summaries.BagLevel
			config = { percentWarn = 80, percentUrgent = 90, freeSlotsBelow = 5 }
		end)

		it("is none with comfortable room", function()
			assert.equal(Level.NONE, Summaries.BagLevelFor(60, 100, config))
		end)

		it("warns at the first percentage and is stronger at the second", function()
			assert.equal(Level.WARN, Summaries.BagLevelFor(20, 100, config)) -- 80% used
			assert.equal(Level.URGENT, Summaries.BagLevelFor(10, 100, config)) -- 90% used
		end)

		it("warns about few free slots however big the bags are", function()
			-- 40 slots, 4 free: 90% used would be urgent, but "fewer than 5 free" outranks it.
			assert.equal(Level.FEW_SLOTS, Summaries.BagLevelFor(4, 40, config))
			-- Small bags: 3 free of 16 is only 81% used, yet few slots are left.
			assert.equal(Level.FEW_SLOTS, Summaries.BagLevelFor(3, 16, config))
		end)

		it("is full when nothing is free", function()
			assert.equal(Level.FULL, Summaries.BagLevelFor(0, 40, config))
		end)

		it("lets the free-slot warning be turned off with 0", function()
			config.freeSlotsBelow = 0
			assert.equal(Level.URGENT, Summaries.BagLevelFor(4, 40, config))
		end)

		it("uses the player's own percentages", function()
			config.percentWarn = 50
			config.percentUrgent = 60
			assert.equal(Level.WARN, Summaries.BagLevelFor(45, 100, config))
			assert.equal(Level.URGENT, Summaries.BagLevelFor(40, 100, config))
		end)

		it("says nothing when there are no bags at all", function()
			assert.equal(Level.NONE, Summaries.BagLevelFor(0, 0, config))
		end)
	end)

	describe("bag space row", function()
		it("describes the percent in use and the free slots, in the level's color", function()
			local payload = Summaries:BuildBagSpacePayload(Summaries.BagLevel.URGENT, 12, 120)
			assert.equal("SUMMARY_BAG_SPACE", payload.key)
			assert.equal(ns.DefaultIcons.BAG_SPACE, payload.icon)
			assert.equal("Bags are 90% full", payload.textFn())
			assert.is_truthy(payload.secondaryTextFn():find("12 slots free", 1, true))
			assert.same({ 1, 0.55, 0, 1 }, { payload.r, payload.g, payload.b, payload.a })
		end)

		it("says the bags are full, with no slot count", function()
			local payload = Summaries:BuildBagSpacePayload(Summaries.BagLevel.FULL, 0, 120)
			assert.equal("Bags are full!", payload.textFn())
			assert.equal("", payload.secondaryTextFn())
		end)

		it("gets more urgent in color as it gets worse", function()
			local function red(level)
				return Summaries:BuildBagSpacePayload(level, 5, 100).g
			end
			local L = Summaries.BagLevel
			assert.is_true(red(L.WARN) > red(L.URGENT))
			assert.is_true(red(L.URGENT) > red(L.FEW_SLOTS))
			assert.is_true(red(L.FEW_SLOTS) > red(L.FULL))
		end)
	end)

	describe("CheckBagSpace", function()
		--- Fill the first bag so `free` of its 100 slots are free.
		local function fillBags(free)
			local items = {}
			for slot = 1, 100 - free do
				items[slot] = {}
			end
			bags = { [0] = bag(100, items) }
		end

		before_each(function()
			Summaries.bagLevel = Summaries.BagLevel.NONE
		end)

		it("shows a row when the bags reach the first warning", function()
			fillBags(20)
			Summaries:CheckBagSpace()
			local rows = shownRows()
			assert.equal(1, #rows)
			assert.equal("SUMMARY_BAG_SPACE", rows[1].key)
		end)

		it("does not repeat while the level holds", function()
			fillBags(20)
			Summaries:CheckBagSpace()
			Summaries:CheckBagSpace()
			fillBags(19)
			Summaries:CheckBagSpace()
			assert.equal(1, #shownRows())
		end)

		it("warns again as the bags get worse", function()
			fillBags(20) -- warn
			Summaries:CheckBagSpace()
			fillBags(10) -- urgent
			Summaries:CheckBagSpace()
			fillBags(3) -- few slots left
			Summaries:CheckBagSpace()
			fillBags(0) -- full
			Summaries:CheckBagSpace()
			assert.equal(4, #shownRows())
		end)

		it("does not warn when space is cleared, and warns again when it fills a second time", function()
			fillBags(0)
			Summaries:CheckBagSpace()
			assert.equal(1, #shownRows())

			fillBags(60) -- sold a lot
			Summaries:CheckBagSpace()
			assert.equal(1, #shownRows())

			fillBags(15)
			Summaries:CheckBagSpace()
			assert.equal(2, #shownRows())
		end)

		it("stays quiet with plenty of room", function()
			fillBags(60)
			Summaries:CheckBagSpace()
			assert.equal(0, #shownRows())
		end)

		it("is off when the bag space warning is off", function()
			summariesCfg.bagSpace.enabled = false
			fillBags(0)
			Summaries:CheckBagSpace()
			assert.equal(0, #shownRows())
		end)
	end)

	describe("with the Vendor addon", function()
		before_each(function()
			vendorInstalled = true
			-- Bag 0: slot 1 is a green item Vendor sells, slot 2 grey junk it keeps (the player put
			-- it on a never-sell list), slot 3 something it would destroy, slot 4 another sell.
			bags[0] = bag(16, {
				[1] = { itemID = 200, quality = 2, stackCount = 2 }, -- 2 x 300
				[2] = { itemID = 100, quality = 0, stackCount = 1 },
				[3] = { itemID = 101, quality = 0, stackCount = 1 },
				[4] = { itemID = 100, quality = 0, stackCount = 4 }, -- 4 x 50
			})
			vendorActions["0:1"] = 1
			vendorActions["0:3"] = 2
			vendorActions["0:4"] = 1
		end)

		describe("UsesVendor", function()
			it("is on when Vendor is installed and the option is on", function()
				assert.is_true(Summaries:UsesVendor())
			end)

			it("is off when Vendor is not installed", function()
				vendorInstalled = false
				assert.is_false(Summaries:UsesVendor())
			end)

			it("is off when the player turned the option off", function()
				summariesCfg.junk.useVendor = false
				assert.is_false(Summaries:UsesVendor())
			end)
		end)

		describe("ScanVendorItems", function()
			it("counts the slots Vendor will sell, and what they are worth", function()
				local slots, total = Summaries:ScanVendorItems()
				assert.equal(2, slots)
				assert.equal(2 * 300 + 4 * 50, total)
			end)

			it("leaves out items Vendor would destroy, and items it keeps", function()
				vendorActions["0:1"] = nil
				vendorActions["0:4"] = nil
				local slots, total = Summaries:ScanVendorItems()
				assert.equal(0, slots)
				assert.equal(0, total)
			end)
		end)

		describe("VendorWillSell", function()
			it("is true when a slot holding the item is one Vendor sells", function()
				assert.is_true(Summaries:VendorWillSell(200))
			end)

			it("is false for an item Vendor keeps or destroys", function()
				assert.is_false(Summaries:VendorWillSell(101))
			end)

			it("is false for an item that is not in the bags", function()
				assert.is_false(Summaries:VendorWillSell(777))
			end)
		end)

		describe("a late answer from Vendor", function()
			it("is looked for again shortly, and the summary row shows once Vendor says sell", function()
				vendorActions["0:1"] = nil -- Vendor has no answer yet
				Summaries:OnItemLooted("RLF_ITEM_LOOTED", 200, 2, "item:200")
				timers = {}
				Summaries.recheckScheduled = false
				Summaries:BAG_UPDATE_DELAYED()
				assert.equal(0, #shownRows())
				assert.equal(1, #timers)

				vendorActions["0:1"] = 1
				table.remove(timers).fn()
				local rows = shownRows()
				assert.equal(1, #rows)
				assert.equal("SUMMARY_JUNK", rows[1].key)
			end)

			it("gives up after a few looks when Vendor keeps saying no", function()
				vendorActions["0:1"] = nil
				Summaries:OnItemLooted("RLF_ITEM_LOOTED", 200, 2, "item:200")
				local runs = 0
				while #timers > 0 do
					table.remove(timers).fn()
					runs = runs + 1
					assert.is_true(runs < 20, "never gave up")
				end
				Summaries:BAG_UPDATE_DELAYED()
				assert.equal(0, #shownRows())
				assert.same({}, Summaries.pendingVendorItems)
			end)

			it("does not repeat the row once a bag update already showed it", function()
				Summaries:OnItemLooted("RLF_ITEM_LOOTED", 200, 2, "item:200")
				Summaries:BAG_UPDATE_DELAYED()
				assert.equal(1, #shownRows())
				while #timers > 0 do
					table.remove(timers).fn()
				end
				assert.equal(1, #shownRows())
			end)
		end)

		describe("the junk coin on a Vendor item's row", function()
			local rows, itemConfig

			before_each(function()
				rows = {}
				itemConfig = { junkIndicator = { enabled = true, corner = "TOPRIGHT" } }
				ns.db.global.frames = { [1] = { features = { itemLoot = itemConfig } } }
				ns.LootDisplay = {
					GetFrame = function()
						return {
							GetRow = function(_, key)
								return rows[key]
							end,
						}
					end,
				}
			end)

			--- The loot message also schedules a recheck; these tests are about the row look timers.
			local function looted(itemId, quality, key)
				Summaries:OnItemLooted("RLF_ITEM_LOOTED", itemId, quality, key)
				timers = {}
				Summaries.recheckScheduled = false
			end

			local function row()
				local r = { applied = {} }
				r.ApplyJunkIndicator = function(self, corner)
					table.insert(self.applied, corner)
				end
				return r
			end

			it("is drawn on the row of a looted item Vendor will sell", function()
				rows["item:200"] = row()
				looted(200, 2, "item:200")
				Summaries:BAG_UPDATE_DELAYED()
				assert.same({ "TOPRIGHT" }, rows["item:200"].applied)
				assert.same({ corner = "TOPRIGHT" }, rows["item:200"].junkIndicator)
			end)

			it("is not drawn on the row of an item Vendor keeps", function()
				rows["item:101"] = row()
				looted(101, 0, "item:101")
				Summaries:BAG_UPDATE_DELAYED()
				assert.same({}, rows["item:101"].applied)
			end)

			it("is not drawn when the frame does not ask for the coin", function()
				itemConfig.junkIndicator.enabled = false
				rows["item:200"] = row()
				looted(200, 2, "item:200")
				Summaries:BAG_UPDATE_DELAYED()
				assert.same({}, rows["item:200"].applied)
			end)

			it("is looked for again shortly when the row is not there yet, and drawn once it appears", function()
				looted(200, 2, "item:200")
				Summaries:BAG_UPDATE_DELAYED()
				assert.equal(1, #timers) -- no row yet: look again

				local late = row()
				rows["item:200"] = late
				table.remove(timers).fn()
				assert.same({ "TOPRIGHT" }, late.applied)
				assert.equal(0, #timers) -- found: no more looking
			end)

			it("gives up looking after a number of tries", function()
				looted(200, 2, "item:200")
				Summaries:BAG_UPDATE_DELAYED()
				local looks = 1
				while #timers > 0 do
					table.remove(timers).fn()
					looks = looks + 1
					assert.is_true(looks < 50, "never gave up")
				end
				assert.equal(10, looks)
			end)

			it("does not keep looking when no frame wants the coin", function()
				itemConfig.junkIndicator.enabled = false
				looted(200, 2, "item:200")
				Summaries:BAG_UPDATE_DELAYED()
				assert.equal(0, #timers)
			end)

			it("is skipped quietly when the row never appears", function()
				looted(200, 2, "item:200")
				assert.has_no.errors(function()
					Summaries:BAG_UPDATE_DELAYED()
					while #timers > 0 do
						table.remove(timers).fn()
					end
				end)
			end)

			it("is drawn even when the summary row is turned off", function()
				summariesCfg.junk.enabled = false
				rows["item:200"] = row()
				looted(200, 2, "item:200")
				Summaries:BAG_UPDATE_DELAYED()
				assert.same({ "TOPRIGHT" }, rows["item:200"].applied)
				-- ...and no summary row is shown.
				assert.equal(0, #shownRows())
			end)
		end)

		describe("the summary row", function()
			it("says 'Vendor Items' with the slot count", function()
				local payload = Summaries:BuildJunkPayload(5, 1000, true)
				assert.equal("Vendor Items: 5", payload.textFn())
			end)

			it("says just 'Vendor Items' when the count is off", function()
				summariesCfg.junk.showItemCount = false
				assert.equal("Vendor Items", Summaries:BuildJunkPayload(5, 1000, true).textFn())
			end)

			it("is shown when a looted item is one Vendor will sell, even if it is not junk", function()
				Summaries:OnItemLooted("RLF_ITEM_LOOTED", 200, 2)
				Summaries:BAG_UPDATE_DELAYED()
				local rows = shownRows()
				assert.equal(1, #rows)
				assert.equal("SUMMARY_JUNK", rows[1].key)
				assert.equal("Vendor Items: 2", rows[1].textFn())
				local gold, silver, copper = rows[1].coinDataFn()
				assert.same({ 0, 8, 0 }, { gold, silver, copper }) -- 800 copper
			end)

			it("is not shown when a looted item is one Vendor keeps", function()
				Summaries:OnItemLooted("RLF_ITEM_LOOTED", 100, 0) -- grey, but on a keep list
				vendorActions["0:4"] = nil
				Summaries:BAG_UPDATE_DELAYED()
				assert.equal(0, #shownRows())
			end)

			it("is not shown for an item Vendor would only destroy", function()
				Summaries:OnItemLooted("RLF_ITEM_LOOTED", 101, 0)
				Summaries:BAG_UPDATE_DELAYED()
				assert.equal(0, #shownRows())
			end)

			it("asks again only after the next loot, not on every bag change", function()
				Summaries:OnItemLooted("RLF_ITEM_LOOTED", 200, 2)
				Summaries:BAG_UPDATE_DELAYED()
				Summaries:BAG_UPDATE_DELAYED()
				assert.equal(1, #shownRows())
			end)

			it("falls back to poor quality items when the option is off", function()
				summariesCfg.junk.useVendor = false
				-- Grey junk starts a summary again, counted by quality, not by Vendor.
				Summaries:OnItemLooted("RLF_ITEM_LOOTED", 100, 0)
				Summaries:BAG_UPDATE_DELAYED()
				local rows = shownRows()
				assert.equal(1, #rows)
				assert.equal("Junk to sell: 3 slots", rows[1].textFn())
			end)
		end)
	end)

	describe("lifecycle", function()
		it("listens for bag changes and for junk being looted when enabled", function()
			Summaries:OnEnable()
			assert.is_true(registeredEvents.BAG_UPDATE_DELAYED)
			assert.is_true(registeredEvents.PLAYER_ENTERING_WORLD)
			assert.equal("OnItemLooted", registeredMessages.RLF_ITEM_LOOTED)
		end)

		it("stops listening when disabled, and forgets a pending junk summary", function()
			Summaries:OnEnable()
			Summaries.junkPending = true
			Summaries:OnDisable()
			assert.is_nil(registeredEvents.BAG_UPDATE_DELAYED)
			assert.is_nil(registeredMessages.RLF_ITEM_LOOTED)
			assert.is_false(Summaries.junkPending)
		end)

		it("enables itself only when some frame uses it", function()
			Summaries:OnInitialize()
			assert.equal(1, Summaries.enabledCalls)
			ns.DbAccessor.IsFeatureNeededByAnyFrame = function()
				return false
			end
			Summaries:OnInitialize()
			assert.equal(1, Summaries.disabledCalls)
		end)

		it("starts from how the bags are on arrival, without announcing them", function()
			local items = {}
			for slot = 1, 100 do
				items[slot] = {}
			end
			bags = { [0] = bag(100, items) } -- full on login
			Summaries:PLAYER_ENTERING_WORLD()
			assert.equal(Summaries.BagLevel.FULL, Summaries.bagLevel)
			assert.equal(0, #shownRows())

			-- Still full on the next bag update: nothing new to say.
			Summaries:CheckBagSpace()
			assert.equal(0, #shownRows())
		end)
	end)

	describe("options preview rows", function()
		it("shows one row for each summary the frame has on", function()
			local shown = {}
			ns.Summaries = Summaries
			ns.DbAccessor.Feature = function()
				return { enabled = true, junk = { enabled = true }, bagSpace = { enabled = false } }
			end
			ns.LootElementBase = {
				fromPayload = function(_, payload)
					shown[#shown + 1] = payload.key
					return { Show = function() end }
				end,
			}
			Summaries.IsEnabled = function()
				return true
			end
			assert(loadfile("RPGLootFeed/Features/Summaries/SummariesSample.lua"))("TestAddon", ns)

			Summaries:GetSampleRows(1, { summaries = { enabled = true } })

			assert.same({ "sample_summary_junk" }, shown)
		end)
	end)
end)
