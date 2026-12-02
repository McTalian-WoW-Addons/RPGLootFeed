local nsMocks = require("RPGLootFeed_spec._mocks.Internal.addonNamespace")
local assert = require("luassert")
local busted = require("busted")
local before_each = busted.before_each
local after_each = busted.after_each
local describe = busted.describe
local it = busted.it

describe("BlizzardUI module", function()
	local ns
	before_each(function()
		-- Define the global G_RLF
		ns = nsMocks:unitLoadedAfter(nsMocks.LoadSections.ConfigFeaturesAll)
		-- Load the list module before each test
		assert(loadfile("RPGLootFeed/config/BlizzardUI.lua"))("TestAddon", ns)
	end)

	describe("the Blizzard replacement options", function()
		local applied, realGetModule

		local function alertArgs()
			return ns.options.args.blizz.args.lootBehavior.args
		end

		before_each(function()
			applied = {}
			realGetModule = ns.RLF.GetModule
			ns.RLF.GetModule = function(_, name)
				return {
					ApplyHookSetting = function()
						table.insert(applied, name)
					end,
				}
			end
			ns.db = { global = { blizzOverrides = {} } }
		end)

		after_each(function()
			ns.RLF.GetModule = realGetModule
		end)

		it("saves Disable Loot Toasts, then installs or removes its hook", function()
			alertArgs().disableLootToast.set(nil, true)
			assert.is_true(ns.db.global.blizzOverrides.disableBlizzLootToasts)
			assert.same({ ns.BlizzModule.LootToasts }, applied)
		end)

		it("saves Disable Money Alerts, then installs or removes its hook", function()
			alertArgs().disableMoneyAlert.set(nil, true)
			assert.is_true(ns.db.global.blizzOverrides.disableBlizzMoneyAlerts)
			assert.same({ ns.BlizzModule.MoneyAlerts }, applied)
		end)

		it("saves the Boss Banner choice, then matches the banner to it", function()
			alertArgs().bossBanner.set(nil, ns.DisableBossBanner.DISABLE_LOOT)
			assert.equal(ns.DisableBossBanner.DISABLE_LOOT, ns.db.global.blizzOverrides.bossBannerConfig)
			assert.same({ ns.BlizzModule.BossBanner }, applied)
		end)
	end)
end)
