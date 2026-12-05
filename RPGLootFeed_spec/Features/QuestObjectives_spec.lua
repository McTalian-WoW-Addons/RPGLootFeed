local assert = require("luassert")
local busted = require("busted")
local before_each = busted.before_each
local describe = busted.describe
local it = busted.it

local useModuleSettings = require("RPGLootFeed_spec._mocks.Internal.moduleSettings")

describe("QuestObjectives module", function()
	local QuestObjectives, ns, shown, config, enabled, disabled, registered, unregistered

	before_each(function()
		shown, enabled, disabled, registered, unregistered = {}, 0, 0, {}, {}
		config = { enabled = true, enableIcon = true, textColor = { 1, 0.5, 0, 1 } }
		ns = {
			DefaultIcons = { QUEST_OBJECTIVE = 132048 },
			ItemQualEnum = { Common = 1 },
			FeatureModule = { QuestObjectives = "QuestObjectives" },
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
		useModuleSettings(ns, "QuestObjectives", "questObjectives")
		QuestObjectives = assert(loadfile("RPGLootFeed/Features/QuestObjectives/QuestObjectives.lua"))("TestAddon", ns)
	end)

	describe("ObjectiveKind", function()
		it("knows each kind of objective message by the game's name for it", function()
			assert.equal("kill", QuestObjectives:ObjectiveKind(315, "Firegut Ogre Mage slain: 5/15"))
			assert.equal("item", QuestObjectives:ObjectiveKind(317, "Silvery Claws: 1/11"))
			assert.equal("other", QuestObjectives:ObjectiveKind(316, "Meet Thrall in Silithus: 1/1"))
			assert.equal("other", QuestObjectives:ObjectiveKind(313, "Visit the Tome (Complete)"))
			assert.equal("complete", QuestObjectives:ObjectiveKind(314, "Objective Complete."))
		end)

		it("works with another client's numbers for the same messages", function()
			assert.equal("kill", QuestObjectives:ObjectiveKind(297, "Kobold Vermin slain: 1/10"))
			assert.equal("item", QuestObjectives:ObjectiveKind(299, "Tough Wolf Meat: 1/8"))
		end)

		it("ignores messages that are not objectives, such as a discovery or an unknown type", function()
			assert.is_nil(QuestObjectives:ObjectiveKind(412, "Discovered: The Pillar of Ash"))
			assert.is_nil(QuestObjectives:ObjectiveKind(1, "Inventory is full."))
			assert.is_nil(QuestObjectives:ObjectiveKind(9999, "x"))
		end)

		it("ignores an empty or missing message", function()
			assert.is_nil(QuestObjectives:ObjectiveKind(315, ""))
			assert.is_nil(QuestObjectives:ObjectiveKind(315, nil))
			assert.is_nil(QuestObjectives:ObjectiveKind(nil, "x"))
		end)
	end)

	describe("RowKey", function()
		it("keeps one row per objective as the progress changes", function()
			assert.equal(
				QuestObjectives:RowKey("Firegut Ogre Mage slain: 5/15"),
				QuestObjectives:RowKey("Firegut Ogre Mage slain: 6/15")
			)
		end)

		it("keeps different objectives apart", function()
			assert.are_not.equal(
				QuestObjectives:RowKey("Firegut Ogre Mage slain: 5/15"),
				QuestObjectives:RowKey("Boar slain: 5/15")
			)
		end)

		it("uses the whole text when there is no progress to strip", function()
			assert.equal("QUESTOBJECTIVE_Objective Complete.", QuestObjectives:RowKey("Objective Complete."))
		end)
	end)

	describe("BuildPayload", function()
		it("shows the game's own text, in the configured color, with the quest icon", function()
			local payload = QuestObjectives:BuildPayload("Boar Meat: 3/8")
			assert.equal("QuestObjectives", payload.type)
			assert.equal("Boar Meat: 3/8", payload.textFn())
			assert.same({ 1, 0.5, 0, 1 }, { payload.r, payload.g, payload.b, payload.a })
			assert.equal(132048, payload.icon)
			assert.equal(QuestObjectives, payload.moduleRef)
		end)

		it("carries the kind of objective message, for per-frame filtering", function()
			assert.equal(
				"complete",
				QuestObjectives:BuildPayload("Objective Complete.", "complete").filterObjectiveKind
			)
			assert.is_nil(QuestObjectives:BuildPayload("Boar Meat: 3/8").filterObjectiveKind)
		end)

		it("leaves out the icon when the frame turns it off", function()
			config.enableIcon = false
			assert.is_nil(QuestObjectives:BuildPayload("Boar Meat: 3/8").icon)
		end)

		it("leaves out the icon when all icons are hidden", function()
			ns.db.global.misc.hideAllIcons = true
			assert.is_nil(QuestObjectives:BuildPayload("Boar Meat: 3/8").icon)
		end)
	end)

	describe("UI_INFO_MESSAGE", function()
		it("shows a row for an objective update", function()
			QuestObjectives:UI_INFO_MESSAGE("UI_INFO_MESSAGE", 315, "Firegut Ogre Mage slain: 5/15")
			assert.equal(1, #shown)
			assert.equal("Firegut Ogre Mage slain: 5/15", shown[1].textFn())
		end)

		it("tags each row with its kind", function()
			QuestObjectives:UI_INFO_MESSAGE("UI_INFO_MESSAGE", 314, "Objective Complete.")
			QuestObjectives:UI_INFO_MESSAGE("UI_INFO_MESSAGE", 317, "Silvery Claws: 1/11")
			assert.equal("complete", shown[1].filterObjectiveKind)
			assert.equal("item", shown[2].filterObjectiveKind)
		end)

		it("shows nothing for other info messages", function()
			QuestObjectives:UI_INFO_MESSAGE("UI_INFO_MESSAGE", 412, "Discovered: The Pillar of Ash")
			assert.equal(0, #shown)
		end)
	end)

	describe("lifecycle", function()
		it("enables itself when a frame needs it, and listens for info messages", function()
			QuestObjectives:OnInitialize()
			assert.equal(1, enabled)
			QuestObjectives:OnEnable()
			assert.same({ "UI_INFO_MESSAGE" }, registered)
		end)

		it("stays off when no frame needs it", function()
			config.enabled = false
			QuestObjectives:OnInitialize()
			assert.equal(1, disabled)
			assert.equal(0, enabled)
		end)

		it("stops listening when disabled", function()
			QuestObjectives:OnDisable()
			assert.same({ "UI_INFO_MESSAGE" }, unregistered)
		end)
	end)
end)
