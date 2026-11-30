local nsMocks = require("RPGLootFeed_spec._mocks.Internal.addonNamespace")
local rowFrameMocks = require("RPGLootFeed_spec._mocks.Internal.LootDisplayRowFrame")
local assert = require("luassert")
local match = require("luassert.match")
local busted = require("busted")
local before_each = busted.before_each
local describe = busted.describe
local it = busted.it
local stub = busted.stub
local spy = busted.spy

local MIXIN_FILE = "RPGLootFeed/LootDisplay/LootDisplayFrame/LootDisplayRow/RowAnimationMixin.lua"

describe("RLF_RowAnimationMixin shift animation", function()
	local ns, row, frame

	--- Returns a minimal mock Translation animation.
	local function mockTranslation()
		local t = {}
		stub(t, "SetDuration")
		stub(t, "SetSmoothing")
		stub(t, "SetOffset")
		return t
	end

	--- Returns a mock AnimationGroup that captures OnFinished and supports
	--- CreateAnimation("Translation") to produce a mock Translation.
	local function mockAnimationGroup()
		local ag = {}
		stub(ag, "Stop")
		stub(ag, "Play")
		stub(ag, "IsPlaying")
		stub(ag, "SetToFinalAlpha")
		ag._onFinished = nil
		ag.SetScript = function(self, event, fn)
			if event == "OnFinished" then
				self._onFinished = fn
			end
		end
		ag.CreateAnimation = function(self, animType)
			if animType == "Translation" then
				ag.translation = mockTranslation()
				return ag.translation
			end
		end
		return ag
	end

	--- Mixes all RLF_RowAnimationMixin methods onto `row`, sets up a controlled
	--- `CreateAnimationGroup`, and stubs the layout methods AnimateShift needs.
	local function setupRowWithMockAnimGroup(ag)
		row.CreateAnimationGroup = function()
			return ag
		end
		stub(row, "GetParent").returns(frame)
		stub(row, "GetBottom").returns(200)
		stub(row, "GetTop").returns(200)
		stub(row, "ClearAllPoints")
		stub(row, "SetPoint")
		stub(row, "SetFrameLevel")
		stub(row, "GetFrameLevel").returns(498)
		stub(row, "UpdatePosition")
	end

	before_each(function()
		ns = nsMocks:unitLoadedAfter(nsMocks.LoadSections.All)
		assert(loadfile(MIXIN_FILE))("TestAddon", ns)

		row = rowFrameMocks.new()
		for k, v in pairs(RLF_RowAnimationMixin) do
			row[k] = v
		end
		row.frameType = ns.Frames.MAIN

		frame = {
			vertDir = "BOTTOM",
			frameType = ns.Frames.MAIN,
			shiftingRowCount = 0,
		}
		stub(frame, "GetBottom").returns(100)
		frame.GetTop = function()
			return 400
		end

		stub(ns.DbAccessor, "Animations").returns({
			reposition = { duration = 0.2 },
		})
	end)

	-- ── HandlerOnRightClick ───────────────────────────────────────────────

	describe("HandlerOnRightClick", function()
		local onMouseUp

		before_each(function()
			row.SetScript = function(_, event, fn)
				if event == "OnMouseUp" then
					onMouseUp = fn
				end
			end
			row.ExitAnimation = {
				IsPlaying = function()
					return true
				end,
				Stop = spy.new(function() end),
				Play = spy.new(function() end),
				fadeOut = { SetStartDelay = spy.new(function() end) },
			}
			row.IsInteractionAllowed = function()
				return true
			end
			row:HandlerOnRightClick()
		end)

		it("dismisses the row on right-click", function()
			onMouseUp(row, "RightButton")
			assert.spy(row.ExitAnimation.Play).was.called(1)
			assert.spy(row.ExitAnimation.fadeOut.SetStartDelay).was.called_with(row.ExitAnimation.fadeOut, 0)
		end)

		it("ignores other buttons", function()
			onMouseUp(row, "LeftButton")
			assert.spy(row.ExitAnimation.Play).was_not.called()
		end)

		it("ignores right-click when right-click dismiss is not allowed", function()
			row.IsInteractionAllowed = function()
				return false
			end
			onMouseUp(row, "RightButton")
			assert.spy(row.ExitAnimation.Play).was_not.called()
		end)

		it("does not dismiss history rows or loot roll rows", function()
			row.isHistoryMode = true
			onMouseUp(row, "RightButton")
			row.isHistoryMode = false
			row._isLootRollRow = true
			onMouseUp(row, "RightButton")
			assert.spy(row.ExitAnimation.Play).was_not.called()
		end)
	end)

	-- ── StyleHighlightBorder ──────────────────────────────────────────────

	describe("StyleHighlightBorder", function()
		local scripts

		before_each(function()
			scripts = {}
			local ag = {}
			stub(ag, "SetToFinalAlpha")
			stub(ag, "SetLooping")
			ag.SetScript = function(_, event, fn)
				scripts[event] = fn
			end
			ag.CreateAnimation = function()
				local a = {}
				stub(a, "SetTarget")
				stub(a, "SetOrder")
				stub(a, "SetFromAlpha")
				stub(a, "SetToAlpha")
				stub(a, "SetSmoothing")
				stub(a, "SetDuration")
				stub(a, "SetStartDelay")
				return a
			end
			row.HighlightAnimation = nil -- the shared row mock pre-creates one
			row.CreateAnimationGroup = function()
				return ag
			end
			for _, name in ipairs({ "TopBorder", "RightBorder", "BottomBorder", "LeftBorder" }) do
				row[name] = row[name] or {}
				stub(row[name], "SetHeight")
				stub(row[name], "SetWidth")
			end
			stub(row, "ResetHighlightBorder")
			ns.DbAccessor.Animations.returns({
				update = { disableHighlight = false, duration = 0.3, loop = true },
			})
			ns.PerfPixel = {
				PScale = function(v)
					return v
				end,
			}
		end)

		it("resets the borders when the highlight animation finishes", function()
			row:StyleHighlightBorder()
			scripts.OnFinished()
			assert.stub(row.ResetHighlightBorder).was.called(1)
		end)

		it("resets the borders when the highlight animation is stopped mid-fade", function()
			row:StyleHighlightBorder()
			scripts.OnStop()
			assert.stub(row.ResetHighlightBorder).was.called(1)
		end)

		it("only installs the reset scripts once per row", function()
			row:StyleHighlightBorder()
			local onStop = scripts.OnStop
			row:StyleHighlightBorder()
			assert.equal(onStop, scripts.OnStop)
		end)
	end)

	-- ── HighlightIcon ─────────────────────────────────────────────────────

	describe("HighlightIcon", function()
		local glow

		before_each(function()
			glow = {
				SetDesaturated = stub.new(),
				SetVertexColor = stub.new(),
				SetAlpha = stub.new(),
				Show = stub.new(),
			}
			row.glowTexture = glow
			row.glowAnimationGroup = { Play = stub.new() }
			row.highlight = true
			row.type = "ItemLoot"
			stub(row, "IsShifting").returns(false)
		end)

		it("tints the desaturated glow with the highlight reason color", function()
			row.highlightColor = { 0.64, 0.21, 0.93 }

			row:HighlightIcon()

			assert.stub(glow.SetDesaturated).was.called_with(glow, true)
			assert.stub(glow.SetVertexColor).was.called_with(glow, 0.64, 0.21, 0.93)
			assert.stub(row.glowAnimationGroup.Play).was.called()
		end)

		it("restores the stock glow when there is no highlight color", function()
			row.highlightColor = nil

			row:HighlightIcon()

			assert.stub(glow.SetDesaturated).was.called_with(glow, false)
			assert.stub(glow.SetVertexColor).was.called_with(glow, 1, 1, 1)
		end)

		it("shows no glow for the None style", function()
			row.highlightStyle = "none"
			stub(row, "ApplyStaticHighlight")

			row:HighlightIcon()

			assert.stub(glow.Show).was_not.called()
			assert.stub(row.glowAnimationGroup.Play).was_not.called()
			assert.stub(row.ApplyStaticHighlight).was_not.called()
		end)

		it("shows a corner indicator instead of the glow", function()
			row.highlightStyle = "indicator"
			row.highlightIndicator = { atlas = "bags-greenarrow", corner = "TOPRIGHT" }
			row.highlightColor = { 0, 1, 0 }
			stub(row, "ApplyIndicator").returns(true)

			row:HighlightIcon()

			assert.stub(row.ApplyIndicator).was.called_with(row, row.highlightIndicator, row.highlightColor)
			assert.stub(glow.Show).was_not.called()
		end)

		it("falls back to the glow when the indicator's atlas is missing", function()
			row.highlightStyle = "indicator"
			row.highlightIndicator = { atlas = "gone", corner = "TOPRIGHT" }
			stub(row, "ApplyIndicator").returns(false)

			row:HighlightIcon()

			assert.stub(glow.Show).was.called()
			assert.stub(row.glowAnimationGroup.Play).was.called()
		end)

		it("hands the tint and border styles to ApplyStaticHighlight instead of the glow", function()
			row.highlightStyle = "rowTint"
			row.highlightColor = { 1, 0, 0 }
			stub(row, "ApplyStaticHighlight")

			row:HighlightIcon()

			assert.stub(row.ApplyStaticHighlight).was.called_with(row, "rowTint", row.highlightColor)
			assert.stub(glow.Show).was_not.called()
			assert.stub(row.glowAnimationGroup.Play).was_not.called()
		end)
	end)

	-- ── ApplyIndicator ────────────────────────────────────────────────────

	describe("ApplyIndicator", function()
		local function fakeTexture()
			local t = { shown = false, points = {} }
			t.ClearAllPoints = function(self)
				self.points = {}
			end
			t.SetPoint = function(self, ...)
				table.insert(self.points, { ... })
			end
			t.SetTexture = function() end
			t.SetVertexColor = function(self, r, g, b, a)
				self.color = { r, g, b, a }
			end
			t.SetAtlas = function(self, atlas)
				self.atlas = atlas
			end
			t.Show = function(self)
				self.shown = true
			end
			t.Hide = function(self)
				self.shown = false
			end
			return t
		end

		before_each(function()
			row.Icon = {
				GetWidth = function()
					return 18
				end,
				CreateTexture = function()
					return fakeTexture()
				end,
			}
			ns.PerfPixel = {
				PSize = function(texture, w, h)
					texture.size = { w, h }
				end,
			}
			ns.WoWAPI = ns.WoWAPI or {}
			ns.WoWAPI.ItemLoot = {
				AtlasIsMissing = function()
					return false
				end,
			}
			ns.HighlightCorner = { TOPRIGHT = "TOPRIGHT" }
		end)

		it("pins the atlas to the chosen corner on a square in the reason's color", function()
			local shown = row:ApplyIndicator({ atlas = "bags-greenarrow", corner = "BOTTOMLEFT" }, { 0.1, 0.9, 0.2 })

			assert.is_true(shown)
			assert.equal("bags-greenarrow", row.highlightIndicatorIcon.atlas)
			assert.same({ "CENTER", row.Icon, "BOTTOMLEFT", 0, 0 }, row.highlightIndicatorBackdrop.points[1])
			assert.same({ 0.1, 0.9, 0.2 }, { unpack(row.highlightIndicatorBackdrop.color, 1, 3) })
			assert.is_true(row.highlightIndicatorIcon.shown)
		end)

		it("sizes the indicator from the icon, with a floor", function()
			row:ApplyIndicator({ atlas = "a", corner = "TOPRIGHT" }, nil)
			assert.same({ 10, 10 }, row.highlightIndicatorBackdrop.size)
			assert.same({ 8, 8 }, row.highlightIndicatorIcon.size)
		end)

		it("reports false and draws nothing when the atlas is known to be missing", function()
			ns.WoWAPI.ItemLoot.AtlasIsMissing = function()
				return true
			end
			assert.is_false(row:ApplyIndicator({ atlas = "gone", corner = "TOPRIGHT" }, nil))
			assert.is_nil(row.highlightIndicatorIcon)
		end)

		it("is hidden again when the row is recycled", function()
			row:ApplyIndicator({ atlas = "a", corner = "TOPRIGHT" }, nil)
			row:ResetHighlightStyle()
			assert.is_false(row.highlightIndicatorIcon.shown)
			assert.is_false(row.highlightIndicatorBackdrop.shown)
		end)
	end)

	-- ── ApplyJunkIndicator ───────────────────────────────────────────────

	describe("ApplyJunkIndicator", function()
		local function fakeTexture()
			local t = { shown = false, points = {} }
			t.ClearAllPoints = function(self)
				self.points = {}
			end
			t.SetPoint = function(self, ...)
				table.insert(self.points, { ... })
			end
			t.SetAtlas = function(self, atlas)
				self.atlas = atlas
			end
			t.Show = function(self)
				self.shown = true
			end
			t.Hide = function(self)
				self.shown = false
			end
			return t
		end

		before_each(function()
			row.Icon = {
				GetWidth = function()
					return 18
				end,
				CreateTexture = function()
					return fakeTexture()
				end,
			}
			ns.PerfPixel = {
				PSize = function(texture, w, h)
					texture.size = { w, h }
				end,
			}
			ns.WoWAPI = ns.WoWAPI or {}
			ns.WoWAPI.ItemLoot = {
				AtlasIsMissing = function()
					return false
				end,
			}
			ns.JUNK_COIN_ATLAS = "bags-junkcoin"
			ns.HighlightCorner = { BOTTOMRIGHT = "BOTTOMRIGHT" }
		end)

		it("draws Blizzard's junk coin inside the chosen corner of the icon", function()
			assert.is_true(row:ApplyJunkIndicator("TOPRIGHT"))
			assert.equal("bags-junkcoin", row.junkIndicatorIcon.atlas)
			assert.same({ "TOPRIGHT", row.Icon, "TOPRIGHT", 0, 0 }, row.junkIndicatorIcon.points[1])
			assert.is_true(row.junkIndicatorIcon.shown)
		end)

		it("uses the bottom right corner when none is given", function()
			row:ApplyJunkIndicator(nil)
			assert.equal("BOTTOMRIGHT", row.junkIndicatorIcon.points[1][1])
		end)

		it("sizes the coin from the icon, with a floor", function()
			row:ApplyJunkIndicator("BOTTOMRIGHT")
			assert.same({ 10, 10 }, row.junkIndicatorIcon.size)
		end)

		it("moves when drawn again for another corner", function()
			row:ApplyJunkIndicator("TOPRIGHT")
			row:ApplyJunkIndicator("BOTTOMLEFT")
			assert.equal(1, #row.junkIndicatorIcon.points)
			assert.equal("BOTTOMLEFT", row.junkIndicatorIcon.points[1][1])
		end)

		it("draws nothing when the client is known to lack the atlas", function()
			ns.WoWAPI.ItemLoot.AtlasIsMissing = function()
				return true
			end
			assert.is_false(row:ApplyJunkIndicator("BOTTOMRIGHT"))
			assert.is_nil(row.junkIndicatorIcon)
		end)

		it("is hidden again when the row is recycled", function()
			row:ApplyJunkIndicator("BOTTOMRIGHT")
			row:ResetHighlightStyle()
			assert.is_false(row.junkIndicatorIcon.shown)
		end)
	end)

	-- ── StyleShiftAnimation ───────────────────────────────────────────────

	describe("StyleShiftAnimation", function()
		it("creates ShiftAnimation group and a Translation child", function()
			local ag = mockAnimationGroup()
			setupRowWithMockAnimGroup(ag)

			row:StyleShiftAnimation()

			assert.equal(ag, row.ShiftAnimation)
			assert.is_not_nil(row.ShiftAnimation.translation)
			assert.stub(ag.SetToFinalAlpha).was.called_with(match.ref(ag), false)
		end)

		it("does not recreate when ShiftAnimation already exists", function()
			local ag = mockAnimationGroup()
			setupRowWithMockAnimGroup(ag)
			row:StyleShiftAnimation()
			local firstAg = row.ShiftAnimation

			row:StyleShiftAnimation()

			assert.equal(firstAg, row.ShiftAnimation)
		end)

		it("registers an OnFinished script", function()
			local ag = mockAnimationGroup()
			setupRowWithMockAnimGroup(ag)

			row:StyleShiftAnimation()

			assert.is_function(ag._onFinished)
		end)
	end)

	-- ── GetVisualEdgeY / AbsorbSlideIn ────────────────────────────────────
	-- Animations are render-only, so layout edges miss a row that is mid-animation.

	describe("visual position of an animating row", function()
		--- A Translation mid-flight: offsetY total, `progress` of the way along.
		local function playingTranslation(offsetY, progress)
			return {
				IsPlaying = function()
					return true
				end,
				GetOffset = function()
					return 0, offsetY
				end,
				SetOffset = spy.new(function() end),
				GetSmoothProgress = function()
					return progress
				end,
			}
		end

		before_each(function()
			stub(row, "GetBottom").returns(200)
			stub(row, "GetTop").returns(222)
		end)

		it("is the anchored edge when nothing is animating", function()
			assert.equal(200, row:GetVisualEdgeY("BOTTOM"))
			assert.equal(222, row:GetVisualEdgeY("TOP"))
		end)

		it("adds the distance a running shift has already covered", function()
			-- A shift of -30 (down) that is a third done has moved the row -10.
			row.ShiftAnimation = { translation = playingTranslation(-30, 1 / 3) }

			assert.is_near(190, row:GetVisualEdgeY("BOTTOM"), 0.001)
		end)

		it("adds the distance a vertical slide-in has already covered", function()
			-- The row is anchored a row-height below its resting place; the slide is half done.
			row.EnterAnimation = { slideIn = playingTranslation(22, 0.5) }

			assert.is_near(211, row:GetVisualEdgeY("BOTTOM"), 0.001)
		end)

		it("adds a shift and a slide-in that are both running", function()
			row.ShiftAnimation = { translation = playingTranslation(-30, 0.5) }
			row.EnterAnimation = { slideIn = playingTranslation(22, 0.5) }

			assert.is_near(196, row:GetVisualEdgeY("BOTTOM"), 0.001)
		end)

		it("ignores a Translation that is not playing", function()
			local finished = playingTranslation(-30, 1)
			finished.IsPlaying = function()
				return false
			end
			row.ShiftAnimation = { translation = finished }

			assert.equal(200, row:GetVisualEdgeY("BOTTOM"))
		end)

		it("falls back to GetProgress where GetSmoothProgress is missing", function()
			local t = playingTranslation(-30, 0)
			t.GetSmoothProgress = nil
			t.GetProgress = function()
				return 0.5
			end
			row.ShiftAnimation = { translation = t }

			assert.is_near(185, row:GetVisualEdgeY("BOTTOM"), 0.001)
		end)

		it("zeroes only the vertical offset of a playing slide-in", function()
			local slideIn = playingTranslation(22, 0.5)
			slideIn.GetOffset = function()
				return 7, 22
			end
			row.EnterAnimation = { slideIn = slideIn }

			row:AbsorbSlideIn()

			assert.spy(slideIn.SetOffset).was.called_with(slideIn, 7, 0)
		end)

		it("puts a sideways slide's start anchor back after a re-anchor", function()
			local slideIn = playingTranslation(0, 0.5)
			-- Slide Left: the row starts 400 to the right and the Translation moves it -400.
			slideIn.GetOffset = function()
				return -400, 0
			end
			row.EnterAnimation = { slideIn = slideIn }
			stub(row, "SetPoint")

			row:ReapplySlideStart()

			assert.stub(row.SetPoint).was.called_with(row, "LEFT", 400, 0)
		end)

		it("anchors a Slide Right start on the right edge", function()
			local slideIn = playingTranslation(0, 0.5)
			slideIn.GetOffset = function()
				return 400, 0
			end
			row.EnterAnimation = { slideIn = slideIn }
			stub(row, "SetPoint")

			row:ReapplySlideStart()

			assert.stub(row.SetPoint).was.called_with(row, "RIGHT", -400, 0)
		end)

		it("does not re-add a vertical slide start a shift has absorbed", function()
			local slideIn = playingTranslation(0, 0.5)
			slideIn.GetOffset = function()
				return 0, 0
			end
			row.EnterAnimation = { slideIn = slideIn }
			row.anchorTo = {}
			row.anchorPoint = "BOTTOM"
			stub(row, "SetPoint")

			row:ReapplySlideStart()

			assert.stub(row.SetPoint).was_not.called()
		end)

		it("does nothing when no slide-in is playing", function()
			stub(row, "SetPoint")
			row:ReapplySlideStart()
			assert.stub(row.SetPoint).was_not.called()
		end)

		it("leaves a slide-in that is not playing alone", function()
			local slideIn = playingTranslation(22, 1)
			slideIn.IsPlaying = function()
				return false
			end
			row.EnterAnimation = { slideIn = slideIn }

			row:AbsorbSlideIn()

			assert.spy(slideIn.SetOffset).was_not.called()
		end)
	end)

	-- ── OnSlideInFinished ─────────────────────────────────────────────────

	describe("OnSlideInFinished", function()
		before_each(function()
			stub(row, "GetParent").returns(frame)
			stub(row, "ClearAllPoints")
			stub(row, "SetPoint")
			stub(row, "UpdatePosition")
			row.waiting = true
		end)

		it("puts a plain row back on the chain", function()
			row:OnSlideInFinished()

			assert.stub(row.ClearAllPoints).was.called(1)
			assert.stub(row.UpdatePosition).was.called_with(match.ref(row), match.ref(frame))
			assert.is_false(row.waiting)
		end)

		it("keeps a pinned row at its pin, not the chain", function()
			row.isPinned = true
			row.pinnedFrameOffset = 77

			row:OnSlideInFinished()

			assert.stub(row.UpdatePosition).was_not.called()
			assert.stub(row.SetPoint).was.called_with(match.ref(row), "BOTTOM", match.ref(frame), "BOTTOM", 0, 77)
			assert.is_false(row.waiting)
		end)

		it("keeps a shifting row at the shift's anchor, not the chain", function()
			row.ShiftAnimation = {
				IsPlaying = function()
					return true
				end,
			}
			row._shiftAnchorY = 55

			row:OnSlideInFinished()

			assert.stub(row.UpdatePosition).was_not.called()
			assert.stub(row.SetPoint).was.called_with(match.ref(row), "BOTTOM", match.ref(frame), "BOTTOM", 0, 55)
			assert.is_false(row.waiting)
		end)

		it("only clears the anchors when the row has no parent", function()
			row.GetParent = function()
				return nil
			end

			row:OnSlideInFinished()

			assert.stub(row.ClearAllPoints).was.called(1)
			assert.stub(row.UpdatePosition).was_not.called()
			assert.is_true(row.waiting)
		end)
	end)

	-- ── AnimateShift ──────────────────────────────────────────────────────

	describe("AnimateShift", function()
		it("reads duration from DB and sets it on the translation", function()
			local ag = mockAnimationGroup()
			stub(ns.DbAccessor, "Animations").returns({ reposition = { duration = 0.3 } })
			setupRowWithMockAnimGroup(ag)

			row:AnimateShift(30, 230)

			assert.stub(ag.translation.SetDuration).was.called_with(ag.translation, 0.3)
		end)

		it("sets correct frame-relative anchor for a growUp (BOTTOM) feed", function()
			-- frame:GetBottom() = 100
			-- yDelta = 30, oldEdgeY = 230 → offset from frame = 230 - 100 = 130
			local ag = mockAnimationGroup()
			frame.vertDir = "BOTTOM"
			setupRowWithMockAnimGroup(ag)
			stub(frame, "GetBottom").returns(100)

			row:AnimateShift(30, 230)

			assert.stub(row.ClearAllPoints).was.called(1)
			assert.stub(row.SetPoint).was.called_with(match.ref(row), "BOTTOM", match.ref(frame), "BOTTOM", 0, 130)
		end)

		it("sets correct frame-relative anchor for a growDown (TOP) feed", function()
			-- frame:GetTop() = 500
			-- yDelta = -20, oldEdgeY = 280 → offset from frame = 280 - 500 = -220
			local ag = mockAnimationGroup()
			frame.vertDir = "TOP"
			setupRowWithMockAnimGroup(ag)
			frame.GetTop = function()
				return 500
			end

			row:AnimateShift(-20, 280)

			assert.stub(row.ClearAllPoints).was.called(1)
			assert.stub(row.SetPoint).was.called_with(match.ref(row), "TOP", match.ref(frame), "TOP", 0, -220)
		end)

		it("sets translation offset to -yDelta", function()
			local ag = mockAnimationGroup()
			frame.vertDir = "BOTTOM"
			setupRowWithMockAnimGroup(ag)

			row:AnimateShift(30, 230)

			assert.stub(ag.translation.SetOffset).was.called_with(ag.translation, 0, -30)
		end)

		it("stores pre-computed final frame-relative offset", function()
			local ag = mockAnimationGroup()
			frame.vertDir = "BOTTOM"
			setupRowWithMockAnimGroup(ag)
			stub(frame, "GetBottom").returns(100)

			-- yDelta = 30, oldEdgeY = 230 → newEdgeY = 200 → finalOffset = 200 - 100 = 100
			row:AnimateShift(30, 230)

			assert.equal(100, row._shiftFinalFrameOffset)
		end)

		it("stores current frame level for OnFinished", function()
			local ag = mockAnimationGroup()
			frame.vertDir = "BOTTOM"
			setupRowWithMockAnimGroup(ag)
			stub(row, "GetFrameLevel").returns(497)

			row:AnimateShift(30, 230)

			assert.equal(497, row._shiftFinalFrameLevel)
		end)

		it("increments frame.shiftingRowCount", function()
			local ag = mockAnimationGroup()
			frame.shiftingRowCount = 0
			setupRowWithMockAnimGroup(ag)

			row:AnimateShift(30, 230)

			assert.equal(1, frame.shiftingRowCount)
		end)

		it("plays the ShiftAnimation", function()
			local ag = mockAnimationGroup()
			setupRowWithMockAnimGroup(ag)

			row:AnimateShift(30, 230)

			assert.stub(ag.Play).was.called(1)
		end)

		it("does not re-anchor the row when GetParent is nil", function()
			local ag = mockAnimationGroup()
			setupRowWithMockAnimGroup(ag)
			stub(row, "GetParent").returns(nil)

			-- Should not error
			row:AnimateShift(30, 230)

			assert.stub(row.ClearAllPoints).was_not.called()
			assert.stub(row.SetPoint).was_not.called()
		end)
	end)

	-- ── ShiftAnimation OnFinished callback ────────────────────────────────

	describe("ShiftAnimation OnFinished", function()
		local ag

		before_each(function()
			ag = mockAnimationGroup()
			setupRowWithMockAnimGroup(ag)
			row:StyleShiftAnimation()
		end)

		it("anchors at pre-computed final position and frame level on finish", function()
			row._shiftFinalFrameOffset = 100
			row._shiftFinalFrameLevel = 497
			frame.shiftingRowCount = 2
			frame.RestoreRowChain = spy.new(function() end)
			ag._onFinished()
			assert.stub(row.ClearAllPoints).was.called(1)
			assert.stub(row.SetPoint).was.called_with(match.ref(row), "BOTTOM", match.ref(frame), "BOTTOM", 0, 100)
			assert.stub(row.SetFrameLevel).was.called_with(match.ref(row), 497)
		end)

		it("decrements frame.shiftingRowCount by 1", function()
			row._shiftFinalFrameOffset = 100
			frame.shiftingRowCount = 2
			ag._onFinished()
			assert.equal(1, frame.shiftingRowCount)
		end)

		it("clamps shiftingRowCount to 0 if already 0", function()
			row._shiftFinalFrameOffset = 100
			frame.shiftingRowCount = 0
			frame.RestoreRowChain = spy.new(function() end)
			ag._onFinished()
			assert.equal(0, frame.shiftingRowCount)
		end)

		it("does not send RLF_ROW_RETURNED when count > 0 after decrement", function()
			row._shiftFinalFrameOffset = 100
			frame.shiftingRowCount = 2
			ag._onFinished()
			assert.spy(nsMocks.SendMessage).was_not.called()
		end)

		it("calls RestoreRowChain and sends RLF_ROW_RETURNED when shiftingRowCount reaches 0", function()
			row._shiftFinalFrameOffset = 100
			frame.shiftingRowCount = 1
			frame.RestoreRowChain = spy.new(function() end)
			ag._onFinished()
			assert.spy(frame.RestoreRowChain).was.called(1)
			assert.spy(nsMocks.SendMessage).was.called_with(ns, "RLF_ROW_RETURNED", frame.frameType)
		end)

		it("does nothing safely when GetParent returns nil", function()
			stub(row, "GetParent").returns(nil)
			-- Should not error
			ag._onFinished()
		end)
	end)

	-- ── StopAllAnimations ─────────────────────────────────────────────────

	describe("StopAllAnimations", function()
		before_each(function()
			-- Nil out all the optional animation groups to avoid nil-index errors
			row.glowAnimationGroup = nil
			row.EnterAnimation = nil
			row.ExitAnimation = nil
			row.HighlightFadeIn = nil
			row.HighlightFadeOut = nil
			row.HighlightAnimation = nil
			row.ElementFadeInAnimation = nil
			stub(row, "StopScriptedEffects")
			stub(row, "ResetTimerBar")
		end)

		it("stops ShiftAnimation when present", function()
			local ag = mockAnimationGroup()
			row.ShiftAnimation = ag

			row:StopAllAnimations()

			assert.stub(ag.Stop).was.called(1)
		end)

		it("does not restart a glow paused by a shift when the row is released", function()
			local glow = {
				Stop = spy.new(function() end),
				Play = spy.new(function() end),
			}
			row.glowAnimationGroup = glow
			row.ShiftAnimation = { Stop = spy.new(function() end) }
			row._glowWasPlaying = true
			row:StopAllAnimations()
			assert.spy(glow.Play).was_not.called()
			assert.is_false(row._glowWasPlaying)
		end)

		it("does not error when ShiftAnimation is absent", function()
			row.ShiftAnimation = nil

			-- Should not error
			row:StopAllAnimations()
		end)
	end)

	-- ── SetUpHoverEffect pin / unpin integration ──────────────────────

	describe("SetUpHoverEffect hover pin integration", function()
		local onEnter, onLeave

		--- Build an animation group that handles both Alpha and Translation
		--- CreateAnimation calls (needed by SetUpHoverEffect's fade groups).
		local function mockHighlightAnimGroup()
			local agInst = {}
			agInst._onFinished = nil
			agInst.SetScript = function(self, event, fn)
				if event == "OnFinished" then
					self._onFinished = fn
				end
			end
			agInst.CreateAnimation = function(self, animType)
				local anim = {}
				stub(anim, "SetFromAlpha")
				stub(anim, "SetToAlpha")
				stub(anim, "SetDuration")
				stub(anim, "SetSmoothing")
				stub(anim, "SetStartDelay")
				stub(anim, "SetOffset")
				return anim
			end
			stub(agInst, "Stop")
			stub(agInst, "Play")
			stub(agInst, "IsPlaying")
			stub(agInst, "SetToFinalAlpha")
			return agInst
		end

		--- Build a row with the hover highlight animation groups and the
		--- PinPosition / GetParent stubs needed by the hover scripts.
		local function buildHoverRow(mockParent)
			local r = rowFrameMocks.new()
			for k, v in pairs(RLF_RowAnimationMixin) do
				r[k] = v
			end
			r.frameType = ns.Frames.MAIN
			r.isPinned = false
			r.hasMouseOver = false
			r.sampleTooltipText = nil

			-- HighlightBGOverlay needs GetAlpha and CreateAnimationGroup
			r.HighlightBGOverlay.GetAlpha = function()
				return 0
			end
			local fadeInAg = mockHighlightAnimGroup()
			local fadeOutAg = mockHighlightAnimGroup()
			local agCallCount = 0
			r.HighlightBGOverlay.CreateAnimationGroup = function()
				agCallCount = agCallCount + 1
				return agCallCount == 1 and fadeInAg or fadeOutAg
			end

			-- Row's SetScript captures OnEnter / OnLeave
			r.SetScript = function(self, event, fn)
				if event == "OnEnter" then
					onEnter = fn
				elseif event == "OnLeave" then
					onLeave = fn
				end
			end
			stub(r, "GetParent").returns(mockParent)
			stub(r, "PinPosition")
			stub(r, "StartTimerBar")
			stub(r, "StopTimerBar")
			-- isMouseOverSelfOrChildren calls these; return false/empty so OnLeave proceeds.
			stub(r, "IsMouseOver").returns(false)
			r.GetChildren = function()
				-- Return no values so ipairs({frame:GetChildren()}) is empty.
			end

			stub(ns.DbAccessor, "Animations").returns({
				hover = { enabled = true, alpha = 0.3, baseDuration = 0.15 },
				reposition = { duration = 0.2 },
			})

			r:SetUpHoverEffect()
			return r
		end

		it("OnEnter calls PinPosition with the parent frame", function()
			local mockParent = {}
			row = buildHoverRow(mockParent)

			onEnter()

			assert.stub(row.PinPosition).was.called_with(row, mockParent)
		end)

		it("OnEnter does not call PinPosition when hasMouseOver guard fires", function()
			local mockParent = {}
			row = buildHoverRow(mockParent)
			row.hasMouseOver = true -- already over, guard will return early

			onEnter()

			assert.stub(row.PinPosition).was_not.called()
		end)

		it("OnLeave calls ReleasePin on the parent frame", function()
			local mockParent = { ReleasePin = spy.new(function() end) }
			row = buildHoverRow(mockParent)
			-- OnLeave guard: hasMouseOver must be true to proceed
			row.hasMouseOver = true

			onLeave()

			assert.spy(mockParent.ReleasePin).was.called_with(mockParent, row)
		end)

		it("OnLeave does not call ReleasePin when GetParent returns nil", function()
			row = buildHoverRow(nil) -- GetParent returns nil
			row.hasMouseOver = true

			-- Should not error
			onLeave()
		end)

		-- ── hover.enabled = false regression (issue #368 pin fix) ────────

		it("OnEnter still sets hasMouseOver and calls PinPosition when hover.enabled is false", function()
			local mockParent = {}
			row = buildHoverRow(mockParent)
			stub(ns.DbAccessor, "Animations").returns({
				hover = { enabled = false, alpha = 0.3, baseDuration = 0.15 },
				reposition = { duration = 0.2 },
			})
			-- Re-run SetUpHoverEffect with hover disabled so OnEnter uses the updated db
			row:SetUpHoverEffect()

			onEnter()

			assert.is_true(row.hasMouseOver)
			assert.stub(row.PinPosition).was.called_with(row, mockParent)
		end)

		it("OnEnter stops ExitAnimation when not in history mode", function()
			local mockParent = {}
			row = buildHoverRow(mockParent)
			row.isHistoryMode = false
			local exitSpy = { Stop = spy.new(function() end) }
			row.ExitAnimation = exitSpy

			onEnter()

			assert.spy(exitSpy.Stop).was.called(1)
		end)

		it("OnEnter does NOT play HighlightFadeIn when hover.enabled is false", function()
			local mockParent = {}
			row = buildHoverRow(mockParent)
			stub(ns.DbAccessor, "Animations").returns({
				hover = { enabled = false, alpha = 0.3, baseDuration = 0.15 },
				reposition = { duration = 0.2 },
			})
			row:SetUpHoverEffect()
			-- HighlightFadeIn was created during the first SetUpHoverEffect call
			assert.is_not_nil(row.HighlightFadeIn)
			-- Play would be called on it only if hover.enabled = true
			stub(row.HighlightFadeIn, "Play")

			onEnter()

			assert.stub(row.HighlightFadeIn.Play).was_not.called()
		end)

		it("OnLeave plays ExitAnimation when mouse truly leaves and not history mode", function()
			local mockParent = { ReleasePin = spy.new(function() end) }
			row = buildHoverRow(mockParent)
			row.isHistoryMode = false
			row.hasMouseOver = true
			local exitSpy = { Stop = spy.new(function() end), Play = spy.new(function() end) }
			row.ExitAnimation = exitSpy

			onLeave()

			assert.spy(exitSpy.Play).was.called(1)
		end)

		it("OnLeave does NOT play HighlightFadeOut when hover.enabled is false", function()
			local mockParent = { ReleasePin = spy.new(function() end) }
			row = buildHoverRow(mockParent)
			stub(ns.DbAccessor, "Animations").returns({
				hover = { enabled = false, alpha = 0.3, baseDuration = 0.15 },
				reposition = { duration = 0.2 },
			})
			row:SetUpHoverEffect()
			assert.is_not_nil(row.HighlightFadeOut)
			stub(row.HighlightFadeOut, "Play")
			row.hasMouseOver = true

			onLeave()

			assert.stub(row.HighlightFadeOut.Play).was_not.called()
		end)
	end)

	-- ── ForceMouseLeave ───────────────────────────────────────────────────

	describe("ForceMouseLeave", function()
		before_each(function()
			_G.GameTooltip = {
				Hide = spy.new(function() end),
			}
			stub(ns.DbAccessor, "Animations").returns({
				hover = { enabled = true, alpha = 0.3, baseDuration = 0.15 },
				reposition = { duration = 0.2 },
			})
			row.StartTimerBar = function() end
			stub(row, "StartTimerBar")
			row.ExitAnimation = { Play = function() end }
			stub(row.ExitAnimation, "Play")
			row.HighlightFadeIn = {
				IsPlaying = function()
					return false
				end,
				Stop = function() end,
			}
			stub(row.HighlightFadeIn, "IsPlaying").returns(false)
			stub(row.HighlightFadeIn, "Stop")
			row.HighlightFadeOut = { Play = function() end }
			stub(row.HighlightFadeOut, "Play")
		end)

		it("returns early when hasMouseOver is false", function()
			row.hasMouseOver = false
			row:ForceMouseLeave()
			assert.spy(_G.GameTooltip.Hide).was_not.called()
		end)

		it("calls GameTooltip:Hide unconditionally", function()
			row.hasMouseOver = true
			row:ForceMouseLeave()
			assert.spy(_G.GameTooltip.Hide).was.called(1)
		end)

		it("unregisters MODIFIER_STATE_CHANGED on ClickableButton and Icon", function()
			row.hasMouseOver = true
			local cbSpy = spy.new(function() end)
			local iconSpy = spy.new(function() end)
			row.ClickableButton.UnregisterEvent = cbSpy
			row.Icon.UnregisterEvent = iconSpy
			row:ForceMouseLeave()
			assert.spy(cbSpy).was.called_with(row.ClickableButton, "MODIFIER_STATE_CHANGED")
			assert.spy(iconSpy).was.called_with(row.Icon, "MODIFIER_STATE_CHANGED")
		end)

		it("releases pin and plays ExitAnimation when not in history mode", function()
			row.hasMouseOver = true
			row.isHistoryMode = false
			local mockParent = { ReleasePin = spy.new(function() end) }
			row.GetParent = function()
				return mockParent
			end

			row:ForceMouseLeave()

			assert.spy(mockParent.ReleasePin).was.called_with(mockParent, row)
			assert.spy(row.ExitAnimation.Play).was.called(1)
		end)

		it("skips pin release and exit animation in history mode", function()
			row.hasMouseOver = true
			row.isHistoryMode = true
			local mockParent = { ReleasePin = spy.new(function() end) }
			row.GetParent = function()
				return mockParent
			end

			row:ForceMouseLeave()

			assert.spy(mockParent.ReleasePin).was_not.called()
			assert.spy(row.ExitAnimation.Play).was_not.called()
		end)
	end)

	-- ── HoverWatchUpdate ──────────────────────────────────────────────────

	describe("HoverWatchUpdate", function()
		before_each(function()
			row.SetScript = function() end
			stub(row, "SetScript")
		end)

		it("calls ForceMouseLeave when G_RLF:MouseIsOverFrame returns false", function()
			stub(ns, "MouseIsOverFrame").returns(false)

			local forceCalled = false
			row.ForceMouseLeave = function()
				forceCalled = true
			end

			row:HoverWatchUpdate()

			assert.is_true(forceCalled)
			assert.stub(row.SetScript).was.called_with(row, "OnUpdate", nil)
		end)

		it("returns early without cleanup when still over the row", function()
			stub(ns, "MouseIsOverFrame").returns(true)

			local forceCalled = false
			row.ForceMouseLeave = function()
				forceCalled = true
			end

			row:HoverWatchUpdate()

			assert.is_false(forceCalled)
		end)
	end)
end)
