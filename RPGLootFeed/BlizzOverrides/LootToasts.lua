---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

---@class LootToastOverride: RLF_Module, AceEvent-3.0, AceHook-3.0, AceTimer-3.0
local LootToastOverride =
	G_RLF.RLF:NewModule(G_RLF.BlizzModule.LootToasts, "AceEvent-3.0", "AceHook-3.0", "AceTimer-3.0")

function LootToastOverride:OnInitialize()
	if G_RLF.IsBisected("overrides") then
		return
	end
	self:RegisterEvent("PLAYER_ENTERING_WORLD", "ApplyHookSetting")
end

--- The replacement of Blizzard's AddAlert is installed only while the option is on. A replaced
--- Blizzard function runs the original inside our (tainted) function for every alert, so a player
--- who never turns the option on should not have it at all. Called on login and from the option.
function LootToastOverride:ApplyHookSetting()
	if G_RLF.IsBisected("overrides") then
		return
	end
	if G_RLF.db.global.blizzOverrides.disableBlizzLootToasts then
		self:LootToastHook()
	else
		self:UnregisterEvent("PLAYER_ENTERING_WORLD")
		self:LootToastUnhook()
	end
end

function LootToastOverride:LootToastUnhook()
	if LootAlertSystem and self:IsHooked(LootAlertSystem, "AddAlert") then
		self:Unhook(LootAlertSystem, "AddAlert")
	end
end

local lootAlertAttempts = 0
function LootToastOverride:LootToastHook()
	if self:IsHooked(LootAlertSystem, "AddAlert") then
		return
	end
	if LootAlertSystem and LootAlertSystem.AddAlert then
		self:RawHook(LootAlertSystem, "AddAlert", "InterceptAddAlert", true)
		self:UnregisterEvent("PLAYER_ENTERING_WORLD")
	else
		-- "Use" the locale key so it doesn't get flagged as unused. We use it dynamically in the retryHook
		local _ = G_RLF.L["AddLootAlertUnavailable"]
		lootAlertAttempts = G_RLF.retryHook(self, lootAlertAttempts, "ApplyHookSetting", "AddLootAlertUnavailable")
	end
end

function LootToastOverride:InterceptAddAlert(frame, ...)
	if G_RLF.db.global.blizzOverrides.disableBlizzLootToasts then
		return
	end
	-- Call the original AddAlert function if not blocked
	self.hooks[LootAlertSystem].AddAlert(frame, ...)
end

return LootToastOverride
