--- The options and preview rows of Quest Objectives and Discoveries read and write
--- their settings through ModuleSettings.
local nsMocks = require("RPGLootFeed_spec._mocks.Internal.addonNamespace")
local useModuleSettings = require("RPGLootFeed_spec._mocks.Internal.moduleSettings")
local assert = require("luassert")
local busted = require("busted")
local before_each = busted.before_each
local describe = busted.describe
local it = busted.it
local stub = busted.stub

local MODULES = {
	{ dir = "Discoveries", key = "discoveries", toggle = "enable", options = "discoveryOptions" },
	{ dir = "QuestObjectives", key = "questObjectives", toggle = "enable", options = "questObjectiveOptions" },
}

for _, entry in ipairs(MODULES) do
	describe(entry.dir .. " options and preview", function()
		local ns, module, features, updateState

		before_each(function()
			ns = nsMocks:unitLoadedAfter(nsMocks.LoadSections.ConfigFeaturePartyLoot)
			assert(loadfile("RPGLootFeed/config/common/common.lua"))("TestAddon", ns)
			assert(loadfile("RPGLootFeed/config/DbAccessors.lua"))("TestAddon", ns)
			updateState = stub(ns.DbAccessor, "UpdateFeatureModuleState")
			module = {
				moduleName = entry.dir,
				IsEnabled = function()
					return true
				end,
				BuildPayload = function()
					return {}
				end,
			}
			ns[entry.dir] = module
			module._settings = useModuleSettings(ns, entry.dir, entry.key)
			features = ns.defaults.global.frames[ns.Frames.MAIN].features
			ns.db = { global = { frames = { [1] = { features = features } }, misc = { hideAllIcons = false } } }
			ns.LootDisplay = { RefreshSampleRowsIfShown = function() end }
			assert(loadfile("RPGLootFeed/Features/" .. entry.dir .. "/" .. entry.dir .. "Config.lua"))("TestAddon", ns)
		end)

		it("starts disabled on the Main frame", function()
			assert.is_false(features[entry.key].enabled)
		end)

		it("saves the enable toggle and updates the module state", function()
			local toggle = module:BuildConfigArgs(1, 12).args[entry.toggle]

			toggle.set(nil, true)

			assert.is_true(features[entry.key].enabled)
			assert.is_true(toggle.get())
			assert.stub(updateState).was.called_with(ns.DbAccessor, entry.key)
		end)

		it("disables the icon toggle while all icons are hidden", function()
			features[entry.key].enabled = true
			local showIcon = module:BuildConfigArgs(1, 12).args[entry.options].args.showIcon
			assert.is_false(not not showIcon.disabled())

			ns.db.global.misc.hideAllIcons = true

			assert.is_true(showIcon.disabled())
		end)

		it("shows a preview row on a frame that has it on", function()
			local shown
			ns.LootElementBase = {
				fromPayload = function(_, payload)
					shown = payload
					return { Show = function() end }
				end,
			}
			assert(loadfile("RPGLootFeed/Features/" .. entry.dir .. "/" .. entry.dir .. "Sample.lua"))("TestAddon", ns)

			module:GetSampleRows(1, { [entry.key] = { enabled = true } })

			assert.is_true(shown.isSampleRow)
		end)
	end)
end
