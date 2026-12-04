---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

---@class QuestObjectiveTextOverride: RLF_Module, AceEvent-3.0
local QuestObjectiveText = G_RLF.RLF:NewModule(G_RLF.BlizzModule.QuestObjectiveText, "AceEvent-3.0")

--- The message types the Quest Objectives feed shows, hidden from Blizzard's text while the
--- hideBlizzQuestObjectiveText option is on. Only those types are touched, so other info messages
--- ("Discovered: ...") still show.
local hider = G_RLF.InfoMessageHider.new("hideBlizzQuestObjectiveText", function()
	return G_RLF.QuestObjectives.ObjectiveNames
end)

function QuestObjectiveText:OnInitialize()
	if G_RLF.IsBisected("overrides") then
		return
	end
	self:RegisterEvent("PLAYER_ENTERING_WORLD", "ApplySetting")
end

--- Can this client hide a message type?
---@return boolean
function QuestObjectiveText:IsSupported()
	return hider:IsSupported()
end

--- Called on login and from the option.
function QuestObjectiveText:ApplySetting()
	if G_RLF.IsBisected("overrides") then
		return
	end
	self:UnregisterEvent("PLAYER_ENTERING_WORLD")
	hider:Apply()
end

return QuestObjectiveText
