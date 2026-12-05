---@diagnostic disable: need-check-nil
local assert = require("luassert")
local match = require("luassert.match")
local busted = require("busted")
local before_each = busted.before_each
local describe = busted.describe
local it = busted.it
local spy = busted.spy
local stub = busted.stub

local itemLootModule = require("RPGLootFeed_spec._mocks.Internal.itemLootModule")
local makeItemInfo = itemLootModule.makeItemInfo

describe("ItemLoot Module", function()
	local _ = match._
	---@type RLF_ItemLoot, table
	local ItemLoot, ns, sendMessageSpy, published

	before_each(function()
		local seen
		ns, ItemLoot, seen = itemLootModule.load()
		published, sendMessageSpy = seen.published, seen.sendMessageSpy
	end)

	describe("lifecycle", function()
		it("has expected interface functions after load", function()
			assert.is_function(ItemLoot.OnInitialize)
			assert.is_function(ItemLoot.OnEnable)
			assert.is_function(ItemLoot.OnDisable)
			assert.is_function(ItemLoot.SetEquippableArmorClass)
			assert.is_function(ItemLoot.OnItemReadyToShow)
			assert.is_function(ItemLoot.ShowItemLoot)
			assert.is_function(ItemLoot.BuildEvent)
		end)

		it("exposes itemLootApi on the module", function()
			assert.is_table(ItemLoot.itemLootApi)
		end)

		it("enables when any frame needs itemLoot", function()
			ns.DbAccessor.IsFeatureNeededByAnyFrame = function()
				return true
			end
			spy.on(ItemLoot, "Enable")
			spy.on(ItemLoot, "Disable")

			ItemLoot:OnInitialize()

			assert.spy(ItemLoot.Enable).was.called(1)
			assert.spy(ItemLoot.Disable).was_not.called()
		end)

		it("disables when no frame needs itemLoot", function()
			ns.DbAccessor.IsFeatureNeededByAnyFrame = function()
				return false
			end
			spy.on(ItemLoot, "Enable")
			spy.on(ItemLoot, "Disable")

			ItemLoot:OnInitialize()

			assert.spy(ItemLoot.Disable).was.called(1)
			assert.spy(ItemLoot.Enable).was_not.called()
		end)

		it("initializes pendingItemRequests on OnInitialize", function()
			ItemLoot:OnInitialize()

			assert.is_table(ItemLoot.pendingItemRequests)
		end)

		it("registers events on OnEnable", function()
			spy.on(ItemLoot, "RegisterEvent")

			ItemLoot:OnEnable()

			assert.spy(ItemLoot.RegisterEvent).was.called_with(_, "CHAT_MSG_LOOT")
			assert.spy(ItemLoot.RegisterEvent).was.called_with(_, "GET_ITEM_INFO_RECEIVED")
		end)

		it("unregisters events on OnDisable", function()
			spy.on(ItemLoot, "UnregisterEvent")

			ItemLoot:OnDisable()

			assert.spy(ItemLoot.UnregisterEvent).was.called_with(_, "CHAT_MSG_LOOT")
			assert.spy(ItemLoot.UnregisterEvent).was.called_with(_, "GET_ITEM_INFO_RECEIVED")
		end)

		it("calls SetEquippableArmorClass when expansion is in CATA-MOP range", function()
			ItemLoot.itemLootApi.GetExpansionLevel = function()
				return 10 -- CATA
			end
			spy.on(ItemLoot, "SetEquippableArmorClass")

			ItemLoot:OnEnable()

			assert.spy(ItemLoot.SetEquippableArmorClass).was.called(1)
		end)

		it("does not call SetEquippableArmorClass outside CATA-MOP range", function()
			ItemLoot.itemLootApi.GetExpansionLevel = function()
				return 9 -- before CATA
			end
			spy.on(ItemLoot, "SetEquippableArmorClass")

			ItemLoot:OnEnable()

			assert.spy(ItemLoot.SetEquippableArmorClass).was_not.called()
		end)
	end)

	describe("SetEquippableArmorClass", function()
		it("returns early for caster classes (MAGE)", function()
			ItemLoot.itemLootApi.UnitClass = function()
				return "Mage", "MAGE"
			end
			-- Should not error and should not set armorClassMapping
			ItemLoot:SetEquippableArmorClass()
			-- No error = pass
		end)

		it("registers bucket event at low level for non-casters", function()
			ItemLoot.itemLootApi.UnitClass = function()
				return "Warrior", "WARRIOR"
			end
			ItemLoot.itemLootApi.UnitLevel = function()
				return 20 -- below 40
			end
			spy.on(ItemLoot, "RegisterBucketEvent")

			ItemLoot:SetEquippableArmorClass()

			assert.spy(ItemLoot.RegisterBucketEvent).was.called_with(_, "PLAYER_LEVEL_UP", 1, "SetEquippableArmorClass")
		end)

		it("sets legacy armor class mapping below level 40", function()
			ItemLoot.itemLootApi.UnitClass = function()
				return "Warrior", "WARRIOR"
			end
			ItemLoot.itemLootApi.UnitLevel = function()
				return 20
			end
			ns.legacyArmorClassMappingLowLevel = { sentinel = true }

			ItemLoot:SetEquippableArmorClass()

			assert.equals(ns.legacyArmorClassMappingLowLevel, ns.armorClassMapping)
		end)

		it("sets standard armor class mapping at level 40+", function()
			ItemLoot.itemLootApi.UnitClass = function()
				return "Warrior", "WARRIOR"
			end
			ItemLoot.itemLootApi.UnitLevel = function()
				return 60
			end
			ns.standardArmorClassMapping = { sentinel = true }

			ItemLoot:SetEquippableArmorClass()

			assert.equals(ns.standardArmorClassMapping, ns.armorClassMapping)
		end)
	end)

	describe("CHAT_MSG_LOOT", function()
		local GUID = "Player-1234-ABCD1234"
		local ITEM_LINK = "|cffa335ee|Hitem:18803::::::::60:::::|h[Finkle's Lava Dredger]|h|r"

		before_each(function()
			ItemLoot:OnInitialize()
			ItemLoot.itemLootApi.GetPlayerGuid = function()
				return GUID
			end
		end)

		it("ignores messages flagged as secret values", function()
			ItemLoot.itemLootApi.IssecretValue = function()
				return true
			end
			spy.on(ItemLoot, "ShowItemLoot")
			local msg = "You receive loot: " .. ITEM_LINK

			ItemLoot:CHAT_MSG_LOOT("CHAT_MSG_LOOT", msg, "Player", nil, nil, nil, nil, nil, nil, nil, nil, nil, GUID)

			assert.spy(ItemLoot.ShowItemLoot).was_not.called()
		end)

		it("ignores raid loot history messages", function()
			spy.on(ItemLoot, "ShowItemLoot")
			local msg = "|HlootHistory:1:18803:" .. ITEM_LINK

			ItemLoot:CHAT_MSG_LOOT("CHAT_MSG_LOOT", msg, "Player", nil, nil, nil, nil, nil, nil, nil, nil, nil, GUID)

			assert.spy(ItemLoot.ShowItemLoot).was_not.called()
		end)

		it("ignores loot from other players (Retail: guid mismatch)", function()
			ItemLoot.isRetail = function()
				return true
			end
			spy.on(ItemLoot, "ShowItemLoot")
			local msg = "You receive loot: " .. ITEM_LINK
			local otherGuid = "Other-1234-DEADBEEF"

			ItemLoot:CHAT_MSG_LOOT(
				"CHAT_MSG_LOOT",
				msg,
				"Player",
				nil,
				nil,
				nil,
				nil,
				nil,
				nil,
				nil,
				nil,
				nil,
				otherGuid
			)

			assert.spy(ItemLoot.ShowItemLoot).was_not.called()
		end)

		it("ignores loot from other players (Classic: playerName2 mismatch)", function()
			ItemLoot.isRetail = function()
				return false
			end
			ItemLoot.itemLootApi.UnitName = function()
				return "MyChar"
			end
			spy.on(ItemLoot, "ShowItemLoot")
			local msg = "You receive loot: " .. ITEM_LINK

			ItemLoot:CHAT_MSG_LOOT(
				"CHAT_MSG_LOOT",
				msg,
				"Player",
				nil,
				nil,
				nil,
				"OtherChar",
				nil,
				nil,
				nil,
				nil,
				nil,
				nil
			)

			assert.spy(ItemLoot.ShowItemLoot).was_not.called()
		end)

		it("ignores a same-name character on another realm whose guid differs (issue #665)", function()
			ItemLoot.itemLootApi.UnitName = function()
				return "MyChar"
			end
			local showSpy = spy.on(ItemLoot, "ShowItemLoot")
			local msg = "You receive loot: " .. ITEM_LINK

			ItemLoot:CHAT_MSG_LOOT(
				"CHAT_MSG_LOOT",
				msg,
				"MyChar-OtherRealm",
				nil,
				nil,
				"MyChar-OtherRealm",
				nil,
				nil,
				nil,
				nil,
				nil,
				42,
				"Player-9999-DEADBEEF"
			)

			assert.spy(showSpy).was_not.called()
		end)

		it("logs who the event named, the guid, the chat line and why it decided", function()
			ItemLoot.itemLootApi.UnitName = function()
				return "MyChar"
			end
			local logSpy = spy.on(ItemLoot, "LogInfo")
			local msg = "You receive loot: " .. ITEM_LINK

			ItemLoot:CHAT_MSG_LOOT(
				"CHAT_MSG_LOOT",
				msg,
				"MyChar",
				nil,
				nil,
				"MyChar",
				nil,
				nil,
				nil,
				nil,
				nil,
				1234,
				GUID
			)

			local found
			for _, call in ipairs(logSpy.calls) do
				if call.vals[2] == "CHAT_MSG_LOOT sender" then
					found = call.vals[6]
				end
			end
			assert.is_string(found)
			assert.is_truthy(found:find("me=true", 1, true))
			assert.is_truthy(found:find("playerName2=MyChar", 1, true))
			assert.is_truthy(found:find("guid=" .. GUID, 1, true))
			assert.is_truthy(found:find("lineID=1234", 1, true))
		end)

		it("processes own loot (Retail: guid match)", function()
			ItemLoot.isRetail = function()
				return true
			end
			local showSpy = spy.on(ItemLoot, "ShowItemLoot")
			local msg = "You receive loot: " .. ITEM_LINK

			ItemLoot:CHAT_MSG_LOOT("CHAT_MSG_LOOT", msg, "Player", nil, nil, nil, nil, nil, nil, nil, nil, nil, GUID)

			assert.spy(showSpy).was.called(1)
		end)

		it("processes own loot (Classic: playerName2 match)", function()
			ItemLoot.isRetail = function()
				return false
			end
			ItemLoot.itemLootApi.UnitName = function()
				return "MyChar"
			end
			local showSpy = spy.on(ItemLoot, "ShowItemLoot")
			local msg = "You receive loot: " .. ITEM_LINK

			ItemLoot:CHAT_MSG_LOOT(
				"CHAT_MSG_LOOT",
				msg,
				"Player",
				nil,
				nil,
				"MyChar",
				nil,
				nil,
				nil,
				nil,
				nil,
				nil,
				nil
			)

			assert.spy(showSpy).was.called(1)
		end)

		it("processes own loot when playerName2 carries a realm suffix", function()
			ItemLoot.itemLootApi.UnitName = function()
				return "MyChar"
			end
			local showSpy = spy.on(ItemLoot, "ShowItemLoot")
			local msg = "You receive loot: " .. ITEM_LINK

			ItemLoot:CHAT_MSG_LOOT(
				"CHAT_MSG_LOOT",
				msg,
				"Player",
				nil,
				nil,
				"MyChar-SomeRealm",
				nil,
				nil,
				nil,
				nil,
				nil,
				nil
			)

			assert.spy(showSpy).was.called(1)
		end)

		it("processes own loot by GUID when the name does not match", function()
			ItemLoot.itemLootApi.UnitName = function()
				return "MyChar"
			end
			local showSpy = spy.on(ItemLoot, "ShowItemLoot")
			local msg = "You receive loot: " .. ITEM_LINK

			ItemLoot:CHAT_MSG_LOOT(
				"CHAT_MSG_LOOT",
				msg,
				"Player",
				nil,
				nil,
				"Charname Xyz",
				nil,
				nil,
				nil,
				nil,
				nil,
				nil,
				GUID
			)

			assert.spy(showSpy).was.called(1)
		end)

		it("passes correct itemLink to ShowItemLoot for single-item message", function()
			ItemLoot.isRetail = function()
				return true
			end
			local capturedLink
			stub(ItemLoot, "ShowItemLoot", function(_, _, link, _)
				capturedLink = link
			end)
			local msg = "You receive loot: " .. ITEM_LINK

			ItemLoot:CHAT_MSG_LOOT("CHAT_MSG_LOOT", msg, "Player", nil, nil, nil, nil, nil, nil, nil, nil, nil, GUID)

			assert.equals(ITEM_LINK, capturedLink)
		end)

		it("handles item upgrade (2 item links): fromLink and itemLink both passed", function()
			ItemLoot.isRetail = function()
				return true
			end
			local capturedFrom, capturedLink
			stub(ItemLoot, "ShowItemLoot", function(_, _, link, from)
				capturedLink = link
				capturedFrom = from
			end)
			local fromLink = "|cffa335ee|Hitem:18789::::::::60:::::|h[Old Item]|h|r"
			local msg = "You upgrade " .. fromLink .. " to " .. ITEM_LINK

			ItemLoot:CHAT_MSG_LOOT("CHAT_MSG_LOOT", msg, "Player", nil, nil, nil, nil, nil, nil, nil, nil, nil, GUID)

			assert.equals(fromLink, capturedFrom)
			assert.equals(ITEM_LINK, capturedLink)
		end)
	end)

	describe("GET_ITEM_INFO_RECEIVED", function()
		local ITEM_ID = 18803
		local ITEM_LINK = "|cffa335ee|Hitem:18803::::::::60:::::|h[Finkle's Lava Dredger]|h|r"

		before_each(function()
			ItemLoot:OnInitialize()
		end)

		it("ignores unknown itemIDs not in pendingItemRequests", function()
			spy.on(ItemLoot, "OnItemReadyToShow")

			ItemLoot:GET_ITEM_INFO_RECEIVED("GET_ITEM_INFO_RECEIVED", ITEM_ID, true)

			assert.spy(ItemLoot.OnItemReadyToShow).was_not.called()
		end)

		it("calls OnItemReadyToShow on success with valid ItemInfo", function()
			local info = makeItemInfo()
			ns.ItemInfo.new = function()
				return info
			end
			ItemLoot.pendingItemRequests[ITEM_ID] = { ITEM_LINK, 1, nil }
			spy.on(ItemLoot, "OnItemReadyToShow")

			ItemLoot:GET_ITEM_INFO_RECEIVED("GET_ITEM_INFO_RECEIVED", ITEM_ID, true)

			assert.spy(ItemLoot.OnItemReadyToShow).was.called(1)
			assert.is_nil(ItemLoot.pendingItemRequests[ITEM_ID])
		end)

		describe("telling the Summaries feature an item was looted", function()
			local function lootedMessages()
				local found = {}
				for _, call in ipairs(sendMessageSpy.calls) do
					if call.vals[2] == "RLF_ITEM_LOOTED" then
						table.insert(found, { itemId = call.vals[3], quality = call.vals[4], key = call.vals[5] })
					end
				end
				return found
			end

			it("sends the item and its quality for a poor quality item", function()
				local info = makeItemInfo({ itemId = 1234, itemQuality = 0 })
				ItemLoot:OnItemReadyToShow(info, 1, nil)
				assert.same({ { itemId = 1234, quality = 0, key = info.itemLink } }, lootedMessages())
			end)

			it("sends it for any other item too, since Vendor may sell it", function()
				local info = makeItemInfo({ itemId = 77, itemQuality = 4 })
				ItemLoot:OnItemReadyToShow(info, 1, nil)
				assert.same({ { itemId = 77, quality = 4, key = info.itemLink } }, lootedMessages())
			end)
		end)

		it("errors when success=false for a pending item", function()
			ItemLoot.pendingItemRequests[ITEM_ID] = { ITEM_LINK, 1, nil }

			assert.has_error(function()
				ItemLoot:GET_ITEM_INFO_RECEIVED("GET_ITEM_INFO_RECEIVED", ITEM_ID, false)
			end)
		end)

		it("returns early without calling OnItemReadyToShow when ItemInfo:new returns nil", function()
			ns.ItemInfo.new = function()
				return nil
			end
			ItemLoot.pendingItemRequests[ITEM_ID] = { ITEM_LINK, 1, nil }
			spy.on(ItemLoot, "OnItemReadyToShow")

			ItemLoot:GET_ITEM_INFO_RECEIVED("GET_ITEM_INFO_RECEIVED", ITEM_ID, true)

			assert.spy(ItemLoot.OnItemReadyToShow).was_not.called()
		end)
	end)

	describe("BuildEvent", function()
		local FROM_LINK = "|cffa335ee|Hitem:18789::::::::60:::::|h[Old]|h|r"

		it("carries the looted item", function()
			local info = makeItemInfo()

			local event = ItemLoot:BuildEvent(info, 3)

			assert.equals("ItemLoot", event.type)
			assert.equals(info.itemLink, event.key)
			assert.equals(3, event.quantity)
			assert.is_true(event.isPlayer)
			assert.equals("CHAT_MSG_LOOT", event.source)
			assert.equals(info.itemId, event.id)
			assert.equals(info.itemLink, event.link)
			assert.equals(info.itemQuality, event.quality)
			assert.equals(info.itemTexture, event.icon)
		end)

		it("keeps the icon whatever the frames' icon settings say", function()
			ns.db.global.item.enableIcon = false
			ns.db.global.misc.hideAllIcons = true

			assert.equals(123456, ItemLoot:BuildEvent(makeItemInfo(), 1).icon)
		end)

		it("carries the inputs of the per-frame filters", function()
			local info = makeItemInfo({ itemId = 18803, itemQuality = 2, classID = 4 })

			assert.same({ itemId = 18803, itemQuality = 2, itemClassId = 4 }, ItemLoot:BuildEvent(info, 1).filter)
		end)

		it("is built whatever quality tiers the frames show", function()
			ns.db.global.item.itemQualitySettings[2] = { enabled = false, duration = 3 }

			assert.is_not_nil(ItemLoot:BuildEvent(makeItemInfo({ itemQuality = 2 }), 1))
		end)

		it("carries the item facts", function()
			local function yes()
				return true
			end
			local info = makeItemInfo({
				itemLevel = 55,
				subclassID = 3,
				sellPrice = 250,
				itemEquipLoc = "INVTYPE_HEAD",
				itemRolls = { tertiaryStat = 1, numSockets = 2, isIndestructible = true },
				IsKeystone = yes,
				IsMount = yes,
				IsLegendary = yes,
				IsQuestItem = yes,
				StartsQuest = yes,
				IsAppearanceCollected = function()
					return false
				end,
			})

			assert.same({
				itemLevel = 55,
				subclassId = 3,
				sellPrice = 250,
				equipLoc = "INVTYPE_HEAD",
				isKeystone = true,
				isMount = true,
				isLegendary = true,
				isQuestItem = true,
				startsQuest = true,
				tertiaryStat = 1,
				numSockets = 2,
				isIndestructible = true,
				isUpgrade = false,
				isNewAppearance = true,
			}, ItemLoot:BuildEvent(info, 1).item)
		end)

		it("marks gear better than what is equipped as an upgrade", function()
			ItemLoot.itemLootApi.GetInventoryItemLink = function()
				return FROM_LINK
			end
			ns.equipSlotMap = { INVTYPE_HEAD = 1 }
			ns.ItemInfo.new = function()
				return makeItemInfo({ itemLevel = 50 })
			end
			local info = makeItemInfo({
				itemLevel = 55,
				itemEquipLoc = "INVTYPE_HEAD",
				IsEligibleEquipment = function()
					return true
				end,
			})

			assert.is_true(ItemLoot:BuildEvent(info, 1).item.isUpgrade)
		end)

		it("keys an upgrade apart and names what it replaced", function()
			ns.ItemInfo.new = function()
				return makeItemInfo({ itemLevel = 50 })
			end
			local info = makeItemInfo()

			local event = ItemLoot:BuildEvent(info, 1, FROM_LINK)

			assert.equals("UPGRADE_" .. info.itemLink, event.key)
			assert.equals(info.itemLink, event.link)
			assert.equals(FROM_LINK, event.item.fromLink)
			assert.equals(50, event.item.fromItemLevel)
		end)
	end)

	describe("OnItemReadyToShow", function()
		before_each(function()
			ItemLoot:OnInitialize()
		end)

		it("publishes the item's event", function()
			local info = makeItemInfo()

			ItemLoot:OnItemReadyToShow(info, 2, nil)

			assert.equals(1, #published)
			assert.same(ItemLoot:BuildEvent(info, 2), published[1])
		end)
	end)
end)
