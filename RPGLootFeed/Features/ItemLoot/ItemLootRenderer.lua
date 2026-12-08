---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

local ItemLoot = G_RLF.ItemLoot

-- Bag/bank count icons: our own textures (Twemoji, CC-BY 4.0, credited on the About page).
-- Distinct colors (red pack, grey-blue bank) so they stay readable at row text size, where
-- the game's brown bag and crate icons blur together. 64px TGA, shipped on every flavor.
local BAG_ICON = "Interface/AddOns/RPGLootFeed/Icons/BagCount"
local BANK_ICON = "Interface/AddOns/RPGLootFeed/Icons/BankCount"
local WARBAND_ICON_ATLAS = "warbands-icon"

-- Sizes for a frame config without them.
local DEFAULT_FONT_SIZE = 10
local DEFAULT_SECONDARY_FONT_SIZE = 8

--- How ItemLoot events become rows: the item link (recolored for quest items), the item
--- level, highlights, and a second line with the equipment type, upgrade or sell prices.
---@class RLF_ItemLootRenderer: RLF_Renderer
local ItemLootRenderer = {}

-- Item data rebuilt from an event, kept for as long as the event is. A cache miss is not
-- kept, so a later render tries again.
local infoByEvent = setmetatable({}, { __mode = "k" })
local fromInfoByEvent = setmetatable({}, { __mode = "k" })

---@param id? number
---@param link string
---@return RLF_ItemInfo?
local function loadItem(id, link)
	return ItemLoot.itemInfo:new(
		id or ItemLoot.itemLootApi.GetItemIDForItemInfo(link),
		ItemLoot.itemLootApi.GetItemInfo(link)
	)
end

--- The looted item, with the facts the event carries taking precedence over the client's.
---@param event RLF_PublicLootEvent
---@return RLF_ItemInfo?
local function itemFor(event)
	local info = infoByEvent[event]
	if not info and event.link then
		info = loadItem(event.id, event.link)
		if info then
			local item, filter = event.item or {}, event.filter or {}
			info.itemLink = event.link
			info.itemQuality = event.quality or info.itemQuality
			info.itemLevel = item.itemLevel or info.itemLevel
			info.sellPrice = item.sellPrice or info.sellPrice
			info.itemEquipLoc = item.equipLoc or info.itemEquipLoc
			info.classID = filter.itemClassId or info.classID
			info.subclassID = item.subclassId or info.subclassID
			infoByEvent[event] = info
		end
	end
	return info
end

--- The item an upgrade replaced.
---@param event RLF_PublicLootEvent
---@return RLF_ItemInfo?
local function fromItemFor(event)
	local item = event.item or {}
	local info = fromInfoByEvent[event]
	if not info and item.fromLink and item.fromLink ~= "" then
		info = loadItem(nil, item.fromLink)
		if info then
			info.itemLevel = item.fromItemLevel or info.itemLevel
			fromInfoByEvent[event] = info
		end
	end
	return info
end

--- Decompose a copper price amount into denomination parts.
--- Returns gold, silver, copper, plus the resolved atlas icon and its size.
--- For the row's SecondaryCoinDisplay, which draws real Textures instead of
--- |T|/|A| markup.
---@param icon string Atlas name for the vendor / AH icon
---@param fontSize number Secondary font size (used to scale the icon)
---@param price number Price in copper
---@return number, number, number, string, number  -- gold, silver, copper, prefixAtlas, prefixSize
local function getPriceParts(icon, fontSize, price)
	if not price or price <= 0 then
		return 0, 0, 0, icon or "", fontSize or 0
	end
	local sizeCoeff = G_RLF.AtlasIconCoefficients[icon] or 1
	local iconSize = fontSize * sizeCoeff
	local gold = math.floor(price / 10000)
	local silver = math.floor((price % 10000) / 100)
	local copper = price % 100
	return gold, silver, copper, icon or "", iconSize
end

