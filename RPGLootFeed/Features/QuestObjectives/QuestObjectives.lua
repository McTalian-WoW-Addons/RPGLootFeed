---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

-- ── Feature module ──────────────────────────────────────────

--- Quest objective updates ("Firegut Ogre Mage slain: 5/15"). The game shows them as text at the
--- top of the screen: Blizzard's UIErrorsFrame draws every UI_INFO_MESSAGE. This module turns the
--- ones that are objective progress into feed rows.
---@class RLF_QuestObjectives: RLF_Module, AceEvent-3.0
local QuestObjectives = G_RLF.FeatureBase:new("QuestObjectives", {
	di = {
		lootElementBase = "LootElementBase",
		defaultIcons = "DefaultIcons",
		itemQualEnum = "ItemQualEnum",
	},
	logging = true,
}, "AceEvent-3.0")

--- The UI_INFO_MESSAGE message types that are quest objective progress. Types are added as they
--- are seen in the alpha `[INFO_MSG]` log line.
---@type table<number, string>
QuestObjectives.ObjectiveTypes = {
	--- A named objective with no counter: "Visit the Tome of History in Valdrakken (Complete)". It
	--- says which objective it is, so it counts as progress, not as the optional "complete" text.
	[313] = "other",
	[314] = "complete",
	[315] = "kill",
	--- Anything else a quest asks for: use an item, meet someone, go somewhere.
	[316] = "other",
	[317] = "item",
}

--- Whether an info message is quest objective progress worth showing.
---@param messageType any
---@param message any
---@return boolean
function QuestObjectives:IsObjectiveMessage(messageType, message)
	return QuestObjectives.ObjectiveTypes[messageType] ~= nil and type(message) == "string" and message ~= ""
end

--- Key for a row: the objective without its progress, so "slain: 5/15" and "slain: 6/15" update
--- one row instead of stacking.
---@param message string
---@return string
function QuestObjectives:RowKey(message)
	local objective = message:gsub("%s*:?%s*%d+%s*/%s*%d+%s*$", "")
	return "QUESTOBJECTIVE_" .. objective
end

--- Build the payload for one objective update.
---@param message string The text the game would show
---@param kind? string "kill", "item", "other" or "complete" (a QuestObjectives.ObjectiveTypes value)
---@return RLF_ElementPayload
function QuestObjectives:BuildPayload(message, kind)
	local config = G_RLF.DbAccessor:AnyFeatureConfig("questObjectives") or {}
	local r, g, b, a = unpack(config.textColor or { 1, 0.82, 0, 1 })

	local icon = self.defaultIcons.QUEST_OBJECTIVE
	if not config.enableIcon or G_RLF.db.global.misc.hideAllIcons then
		icon = nil
	end

	---@type RLF_ElementPayload
	local payload = {
		type = G_RLF.FeatureModule.QuestObjectives,
		key = self:RowKey(message),
		quantity = 0,
		r = r,
		g = g,
		b = b,
		a = a,
		icon = icon,
		quality = self.itemQualEnum.Common,
		textFn = function()
			return message
		end,
		filterObjectiveKind = kind,
		moduleRef = QuestObjectives,
	}
	return payload
end

function QuestObjectives:OnInitialize()
	if G_RLF.DbAccessor:IsFeatureNeededByAnyFrame("questObjectives") then
		self:Enable()
	else
		self:Disable()
	end
end

function QuestObjectives:OnDisable()
	self:UnregisterEvent("UI_INFO_MESSAGE")
end

function QuestObjectives:OnEnable()
	self:LogDebug("OnEnable")
	self:RegisterEvent("UI_INFO_MESSAGE")
end

function QuestObjectives:UI_INFO_MESSAGE(eventName, messageType, message)
	if not self:IsObjectiveMessage(messageType, message) then
		return
	end
	self:LogInfo(eventName, "WOWEVENT", nil, nil, message)
	self.lootElementBase:fromPayload(self:BuildPayload(message, QuestObjectives.ObjectiveTypes[messageType])):Show()
end

return QuestObjectives
