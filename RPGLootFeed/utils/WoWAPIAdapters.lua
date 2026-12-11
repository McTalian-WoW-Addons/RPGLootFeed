---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

local C = LibStub("C_Everywhere")

-- ── Shared WoW API Adapters ──────────────────────────────────────────────────
-- Central namespace for WoW API wrappers used across feature modules.
-- Each adapter is a plain table of functions that wrap a single C_ namespace
-- or family of related globals. Tests mock at this boundary.
if not G_RLF.WoWAPI then
	G_RLF.WoWAPI = {}
end

-- ── Reputation API Adapter ───────────────────────────────────────────────────
-- Wraps C_Reputation, C_MajorFactions, C_DelvesUI, C_EventUtils, and
-- related globals used by the Reputation feature module and RepUtils.
---@class RLF_WoWAPI_Reputation
G_RLF.WoWAPI.Reputation = {
	GetExpansionLevel = function()
		return GetExpansionLevel()
	end,
	RunNextFrame = function(fn)
		return RunNextFrame(fn)
	end,
	IssecretValue = function(msg)
		return issecretvalue and issecretvalue(msg)
	end,
	IsEventValid = function(event)
		return C_EventUtils and C_EventUtils.IsEventValid and C_EventUtils.IsEventValid(event)
	end,
	GetFactionForCompanion = function()
		return C_DelvesUI.GetFactionForCompanion()
	end,
	GetFactionDataByID = function(id)
		return C_Reputation.GetFactionDataByID(id)
	end,
	GetDelvesFactionForSeason = function()
		return C_DelvesUI and C_DelvesUI.GetDelvesFactionForSeason and C_DelvesUI.GetDelvesFactionForSeason() or 0
	end,
	GetMajorFactionRenownInfo = function(id)
		return C_MajorFactions.GetMajorFactionRenownInfo(id)
	end,
	GetNumFactions = function()
		return C_Reputation and C_Reputation.GetNumFactions and C_Reputation.GetNumFactions() or nil
	end,
	GetFactionDataByIndex = function(i)
		return C_Reputation and C_Reputation.GetFactionDataByIndex and C_Reputation.GetFactionDataByIndex(i) or nil
	end,
	HasRetailReputationAPIAvailable = function()
		return C_Reputation ~= nil and C_Reputation.GetNumFactions ~= nil and C_Reputation.GetFactionDataByIndex ~= nil
	end,
	GetAccountWideFontColor = function()
		return ACCOUNT_WIDE_FONT_COLOR
	end,
	GetDelveReputationBarTitle = function()
		return _G["DELVES_REPUTATION_BAR_TITLE_NO_SEASON"]
	end,
	Strtrim = function(str)
		return strtrim(str)
	end,
}

-- ── Experience API Adapter ────────────────────────────────────────────────────
-- Wraps UnitXP, UnitXPMax, and UnitLevel globals used by the Experience
-- feature module.
---@class RLF_WoWAPI_Experience
G_RLF.WoWAPI.Experience = {
	UnitXP = function(unit)
		return UnitXP(unit)
	end,
	UnitXPMax = function(unit)
		return UnitXPMax(unit)
	end,
	UnitLevel = function(unit)
		return UnitLevel(unit)
	end,
}

-- ── Money API Adapter ─────────────────────────────────────────────────────────
-- Wraps C_CurrencyInfo, GetMoney, and PlaySoundFile so tests can inject mocks
-- without patching _G directly.
---@class RLF_WoWAPI_Money
G_RLF.WoWAPI.Money = {
	--- Does this client have the named event? Registering one it lacks throws.
	---@param event string
	---@return boolean
	IsValidEvent = function(event)
		if C_EventUtils and C_EventUtils.IsEventValid then
			return C_EventUtils.IsEventValid(event) and true or false
		end
		return true
	end,
	GetCoinTextureString = function(amount)
		return C_CurrencyInfo.GetCoinTextureString(amount)
	end,
	GetMoney = function()
		return GetMoney()
	end,
	PlaySoundFile = function(sound)
		return PlaySoundFile(sound)
	end,
	-- Client-localized gold/silver/copper abbreviations, for the plain-text
	-- money mode -- see ItemLoot's identical adapter functions for rationale.
	GetGoldAmountSymbol = function()
		return GOLD_AMOUNT_SYMBOL or "g"
	end,
	GetSilverAmountSymbol = function()
		return SILVER_AMOUNT_SYMBOL or "s"
	end,
	GetCopperAmountSymbol = function()
		return COPPER_AMOUNT_SYMBOL or "c"
	end,
}

