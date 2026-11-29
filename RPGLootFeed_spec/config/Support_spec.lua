local nsMocks = require("RPGLootFeed_spec._mocks.Internal.addonNamespace")
local assert = require("luassert")
local busted = require("busted")
local before_each = busted.before_each
local describe = busted.describe
local it = busted.it

describe("Support options (issue #650)", function()
	local ns, logging

	before_each(function()
		ns = nsMocks:unitLoadedAfter(nsMocks.LoadSections.All)
		assert(loadfile("RPGLootFeed/config/Support.lua"))("TestAddon", ns)
		logging = { maxEntries = 100, hiddenCategories = { PIN = true } }
		ns.db = { global = { logging = logging } }
	end)

	local function args()
		return ns.options.args.support.args
	end

	it("defaults to 100 entries with row hover tracking hidden", function()
		assert.equal(100, ns.defaults.global.logging.maxEntries)
		assert.same({ PIN = true }, ns.defaults.global.logging.hiddenCategories)
	end)

	it("sits before About in the options", function()
		assert.is_true(ns.options.args.support.order < 99)
	end)

	describe("log entries kept", function()
		it("reads and writes the retention limit", function()
			assert.equal(100, args().maxEntries.get())
			args().maxEntries.set(nil, 800)
			assert.equal(800, logging.maxEntries)
			assert.equal(800, args().maxEntries.get())
		end)

		it("offers more than the old fixed 100, in steps of 100", function()
			assert.equal(100, args().maxEntries.min)
			assert.is_true(args().maxEntries.max > 100)
			assert.equal(100, args().maxEntries.step)
		end)
	end)

	describe("log categories", function()
		it("shows row hover tracking as off, since it is hidden by default", function()
			assert.is_false(args().categoryPIN.get())
		end)

		it("turns a category on by storing false, not by clearing the entry", function()
			args().categoryPIN.set(nil, true)
			assert.is_false(logging.hiddenCategories.PIN)
			assert.is_true(args().categoryPIN.get())
		end)

		it("stays on when the stored default for the category is true (AceDB would show it through a nil)", function()
			-- Mimic AceDB: a missing key reads as the default, true.
			logging.hiddenCategories = setmetatable({}, { __index = { PIN = true } })
			args().categoryPIN.set(nil, true)
			assert.is_true(args().categoryPIN.get())
			assert(loadfile("RPGLootFeed/utils/AddonMethods.lua"))("TestAddon", ns)
			ns.db = { global = { logging = logging } }
			assert.is_false(ns:IsLogCategoryHidden("[PIN] x"))
		end)

		it("hides a category again when it is turned off", function()
			logging.hiddenCategories.PIN = false
			args().categoryPIN.set(nil, false)
			assert.is_true(logging.hiddenCategories.PIN)
			assert.is_false(args().categoryPIN.get())
		end)
	end)

	it("opens the log window from its button", function()
		local shown = 0
		ns.RLF.GetModule = function(_, name)
			assert.equal(ns.SupportModule.Logger, name)
			return {
				Show = function()
					shown = shown + 1
				end,
			}
		end
		args().openLog.func()
		assert.equal(1, shown)
	end)
end)
