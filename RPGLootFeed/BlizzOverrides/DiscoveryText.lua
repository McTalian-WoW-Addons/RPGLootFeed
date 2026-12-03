---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

---@class DiscoveryTextOverride: RLF_Module, AceEvent-3.0
local DiscoveryText = G_RLF.RLF:NewModule(G_RLF.BlizzModule.DiscoveryText, "AceEvent-3.0")

--- The message types the Discoveries feed shows, hidden from Blizzard's text while the
--- hideBlizzDiscoveryText option is on. Only those types are touched, so other info messages
--- (quest objectives, for example) still show.
local hider = G_RLF.InfoMessageHider.new("hideBlizzDiscoveryText", function()
	return G_RLF.Discoveries.MessageTypes
end)

function DiscoveryText:OnInitialize()
	if G_RLF.IsBisected("overrides") then
		return
	end
	self:RegisterEvent("PLAYER_ENTERING_WORLD", "ApplySetting")
end

--- Can this client hide a message type?
---@return boolean
function DiscoveryText:IsSupported()
	return hider:IsSupported()
end

--- Called on login and from the option.
function DiscoveryText:ApplySetting()
	if G_RLF.IsBisected("overrides") then
		return
	end
	self:UnregisterEvent("PLAYER_ENTERING_WORLD")
	hider:Apply()
end

return DiscoveryText