-- ── TravelPoints API Adapter ──────────────────────────────────────────────────
-- Wraps C_PerksActivities and the MONTHLY_ACTIVITIES_POINTS global string used
-- by the TravelPoints feature module.
---@class RLF_WoWAPI_TravelPoints
G_RLF.WoWAPI.TravelPoints = {
	GetPerksActivitiesInfo = function()
		return C_PerksActivities.GetPerksActivitiesInfo()
	end,
	GetPerksActivityInfo = function(activityID)
		return C_PerksActivities.GetPerksActivityInfo(activityID)
	end,
	GetMonthlyActivitiesPointsLabel = function()
		return _G["MONTHLY_ACTIVITIES_POINTS"]
	end,
}

-- ── Currency API Adapter ──────────────────────────────────────────────────────
-- Wraps GetExpansionLevel, currency info APIs (C_Everywhere + direct), honor
-- tracking, locale patterns, Constants, and Ethereal-Strands UI behind
-- testable functions so tests can inject mocks without patching _G.
---@class RLF_WoWAPI_Currency
G_RLF.WoWAPI.Currency = {
	GetExpansionLevel = function()
		return GetExpansionLevel()
	end,
	IssecretValue = function(msg)
		return issecretvalue and issecretvalue(msg)
	end,
	-- C_Everywhere unified queries used in Process (CURRENCY_DISPLAY_UPDATE path)
	GetCurrencyInfo = function(currencyType)
		return C.CurrencyInfo.GetCurrencyInfo(currencyType)
	end,
	GetBasicCurrencyInfo = function(currencyType, amount)
		return C.CurrencyInfo.GetBasicCurrencyInfo(currencyType, amount)
	end,
	GetCurrencyLinkFromLib = function(currencyType)
		return C.CurrencyInfo.GetCurrencyLink(currencyType)
	end,
	-- Predicate: does the modern C_CurrencyInfo.GetCurrencyLink API exist?
	HasGetCurrencyLinkAPI = function()
		return C_CurrencyInfo and C_CurrencyInfo.GetCurrencyLink ~= nil
	end,
	-- Classic fallback (bare global) for GetCurrencyLink
	GetCurrencyLinkFromGlobal = function(currencyId, quantity)
		return GetCurrencyLink(currencyId, quantity)
	end,
	-- Honor tracking for the Account-Wide Honor currency element
	GetUnitHonorLevel = function(unit)
		return UnitHonorLevel(unit)
	end,
	GetUnitHonorMax = function(unit)
		return UnitHonorMax(unit)
	end,
	GetUnitHonor = function(unit)
		return UnitHonor(unit)
	end,
	GetLifetimeHonorText = function()
		return LIFETIME_HONOR
	end,
	-- WoW Constants tables
	GetAccountWideHonorCurrencyID = function()
		return Constants and Constants.CurrencyConsts and Constants.CurrencyConsts.ACCOUNT_WIDE_HONOR_CURRENCY_ID
	end,
	GetPerksProgramCurrencyID = function()
		return Constants
			and Constants.CurrencyConsts
			and Constants.CurrencyConsts.CURRENCY_ID_PERKS_PROGRAM_DISPLAY_INFO
	end,
	-- Classic locale patterns used in OnInitialize to build classicCurrencyPatterns
	GetCurrencyGainedMultiplePattern = function()
		return CURRENCY_GAINED_MULTIPLE
	end,
	GetCurrencyGainedMultipleBonusPattern = function()
		return CURRENCY_GAINED_MULTIPLE_BONUS
	end,
	-- Ethereal Strands UI (3278) custom link handler
	GenericTraitToggle = function()
		GenericTraitUI_LoadUI()
		GenericTraitFrame:SetSystemID(29)
		GenericTraitFrame:SetTreeID(1115)
		ToggleFrame(GenericTraitFrame)
	end,
}

-- ── Professions API Adapter ──────────────────────────────────────────────────
-- Wraps GetProfessions, GetProfessionInfo, issecretvalue, and SKILL_RANK_UP
-- for the Professions feature module.
---@class RLF_WoWAPI_Professions
G_RLF.WoWAPI.Professions = {
	GetProfessions = function()
		return GetProfessions()
	end,
	GetProfessionInfo = function(id)
		return GetProfessionInfo(id)
	end,
	IssecretValue = function(msg)
		return issecretvalue and issecretvalue(msg)
	end,
	GetSkillRankUpPattern = function()
		return _G.SKILL_RANK_UP
	end,
}

-- ── Transmog API Adapter ──────────────────────────────────────────────────────
-- Wraps C_TransmogCollection.GetAppearanceSourceInfo, Item:CreateFromItemLink,
-- and the ERR_LEARN_TRANSMOG_S locale string for the Transmog feature module.
---@class RLF_WoWAPI_Transmog
G_RLF.WoWAPI.Transmog = {
	GetAppearanceSourceInfo = function(itemModifiedAppearanceID)
		return C_TransmogCollection.GetAppearanceSourceInfo(itemModifiedAppearanceID)
	end,
	CreateItemFromItemLink = function(itemLink)
		return Item:CreateFromItemLink(itemLink)
	end,
	GetErrLearnTransmogS = function()
		return _G["ERR_LEARN_TRANSMOG_S"]
	end,
}

