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
