local assert = require("luassert")
local busted = require("busted")
local before_each = busted.before_each
local after_each = busted.after_each
local describe = busted.describe
local it = busted.it

describe("ConfirmDialog", function()
	local ConfirmDialog, created, realCreateFrame, realUIParent

	--- A frame that records what the dialog does to it. Any method the dialog calls that is not
	--- listed here does nothing.
	local function fakeFrame()
		local f = { scripts = {}, shown = false, text = nil, propagate = nil }
		setmetatable(f, {
			__index = function()
				return function() end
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
		end
		function f:IsShown()
			return self.shown
		end
		function f:SetText(text)
			self.text = text
		end
		function f:GetStringHeight()
			return 30
		end
		function f:SetPropagateKeyboardInput(value)
			self.propagate = value
		end
		function f:CreateFontString()
			return fakeFrame()
		end
		return f
	end

	before_each(function()
		created = {}
		realCreateFrame, realUIParent = _G.CreateFrame, _G.UIParent
		_G.UIParent = {}
		_G.CreateFrame = function()
			local f = fakeFrame()
			table.insert(created, f)
			return f
		end
		local ns = {}
		ConfirmDialog = assert(loadfile("RPGLootFeed/utils/ConfirmDialog.lua"))("TestAddon", ns)
	end)

	after_each(function()
		_G.CreateFrame, _G.UIParent = realCreateFrame, realUIParent
	end)

	local function show(overrides)
		local calls = { accepted = 0, cancelled = 0 }
		local options = {
			text = "Are you sure?",
			acceptText = "Yes",
			cancelText = "No",
			onAccept = function()
				calls.accepted = calls.accepted + 1
			end,
			onCancel = function()
				calls.cancelled = calls.cancelled + 1
			end,
		}
		for k, v in pairs(overrides or {}) do
			options[k] = v
		end
		ConfirmDialog:Show(options)
		-- created[1] is the dialog frame, then the accept and cancel buttons.
		return calls, created[1], created[2], created[3]
	end

	it("shows the question and the button labels", function()
		local _, frame, accept, cancel = show()
		assert.is_true(frame.shown)
		assert.is_true(ConfirmDialog:IsShown())
		assert.equal("Yes", accept.text)
		assert.equal("No", cancel.text)
	end)

	it("runs onAccept, only, when the accept button is clicked, and closes", function()
		local calls, frame, accept = show()
		accept.scripts.OnClick()
		assert.same({ accepted = 1, cancelled = 0 }, calls)
		assert.is_false(frame.shown)
		assert.is_false(ConfirmDialog:IsShown())
	end)

	it("runs onCancel, only, when the cancel button is clicked, and closes", function()
		local calls, frame, _, cancel = show()
		cancel.scripts.OnClick()
		assert.same({ accepted = 0, cancelled = 1 }, calls)
		assert.is_false(frame.shown)
	end)

	it("cancels on Escape and keeps the key from reaching the game", function()
		local calls, frame = show()
		frame.scripts.OnKeyDown(frame, "ESCAPE")
		assert.same({ accepted = 0, cancelled = 1 }, calls)
		assert.is_false(frame.propagate)
		assert.is_false(frame.shown)
	end)

	it("passes other keys on to the game and stays open", function()
		local calls, frame = show()
		frame.scripts.OnKeyDown(frame, "W")
		assert.is_true(frame.propagate)
		assert.same({ accepted = 0, cancelled = 0 }, calls)
		assert.is_true(frame.shown)
	end)

	it("counts a question that is replaced as cancelled", function()
		local first = show()
		local second = show({ text = "Another?" })
		assert.equal(1, first.cancelled)
		assert.equal(0, second.cancelled)
		assert.is_true(ConfirmDialog:IsShown())
	end)

	it("builds its frame once and reuses it", function()
		show()
		show()
		show()
		assert.equal(3, #created) -- the dialog and its two buttons
	end)

	it("copes with a missing callback", function()
		local _, _, accept, cancel = show({ onAccept = false, onCancel = false })
		assert.has_no.errors(function()
			accept.scripts.OnClick()
		end)
		ConfirmDialog:Show({ text = "x", acceptText = "a", cancelText = "c" })
		assert.has_no.errors(function()
			cancel.scripts.OnClick()
		end)
	end)

	it("ignores a second click once an answer was given", function()
		local calls, _, accept, cancel = show()
		accept.scripts.OnClick()
		cancel.scripts.OnClick()
		accept.scripts.OnClick()
		assert.same({ accepted = 1, cancelled = 0 }, calls)
	end)
end)
