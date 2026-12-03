---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

local General = {}

G_RLF.options.args.general = {
	type = "group",
	handler = General,
	name = G_RLF.L["General"],
	desc = G_RLF.L["GeneralDesc1.32"],
	order = 1,
	args = {
		quickActions = {
			type = "group",
			inline = true,
			name = G_RLF.L["Quick Actions"],
			order = 1,
			args = {
				testMode = {
					type = "execute",
					name = G_RLF.L["Toggle Test Mode"],
					func = function()
						local TestMode = G_RLF.RLF:GetModule(G_RLF.SupportModule.TestMode) --[[@as RLF_TestMode]]
						TestMode:ToggleTestMode()
					end,
					order = 1,
				},
				clearRows = {
					type = "execute",
					name = G_RLF.L["Clear rows"],
					func = function()
						G_RLF.LootDisplay:HideLoot()
					end,
					order = 2,
				},
				lootHistory = {
					type = "execute",
					name = G_RLF.L["Toggle Loot History"],
					func = function()
						G_RLF.HistoryService:ToggleHistoryFrame()
					end,
					order = 3,
				},
			},
		},
		showMinimapIcon = {
			type = "toggle",
			name = G_RLF.L["Show Minimap Icon"],
			desc = G_RLF.L["ShowMinimapIconDesc"],
			width = "double",
			get = function()
				return not G_RLF.db.global.minimap.hide
			end,
			set = function(info, value)
				G_RLF.db.global.minimap.hide = not value
				if G_RLF.db.global.minimap.hide then
					G_RLF.DBIcon:Hide(addonName)
				else
					G_RLF.DBIcon:Show(addonName)
				end
			end,
			order = 2,
		},
	},
}

G_RLF.options.args.feedOptions = {
	type = "group",
	handler = General,
	name = G_RLF.L["Feed Options"],
	order = 1.1,
	args = {
		showOneQuantity = {
			type = "toggle",
			name = G_RLF.L["Show '1' Quantity"],
			desc = G_RLF.L["ShowOneQuantityDesc"],
			width = "double",
			get = function(info, value)
				return G_RLF.db.global.misc.showOneQuantity
			end,
			set = function(info, value)
				G_RLF.db.global.misc.showOneQuantity = value
				G_RLF.LootDisplay:RefreshSampleRowsIfShown()
			end,
			order = 1,
		},
		hideAllIcons = {
			type = "toggle",
			name = G_RLF.L["Hide All Icons"],
			desc = G_RLF.L["HideAllIconsDesc"],
			width = "double",
			get = function(info, value)
				return G_RLF.db.global.misc.hideAllIcons
			end,
			set = function(info, value)
				G_RLF.db.global.misc.hideAllIcons = value
				G_RLF.LootDisplay:RefreshSampleRowsIfShown()
			end,
			order = 2,
		},
		showBagBankCounts = {
			type = "toggle",
			name = G_RLF.L["Show Bag and Bank Counts"],
			desc = G_RLF.L["ShowBagBankCountsDesc"],
			width = "double",
			get = function(info, value)
				return G_RLF.db.global.misc.showBagBankCounts
			end,
			set = function(info, value)
				G_RLF.db.global.misc.showBagBankCounts = value
				G_RLF.LootDisplay:RefreshSampleRowsIfShown()
			end,
			order = 3,
		},
		bagBankCountsLegend = {
			type = "description",
			name = function()
				local api = G_RLF.WoWAPI.ItemLoot
				local size = 20
				local legend = G_RLF.L["BagBankCountsLegend"]:format(
					"|TInterface/AddOns/RPGLootFeed/Icons/BagCount:" .. size .. ":" .. size .. "|t",
					"|TInterface/AddOns/RPGLootFeed/Icons/BankCount:" .. size .. ":" .. size .. "|t"
				)
				if api.HasAtlas("warbands-icon") then
					legend = legend
						.. "    "
						.. G_RLF.L["BagBankCountsLegendWarband"]:format(
							api.CreateAtlasMarkup("warbands-icon", size, size)
						)
				end
				return legend .. "\n"
			end,
			hidden = function()
				return not G_RLF.db.global.misc.showBagBankCounts
			end,
			width = "double",
			order = 3.1,
		},
	},
}

