local assert = require("luassert")
local busted = require("busted")
local before_each = busted.before_each
local after_each = busted.after_each
local describe = busted.describe
local it = busted.it

describe("ConfirmDialog", function()
	local ConfirmDialog, created, textures, realCreateFrame, realUIParent

	--- A frame that records what the dialog does to it. Any method the dialog calls that is not
	--- listed here does nothing.
	local function fakeFrame()
		local f = { scripts = {}, shown = false, text = nil, propagate = nil, points = {} }
		setmetatable(f, {
			-- Methods are capitalised; any other missing key is a missing field, as on a real frame.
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
		function f:GetStringWidth()
			return #(self.text or "") * 7
		end
		function f:GetFontString()
			return self
		end
		function f:SetWidth(width)
			self.width = width
		end
		function f:SetHeight(height)
			self.height = height
		end
		function f:SetSize(width, height)
			self.width, self.height = width, height
		end
		function f:ClearAllPoints()
			self.points = {}
		end
		function f:SetPoint(...)
			table.insert(self.points, { ... })
		end
		function f:SetPropagateKeyboardInput(value)
			self.propagate = value
		end
		function f:CreateFontString()
			local fontString = fakeFrame()
			self.fontStrings = self.fontStrings or {}
			table.insert(self.fontStrings, fontString)
			return fontString
		end
		function f:CreateTexture()
			local texture = fakeFrame()
			table.insert(textures, texture)
			return texture
		end
		function f:SetColorTexture(r, g, b, a)
			self.color = { r, g, b, a }
		end
		return f
	end

	before_each(function()
		created, textures = {}, {}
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

	describe("layout", function()
		it("fills the background with an opaque color, so the window behind does not show through", function()
			show()
			local fill = textures[1]
			assert.is_not_nil(fill)
			assert.equal(1, fill.color[4])
		end)

		it("keeps short labels at the minimum button width and the dialog at its base width", function()
			local _, frame, accept, cancel = show()
			assert.equal(120, accept.width)
			assert.equal(120, cancel.width)
			assert.equal(380, frame.width)
		end)

		it("widens a button for a long label, so the text stays inside it", function()
			local _, _, accept = show({ acceptText = "Yes, Disable Interactions" })
			-- The fake measures 7 pixels a character; the button needs the text plus padding.
			assert.is_true(accept.width >= #"Yes, Disable Interactions" * 7 + 40)
		end)

		it("widens the dialog when two long buttons would not fit", function()
			local _, frame, accept, cancel = show({
				acceptText = "Yes, Disable Every Interaction With Rows",
				cancelText = "No, Keep Interactions Exactly As They Are",
			})
			assert.is_true(frame.width >= accept.width + cancel.width + 12 + 40)
		end)

		it("puts the second button just right of the first, with a gap", function()
			local _, _, accept, cancel = show({ acceptText = "Yes, Disable Interactions" })
			local point = cancel.points[1]
			assert.equal("LEFT", point[1])
			assert.equal(accept, point[2])
			assert.equal("RIGHT", point[3])
			assert.equal(12, point[4])
		end)

		it("wraps the question inside the dialog's margins", function()
			local _, frame = show()
			local label = frame.fontStrings[1]
			assert.equal(frame.width - 40, label.width)
		end)

		it("sizes the dialog's height from the wrapped text", function()
			local _, frame = show()
			assert.equal(30 + 56 + 20, frame.height)
		end)
	end)
end)
