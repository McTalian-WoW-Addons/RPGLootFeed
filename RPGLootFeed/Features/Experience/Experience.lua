---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

-- ── Feature module ────────────────────────────────────────────────────────────

---@class RLF_Experience: RLF_Module, AceEvent-3.0
local Xp = G_RLF.FeatureBase:new("Experience", {
	di = {
		publicStream = "PublicStream",
		xpApi = "WoWAPI.Experience",
	},
	logging = true,
}, "AceEvent-3.0")
Xp._settings = G_RLF.ModuleSettings:Get("experience")
local currentXP, currentMaxXP, currentLevel

--- The public event for an XP gain, with the player's progress as it stands now. Nil when the
--- amount is zero or nil.
---@param quantity number The XP delta gained
---@return RLF_PublicLootEvent?
function Xp:BuildEvent(quantity)
	if not quantity or quantity == 0 then
		return nil
	end

	return {
		type = G_RLF.FeatureModule.Experience,
		key = "EXPERIENCE",
		quantity = quantity,
		isPlayer = true,
		source = "PLAYER_XP_UPDATE",
		experience = { current = currentXP, max = currentMaxXP, level = currentLevel },
	}
end

local function initXpValues()
	currentXP = Xp.xpApi.UnitXP("player")
	currentMaxXP = Xp.xpApi.UnitXPMax("player")
	currentLevel = Xp.xpApi.UnitLevel("player")
end

function Xp:OnInitialize()
	if self._settings:IsNeeded() then
		self:Enable()
	else
		self:Disable()
	end
end

function Xp:OnDisable()
	self:UnregisterEvent("PLAYER_ENTERING_WORLD")
	self:UnregisterEvent("PLAYER_XP_UPDATE")
end

function Xp:OnEnable()
	self:LogDebug("OnEnable")

	self:RegisterEvent("PLAYER_ENTERING_WORLD")
	self:RegisterEvent("PLAYER_XP_UPDATE")
	if currentXP == nil then
		initXpValues()
	end
end

function Xp:PLAYER_ENTERING_WORLD(eventName)
	self:LogInfo(eventName, "WOWEVENT")
	initXpValues()
end

function Xp:PLAYER_XP_UPDATE(eventName, unitTarget)
	self:LogInfo(eventName, "WOWEVENT", nil, unitTarget)
	if unitTarget ~= "player" then
		return
	end

	local oldLevel = currentLevel
	local oldCurrentXP = currentXP
	local oldMaxXP = currentMaxXP
	local newLevel = Xp.xpApi.UnitLevel(unitTarget)
	if newLevel == nil then
		self:LogWarn("Could not get player level")
		return
	end
	currentLevel = newLevel
	currentXP = Xp.xpApi.UnitXP(unitTarget)
	currentMaxXP = Xp.xpApi.UnitXPMax(unitTarget)
	local delta = 0
	if newLevel > oldLevel then
		delta = (oldMaxXP - oldCurrentXP) + currentXP
	else
		delta = currentXP - oldCurrentXP
	end

	if delta > 0 then
		local event = self:BuildEvent(delta)
		if event then
			self.publicStream:Publish(event)
		end
	else
		self:LogWarn(eventName .. " fired but delta was not positive")
	end
end

return Xp
