local assert = require("luassert")
local busted = require("busted")
local before_each = busted.before_each
local after_each = busted.after_each
local describe = busted.describe
local it = busted.it

describe("CopyBox", function()
	local CopyBox, realLibStub, realCtrl, realMeta
	local ctrlDown, metaDown
	local frames, boxes, editBox, released

	--- A widget that records what is asked of it; any method not written out does nothing.
	local function widget()
		local w = {}
		setmetatable(w, {
			-- Methods are capitalised; any other missing key is a missing field, as on a real widget.
			__index = function(_, key)
				if type(key) == "string" and key:match("^%u") then
					return function() end
				end
			end,
		})
		function w:SetCallback(name, fn)
			local callbacks = rawget(self, "callbacks") or {}
			rawset(self, "callbacks", callbacks)
			callbacks[name] = fn
		end
		function w:SetText(text)
			self.text = text
		end
		function w:SetLabel(text)
			self.label = text
		end
		function w:SetTitle(text)
			self.title = text
		end
		function w:SetFocus()
			self.focused = true
		end
		return w
	end

	local function newEditBox()
		local box = widget()
		box.hooks = {}
		function box:HookScript(name, fn)
			self.hooks[name] = fn
		end
		function box:HighlightText()
			self.highlighted = (self.highlighted or 0) + 1
		end
		return box
	end

	local fakeGui = {}
	function fakeGui:Create(kind)
		local w = widget()
		if kind == "Frame" then
			function w:Show()
				self.shown = true
			end
			function w:Hide()
				self.shown = false
				local callbacks = rawget(self, "callbacks")
				if callbacks and callbacks.OnClose then
					callbacks.OnClose(self)
				end
			end
			table.insert(frames, w)
		else
			w.editBox = editBox
			w.kind = kind
			table.insert(boxes, w)
		end
		return w
	end
	function fakeGui:Release(w)
		table.insert(released, w)
	end

	before_each(function()
		frames, boxes, released = {}, {}, {}
		editBox = newEditBox()
		ctrlDown, metaDown = false, false
		realLibStub, realCtrl, realMeta = _G.LibStub, _G.IsControlKeyDown, _G.IsMetaKeyDown
		_G.LibStub = function(name, ...)
			if name == "AceGUI-3.0" then
				return fakeGui
			end
			return realLibStub(name, ...)
		end
		_G.IsControlKeyDown = function()
			return ctrlDown
		end
		_G.IsMetaKeyDown = function()
			return metaDown
		end
		CopyBox = assert(loadfile("RPGLootFeed/utils/CopyBox.lua"))("TestAddon", {})
	end)

	after_each(function()
		_G.LibStub, _G.IsControlKeyDown, _G.IsMetaKeyDown = realLibStub, realCtrl, realMeta
	end)

	describe("Plain", function()
		it("strips color codes", function()
			assert.equal("a red word", CopyBox.Plain("a |cFFFF0000red|r word"))
		end)

		it("keeps a link's visible text and drops the rest of the link", function()
			assert.equal("got [Sword]", CopyBox.Plain("got |cffa335ee|Hitem:123::::|h[Sword]|h|r"))
		end)

		it("drops inline textures and atlases", function()
			assert.equal("coin ", CopyBox.Plain("coin |TInterface\\Icons\\X:0|t"))
			assert.equal("a b", CopyBox.Plain("a |Afoo:12:12|a" .. "b"))
		end)

		it("leaves plain text alone", function()
			assert.equal("[12:00:00]{D}(RPGLootFeed): hi\n", CopyBox.Plain("[12:00:00]{D}(RPGLootFeed): hi\n"))
		end)
	end)

	describe("Show", function()
		it("shows a window with the text, instructions and title, selected and focused", function()
			CopyBox:Show("Title", "the log", "Press Ctrl+C")
			assert.equal(1, #frames)
			assert.is_true(frames[1].shown)
			assert.equal("Title", frames[1].title)
			assert.is_true(CopyBox:IsShown())
			assert.is_true(editBox.highlighted >= 1)
		end)

		it("closes when the player copies with Ctrl+C", function()
			CopyBox:Show("T", "x", "i")
			ctrlDown = true
			editBox.hooks.OnKeyDown(editBox, "C")
			assert.is_false(frames[1].shown)
			assert.is_false(CopyBox:IsShown())
			assert.equal(1, #released)
		end)

		it("closes when the player copies with Cmd+C", function()
			CopyBox:Show("T", "x", "i")
			metaDown = true
			editBox.hooks.OnKeyDown(editBox, "C")
			assert.is_false(frames[1].shown)
		end)

		it("stays open for C on its own, or another key with Ctrl", function()
			CopyBox:Show("T", "x", "i")
			editBox.hooks.OnKeyDown(editBox, "C")
			ctrlDown = true
			editBox.hooks.OnKeyDown(editBox, "A")
			assert.is_true(frames[1].shown)
		end)

		it("puts the text back when it is typed over", function()
			CopyBox:Show("T", "the log", "i")
			local box = boxes[1]
			local before = editBox.highlighted
			box.callbacks.OnTextChanged(box, "OnTextChanged", "the log plus typing")
			assert.equal("the log", box.text)
			assert.equal(before + 1, editBox.highlighted)
		end)

		it("leaves it alone when the text is unchanged", function()
			CopyBox:Show("T", "the log", "i")
			local box = boxes[1]
			local before = editBox.highlighted
			box.callbacks.OnTextChanged(box, "OnTextChanged", "the log")
			assert.equal(before, editBox.highlighted)
		end)

		it("replaces a window that is already open", function()
			CopyBox:Show("One", "a", "i")
			CopyBox:Show("Two", "b", "i")
			assert.equal(2, #frames)
			assert.is_false(frames[1].shown)
			assert.is_true(frames[2].shown)
			assert.equal(1, #released)
		end)

		it("does nothing on a copy key once it is closed, even on a recycled edit box", function()
			CopyBox:Show("T", "x", "i")
			frames[1]:Hide()
			ctrlDown = true
			assert.has_no.errors(function()
				editBox.hooks.OnKeyDown(editBox, "C")
			end)
			assert.equal(1, #released)
		end)

		it("installs its key hook only once per edit box", function()
			local installs = 0
			function editBox:HookScript(name, fn)
				installs = installs + 1
				self.hooks[name] = fn
			end
			CopyBox:Show("T", "x", "i")
			frames[1]:Hide()
			CopyBox:Show("T", "y", "i")
			assert.equal(1, installs)
		end)
	end)
end)
