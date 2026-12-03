---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

-- ── Feature module ──────────────────────────────────────────

--- Summary rows: a row that sums up something about the inventory rather than reporting one
--- gain. Two so far: the junk in the bags and what a vendor pays for it, shown when junk is
--- looted; and a warning as the bags fill up.
---@class RLF_Summaries: RLF_Module, AceEvent-3.0
local Summaries = G_RLF.FeatureBase:new("Summaries", {
	di = {
		lootElementBase = "LootElementBase",
		defaultIcons = "DefaultIcons",
		itemQualEnum = "ItemQualEnum",
		summariesApi = "WoWAPI.Summaries",
	},
	logging = true,
}, "AceEvent-3.0")
Summaries._settings = G_RLF.ModuleSettings:Get("summaries")

--- How full the bags are, from the least to the most serious.
---@enum RLF_BagLevel
Summaries.BagLevel = {
	NONE = 0,
	WARN = 1,
	URGENT = 2,
	FEW_SLOTS = 3,
	FULL = 4,
}
local BagLevel = Summaries.BagLevel

local LEVEL_COLORS = {
	[BagLevel.WARN] = { 1, 0.82, 0, 1 },
	[BagLevel.URGENT] = { 1, 0.55, 0, 1 },
	[BagLevel.FEW_SLOTS] = { 1, 0.35, 0, 1 },
	[BagLevel.FULL] = { 1, 0.15, 0.15, 1 },
}
local JUNK_COLOR = { 0.62, 0.62, 0.62, 1 }

--- What the Vendor addon decides for an item (its Addon.ActionType).
Summaries.VendorAction = { NONE = 0, SELL = 1, DESTROY = 2 }

--- Item ids looted since the last bag update, to ask Vendor about once the items are in the bags.
---@type table<number, boolean>
Summaries.pendingVendorItems = {}

--- How many times Vendor has said "not selling" about each pending item, so a late answer gets
--- another look before the item is dropped.
---@type table<number, number>
Summaries.vendorAttempts = {}

--- The loot message and the bag update can land in either order, and Vendor can answer before
--- the bags settle. A check that finds nothing is repeated, a few times, shortly after.
local RECHECK_ATTEMPTS = 4
local RECHECK_INTERVAL_SECONDS = 0.5

--- The first frame's summaries settings that has the feature on, or frame 1's.
---@return table
function Summaries:Config()
	return self._settings:Active() or {}
end

