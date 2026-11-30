---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

--- Build the AceConfig options group for Summaries on the given frame.
--- Called from the config system by function name.
---@param frameId integer
---@param order number
---@return table
function G_RLF.Summaries:BuildConfigArgs(frameId, order)
	local function fc()
		return G_RLF.db.global.frames[frameId].features.summaries
	end
	local function off()
		return not fc().enabled
	end
	return {
		type = "group",
		name = G_RLF.L["Summaries Config"],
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
			enableSummaries = {
				type = "toggle",
				name = G_RLF.L["Enable Summaries in Feed"],
				desc = G_RLF.L["EnableSummariesDesc"],
				width = "double",
				get = function()
					return fc().enabled
				end,
				set = function(_, value)
					fc().enabled = value
					G_RLF.DbAccessor:UpdateFeatureModuleState("summaries")
					G_RLF.LootDisplay:RefreshSampleRowsIfShown()
				end,
				order = 1,
			},
			summariesOptions = {
				type = "group",
				inline = true,
				name = G_RLF.L["Summaries Options"],
				disabled = off,
				order = 2,
				args = {
					backgroundOverride = G_RLF.ConfigCommon.CreateFeatureBackgroundOverrideGroup({
						frameId = frameId,
						featureKey = "summaries",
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
							return off() or G_RLF.db.global.misc.hideAllIcons
						end,
						get = function()
							return fc().enableIcon
						end,
						set = function(_, value)
							fc().enableIcon = value
							G_RLF.LootDisplay:RefreshSampleRowsIfShown()
						end,
						order = 1,
					},
					duration = {
						type = "range",
						name = G_RLF.L["Show Summary Rows For"],
						desc = G_RLF.L["SummaryDurationDesc"],
						min = 0,
						max = 60,
						step = 1,
						width = "double",
						get = function()
							return fc().duration
						end,
						set = function(_, value)
							fc().duration = value
						end,
						order = 1.5,
					},
					junk = {
						type = "group",
						inline = true,
						name = G_RLF.L["Junk Summary"],
						order = 2,
						args = {
							junkEnabled = {
								type = "toggle",
								name = G_RLF.L["Show a Junk Summary"],
								desc = G_RLF.L["JunkSummaryDesc"],
								width = "double",
								get = function()
									return fc().junk.enabled
								end,
								set = function(_, value)
									fc().junk.enabled = value
									G_RLF.LootDisplay:RefreshSampleRowsIfShown()
								end,
								order = 1,
							},
							junkUseVendor = {
								type = "toggle",
								name = G_RLF.L["Use the Vendor Addon's Lists"],
								desc = function()
									if
										G_RLF.Summaries.summariesApi
										and G_RLF.Summaries.summariesApi.IsVendorAvailable()
									then
										return G_RLF.L["JunkUseVendorDescInstalled"]
									end
									return G_RLF.L["JunkUseVendorDescMissing"]
								end,
								width = "double",
								disabled = function()
									return not fc().junk.enabled
										or not (
											G_RLF.Summaries.summariesApi
											and G_RLF.Summaries.summariesApi.IsVendorAvailable()
										)
								end,
								get = function()
									return fc().junk.useVendor
								end,
								set = function(_, value)
									fc().junk.useVendor = value
									G_RLF.LootDisplay:RefreshSampleRowsIfShown()
								end,
								order = 1.5,
							},
							junkShowItemCount = {
								type = "toggle",
								name = G_RLF.L["Show the Number of Junk Items"],
								desc = G_RLF.L["JunkShowItemCountDesc"],
								width = "double",
								disabled = function()
									return not fc().junk.enabled
								end,
								get = function()
									return fc().junk.showItemCount
								end,
								set = function(_, value)
									fc().junk.showItemCount = value
									G_RLF.LootDisplay:RefreshSampleRowsIfShown()
								end,
								order = 2,
							},
						},
					},
					bagSpace = {
						type = "group",
						inline = true,
						name = G_RLF.L["Bag Space"],
						order = 3,
						args = {
							bagEnabled = {
								type = "toggle",
								name = G_RLF.L["Warn When Bags Are Filling Up"],
								desc = G_RLF.L["BagSpaceWarningDesc"],
								width = "double",
								get = function()
									return fc().bagSpace.enabled
								end,
								set = function(_, value)
									fc().bagSpace.enabled = value
									G_RLF.LootDisplay:RefreshSampleRowsIfShown()
								end,
								order = 1,
							},
							percentWarn = {
								type = "range",
								name = G_RLF.L["First Warning At"],
								desc = G_RLF.L["BagPercentWarnDesc"],
								min = 50,
								max = 99,
								step = 1,
								width = "double",
								disabled = function()
									return not fc().bagSpace.enabled
								end,
								get = function()
									return fc().bagSpace.percentWarn
								end,
								set = function(_, value)
									local bags = fc().bagSpace
									bags.percentWarn = value
									-- The stronger warning stays at or above the first.
									if bags.percentUrgent < value then
										bags.percentUrgent = value
									end
								end,
								order = 2,
							},
							percentUrgent = {
								type = "range",
								name = G_RLF.L["Stronger Warning At"],
								desc = G_RLF.L["BagPercentUrgentDesc"],
								min = 50,
								max = 99,
								step = 1,
								width = "double",
								disabled = function()
									return not fc().bagSpace.enabled
								end,
								get = function()
									return fc().bagSpace.percentUrgent
								end,
								set = function(_, value)
									local bags = fc().bagSpace
									bags.percentUrgent = value
									if bags.percentWarn > value then
										bags.percentWarn = value
									end
								end,
								order = 3,
							},
							freeSlotsBelow = {
								type = "range",
								name = G_RLF.L["Warn When Fewer Slots Are Free Than"],
								desc = G_RLF.L["BagFreeSlotsBelowDesc"],
								min = 0,
								max = 30,
								step = 1,
								width = "double",
								disabled = function()
									return not fc().bagSpace.enabled
								end,
								get = function()
									return fc().bagSpace.freeSlotsBelow
								end,
								set = function(_, value)
									fc().bagSpace.freeSlotsBelow = value
								end,
								order = 4,
							},
						},
					},
				},
			},
		},
	}
end

return {}