-- ── ItemLoot API Adapter ──────────────────────────────────────────────────────
-- Wraps WoW API calls used by the ItemLoot feature module: unit queries,
-- C_Item stat/count/info lookups, GetCoinTextureString, CreateAtlasMarkup,
-- PlaySoundFile, and the AuctionIntegrations price hook.
--- A tooltip red enough to be the game's "you cannot use this" color.
local function isRedColor(r, g)
	return (r or 0) > 0.9 and (g or 1) < 0.2
end

---@class RLF_WoWAPI_ItemLoot
G_RLF.WoWAPI.ItemLoot = {
	--- Is the item's type (armor class, weapon type, shield, relic...) one this character
	--- cannot use? The tooltip draws the type in red in its right-hand column when the
	--- character lacks the proficiency, while requirements such as a minimum level are
	--- separate red lines in the left column, so only the right column is read. Returns
	--- nil while the item's tooltip has not loaded (callers fall back to their own rules).
	---@param itemLink string
	---@return boolean?
	ItemTypeUnusable = function(itemLink)
		if not itemLink then
			return nil
		end
		local placeholder = _G["RETRIEVING_ITEM_INFO"]
		if C_TooltipInfo and C_TooltipInfo.GetHyperlink then
			local data = C_TooltipInfo.GetHyperlink(itemLink)
			if not data or not data.lines or #data.lines == 0 then
				return nil
			end
			if placeholder and data.lines[1].leftText == placeholder then
				return nil
			end
			for _, line in ipairs(data.lines) do
				local color = line.rightColor
				if color and isRedColor(color.r, color.g) and line.rightText and line.rightText ~= "" then
					return true
				end
			end
			return false
		end
		local tooltipName = "RLFItemScanTooltip"
		local tooltip = _G[tooltipName]
		if not tooltip then
			tooltip = CreateFrame("GameTooltip", tooltipName, nil, "GameTooltipTemplate")
		end
		tooltip:SetOwner(UIParent, "ANCHOR_NONE")
		tooltip:ClearLines()
		tooltip:SetHyperlink(itemLink)
		local numLines = tooltip:NumLines()
		if numLines == 0 then
			return nil
		end
		local first = _G[tooltipName .. "TextLeft1"]
		if placeholder and first and first:GetText() == placeholder then
			return nil
		end
		for i = 1, numLines do
			local right = _G[tooltipName .. "TextRight" .. i]
			if right and right:IsShown() then
				local text = right:GetText()
				local r, g = right:GetTextColor()
				if text and text ~= "" and isRedColor(r, g) then
					return true
				end
			end
		end
		return false
	end,
	--- Does the item's tooltip carry the "This Item Begins a Quest" line? Reads
	--- C_TooltipInfo where the client has it (Retail, Forever), otherwise a hidden
	--- tooltip frame. Returns nil while the tooltip has no lines yet (item data still
	--- loading) so callers do not cache a false negative.
	---@param itemLink string
	---@return boolean?
	ItemStartsQuest = function(itemLink)
		local needle = _G["ITEM_STARTS_QUEST"]
		if not needle or not itemLink then
			return false
		end
		-- An item the client has not loaded yet gives a partial tooltip (often just the
		-- name), which would read as "does not start a quest". Ask for it and report
		-- "unknown" so the caller does not cache or assert on a false negative.
		local itemId = tonumber(tostring(itemLink):match("item:(%d+)"))
		if itemId and C_Item and C_Item.IsItemDataCachedByID and not C_Item.IsItemDataCachedByID(itemId) then
			if C_Item.RequestLoadItemDataByID then
				C_Item.RequestLoadItemDataByID(itemId)
			end
			return nil
		end
		local function matches(text)
			return text ~= nil and not (issecretvalue and issecretvalue(text)) and text == needle
		end
		if C_TooltipInfo and C_TooltipInfo.GetHyperlink then
			local data = C_TooltipInfo.GetHyperlink(itemLink)
			if not data or not data.lines or #data.lines == 0 then
				return nil
			end
			for _, line in ipairs(data.lines) do
				if matches(line.leftText) then
					return true
				end
			end
			return false
		end
		local tooltipName = "RLFItemScanTooltip"
		local tooltip = _G[tooltipName]
		if not tooltip then
			tooltip = CreateFrame("GameTooltip", tooltipName, nil, "GameTooltipTemplate")
		end
		tooltip:SetOwner(UIParent, "ANCHOR_NONE")
		tooltip:ClearLines()
		tooltip:SetHyperlink(itemLink)
		local numLines = tooltip:NumLines()
		if numLines == 0 then
			return nil
		end
		for i = 1, numLines do
			local region = _G[tooltipName .. "TextLeft" .. i]
			if region and matches(region:GetText()) then
				return true
			end
		end
		return false
	end,
	--- The left-hand text of each tooltip line of an item link, for diagnosing what
	--- ItemStartsQuest sees. Secret strings are shown as "<secret>"; nil when unavailable.
	---@param itemLink string
	---@return string[]?
	GetItemTooltipLines = function(itemLink)
		if not (C_TooltipInfo and C_TooltipInfo.GetHyperlink) then
			return nil
		end
		local data = C_TooltipInfo.GetHyperlink(itemLink)
		if not data or not data.lines then
			return nil
		end
		local out = {}
		for i, line in ipairs(data.lines) do
			local text = line.leftText
			if issecretvalue and issecretvalue(text) then
				text = "<secret>"
			end
			out[i] = tostring(text)
		end
		return out
	end,
	GetExpansionLevel = function()
		return GetExpansionLevel()
	end,
	--- Localized name of an item class (nil on clients that do not have it). The global
	--- GetItemClassInfo is deprecated on current clients, so C_Item is tried first.
	GetItemClassName = function(classID)
		local getInfo = (C_Item and C_Item.GetItemClassInfo) or GetItemClassInfo
		if not getInfo then
			return nil
		end
		local name = getInfo(classID)
		if name == nil or name == "" then
			return nil
		end
		return name
	end,
	UnitName = function(unit)
		return UnitName(unit)
	end,
	GetUnitName = function(unit, showServer)
		return GetUnitName and GetUnitName(unit, showServer)
	end,
	UnitClass = function(unit)
		return UnitClass(unit)
	end,
	UnitLevel = function(unit)
		return UnitLevel(unit)
	end,
	IssecretValue = function(msg)
		return issecretvalue and issecretvalue(msg)
	end,
	GetPlayerGuid = function()
		return GetPlayerGuid and GetPlayerGuid()
	end,
	GetInventoryItemLink = function(unit, slot)
		return GetInventoryItemLink(unit, slot)
	end,
	--- The color the player sees for an item quality, r, g, b. Players can override these
	--- colors (accessibility settings), and ColorManager hands back the overridden ones on
	--- every flavor; C_Item.GetItemQualityColor makes no such promise, so it is the fallback.
	---@param quality number
	---@return number r
	---@return number g
	---@return number b
	GetItemQualityColor = function(quality)
		local data = ColorManager
			and ColorManager.GetColorDataForItemQuality
			and ColorManager.GetColorDataForItemQuality(quality)
		if data and data.r then
			return data.r, data.g, data.b
		end
		local r, g, b = C_Item.GetItemQualityColor(quality)
		return r, g, b
	end,
	GetCoinTextureString = function(price)
		return C_CurrencyInfo.GetCoinTextureString(price)
	end,
	-- Client-localized gold/silver/copper abbreviations (used by Blizzard's own
	-- MoneyFrame/CoinPickupFrame, WoW Token, and Store UIs across every shipped
	-- flavor), for the plain-text price mode -- so it matches whatever suffix
	-- players already see everywhere else in the game's UI instead of a
	-- hardcoded English "g"/"s"/"c". Falls back to the English literal if a
	-- future client build ever ships without one -- a missing global here must
	-- degrade the suffix, not throw a concat error and blank the price text.
	GetGoldAmountSymbol = function()
		return GOLD_AMOUNT_SYMBOL or "g"
	end,
	GetSilverAmountSymbol = function()
		return SILVER_AMOUNT_SYMBOL or "s"
	end,
	GetCopperAmountSymbol = function()
		return COPPER_AMOUNT_SYMBOL or "c"
	end,
	CreateAtlasMarkup = function(icon, w, h, x, y)
		return CreateAtlasMarkup(icon, w, h, x, y)
	end,
	--- Does this client ship the named atlas?
	HasAtlas = function(atlas)
		return C_Texture ~= nil and C_Texture.GetAtlasInfo ~= nil and C_Texture.GetAtlasInfo(atlas) ~= nil
	end,
	--- Is the atlas known to be missing? False when the client cannot say (Classic Era has no
	--- C_Texture.GetAtlasInfo), so a caller can trust an atlas it has checked elsewhere.
	AtlasIsMissing = function(atlas)
		return C_Texture ~= nil and C_Texture.GetAtlasInfo ~= nil and C_Texture.GetAtlasInfo(atlas) == nil
	end,
	PlaySoundFile = function(sound)
		return PlaySoundFile(sound)
	end,
	GetAHPrice = function(itemLink)
		local ai = G_RLF.AuctionIntegrations
		if ai and ai.activeIntegration then
			return ai.activeIntegration:GetAHPrice(itemLink)
		end
		return nil
	end,
	GetItemInfo = function(link)
		return C.Item.GetItemInfo(link)
	end,
	GetItemIconByID = function(itemID)
		return C_Item.GetItemIconByID(itemID)
	end,
	GetItemIDForItemInfo = function(link)
		return C.Item.GetItemIDForItemInfo(link)
	end,
	GetItemCount = function(link, ...)
		return C.Item.GetItemCount(link, ...)
	end,
	GetItemStatDelta = function(link1, link2)
		return C.Item.GetItemStatDelta(link1, link2)
	end,
}

