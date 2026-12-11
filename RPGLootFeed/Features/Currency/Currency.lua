---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

---@class RLF_Currency: RLF_Module, AceEvent-3.0
local Currency = G_RLF.FeatureBase:new("Currency", {
	di = {
		publicStream = "PublicStream",
		currencyApi = "WoWAPI.Currency",
		isRetail = "IsRetail",
		isForever = "IsForever",
	},
	logging = true,
}, "AceEvent-3.0")
Currency._settings = G_RLF.ModuleSettings:Get("currency")

--- The public event for a change in a currency. Nil without a link or currency info, or when
--- the amount is zero or nil.
---@param currencyLink string
---@param currencyInfo CurrencyInfo
---@param quantity number Signed raw change
---@param source string The WoW event that reported it
---@param displayQuantity? number The amount the game says to show, where it has one
---@return RLF_PublicLootEvent?
function Currency:BuildEvent(currencyLink, currencyInfo, quantity, source, displayQuantity)
	if not currencyLink or not currencyInfo or not quantity or quantity == 0 then
		return nil
	end

	local currencyID = currencyInfo.currencyID
	local currency = {
		total = currencyInfo.quantity,
		max = currencyInfo.maxQuantity,
		totalEarned = currencyInfo.totalEarned,
	}
	if displayQuantity and displayQuantity ~= quantity then
		currency.displayQuantity = displayQuantity
	end
	-- Account-wide honor's cap and progress are the honor level's, not the currency's.
	if currencyID == self.currencyApi.GetAccountWideHonorCurrencyID() then
		currency.honorLevel = self.currencyApi.GetUnitHonorLevel("player")
		currency.honorMax = self.currencyApi.GetUnitHonorMax("player")
		currency.honor = self.currencyApi.GetUnitHonor("player")
	end

	return {
		type = G_RLF.FeatureModule.Currency,
		key = "CURRENCY_" .. currencyID,
		quantity = quantity,
		isPlayer = true,
		source = source,
		id = currencyID,
		link = currencyLink,
		quality = currencyInfo.quality,
		icon = currencyInfo.iconFileID,
		-- Evaluated per frame by LootDisplayFrame:PassesPerFrameFilters
		filter = { currencyId = currencyID },
		currency = currency,
	}
end

-- ── Module lifecycle ──────────────────────────────────────────────────────────

local function isHiddenCurrency(id)
	return G_RLF.hiddenCurrencies[id] == true
end

local function extractAmount(message, patterns)
	for _, segments in ipairs(patterns) do
		local prePattern, postPattern = unpack(segments)
		local preMatchStart, _ = string.find(message, prePattern, 1, true)
		if not preMatchStart then
		else
			local subString = string.sub(message, preMatchStart)
			local amount = string.match(subString, prePattern .. "(%d+)" .. postPattern)
			if amount and amount ~= "" and tonumber(amount) > 0 then
				return tonumber(amount)
			end
		end
	end
	return nil
end

local function precomputeAmountPatternSegments(patterns)
	local computedPatterns = {}
	for _, pattern in ipairs(patterns) do
		local _, stringPlaceholderEnd = string.find(pattern, "%%s")
		if stringPlaceholderEnd then
			local numberPlaceholderStart, numberPlaceholderEnd = string.find(pattern, "%%d", stringPlaceholderEnd + 1)
			if numberPlaceholderEnd then
				local midPattern = string.sub(pattern, stringPlaceholderEnd + 1, numberPlaceholderStart - 1)
				local postPattern = string.sub(pattern, numberPlaceholderEnd + 1)
				table.insert(computedPatterns, { midPattern, postPattern })
			else
				Currency:LogDebug(
					"No number placeholder found in pattern " .. pattern,
					nil,
					nil,
					nil,
					"Invalid pattern"
				)
			end
		end
	end
	return computedPatterns
end

-- WoW Forever reports expansion 0 but ships the Mainline currency system
-- (C_CurrencyInfo + CURRENCY_DISPLAY_UPDATE with quantityChange).
local function IsCurrencySupported()
	return Currency.isForever() or Currency.currencyApi.GetExpansionLevel() >= G_RLF.Expansion.WOTLK
