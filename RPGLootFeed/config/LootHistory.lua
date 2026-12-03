---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

--- Build a frame's Loot History group. A frame follows the global loot history settings until it
--- overrides them; then it has its own copy of all of them.
--- @param id integer frame ID
--- @param order number position order within the parent group
--- @return table
function G_RLF.BuildLootHistoryFrameArgs(id, order)
	local args = G_RLF.BuildLootHistoryArgs({
		-- What the frame uses now: its own table when overriding, the global one otherwise.
		history = function()
			return G_RLF.DbAccessor:LootHistory(id)
		end,
		refresh = function()
			G_RLF.LootDisplay:RefreshLootHistory(id)
		end,
		locked = function()
			return not G_RLF.db.global.frames[id].lootHistory.override
		end,
	})
	-- Make room for the description and the override toggle above the shared controls.
	for _, arg in pairs(args) do
		arg.order = arg.order + 2
	end
	args.lootHistoryDesc = {
		type = "description",
		name = G_RLF.L["FrameLootHistoryDesc"],
		order = 0,
		fontSize = "medium",
	}
	args.override = {
		type = "toggle",
		name = G_RLF.L["Override Global Loot History Settings"],
		desc = G_RLF.L["OverrideGlobalLootHistorySettingsDesc"],
		width = "full",
		order = 1,
		get = function()
			return G_RLF.db.global.frames[id].lootHistory.override
		end,
		set = function(_, value)
			local own = G_RLF.db.global.frames[id].lootHistory
			if value then
				-- Start from what the frame uses today so nothing changes until edited.
				for key, current in pairs(G_RLF.db.global.lootHistory) do
					own[key] = current
				end
			end
			own.override = value
			G_RLF.LootDisplay:RefreshLootHistory(id)
		end,
	}
	return {
		type = "group",
		name = G_RLF.L["Loot History"],
		desc = G_RLF.L["FrameLootHistoryGroupDesc"],
		order = order,
		args = args,
	}
end
