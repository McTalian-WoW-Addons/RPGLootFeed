local nsMocks = require("RPGLootFeed_spec._mocks.Internal.addonNamespace")
local assert = require("luassert")
local busted = require("busted")
local after_each = busted.after_each
local before_each = busted.before_each
local describe = busted.describe
local it = busted.it
local stub = busted.stub

describe("LootRollFrames override", function()
	local ns, Override, rollFrame, button, rowsByRollID, openRolls

	--- Mock Blizzard GroupLootFrame with one mouse-enabled child button.
	local function newMouseFrame(children)
		local f = { _mouse = true, _alpha = 1, _children = children or {} }
		function f:IsMouseEnabled()
			return self._mouse
		end
		function f:EnableMouse(v)
			self._mouse = v
		end
		function f:GetChildren()
			return unpack(self._children)
		end
		function f:SetAlpha(a)
			self._alpha = a
		end
		function f:IsShown()
			return self._shown ~= false
		end
		return f
	end

	before_each(function()
		ns = nsMocks:unitLoadedAfter(nsMocks.LoadSections.All)
		ns.db.global.blizzOverrides.hideBlizzLootRollFrames = true
		ns.db.global.interactions.disableAllInteraction = false

		rowsByRollID = {}
		-- IsRollOpen: true = open, false = over, nil = unknown (default: unknown)
		openRolls = {}
		ns.LootRolls = {
			IsEnabled = function()
				return true
			end,
			FindRollRows = function(_, rollID)
				return rowsByRollID[rollID] or {}
			end,
			IsRollOpen = function(_, rollID)
				return openRolls[rollID]
			end,
		}

		button = newMouseFrame()
		rollFrame = newMouseFrame({ button })
		rollFrame.rollID = 7
		_G.NUM_GROUP_LOOT_FRAMES = 1
		_G.GroupLootFrame1 = rollFrame

		ns.WoWAPI = ns.WoWAPI or {}
		ns.WoWAPI.LootRolls = {
			After = function() end,
			GetGroupLootFrame = function(index)
				return _G["GroupLootFrame" .. index]
			end,
		}

		Override = assert(loadfile("RPGLootFeed/BlizzOverrides/LootRollFrames.lua"))("TestAddon", ns)
	end)

	after_each(function()
		_G.GroupLootFrame1 = nil
		_G.GroupLootFrame2 = nil
		_G.NUM_GROUP_LOOT_FRAMES = nil
		_G.GroupLootContainer_OpenNewFrame = nil
		_G.GroupLootFrame_OpenNewFrame = nil
	end)

	describe("OnInitialize", function()
		it("post-hooks the Mainline container open function", function()
			_G.GroupLootContainer_OpenNewFrame = function() end
			Override.SecureHook = function() end
			stub(Override, "SecureHook")

			Override:OnInitialize()

			assert
				.stub(Override.SecureHook).was
				.called_with(Override, "GroupLootContainer_OpenNewFrame", "OnBlizzardFrameOpened")
		end)

		it("post-hooks the Classic open function", function()
			_G.GroupLootFrame_OpenNewFrame = function() end
			Override.SecureHook = function() end
			stub(Override, "SecureHook")

			Override:OnInitialize()

			assert
				.stub(Override.SecureHook).was
				.called_with(Override, "GroupLootFrame_OpenNewFrame", "OnBlizzardFrameOpened")
		end)
	end)

	describe("OnBlizzardFrameOpened", function()
		local timers, frameConfig, interactionAllowed

		local function endGrace()
			local due = timers
			timers = {}
			for _, fn in ipairs(due) do
				fn()
			end
		end

		before_each(function()
			timers = {}
			stub(Override._lootRollsAdapter, "After", function(_, fn)
				table.insert(timers, fn)
			end)
			frameConfig = { enabled = true, showRollButtons = true }
			interactionAllowed = true
			ns.db.global.frames = { [1] = {} }
			ns.DbAccessor = {
				Feature = function()
					return frameConfig
				end,
				InteractionAllowed = function()
					return interactionAllowed
				end,
			}
		end)

		it("hides the frame before the feed row exists, so it never flashes", function()
			Override:OnBlizzardFrameOpened()

			assert.are.equal(0, rollFrame._alpha)
			assert.is_false(button._mouse)
		end)

		it("gives Blizzard's frame back after the grace window when no row appeared", function()
			Override:OnBlizzardFrameOpened()
			endGrace()

			assert.are.equal(1, rollFrame._alpha)
			assert.is_true(button._mouse)
		end)

		it("keeps the frame hidden after the grace window when a row appeared", function()
			rowsByRollID[7] = { { row = {
				IsInteractionAllowed = function()
					return true
				end,
			} } }
			Override:OnBlizzardFrameOpened()
			endGrace()

			assert.are.equal(0, rollFrame._alpha)
		end)

		it("leaves the frame alone when the option is off", function()
			ns.db.global.blizzOverrides.hideBlizzLootRollFrames = false

			Override:OnBlizzardFrameOpened()

			assert.are.equal(1, rollFrame._alpha)
		end)

		it("does not hide an older roll's window again when another roll opens", function()
			Override:OnBlizzardFrameOpened()
			endGrace()

			local second = newMouseFrame()
			second.rollID = 8
			_G.NUM_GROUP_LOOT_FRAMES = 2
			_G.GroupLootFrame2 = second
			Override:OnBlizzardFrameOpened()

			assert.are.equal(1, rollFrame._alpha)
			assert.is_true(button._mouse)
			assert.are.equal(0, second._alpha)
		end)

		it("leaves the frame alone when no frame has Loot Rolls enabled", function()
			frameConfig.enabled = false

			Override:OnBlizzardFrameOpened()

			assert.are.equal(1, rollFrame._alpha)
		end)

		it("leaves the frame alone when no frame shows roll buttons", function()
			frameConfig.showRollButtons = false

			Override:OnBlizzardFrameOpened()

			assert.are.equal(1, rollFrame._alpha)
		end)

		it("leaves the frame alone when no frame allows roll button clicks", function()
			interactionAllowed = false

			Override:OnBlizzardFrameOpened()

			assert.are.equal(1, rollFrame._alpha)
		end)

		it("follows the row during the grace window once it exists", function()
			rowsByRollID[7] = { { row = {
				IsInteractionAllowed = function()
					return false
				end,
			} } }

			Override:OnBlizzardFrameOpened()

			assert.are.equal(1, rollFrame._alpha)
		end)
	end)

	it("conceals Blizzard's frame for a roll the feed is showing", function()
		rowsByRollID[7] = { { row = {
			IsInteractionAllowed = function()
				return true
			end,
		} } }

		Override:Refresh()

		assert.are.equal(0, rollFrame._alpha)
		assert.is_false(rollFrame._mouse)
		assert.is_false(button._mouse)
	end)

	it("keeps Blizzard's frame for a roll the feed isn't showing", function()
		Override:Refresh()

		assert.are.equal(1, rollFrame._alpha)
		assert.is_true(button._mouse)
	end)

	it("keeps Blizzard's frame for a results-only row with no roll buttons (issue #641)", function()
		rowsByRollID[7] = {
			{
				row = {
					IsInteractionAllowed = function()
						return true
					end,
					ShowsRollButtons = function()
						return false
					end,
				},
			},
		}

		Override:Refresh()

		assert.are.equal(1, rollFrame._alpha)
		assert.is_true(rollFrame._mouse)
	end)

	it("still conceals for a row that shows its roll buttons", function()
		rowsByRollID[7] = {
			{
				row = {
					IsInteractionAllowed = function()
						return true
					end,
					ShowsRollButtons = function()
						return true
					end,
				},
			},
		}

		Override:Refresh()

		assert.are.equal(0, rollFrame._alpha)
	end)

	it("keeps Blizzard's frame while the option is off (default)", function()
		rowsByRollID[7] = { { row = {
			IsInteractionAllowed = function()
				return true
			end,
		} } }
		ns.db.global.blizzOverrides.hideBlizzLootRollFrames = false

		Override:Refresh()

		assert.are.equal(1, rollFrame._alpha)
	end)

	it("keeps Blizzard's frame when the row doesn't allow roll buttons", function()
		rowsByRollID[7] = { { row = {
			IsInteractionAllowed = function()
				return false
			end,
		} } }

		Override:Refresh()

		assert.are.equal(1, rollFrame._alpha)
	end)

	it("restores Blizzard's frame once the feed row goes away", function()
		rowsByRollID[7] = { { row = {
			IsInteractionAllowed = function()
				return true
			end,
		} } }
		Override:Refresh()
		rowsByRollID[7] = nil

		Override:Refresh()

		assert.are.equal(1, rollFrame._alpha)
		assert.is_true(rollFrame._mouse)
		assert.is_true(button._mouse)
	end)

	describe("stale frames (roll already over)", function()
		local function concealThenDropRow()
			rowsByRollID[7] = { { row = {
				IsInteractionAllowed = function()
					return true
				end,
			} } }
			Override:Refresh()
			rowsByRollID[7] = nil
		end

		it("keeps a concealed frame hidden when its roll is over", function()
			concealThenDropRow()
			openRolls[7] = false

			Override:Refresh()

			assert.are.equal(0, rollFrame._alpha)
			assert.is_false(rollFrame._mouse)
		end)

		it("reveals the frame while its roll is still open", function()
			concealThenDropRow()
			openRolls[7] = true

			Override:Refresh()

			assert.are.equal(1, rollFrame._alpha)
			assert.is_true(rollFrame._mouse)
		end)

		it("reveals the frame when the client cannot say whether the roll is open", function()
			concealThenDropRow()

			Override:Refresh()

			assert.are.equal(1, rollFrame._alpha)
		end)

		it("keeps a frame hidden once the player rolled on it, even if the roll still reads open", function()
			concealThenDropRow()
			openRolls[7] = true
			Override:MarkRolled(7)

			Override:Refresh()

			assert.are.equal(0, rollFrame._alpha)
		end)

		it("keeps its state in tables of its own, never as fields on Blizzard's frame", function()
			concealThenDropRow()
			Override:MarkRolled(7)
			Override:Refresh()

			assert.is_true(Override:IsConcealed(rollFrame))
			for key in pairs(rollFrame) do
				assert.is_nil(tostring(key):match("^_rlf"), "wrote " .. tostring(key) .. " onto a Blizzard frame")
			end
		end)

		it("forgets a frame once it is revealed", function()
			concealThenDropRow()
			assert.is_true(Override:IsConcealed(rollFrame))
			openRolls[7] = false
			rollFrame.rollID = 8
			openRolls[8] = true
			Override:Refresh()
			assert.is_false(Override:IsConcealed(rollFrame))
		end)

		it("only marks the frames that show that roll", function()
			Override:MarkRolled(99)

			assert.is_nil(Override:GetRolledId(rollFrame))
			Override:MarkRolled(7)
			assert.are.equal(7, Override:GetRolledId(rollFrame))
		end)

		it("reveals a reused frame for a new roll", function()
			concealThenDropRow()
			openRolls[7] = false
			Override:Refresh()
			assert.are.equal(0, rollFrame._alpha)

			-- Blizzard reuses the same frame object for the next roll.
			rollFrame.rollID = 8
			openRolls[8] = true
			Override:Refresh()

			assert.are.equal(1, rollFrame._alpha)
			assert.is_true(rollFrame._mouse)
		end)

		it("restores a frame Blizzard already hid, so it is clean for reuse", function()
			concealThenDropRow()
			openRolls[7] = false
			rollFrame._shown = false

			Override:Refresh()

			assert.are.equal(1, rollFrame._alpha)
			assert.is_true(rollFrame._mouse)
		end)
	end)
end)