--- Row 2 shows the equipment type for equippable gear. A grey item is only worth that
--- when the player could actually wear it and has nothing in that slot; otherwise it is
--- junk and the row shows what it sells for instead.
---@param info RLF_ItemInfo
---@return boolean
local function ShowsEquipmentType(info)
	if not info:IsEquippableItem() then
		return false
	end
	if info.itemQuality ~= ItemLoot.itemQualEnum.Poor then
		return true
	end
	return not info:IsUnusableType() and ItemLoot:GetEquippedLink(info) == nil
end

--- What one of the item sells for.
---@param info RLF_ItemInfo
---@return number vendorPrice, number auctionPrice Zero where there is no price
local function unitPrices(info)
	local vendorPrice = (info.sellPrice and info.sellPrice > 0) and info.sellPrice or 0
	local marketPrice = ItemLoot.itemLootApi.GetAHPrice(info.itemLink)
	local auctionPrice = (marketPrice and marketPrice > 0) and marketPrice or 0
	return vendorPrice, auctionPrice
end

--- The second line's text for sellable items. Single-price modes return a spacer when the
--- price is drawn as coins.
---@param info RLF_ItemInfo
---@param effectiveQuantity number The row's total
---@param secondaryFontSize number
---@param itemCfg table The frame's Item Loot settings
---@return string
local function priceText(info, effectiveQuantity, secondaryFontSize, itemCfg)
	local vendorIcon = itemCfg.vendorIconTexture
	local auctionIcon = itemCfg.auctionHouseIconTexture
	local vendorPrice, auctionPrice = unitPrices(info)
	local pricesForSellableItems = itemCfg.pricesForSellableItems
	local plainTextPrices = itemCfg.plainTextPrices
	local plainTextPricesColored = itemCfg.plainTextPricesColored
	local combinedPriceIcons = itemCfg.combinedPriceIcons
	local showVendorPrice = vendorPrice > 0
	local showAuctionPrice = auctionPrice > 0

	-- Plain text formatter (no |T| markup -> no animation jank). Used
	-- unconditionally by multi-price modes below, and optionally by
	-- single-price modes when plainTextPrices is enabled.
	local function plainPrice(copper)
		local g = math.floor(copper / 10000)
		local s = math.floor((copper % 10000) / 100)
		local c = copper % 100
		local parts = {}
		if g > 0 then
			local part = g .. ItemLoot.itemLootApi.GetGoldAmountSymbol()
			if plainTextPricesColored then
				part = "|cffffd700" .. part .. "|r"
			end
			table.insert(parts, part)
		end
		if s > 0 or g > 0 then
			local part = s .. ItemLoot.itemLootApi.GetSilverAmountSymbol()
			if plainTextPricesColored then
				part = "|cffc7c7cf" .. part .. "|r"
			end
			table.insert(parts, part)
		end
		local copperPart = c .. ItemLoot.itemLootApi.GetCopperAmountSymbol()
		if plainTextPricesColored then
			copperPart = "|cffeda55f" .. copperPart .. "|r"
		end
		table.insert(parts, copperPart)
		return table.concat(parts, " ")
	end

	-- Single-icon prefix for plain-text single-price modes, so the vendor/AH
	-- icon isn't lost when plainTextPrices swaps out SecondaryCoinDisplay's
	-- real Textures for plain text.
	local function iconMarkup(icon)
		if not icon or icon == "" then
			return ""
		end
		local sizeCoeff = G_RLF.AtlasIconCoefficients[icon] or 1
		local iconSize = secondaryFontSize * sizeCoeff
		return ItemLoot.itemLootApi.CreateAtlasMarkup(icon, iconSize, iconSize) .. " "
	end

	-- Single-price modes are normally drawn as coins, so the line is only a spacer. With
	-- plainTextPrices the price is text here instead, and there are no coins.
	local single, singleIcon
	if pricesForSellableItems == G_RLF.PricesEnum.Vendor and showVendorPrice then
		single, singleIcon = vendorPrice, vendorIcon
	elseif pricesForSellableItems == G_RLF.PricesEnum.AH and showAuctionPrice then
		single, singleIcon = auctionPrice, auctionIcon
	elseif pricesForSellableItems == G_RLF.PricesEnum.Highest and (showAuctionPrice or showVendorPrice) then
		local useAuction = showAuctionPrice and auctionPrice > vendorPrice
		single = useAuction and auctionPrice or vendorPrice
		singleIcon = useAuction and auctionIcon or vendorIcon
	end
	if single then
		if plainTextPrices then
			return iconMarkup(singleIcon) .. plainPrice(single * effectiveQuantity)
		end
		return " "
	end

	-- The combined modes only carry the source icons when the player opts in
	-- (combinedPriceIcons); otherwise the order alone tells the prices apart.
	local function sourcePrice(icon, price)
		local prefix = combinedPriceIcons and iconMarkup(icon) or ""
		return prefix .. plainPrice(price * effectiveQuantity)
	end

	local str = ""
	if pricesForSellableItems == G_RLF.PricesEnum.VendorAH then
		if showVendorPrice then
			str = str .. sourcePrice(vendorIcon, vendorPrice)
		end
		if showVendorPrice and showAuctionPrice then
			str = str .. "    "
		end
		if showAuctionPrice then
			str = str .. sourcePrice(auctionIcon, auctionPrice)
		end
	elseif pricesForSellableItems == G_RLF.PricesEnum.AHVendor then
		if showAuctionPrice then
			str = str .. sourcePrice(auctionIcon, auctionPrice)
		end
		if showAuctionPrice and showVendorPrice then
			str = str .. "    "
		end
		if showVendorPrice then
			str = str .. sourcePrice(vendorIcon, vendorPrice)
		end
	end
	return str
