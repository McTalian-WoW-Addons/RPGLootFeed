---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

-- logging and DI injected via FeatureBase

---@class RLF_ItemLoot: RLF_Module, AceEvent-3.0, AceBucket-3.0
local ItemLoot = G_RLF.FeatureBase:new("ItemLoot", {
	di = {
		publicStream = "PublicStream",
		itemQualEnum = "ItemQualEnum",
		itemInfo = "ItemInfo",
		itemLootApi = "WoWAPI.ItemLoot",
	},
	logging = true,
}, "AceEvent-3.0", "AceBucket-3.0")
ItemLoot._settings = G_RLF.ModuleSettings:Get("itemLoot")

--- The link of whatever the player has equipped in the slot this item would go in
--- (the first occupied one for items with several slots, such as rings), or nil.
---@param info RLF_ItemInfo
---@return string?
function ItemLoot:GetEquippedLink(info)
	local slot = G_RLF.equipSlotMap[info.itemEquipLoc]
	if type(slot) == "table" then
		for _, s in ipairs(slot) do
			local link = ItemLoot.itemLootApi.GetInventoryItemLink("player", s)
			if link then
				return link
			end
		end
		return nil
	end
	if slot == nil then
		return nil
	end
	return ItemLoot.itemLootApi.GetInventoryItemLink("player", slot)
end

function ItemLoot:ItemQualityName(enumValue)
	for k, v in pairs(Enum.ItemQuality) do
		if v == enumValue then
			return k
		end
	end
	return nil
end

local function IsBetterThanEquipped(info)
	if info:IsEligibleEquipment() then
		local equippedLink = ItemLoot:GetEquippedLink(info)

		if not equippedLink then
			return false
		end

		local equippedId = ItemLoot.itemLootApi.GetItemIDForItemInfo(equippedLink)
		local equippedInfo = ItemLoot.itemInfo:new(equippedId, ItemLoot.itemLootApi.GetItemInfo(equippedLink))
		if not equippedInfo then
			return false
		end

		if equippedInfo.itemQuality > ItemLoot.itemQualEnum.Poor and info.itemQuality == ItemLoot.itemQualEnum.Poor then
			-- If the equipped item is better than poor and the new item is poor, we don't consider it an upgrade
			return false
		end
		if
			equippedInfo.itemQuality > ItemLoot.itemQualEnum.Common
			and info.itemQuality == ItemLoot.itemQualEnum.Common
		then
			-- If the equipped item is better than common and the new item is common, we don't consider it an upgrade
			return false
		end
		if equippedInfo.itemLevel and equippedInfo.itemLevel < info.itemLevel then
			return true
		elseif equippedInfo.itemLevel == info.itemLevel then
			local statDelta = ItemLoot.itemLootApi.GetItemStatDelta(equippedLink, info.itemLink)
			for k, v in pairs(statDelta) do
				-- Has a Tertiary Stat
				if k:find("ITEM_MOD_CR_") and v > 0 then
					return true
				end
				-- Has a Gem Socket
				if k:find("EMPTY_SOCKET_") and v > 0 then
					return true
				end
			end
		end
	end

	return false
end

--- The public event for looted items. Every fact a renderer or subscriber needs is
--- read here, when the item is looted; per-frame filters are applied by the feed.
---@param info RLF_ItemInfo
---@param quantity number
---@param fromLink? string The item an upgrade replaced
---@return RLF_PublicLootEvent
function ItemLoot:BuildEvent(info, quantity, fromLink)
	local itemLink = info.itemLink
	local key = itemLink
	local fromInfo = nil
	if fromLink then
		key = "UPGRADE_" .. key
		fromInfo =
			self.itemInfo:new(self.itemLootApi.GetItemIDForItemInfo(fromLink), self.itemLootApi.GetItemInfo(fromLink))
	end
	local rolls = info.itemRolls or {}

	return {
		type = G_RLF.FeatureModule.ItemLoot,
		key = key,
		quantity = quantity,
		isPlayer = true,
		source = "CHAT_MSG_LOOT",
		id = info.itemId,
		link = itemLink,
		quality = info.itemQuality,
		icon = info.itemTexture,
		filter = {
			itemId = info.itemId,
			itemQuality = info.itemQuality,
			itemClassId = info.classID,
		},
		item = {
			itemLevel = info.itemLevel,
			subclassId = info.subclassID,
			sellPrice = info.sellPrice,
			equipLoc = info.itemEquipLoc,
			fromLink = fromLink,
			fromItemLevel = fromInfo and fromInfo.itemLevel,
			isKeystone = info:IsKeystone(),
			isMount = info:IsMount(),
			isLegendary = info:IsLegendary(),
			isQuestItem = info:IsQuestItem(),
			startsQuest = info:StartsQuest(),
			tertiaryStat = rolls.tertiaryStat,
			numSockets = rolls.numSockets,
			isIndestructible = rolls.isIndestructible,
			isUpgrade = IsBetterThanEquipped(info),
			isNewAppearance = not info:IsAppearanceCollected(),
		},
	}
end

function ItemLoot:OnInitialize()
	self.pendingItemRequests = {}
	if self._settings:IsNeeded() then
		self:Enable()
	else
		self:Disable()
	end
end

function ItemLoot:OnDisable()
	self:UnregisterEvent("CHAT_MSG_LOOT")
	self:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
end