-- ── PartyLoot API Adapter ─────────────────────────────────────────────────────
-- Wraps UnitName, UnitClass, IsInRaid, IsInInstance, GetNumGroupMembers,
-- GetExpansionLevel, GetPlayerGuid, C_ClassColor, RAID_CLASS_COLORS,
-- issecretvalue, and the C_Everywhere item query for the PartyLoot feature module.
---@class RLF_WoWAPI_PartyLoot
G_RLF.WoWAPI.PartyLoot = {
	UnitName = function(unit)
		return UnitName(unit)
	end,
	-- Forever shows first + last names in chat; GetUnitName and UnitGUID give
	-- us ways to match a CHAT_MSG_LOOT sender that UnitName alone may not.
	GetUnitName = function(unit, showServer)
		return GetUnitName and GetUnitName(unit, showServer)
	end,
	UnitGUID = function(unit)
		return UnitGUID and UnitGUID(unit)
	end,
	UnitClass = function(unit)
		return UnitClass(unit)
	end,
	IssecretValue = function(msg)
		return issecretvalue and issecretvalue(msg)
	end,
	GetNumGroupMembers = function()
		return GetNumGroupMembers()
	end,
	IsInRaid = function()
		return IsInRaid()
	end,
	IsInInstance = function()
		return IsInInstance()
	end,
	GetExpansionLevel = function()
		return GetExpansionLevel()
	end,
	GetPlayerGuid = function()
		return GetPlayerGuid and GetPlayerGuid()
	end,
	GetClassColor = function(className)
		return C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(className)
	end,
	GetRaidClassColor = function(className)
		return RAID_CLASS_COLORS and RAID_CLASS_COLORS[className]
	end,
	GetItemInfo = function(itemLink)
		return C.Item.GetItemInfo(itemLink)
	end,
	GetItemIDForItemInfo = function(itemLink)
		return C.Item.GetItemIDForItemInfo(itemLink)
	end,
}

