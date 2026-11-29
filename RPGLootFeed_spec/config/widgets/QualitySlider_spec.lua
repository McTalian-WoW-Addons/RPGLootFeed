local nsMocks = require("RPGLootFeed_spec._mocks.Internal.addonNamespace")
local assert = require("luassert")
local busted = require("busted")
local after_each = busted.after_each
local before_each = busted.before_each
local describe = busted.describe
local it = busted.it

--- A frame/texture/fontstring stand-in: every method is a no-op that returns the object,
--- except the few the widget reads back.
local function fakeRegion()
	local region = { width = 600, shown = true, alpha = 1, scripts = {} }
	return setmetatable(region, {
		__index = function(t, name)
			if name == "GetWidth" then
				return function(self)
					return self.width
				end
			elseif name == "SetScript" then
				return function(self, event, fn)
					self.scripts[event] = fn
				end
			elseif name == "SetText" then
				return function(self, text)
					self.text = text
				end
			elseif name == "SetVertexColor" then
				return function(self, r, g, b, a)
					self.color = { r, g, b, a }
				end
			elseif name == "Show" then
				return function(self)
					self.shown = true
				end
			elseif name == "Hide" then
				return function(self)
					self.shown = false
				end
			elseif name == "SetAlpha" then
				return function(self, a)
					self.alpha = a
				end
			end
			return function(self)
				return self
			end
		end,
	})
end

describe("RLF_QualitySlider widget", function()
	local ns, widget, fired, originals, registered

	local function lit(index)
		-- A block is lit when its alpha is the bright one.
		return widget.segments[index].bg.color[4] > 0.5
	end

	before_each(function()
		-- Load the namespace first: it installs its own LibStub, which the fake must replace.
		ns = nsMocks:unitLoadedAfter(nsMocks.LoadSections.All)
		originals = { CreateFrame = _G.CreateFrame, LibStub = _G.LibStub, UIParent = _G.UIParent }
		_G.UIParent = fakeRegion()
		_G.CreateFrame = function()
			local frame = fakeRegion()
			frame.CreateTexture = function()
				return fakeRegion()
			end
			frame.CreateFontString = function()
				return fakeRegion()
			end
			return frame
		end
		local aceGUI = {
			GetWidgetVersion = function()
				return nil
			end,
			RegisterAsWidget = function(_, w)
				-- AceGUI adds the base Fire; record what the widget fires.
				w.Fire = function(_, event, value)
					table.insert(fired, { event, value })
				end
				w.SetHeight = function() end
				w.SetWidth = function() end
				return w
			end,
			RegisterWidgetType = function(_, name, constructor, version)
				registered = { name = name, constructor = constructor, version = version }
			end,
		}
		_G.LibStub = setmetatable({}, {
			__call = function()
				return aceGUI
			end,
		})
		fired = {}
		ns.L = setmetatable({}, {
			__index = function(_, k)
				return k
			end,
		})
		ns.WoWAPI = {
			ItemLoot = {
				GetItemQualityColor = function(quality)
					return quality / 10, 0.5, 0.5
				end,
			},
		}
		assert(loadfile("RPGLootFeed/config/widgets/QualitySlider.lua"))("TestAddon", ns)
		widget = registered.constructor()
		widget:OnAcquire()
	end)

	after_each(function()
		_G.CreateFrame, _G.LibStub, _G.UIParent = originals.CreateFrame, originals.LibStub, originals.UIParent
	end)

	it("registers itself under its name", function()
		assert.equal("RLF_QualitySlider", registered.name)
	end)

	it("builds one block per quality for the option's range", function()
		widget:SetSliderValues(0, 5, 1)
		assert.equal(6, widget.count)
		assert.equal(0, widget.segments[1].quality)
		assert.equal(5, widget.segments[6].quality)
	end)

	it("lights the chosen quality and every better one, and dims the rest", function()
		widget:SetSliderValues(0, 5, 1)
		widget:SetValue(4)
		for index = 1, 4 do
			assert.is_false(lit(index), "block " .. index)
		end
		assert.is_true(lit(5))
		assert.is_true(lit(6))
	end)

	it("marks only the chosen block", function()
		widget:SetSliderValues(0, 5, 1)
		widget:SetValue(3)
		for index = 1, 6 do
			assert.equal(index == 4, widget.segments[index].marker.shown, "block " .. index)
		end
	end)

	it("paints each block in the quality's color", function()
		widget:SetSliderValues(0, 5, 1)
		widget:SetValue(0)
		assert.equal(0.3, widget.segments[4].bg.color[1])
	end)

	it("reports a click as a value change the option can store", function()
		widget:SetSliderValues(0, 5, 1)
		widget:SetValue(0)
		widget.segments[5].scripts.OnClick()
		assert.equal(4, widget:GetValue())
		assert.same({ "OnValueChanged", 4 }, fired[1])
		assert.same({ "OnMouseUp", 4 }, fired[2])
		assert.is_true(lit(5))
		assert.is_false(lit(4))
	end)

	it("ignores clicks while disabled", function()
		widget:SetSliderValues(0, 5, 1)
		widget:SetValue(0)
		widget:SetDisabled(true)
		widget.segments[5].scripts.OnClick()
		assert.equal(0, widget:GetValue())
		assert.equal(0, #fired)
	end)

	it("reuses its blocks when the range shrinks and grows again", function()
		widget:SetSliderValues(0, 5, 1)
		local seventh = widget.segments[6]
		widget:SetSliderValues(0, 2, 1)
		assert.equal(3, widget.count)
		assert.is_false(seventh.shown)
		widget:SetSliderValues(0, 5, 1)
		assert.equal(6, widget.count)
		assert.equal(seventh, widget.segments[6])
		assert.is_true(seventh.shown)
	end)

	it("forwards hover to the option's tooltip", function()
		widget:SetSliderValues(0, 5, 1)
		widget.segments[2].scripts.OnEnter()
		widget.segments[2].scripts.OnLeave()
		assert.same({ "OnEnter" }, { fired[1][1] })
		assert.equal("OnLeave", fired[2][1])
	end)
end)
