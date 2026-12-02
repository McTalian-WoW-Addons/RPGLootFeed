---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

local lsm = G_RLF.lsm
local PricesEnum = G_RLF.PricesEnum

local AH_CONFIRM_DIALOG = "RPGLOOTFEED_CONFIRM_AH_SOURCE"
local PRICES_CONFIRM_DIALOG = "RPGLOOTFEED_CONFIRM_PRICES_MODE"

local function isAHBasedMode(mode)
	return mode == PricesEnum.AH
		or mode == PricesEnum.VendorAH
		or mode == PricesEnum.AHVendor
		or mode == PricesEnum.Highest
end

local function ahPriceModeLabel(mode)
	if mode == PricesEnum.AH then
		return G_RLF.L["Auction Price"]
	elseif mode == PricesEnum.VendorAH then
		return G_RLF.L["Vendor Price then Auction Price"]
	elseif mode == PricesEnum.AHVendor then
		return G_RLF.L["Auction Price then Vendor Price"]
	elseif mode == PricesEnum.Highest then
		return G_RLF.L["Highest Price"]
	end
	return mode
end

local function registerAHConfirmDialog()
	if G_RLF.IsBisected("popups") or not StaticPopupDialogs or StaticPopupDialogs[AH_CONFIRM_DIALOG] then
		return
	end
	StaticPopupDialogs[AH_CONFIRM_DIALOG] = {
		text = G_RLF.L["AHSourceChangeConfirmFmt"],
		button1 = YES,
		button2 = NO,
		OnAccept = function(self, data)
			if data and data.apply then
				data.apply()
				G_RLF:NotifyChange(addonName)
			end
		end,
		OnCancel = function()
			G_RLF:NotifyChange(addonName)
		end,
		timeout = 0,
		whileDead = true,
		hideOnEscape = true,
		preferredIndex = 3,
	}
end

local function registerPricesConfirmDialog()
	if G_RLF.IsBisected("popups") or not StaticPopupDialogs or StaticPopupDialogs[PRICES_CONFIRM_DIALOG] then
		return
	end
	StaticPopupDialogs[PRICES_CONFIRM_DIALOG] = {
		text = G_RLF.L["PricesModeChangeConfirmFmt"],
		button1 = YES,
		button2 = NO,
		OnAccept = function(self, data)
			if data and data.apply then
				data.apply()
				G_RLF:NotifyChange(addonName)
			end
		end,
		OnCancel = function()
			G_RLF:NotifyChange(addonName)
		end,
		timeout = 0,
		whileDead = true,
		hideOnEscape = true,
		preferredIndex = 3,
	}
end

local function testIcon(frameId, icon)
	local styleDb = G_RLF.DbAccessor:Styling(frameId)
	local secondaryFontSize = styleDb.secondaryFontSize
	local sizeCoeff = G_RLF.AtlasIconCoefficients[icon] or 1
	local atlasIconSize = secondaryFontSize * sizeCoeff
	return string.format(G_RLF.L["Chosen Icon"], CreateAtlasMarkup(icon, atlasIconSize, atlasIconSize))
end

local function validateAtlas(_, value)
	local info = C_Texture.GetAtlasInfo(value)
	if info then
		return true
	end
	return string.format(G_RLF.L["InvalidAtlasTexture"], value)
end

--- Highlight style choices, in the order they are listed.
local highlightStyleSorting = {
	G_RLF.HighlightStyle.GLOW,
	G_RLF.HighlightStyle.ICON_BORDER,
	G_RLF.HighlightStyle.ROW_TINT,
	G_RLF.HighlightStyle.INDICATOR,
	G_RLF.HighlightStyle.NONE,
}

--- Corners a corner indicator can sit in, in the order they are listed.
local highlightCornerSorting = {
	G_RLF.HighlightCorner.TOPRIGHT,
	G_RLF.HighlightCorner.BOTTOMRIGHT,
	G_RLF.HighlightCorner.BOTTOMLEFT,
}

local function highlightCornerValues()
	return {
		[G_RLF.HighlightCorner.TOPRIGHT] = G_RLF.L["Top Right"],
		[G_RLF.HighlightCorner.BOTTOMRIGHT] = G_RLF.L["Bottom Right"],
		[G_RLF.HighlightCorner.BOTTOMLEFT] = G_RLF.L["Bottom Left"],
	}
end

--- Icons a corner indicator can show: the reason's own first, then the curated list.
local function highlightIconValues()
	return {
		[G_RLF.HIGHLIGHT_ICON_DEFAULT] = G_RLF.L["Default Icon"],
		checkGreen = G_RLF.L["Green Check"],
		checkYellow = G_RLF.L["Yellow Check"],
		exclamation = G_RLF.L["Exclamation Mark"],
		skull = G_RLF.L["Skull"],
		star = G_RLF.L["Star"],
		arrowGreen = G_RLF.L["Green Arrow"],
		flags = G_RLF.L["Crossed Flags"],
		swords = G_RLF.L["Crossed Swords"],
		bag = G_RLF.L["Bag"],
		gem = G_RLF.L["Gem"],
		coin = G_RLF.L["Coin"],
	}
end

local function highlightIconSorting()
	local sorting = { G_RLF.HIGHLIGHT_ICON_DEFAULT }
	for _, icon in ipairs(G_RLF.HighlightIconChoices) do
		table.insert(sorting, icon.key)
	end
	return sorting
end

local function highlightStyleValues()
	return {
		[G_RLF.HighlightStyle.GLOW] = G_RLF.L["Icon Glow"],
		[G_RLF.HighlightStyle.ICON_BORDER] = G_RLF.L["Icon Border"],
		[G_RLF.HighlightStyle.ROW_TINT] = G_RLF.L["Row Tint"],
		[G_RLF.HighlightStyle.INDICATOR] = G_RLF.L["Corner Indicator"],
		[G_RLF.HighlightStyle.NONE] = G_RLF.L["No Highlight"],
	}
end

local function soundOptionValues()
	local sounds = {}
	for k, v in pairs(lsm:HashTable(lsm.MediaType.SOUND)) do
		sounds[v] = k
	end
	return sounds
end

--- Build the AceConfig options group for Item Loot on the given frame.
--- Called from the config system by function name.
---@param frameId integer
--- The sections of the Item Loot options that get their own page in the left-hand tree
--- instead of stacking as inline blocks on one long page.
local TREE_SECTIONS = {
	"itemCountText",
	"itemSecondaryTextOptions",
	"itemQualityFilter",
	"itemTypeDurations",
	"itemHighlights",
	"itemSounds",
	"itemStyleOverrides",
	"itemDenyList",
}

--- Turn the built Item Loot group into a tree; see ConfigCommon.LiftSectionsIntoTree.
---@param group table The group built by BuildConfigArgs, with its itemLootOptions wrapper
---@return table
local function liftSectionsIntoTree(group)
	return G_RLF.ConfigCommon.LiftSectionsIntoTree(group, "itemLootOptions", TREE_SECTIONS)
end

