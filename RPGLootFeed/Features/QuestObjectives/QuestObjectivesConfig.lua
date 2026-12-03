---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

--- Build the AceConfig options group for Quest Objectives on the given frame.
--- Called from the config system by function name.
---@param frameId integer
---@param order number
---@return table
function G_RLF.QuestObjectives:BuildConfigArgs(frameId, order)
	local function fc()
		return G_RLF.db.global.frames[frameId].features.questObjectives
	end
	return {
		type = "group",
		name = G_RLF.L["Quest Objectives Config"],
		order = order,
		args = {
			enable = {
				type = "toggle",
				name = G_RLF.L["Enable Quest Objectives in Feed"],
				desc = G_RLF.L["EnableQuestObjectivesDesc"],
				width = "double",
				get = function()
					return fc().enabled
				end,
				set = function(_, value)
					fc().enabled = value
					G_RLF.DbAccessor:UpdateFeatureModuleState("questObjectives")
					G_RLF.LootDisplay:RefreshSampleRowsIfShown()
				end,
				order = 1,
			},
			questObjectiveOptions = {
				type = "group",
				name = G_RLF.L["Quest Objective Options"],
				inline = true,
				order = 2,
				disabled = function()
					return not fc().enabled
				end,
				args = {
					backgroundOverride = G_RLF.ConfigCommon.CreateFeatureBackgroundOverrideGroup({
						frameId = frameId,
						featureKey = "questObjectives",
						order = 0.75,
						isFeatureEnabled = function()
							return fc().enabled
						end,
					}),
					showCompleted = {
						type = "toggle",
						name = G_RLF.L["Show Objective Complete"],
						desc = G_RLF.L["ShowObjectiveCompleteDesc"],
						width = "double",
						get = function()
							return fc().showCompleted
						end,
						set = function(_, value)
							fc().showCompleted = value
						end,
						order = 0.6,
					},
					showIcon = {
						type = "toggle",
						name = G_RLF.L["Show Quest Objective Icon"],
						desc = G_RLF.L["ShowQuestObjectiveIconDesc"],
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
					textColor = {
						type = "color",
						name = G_RLF.L["Quest Objectives Text Color"],
						desc = G_RLF.L["QuestObjectivesTextColorDesc"],
						hasAlpha = true,
						width = "double",
						get = function()
							return unpack(fc().textColor)
						end,
						set = function(_, r, g, b, a)
							fc().textColor = { r, g, b, a }
						end,
						order = 1,
					},
				},
			},
		},
	}
end

return {}