end

local function UsesChatCurrencyEvents()
	return not Currency.isForever() and Currency.currencyApi.GetExpansionLevel() < G_RLF.Expansion.BFA
end

-- Trading Post (Blizzard_PerksProgram) is excluded from WoW Forever.
local function HasPerksProgram()
	return Currency.isRetail() and not Currency.isForever()
end

local classicCurrencyPatterns

--- Does this client have a currency system the module can read?
---@return boolean
function Currency:IsSupported()
	return IsCurrencySupported()
end

function Currency:OnInitialize()
	if self._settings:IsNeeded() and IsCurrencySupported() then
		self:Enable()
	else
		self:Disable()
	end

	if UsesChatCurrencyEvents() then
		local currencyConsts = {
			Currency.currencyApi.GetCurrencyGainedMultiplePattern(),
			Currency.currencyApi.GetCurrencyGainedMultipleBonusPattern(),
		}
		classicCurrencyPatterns = precomputeAmountPatternSegments(currencyConsts)
	else
		classicCurrencyPatterns = nil
	end
end

function Currency:OnDisable()
	if not IsCurrencySupported() then
		self:LogDebug("Disabled because currency system is unsupported", nil, nil, nil, "OnEnable")
		return
	end
	if UsesChatCurrencyEvents() then
		self:UnregisterEvent("CHAT_MSG_CURRENCY")
	else
		self:UnregisterEvent("CURRENCY_DISPLAY_UPDATE")
	end
	if HasPerksProgram() then
		self:UnregisterEvent("PERKS_PROGRAM_CURRENCY_AWARDED")
		self:UnregisterEvent("PERKS_PROGRAM_CURRENCY_REFRESH")
	end
end

function Currency:OnEnable()
	if not IsCurrencySupported() then
		self:LogDebug("Disabled because currency system is unsupported", nil, nil, nil, "OnEnable")
		return
	end
	if UsesChatCurrencyEvents() then
		self:RegisterEvent("CHAT_MSG_CURRENCY")
	else
		self:RegisterEvent("CURRENCY_DISPLAY_UPDATE")
	end
	if HasPerksProgram() then
		self:RegisterEvent("PERKS_PROGRAM_CURRENCY_AWARDED")
	end
	self:LogDebug("Currency module is enabled", nil, nil, nil, "OnEnable")
end

-- ── Event handlers ────────────────────────────────────────────────────────────

function Currency:Process(eventName, currencyType, quantityChange)
	self:LogInfo(eventName, "WOWEVENT", self.moduleName, currencyType, eventName, quantityChange)

	if currencyType == nil or not quantityChange or quantityChange == 0 then
		self:LogDebug(
			"SKIP: Something was missing, don't display",
			nil,
			nil,
			currencyType,
			"Skip showing currency",
			quantityChange
		)
		return
	end

	if isHiddenCurrency(currencyType) then
		self:LogDebug(
			"SKIP: This is a known hidden currencyType",
			nil,
			nil,
			currencyType,
			"Skip showing currency",
			quantityChange
		)
		return
	end

	local info = Currency.currencyApi.GetCurrencyInfo(currencyType)
	if info == nil or info.description == "" or info.iconFileID == nil then
		self:LogDebug(
			"SKIP: Description or icon was empty",
			nil,
			nil,
			currencyType,
			"Skip showing currency",
			quantityChange
		)
		return
	end

	local basicInfo = Currency.currencyApi.GetBasicCurrencyInfo(currencyType, quantityChange)
	local link
	if Currency.currencyApi.HasGetCurrencyLinkAPI() then
		link = Currency.currencyApi.GetCurrencyLinkFromLib(currencyType)
	else
		link = Currency.currencyApi.GetCurrencyLinkFromGlobal(currencyType, quantityChange)
	end
	local event = basicInfo and self:BuildEvent(link, info, quantityChange, eventName, basicInfo.displayAmount)
	if event then
		self.publicStream:Publish(event)
	else
		self:LogDebug("SKIP: No event to publish", nil, nil, currencyType, "Skip showing currency", quantityChange)
	end
end

