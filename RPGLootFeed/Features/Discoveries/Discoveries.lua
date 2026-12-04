---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

-- ── Feature module ──────────────────────────────────────────

--- Zone discoveries ("Discovered: The Pillar of Ash"). The game shows them as text at the top of
--- the screen: Blizzard's UIErrorsFrame draws every UI_INFO_MESSAGE. This module turns the
--- discovery ones into feed rows. The experience for a discovery is a separate event and has its
--- own row.
---@class RLF_Discoveries: RLF_Module, AceEvent-3.0
local Discoveries = G_RLF.FeatureBase:new("Discoveries", {
	di = {
		lootElementBase = "LootElementBase",
		defaultIcons = "DefaultIcons",
		itemQualEnum = "ItemQualEnum",
	},
	logging = true,
}, "AceEvent-3.0")

--- The UI_INFO_MESSAGE messages that announce a discovery, by the game's name for them (the
--- number differs between clients).
---@type table<string, boolean>
Discoveries.MessageNames = {
	ERR_ZONE_EXPLORED = true, -- "Discovered: Northshire Abbey"
}

Discoveries._uiErrorsAdapter = G_RLF.WoWAPI.UIErrors

--- Whether an info message announces a discovery.
---@param messageType any
---@param message any
---@return boolean
function Discoveries:IsDiscoveryMessage(messageType, message)
	if type(message) ~= "string" or message == "" then
		return false
	end
	local name = self._uiErrorsAdapter.GetMessageName(messageType)
	return name ~= nil and Discoveries.MessageNames[name] == true
end

--- Build the payload for one discovery.
---@param message string The text the game would show
---@return RLF_ElementPayload
function Discoveries:BuildPayload(message)
	local config = G_RLF.DbAccessor:AnyFeatureConfig("discoveries") or {}
	local r, g, b, a = unpack(config.textColor or { 0.4, 0.8, 1, 1 })

	local icon = self.defaultIcons.DISCOVERY
	if not config.enableIcon or G_RLF.db.global.misc.hideAllIcons then
		icon = nil
	end

	---@type RLF_ElementPayload
	local payload = {
		type = G_RLF.FeatureModule.Discoveries,
		key = "DISCOVERY_" .. message,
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
		moduleRef = Discoveries,
	}
	return payload
end

function Discoveries:OnInitialize()
	if G_RLF.DbAccessor:IsFeatureNeededByAnyFrame("discoveries") then
		self:Enable()
	else
		self:Disable()
	end
end

function Discoveries:OnDisable()
	self:UnregisterEvent("UI_INFO_MESSAGE")
end

function Discoveries:OnEnable()
	self:LogDebug("OnEnable")
	self:RegisterEvent("UI_INFO_MESSAGE")
end

function Discoveries:UI_INFO_MESSAGE(eventName, messageType, message)
	if not self:IsDiscoveryMessage(messageType, message) then
		return
	end
	self:LogInfo(eventName, "WOWEVENT", nil, nil, message)
	self.lootElementBase:fromPayload(self:BuildPayload(message)):Show()
end

return Discoveries
