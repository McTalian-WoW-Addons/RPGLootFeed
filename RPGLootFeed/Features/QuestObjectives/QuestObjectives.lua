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

--- The UI_INFO_MESSAGE messages that are quest objective progress, by the game's name for them
--- (the number of each differs between clients), and the kind of row each makes.
---@type table<string, string>
QuestObjectives.ObjectiveNames = {
	ERR_QUEST_ADD_KILL_SII = "kill", -- "Kobold Vermin slain: 1/10"
	ERR_QUEST_ADD_PLAYER_KILL_SII = "kill", -- "Players slain: 1/5"
	ERR_QUEST_ADD_ITEM_SII = "item", -- "Tough Wolf Meat: 1/8"
	--- Anything else a quest asks for: use an item, meet someone, go somewhere.
	ERR_QUEST_ADD_FOUND_SII = "other",
	--- A named objective with no counter: "Visit the Tome of History in Valdrakken (Complete)". It
	--- says which objective it is, so it counts as progress, not as the optional "complete" text.
	ERR_QUEST_OBJECTIVE_COMPLETE_S = "other",
	ERR_QUEST_UNKNOWN_COMPLETE = "complete", -- "Objective Complete."
}

QuestObjectives._uiErrorsAdapter = G_RLF.WoWAPI.UIErrors

--- The kind of objective message this is, or nil when it is not quest objective progress.
---@param messageType any
---@param message any
---@return string?
function QuestObjectives:ObjectiveKind(messageType, message)
	if type(message) ~= "string" or message == "" then
		return nil
	end
	local name = self._uiErrorsAdapter.GetMessageName(messageType)
	return name and QuestObjectives.ObjectiveNames[name] or nil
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
---@param kind? string "kill", "item", "other" or "complete" (a QuestObjectives.ObjectiveNames value)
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
	local kind = self:ObjectiveKind(messageType, message)
	if not kind then
		return
	end
	self:LogInfo(eventName, "WOWEVENT", nil, nil, message)
	self.lootElementBase:fromPayload(self:BuildPayload(message, kind)):Show()
end

return QuestObjectives
