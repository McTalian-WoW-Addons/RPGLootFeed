---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

--- Hides some of the info message types Blizzard's UIErrorsFrame draws at the top of the screen,
--- while a setting in `blizzOverrides` is on. Each override module (quest objectives, discoveries)
--- has one of these for its own setting and types, so turning one off leaves the other alone.
---@class RLF_InfoMessageHider
G_RLF.InfoMessageHider = {}

--- Make a hider.
---@param settingKey string The `blizzOverrides` setting that says whether the types are hidden
---@param getNames fun(): table<string, any> The names of the messages to hide, as the keys of a table
---@return table hider
function G_RLF.InfoMessageHider.new(settingKey, getNames)
	local hider = {}
	--- Whether this hider has hidden its types, so turning the option off puts them back, and a
	--- player who never turns it on never makes a call into Blizzard's frame.
	local hidden = false

	--- Can this client hide a message type? See WoWAPI.UIErrors.
	---@return boolean
	function hider:IsSupported()
		return G_RLF.WoWAPI.UIErrors.CanHideMessageType()
	end

	--- Match Blizzard's text to the setting. Only the hider's own messages are touched.
	function hider:Apply()
		local want = G_RLF.db.global.blizzOverrides[settingKey]
		if not want and not hidden then
			return
		end
		if want and not self:IsSupported() then
			return
		end
		local api = G_RLF.WoWAPI.UIErrors
		for _, messageType in ipairs(api.FindMessageTypes(getNames())) do
			api.SetMessageTypeEnabled(messageType, not want)
		end
		hidden = want and true or false
	end

	return hider
end

return G_RLF.InfoMessageHider
