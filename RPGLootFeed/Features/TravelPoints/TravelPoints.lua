---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

-- ── Feature module ──────────────────────────────────────────

---@class RLF_TravelPoints: RLF_Module, AceEvent-3.0
local TravelPoints = G_RLF.FeatureBase:new("TravelPoints", {
	di = {
		publicStream = "PublicStream",
		travelPointsApi = "WoWAPI.TravelPoints",
		isRetail = "IsRetail",
		isForever = "IsForever",
	},
	logging = true,
}, "AceEvent-3.0")
TravelPoints._settings = G_RLF.ModuleSettings:Get("travelPoints")
local currentTravelersJourney, maxTravelersJourney

-- Traveler's Log / Trading Post (Blizzard_PerksProgram, Blizzard_EncounterJournal)
-- do not load on WoW Forever, which otherwise reports as Retail.
local function HasTravelersLog()
	return TravelPoints.isRetail() and not TravelPoints.isForever()
end

--- Does this client have the Traveler's Log?
---@return boolean
function TravelPoints:IsSupported()
	return HasTravelersLog()
end

--- The public event for points earned in the Traveler's Log, with the progress toward the
--- month's goal as the module last worked it out. Nil when the amount is zero or nil.
---@param quantity number The point amount earned
---@param activityId? number The activity that was completed
---@return RLF_PublicLootEvent?
function TravelPoints:BuildEvent(quantity, activityId)
	if not quantity or quantity == 0 then
		return nil
	end

	return {
		type = G_RLF.FeatureModule.TravelPoints,
		key = "TRAVELPOINTS",
		quantity = quantity,
		isPlayer = true,
		source = "PERKS_ACTIVITY_COMPLETED",
		travelPoints = {
			activityId = activityId,
			progress = currentTravelersJourney,
			progressMax = maxTravelersJourney,
		},
	}
end

--- Calculate the current and max values for the Travelers Journey
--- @param activityID? number
local function calcTravelersJourneyVal(activityID)
	local allInfo = TravelPoints.travelPointsApi.GetPerksActivitiesInfo()
	if allInfo == nil then
		G_RLF:LogWarn("Could not get all activity info", addonName, TravelPoints.moduleName)
		return
	end

	local progress = 0
	for i, v in ipairs(allInfo.activities) do
		if v.completed then
			progress = progress + v.thresholdContributionAmount
		elseif v.ID == activityID then
			progress = progress + v.thresholdContributionAmount
		end
	end

	local max = 0
	for i, v in ipairs(allInfo.thresholds) do
		max = math.max(max, v.requiredContributionAmount)
	end

	currentTravelersJourney = progress
	maxTravelersJourney = max
	G_RLF:LogDebug(
		"Current Travelers Journey " .. tostring(currentTravelersJourney) .. " / " .. tostring(maxTravelersJourney),
		addonName,
		TravelPoints.moduleName
	)
end

function TravelPoints:OnInitialize()
	if HasTravelersLog() and self._settings:IsNeeded() then
		self:Enable()
	else
		self:Disable()
	end
end

function TravelPoints:OnDisable()
	if not HasTravelersLog() then
		return
	end
	self:UnregisterEvent("PERKS_ACTIVITY_COMPLETED")
end

function TravelPoints:OnEnable()
	if not HasTravelersLog() then
		return
	end

	self:LogDebug("OnEnable")
	self:RegisterEvent("PERKS_ACTIVITY_COMPLETED")
end

function TravelPoints:PERKS_ACTIVITY_COMPLETED(eventName, activityID)
	self:LogInfo(eventName, "WOWEVENT", nil, activityID)

	local info = self.travelPointsApi.GetPerksActivityInfo(activityID)
	if info == nil then
		self:LogWarn("Could not get activity info")
		return
	end
	local amount = info.thresholdContributionAmount
	calcTravelersJourneyVal(activityID)

	if amount > 0 then
		local event = self:BuildEvent(amount, activityID)
		if event then
			self.publicStream:Publish(event)
		end
	else
		self:LogWarn(eventName .. " fired but amount was not positive")
	end
end

return TravelPoints
