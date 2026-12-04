local nsMocks = require("RPGLootFeed_spec._mocks.Internal.addonNamespace")
local assert = require("luassert")
local busted = require("busted")
local before_each = busted.before_each
local describe = busted.describe
local it = busted.it

describe("a frame's Loot History group", function()
	local ns, refreshed, frameDb

	before_each(function()
		_G.StaticPopupDialogs = _G.StaticPopupDialogs or {}
		ns = nsMocks:unitLoadedAfter(nsMocks.LoadSections.All)
		frameDb = { lootHistory = { override = false, enabled = true, hideTab = false, tabSize = 14 } }
		ns.db.global.lootHistory = { enabled = true, hideTab = false, tabSize = 14, historyLimit = 100 }
		ns.db.global.frames = { [2] = frameDb }
		refreshed = {}
		ns.LootDisplay = {
			RefreshLootHistory = function(_, id)
				table.insert(refreshed, id or "all")
			end,
		}
		assert(loadfile("RPGLootFeed/config/General.lua"))("TestAddon", ns)
		assert(loadfile("RPGLootFeed/config/LootHistory.lua"))("TestAddon", ns)
	end)

	local function group()
		return ns.BuildLootHistoryFrameArgs(2, 3.5)
	end

	it("is a group at the requested order", function()
		local g = group()
		assert.equal("group", g.type)
		assert.equal(3.5, g.order)
	end)

	it("has the same controls as the global page, plus the override toggle and a description", function()
		local g = group()
		for key in pairs(ns.options.args.lootHistory.args) do
			assert.is_not_nil(g.args[key], key)
		end
		assert.is_not_nil(g.args.override)
		assert.is_not_nil(g.args.lootHistoryDesc)
	end)

	it("lists the description and override toggle before the shared controls", function()
		local g = group()
		for key, arg in pairs(g.args) do
			if key ~= "lootHistoryDesc" and key ~= "override" then
				assert.is_true(arg.order > g.args.override.order, key)
			end
		end
		assert.is_true(g.args.override.order > g.args.lootHistoryDesc.order)
	end)

	it("locks every shared control until the frame overrides", function()
		local g = group()
		assert.is_true(g.args.enableLootHistory.disabled())
		assert.is_true(g.args.tabSize.disabled())
		frameDb.lootHistory.override = true
		assert.is_false(g.args.enableLootHistory.disabled())
		assert.is_false(g.args.tabSize.disabled())
	end)

	it("shows the global value while the frame follows the global settings", function()
		local g = group()
		ns.db.global.lootHistory.tabSize = 22
		assert.equal(22, g.args.tabSize.get())
	end)

	it("copies the settings it uses now into the frame when the override is turned on", function()
		local g = group()
		ns.db.global.lootHistory.tabSize = 22
		g.args.override.set(nil, true)
		assert.is_true(frameDb.lootHistory.override)
		assert.equal(22, frameDb.lootHistory.tabSize)
		assert.same({ 2 }, refreshed)
	end)

	it("writes to the frame, and not to the global settings, once overriding", function()
		local g = group()
		g.args.override.set(nil, true)
		g.args.tabSize.set(nil, 40)
		assert.equal(40, frameDb.lootHistory.tabSize)
		assert.equal(14, ns.db.global.lootHistory.tabSize)
		assert.same({ 2, 2 }, refreshed)
	end)

	it("keeps the frame's settings when the override is turned off", function()
		local g = group()
		g.args.override.set(nil, true)
		g.args.tabSize.set(nil, 40)
		g.args.override.set(nil, false)
		assert.is_false(frameDb.lootHistory.override)
		assert.equal(40, frameDb.lootHistory.tabSize)
		assert.equal(14, g.args.tabSize.get())
	end)

	it("lets the global page refresh every frame", function()
		ns.options.args.lootHistory.args.tabSize.set(nil, 30)
		assert.equal(30, ns.db.global.lootHistory.tabSize)
		assert.same({ "all" }, refreshed)
	end)

	describe("on a frame made during this session, which has no settings table yet", function()
		before_each(function()
			frameDb.lootHistory = nil
		end)

		it("renders as following the global settings", function()
			local g = group()
			assert.is_false(g.args.override.get())
			assert.is_true(g.args.tabSize.disabled())
			assert.equal(14, g.args.tabSize.get())
		end)

		it("can be overridden", function()
			local g = group()
			g.args.override.set(nil, true)
			assert.is_true(frameDb.lootHistory.override)
			g.args.tabSize.set(nil, 33)
			assert.equal(33, frameDb.lootHistory.tabSize)
			assert.equal(14, ns.db.global.lootHistory.tabSize)
		end)
	end)

	it("disables the tab controls on a frame that hides its tab", function()
		local g = group()
		g.args.override.set(nil, true)
		assert.is_false(g.args.tabSize.disabled())
		frameDb.lootHistory.hideTab = true
		assert.is_true(g.args.tabSize.disabled())
	end)
end)
