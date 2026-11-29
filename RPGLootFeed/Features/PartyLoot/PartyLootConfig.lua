---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

--- The sections of the Party Loot options that get their own page in the left-hand tree,
--- the way Item Loot's do.
local TREE_SECTIONS = {
	"backgroundOverride",
	"partyQualityFilter",
	"partyDenyList",
}

--- Turn the built Party Loot group into a tree; see ConfigCommon.LiftSectionsIntoTree.
---@param group table
---@return table
local function liftSectionsIntoTree(group)
	return G_RLF.ConfigCommon.LiftSectionsIntoTree(group, "partyLootOptions", TREE_SECTIONS)
end

--- Build the AceConfig options group for Party Loot on the given frame.
--- Called from the config system by function name.
---@param frameId integer
---@param order number
---@return table
function G_RLF.PartyLoot:BuildConfigArgs(frameId, order)
	local function fc()
		return G_RLF.db.global.frames[frameId].features.partyLoot
	end
	return liftSectionsIntoTree({
		type = "group",
		name = G_RLF.L["Party Loot Config"],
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
			enablePartyLoot = {
				type = "toggle",
				name = G_RLF.L["Enable Party Loot in Feed"],
				desc = G_RLF.L["EnablePartyLootDesc"],
				width = "double",
				get = function()
					return fc().enabled
				end,
				set = function(_, value)
					fc().enabled = value
					G_RLF.DbAccessor:UpdateFeatureModuleState("partyLoot")
					G_RLF.LootDisplay:RefreshSampleRowsIfShown()
				end,
				order = 1,
			},
			partyLootOptions = {
				type = "group",
				inline = true,
				name = G_RLF.L["Party Loot Options"],
				disabled = function()
					return not fc().enabled
				end,
				order = 2,
				args = {
					backgroundOverride = G_RLF.ConfigCommon.CreateFeatureBackgroundOverrideGroup({
						frameId = frameId,
						featureKey = "partyLoot",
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
					showPartyAvatar = {
						type = "toggle",
						name = G_RLF.L["Show Party Avatar"],
						desc = G_RLF.L["ShowPartyAvatarDesc"],
						width = "double",
						get = function()
							return fc().enablePartyAvatar
						end,
						set = function(_, value)
							fc().enablePartyAvatar = value
						end,
						order = 1,
					},
					hideServerNames = {
						type = "toggle",
						name = G_RLF.L["Hide Server Names"],
						desc = G_RLF.L["HideServerNamesDesc"],
						width = "double",
						get = function()
							return fc().hideServerNames
						end,
						set = function(_, value)
							fc().hideServerNames = value
						end,
						order = 1.5,
					},
					partyQualityFilter = {
						type = "group",
						name = G_RLF.L["Party Quality Filter"],
						inline = true,
						order = 5,
						args = {
							minimumHeader = {
								type = "header",
								name = G_RLF.L["Party Header Minimum"],
								order = 1,
							},
							minQuality = {
								type = "range",
								dialogControl = "RLF_QualitySlider",
								width = "full",
								name = G_RLF.L["Minimum Item Quality"],
								desc = G_RLF.L["PartyMinQualityDesc"],
								min = 0,
								max = 5,
								step = 1,
								get = function()
									return fc().minQuality
								end,
								set = function(_, value)
									fc().minQuality = value
								end,
								order = 2,
							},
							raidHeader = {
								type = "header",
								name = G_RLF.L["Party Header Raids"],
								order = 3,
							},
							raidOverrideEnabled = {
								type = "toggle",
								name = G_RLF.L["Different Minimum in Raids"],
								desc = G_RLF.L["PartyRaidOverrideDesc"],
								width = "double",
								get = function()
									return fc().raidOverride.enabled
								end,
								set = function(_, value)
									fc().raidOverride.enabled = value
								end,
								order = 4,
							},
							raidOverrideMinQuality = {
								type = "range",
								dialogControl = "RLF_QualitySlider",
								width = "full",
								name = G_RLF.L["Raid Minimum Quality"],
								desc = G_RLF.L["PartyMinQualityDesc"],
								min = 0,
								max = 5,
								step = 1,
								disabled = function()
									return not fc().raidOverride.enabled
								end,
								get = function()
									return fc().raidOverride.minQuality
								end,
								set = function(_, value)
									fc().raidOverride.minQuality = value
								end,
								order = 5,
							},
							instanceHeader = {
								type = "header",
								name = G_RLF.L["Party Header Instances"],
								order = 6,
							},
							instanceOverrideEnabled = {
								type = "toggle",
								name = G_RLF.L["Different Minimum in Instances"],
								desc = G_RLF.L["PartyInstanceOverrideDesc"],
								width = "double",
								get = function()
									return fc().instanceOverride.enabled
								end,
								set = function(_, value)
									fc().instanceOverride.enabled = value
								end,
								order = 7,
							},
							instanceOverrideMinQuality = {
								type = "range",
								dialogControl = "RLF_QualitySlider",
								width = "full",
								name = G_RLF.L["Instance Minimum Quality"],
								desc = G_RLF.L["PartyMinQualityDesc"],
								min = 0,
								max = 5,
								step = 1,
								disabled = function()
									return not fc().instanceOverride.enabled
								end,
								get = function()
									return fc().instanceOverride.minQuality
								end,
								set = function(_, value)
									fc().instanceOverride.minQuality = value
								end,
								order = 8,
							},
							materialsHeader = {
								type = "header",
								name = G_RLF.L["Party Header Materials"],
								order = 9,
							},
							alwaysShowCraftingMaterials = {
								type = "toggle",
								name = G_RLF.L["Always Show Crafting Materials"],
								desc = G_RLF.L["AlwaysShowCraftingMaterialsDesc"],
								width = "double",
								get = function()
									return fc().alwaysShowCraftingMaterials
								end,
								set = function(_, value)
									fc().alwaysShowCraftingMaterials = value
								end,
								order = 10,
							},
						},
					},
					partyDenyList = {
						type = "group",
						name = G_RLF.L["Party Loot Deny List"],
						inline = true,
						order = 6,
						args = {
							ignoreItemIds = {
								type = "input",
								name = G_RLF.L["Ignore Item IDs"],
								desc = G_RLF.L["IgnoreItemIDsDesc"],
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
								order = 5,
							},
						},
					},
				},
			},
		},
	})
end

return {}