--- Build the loot history option args. The global Loot History page and each frame's Loot History
--- group share them: both edit a table of the same shape.
---@param opts table
---  history: function returning the table being edited (the one the controls read and write);
---  refresh: function run after a setting that changes what is on screen;
---  locked: optional function; true makes every control read-only (a frame that does not override)
---@return table args
function G_RLF.BuildLootHistoryArgs(opts)
	local L = G_RLF.L
	local history, refresh = opts.history, opts.refresh
	local function locked()
		return opts.locked ~= nil and opts.locked() or false
	end
	local function off()
		return locked() or not history().enabled
	end
	local function tabOff()
		return off() or history().hideTab
	end
	local function wheelOff()
		return off() or not history().enableScrollWheelActivation
	end
	local function doubleOff()
		return wheelOff() or not history().scrollWheelDoubleScrollMode
	end
	local function set(key, after)
		return function(_, value)
			history()[key] = value
			if after then
				after()
			end
		end
	end
	local function get(key)
		return function()
			return history()[key]
		end
	end
	local function toggle(key, name, desc, order, disabled, after)
		return {
			type = "toggle",
			name = L[name],
			desc = L[desc],
			width = "double",
			disabled = disabled,
			get = get(key),
			set = set(key, after),
			order = order,
		}
	end
	local function range(key, name, desc, order, min, max, disabled, after)
		return {
			type = "range",
			name = L[name],
			desc = L[desc],
			disabled = disabled,
			min = min,
			max = max,
			step = 1,
			get = get(key),
			set = set(key, after),
			order = order,
		}
	end

	return {
		enableLootHistory = {
			type = "toggle",
			name = L["Enable Loot History"],
			desc = L["EnableLootHistoryDesc"],
			disabled = locked,
			get = get("enabled"),
			set = set("enabled", refresh),
			order = 1,
		},
		lootHistorySize = range("historyLimit", "Loot History Size", "LootHistorySizeDesc", 2, 1, 1000, off),
		hideLootHistoryTab = toggle("hideTab", "Hide Loot History Tab", "HideLootHistoryTabDesc", 3, off, refresh),
		tabFreePosition = toggle(
			"tabFreePosition",
			"Free Position Loot History Tab",
			"FreePositionLootHistoryTabDesc",
			4,
			tabOff,
			refresh
		),
		tabSize = range("tabSize", "Loot History Tab Size", "LootHistoryTabSizeDesc", 5, 8, 64, tabOff, refresh),
		tabXOffset = range(
			"tabXOffset",
			"Loot History Tab X Offset",
			"LootHistoryTabXOffsetDesc",
			6,
			-3000,
			3000,
			tabOff,
			refresh
		),
		tabYOffset = range(
			"tabYOffset",
			"Loot History Tab Y Offset",
			"LootHistoryTabYOffsetDesc",
			7,
			-3000,
			3000,
			tabOff,
			refresh
		),
		enableScrollWheelActivation = toggle(
			"enableScrollWheelActivation",
			"Enable Scroll Wheel History Activation",
			"EnableScrollWheelActivationDesc",
			8,
			off,
			refresh
		),
		scrollWheelDoubleScrollMode = toggle(
			"scrollWheelDoubleScrollMode",
			"Double Scroll Required",
			"DoubleScrollRequiredDesc",
			9,
			wheelOff
		),
		scrollWheelDoubleScrollThreshold = {
			type = "select",
			name = L["Scroll Window (ms)"],
			desc = L["ScrollWindowDesc"],
			disabled = doubleOff,
			values = {
				[500] = L["500 ms"],
				[1000] = L["1000 ms"],
				[1500] = L["1500 ms"],
				[2000] = L["2000 ms"],
				[3000] = L["3000 ms"],
			},
			sorting = { 500, 1000, 1500, 2000, 3000 },
			get = get("scrollWheelDoubleScrollThreshold"),
			set = set("scrollWheelDoubleScrollThreshold"),
			order = 10,
		},
		scrollWheelTargetWidth = range(
			"scrollWheelTargetWidth",
			"Scroll Wheel Target Width",
			"ScrollWheelTargetWidthDesc",
			11,
			0,
			1000,
			wheelOff,
			refresh
		),
		scrollWheelTargetHeight = range(
			"scrollWheelTargetHeight",
			"Scroll Wheel Target Height",
			"ScrollWheelTargetHeightDesc",
			12,
			0,
			1000,
			wheelOff,
			refresh
		),
		showScrollTargetBorderOnHover = toggle(
			"showScrollTargetBorderOnHover",
			"Show Border on Hover",
			"ShowScrollTargetBorderOnHoverDesc",
			13,
			wheelOff,
			refresh
		),
		scrollWheelTargetAnchor = {
			type = "select",
			name = L["Scroll Wheel Target Anchor"],
			desc = L["ScrollWheelTargetAnchorDesc"],
			disabled = wheelOff,
			values = {
				["CENTER"] = L["Center"],
				["TOP"] = L["Top"],
				["BOTTOM"] = L["Bottom"],
				["LEFT"] = L["Left"],
				["RIGHT"] = L["Right"],
				["TOPLEFT"] = L["Top Left"],
				["TOPRIGHT"] = L["Top Right"],
				["BOTTOMLEFT"] = L["Bottom Left"],
				["BOTTOMRIGHT"] = L["Bottom Right"],
			},
			sorting = {
				"CENTER",
				"TOP",
				"BOTTOM",
				"LEFT",
				"RIGHT",
				"TOPLEFT",
				"TOPRIGHT",
				"BOTTOMLEFT",
				"BOTTOMRIGHT",
			},
			get = get("scrollWheelTargetAnchor"),
			set = set("scrollWheelTargetAnchor", refresh),
			order = 14,
		},
		scrollWheelTargetXOffset = range(
			"scrollWheelTargetXOffset",
			"Scroll Wheel Target X Offset",
			"ScrollWheelTargetXOffsetDesc",
			15,
			-1000,
			1000,
			wheelOff,
			refresh
		),
		scrollWheelTargetYOffset = range(
			"scrollWheelTargetYOffset",
			"Scroll Wheel Target Y Offset",
			"ScrollWheelTargetYOffsetDesc",
			16,
			-1000,
			1000,
			wheelOff,
			refresh
		),
	}