--- How long a summary row stays, from the setting. Nil (the feed's normal show time) when it is 0.
---@param self RLF_Summaries
---@return number?
local function showForSeconds(self)
	local seconds = self:Config().duration
	if type(seconds) == "number" and seconds > 0 then
		return seconds
	end
	return nil
end

local function iconFor(self, icon)
	local config = self:Config()
	if not self._settings:ShowsIcon(config) then
		return nil
	end
	return icon
end

-- ── Junk ────────────────────────────────────────────────────

--- Count the bag slots junk (poor quality items) fills, and add up what a vendor pays for all of
--- it. A stack takes one slot however many items it holds, but a vendor pays for every item.
---@return number slotCount Slots holding junk
---@return number totalCopper
function Summaries:ScanJunk()
	local api = self.summariesApi
	local slotCount, totalCopper = 0, 0
	for bag = 0, api.GetLastBagIndex() do
		for slot = 1, api.GetContainerNumSlots(bag) or 0 do
			local info = api.GetContainerItemInfo(bag, slot)
			if info and info.quality == self.itemQualEnum.Poor then
				local stack = info.stackCount or 1
				slotCount = slotCount + 1
				totalCopper = totalCopper + (api.GetItemSellPrice(info.itemID) or 0) * stack
			end
		end
	end
	return slotCount, totalCopper
end

--- Split an amount of copper into gold, silver and copper.
---@param copper number
---@return number gold, number silver, number copper
local function splitCopper(copper)
	return math.floor(copper / 10000), math.floor((copper % 10000) / 100), copper % 100
end

--- Payload for the junk summary row.
---@param slotCount number Bag slots junk (or Vendor's items) fill
---@param totalCopper number
---@param isVendor? boolean The numbers come from the Vendor addon's lists, so say "Vendor Items"
---@return RLF_ElementPayload
function Summaries:BuildJunkPayload(slotCount, totalCopper, isVendor)
	local junkConfig = self:Config().junk or {}
	local r, g, b, a = unpack(JUNK_COLOR)
	---@type RLF_ElementPayload
	local payload = {
		type = G_RLF.FeatureModule.Summaries,
		key = "SUMMARY_JUNK",
		quantity = 1,
		r = r,
		g = g,
		b = b,
		a = a,
		icon = iconFor(self, self.defaultIcons.MONEY),
		quality = self.itemQualEnum.Poor,
		showForSeconds = showForSeconds(self),
		-- The text and the coins describe the bags as they are now, not the sum of past rows, so
		-- they ignore the amount a merged row has built up.
		textFn = function()
			if isVendor then
				if junkConfig.showItemCount ~= false then
					return string.format(G_RLF.L["VendorSummaryWithCount"], slotCount)
				end
				return G_RLF.L["VendorSummary"]
			end
			if junkConfig.showItemCount ~= false then
				if slotCount == 1 then
					return G_RLF.L["JunkSummaryOneSlot"]
				end
				return string.format(G_RLF.L["JunkSummaryWithCount"], slotCount)
			end
			return G_RLF.L["JunkSummary"]
		end,
		coinDataFn = function()
			return splitCopper(totalCopper)
		end,
		moduleRef = Summaries,
	}
	return payload
end

--- Is the Vendor addon in charge of what counts? It is when the player has it, and has not
--- asked to go by poor quality instead.
---@return boolean
function Summaries:UsesVendor()
	local junkConfig = self:Config().junk or {}
	return junkConfig.useVendor ~= false and self.summariesApi.IsVendorAvailable()
end

--- Count the bag slots the Vendor addon will sell, by the player's own lists and rules in it,
--- and add up what they are worth. Items Vendor would destroy are not counted: they earn nothing.
---@return number slotCount
---@return number totalCopper
function Summaries:ScanVendorItems()
	local api = self.summariesApi
	local slotCount, totalCopper = 0, 0
	for bag = 0, api.GetLastBagIndex() do
		for slot = 1, api.GetContainerNumSlots(bag) or 0 do
			local info = api.GetContainerItemInfo(bag, slot)
			if info and api.VendorEvaluateItem(bag, slot) == Summaries.VendorAction.SELL then
				slotCount = slotCount + 1
				totalCopper = totalCopper + (api.GetItemSellPrice(info.itemID) or 0) * (info.stackCount or 1)
			end
		end
	end
	return slotCount, totalCopper
end

--- Does the Vendor addon want to sell what is in any bag slot holding this item?
---@param itemId number
---@return boolean
function Summaries:VendorWillSell(itemId)
	local api = self.summariesApi
	local found = 0
	for bag = 0, api.GetLastBagIndex() do
		for slot = 1, api.GetContainerNumSlots(bag) or 0 do
			local info = api.GetContainerItemInfo(bag, slot)
			if info and info.itemID == itemId then
				found = found + 1
				local action = api.VendorEvaluateItem(bag, slot)
				self:LogDebug(
					string.format(
						"[SUMMARY] slot item=%s bag=%d slot=%d quality=%s action=%s",
						tostring(itemId),
						bag,
						slot,
						tostring(info.quality),
						tostring(action)
					),
					addonName,
					self.moduleName
				)
				if action == Summaries.VendorAction.SELL then
					return true
				end
			end
		end
	end
	if found == 0 then
		self:LogDebug(
			string.format(
				"[SUMMARY] no bag slot holds item=%s (last bag index %s)",
				tostring(itemId),
				tostring(api.GetLastBagIndex())
			),
			addonName,
			self.moduleName
		)
	end
	return false
end

--- How many times to look for a Vendor item's row, and how long between looks. A row is queued
--- when it is shown and takes a moment to appear, so it can be missing when the bags update.
local MARK_ROW_ATTEMPTS = 10
local MARK_ROW_INTERVAL_SECONDS = 0.3

--- Put the junk coin on the feed row of an item Vendor will sell, on every frame whose Item Loot
--- settings ask for the coin. Poor quality items already got theirs when the row was built. If a
--- frame wants the coin but the row is not there yet, look again shortly.
---@param rowKey string The item's row key
---@param attempt? number Which look this is
function Summaries:MarkVendorRow(rowKey, attempt)
	if not rowKey or not G_RLF.LootDisplay then
		return
	end
	attempt = attempt or 1
	local waiting = false
	for _, frameId in ipairs(self._settings:FrameIds()) do
		-- Transitional read of Item Loot's settings until Summaries is an event consumer (#708).
		local itemConfig = G_RLF.ModuleSettings:Peek("itemLoot", frameId) or {}
		local junkConfig = itemConfig.junkIndicator
		if junkConfig and junkConfig.enabled then
			local frame = G_RLF.LootDisplay:GetFrame(frameId)
			local row = frame and frame:GetRow(rowKey)
			if row then
				row.junkIndicator = { corner = junkConfig.corner }
				row:ApplyJunkIndicator(junkConfig.corner)
			elseif frame then
				waiting = true
			end
		end
	end
	if waiting and attempt < MARK_ROW_ATTEMPTS then
		self.summariesApi.After(MARK_ROW_INTERVAL_SECONDS, function()
			self:MarkVendorRow(rowKey, attempt + 1)
		end)
	end
end

--- An item was looted. Without Vendor only junk starts a summary, and the next bag update is the
--- moment to count; with Vendor, any item might be one it sells, so remember it to ask after the
--- bag update, when it is in a bag.
---@param _ any The message name
---@param itemId number
---@param quality number
---@param rowKey? string The key of the row ItemLoot showed for it
function Summaries:OnItemLooted(_, itemId, quality, rowKey)
	self:LogDebug(
		string.format(
			"[SUMMARY] looted item=%s quality=%s row=%s vendor=%s",
			tostring(itemId),
			tostring(quality),
			tostring(rowKey),
			tostring(self:UsesVendor())
		),
		addonName,
		self.moduleName
	)
	if self:UsesVendor() then
		if itemId then
			self.pendingVendorItems[itemId] = rowKey or true
			self.vendorAttempts[itemId] = nil
			self:ScheduleRecheck()
		end
	elseif (self:Config().junk or {}).enabled and quality == self.itemQualEnum.Poor then
		self.junkPending = true
		self:ScheduleRecheck()
	end
end

--- Check again shortly, once at a time. Covers a bag update that came before the loot message,
--- and Vendor not having an answer yet for an item that has just landed.
function Summaries:ScheduleRecheck()
	if self.recheckScheduled then
		return
	end
	self.recheckScheduled = true
	self.summariesApi.After(RECHECK_INTERVAL_SECONDS, function()
		self.recheckScheduled = false
		self:CheckJunk()
	end)
end

function Summaries:CheckJunk()
	local usesVendor = self:UsesVendor()
	local summaryOn = (self:Config().junk or {}).enabled and true or false
	local show = false
	local pendingCount = 0
	for _ in pairs(self.pendingVendorItems) do
		pendingCount = pendingCount + 1
	end
	self:LogDebug(
		string.format(
			"[SUMMARY] bag update vendor=%s summaryOn=%s pendingVendor=%d junkPending=%s",
			tostring(usesVendor),
			tostring(summaryOn),
			pendingCount,
			tostring(self.junkPending)
		),
		addonName,
		self.moduleName
	)
	if usesVendor then
		-- The new items are in the bags now, so Vendor can say what it makes of them. Each one it
		-- will sell gets the junk coin on its row, whether or not the summary row is on.
		local retry = false
		for itemId, rowKey in pairs(self.pendingVendorItems) do
			local willSell = self:VendorWillSell(itemId)
			self:LogDebug(
				string.format("[SUMMARY] vendor check item=%s willSell=%s", tostring(itemId), tostring(willSell)),
				addonName,
				self.moduleName
			)
			if willSell then
				show = true
				self:MarkVendorRow(type(rowKey) == "string" and rowKey or nil)
				self.pendingVendorItems[itemId] = nil
				self.vendorAttempts[itemId] = nil
			else
				-- Vendor may only be late with its answer: keep the item for a few more looks.
				local tries = (self.vendorAttempts[itemId] or 0) + 1
				if tries < RECHECK_ATTEMPTS then
					self.vendorAttempts[itemId] = tries
					retry = true
				else
					self.pendingVendorItems[itemId] = nil
					self.vendorAttempts[itemId] = nil
				end
			end
		end
		if retry then
			self:ScheduleRecheck()
		end
	elseif self.junkPending then
		show = true
	end
	self.junkPending = false
	if not (show and summaryOn) then
		self:LogDebug(
			string.format("[SUMMARY] no row: show=%s summaryOn=%s", tostring(show), tostring(summaryOn)),
			addonName,
			self.moduleName
		)
		return
	end
	local slotCount, totalCopper
	if usesVendor then
		slotCount, totalCopper = self:ScanVendorItems()
	else
		slotCount, totalCopper = self:ScanJunk()
	end
	if slotCount == 0 then
		self:LogDebug("[SUMMARY] no row: scan found 0 slots", addonName, self.moduleName)
		return
	end
	self:LogDebug(
		string.format("[SUMMARY] showing row slots=%d copper=%d", slotCount, totalCopper),
		addonName,
		self.moduleName
	)
	self.lootElementBase:fromPayload(self:BuildJunkPayload(slotCount, totalCopper, usesVendor)):Show()
end

-- ── Bag space ───────────────────────────────────────────────

--- Free and total slots in the general-purpose bags. Profession, quiver and other special bags
--- are left out: ordinary loot cannot go in them, so they say nothing about room for it.
---@return number free
---@return number total
function Summaries:ScanBagSpace()
	local api = self.summariesApi
	local free, total = 0, 0
	for bag = 0, api.GetLastBagIndex() do
		local slots = api.GetContainerNumSlots(bag) or 0
		if slots > 0 then
			local bagFree, family = api.GetContainerNumFreeSlots(bag)
			if (family or 0) == 0 then
				total = total + slots
				free = free + (bagFree or 0)
			end
		end
	end
	return free, total
end

--- How serious the bag situation is, by the player's thresholds.
---@param free number
---@param total number
---@param bagConfig table percentWarn, percentUrgent, freeSlotsBelow
---@return RLF_BagLevel
function Summaries.BagLevelFor(free, total, bagConfig)
	if total <= 0 then
		return BagLevel.NONE
	end
	if free <= 0 then
		return BagLevel.FULL
	end
	local fewBelow = bagConfig.freeSlotsBelow or 0
	if fewBelow > 0 and free < fewBelow then
		return BagLevel.FEW_SLOTS
	end
	local usedPercent = (total - free) / total * 100
	if usedPercent >= (bagConfig.percentUrgent or 90) then
		return BagLevel.URGENT
	end
	if usedPercent >= (bagConfig.percentWarn or 80) then
		return BagLevel.WARN
	end
	return BagLevel.NONE
end

--- Payload for a bag space warning.
---@param level RLF_BagLevel
---@param free number
---@param total number
---@return RLF_ElementPayload
function Summaries:BuildBagSpacePayload(level, free, total)
	local r, g, b, a = unpack(LEVEL_COLORS[level] or LEVEL_COLORS[BagLevel.WARN])
	local usedPercent = total > 0 and math.floor((total - free) / total * 100 + 0.5) or 0
	---@type RLF_ElementPayload
	local payload = {
		type = G_RLF.FeatureModule.Summaries,
		key = "SUMMARY_BAG_SPACE",
		quantity = 1,
		r = r,
		g = g,
		b = b,
		a = a,
		icon = iconFor(self, self.defaultIcons.BAG_SPACE),
		quality = self.itemQualEnum.Common,
		showForSeconds = showForSeconds(self),
		textFn = function()
			if level == BagLevel.FULL then
				return G_RLF.L["BagsFull"]
			end
			return string.format(G_RLF.L["BagsPercentFull"], usedPercent)
		end,
		secondaryTextFn = function()
			if level == BagLevel.FULL then
				return ""
			end
			return "    " .. G_RLF:RGBAToHexFormat(r, g, b, a) .. string.format(G_RLF.L["BagSlotsFree"], free) .. "|r"
		end,
		moduleRef = Summaries,
	}
	return payload
end

function Summaries:CheckBagSpace()
	local bagConfig = self:Config().bagSpace
	if not bagConfig or not bagConfig.enabled then
		return
	end
	local free, total = self:ScanBagSpace()
	local level = Summaries.BagLevelFor(free, total, bagConfig)
	local previous = self.bagLevel or BagLevel.NONE
	self.bagLevel = level
	-- Only a worse level warns. Clearing space resets it, so the next time the bags fill up
	-- the warnings come again, and a level that holds does not repeat on every bag change.
	if level > previous then
		self.lootElementBase:fromPayload(self:BuildBagSpacePayload(level, free, total)):Show()
	end
end

-- ── Lifecycle ───────────────────────────────────────────────

function Summaries:OnInitialize()
	self.bagLevel = BagLevel.NONE
	self.junkPending = false
	self.pendingVendorItems = {}
	self.vendorAttempts = {}
	self.recheckScheduled = false
	if self._settings:IsNeeded() then
		self:Enable()
	else
		self:Disable()
	end
end

function Summaries:OnEnable()
	self:LogDebug("OnEnable", addonName, self.moduleName)
	self:RegisterEvent("BAG_UPDATE_DELAYED")
	self:RegisterEvent("PLAYER_ENTERING_WORLD")
	-- ItemLoot sends this whenever the player loots an item.
	self:RegisterMessage("RLF_ITEM_LOOTED", "OnItemLooted")
end

function Summaries:OnDisable()
	self:UnregisterEvent("BAG_UPDATE_DELAYED")
	self:UnregisterEvent("PLAYER_ENTERING_WORLD")
	self:UnregisterMessage("RLF_ITEM_LOOTED")
	self.junkPending = false
	self.pendingVendorItems = {}
	self.vendorAttempts = {}
end

--- Start from how the bags are on arrival, so a full bag at login is not announced as news.
function Summaries:PLAYER_ENTERING_WORLD()
	local bagConfig = self:Config().bagSpace or {}
	local free, total = self:ScanBagSpace()
	self.bagLevel = Summaries.BagLevelFor(free, total, bagConfig)
end

function Summaries:BAG_UPDATE_DELAYED()
	self:CheckJunk()
	self:CheckBagSpace()
end

G_RLF.Summaries = Summaries

return Summaries
