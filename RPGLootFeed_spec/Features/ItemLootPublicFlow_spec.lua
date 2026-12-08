--- ItemLoot through the real public stream, Core's consumer and the frame checks.
---@diagnostic disable: need-check-nil
local assert = require("luassert")
local busted = require("busted")
local stub = busted.stub
local before_each = busted.before_each
local after_each = busted.after_each
local describe = busted.describe
local it = busted.it

local itemLootModule = require("RPGLootFeed_spec._mocks.Internal.itemLootModule")
local makeItemInfo = itemLootModule.makeItemInfo
local fakeCallbackHandler = require("RPGLootFeed_spec._mocks.Libs.CallbackHandler")

describe("ItemLoot on the public stream", function()
	local ns, ItemLoot, sent, messages, played, moduleStates, info, libStub, originalSecureCall, originalFrameMixin

	local function load(path)
		return assert(loadfile("RPGLootFeed/" .. path))("TestAddon", ns)
	end

	before_each(function()
		sent, messages, played, moduleStates = {}, {}, {}, {}
		originalSecureCall = _G.securecallfunction
		originalFrameMixin = _G.LootDisplayFrameMixin
		_G.securecallfunction = function(fn, ...)
			return fn(...)
		end

		ns, ItemLoot = itemLootModule.load()
		libStub = stub(_G, "LibStub").returns(fakeCallbackHandler)
		ns.SendMessage = function(_, channel, ...)
			if channel == "RLF_NEW_LOOT" then
				table.insert(sent, (...))
			else
				table.insert(messages, { channel, ... })
			end
		end
		ns.SoundService = {
			PlaySound = function(_, sound)
				table.insert(played, sound)
			end,
		}
		ns.WoWAPI = {
			PublicAPI = {
				IsSecretValue = function()
					return false
				end,
				GetTime = function()
					return 1
				end,
			},
			ItemLoot = ItemLoot.itemLootApi,
		}
		ns.DbAccessor.UpdateFeatureModuleState = function(_, key)
			table.insert(moduleStates, key)
		end
		ns.db.global.frames = {
			MAIN = {
				features = {
					itemLoot = { enabled = true, itemQualitySettings = ns.db.global.item.itemQualitySettings },
				},
			},
		}

		ns.db.global.frames[1] = { features = { itemLoot = ns.db.global.item }, styling = { secondaryFontSize = 12 } }

		-- The renderer reads the item back from the client.
		info = makeItemInfo()
		ItemLoot.itemInfo = {
			new = function()
				local copy = {}
				for k, v in pairs(info) do
					copy[k] = v
				end
				return copy
			end,
		}

		load("Features/_Internals/PublicAPI.lua")
		load("Features/_Internals/PublicRenderers.lua")
		load("Features/_Internals/PublicEventRows.lua")
		load("Features/_Internals/PublicEnablement.lua")
		load("Features/ItemLoot/ItemLootRenderer.lua")
		load("LootDisplay/LootDisplayFrame/LootDisplayFrame.lua")
		ItemLoot.publicStream = ns.PublicStream
		ItemLoot:OnInitialize()
	end)

	after_each(function()
		libStub:revert()
		_G.securecallfunction = originalSecureCall
		_G.LootDisplayFrameMixin = originalFrameMixin
	end)

	local function frame()
		return setmetatable({ frameType = "MAIN" }, { __index = _G.LootDisplayFrameMixin })
	end

	local function summaries()
		local found = {}
		for _, message in ipairs(messages) do
			if message[1] == "RLF_ITEM_LOOTED" then
				table.insert(found, message)
			end
		end
		return found
	end

	--- Item Loot on two frames that differ in everything the renderer reads.
	local function twoFrames()
		local first = {}
		for k, v in pairs(ns.db.global.item) do
			first[k] = v
		end
		first.pricesForSellableItems = "Vendor"
		first.itemCountTextEnabled = true
		first.sounds = { mounts = { enabled = false, sound = "" } }
		local second = {}
		for k, v in pairs(first) do
			second[k] = v
		end
		second.enableIcon = false
		second.plainTextPrices = true
		second.itemCountTextWrapChar = 3
		second.itemHighlights = { mounts = true }
		second.junkIndicator = { enabled = true, corner = "TOPRIGHT" }
		second.sounds = { mounts = { enabled = true, sound = "second.ogg" } }
		ns.db.global.frames = {
			[1] = { features = { itemLoot = first }, styling = { fontSize = 10, secondaryFontSize = 8 } },
			[2] = { features = { itemLoot = second }, styling = { fontSize = 20, secondaryFontSize = 16 } },
		}
		ns.DbAccessor.Feature = function(_, frameId, key)
			return ns.db.global.frames[frameId].features[key]
		end
	end

	it("renders one looted item with each frame's own settings", function()
		twoFrames()
		info.itemQuality = 0
		info.IsMount = function()
			return true
		end

		ItemLoot:OnItemReadyToShow(info, 1, nil)
		local first, second = sent[1].ForFrame(1), sent[1].ForFrame(2)

		assert.equals(info.itemTexture, first.icon)
		assert.is_nil(second.icon)
		assert.equals(1, (first.secondaryCoinDataFn(0)))
		assert.is_nil(second.secondaryCoinDataFn(0))
		assert.is_truthy(second.secondaryTextFn(1):find("1g", 1, true))
		assert.is_false(first.highlight)
		assert.is_true(second.highlight)
		assert.is_nil(first.junkIndicator)
		assert.same({ corner = "TOPRIGHT" }, second.junkIndicator)
	end)

	it("sizes the price icon and the bag count icons from each frame's fonts", function()
		twoFrames()
		ns.db.global.frames[2].features.itemLoot.plainTextPrices = false
		ns.db.global.misc.showBagBankCounts = true
		ItemLoot.itemLootApi.GetItemInfo = function()
			return "Finkle's Lava Dredger"
		end
		ItemLoot.itemLootApi.GetItemCount = function()
			return 5
		end

		ItemLoot:OnItemReadyToShow(info, 1, nil)
		local first, second = sent[1].ForFrame(1), sent[1].ForFrame(2)

		assert.equals(8, (select(5, first.secondaryCoinDataFn(0))))
		assert.equals(16, (select(5, second.secondaryCoinDataFn(0))))
		local firstCount, firstOptions = first.itemCountFn()
		local secondCount, secondOptions = second.itemCountFn()
		assert.is_truthy(firstCount:find(":14:14|t", 1, true))
		assert.is_truthy(secondCount:find(":24:24|t", 1, true))
		assert.is_nil(firstOptions.wrapChar)
		assert.equals(3, secondOptions.wrapChar)
	end)

	it("plays the sound of an accepting frame that has one, once", function()
		twoFrames()
		info.IsMount = function()
			return true
		end

		ItemLoot:OnItemReadyToShow(info, 1, nil)
		sent[1].onAccepted({ sent[1].ForFrame(1), sent[1].ForFrame(2) })

		assert.same({ "second.ogg" }, played)
	end)

	describe("options preview", function()
		before_each(function()
			twoFrames()
			ns.L = { ["Item Loot"] = "Item Loot" }
			ItemLoot.itemLootApi.GetItemIconByID = function()
				return 134400
			end
			load("Features/ItemLoot/ItemLootSample.lua")
		end)

		local function preview(frameId)
			ItemLoot:GetSampleRows(frameId, ns.db.global.frames[frameId].features)
			return sent[#sent]
		end

		it("builds a row for its own frame, rendered with that frame's settings", function()
			local first, second = preview(1), preview(2)

			assert.equals(1, first.targetFrame)
			assert.equals(2, second.targetFrame)
			assert.is_true(first.isSampleRow)
			assert.equals("Item Loot", first.sampleTooltipText)
			assert.equals(134400, first.icon)
			assert.is_nil(second.icon)
			assert.equals("x2", first.amountTextFn(0))
			assert.equals(2, first.quantity)
			assert.is_not_nil(first.secondaryCoinDataFn(0))
			assert.is_nil(second.secondaryCoinDataFn(0))
		end)

		it("shows on a frame that filters out the sample item's quality", function()
			ns.db.global.frames[1].features.itemLoot.itemQualitySettings =
				{ [ns.ItemQualEnum.Rare] = { enabled = false } }
			ns.db.global.frames[1].features.itemLoot.ignoreItemIds = { 14344 }

			local row = preview(1)

			local first = setmetatable({ frameType = 1 }, { __index = _G.LootDisplayFrameMixin })
			assert.is_true(first:PassesPerFrameFilters(row))
		end)

		it("shows a made-up item count in the frame's style", function()
			local count, options = preview(2).itemCountFn()

			assert.equals(14, count)
			assert.equals(3, options.wrapChar)
		end)

		it("shows no item count on a frame that turns it off", function()
			ns.db.global.frames[1].features.itemLoot.itemCountTextEnabled = false

			assert.is_nil(preview(1).itemCountFn())
		end)

		it("plays no sound", function()
			local row = preview(2)

			assert.is_nil(row.onAccepted)
			assert.is_nil(row.ForFrame)
		end)

		it("shows nothing on a frame without Item Loot", function()
			ns.db.global.frames[1].features.itemLoot.enabled = false

			ItemLoot:GetSampleRows(1, ns.db.global.frames[1].features)

			assert.same({}, sent)
		end)
	end)

	it("tells Summaries about an item every frame filters out", function()
		ns.db.global.item.itemQualitySettings[info.itemQuality].enabled = false

		ItemLoot:OnItemReadyToShow(info, 1, nil)

		assert.is_false(frame():PassesPerFrameFilters(sent[1]))
		assert.same({ { "RLF_ITEM_LOOTED", info.itemId, info.itemQuality, info.itemLink } }, summaries())
	end)

	it("plays the item's sound only once a frame accepts the row", function()
		ns.db.global.item.sounds.mounts = { enabled = true, sound = "mount.ogg" }
		info.IsMount = function()
			return true
		end

		ItemLoot:OnItemReadyToShow(info, 1, nil)
		assert.same({}, played)

		sent[1].onAccepted({ sent[1].ForFrame(1) })
		assert.same({ "mount.ogg" }, played)
	end)

	it("recolors a quest item's text while the row keeps the item's own link", function()
		ns.db.global.item.textStyleOverrides.quest.enabled = true
		info.IsQuestItem = function()
			return true
		end

		ItemLoot:OnItemReadyToShow(info, 1, nil)
		local element = sent[1].ForFrame(1)
		local link = element.textFn()

		assert.equals(info.itemLink, link)
		assert.equals((info.itemLink:gsub("|c.-|", "|cFFFFFFFF|")), element.textFn(0, link))
	end)

	it("serves a subscriber with no frame: an event and no row on screen, and no sound", function()
		ns.DbAccessor.IsFeatureNeededByAnyFrame = function()
			return false
		end
		ns.db.global.frames.MAIN.features.itemLoot.enabled = false
		ns.db.global.item.sounds.mounts = { enabled = true, sound = "mount.ogg" }
		info.IsMount = function()
			return true
		end
		local received = {}
		ns.PublicAPI.RegisterCallback({}, "ItemLoot", function(_, event)
			table.insert(received, event)
		end)

		assert.same({ "itemLoot" }, moduleStates)
		assert.is_true(ItemLoot._settings:IsNeeded())

		ItemLoot:OnItemReadyToShow(info, 2, nil)

		assert.equals(1, #received)
		assert.equals(2, received[1].quantity)
		assert.is_false(frame():IsFeatureEnabled(sent[1]))
		assert.same({}, played)
		assert.equals(1, #summaries())
	end)
end)
