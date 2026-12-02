---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

---@class BossBannerOverride: RLF_Module, AceEvent-3.0, AceHook-3.0, AceTimer-3.0
local BossBannerOverride =
	G_RLF.RLF:NewModule(G_RLF.BlizzModule.BossBanner, "AceEvent-3.0", "AceHook-3.0", "AceTimer-3.0")

function BossBannerOverride:OnInitialize()
	if G_RLF.IsBisected("overrides") then
		return
	end
	-- WoW Forever reports expansion 0 but loads the Mainline BossBannerToast.
	if GetExpansionLevel() >= G_RLF.Expansion.WOD or G_RLF:IsForever() then
		self:RegisterEvent("PLAYER_ENTERING_WORLD", "ApplyHookSetting")
	end
end

--- Stop the banner listening for an event, or start it again. Only what we removed is put back, so
--- a banner left at its defaults is never touched.
---@param event string
---@param listening boolean
function BossBannerOverride:SetBannerListening(event, listening)
	self.removedEvents = self.removedEvents or {}
	if listening then
		if self.removedEvents[event] then
			BossBanner:RegisterEvent(event)
			self.removedEvents[event] = nil
		end
	elseif not self.removedEvents[event] then
		BossBanner:UnregisterEvent(event)
		self.removedEvents[event] = true
	end
end

local bossBannerAttempts = 0

--- Match the banner to the option. Turning the banner or its loot off just stops it listening for
--- the events, as the loot history override does. Only the two per-player loot filters need the
--- OnEvent script replaced, because an event cannot be filtered by player; that replacement is
--- installed only while one of them is chosen. Called on login and from the option.
function BossBannerOverride:ApplyHookSetting()
	if G_RLF.IsBisected("overrides") then
		return
	end
	if not BossBanner then
		-- "Use" the locale key so it doesn't get flagged as unused. We use it dynamically in the retryHook
		local _ = G_RLF.L["BossBannerAlertUnavailable"]
		bossBannerAttempts = G_RLF.retryHook(self, bossBannerAttempts, "ApplyHookSetting", "BossBannerAlertUnavailable")
		return
	end
	self:UnregisterEvent("PLAYER_ENTERING_WORLD")
	local config = G_RLF.db.global.blizzOverrides.bossBannerConfig
	local disable = G_RLF.DisableBossBanner
	local fullyOff = config == disable.FULLY_DISABLE
	local lootOff = fullyOff or config == disable.DISABLE_LOOT
	self:SetBannerListening("BOSS_KILL", not fullyOff)
	self:SetBannerListening("ENCOUNTER_LOOT_RECEIVED", not lootOff)
	if config == disable.DISABLE_MY_LOOT or config == disable.DISABLE_GROUP_LOOT then
		self:BossBannerHook()
	else
		self:BossBannerUnhook()
	end
end

function BossBannerOverride:BossBannerHook()
	if BossBanner and not self:IsHooked(BossBanner, "OnEvent") then
		self:RawHookScript(BossBanner, "OnEvent", "InterceptBossBannerAlert")
	end
end

function BossBannerOverride:BossBannerUnhook()
	if BossBanner and self:IsHooked(BossBanner, "OnEvent") then
		self:Unhook(BossBanner, "OnEvent")
	end
end

function BossBannerOverride:InterceptBossBannerAlert(s, event, ...)
	local config = G_RLF.db.global.blizzOverrides.bossBannerConfig
	if config == G_RLF.DisableBossBanner.FULLY_DISABLE then
		return
	end

	if config == G_RLF.DisableBossBanner.DISABLE_LOOT and event == "ENCOUNTER_LOOT_RECEIVED" then
		return
	end

	local _, _, _, _, playerName, _ = ...
	local myGuid = GetPlayerGuid()
	local myName, _ = GetNameAndServerNameFromGUID(myGuid)
	if
		config == G_RLF.DisableBossBanner.DISABLE_MY_LOOT
		and event == "ENCOUNTER_LOOT_RECEIVED"
		and playerName == myName
	then
		return
	end

	if
		config == G_RLF.DisableBossBanner.DISABLE_GROUP_LOOT
		and event == "ENCOUNTER_LOOT_RECEIVED"
		and playerName ~= myName
	then
		return
	end
	-- Call the original AddAlert function if not blocked
	self.hooks[BossBanner].OnEvent(s, event, ...)
end

return BossBannerOverride
