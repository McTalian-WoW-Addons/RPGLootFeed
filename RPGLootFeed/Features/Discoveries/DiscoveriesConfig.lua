---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

--- Build the AceConfig options group for Discoveries on the given frame.
--- Called from the config system by function name.
---@param frameId integer
---@param order number
---@return table
function G_RLF.Discoveries:BuildConfigArgs(frameId, order)
	local function fc()
		return G_RLF.db.global.frames[frameId].features.discoveries
	end
	return {
		type = "group",
		name = G_RLF.L["Discoveries Config"],
		order = order,
		args = {
			enable = {
				type = "toggle",
				name = G_RLF.L["Enable Discoveries in Feed"],
				desc = G_RLF.L["EnableDiscoveriesDesc"],
				width = "double",
				get = function()
					return fc().enabled
				end,
				set = function(_, value)
					fc().enabled = value
					G_RLF.DbAccessor:UpdateFeatureModuleState("discoveries")
					G_RLF.LootDisplay:RefreshSampleRowsIfShown()
				end,
				order = 1,
			},
			discoveryOptions = {
				type = "group",
				name = G_RLF.L["Discovery Options"],
				inline = true,
				order = 2,
				disabled = function()
					return not fc().enabled
				end,
				args = {
					backgroundOverride = G_RLF.ConfigCommon.CreateFeatureBackgroundOverrideGroup({
						frameId = frameId,
						featureKey = "discoveries",
						order = 0.75,
						isFeatureEnabled = function()
							return fc().enabled
						end,
					}),
					showIcon = {
						type = "toggle",
						name = G_RLF.L["Show Discovery Icon"],
						desc = G_RLF.L["ShowDiscoveryIconDesc"],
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
						name = G_RLF.L["Discoveries Text Color"],
						desc = G_RLF.L["DiscoveriesTextColorDesc"],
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