end

--- The second line: what an upgrade changed, the equipment type, or sell prices.
---@param info RLF_ItemInfo
---@param event RLF_PublicLootEvent
---@param total number
---@param config table The frame's Item Loot settings
---@param secondaryFontSize number
---@return string
local function secondaryText(info, event, total, config, secondaryFontSize)
	local fromInfo = fromItemFor(event)
	if fromInfo then
		return info:GetUpgradeText(fromInfo, secondaryFontSize)
	end

	if ShowsEquipmentType(info) then
		local rollText = info:HasItemRollBonus() and info:GetItemRollText() or ""
		return rollText .. (info:GetEquipmentTypeText() or "")
	end

	return priceText(info, total, secondaryFontSize, config)
end

--- The price drawn as coins beside the second line, for the single-price modes. Nil for
--- the combined modes, for plain-text prices and for rows showing the equipment type.
---@param info RLF_ItemInfo
---@param total number
---@param quantity number The event's own quantity
---@param itemCfg table The frame's Item Loot settings
---@param secondaryFontSize number
---@return RLF_RendererSecondaryCoins?
local function secondaryCoins(info, total, quantity, itemCfg, secondaryFontSize)
	if ShowsEquipmentType(info) then
		return nil
	end
	if itemCfg.plainTextPrices then
		return nil
	end
	local effectiveQuantity = total > 0 and total or quantity
	local vendorPrice, auctionPrice = unitPrices(info)
	local mode = itemCfg.pricesForSellableItems
	local icon, price
	if mode == G_RLF.PricesEnum.Vendor and vendorPrice > 0 then
		icon, price = itemCfg.vendorIconTexture, vendorPrice
	elseif mode == G_RLF.PricesEnum.AH and auctionPrice > 0 then
		icon, price = itemCfg.auctionHouseIconTexture, auctionPrice
	elseif mode == G_RLF.PricesEnum.Highest then
		if auctionPrice > vendorPrice then
			icon, price = itemCfg.auctionHouseIconTexture, auctionPrice
		elseif vendorPrice > 0 then
			icon, price = itemCfg.vendorIconTexture, vendorPrice
		end
	end
	if not price then
		return nil
	end
	local gold, silver, copper, atlas, atlasSize = getPriceParts(icon, secondaryFontSize, price * effectiveQuantity)
	return { gold = gold, silver = silver, copper = copper, atlas = atlas, atlasSize = atlasSize }
end

