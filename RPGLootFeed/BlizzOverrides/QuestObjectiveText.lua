---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

---@class QuestObjectiveTextOverride: RLF_Module, AceEvent-3.0
local QuestObjectiveText = G_RLF.RLF:NewModule(G_RLF.BlizzModule.QuestObjectiveText, "AceEvent-3.0")

--- Whether this module has hidden the types, so turning the option off puts them back and a player
--- who never turns it on never makes a call into Blizzard's frame.
local hidden = false

function QuestObjectiveText:OnInitialize()
	if G_RLF.IsBisected("overrides") then
		return
	end
	self:RegisterEvent("PLAYER_ENTERING_WORLD", "ApplySetting")
end

--- Can this client hide a message type? See WoWAPI.UIErrors.
---@return boolean
function QuestObjectiveText:IsSupported()
	return G_RLF.WoWAPI.UIErrors.CanHideMessageType()
end

--- Match Blizzard's top-of-screen text to the hideBlizzQuestObjectiveText setting: the message
--- types the Quest Objectives feed shows are hidden there while the option is on. Only those types
--- are touched, so other info messages ("Discovered: ...") still show. Called on login and from the
--- option.
function QuestObjectiveText:ApplySetting()
	if G_RLF.IsBisected("overrides") then
		return
	end
	self:UnregisterEvent("PLAYER_ENTERING_WORLD")
	local want = G_RLF.db.global.blizzOverrides.hideBlizzQuestObjectiveText
	if not want and not hidden then
		return
	end
	if want and not self:IsSupported() then
		return
	end
	local api = G_RLF.WoWAPI.UIErrors
	for messageType in pairs(G_RLF.QuestObjectives.ObjectiveTypes) do
		api.SetMessageTypeEnabled(messageType, not want)
	end
	hidden = want and true or false
end

return QuestObjectiveText