function ItemLoot:OnEnable()
	self:RegisterEvent("CHAT_MSG_LOOT")
	self:RegisterEvent("GET_ITEM_INFO_RECEIVED")
	self:LogDebug("OnEnable", addonName, self.moduleName)
	if
		ItemLoot.itemLootApi.GetExpansionLevel() >= G_RLF.Expansion.CATA
		and ItemLoot.itemLootApi.GetExpansionLevel() <= G_RLF.Expansion.MOP
	then
		self:SetEquippableArmorClass()
	end
end

function ItemLoot:SetEquippableArmorClass()
	local _, playerClass = ItemLoot.itemLootApi.UnitClass("player")

	if
		playerClass == "ROGUE"
		or playerClass == "DRUID"
		or playerClass == "PRIEST"
		or playerClass == "MAGE"
		or playerClass == "WARLOCK"
	then
		return
	end

	local playerLevel = ItemLoot.itemLootApi.UnitLevel("player")
	if playerLevel < 40 then
		if not self.armorLevelListener then
			self.armorLevelListener = self:RegisterBucketEvent("PLAYER_LEVEL_UP", 1, "SetEquippableArmorClass")
		end
		G_RLF.armorClassMapping = G_RLF.legacyArmorClassMappingLowLevel
		return
	end

	if self.armorLevelListener then
		self:UnregisterBucket(self.armorLevelListener)
		self.armorLevelListener = nil
	end

	G_RLF.armorClassMapping = G_RLF.standardArmorClassMapping
end

---@param info RLF_ItemInfo
---@param amount number
---@param fromLink? string
function ItemLoot:OnItemReadyToShow(info, amount, fromLink)
	self.pendingItemRequests[info.itemId] = nil
	local event = self:BuildEvent(info, amount, fromLink)
	self.publicStream:Publish(event)
	-- The Summaries feature sums up the junk (or the Vendor items) in the bags once they update.
	G_RLF:SendMessage("RLF_ITEM_LOOTED", info.itemId, info.itemQuality, event.key)
end

function ItemLoot:GET_ITEM_INFO_RECEIVED(eventName, itemID, success)
	self:LogInfo(eventName, "WOWEVENT", self.moduleName, nil, eventName .. " " .. itemID)
	if self.pendingItemRequests[itemID] then
		local itemLink, amount, fromLink = unpack(self.pendingItemRequests[itemID])

		if not success then
			error("Failed to load item: " .. itemID .. " " .. itemLink .. " x" .. amount)
		else
			local info = self.itemInfo:new(itemID, self.itemLootApi.GetItemInfo(itemLink))
			if info == nil then
				self:LogDebug("ItemInfo is nil for " .. itemLink, addonName, self.moduleName)
				return
			end
			self:OnItemReadyToShow(info, amount, fromLink)
		end
	end
end

function ItemLoot:ShowItemLoot(msg, itemLink, fromLink)
	local amount = tonumber(msg:match("r ?x(%d+)") or 1) or 1
	local itemId = self.itemLootApi.GetItemIDForItemInfo(itemLink)
	self.pendingItemRequests[itemId] = { itemLink, amount, fromLink }
	local info = self.itemInfo:new(itemId, self.itemLootApi.GetItemInfo(itemLink))
	if info ~= nil then
		self:OnItemReadyToShow(info, amount, fromLink)
	end
end

-- Function to extract item links from the message
local function extractItemLinks(message)
	local itemLinks = {}
	for itemLink in message:gmatch("|c.-|Hitem:.-|h%[.-%]|h|r") do
		table.insert(itemLinks, itemLink)
	end
	return itemLinks
end

function ItemLoot:CHAT_MSG_LOOT(eventName, ...)
	local msg, playerName, _, _, playerName2, _, _, _, _, _, lineID, guid = ...
	if self.itemLootApi.IssecretValue(msg) then
		self:LogWarn(
			"(" .. eventName .. ") Secret value detected, ignoring chat message",
			"WOWEVENT",
			self.moduleName,
			""
		)
		return
	end

	self:LogInfo(eventName, "WOWEVENT", self.moduleName, nil, eventName .. " " .. msg)

	local raidLoot = msg:match("HlootHistory:")
	if raidLoot then
		-- Ignore this message as it's a raid loot message
		self:LogDebug("Raid Loot Ignored", "WOWEVENT", self.moduleName, "", msg)
		return
	end

	local me, reason = G_RLF.LootSender.IsMe(self.itemLootApi, playerName2, guid)
	-- Everything the decision rests on, so a row that should not have appeared can be traced
	-- from /rlf log: who the event named, which GUID, which chat line, and why we agreed.
	self:LogInfo(
		"CHAT_MSG_LOOT sender",
		"WOWEVENT",
		self.moduleName,
		nil,
		string.format(
			"me=%s (%s) playerName=%s playerName2=%s guid=%s lineID=%s",
			tostring(me),
			reason,
			tostring(playerName),
			tostring(playerName2),
			tostring(guid),
			tostring(lineID)
		)
	)

	-- Only process our own loot now, party loot is handled by PartyLoot module
	if not me then
		self:LogDebug("Loot ignored, not me", "WOWEVENT", self.moduleName, "", msg)
		return
	end

	local itemLink, fromLink = nil, nil
	local itemLinks = extractItemLinks(msg)

	-- Item Upgrades
	if #itemLinks == 2 then
		fromLink = itemLinks[1]
		itemLink = itemLinks[2]
	else
		itemLink = itemLinks[1]
	end

	if itemLink then
		self:ShowItemLoot(msg, itemLink, fromLink)
	end
end

return ItemLoot