---@class RLF_WoWAPI_LootHistory
G_RLF.WoWAPI.LootHistory = {
	GetCVar = function(name)
		return C_CVar.GetCVar(name)
	end,
	SetCVar = function(name, value)
		return C_CVar.SetCVar(name, value)
	end,
}

--- The highest message number searched when looking message types up by name. Clients have on the
--- order of a thousand.
local MAX_GAME_MESSAGE_TYPE = 2000

--- Blizzard's UIErrorsFrame, which draws the info and error text at the top of the screen, and the
--- names of the messages it draws.
---@class RLF_WoWAPI_UIErrors
G_RLF.WoWAPI.UIErrors = {
	--- The name of a UI_INFO_MESSAGE message type, such as "ERR_QUEST_ADD_KILL_SII". The numbers
	--- differ between clients; the names are the same on all of them.
	---@param messageType any
	---@return string?
	GetMessageName = function(messageType)
		if type(messageType) ~= "number" or not GetGameMessageInfo then
			return nil
		end
		local ok, name = pcall(GetGameMessageInfo, messageType)
		return ok and name or nil
	end,
	--- This client's message types for a set of message names.
	---@param names table<string, any> The wanted names, as the keys of a table
	---@return number[]
	FindMessageTypes = function(names)
		local found = {}
		for messageType = 1, MAX_GAME_MESSAGE_TYPE do
			local name = G_RLF.WoWAPI.UIErrors.GetMessageName(messageType)
			if name and names[name] then
				table.insert(found, messageType)
			end
		end
		return found
	end,
	--- Can this client hide one message type? Retail and Forever can; the Classic clients keep their
	--- blacklist in a local table, with no setter.
	---@return boolean
	CanHideMessageType = function()
		return UIErrorsFrame ~= nil and type(UIErrorsFrame.SetMessageTypeEnabled) == "function"
	end,
	---@param messageType number
	---@param enabled boolean
	SetMessageTypeEnabled = function(messageType, enabled)
		UIErrorsFrame:SetMessageTypeEnabled(messageType, enabled)
	end,
}