---@param order number
---@return table
function G_RLF.ItemLoot:BuildConfigArgs(frameId, order)
	local function fc()
		return G_RLF.db.global.frames[frameId].features.itemLoot
	end
	return liftSectionsIntoTree({
		type = "group",
		name = G_RLF.L["Item Loot Config"],
		order = order,
		args = {
			interactionsWarning = {
				type = "description",
				name = "|cFFFFAA00" .. G_RLF.L["DisableAllInteractionFeatureWarning"] .. "|r", -- nocheck
				order = 0.9,
				hidden = function()
					return not G_RLF.DbAccessor:AllInteractionDisabled(frameId)
				end,
			},
			enableItemLoot = {
				type = "toggle",
				name = G_RLF.L["Enable Item Loot in Feed"],
				desc = G_RLF.L["EnableItemLootDesc"],
				width = "double",
				get = function()
					return fc().enabled
				end,
				set = function(_, value)
					fc().enabled = value
					G_RLF.DbAccessor:UpdateFeatureModuleState("itemLoot")
					G_RLF.LootDisplay:RefreshSampleRowsIfShown()
				end,
				order = 1,
			},
			itemLootOptions = {
				type = "group",
				inline = true,
				name = G_RLF.L["Item Loot Options"],
				disabled = function()
					return not fc().enabled
				end,
				order = 1.1,
				args = {
					backgroundOverride = G_RLF.ConfigCommon.CreateFeatureBackgroundOverrideGroup({
						frameId = frameId,
						featureKey = "itemLoot",
						order = 0.75,
						isFeatureEnabled = function()
							return fc().enabled
						end,
					}),
					showIcon = {
						type = "toggle",
						name = G_RLF.L["Show Item Icon"],
						desc = G_RLF.L["ShowItemIconDesc"],
						width = "double",
						disabled = function()
							return not fc().enabled or G_RLF.db.global.misc.hideAllIcons
						end,
						get = function()
							return fc().enableIcon
						end,
						set = function(_, value)
							fc().enableIcon = value
							G_RLF.LootDisplay:RefreshSampleRowsIfShown()
						end,
						order = 0.5,
					},
					junkIndicator = {
						type = "toggle",
						name = G_RLF.L["Show a Coin on Junk and Vendor Items"],
						desc = G_RLF.L["JunkIndicatorDesc"],
						width = "double",
						disabled = function()
							return not fc().enabled or G_RLF.db.global.misc.hideAllIcons
						end,
						get = function()
							return fc().junkIndicator.enabled
						end,
						set = function(_, value)
							fc().junkIndicator.enabled = value
							G_RLF.LootDisplay:RefreshSampleRowsIfShown()
						end,
						order = 0.6,
					},
					junkIndicatorCorner = {
						type = "select",
						name = G_RLF.L["Indicator Corner"],
						desc = G_RLF.L["IndicatorCornerDesc"],
						width = "normal",
						values = highlightCornerValues,
						sorting = highlightCornerSorting,
						disabled = function()
							return not fc().enabled
								or not fc().junkIndicator.enabled
								or G_RLF.db.global.misc.hideAllIcons
						end,
						get = function()
							return fc().junkIndicator.corner
						end,
						set = function(_, value)
							fc().junkIndicator.corner = value
							G_RLF.LootDisplay:RefreshSampleRowsIfShown()
						end,
						order = 0.7,
					},
					itemCountText = {
						type = "group",
						name = G_RLF.L["Item Count Text"],
						inline = true,
						order = 1.1,
						args = {
							itemCountTextEnabled = {
								type = "toggle",
								name = G_RLF.L["Enable Item Count Text"],
								desc = G_RLF.L["EnableItemCountTextDesc"],
								width = "double",
								get = function()
									return fc().itemCountTextEnabled
								end,
								set = function(_, value)
									fc().itemCountTextEnabled = value
								end,
								order = 1,
							},
							itemCountTextColor = {
								type = "color",
								name = G_RLF.L["Item Count Text Color"],
								desc = G_RLF.L["ItemCountTextColorDesc"],
								width = "double",
								disabled = function()
									return not fc().enabled or not fc().itemCountTextEnabled
								end,
								hasAlpha = true,
								get = function()
									return unpack(fc().itemCountTextColor)
								end,
								set = function(_, r, g, b, a)
									fc().itemCountTextColor = { r, g, b, a }
								end,
								order = 2,
							},
							itemCountTextWrapChar = {
								type = "select",
								name = G_RLF.L["Item Count Text Wrap Character"],
								desc = G_RLF.L["ItemCountTextWrapCharDesc"],
								disabled = function()
									return not fc().enabled or not fc().itemCountTextEnabled
								end,
								values = G_RLF.WrapCharOptions,
								get = function()
									return fc().itemCountTextWrapChar
								end,
								set = function(_, value)
									fc().itemCountTextWrapChar = value
								end,
								order = 3,
							},
						},
					},
					itemSecondaryTextOptions = {
						type = "group",
						name = G_RLF.L["Item Secondary Text Options"],
						inline = true,
						order = 1.2,
						args = {
							pricesForSellableItems = {
								type = "select",
								name = G_RLF.L["Prices for Sellable Items"],
								desc = G_RLF.L["PricesForSellableItemsDesc"],
								width = 1.5,
								values = function()
									local values = {
										[PricesEnum.None] = G_RLF.L["None"],
										[PricesEnum.Vendor] = G_RLF.L["Vendor Price"],
									}
									if G_RLF.AuctionIntegrations.numActiveIntegrations > 0 then
										values[PricesEnum.AH] = G_RLF.L["Auction Price"]
										values[PricesEnum.VendorAH] = G_RLF.L["Vendor Price then Auction Price"]
										values[PricesEnum.AHVendor] = G_RLF.L["Auction Price then Vendor Price"]
										values[PricesEnum.Highest] = G_RLF.L["Highest Price"]
									end
									local savedMode = fc().pricesForSellableItems
									if
										isAHBasedMode(savedMode)
										and G_RLF.AuctionIntegrations.numActiveIntegrations == 0
									then
										values[savedMode] = string.format(
											G_RLF.L["AHSourceUnavailableFmt"],
											ahPriceModeLabel(savedMode)
										)
									end
									return values
								end,
								sorting = function()
									local order = {
										PricesEnum.None,
										PricesEnum.Vendor,
									}
									if G_RLF.AuctionIntegrations.numActiveIntegrations > 0 then
										table.insert(order, PricesEnum.AH)
										table.insert(order, PricesEnum.VendorAH)
										table.insert(order, PricesEnum.AHVendor)
										table.insert(order, PricesEnum.Highest)
									end
									local savedMode = fc().pricesForSellableItems
									if
										isAHBasedMode(savedMode)
										and G_RLF.AuctionIntegrations.numActiveIntegrations == 0
									then
										table.insert(order, savedMode)
									end
									return order
								end,
								get = function()
									return fc().pricesForSellableItems
								end,
								set = function(_, value)
									local currentSaved = fc().pricesForSellableItems
									local savedIsUnavailable = isAHBasedMode(currentSaved)
										and G_RLF.AuctionIntegrations.numActiveIntegrations == 0
									local function applyChange()
										fc().pricesForSellableItems = value
									end
									if savedIsUnavailable and value ~= currentSaved and StaticPopup_Show then
										registerPricesConfirmDialog()
										G_RLF:LogDebug("[UI] StaticPopup shown: " .. PRICES_CONFIRM_DIALOG)
										StaticPopup_Show(
											PRICES_CONFIRM_DIALOG,
											ahPriceModeLabel(currentSaved),
											nil,
											{ apply = applyChange }
										)
									else
										applyChange()
									end
								end,
								order = 1,
							},
							auctionHouseSource = {
								type = "select",
								name = G_RLF.L["Auction House Source"],
								desc = G_RLF.L["AuctionHouseSourceDesc"],
								width = 1.5,
								values = function()
									local values = {}
									local nilStr = G_RLF.AuctionIntegrations.nilIntegration:ToString()
									values[nilStr] = nilStr
									local activeIntegrations = G_RLF.AuctionIntegrations.activeIntegrations
									if activeIntegrations and G_RLF.AuctionIntegrations.numActiveIntegrations >= 1 then
										for k in pairs(activeIntegrations) do
											values[k] = k
										end
									end
									local savedSource = fc().auctionHouseSource
									if
										savedSource
										and savedSource ~= nilStr
										and (not activeIntegrations or not activeIntegrations[savedSource])
									then
										values[savedSource] =
											string.format(G_RLF.L["AHSourceUnavailableFmt"], savedSource)
									end
									return values
								end,
								sorting = function()
									local sorted = {}
									local nilStr = G_RLF.AuctionIntegrations.nilIntegration:ToString()
									sorted[1] = nilStr
									local activeIntegrations = G_RLF.AuctionIntegrations.activeIntegrations
									if activeIntegrations and G_RLF.AuctionIntegrations.numActiveIntegrations >= 1 then
										local i = 2
										for k in pairs(activeIntegrations) do
											sorted[i] = k
											i = i + 1
										end
									end
									local savedSource = fc().auctionHouseSource
									if
										savedSource
										and savedSource ~= nilStr
										and (not activeIntegrations or not activeIntegrations[savedSource])
									then
										sorted[#sorted + 1] = savedSource
									end
									return sorted
								end,
								disabled = function()
									return not fc().enabled
										or fc().pricesForSellableItems == PricesEnum.Vendor
										or fc().pricesForSellableItems == PricesEnum.None
								end,
								hidden = function()
									local activeIntegrations = G_RLF.AuctionIntegrations.activeIntegrations
									if
										not activeIntegrations
										or G_RLF.AuctionIntegrations.numActiveIntegrations == 0
									then
										local saved = fc().auctionHouseSource
										local nilStr = G_RLF.AuctionIntegrations.nilIntegration:ToString()
										return not saved or saved == nilStr
									end
									return false
								end,
								get = function()
									local saved = fc().auctionHouseSource
									if not saved then
										return G_RLF.AuctionIntegrations.nilIntegration:ToString()
									end
									return saved
								end,
								set = function(_, value)
									local currentSaved = fc().auctionHouseSource
									local nilStr = G_RLF.AuctionIntegrations.nilIntegration:ToString()
									local activeIntegrations = G_RLF.AuctionIntegrations.activeIntegrations
									local savedIsUnavailable = currentSaved
										and currentSaved ~= nilStr
										and (not activeIntegrations or not activeIntegrations[currentSaved])
									local function applyChange()
										fc().auctionHouseSource = value
										if value ~= nilStr and activeIntegrations and activeIntegrations[value] then
											G_RLF.AuctionIntegrations.activeIntegration = activeIntegrations[value]
										elseif value == nilStr then
											G_RLF.AuctionIntegrations.activeIntegration =
												G_RLF.AuctionIntegrations.nilIntegration
										else
											G_RLF.AuctionIntegrations.activeIntegration = nil
										end
									end
									if savedIsUnavailable and value ~= currentSaved and StaticPopup_Show then
										registerAHConfirmDialog()
										G_RLF:LogDebug("[UI] StaticPopup shown: " .. AH_CONFIRM_DIALOG)
										StaticPopup_Show(AH_CONFIRM_DIALOG, currentSaved, nil, { apply = applyChange })
									else
										applyChange()
									end
								end,
								order = 2,
							},
							atlasIconDescription = {
								type = "description",
								name = G_RLF.L["AtlasIconDescription"],
								order = 2.99,
							},
							vendorIconTexture = {
								type = "input",
								name = G_RLF.L["Vendor Icon Texture"],
								desc = G_RLF.L["VendorIconTextureDesc"],
								width = "double",
								get = function()
									return fc().vendorIconTexture
								end,
								set = function(_, value)
									fc().vendorIconTexture = value
								end,
								validate = validateAtlas,
								order = 3,
							},
							testVendorIcon = {
								type = "description",
								name = function()
									local icon = fc().vendorIconTexture
									return testIcon(frameId, icon)
								end,
								width = "normal",
								order = 3.1,
							},
							revertVendorToDefault = {
								type = "execute",
								name = CreateAtlasMarkup("common-icon-undo", 16, 16),
								desc = G_RLF.L["RevertVendorIconToDefaultDesc"],
								func = function()
									fc().vendorIconTexture =
										G_RLF.db.defaults.global.frames["**"].features.itemLoot.vendorIconTexture
								end,
								width = 0.35,
								order = 3.2,
							},
							auctionHouseIconTexture = {
								type = "input",
								name = G_RLF.L["Auction House Icon Texture"],
								desc = G_RLF.L["AuctionHouseIconTextureDesc"],
								width = "double",
								get = function()
									return fc().auctionHouseIconTexture
								end,
								set = function(_, value)
									fc().auctionHouseIconTexture = value
								end,
								validate = validateAtlas,
								order = 4,
							},
							testAuctionHouseIcon = {
								type = "description",
								name = function()
									local icon = fc().auctionHouseIconTexture
									return testIcon(frameId, icon)
								end,
								width = "normal",
								order = 4.1,
							},
							revertAuctionHouseToDefault = {
								type = "execute",
								name = CreateAtlasMarkup("common-icon-undo", 16, 16),
								desc = G_RLF.L["RevertAuctionHouseIconToDefaultDesc"],
								func = function()
									fc().auctionHouseIconTexture =
										G_RLF.db.defaults.global.frames["**"].features.itemLoot.auctionHouseIconTexture
								end,
								width = 0.35,
								order = 4.2,
							},
							plainTextPrices = {
								type = "toggle",
								name = G_RLF.L["Show Prices as Plain Text"],
								desc = G_RLF.L["PlainTextPricesDesc"],
								width = "double",
								disabled = function()
									return not fc().enabled or fc().pricesForSellableItems == PricesEnum.None
								end,
								get = function()
									return fc().plainTextPrices
								end,
								set = function(_, value)
									fc().plainTextPrices = value
								end,
								order = 5,
							},
							plainTextPricesColored = {
								type = "toggle",
								name = G_RLF.L["Color Code Plain Text Prices"],
								desc = G_RLF.L["ColorCodePlainTextPricesDesc"],
								width = "double",
								disabled = function()
									return not fc().enabled
										or fc().pricesForSellableItems == PricesEnum.None
										or not fc().plainTextPrices
								end,
								get = function()
									return fc().plainTextPricesColored
								end,
								set = function(_, value)
									fc().plainTextPricesColored = value
								end,
								order = 5.1,
							},
							combinedPriceIcons = {
								type = "toggle",
								name = G_RLF.L["Show Source Icons On Combined Prices"],
								desc = G_RLF.L["CombinedPriceIconsDesc"],
								width = "double",
								disabled = function()
									local mode = fc().pricesForSellableItems
									return not fc().enabled
										or (mode ~= PricesEnum.VendorAH and mode ~= PricesEnum.AHVendor)
								end,
								get = function()
									return fc().combinedPriceIcons
								end,
								set = function(_, value)
									fc().combinedPriceIcons = value
								end,
								order = 5.2,
							},
						},
					},
					itemQualityFilter = {
						type = "group",
						name = G_RLF.L["Item Quality Filter"],
						desc = G_RLF.L["ItemQualityFilterDesc"],
						inline = true,
						order = 2,
						args = {
							durationDescription = {
								type = "description",
								name = G_RLF.L["ItemQualityDurationsDesc"],
								order = 0.1,
							},
							resetAllDurationOverrides = {
								type = "execute",
								name = G_RLF.L["Reset All Duration Overrides"],
								desc = G_RLF.L["ResetAllDurationOverridesDesc"],
								func = function()
									for _, v in pairs(fc().itemQualitySettings) do
										v.duration = 0
									end
								end,
								order = 0.5,
								width = "full",
							},
							poorEnabled = {
								type = "toggle",
								width = 1.5,
								name = G_RLF.L["Poor"],
								get = function()
									return fc().itemQualitySettings[G_RLF.ItemQualEnum.Poor].enabled
								end,
								set = function(_, value)
									fc().itemQualitySettings[G_RLF.ItemQualEnum.Poor].enabled = value
								end,
								order = 2,
							},
							poorDuration = {
								type = "range",
								width = 1.5,
								name = string.format(G_RLF.L["Duration (seconds)"], G_RLF.L["Poor"]),
								desc = string.format(G_RLF.L["DurationDesc"], G_RLF.L["Poor"]),
								min = 0,
								max = 30,
								step = 1,
								hidden = function()
									return not fc().itemQualitySettings[G_RLF.ItemQualEnum.Poor].enabled
								end,
								get = function()
									return fc().itemQualitySettings[G_RLF.ItemQualEnum.Poor].duration
								end,
								set = function(_, value)
									fc().itemQualitySettings[G_RLF.ItemQualEnum.Poor].duration = value
								end,
								order = 3,
							},
							commonEnabled = {
								type = "toggle",
								width = 1.5,
								name = G_RLF.L["Common"],
								get = function()
									return fc().itemQualitySettings[G_RLF.ItemQualEnum.Common].enabled
								end,
								set = function(_, value)
									fc().itemQualitySettings[G_RLF.ItemQualEnum.Common].enabled = value
								end,
								order = 5,
							},
							commonDuration = {
								type = "range",
								width = 1.5,
								name = string.format(G_RLF.L["Duration (seconds)"], G_RLF.L["Common"]),
								desc = string.format(G_RLF.L["DurationDesc"], G_RLF.L["Common"]),
								min = 0,
								max = 30,
								step = 1,
								hidden = function()
									return not fc().itemQualitySettings[G_RLF.ItemQualEnum.Common].enabled
								end,
								get = function()
									return fc().itemQualitySettings[G_RLF.ItemQualEnum.Common].duration
								end,
								set = function(_, value)
									fc().itemQualitySettings[G_RLF.ItemQualEnum.Common].duration = value
								end,
								order = 6,
							},
							uncommonEnabled = {
								type = "toggle",
								width = 1.5,
								name = G_RLF.L["Uncommon"],
								get = function()
									return fc().itemQualitySettings[G_RLF.ItemQualEnum.Uncommon].enabled
								end,
								set = function(_, value)
									fc().itemQualitySettings[G_RLF.ItemQualEnum.Uncommon].enabled = value
								end,
								order = 8,
							},
							uncommonDuration = {
								type = "range",
								width = 1.5,
								name = string.format(G_RLF.L["Duration (seconds)"], G_RLF.L["Uncommon"]),
								desc = string.format(G_RLF.L["DurationDesc"], G_RLF.L["Uncommon"]),
								min = 0,
								max = 30,
								step = 1,
								hidden = function()
									return not fc().itemQualitySettings[G_RLF.ItemQualEnum.Uncommon].enabled
								end,
								get = function()
									return fc().itemQualitySettings[G_RLF.ItemQualEnum.Uncommon].duration
								end,
								set = function(_, value)
									fc().itemQualitySettings[G_RLF.ItemQualEnum.Uncommon].duration = value
								end,
								order = 9,
							},
							rareEnabled = {
								type = "toggle",
								width = 1.5,
								name = G_RLF.L["Rare"],
								get = function()
									return fc().itemQualitySettings[G_RLF.ItemQualEnum.Rare].enabled
								end,
								set = function(_, value)
									fc().itemQualitySettings[G_RLF.ItemQualEnum.Rare].enabled = value
								end,
								order = 11,
							},
							rareDuration = {
								type = "range",
								width = 1.5,
								name = string.format(G_RLF.L["Duration (seconds)"], G_RLF.L["Rare"]),
								desc = string.format(G_RLF.L["DurationDesc"], G_RLF.L["Rare"]),
								min = 0,
								max = 30,
								step = 1,
								hidden = function()
									return not fc().itemQualitySettings[G_RLF.ItemQualEnum.Rare].enabled
								end,
								get = function()
									return fc().itemQualitySettings[G_RLF.ItemQualEnum.Rare].duration
								end,
								set = function(_, value)
									fc().itemQualitySettings[G_RLF.ItemQualEnum.Rare].duration = value
								end,
								order = 12,
							},
							epicEnabled = {
								type = "toggle",
								width = 1.5,
								name = G_RLF.L["Epic"],
								get = function()
									return fc().itemQualitySettings[G_RLF.ItemQualEnum.Epic].enabled
								end,
								set = function(_, value)
									fc().itemQualitySettings[G_RLF.ItemQualEnum.Epic].enabled = value
								end,
								order = 14,
							},
							epicDuration = {
								type = "range",
								width = 1.5,
								name = string.format(G_RLF.L["Duration (seconds)"], G_RLF.L["Epic"]),
								desc = string.format(G_RLF.L["DurationDesc"], G_RLF.L["Epic"]),
								min = 0,
								max = 30,
								step = 1,
								hidden = function()
									return not fc().itemQualitySettings[G_RLF.ItemQualEnum.Epic].enabled
								end,
								get = function()
									return fc().itemQualitySettings[G_RLF.ItemQualEnum.Epic].duration
								end,
								set = function(_, value)
									fc().itemQualitySettings[G_RLF.ItemQualEnum.Epic].duration = value
								end,
								order = 15,
							},
							legendaryEnabled = {
								type = "toggle",
								width = 1.5,
								name = G_RLF.L["Legendary"],
								get = function()
									return fc().itemQualitySettings[G_RLF.ItemQualEnum.Legendary].enabled
								end,
								set = function(_, value)
									fc().itemQualitySettings[G_RLF.ItemQualEnum.Legendary].enabled = value
								end,
								order = 17,
							},
							legendaryDuration = {
								type = "range",
								width = 1.5,
								name = string.format(G_RLF.L["Duration (seconds)"], G_RLF.L["Legendary"]),
								desc = string.format(G_RLF.L["DurationDesc"], G_RLF.L["Legendary"]),
								min = 0,
								max = 30,
								step = 1,
								hidden = function()
									return not fc().itemQualitySettings[G_RLF.ItemQualEnum.Legendary].enabled
								end,
								get = function()
									return fc().itemQualitySettings[G_RLF.ItemQualEnum.Legendary].duration
								end,
								set = function(_, value)
									fc().itemQualitySettings[G_RLF.ItemQualEnum.Legendary].duration = value
								end,
								order = 18,
							},
							artifactEnabled = {
								type = "toggle",
								width = 1.5,
								name = G_RLF.L["Artifact"],
								get = function()
									return fc().itemQualitySettings[G_RLF.ItemQualEnum.Artifact].enabled
								end,
								set = function(_, value)
									fc().itemQualitySettings[G_RLF.ItemQualEnum.Artifact].enabled = value
								end,
								order = 20,
							},
							artifactDuration = {
								type = "range",
								width = 1.5,
								name = string.format(G_RLF.L["Duration (seconds)"], G_RLF.L["Artifact"]),
								desc = string.format(G_RLF.L["DurationDesc"], G_RLF.L["Artifact"]),
								min = 0,
								max = 30,
								step = 1,
								hidden = function()
									return not fc().itemQualitySettings[G_RLF.ItemQualEnum.Artifact].enabled
								end,
								get = function()
									return fc().itemQualitySettings[G_RLF.ItemQualEnum.Artifact].duration
								end,
								set = function(_, value)
									fc().itemQualitySettings[G_RLF.ItemQualEnum.Artifact].duration = value
								end,
								order = 21,
							},
							heirloomEnabled = {
								type = "toggle",
								width = 1.5,
								name = G_RLF.L["Heirloom"],
								get = function()
									return fc().itemQualitySettings[G_RLF.ItemQualEnum.Heirloom].enabled
								end,
								set = function(_, value)
									fc().itemQualitySettings[G_RLF.ItemQualEnum.Heirloom].enabled = value
								end,
								order = 23,
							},
							heirloomDuration = {
								type = "range",
								width = 1.5,
								name = string.format(G_RLF.L["Duration (seconds)"], G_RLF.L["Heirloom"]),
								desc = string.format(G_RLF.L["DurationDesc"], G_RLF.L["Heirloom"]),
								min = 0,
								max = 30,
								step = 1,
								hidden = function()
									return not fc().itemQualitySettings[G_RLF.ItemQualEnum.Heirloom].enabled
								end,
								get = function()
									return fc().itemQualitySettings[G_RLF.ItemQualEnum.Heirloom].duration
								end,
								set = function(_, value)
									fc().itemQualitySettings[G_RLF.ItemQualEnum.Heirloom].duration = value
								end,
								order = 24,
							},
							wowTokenEnabled = {
								type = "toggle",
								width = 1.5,
								name = _G["ITEM_QUALITY8_DESC"],
								get = function()
									return fc().itemQualitySettings[G_RLF.ItemQualEnum.WoWToken].enabled
								end,
								set = function(_, value)
									fc().itemQualitySettings[G_RLF.ItemQualEnum.WoWToken].enabled = value
								end,
								order = 25,
							},
							wowTokenDuration = {
								type = "range",
								width = 1.5,
								name = string.format(G_RLF.L["Duration (seconds)"], _G["ITEM_QUALITY8_DESC"]),
								desc = string.format(G_RLF.L["DurationDesc"], _G["ITEM_QUALITY8_DESC"]),
								min = 0,
								max = 30,
								step = 1,
								hidden = function()
									return not fc().itemQualitySettings[G_RLF.ItemQualEnum.WoWToken].enabled
								end,
								get = function()
									return fc().itemQualitySettings[G_RLF.ItemQualEnum.WoWToken].duration
								end,
								set = function(_, value)
									fc().itemQualitySettings[G_RLF.ItemQualEnum.WoWToken].duration = value
								end,
								order = 26,
							},
						},
					},
					itemTypeDurations = {
						type = "group",
						name = G_RLF.L["Item Type Durations"],
						desc = G_RLF.L["ItemTypeDurationsDesc"],
						inline = true,
						order = 2.5,
						args = (function()
							local args = {
								description = {
									type = "description",
									name = G_RLF.L["ItemTypeDurationsDesc"],
									order = 0.1,
								},
								resetItemTypeDurations = {
									type = "execute",
									name = G_RLF.L["Reset Item Type Durations"],
									func = function()
										for _, v in pairs(fc().itemTypeSettings) do
											v.duration = 0
										end
									end,
									order = 0.5,
									width = "full",
								},
							}
							for i, classID in ipairs(G_RLF.ItemDurationClasses) do
								-- Looked up each time the options render: the client may not be
								-- able to name a class yet when the options are first built.
								local function className()
									return G_RLF.WoWAPI.ItemLoot.GetItemClassName(classID)
								end
								args["class" .. classID] = {
									type = "range",
									width = 1.5,
									name = function()
										return string.format(
											G_RLF.L["Duration (seconds)"],
											className() or tostring(classID)
										)
									end,
									desc = function()
										return string.format(
											G_RLF.L["ItemTypeDurationDesc"],
											className() or tostring(classID)
										)
									end,
									min = 0,
									max = 30,
									step = 1,
									-- A client without this item class has no name for it, and classic
									-- clients list some old classes as "(OBSOLETE)".
									hidden = function()
										local name = className()
										return name == nil or G_RLF.IsObsoleteItemClassName(name)
									end,
									get = function()
										return fc().itemTypeSettings[classID].duration
									end,
									set = function(_, value)
										fc().itemTypeSettings[classID].duration = value
									end,
									order = i,
								}
							end
							return args
						end)(),
					},
					itemHighlights = {
						type = "group",
						name = G_RLF.L["Item Highlights"],
						desc = G_RLF.L["ItemHighlightsDesc"],
						inline = true,
						order = 3,
						args = {
							highlightMount = {
								type = "toggle",
								name = G_RLF.L["Highlight Mounts"],
								desc = G_RLF.L["HighlightMountsDesc"],
								width = "double",
								get = function()
									return fc().itemHighlights.mounts
								end,
								set = function(_, value)
									fc().itemHighlights.mounts = value
								end,
								order = 1,
							},
							highlightMountColor = {
								type = "color",
								name = G_RLF.L["Highlight Color"],
								desc = G_RLF.L["HighlightColorDesc"],
								width = "half",
								disabled = function()
									return not fc().enabled or not fc().itemHighlights.mounts
								end,
								get = function()
									return unpack(fc().itemHighlightColors.mounts)
								end,
								set = function(_, r, g, b)
									fc().itemHighlightColors.mounts = { r, g, b }
								end,
								order = 2,
							},
							highlightMountStyle = {
								type = "select",
								name = G_RLF.L["Highlight Style"],
								desc = G_RLF.L["HighlightStyleDesc"],
								width = "normal",
								values = highlightStyleValues,
								sorting = highlightStyleSorting,
								disabled = function()
									return not fc().enabled or not fc().itemHighlights.mounts
								end,
								get = function()
									return fc().itemHighlightStyles.mounts
								end,
								set = function(_, value)
									fc().itemHighlightStyles.mounts = value
								end,
								order = 2.5,
							},
							highlightMountCorner = {
								type = "select",
								name = G_RLF.L["Indicator Corner"],
								desc = G_RLF.L["IndicatorCornerDesc"],
								width = "normal",
								values = highlightCornerValues,
								sorting = highlightCornerSorting,
								hidden = function()
									return fc().itemHighlightStyles.mounts ~= G_RLF.HighlightStyle.INDICATOR
								end,
								disabled = function()
									return not fc().enabled or not fc().itemHighlights.mounts
								end,
								get = function()
									return fc().itemHighlightCorners.mounts
								end,
								set = function(_, value)
									fc().itemHighlightCorners.mounts = value
								end,
								order = 2.75,
							},
							highlightMountIcon = {
								type = "select",
								name = G_RLF.L["Indicator Icon"],
								desc = G_RLF.L["IndicatorIconDesc"],
								width = "normal",
								values = highlightIconValues,
								sorting = highlightIconSorting,
								hidden = function()
									return fc().itemHighlightStyles.mounts ~= G_RLF.HighlightStyle.INDICATOR
								end,
								disabled = function()
									return not fc().enabled or not fc().itemHighlights.mounts
								end,
								get = function()
									return fc().itemHighlightIcons.mounts
								end,
								set = function(_, value)
									fc().itemHighlightIcons.mounts = value
								end,
								order = 2.76,
							},
							highlightLegendaryDivider = {
								type = "header",
								name = "",
								order = 2.9,
							},
							highlightLegendary = {
								type = "toggle",
								name = G_RLF.L["Highlight Legendary Items"],
								desc = G_RLF.L["HighlightLegendaryDesc"],
								width = "double",
								get = function()
									return fc().itemHighlights.legendary
								end,
								set = function(_, value)
									fc().itemHighlights.legendary = value
								end,
								order = 3,
							},
							highlightLegendaryColor = {
								type = "color",
								name = G_RLF.L["Highlight Color"],
								desc = G_RLF.L["HighlightColorDesc"],
								width = "half",
								disabled = function()
									return not fc().enabled or not fc().itemHighlights.legendary
								end,
								get = function()
									return unpack(fc().itemHighlightColors.legendary)
								end,
								set = function(_, r, g, b)
									fc().itemHighlightColors.legendary = { r, g, b }
								end,
								order = 4,
							},
							highlightLegendaryStyle = {
								type = "select",
								name = G_RLF.L["Highlight Style"],
								desc = G_RLF.L["HighlightStyleDesc"],
								width = "normal",
								values = highlightStyleValues,
								sorting = highlightStyleSorting,
								disabled = function()
									return not fc().enabled or not fc().itemHighlights.legendary
								end,
								get = function()
									return fc().itemHighlightStyles.legendary
								end,
								set = function(_, value)
									fc().itemHighlightStyles.legendary = value
								end,
								order = 4.5,
							},
							highlightLegendaryCorner = {
								type = "select",
								name = G_RLF.L["Indicator Corner"],
								desc = G_RLF.L["IndicatorCornerDesc"],
								width = "normal",
								values = highlightCornerValues,
								sorting = highlightCornerSorting,
								hidden = function()
									return fc().itemHighlightStyles.legendary ~= G_RLF.HighlightStyle.INDICATOR
								end,
								disabled = function()
									return not fc().enabled or not fc().itemHighlights.legendary
								end,
								get = function()
									return fc().itemHighlightCorners.legendary
								end,
								set = function(_, value)
									fc().itemHighlightCorners.legendary = value
								end,
								order = 4.75,
							},
							highlightLegendaryIcon = {
								type = "select",
								name = G_RLF.L["Indicator Icon"],
								desc = G_RLF.L["IndicatorIconDesc"],
								width = "normal",
								values = highlightIconValues,
								sorting = highlightIconSorting,
								hidden = function()
									return fc().itemHighlightStyles.legendary ~= G_RLF.HighlightStyle.INDICATOR
								end,
								disabled = function()
									return not fc().enabled or not fc().itemHighlights.legendary
								end,
								get = function()
									return fc().itemHighlightIcons.legendary
								end,
								set = function(_, value)
									fc().itemHighlightIcons.legendary = value
								end,
								order = 4.76,
							},
							highlightBetterThanEquippedDivider = {
								type = "header",
								name = "",
								order = 4.9,
							},
							highlightBetterThanEquipped = {
								type = "toggle",
								name = G_RLF.L["Highlight Items Better Than Equipped"],
								desc = G_RLF.L["HighlightBetterThanEquippedDesc"],
								width = "double",
								get = function()
									return fc().itemHighlights.betterThanEquipped
								end,
								set = function(_, value)
									fc().itemHighlights.betterThanEquipped = value
								end,
								order = 5,
							},
							highlightBetterThanEquippedColor = {
								type = "color",
								name = G_RLF.L["Highlight Color"],
								desc = G_RLF.L["HighlightColorDesc"],
								width = "half",
								disabled = function()
									return not fc().enabled or not fc().itemHighlights.betterThanEquipped
								end,
								get = function()
									return unpack(fc().itemHighlightColors.betterThanEquipped)
								end,
								set = function(_, r, g, b)
									fc().itemHighlightColors.betterThanEquipped = { r, g, b }
								end,
								order = 6,
							},
							highlightBetterThanEquippedStyle = {
								type = "select",
								name = G_RLF.L["Highlight Style"],
								desc = G_RLF.L["HighlightStyleDesc"],
								width = "normal",
								values = highlightStyleValues,
								sorting = highlightStyleSorting,
								disabled = function()
									return not fc().enabled or not fc().itemHighlights.betterThanEquipped
								end,
								get = function()
									return fc().itemHighlightStyles.betterThanEquipped
								end,
								set = function(_, value)
									fc().itemHighlightStyles.betterThanEquipped = value
								end,
								order = 6.5,
							},
							highlightBetterThanEquippedCorner = {
								type = "select",
								name = G_RLF.L["Indicator Corner"],
								desc = G_RLF.L["IndicatorCornerDesc"],
								width = "normal",
								values = highlightCornerValues,
								sorting = highlightCornerSorting,
								hidden = function()
									return fc().itemHighlightStyles.betterThanEquipped ~= G_RLF.HighlightStyle.INDICATOR
								end,
								disabled = function()
									return not fc().enabled or not fc().itemHighlights.betterThanEquipped
								end,
								get = function()
									return fc().itemHighlightCorners.betterThanEquipped
								end,
								set = function(_, value)
									fc().itemHighlightCorners.betterThanEquipped = value
								end,
								order = 6.75,
							},
							highlightBetterThanEquippedIcon = {
								type = "select",
								name = G_RLF.L["Indicator Icon"],
								desc = G_RLF.L["IndicatorIconDesc"],
								width = "normal",
								values = highlightIconValues,
								sorting = highlightIconSorting,
								hidden = function()
									return fc().itemHighlightStyles.betterThanEquipped ~= G_RLF.HighlightStyle.INDICATOR
								end,
								disabled = function()
									return not fc().enabled or not fc().itemHighlights.betterThanEquipped
								end,
								get = function()
									return fc().itemHighlightIcons.betterThanEquipped
								end,
								set = function(_, value)
									fc().itemHighlightIcons.betterThanEquipped = value
								end,
								order = 6.76,
							},
							hasTertiaryOrSocketDivider = {
								type = "header",
								name = "",
								order = 6.9,
							},
							hasTertiaryOrSocket = {
								type = "toggle",
								name = G_RLF.L["Highlight Items with Tertiary Stats or Sockets"],
								desc = G_RLF.L["HighlightTertiaryOrSocketDesc"],
								width = "double",
								get = function()
									return fc().itemHighlights.hasTertiaryOrSocket
								end,
								set = function(_, value)
									fc().itemHighlights.hasTertiaryOrSocket = value
								end,
								order = 7,
							},
							hasTertiaryOrSocketColor = {
								type = "color",
								name = G_RLF.L["Highlight Color"],
								desc = G_RLF.L["HighlightColorDesc"],
								width = "half",
								disabled = function()
									return not fc().enabled or not fc().itemHighlights.hasTertiaryOrSocket
								end,
								get = function()
									return unpack(fc().itemHighlightColors.hasTertiaryOrSocket)
								end,
								set = function(_, r, g, b)
									fc().itemHighlightColors.hasTertiaryOrSocket = { r, g, b }
								end,
								order = 8,
							},
							hasTertiaryOrSocketStyle = {
								type = "select",
								name = G_RLF.L["Highlight Style"],
								desc = G_RLF.L["HighlightStyleDesc"],
								width = "normal",
								values = highlightStyleValues,
								sorting = highlightStyleSorting,
								disabled = function()
									return not fc().enabled or not fc().itemHighlights.hasTertiaryOrSocket
								end,
								get = function()
									return fc().itemHighlightStyles.hasTertiaryOrSocket
								end,
								set = function(_, value)
									fc().itemHighlightStyles.hasTertiaryOrSocket = value
								end,
								order = 8.5,
							},
							hasTertiaryOrSocketCorner = {
								type = "select",
								name = G_RLF.L["Indicator Corner"],
								desc = G_RLF.L["IndicatorCornerDesc"],
								width = "normal",
								values = highlightCornerValues,
								sorting = highlightCornerSorting,
								hidden = function()
									return fc().itemHighlightStyles.hasTertiaryOrSocket
										~= G_RLF.HighlightStyle.INDICATOR
								end,
								disabled = function()
									return not fc().enabled or not fc().itemHighlights.hasTertiaryOrSocket
								end,
								get = function()
									return fc().itemHighlightCorners.hasTertiaryOrSocket
								end,
								set = function(_, value)
									fc().itemHighlightCorners.hasTertiaryOrSocket = value
								end,
								order = 8.75,
							},
							hasTertiaryOrSocketIcon = {
								type = "select",
								name = G_RLF.L["Indicator Icon"],
								desc = G_RLF.L["IndicatorIconDesc"],
								width = "normal",
								values = highlightIconValues,
								sorting = highlightIconSorting,
								hidden = function()
									return fc().itemHighlightStyles.hasTertiaryOrSocket
										~= G_RLF.HighlightStyle.INDICATOR
								end,
								disabled = function()
									return not fc().enabled or not fc().itemHighlights.hasTertiaryOrSocket
								end,
								get = function()
									return fc().itemHighlightIcons.hasTertiaryOrSocket
								end,
								set = function(_, value)
									fc().itemHighlightIcons.hasTertiaryOrSocket = value
								end,
								order = 8.76,
							},
							highlightQuestStarterDivider = {
								type = "header",
								name = "",
								order = 8.78,
							},
							highlightQuestStarter = {
								type = "toggle",
								name = G_RLF.L["Highlight Quest-Starting Items"],
								desc = G_RLF.L["HighlightQuestStarterDesc"],
								width = "double",
								get = function()
									return fc().itemHighlights.questStarter
								end,
								set = function(_, value)
									fc().itemHighlights.questStarter = value
								end,
								order = 8.8,
							},
							highlightQuestStarterColor = {
								type = "color",
								name = G_RLF.L["Highlight Color"],
								desc = G_RLF.L["HighlightColorDesc"],
								width = "half",
								disabled = function()
									return not fc().enabled or not fc().itemHighlights.questStarter
								end,
								get = function()
									return unpack(fc().itemHighlightColors.questStarter)
								end,
								set = function(_, r, g, b)
									fc().itemHighlightColors.questStarter = { r, g, b }
								end,
								order = 8.85,
							},
							highlightQuestStarterStyle = {
								type = "select",
								name = G_RLF.L["Highlight Style"],
								desc = G_RLF.L["HighlightStyleDesc"],
								width = "normal",
								values = highlightStyleValues,
								sorting = highlightStyleSorting,
								disabled = function()
									return not fc().enabled or not fc().itemHighlights.questStarter
								end,
								get = function()
									return fc().itemHighlightStyles.questStarter
								end,
								set = function(_, value)
									fc().itemHighlightStyles.questStarter = value
								end,
								order = 8.88,
							},
							highlightQuestStarterCorner = {
								type = "select",
								name = G_RLF.L["Indicator Corner"],
								desc = G_RLF.L["IndicatorCornerDesc"],
								width = "normal",
								values = highlightCornerValues,
								sorting = highlightCornerSorting,
								hidden = function()
									return fc().itemHighlightStyles.questStarter ~= G_RLF.HighlightStyle.INDICATOR
								end,
								disabled = function()
									return not fc().enabled or not fc().itemHighlights.questStarter
								end,
								get = function()
									return fc().itemHighlightCorners.questStarter
								end,
								set = function(_, value)
									fc().itemHighlightCorners.questStarter = value
								end,
								order = 8.89,
							},
							highlightQuestStarterIcon = {
								type = "select",
								name = G_RLF.L["Indicator Icon"],
								desc = G_RLF.L["IndicatorIconDesc"],
								width = "normal",
								values = highlightIconValues,
								sorting = highlightIconSorting,
								hidden = function()
									return fc().itemHighlightStyles.questStarter ~= G_RLF.HighlightStyle.INDICATOR
								end,
								disabled = function()
									return not fc().enabled or not fc().itemHighlights.questStarter
								end,
								get = function()
									return fc().itemHighlightIcons.questStarter
								end,
								set = function(_, value)
									fc().itemHighlightIcons.questStarter = value
								end,
								order = 8.9,
							},
							highlightQuestDivider = {
								type = "header",
								name = "",
								order = 8.95,
							},
							highlightQuest = {
								type = "toggle",
								name = G_RLF.L["Highlight Quest Items"],
								desc = G_RLF.L["HighlightQuestDesc"],
								width = "double",
								get = function()
									return fc().itemHighlights.quest
								end,
								set = function(_, value)
									fc().itemHighlights.quest = value
								end,
								order = 9,
							},
							highlightQuestColor = {
								type = "color",
								name = G_RLF.L["Highlight Color"],
								desc = G_RLF.L["HighlightColorDesc"],
								width = "half",
								disabled = function()
									return not fc().enabled or not fc().itemHighlights.quest
								end,
								get = function()
									return unpack(fc().itemHighlightColors.quest)
								end,
								set = function(_, r, g, b)
									fc().itemHighlightColors.quest = { r, g, b }
								end,
								order = 10,
							},
							highlightQuestStyle = {
								type = "select",
								name = G_RLF.L["Highlight Style"],
								desc = G_RLF.L["HighlightStyleDesc"],
								width = "normal",
								values = highlightStyleValues,
								sorting = highlightStyleSorting,
								disabled = function()
									return not fc().enabled or not fc().itemHighlights.quest
								end,
								get = function()
									return fc().itemHighlightStyles.quest
								end,
								set = function(_, value)
									fc().itemHighlightStyles.quest = value
								end,
								order = 10.5,
							},
							highlightQuestCorner = {
								type = "select",
								name = G_RLF.L["Indicator Corner"],
								desc = G_RLF.L["IndicatorCornerDesc"],
								width = "normal",
								values = highlightCornerValues,
								sorting = highlightCornerSorting,
								hidden = function()
									return fc().itemHighlightStyles.quest ~= G_RLF.HighlightStyle.INDICATOR
								end,
								disabled = function()
									return not fc().enabled or not fc().itemHighlights.quest
								end,
								get = function()
									return fc().itemHighlightCorners.quest
								end,
								set = function(_, value)
									fc().itemHighlightCorners.quest = value
								end,
								order = 10.75,
							},
							highlightQuestIcon = {
								type = "select",
								name = G_RLF.L["Indicator Icon"],
								desc = G_RLF.L["IndicatorIconDesc"],
								width = "normal",
								values = highlightIconValues,
								sorting = highlightIconSorting,
								hidden = function()
									return fc().itemHighlightStyles.quest ~= G_RLF.HighlightStyle.INDICATOR
								end,
								disabled = function()
									return not fc().enabled or not fc().itemHighlights.quest
								end,
								get = function()
									return fc().itemHighlightIcons.quest
								end,
								set = function(_, value)
									fc().itemHighlightIcons.quest = value
								end,
								order = 10.76,
							},
							highlightTransmogDivider = {
								type = "header",
								name = "",
								order = 10.9,
							},
							highlightTransmog = {
								type = "toggle",
								name = G_RLF.L["Highlight New Transmog Items"],
								desc = G_RLF.L["HighlightTransmogDesc"],
								width = "double",
								get = function()
									return fc().itemHighlights.transmog
								end,
								set = function(_, value)
									fc().itemHighlights.transmog = value
								end,
								order = 11,
							},
							highlightTransmogColor = {
								type = "color",
								name = G_RLF.L["Highlight Color"],
								desc = G_RLF.L["HighlightColorDesc"],
								width = "half",
								disabled = function()
									return not fc().enabled or not fc().itemHighlights.transmog
								end,
								get = function()
									return unpack(fc().itemHighlightColors.transmog)
								end,
								set = function(_, r, g, b)
									fc().itemHighlightColors.transmog = { r, g, b }
								end,
								order = 12,
							},
							highlightTransmogStyle = {
								type = "select",
								name = G_RLF.L["Highlight Style"],
								desc = G_RLF.L["HighlightStyleDesc"],
								width = "normal",
								values = highlightStyleValues,
								sorting = highlightStyleSorting,
								disabled = function()
									return not fc().enabled or not fc().itemHighlights.transmog
								end,
								get = function()
									return fc().itemHighlightStyles.transmog
								end,
								set = function(_, value)
									fc().itemHighlightStyles.transmog = value
								end,
								order = 12.5,
							},
							highlightTransmogCorner = {
								type = "select",
								name = G_RLF.L["Indicator Corner"],
								desc = G_RLF.L["IndicatorCornerDesc"],
								width = "normal",
								values = highlightCornerValues,
								sorting = highlightCornerSorting,
								hidden = function()
									return fc().itemHighlightStyles.transmog ~= G_RLF.HighlightStyle.INDICATOR
								end,
								disabled = function()
									return not fc().enabled or not fc().itemHighlights.transmog
								end,
								get = function()
									return fc().itemHighlightCorners.transmog
								end,
								set = function(_, value)
									fc().itemHighlightCorners.transmog = value
								end,
								order = 12.75,
							},
							highlightTransmogIcon = {
								type = "select",
								name = G_RLF.L["Indicator Icon"],
								desc = G_RLF.L["IndicatorIconDesc"],
								width = "normal",
								values = highlightIconValues,
								sorting = highlightIconSorting,
								hidden = function()
									return fc().itemHighlightStyles.transmog ~= G_RLF.HighlightStyle.INDICATOR
								end,
								disabled = function()
									return not fc().enabled or not fc().itemHighlights.transmog
								end,
								get = function()
									return fc().itemHighlightIcons.transmog
								end,
								set = function(_, value)
									fc().itemHighlightIcons.transmog = value
								end,
								order = 12.76,
							},
						},
					},
					itemSounds = {
						type = "group",
						name = G_RLF.L["Item Loot Sounds"],
						inline = true,
						order = 4,
						args = {
							mounts = {
								type = "toggle",
								name = G_RLF.L["Play Sound for Mounts"],
								desc = G_RLF.L["PlaySoundForMountsDesc"],
								width = "double",
								get = function()
									return fc().sounds.mounts.enabled
								end,
								set = function(_, value)
									fc().sounds.mounts.enabled = value
								end,
								order = 1,
							},
							playSelectedMountSound = {
								type = "execute",
								name = CreateAtlasMarkup("common-icon-forwardarrow", 16, 16),
								desc = G_RLF.L["TestMountSoundDesc"],
								func = function()
									PlaySoundFile(fc().sounds.mounts.sound)
								end,
								disabled = function()
									return not fc().enabled
										or not fc().sounds.mounts.enabled
										or fc().sounds.mounts.sound == ""
								end,
								width = 0.35,
								order = 1.5,
							},
							mountSound = {
								type = "select",
								name = G_RLF.L["Mount Sound"],
								desc = G_RLF.L["MountSoundDesc"],
								values = soundOptionValues,
								get = function()
									return fc().sounds.mounts.sound
								end,
								set = function(_, value)
									fc().sounds.mounts.sound = value
								end,
								disabled = function()
									return not fc().enabled or not fc().sounds.mounts.enabled
								end,
								order = 2,
								width = "full",
							},
							legendary = {
								type = "toggle",
								name = G_RLF.L["Play Sound for Legendary Items"],
								desc = G_RLF.L["PlaySoundForLegendaryDesc"],
								width = "double",
								get = function()
									return fc().sounds.legendary.enabled
								end,
								set = function(_, value)
									fc().sounds.legendary.enabled = value
								end,
								order = 3,
							},
							playSelectedLegendarySound = {
								type = "execute",
								name = CreateAtlasMarkup("common-icon-forwardarrow", 16, 16),
								desc = G_RLF.L["TestLegendarySoundDesc"],
								func = function()
									PlaySoundFile(fc().sounds.legendary.sound)
								end,
								disabled = function()
									return not fc().enabled
										or not fc().sounds.legendary.enabled
										or fc().sounds.legendary.sound == ""
								end,
								width = 0.35,
								order = 3.5,
							},
							legendarySound = {
								type = "select",
								name = G_RLF.L["Legendary Sound"],
								desc = G_RLF.L["LegendarySoundDesc"],
								values = soundOptionValues,
								get = function()
									return fc().sounds.legendary.sound
								end,
								set = function(_, value)
									fc().sounds.legendary.sound = value
								end,
								disabled = function()
									return not fc().enabled or not fc().sounds.legendary.enabled
								end,
								order = 4,
								width = "full",
							},
							betterThanEquipped = {
								type = "toggle",
								name = G_RLF.L["Play Sound for Items Better Than Equipped"],
								desc = G_RLF.L["PlaySoundForBetterDesc"],
								width = "double",
								get = function()
									return fc().sounds.betterThanEquipped.enabled
								end,
								set = function(_, value)
									fc().sounds.betterThanEquipped.enabled = value
								end,
								order = 5,
							},
							playSelectedBetterThanEquippedSound = {
								type = "execute",
								name = CreateAtlasMarkup("common-icon-forwardarrow", 16, 16),
								desc = G_RLF.L["TestBetterThanEquippedSoundDesc"],
								func = function()
									PlaySoundFile(fc().sounds.betterThanEquipped.sound)
								end,
								disabled = function()
									return not fc().enabled
										or not fc().sounds.betterThanEquipped.enabled
										or fc().sounds.betterThanEquipped.sound == ""
								end,
								width = 0.35,
								order = 5.5,
							},
							betterThanEquippedSound = {
								type = "select",
								name = G_RLF.L["Better Than Equipped Sound"],
								desc = G_RLF.L["BetterThanEquippedSoundDesc"],
								values = soundOptionValues,
								get = function()
									return fc().sounds.betterThanEquipped.sound
								end,
								set = function(_, value)
									fc().sounds.betterThanEquipped.sound = value
								end,
								disabled = function()
									return not fc().enabled or not fc().sounds.betterThanEquipped.enabled
								end,
								order = 6,
								width = "full",
							},
							transmog = {
								type = "toggle",
								name = G_RLF.L["Play Sound for New Transmog Items"],
								desc = G_RLF.L["PlaySoundForTransmogDesc"],
								width = "double",
								get = function()
									return fc().sounds.transmog.enabled
								end,
								set = function(_, value)
									fc().sounds.transmog.enabled = value
								end,
								order = 7,
							},
							playSelectedTransmogSound = {
								type = "execute",
								name = CreateAtlasMarkup("common-icon-forwardarrow", 16, 16),
								desc = G_RLF.L["TestTransmogSoundDesc"],
								func = function()
									PlaySoundFile(fc().sounds.transmog.sound)
								end,
								disabled = function()
									return not fc().enabled
										or not fc().sounds.transmog.enabled
										or fc().sounds.transmog.sound == ""
								end,
								width = 0.35,
								order = 7.5,
							},
							transmogSound = {
								type = "select",
								name = G_RLF.L["Transmog Sound"],
								desc = G_RLF.L["TransmogSoundDesc"],
								values = soundOptionValues,
								get = function()
									return fc().sounds.transmog.sound
								end,
								set = function(_, value)
									fc().sounds.transmog.sound = value
								end,
								disabled = function()
									return not fc().enabled or not fc().sounds.transmog.enabled
								end,
								order = 8,
								width = "full",
							},
						},
					},
					itemStyleOverrides = {
						type = "group",
						name = G_RLF.L["Item Text Style Overrides"],
						inline = true,
						order = 5,
						args = {
							questStyleOverrideEnabled = {
								type = "toggle",
								name = G_RLF.L["Override Text Style for Quest Items"],
								desc = G_RLF.L["QuestItemStyleOverrideDesc"],
								width = "double",
								get = function()
									return fc().textStyleOverrides.quest.enabled
								end,
								set = function(_, value)
									fc().textStyleOverrides.quest.enabled = value
								end,
								order = 1,
							},
							questStyleOverrideColor = {
								type = "color",
								name = G_RLF.L["Quest Item Color Text"],
								desc = G_RLF.L["QuestItemColorTextDesc"],
								width = "double",
								hasAlpha = true,
								disabled = function()
									return not fc().enabled or not fc().textStyleOverrides.quest.enabled
								end,
								get = function()
									return unpack(fc().textStyleOverrides.quest.color)
								end,
								set = function(_, r, g, b, a)
									fc().textStyleOverrides.quest.color = { r, g, b, a }
								end,
								order = 2,
							},
						},
					},
					itemDenyList = {
						type = "group",
						name = G_RLF.L["Item Loot Deny List"],
						inline = true,
						order = 6,
						args = {
							ignoreItemIds = {
								type = "input",
								name = G_RLF.L["Ignore Item IDs"],
								desc = G_RLF.L["IgnoreItemIDsItemLootDesc"],
								multiline = true,
								width = "double",
								get = function()
									return table.concat(fc().ignoreItemIds, ", ")
								end,
								set = function(_, value)
									local ids = {}
									for id in value:gmatch("%d+") do
										table.insert(ids, tonumber(id))
									end
									fc().ignoreItemIds = ids
								end,
								order = 1,
							},
						},
					},
				},
			},
		},
	})
end

return {}
