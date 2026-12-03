local nsMocks = require("RPGLootFeed_spec._mocks.Internal.addonNamespace")
local assert = require("luassert")
local busted = require("busted")
local before_each = busted.before_each
local describe = busted.describe
local it = busted.it
local stub = busted.stub

describe("Experience options and settings", function()
	local ns, features, updateStateStub

	before_each(function()
		ns = nsMocks:unitLoadedAfter(nsMocks.LoadSections.ConfigFeaturePartyLoot)
		assert(loadfile("RPGLootFeed/config/common/common.lua"))("TestAddon", ns)
		assert(loadfile("RPGLootFeed/config/DbAccessors.lua"))("TestAddon", ns)
		assert(loadfile("RPGLootFeed/config/ModuleSettings.lua"))("TestAddon", ns)
		assert(loadfile("RPGLootFeed/Features/Experience/ExperienceSettings.lua"))("TestAddon", ns)
		updateStateStub = stub(ns.DbAccessor, "UpdateFeatureModuleState")

		features = ns.defaults.global.frames[ns.Frames.MAIN].features
		ns.db = { global = { frames = { [1] = { features = features } }, misc = { hideAllIcons = false } } }
		ns.LootDisplay = { RefreshSampleRowsIfShown = function() end }

		-- Experience.lua runs before ExperienceConfig.lua (see Experience.xml): it
		-- creates the module table and takes the settings handle. Recreate that
		-- hand-off without Experience.lua's runtime dependencies.
		ns.Experience = { moduleName = "Experience", _settings = ns.ModuleSettings:Get("experience") }
		assert(loadfile("RPGLootFeed/Features/Experience/ExperienceConfig.lua"))("TestAddon", ns)
	end)

	it("registers its defaults for the Main frame and for new frames", function()
		local main = ns.defaults.global.frames[ns.Frames.MAIN].features.experience
		local new = ns.defaults.global.frames["**"].features.experience
		assert.is_true(main.enabled)
		assert.is_false(new.enabled)
		assert.is_false(new.keepUntilDismissed)
		assert.is_true(new.showCurrentLevel)
		assert.equal(5, new.currentLevelTextWrapChar)
		assert.is_true(new.enableIcon)
	end)

	it("should return a valid options group from BuildConfigArgs", function()
		local group = ns.Experience:BuildConfigArgs(1, 5)
		assert.equal("group", group.type)
		assert.equal(5, group.order)
		assert.equal("toggle", group.args.enableXp.type)
		assert.is_table(group.args.xpOptions.args.currentLevelOptions)
	end)

	it("saves the enable toggle on the frame and updates the module state", function()
		local toggle = ns.Experience:BuildConfigArgs(1, 5).args.enableXp

		toggle.set(nil, false)

		assert.is_false(features.experience.enabled)
		assert.is_false(toggle.get())
		assert.stub(updateStateStub).was.called_with(ns.DbAccessor, "experience")
	end)

	it("disables the icon toggle while all icons are hidden", function()
		local showIcon = ns.Experience:BuildConfigArgs(1, 5).args.xpOptions.args.showIcon
		assert.is_false(not not showIcon.disabled())

		ns.db.global.misc.hideAllIcons = true

		assert.is_true(showIcon.disabled())
	end)

	describe("sample row", function()
		local payload

		before_each(function()
			ns.DefaultIcons = { XP = 894556 }
			ns.LootElementBase = {
				fromPayload = function(_, p)
					payload = p
					return { Show = function() end }
				end,
			}
			ns.Experience.IsEnabled = function()
				return true
			end
			ns.Experience.GenerateTextElements = function()
				return {}
			end
			assert(loadfile("RPGLootFeed/Features/Experience/ExperienceSample.lua"))("TestAddon", ns)
		end)

		it("follows the frame's icon setting", function()
			ns.Experience:GetSampleRows(1, features)
			assert.equal(894556, payload.icon)

			features.experience.enableIcon = false
			ns.Experience:GetSampleRows(1, features)
			assert.is_nil(payload.icon)
		end)
	end)
end)