G_RLF.WoWAPI.LootRolls = {
	--- Does this client have the named event? CANCEL_ALL_LOOT_ROLLS and MAIN_SPEC_NEED_ROLL
	--- exist only on Retail and Forever; registering one the client lacks throws.
	---@param event string
	---@return boolean
	IsValidEvent = function(event)
		if C_EventUtils and C_EventUtils.IsEventValid then
			return C_EventUtils.IsEventValid(event) and true or false
		end
		return true
	end,
	--- Does this client ship the named atlas? Classic Era has neither the loot roll button
	--- atlases nor C_Texture.GetAtlasInfo, so it reports false there.
	---@param atlas string
	---@return boolean
	HasAtlas = function(atlas)
		return C_Texture ~= nil and C_Texture.GetAtlasInfo ~= nil and C_Texture.GetAtlasInfo(atlas) ~= nil
	end,
	GetLootRollItemInfo = function(rollID)
		return GetLootRollItemInfo(rollID)
	end,
	GetLootRollItemLink = function(rollID)
		return GetLootRollItemLink(rollID)
	end,
	GetLootRollTimeLeft = function(rollID)
		return GetLootRollTimeLeft(rollID)
	end,
	GetActiveLootRollIDs = function()
		return GetActiveLootRollIDs()
	end,
	After = function(seconds, fn)
		return C_Timer.After(seconds, fn)
	end,
	--- Blizzard's roll window number `index`, or nil.
	---@param index number
	---@return Frame?
	GetGroupLootFrame = function(index)
		return _G["GroupLootFrame" .. index]
	end,
	RollOnLoot = function(rollID, rollType)
		return RollOnLoot(rollID, rollType)
	end,
	GetLootRollDuration = function(rollID)
		return C_Loot.GetLootRollDuration(rollID)
	end,
	GetItemInfoInstant = function(itemLink)
		return C_Item.GetItemInfoInstant(itemLink)
	end,
	GetExpansionLevel = function()
		return GetExpansionLevel()
	end,
	GetClassColor = function(className)
		return C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(className)
	end,
	GetRaidClassColor = function(className)
		return RAID_CLASS_COLORS and RAID_CLASS_COLORS[className]
	end,
	-- C_LootHistory wrappers, Retail shape (encounter/lootListID indexed).
	GetAllEncounterInfos = function()
		if C_LootHistory and C_LootHistory.GetAllEncounterInfos then
			return C_LootHistory.GetAllEncounterInfos()
		end
		return nil
	end,
	GetSortedDropsForEncounter = function(encounterID)
		if C_LootHistory and C_LootHistory.GetSortedDropsForEncounter then
			return C_LootHistory.GetSortedDropsForEncounter(encounterID)
		end
		return nil
	end,
	GetSortedInfoForDrop = function(encounterID, lootListID)
		if C_LootHistory and C_LootHistory.GetSortedInfoForDrop then
			return C_LootHistory.GetSortedInfoForDrop(encounterID, lootListID)
		end
		return nil
	end,
	-- C_LootHistory wrappers, Classic shape (itemIdx/playerIdx indexed).
	-- Same namespace as Retail, different, older API surface — verified
	-- present on Classic Era, TBC Anniversary, and MoP Classic via
	-- Blizzard's own Classic/LootHistory.lua, which calls these directly.
	GetNumItems = function()
		if C_LootHistory and C_LootHistory.GetNumItems then
			return C_LootHistory.GetNumItems()
		end
		return 0
	end,
	GetItem = function(itemIdx)
		if C_LootHistory and C_LootHistory.GetItem then
			return C_LootHistory.GetItem(itemIdx)
		end
		return nil
	end,
	GetPlayerInfo = function(itemIdx, playerIdx)
		if C_LootHistory and C_LootHistory.GetPlayerInfo then
			return C_LootHistory.GetPlayerInfo(itemIdx, playerIdx)
		end
		return nil
	end,
}

--- Does this client know the named event? RegisterEvent on an unknown name can error,
--- so callers check first. Assume yes where the check itself does not exist.
---@param event string
---@return boolean
local function isValidEvent(event)
	if C_EventUtils and C_EventUtils.IsEventValid then
		return C_EventUtils.IsEventValid(event) and true or false
	end
	return true
end