end

G_RLF.options.args.lootHistory = {
	type = "group",
	handler = General,
	name = G_RLF.L["Loot History"],
	order = 1.2,
	args = G_RLF.BuildLootHistoryArgs({
		history = function()
			return G_RLF.db.global.lootHistory
		end,
		-- Frames that follow the global settings pick the change up; frames that override keep theirs.
		refresh = function()
			G_RLF.LootDisplay:RefreshLootHistory()
		end,
	}),
}

G_RLF.options.args.tooltipOptions = {
	type = "group",
	handler = General,
	name = G_RLF.L["Tooltip Options"],
	order = 1.3,
	args = {
		tooltipInteractionsWarning = {
			type = "description",
			name = "|cFFFFAA00" .. G_RLF.L["DisableAllInteractionFeatureWarning"] .. "|r", -- nocheck
			order = 0.5,
			hidden = function()
				return not G_RLF.db.global.interactions.disableAllInteraction
			end,
		},
		enableTooltip = {
			type = "toggle",
			name = G_RLF.L["Enable Item/Currency Tooltips"],
			desc = G_RLF.L["EnableTooltipsDesc"],
			width = "double",
			disabled = function()
				return G_RLF.db.global.interactions.disableAllInteraction
			end,
			get = function(info, value)
				return G_RLF.db.global.tooltips.hover.enabled
			end,
			set = function(info, value)
				G_RLF.db.global.tooltips.hover.enabled = value
			end,
			order = 1,
		},
		onlyShiftOnEnter = {
			type = "toggle",
			name = G_RLF.L["Show only when SHIFT is held"],
			desc = G_RLF.L["OnlyShiftOnEnterDesc"],
			width = "double",
			disabled = function()
				return not G_RLF.db.global.tooltips.hover.enabled
			end,
			get = function(info, value)
				return G_RLF.db.global.tooltips.hover.onShift
			end,
			set = function(info, value)
				G_RLF.db.global.tooltips.hover.onShift = value
			end,
			order = 2,
		},
	},
}