function Currency:CURRENCY_DISPLAY_UPDATE(eventName, ...)
	local currencyType, _quantity, quantityChange, _quantityGainSource, _quantityLostSource = ...
	self:Process(eventName, currencyType, quantityChange)
end

function Currency:ParseCurrencyChangeMessage(msg)
	if not classicCurrencyPatterns or #classicCurrencyPatterns == 0 then
		self:LogDebug("SKIP: No classic currency patterns available", nil, nil, nil, "Skip showing currency")
		return nil
	end
	local quantityChange = extractAmount(msg, classicCurrencyPatterns)
	quantityChange = quantityChange or 1
	return quantityChange
end

function Currency:CHAT_MSG_CURRENCY(eventName, ...)
	local msg = ...
	if Currency.currencyApi.IssecretValue(msg) then
		self:LogWarn(
			"(" .. eventName .. ") Secret value detected, ignoring chat message",
			"WOWEVENT",
			self.moduleName,
			""
		)
		return
	end

	self:LogInfo(eventName, "WOWEVENT", self.moduleName, nil, msg)

	local currencyId = G_RLF:ExtractCurrencyID(msg)
	if currencyId == 0 or currencyId == nil then
		self:LogDebug(
			"SKIP: No currency ID found for links in msg = " .. tostring(msg),
			nil,
			nil,
			nil,
			"Skip showing currency"
		)
		return
	end

	if currencyId and isHiddenCurrency(currencyId) then
		self:LogDebug(
			"SKIP: This is a known hidden currency " .. tostring(msg),
			nil,
			nil,
			tostring(currencyId),
			"Skip showing currency"
		)
		return
	end

	local quantityChange = self:ParseCurrencyChangeMessage(msg)
	if quantityChange == nil or quantityChange <= 0 then
		self:LogDebug(
			"SKIP: there was a problem determining the quantity change " .. tostring(msg),
			nil,
			nil,
			tostring(currencyId),
			"Skip showing currency"
		)
		return
	end

	local currencyInfo = Currency.currencyApi.GetCurrencyInfo(currencyId)
	if not currencyInfo then
		self:LogDebug(
			"SKIP: No currency info found for msg = " .. msg,
			nil,
			nil,
			tostring(currencyId),
			"Skip showing currency"
		)
		return
	end

	if currencyInfo.currencyID == 0 then
		self:LogDebug(
			"Overriding " .. tostring(currencyInfo.name) .. " currencyID",
			nil,
			nil,
			tostring(currencyId),
			"Currency info has no ID"
		)
		currencyInfo.currencyID = currencyId
	end

	if currencyInfo.quantity == 0 then
		self:LogDebug(
			"Overriding " .. tostring(currencyInfo.name) .. " quantity to " .. tostring(quantityChange),
			nil,
			nil,
			tostring(currencyId),
			"Currency info has no quantity"
		)
		currencyInfo.quantity = quantityChange
	end

	local currencyLink = Currency.currencyApi.GetCurrencyLinkFromGlobal(currencyId, currencyInfo.quantity)
	local event = self:BuildEvent(currencyLink, currencyInfo, quantityChange, eventName)
	if event then
		self.publicStream:Publish(event)
	else
		self:LogDebug("SKIP: No event to publish", nil, nil, tostring(currencyInfo.currencyID), "Skip showing currency")
	end
end

function Currency:PERKS_PROGRAM_CURRENCY_AWARDED(eventName, quantityChange)
	self:RegisterEvent("PERKS_PROGRAM_CURRENCY_REFRESH")
	local currencyType = Currency.currencyApi.GetPerksProgramCurrencyID()
	self:LogInfo(eventName, "WOWEVENT", self.moduleName, tostring(currencyType), eventName, quantityChange)
	self:UnregisterEvent("PERKS_PROGRAM_CURRENCY_AWARDED")
end

function Currency:PERKS_PROGRAM_CURRENCY_REFRESH(eventName, oldQuantity, newQuantity)
	local currencyType = Currency.currencyApi.GetPerksProgramCurrencyID()
	local quantityChange = newQuantity - oldQuantity
	if quantityChange == 0 then
		return
	end
	self:Process(eventName, currencyType, quantityChange)
end

return Currency
