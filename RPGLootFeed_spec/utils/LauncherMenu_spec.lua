local assert = require("luassert")
local busted = require("busted")
local before_each = busted.before_each
local after_each = busted.after_each
local describe = busted.describe
local it = busted.it

describe("LauncherMenu", function()
	local LauncherMenu, frames, realGlobals

	--- A frame that records what the menu does to it. Methods are capitalised; any other missing key is
	--- a missing field, as on a real frame.
	local function fakeFrame(center)
		local f = { scripts = {}, shown = false, points = {}, center = center }
		setmetatable(f, {
			__index = function(_, key)
				if type(key) == "string" and key:match("^%u") then
					return function() end
				end
			end,
		})
		function f:SetScript(name, fn)
			self.scripts[name] = fn
		end
		function f:Show()
			self.shown = true
		end
		function f:Hide()
			self.shown = false
			if self.scripts.OnHide then
				self.scripts.OnHide(self)
			end
		end
		function f:IsShown()
			return self.shown
		end
		function f:SetText(text)
			self.text = text
		end
		function f:GetStringWidth()
			return #(self.text or "") * 7
		end
		function f:SetSize(width, height)
			self.width, self.height = width, height
		end
		function f:SetWidth(width)
			self.width = width
		end
		function f:ClearAllPoints()
			self.points = {}
		end
		function f:SetPoint(...)
			table.insert(self.points, { ... })
		end
		function f:GetCenter()
			if self.center then
				return self.center[1], self.center[2]
			end
		end
		function f:SetPropagateKeyboardInput(value)
			self.propagate = value
		end
		function f:CreateFontString()
			return fakeFrame()
		end
		function f:CreateTexture()
			return fakeFrame()
		end
		function f:GetEffectiveScale()
			return 1
		end
		return f
	end

	before_each(function()
		frames = {}
		realGlobals = {
			CreateFrame = _G.CreateFrame,
			UIParent = _G.UIParent,
			GetCursorPosition = _G.GetCursorPosition,
		}
		_G.UIParent = fakeFrame({ 500, 400 })
		_G.GetCursorPosition = function()
			return 120, 340
		end
		_G.CreateFrame = function()
			local f = fakeFrame()
			table.insert(frames, f)
			return f
		end
		LauncherMenu = assert(loadfile("RPGLootFeed/utils/LauncherMenu.lua"))("TestAddon", {})
	end)

	after_each(function()
		for key, value in pairs(realGlobals) do
			_G[key] = value
		end
	end)

	local function entries(texts, ran)
		local list = {}
		for _, text in ipairs(texts) do
			table.insert(list, {
				text = text,
				func = function()
					table.insert(ran, text)
				end,
			})
		end
		return list
	end

	--- The catcher is created first, then the menu, then a row per entry.
	local function open(texts, owner)
		local ran = {}
		LauncherMenu:Show("RPGLootFeed", entries(texts, ran), owner)
		return ran, frames[1], frames[2], { unpack(frames, 3) }
	end

	it("opens a menu with a title and a row for each entry", function()
		local _, _, menu, rows = open({ "Clear rows", "Close" })
		assert.is_true(menu.shown)
		assert.is_true(LauncherMenu:IsShown())
		assert.equal(2, #rows)
		assert.equal("Clear rows", rows[1].label.text)
		assert.equal("Close", rows[2].label.text)
	end)

	it("sizes the menu to its entries", function()
		local _, _, menu = open({ "Clear rows", "Toggle Loot History", "Close" })
		assert.equal(24 + 3 * 22 + 16, menu.height)
		assert.is_true(menu.width >= 160)
	end)

	it("widens the menu for a long entry", function()
		local _, _, menu = open({ "A very long entry that needs room to be read in full" })
		assert.is_true(menu.width >= #"A very long entry that needs room to be read in full" * 7 + 36)
	end)

	it("runs an entry's action once when it is clicked, and closes", function()
		local ran, _, menu, rows = open({ "Clear rows", "Close" })
		rows[1].scripts.OnClick(rows[1])
		assert.same({ "Clear rows" }, ran)
		assert.is_false(menu.shown)
		assert.is_false(LauncherMenu:IsShown())
	end)

	it("closes on Escape and keeps the key from the game", function()
		local _, _, menu = open({ "Close" })
		menu.scripts.OnKeyDown(menu, "ESCAPE")
		assert.is_false(menu.shown)
		assert.is_false(menu.propagate)
	end)

	it("stays open for another key and passes it on", function()
		local _, _, menu = open({ "Close" })
		menu.scripts.OnKeyDown(menu, "W")
		assert.is_true(menu.shown)
		assert.is_true(menu.propagate)
	end)

	it("closes when anything outside it is clicked", function()
		local _, catcher, menu = open({ "Close" })
		assert.is_true(catcher.shown)
		catcher.scripts.OnMouseDown()
		assert.is_false(menu.shown)
		assert.is_false(catcher.shown)
	end)

	it("hides the click catcher whenever the menu hides", function()
		local _, catcher, menu = open({ "Close" })
		menu:Hide()
		assert.is_false(catcher.shown)
	end)

	it("replaces its entries when opened again, hiding the rows it no longer needs", function()
		local _, _, menu, rows = open({ "One", "Two", "Three" })
		LauncherMenu:Show("RPGLootFeed", entries({ "Only" }, {}), nil)
		assert.equal("Only", rows[1].label.text)
		assert.is_true(rows[1].shown)
		assert.is_false(rows[2].shown)
		assert.is_false(rows[3].shown)
		assert.equal(24 + 22 + 16, menu.height)
	end)

	describe("position", function()
		local function pointOf(menu)
			return menu.points[1]
		end

		it("hangs below and right-aligned from an owner in the top right (the compartment)", function()
			local owner = fakeFrame({ 900, 700 })
			local _, _, menu = open({ "Close" }, owner)
			assert.same({ "TOPRIGHT", owner, "BOTTOMRIGHT" }, pointOf(menu))
		end)

		it("hangs above and left-aligned from an owner in the bottom left", function()
			local owner = fakeFrame({ 100, 100 })
			local _, _, menu = open({ "Close" }, owner)
			assert.same({ "BOTTOMLEFT", owner, "TOPLEFT" }, pointOf(menu))
		end)

		it("hangs below and left-aligned from an owner in the top left", function()
			local owner = fakeFrame({ 100, 700 })
			local _, _, menu = open({ "Close" }, owner)
			assert.same({ "TOPLEFT", owner, "BOTTOMLEFT" }, pointOf(menu))
		end)

		it("hangs above and right-aligned from an owner in the bottom right", function()
			local owner = fakeFrame({ 900, 100 })
			local _, _, menu = open({ "Close" }, owner)
			assert.same({ "BOTTOMRIGHT", owner, "TOPRIGHT" }, pointOf(menu))
		end)

		it("opens at the cursor when there is no owner", function()
			local _, _, menu = open({ "Close" }, nil)
			assert.same({ "TOPLEFT", _G.UIParent, "BOTTOMLEFT", 120, 340 }, pointOf(menu))
		end)

		it("opens at the cursor when the owner has no position yet", function()
			local owner = fakeFrame(nil)
			local _, _, menu = open({ "Close" }, owner)
			assert.equal("TOPLEFT", pointOf(menu)[1])
			assert.equal(_G.UIParent, pointOf(menu)[2])
		end)
	end)

	it("never calls into Blizzard's menu code", function()
		local function forbidden()
			error("Blizzard's menu code must not be used")
		end
		local saved = { _G.MenuUtil, _G.CloseDropDownMenus, _G.UIDropDownMenu_Initialize, _G.ToggleDropDownMenu }
		_G.MenuUtil = setmetatable({}, { __index = forbidden })
		_G.CloseDropDownMenus = forbidden
		_G.UIDropDownMenu_Initialize = forbidden
		_G.ToggleDropDownMenu = forbidden
		assert.has_no.errors(function()
			local _, _, _, rows = open({ "Clear rows" })
			rows[1].scripts.OnClick(rows[1])
		end)
		_G.MenuUtil, _G.CloseDropDownMenus, _G.UIDropDownMenu_Initialize, _G.ToggleDropDownMenu =
			saved[1], saved[2], saved[3], saved[4]
	end)
end)
