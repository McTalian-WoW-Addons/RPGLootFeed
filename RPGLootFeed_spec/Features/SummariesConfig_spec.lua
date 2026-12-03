local nsMocks = require("RPGLootFeed_spec._mocks.Internal.addonNamespace")
local assert = require("luassert")
local busted = require("busted")
local before_each = busted.before_each
local describe = busted.describe
local it = busted.it
local setup = busted.setup

local useModuleSettings = require("RPGLootFeed_spec._mocks.Internal.moduleSettings")

describe("SummariesConfig module", function()
	local ns, cfg, updated

	setup(function()
		ns = nsMocks:unitLoadedAfter(nsMocks.LoadSections.ConfigFeaturePartyLoot)
		assert(loadfile("RPGLootFeed/config/common/common.lua"))("TestAddon", ns)
		-- In production Summaries.lua runs first and FeatureBase:new() sets G_RLF.Summaries;
		-- the config file then attaches BuildConfigArgs to that same table.
		ns.Summaries = { moduleName = "Summaries" }
		ns.Summaries._settings = useModuleSettings(ns, "Summaries", "summaries")
		assert(loadfile("RPGLootFeed/Features/Summaries/SummariesConfig.lua"))("TestAddon", ns)
	end)

	local function options()
		return ns.Summaries:BuildConfigArgs(1, 11)
	end

	before_each(function()
		cfg = {
			enabled = true,
			enableIcon = true,
			duration = 10,
			junk = { enabled = true, showItemCount = true, useVendor = true },
			bagSpace = { enabled = true, percentWarn = 80, percentUrgent = 90, freeSlotsBelow = 5 },
		}
		ns.db = { global = { misc = { hideAllIcons = false }, frames = { [1] = { features = { summaries = cfg } } } } }
		updated = {}
		ns.DbAccessor = ns.DbAccessor or {}
		ns.DbAccessor.Feature = function(_, frameId, featureKey)
			return ns.db.global.frames[frameId].features[featureKey]
		end
		ns.DbAccessor.UpdateFeatureModuleState = function(_, key)
			table.insert(updated, key)
		end
		ns.DbAccessor.AllInteractionDisabled = function()
			return false
		end
		ns.LootDisplay = { RefreshSampleRowsIfShown = function() end }
	end)

	it("exports BuildConfigArgs on the module", function()
		assert.is_function(ns.Summaries.BuildConfigArgs)
	end)

	it("returns a group at the order it is given", function()
		local group = options()
		assert.equal("group", group.type)
		assert.equal(11, group.order)
		assert.equal("toggle", group.args.enableSummaries.type)
		assert.is_table(group.args.summariesOptions.args.junk)
		assert.is_table(group.args.summariesOptions.args.bagSpace)
	end)

	it("turns the feature on and tells the module state to follow", function()
		cfg.enabled = false
		options().args.enableSummaries.set(nil, true)
		assert.is_true(cfg.enabled)
		assert.same({ "summaries" }, updated)
	end)

	it("greys the options out while the feature is off", function()
		local group = options()
		assert.is_false(group.args.summariesOptions.disabled())
		cfg.enabled = false
		assert.is_true(group.args.summariesOptions.disabled())
	end)

	describe("show time", function()
		local function duration()
			return options().args.summariesOptions.args.duration
		end

		it("reads and writes the number of seconds", function()
			assert.equal(10, duration().get())
			duration().set(nil, 30)
			assert.equal(30, cfg.duration)
		end)

		it("goes from 0, the feed's normal time, up to a minute", function()
			assert.equal("range", duration().type)
			assert.equal(0, duration().min)
			assert.equal(60, duration().max)
			assert.equal(1, duration().step)
		end)
	end)

	describe("junk", function()
		it("reads and writes both junk toggles", function()
			local args = options().args.summariesOptions.args.junk.args
			args.junkEnabled.set(nil, false)
			assert.is_false(cfg.junk.enabled)
			args.junkShowItemCount.set(nil, false)
			assert.is_false(cfg.junk.showItemCount)
			assert.is_false(args.junkShowItemCount.get())
		end)

		describe("use the Vendor addon", function()
			local function vendorToggle()
				return options().args.summariesOptions.args.junk.args.junkUseVendor
			end

			before_each(function()
				ns.Summaries.summariesApi = {
					IsVendorAvailable = function()
						return ns.vendorInstalled
					end,
				}
				ns.vendorInstalled = true
			end)

			it("reads and writes the setting", function()
				vendorToggle().set(nil, false)
				assert.is_false(cfg.junk.useVendor)
				assert.is_false(vendorToggle().get())
			end)

			it("is available when Vendor is installed", function()
				assert.is_false(vendorToggle().disabled())
			end)

			it("is greyed out, and says why, when Vendor is not installed", function()
				ns.vendorInstalled = false
				assert.is_true(vendorToggle().disabled())
				ns.L["JunkUseVendorDescMissing"] = "not installed"
				assert.equal("not installed", vendorToggle().desc())
			end)

			it("is greyed out while the junk summary is off", function()
				cfg.junk.enabled = false
				assert.is_true(vendorToggle().disabled())
			end)
		end)

		it("disables the item count toggle while the junk summary is off", function()
			local args = options().args.summariesOptions.args.junk.args
			assert.is_false(args.junkShowItemCount.disabled())
			cfg.junk.enabled = false
			assert.is_true(args.junkShowItemCount.disabled())
		end)
	end)

	describe("bag space", function()
		local function bagArgs()
			return options().args.summariesOptions.args.bagSpace.args
		end

		it("reads and writes each setting", function()
			local args = bagArgs()
			args.bagEnabled.set(nil, false)
			assert.is_false(cfg.bagSpace.enabled)
			args.freeSlotsBelow.set(nil, 8)
			assert.equal(8, cfg.bagSpace.freeSlotsBelow)
			assert.equal(8, args.freeSlotsBelow.get())
		end)

		it("allows 0 free slots to turn that warning off", function()
			assert.equal(0, bagArgs().freeSlotsBelow.min)
		end)

		it("disables the thresholds while bag space warnings are off", function()
			local args = bagArgs()
			cfg.bagSpace.enabled = false
			for _, key in ipairs({ "percentWarn", "percentUrgent", "freeSlotsBelow" }) do
				assert.is_true(args[key].disabled(), key)
			end
		end)

		it("keeps the stronger warning from falling below the first", function()
			local args = bagArgs()
			args.percentWarn.set(nil, 95)
			assert.equal(95, cfg.bagSpace.percentWarn)
			assert.equal(95, cfg.bagSpace.percentUrgent)
		end)

		it("keeps the first warning from rising above the stronger", function()
			local args = bagArgs()
			args.percentUrgent.set(nil, 70)
			assert.equal(70, cfg.bagSpace.percentUrgent)
			assert.equal(70, cfg.bagSpace.percentWarn)
		end)
	end)
end)
