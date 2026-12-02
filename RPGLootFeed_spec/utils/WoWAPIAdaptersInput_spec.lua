local nsMocks = require("RPGLootFeed_spec._mocks.Internal.addonNamespace")
local assert = require("luassert")
local busted = require("busted")
local after_each = busted.after_each
local before_each = busted.before_each
local describe = busted.describe
local it = busted.it

describe("WoWAPI.Input security adapters", function()
	local api
	local saved = {}
	local globals = { "issecurevariable", "UISpecialFrames" }

	before_each(function()
		for _, name in ipairs(globals) do
			saved[name] = _G[name]
		end
		local ns = nsMocks:unitLoadedAfter(nsMocks.LoadSections.All)
		ns.WoWAPI = nil
		assert(loadfile("RPGLootFeed/utils/WoWAPIAdapters.lua"))("TestAddon", ns)
		api = ns.WoWAPI.Input
	end)

	after_each(function()
		for _, name in ipairs(globals) do
			_G[name] = saved[name]
		end
	end)

	describe("DescribeGlobalSecurity", function()
		it("says secure for a global Blizzard still owns", function()
			_G.issecurevariable = function(name)
				assert.equal("CloseSpecialWindows", name)
				return true, nil
			end
			assert.equal("secure", api.DescribeGlobalSecurity("CloseSpecialWindows"))
		end)

		it("names the addon that tainted a global", function()
			_G.issecurevariable = function()
				return false, "QuestFocus"
			end
			assert.equal("TAINTED by QuestFocus", api.DescribeGlobalSecurity("CloseSpecialWindows"))
		end)

		it("copes with an addon name it was not given", function()
			_G.issecurevariable = function()
				return false, nil
			end
			assert.equal("TAINTED by nil", api.DescribeGlobalSecurity("UISpecialFrames"))
		end)

		it("says unknown on a client without issecurevariable", function()
			_G.issecurevariable = nil
			assert.equal("unknown", api.DescribeGlobalSecurity("CloseSpecialWindows"))
		end)

		it("says unknown if the check itself errors", function()
			_G.issecurevariable = function()
				error("boom")
			end
			assert.equal("unknown", api.DescribeGlobalSecurity("CloseSpecialWindows"))
		end)
	end)

	describe("DescribeGlobalValue", function()
		it("gives a function's address, so a swapped function shows as a different value", function()
			_G.RLFTestGlobal = function() end
			local before = api.DescribeGlobalValue("RLFTestGlobal")
			assert.is_truthy(before:match("^function"))
			_G.RLFTestGlobal = function() end
			assert.not_equal(before, api.DescribeGlobalValue("RLFTestGlobal"))
			_G.RLFTestGlobal = nil
		end)

		it("gives the same text while nothing changes it", function()
			_G.RLFTestGlobal = function() end
			assert.equal(api.DescribeGlobalValue("RLFTestGlobal"), api.DescribeGlobalValue("RLFTestGlobal"))
			_G.RLFTestGlobal = nil
		end)

		it("says nil for a global that does not exist", function()
			assert.equal("nil", api.DescribeGlobalValue("RLFNoSuchGlobal"))
		end)
	end)

	describe("CountSpecialFrames", function()
		it("counts the frame names in UISpecialFrames", function()
			_G.UISpecialFrames = { "A", "B", "C" }
			assert.equal(3, api.CountSpecialFrames())
		end)

		it("is zero when the table is missing", function()
			_G.UISpecialFrames = nil
			assert.equal(0, api.CountSpecialFrames())
		end)
	end)
end)