G_RLF.options.args.interactions = {
	type = "group",
	handler = General,
	name = G_RLF.L["Interactions"],
	desc = G_RLF.L["InteractionsDesc"],
	order = 1.4,
	args = {
		disableAllInteraction = {
			type = "toggle",
			name = G_RLF.L["Disable All Interaction With Rows"],
			desc = G_RLF.L["DisableAllInteractionDesc"],
			width = "double",
			get = function()
				return G_RLF.db.global.interactions.disableAllInteraction
			end,
			set = function(info, value)
				if value then
					if G_RLF.db.global.interactions.disableAllInteraction then
						-- Already on, so the checkbox on screen was stale: nothing to confirm, redraw it.
						G_RLF:NotifyChange(addonName)
						return
					end
					G_RLF.ConfirmDialog:Show({
						text = G_RLF.L["DisableAllInteractionConfirm"],
						acceptText = G_RLF.L["DisableAllInteractionConfirmAccept"],
						cancelText = G_RLF.L["DisableAllInteractionConfirmCancel"],
						onAccept = function()
							G_RLF.db.global.interactions.disableAllInteraction = true
							G_RLF.LootDisplay:OnDisableAllInteractionChange()
							-- The checkbox was redrawn unchecked when the dialog opened.
							G_RLF:NotifyChange(addonName)
						end,
						onCancel = function()
							G_RLF:NotifyChange(addonName)
						end,
					})
				else
					G_RLF.db.global.interactions.disableAllInteraction = false
					G_RLF.LootDisplay:OnDisableAllInteractionChange()
				end
			end,
			order = 1,
		},
		disableMouseInCombat = {
			type = "toggle",
			name = G_RLF.L["Disable Mouse Interactions In Combat"],
			desc = G_RLF.L["DisableMouseInCombatDesc"],
			width = "double",
			disabled = function()
				return G_RLF.db.global.interactions.disableAllInteraction
			end,
			get = function()
				return G_RLF.db.global.interactions.disableMouseInCombat
			end,
			set = function(info, value)
				G_RLF.db.global.interactions.disableMouseInCombat = value
				G_RLF.LootDisplay:OnPlayerCombatChange()
			end,
			order = 2,
		},
		pinOnHover = {
			type = "toggle",
			name = G_RLF.L["Lock Row Position On Hover"],
			desc = G_RLF.L["LockRowPositionOnHoverDesc"],
			width = "double",
			disabled = function()
				return G_RLF.db.global.interactions.disableAllInteraction
			end,
			get = function()
				return G_RLF.db.global.interactions.pinOnHover
			end,
			set = function(info, value)
				G_RLF.db.global.interactions.pinOnHover = value
				G_RLF.LootDisplay:UpdateAllInteractions()
			end,
			order = 3,
		},
		itemClicks = {
			type = "toggle",
			name = G_RLF.L["Item Clicks"],
			desc = G_RLF.L["ItemClicksDesc"],
			width = "double",
			disabled = function()
				return G_RLF.db.global.interactions.disableAllInteraction
			end,
			get = function()
				return G_RLF.db.global.interactions.itemClicks
			end,
			set = function(info, value)
				G_RLF.db.global.interactions.itemClicks = value
				G_RLF.LootDisplay:UpdateAllInteractions()
			end,
			order = 4,
		},
		rightClickDismiss = {
			type = "toggle",
			name = G_RLF.L["Right Click To Dismiss"],
			desc = G_RLF.L["RightClickToDismissDesc"],
			width = "double",
			disabled = function()
				return G_RLF.db.global.interactions.disableAllInteraction
			end,
			get = function()
				return G_RLF.db.global.interactions.rightClickDismiss
			end,
			set = function(info, value)
				G_RLF.db.global.interactions.rightClickDismiss = value
				G_RLF.LootDisplay:UpdateAllInteractions()
			end,
			order = 5,
		},
		rollButtons = {
			type = "toggle",
			name = G_RLF.L["Roll Buttons"],
			desc = G_RLF.L["RollButtonsDesc"],
			width = "double",
			disabled = function()
				return G_RLF.db.global.interactions.disableAllInteraction
			end,
			get = function()
				return G_RLF.db.global.interactions.rollButtons
			end,
			set = function(info, value)
				G_RLF.db.global.interactions.rollButtons = value
				G_RLF.LootDisplay:UpdateAllInteractions()
			end,
			order = 6,
		},
	},
}

return General