--- The first reason that applies and is turned on, as the itemHighlights key.
---@param event RLF_PublicLootEvent
---@param enabled table The itemHighlights setting
---@return string?
local function highlightReason(event, enabled)
	local item, filter = event.item or {}, event.filter or {}
	local hasRollBonus = (item.tertiaryStat or G_RLF.TertiaryStats.None) ~= G_RLF.TertiaryStats.None
		or (item.numSockets or 0) > 0
		or item.isIndestructible
	return (item.isMount and enabled.mounts and "mounts")
		or (item.isLegendary and enabled.legendary and "legendary")
		or (item.isUpgrade and enabled.betterThanEquipped and "betterThanEquipped")
		-- An item that starts a quest is the more specific reason, so it wins over "quest item".
		or (item.startsQuest and enabled.questStarter and "questStarter")
		or (filter.itemClassId == Enum.ItemClass.Questitem and enabled.quest and "quest")
		or (hasRollBonus and enabled.hasTertiaryOrSocket and "hasTertiaryOrSocket")
		or (item.isNewAppearance and enabled.transmog and "transmog")
		or nil
end

--- The sound for the first matching reason that has one.
---@param item table The event's item facts
---@param sounds table The sounds setting
---@return string?
local function soundFor(item, sounds)
	local reasons = {
		{ item.isMount, sounds.mounts },
		{ item.isLegendary, sounds.legendary },
		{ item.isUpgrade, sounds.betterThanEquipped },
		{ item.isNewAppearance, sounds.transmog },
	}
	for _, reason in ipairs(reasons) do
		local applies, setting = reason[1], reason[2]
		if applies and setting and setting.enabled and setting.sound ~= "" then
			return setting.sound
		end
	end
end

---@param event RLF_PublicLootEvent
---@param state RLF_RendererState
---@param frameConfig? RLF_FrameConfig The frame the row is for
---@return RLF_RendererDisplay
function ItemLootRenderer.Render(event, state, frameConfig)
	local config = ItemLoot._settings:In(frameConfig)
	local item = event.item or {}
	local total = state.total + event.quantity
	local info = itemFor(event)

	---@type RLF_RendererDisplay
	local display = {
		text = state.link or event.link or event.name,
		amountText = "x" .. total,
		secondaryText = "",
	}
	if total == 1 and not ItemLoot._settings:CoreOption("showOneQuantity") then
		display.amountText = ""
	end

	if ItemLoot._settings:ShowsIcon(config) then
		display.icon = event.icon
	end

	-- Keystones are always shown as Epic; other items take the border color from the link.
	if item.isKeystone then
		display.quality = ItemLoot.itemQualEnum.Epic
	end

	local questStyle = (config.textStyleOverrides or {}).quest
	if item.isQuestItem and questStyle and questStyle.enabled then
		display.color = { unpack(questStyle.color) }
		if display.text then
			-- Only the displayed text is recolored; the row keeps the item's own link.
			local recolored = display.text:gsub("|c.-|", G_RLF:RGBAToHexFormat(unpack(questStyle.color)) .. "|")
			display.text = recolored
		end
	end

	if info then
		if info:IsEquippableItem() and info.itemQuality > ItemLoot.itemQualEnum.Poor then
			display.topLeftText = tostring(info.itemLevel)
			local r, g, b = ItemLoot.itemLootApi.GetItemQualityColor(info.itemQuality)
			display.topLeftColor = { r, g, b }
		end

		local fontSize = ItemLoot._settings:StylingIn(frameConfig).secondaryFontSize or DEFAULT_SECONDARY_FONT_SIZE
		local text = secondaryText(info, event, total, config, fontSize)
		display.secondaryCoins = secondaryCoins(info, total, event.quantity, config, fontSize)
		-- A space keeps the second line, where the price coins are drawn.
		if text:match("^%s*$") then
			text = display.secondaryCoins and " " or ""
		end
		display.secondaryText = text
	end

	local reason = highlightReason(event, config.itemHighlights or {})
	if reason then
		local style = (config.itemHighlightStyles or {})[reason]
		display.highlight = { color = (config.itemHighlightColors or {})[reason], style = style }
		if style == G_RLF.HighlightStyle.INDICATOR then
			display.highlight.indicator = {
				atlas = G_RLF.HighlightIndicatorAtlasFor(reason, (config.itemHighlightIcons or {})[reason]),
				corner = (config.itemHighlightCorners or {})[reason] or G_RLF.HighlightCorner.TOPRIGHT,
			}
		end
		if state.total == 0 then
			ItemLoot:LogDebug("Highlighted because of " .. reason, addonName, ItemLoot.moduleName, event.key)
		end
	end

	-- A junk coin on the icon of poor quality items, if the frame asks for one. Items the Vendor
	-- addon will sell are marked later, by the Summaries feature, once they are in a bag.
	local junk = config.junkIndicator
	if junk and junk.enabled and event.quality == ItemLoot.itemQualEnum.Poor then
		display.junkIndicator = { corner = junk.corner or G_RLF.HighlightCorner.BOTTOMRIGHT }
	end

	display.sound = soundFor(item, config.sounds or {})

	return display
