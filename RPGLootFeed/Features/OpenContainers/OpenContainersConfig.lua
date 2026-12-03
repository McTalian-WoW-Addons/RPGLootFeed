---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

local OpenContainersConfig = {}

local settings = G_RLF.ModuleSettings:Get("openContainers")

local function module()
	return G_RLF.RLF:GetModule(G_RLF.SupportModule.OpenContainers) --[[@as RLF_OpenContainers]]
end

---@return RLF_ConfigOpenContainers
local function cfg()
	return settings:Global()
end

settings:AddOptions({
	type = "group",
	handler = OpenContainersConfig,
	name = G_RLF.L["Open Containers"],
	desc = G_RLF.L["OpenContainersDesc"],
	order = 3,
	args = {
		unsupported = {
			type = "description",
			name = G_RLF.L["OpenContainersUnsupported"],
			fontSize = "medium",
			hidden = function()
				return module():IsSupported()
			end,
			order = 0,
		},
		enabled = {
			type = "toggle",
			name = G_RLF.L["Enable Open Containers"],
			desc = G_RLF.L["EnableOpenContainersDesc"],
			width = "full",
			disabled = function()
				return not module():IsSupported()
			end,
			get = function()
				return cfg().enabled
			end,
			set = function(_, value)
				cfg().enabled = value
				module():Refresh()
			end,
			order = 1,
		},
		minFreeSlots = {
			type = "range",
			name = G_RLF.L["Minimum Free Bag Slots"],
			desc = G_RLF.L["MinimumFreeBagSlotsDesc"],
			min = 0,
			max = 20,
			step = 1,
			get = function()
				return cfg().minFreeSlots
			end,
			set = function(_, value)
				cfg().minFreeSlots = value
			end,
			order = 2,
		},
		lists = {
			type = "group",
			inline = true,
			name = G_RLF.L["Item Lists"],
			order = 3,
			args = {
				summary = {
					type = "description",
					name = function()
						local allow, block = 0, 0
						for _ in pairs(cfg().allowList) do
							allow = allow + 1
						end
						for _ in pairs(cfg().blockList) do
							block = block + 1
						end
						return string.format(G_RLF.L["OpenContainersListCounts"], allow, block)
					end,
					fontSize = "medium",
					width = "full",
					order = 1,
				},
				edit = {
					type = "execute",
					name = G_RLF.L["Edit Item Lists"],
					desc = G_RLF.L["EditItemListsDesc"],
					width = "double",
					func = function()
						G_RLF.OpenContainersWindow:Open()
					end,
					order = 2,
				},
			},
		},
	},
})

G_RLF.OpenContainersConfig = OpenContainersConfig

return OpenContainersConfig
