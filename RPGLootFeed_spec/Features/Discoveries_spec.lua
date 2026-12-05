local assert = require("luassert")
local busted = require("busted")
local before_each = busted.before_each
local describe = busted.describe
local it = busted.it

local useModuleSettings = require("RPGLootFeed_spec._mocks.Internal.moduleSettings")

describe("Discoveries module", function()
	local Discoveries, ns, shown, config, enabled, disabled, registered, unregistered

	before_each(function()
		shown, enabled, disabled, registered, unregistered = {}, 0, 0, {}, {}
		config = { enabled = true, enableIcon = true, textColor = { 1, 0.5, 0, 1 } }
		ns = {
			DefaultIcons = { DISCOVERY = 132048 },
			ItemQualEnum = { Common = 1 },
			FeatureModule = { Discoveries = "Discoveries" },
			LogDebug = function() end,
			LogInfo = function() end,
			db = { global = { misc = { hideAllIcons = false } } },
			FeatureRegistry = {
				HasPublicSubscriber = function()
					return false
				end,
			},
			DbAccessor = {
				AnyFeatureConfig = function()
					return config
				end,
				IsFeatureNeededByAnyFrame = function()
					return config.enabled
				end,
			},
		}
		-- Message numbers as two clients have them: Retail/Forever and Classic Era.
		ns.WoWAPI = {
			UIErrors = {
				GetMessageName = function(messageType)
					return ({
						[313] = "ERR_QUEST_OBJECTIVE_COMPLETE_S",
						[314] = "ERR_QUEST_UNKNOWN_COMPLETE",
						[315] = "ERR_QUEST_ADD_KILL_SII",
						[316] = "ERR_QUEST_ADD_FOUND_SII",
						[317] = "ERR_QUEST_ADD_ITEM_SII",
						[297] = "ERR_QUEST_ADD_KILL_SII",
						[299] = "ERR_QUEST_ADD_ITEM_SII",
						[396] = "ERR_ZONE_EXPLORED",
						[412] = "ERR_ZONE_EXPLORED",
						[1] = "ERR_INV_FULL",
					})[messageType]
				end,
			},
		}
		ns.LootElementBase = {
			fromPayload = function(_, payload)
				return {
					Show = function()
						table.insert(shown, payload)
					end,
				}
			end,
		}
		ns.DI = {
			registry = {
				LootElementBase = ns.LootElementBase,
				DefaultIcons = ns.DefaultIcons,
				ItemQualEnum = ns.ItemQualEnum,
			},
			Resolve = function(self, name)
				return self.registry[name]
			end,
		}
		ns.FeatureBase = {
			new = function(_, name, deps)
				local module = {
					moduleName = name,
					Enable = function()
						enabled = enabled + 1
					end,
					Disable = function()
						disabled = disabled + 1
					end,
					RegisterEvent = function(_, event)
						table.insert(registered, event)
					end,
					UnregisterEvent = function(_, event)
						table.insert(unregistered, event)
					end,
					LogDebug = function() end,
					LogInfo = function() end,
				}
				for field, dep in pairs(deps.di or {}) do
					module[field] = ns.DI:Resolve(dep)
				end
				return module
			end,
		}
		useModuleSettings(ns, "Discoveries", "discoveries")
		Discoveries = assert(loadfile("RPGLootFeed/Features/Discoveries/Discoveries.lua"))("TestAddon", ns)
	end)

	describe("IsDiscoveryMessage", function()
		it("accepts a discovery message", function()
			assert.is_true(Discoveries:IsDiscoveryMessage(412, "Discovered: The Pillar of Ash"))
		end)

		it("works with another client's number for the same message", function()
			assert.is_true(Discoveries:IsDiscoveryMessage(396, "Discovered: Northshire Abbey"))
		end)

		it("ignores a message type that is not a discovery, such as an objective", function()
			assert.is_false(Discoveries:IsDiscoveryMessage(315, "Firegut Ogre Mage slain: 5/15"))
		end)

		it("ignores an empty or missing message", function()
			assert.is_false(Discoveries:IsDiscoveryMessage(412, ""))
			assert.is_false(Discoveries:IsDiscoveryMessage(412, nil))
			assert.is_false(Discoveries:IsDiscoveryMessage(nil, "x"))
		end)
	end)

	describe("BuildPayload", function()
		it("shows the game's own text, in the configured color, with the discovery icon", function()
			local payload = Discoveries:BuildPayload("Discovered: The Pillar of Ash")
			assert.equal("Discoveries", payload.type)
			assert.equal("Discovered: The Pillar of Ash", payload.textFn())
			assert.same({ 1, 0.5, 0, 1 }, { payload.r, payload.g, payload.b, payload.a })
			assert.equal(132048, payload.icon)
			assert.equal(Discoveries, payload.moduleRef)
		end)

		it("gives each area its own row", function()
			assert.are_not.equal(
				Discoveries:BuildPayload("Discovered: The Pillar of Ash").key,
				Discoveries:BuildPayload("Discovered: Thunder Bluff").key
			)
		end)

		it("leaves out the icon when the frame turns it off", function()
			config.enableIcon = false
			assert.is_nil(Discoveries:BuildPayload("Discovered: The Pillar of Ash").icon)
		end)

		it("leaves out the icon when all icons are hidden", function()
			ns.db.global.misc.hideAllIcons = true
			assert.is_nil(Discoveries:BuildPayload("Discovered: The Pillar of Ash").icon)
		end)
	end)

	describe("UI_INFO_MESSAGE", function()
		it("shows a row for a discovery", function()
			Discoveries:UI_INFO_MESSAGE("UI_INFO_MESSAGE", 412, "Discovered: The Pillar of Ash")
			assert.equal(1, #shown)
			assert.equal("Discovered: The Pillar of Ash", shown[1].textFn())
		end)

		it("shows nothing for objective messages", function()
			Discoveries:UI_INFO_MESSAGE("UI_INFO_MESSAGE", 315, "Firegut Ogre Mage slain: 5/15")
			assert.equal(0, #shown)
		end)
	end)

	describe("lifecycle", function()
		it("enables itself when a frame needs it, and listens for info messages", function()
			Discoveries:OnInitialize()
			assert.equal(1, enabled)
			Discoveries:OnEnable()
			assert.same({ "UI_INFO_MESSAGE" }, registered)
		end)

		it("stays off when no frame needs it", function()
			config.enabled = false
			Discoveries:OnInitialize()
			assert.equal(1, disabled)
			assert.equal(0, enabled)
		end)

		it("stops listening when disabled", function()
			Discoveries:OnDisable()
			assert.same({ "UI_INFO_MESSAGE" }, unregistered)
		end)
	end)
end)