-- ── Summaries API Adapter ─────────────────────────────────────────────────────
-- Wraps the bag and item calls used by the Summaries feature module (junk and bag space).
---@class RLF_WoWAPI_Summaries
G_RLF.WoWAPI.Summaries = {
	--- Highest bag index to scan: the backpack through the last equipped bag (the Retail reagent
	--- bag is left out; it holds reagents, not junk, and is not general bag space).
	GetLastBagIndex = function()
		return NUM_BAG_SLOTS or 4
	end,
	GetContainerNumSlots = function(bag)
		return C_Container.GetContainerNumSlots(bag)
	end,
	--- Returns the free slot count and the bag family (0 for a general-purpose bag).
	GetContainerNumFreeSlots = function(bag)
		return C_Container.GetContainerNumFreeSlots(bag)
	end,
	--- The slot's item info table (itemID, quality, stackCount, ...), or nil for an empty slot.
	GetContainerItemInfo = function(bag, slot)
		return C_Container.GetContainerItemInfo(bag, slot)
	end,
	--- Vendor price of one item in copper, or nil when the item is not cached yet.
	GetItemSellPrice = function(itemId)
		local _, _, _, _, _, _, _, _, _, _, sellPrice = C_Item.GetItemInfo(itemId)
		return sellPrice
	end,
	After = function(seconds, fn)
		return C_Timer.After(seconds, fn)
	end,
	--- Is the Vendor addon (Thoekh and Buskin) loaded, with its public EvaluateItem?
	IsVendorAvailable = function()
		local vendor = _G.Vendor
		return type(vendor) == "table" and type(vendor.EvaluateItem) == "function"
	end,
	--- What the Vendor addon would do with the item in a bag slot, by its own lists and rules:
	--- 0 nothing, 1 sell, 2 destroy. Nil when Vendor is not there or the call fails.
	VendorEvaluateItem = function(bag, slot)
		local vendor = _G.Vendor
		if type(vendor) ~= "table" or type(vendor.EvaluateItem) ~= "function" then
			return nil
		end
		local ok, action = pcall(vendor.EvaluateItem, bag, slot)
		if ok and type(action) == "number" then
			return action
		end
		return nil
	end,
}

-- ── OpenContainers API Adapter ────────────────────────────────────────────────
-- Wraps the bag, item and player-state calls used by the OpenContainers
-- support module.
---@class RLF_WoWAPI_OpenContainers
G_RLF.WoWAPI.OpenContainers = {
	GetContainerNumSlots = function(bag)
		return C_Container.GetContainerNumSlots(bag)
	end,
	GetContainerNumFreeSlots = function(bag)
		return C_Container.GetContainerNumFreeSlots(bag)
	end,
	GetContainerItemID = function(bag, slot)
		return C_Container.GetContainerItemID(bag, slot)
	end,
	UseContainerItem = function(bag, slot)
		return C_Container.UseContainerItem(bag, slot)
	end,
	--- Returns the item's required level (nil if the item is not cached yet).
	GetItemRequiredLevel = function(itemId)
		local _, _, _, _, requiredLevel = C_Item.GetItemInfo(itemId)
		return requiredLevel
	end,
	GetItemName = function(itemId)
		return C_Item.GetItemNameByID(itemId)
	end,
	--- Ask the server for an item's data; the name arrives via GET_ITEM_INFO_RECEIVED.
	RequestItemData = function(itemId)
		return C_Item.RequestLoadItemDataByID(itemId)
	end,
	GetLocale = function()
		return GetLocale()
	end,
	After = function(seconds, fn)
		return C_Timer.After(seconds, fn)
	end,
	GetTime = function()
		return GetTime()
	end,
	UnitLevel = function()
		return UnitLevel("player")
	end,
	--- Combat state for deciding whether a protected action is allowed. InCombatLockdown
	--- is the one Blizzard gates protected functions on; UnitAffectingCombat can differ
	--- at the edges, so either one counts.
	IsInCombat = function()
		return (InCombatLockdown and InCombatLockdown()) or UnitAffectingCombat("player") or false
	end,
	--- Casting reads can be secret on newer clients; a secret answer counts as "casting".
	IsPlayerCasting = function()
		if
			C_Secrets
			and C_Secrets.ShouldUnitSpellCastingBeSecret
			and C_Secrets.ShouldUnitSpellCastingBeSecret("player")
		then
			return true
		end
		return (UnitCastingInfo("player") or UnitChannelInfo("player")) ~= nil
	end,
	--- A secret result (newer clients hide some state while restricted) counts as stealthed,
	--- so we never branch on it.
	IsStealthed = function()
		local stealthed = IsStealthed()
		if issecretvalue and issecretvalue(stealthed) then
			return true
		end
		return stealthed and true or false
	end,
	IsValidEvent = function(event)
		return isValidEvent(event)
	end,
	--- Listen for the player's casts ending (finished, stopped, failed, interrupted or a
	--- channel ending) without hearing every other unit's casts: unit events only for "player".
	---@param onCastEnd fun()
	---@return { Start: fun(), Stop: fun() }
	RegisterCastEndListener = function(onCastEnd)
		local events = {
			"UNIT_SPELLCAST_STOP",
			"UNIT_SPELLCAST_SUCCEEDED",
			"UNIT_SPELLCAST_FAILED",
			"UNIT_SPELLCAST_INTERRUPTED",
			"UNIT_SPELLCAST_CHANNEL_STOP",
		}
		local frame = CreateFrame("Frame")
		frame:SetScript("OnEvent", function()
			onCastEnd()
		end)
		return {
			Start = function()
				for _, event in ipairs(events) do
					if isValidEvent(event) then
						frame:RegisterUnitEvent(event, "player")
					end
				end
			end,
			Stop = function()
				frame:UnregisterAllEvents()
			end,
		}
	end,
	--- True while the player is at a vendor, mailbox, bank, auction house, trade window, etc.
	IsInteractionActive = function()
		local frames = {
			MerchantFrame,
			MailFrame,
			TradeFrame,
			BankFrame,
			GuildBankFrame,
			AuctionFrame,
			AuctionHouseFrame,
			GossipFrame,
			QuestFrame,
			LootFrame,
		}
		for _, frame in pairs(frames) do
			if frame and frame:IsShown() then
				return true
			end
		end
		return false
	end,
	--- Highest bag index to scan (backpack through the last equipped bag).
	GetLastBagIndex = function()
		return NUM_BAG_SLOTS or 4
	end,
}