end

--- Where the player's copies of an item are, as inline icons and numbers:
--- "[bag] 12  [bank] 30  [warband] 5". Bags always show; bank and warband bank only
--- when they hold some. The bag and bank icons are our own textures; the warband bank
--- uses the game's atlas where the client has it, otherwise the warband count is folded
--- into the bank number so the parts still add up to the total.
---@param itemLink string
---@param total number The total across everywhere (bags, bank, reagent bank, warband bank)
---@param fontSize number The row's font size; the icons are a little larger
---@return string?
function ItemLootRenderer.FormatBagBankCounts(itemLink, total, fontSize)
	local api = ItemLoot.itemLootApi
	local bags = api.GetItemCount(itemLink, false, false, false, false)
	local withBank = api.GetItemCount(itemLink, true, false, true, false)
	local bank = math.max(withBank - bags, 0)
	local warband = math.max(total - withBank, 0)

	local size = fontSize + 4
	local hasWarbandIcon = api.HasAtlas(WARBAND_ICON_ATLAS)
	if warband > 0 and not hasWarbandIcon then
		bank = bank + warband
		warband = 0
	end

	local parts = { ("|T%s:%d:%d|t %d"):format(BAG_ICON, size, size, bags) }
	if bank > 0 then
		table.insert(parts, ("|T%s:%d:%d|t %d"):format(BANK_ICON, size, size, bank))
	end
	if warband > 0 then
		table.insert(parts, api.CreateAtlasMarkup(WARBAND_ICON_ATLAS, size, size) .. " " .. warband)
	end
	return table.concat(parts, "  ")
end

--- How a frame draws the item count.
---@param itemDb table The frame's Item Loot settings
---@return RLF_ItemCountOptions
function ItemLootRenderer.ItemCountOptions(itemDb)
	return {
		color = G_RLF:RGBAToHexFormat(unpack(itemDb.itemCountTextColor)),
		wrapChar = itemDb.itemCountTextWrapChar,
	}
end

--- The count of the item the player holds.
---@param event RLF_PublicLootEvent
---@param _ RLF_RendererState
---@param frameConfig? RLF_FrameConfig The frame the row is for
---@return (number|string)?, RLF_ItemCountOptions?
function ItemLootRenderer.ItemCount(event, _, frameConfig)
	local itemDb = ItemLoot._settings:In(frameConfig)
	if not itemDb.itemCountTextEnabled or not event.link then
		return nil
	end
	local success, name = pcall(function()
		return ItemLoot.itemLootApi.GetItemInfo(event.link)
	end)
	if not success or not name then
		return nil
	end
	local itemCount = ItemLoot.itemLootApi.GetItemCount(event.link, true, false, true, true)
	if itemCount > 1 and ItemLoot._settings:CoreOption("showBagBankCounts") then
		-- Same visibility rule as the plain total (only shown above 1), but split by
		-- where the items are. A nil breakdown (nothing to split) keeps the total.
		local fontSize = ItemLoot._settings:StylingIn(frameConfig).fontSize or DEFAULT_FONT_SIZE
		itemCount = ItemLootRenderer.FormatBagBankCounts(event.link, itemCount, fontSize) or itemCount
	end
	return itemCount, ItemLootRenderer.ItemCountOptions(itemDb)
end

G_RLF.PublicAPI.RegisterRenderer(ItemLoot.moduleName, ItemLootRenderer)

G_RLF.ItemLootRenderer = ItemLootRenderer

return ItemLootRenderer