-- ── Public API Adapter ───────────────────────────────────────────────────────
-- Wraps issecretvalue and GetTime for the public event registry.
---@class RLF_WoWAPI_PublicAPI
G_RLF.WoWAPI.PublicAPI = {
	--- False on a client without secret values.
	---@param value any
	---@return boolean
	IsSecretValue = function(value)
		if not issecretvalue then
			return false
		end
		return issecretvalue(value)
	end,
	GetTime = function()
		return GetTime()
	end,
}

-- ── Self-register in DI container ─────────────────────────────────────────────
if G_RLF.DI then
	for _, key in ipairs({
		"Reputation",
		"Experience",
		"Money",
		"TravelPoints",
		"Currency",
		"Professions",
		"Transmog",
		"ItemLoot",
		"PartyLoot",
		"LootRolls",
		"Summaries",
		"OpenContainers",
		"PublicAPI",
	}) do
		G_RLF.DI:Register("WoWAPI." .. key, G_RLF.WoWAPI[key])
	end
end

-- ── Input API Adapter ────────────────────────────────────────────────────────

--- What the client says about the gamepad and the frames under the cursor, for support logs.
---@class RLF_WoWAPI_Input
G_RLF.WoWAPI.Input = {
	--- One line on the gamepad settings: the API answer and the cvars behind it.
	---@return string
	DescribeGamePad = function()
		local function cvar(name)
			local ok, value = pcall(C_CVar.GetCVar, name)
			return ok and value or nil
		end
		local enabled = C_GamePad and C_GamePad.IsEnabled and C_GamePad.IsEnabled()
		return string.format(
			"gamepadEnabled=%s GamePadEnable=%s GamePadCursorEnable=%s",
			tostring(enabled),
			tostring(cvar("GamePadEnable")),
			tostring(cvar("GamePadCursorAutoEnable"))
		)
	end,

	--- Names of the frames under the cursor, topmost first.
	---@return string
	DescribeMouseFoci = function()
		local names = {}
		for _, frame in ipairs(GetMouseFoci and GetMouseFoci() or {}) do
			local name = frame.GetName and frame:GetName()
			table.insert(names, name or (frame.GetObjectType and frame:GetObjectType()) or tostring(frame))
		end
		return table.concat(names, ", ")
	end,

	--- Whether a global is still as Blizzard defined it: "secure", or "TAINTED by <addon>" when an
	--- addon replaced or wrote it (issecurevariable names the addon that did).
	---@param name string
	---@return string
	DescribeGlobalSecurity = function(name)
		if not issecurevariable then
			return "unknown"
		end
		local ok, secure, taintedBy = pcall(issecurevariable, name)
		if not ok then
			return "unknown"
		end
		if secure then
			return "secure"
		end
		return "TAINTED by " .. tostring(taintedBy)
	end,

	--- The global's current value as text. For a function that is its address, which changes when
	--- something replaces it, so two snapshots show whether it was swapped in between.
	---@param name string
	---@return string
	DescribeGlobalValue = function(name)
		local ok, text = pcall(function()
			return tostring(_G[name])
		end)
		return ok and text or "unknown"
	end,

	--- How many frame names are in Blizzard's UISpecialFrames (Escape closes those windows).
	---@return number
	CountSpecialFrames = function()
		return _G.UISpecialFrames and #_G.UISpecialFrames or 0
	end,

	--- Is Blizzard's gamepad interface on? Only WoW Forever has one.
	---@return boolean
	IsGamepadUIEnabled = function()
		return (InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled()) and true or false
	end,

	--- Blizzard's Addon Compartment button, on clients that have one.
	---@return Frame?
	GetCompartmentButton = function()
		return _G.AddonCompartmentFrame
	end,

	After = function(seconds, fn)
		return C_Timer.After(seconds, fn)
	end,
}

return G_RLF.WoWAPI
