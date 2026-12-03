local nsMocks = require("RPGLootFeed_spec._mocks.Internal.addonNamespace")
local assert = require("luassert")
local match = require("luassert.match")
local busted = require("busted")
local before_each = busted.before_each
local describe = busted.describe
local it = busted.it
local spy = busted.spy
local stub = busted.stub

describe("LootDisplayFrameMixin", function()
	local ns, _
	_ = match._

	describe("load order", function()
		it("loads the file successfully", function()
			ns = nsMocks:unitLoadedAfter(nsMocks.LoadSections.LootDisplay)
			local loaded =
				assert(loadfile("RPGLootFeed/LootDisplay/LootDisplayFrame/LootDisplayFrame.lua"))("TestAddon", ns)
			assert.is_not_nil(loaded)
			assert.is_not_nil(_G.LootDisplayFrameMixin)
			assert.is_not_nil(_G.LootDisplayFrameMixin.Load)
			assert.is_not_nil(_G.LootDisplayFrameMixin.getFrameHeight)
			assert.is_not_nil(_G.LootDisplayFrameMixin.LeaseRow)
			assert.is_not_nil(_G.LootDisplayFrameMixin.ReleaseRow)
			assert.is_not_nil(_G.LootDisplayFrameMixin.UpdateSize)
			assert.is_not_nil(_G.LootDisplayFrameMixin.IsFeatureEnabled)
			assert.is_not_nil(_G.LootDisplayFrameMixin.PassesPerFrameFilters)
		end)
	end)

	local frame, mockSizing, mockPositioning, mockStyling, mockAnimations, mockGlobalFns
	before_each(function()
		mockGlobalFns = require("RPGLootFeed_spec._mocks.WoWGlobals.Functions")
		-- Define the global G_RLF
		ns = nsMocks:unitLoadedAfter(nsMocks.LoadSections.All)

		-- Load the module before each test
		frame = assert(loadfile("RPGLootFeed/LootDisplay/LootDisplayFrame/LootDisplayFrame.lua"))("TestAddon", ns)

		-- Set up necessary mocks for DBAccessor
		mockSizing = stub(ns.DbAccessor, "Sizing").returns({
			maxRows = 5,
			rowHeight = 40,
			padding = 8,
			feedWidth = 300,
		})

		mockPositioning = stub(ns.DbAccessor, "Positioning").returns({
			anchorPoint = "CENTER",
			relativePoint = "UIParent",
			xOffset = 1,
			yOffset = 2,
			frameStrata = "MEDIUM",
		})

		mockStyling = stub(ns.DbAccessor, "Styling").returns({
			growUp = true,
		})

		mockAnimations = stub(ns.DbAccessor, "Animations").returns({
			reposition = { duration = 0 },
		})
	end)

	it("initializes correctly with Load method", function()
		mockGlobalFns.CreateFramePool.returns({})

		local testList = {}
		nsMocks.list.returns(testList)
		local stubGetPositioningDetails = stub(frame, "getPositioningDetails")
		local stubInitQueueLabel = stub(frame, "InitQueueLabel")
		local stubUpdateSize = stub(frame, "UpdateSize")
		local stubSetPoint = stub(frame, "SetPoint")
		local stubSetFrameStrata = stub(frame, "SetFrameStrata")
		local stubConfigureTestArea = stub(frame, "ConfigureTestArea")
		local stubCreateTab = stub(frame, "CreateTab")
		stub(frame, "UpdateOverlayFrameDepth")
		stub(frame, "CreateScrollWheelTarget")

		frame:Load(ns.Frames.MAIN)

		assert.equal(ns.Frames.MAIN, frame.frameType)
		assert.equal(testList, frame.rows)
		assert.equal(0, frame.keyRowMap.length)
		assert.equal(0, #frame.rowHistory)
		assert.is_not_nil(frame.rowFramePool)
		assert.stub(stubGetPositioningDetails).was.called(1)
		assert.stub(mockPositioning).was.called(1)
		assert.stub(mockPositioning).was.called_with(ns.DbAccessor, ns.Frames.MAIN)
		assert.stub(stubUpdateSize).was.called(1)
		assert.stub(stubSetPoint).was.called(1)
		assert.stub(stubSetPoint).was.called_with(frame, "CENTER", _G["UIParent"], 1, 2)
		assert.stub(stubSetFrameStrata).was.called(1)
		assert.stub(stubSetFrameStrata).was.called_with(frame, "MEDIUM")
		assert.stub(stubConfigureTestArea).was.called(1)
		assert.stub(stubCreateTab).was.called(1)
	end)

	it("calculates frame height correctly with getFrameHeight", function()
		local mockSizingData = {
			maxRows = 3,
			rowHeight = 20,
			padding = 5,
		}
		mockSizing.returns(mockSizingData)
		frame.frameType = ns.Frames.MAIN

		local result = frame:getFrameHeight()

		-- Expected height calculation from actual implementation: maxRows * (rowHeight + padding) - padding
		local expectedHeight = mockSizingData.maxRows * (mockSizingData.rowHeight + mockSizingData.padding)
			- mockSizingData.padding
		assert.equal(expectedHeight, result)
		assert.stub(mockSizing).was.called(1)
		assert.stub(mockSizing).was.called_with(ns.DbAccessor, ns.Frames.MAIN)
	end)

	it("returns correct row count with getNumberOfRows", function()
		frame.rows = { length = 3 }
		local result = frame:getNumberOfRows()
		assert.equal(3, result)
	end)

	-- Rows stack at rowHeight + padding.  If that pitch is not a whole number of
	-- physical pixels, row edges drift off the pixel grid and 1px borders vanish
	-- on some rows, so the pitch must go through PerfPixel.
	describe("pixel-snapped row pitch", function()
		before_each(function()
			ns.PerfPixel.PScale = function(v)
				return v + 0.5
			end
			frame.frameType = ns.Frames.MAIN
			mockSizing.returns({ maxRows = 4, rowHeight = 22, padding = 2, feedWidth = 300 })
		end)

		it("snaps the padding used as the row-to-row offset", function()
			mockStyling.returns({ growUp = true })
			local _, _, yOffset = frame:getPositioningDetails()
			assert.equal(2.5, yOffset)

			mockStyling.returns({ growUp = false })
			_, _, yOffset = frame:getPositioningDetails()
			assert.equal(-2.5, yOffset)
		end)

		it("sizes the frame from the snapped row height and padding", function()
			-- 4 rows * (22.5 + 2.5) - 2.5
			assert.equal(97.5, frame:getFrameHeight())
		end)
	end)

	it("retrieves positioning details correctly with getPositioningDetails", function()
		mockStyling.returns({ growUp = true })
		frame.frameType = ns.Frames.MAIN
		mockSizing.returns({ padding = 8 })

		local vertDir, opposite, yOffset = frame:getPositioningDetails()

		assert.equal("BOTTOM", vertDir)
		assert.equal("TOP", opposite)
		assert.equal(8, yOffset)

		-- Test with growUp = false
		mockStyling.returns({ growUp = false })
		vertDir, opposite, yOffset = frame:getPositioningDetails()

		assert.equal("TOP", vertDir)
		assert.equal("BOTTOM", opposite)
		assert.equal(-8, yOffset) -- negative when growing down
	end)

	it("leases a row correctly with LeaseRow", function()
		-- Set up mocks
		local mockRow = {
			Init = spy.new(function() end),
			SetParent = spy.new(function() end),
			UpdatePosition = spy.new(function() end),
			Hide = spy.new(function() end),
			ResetHighlightBorder = spy.new(function() end),
			UpdateMouseState = spy.new(function() end),
		}
		frame.rowFramePool = {
			Acquire = spy.new(function()
				return mockRow
			end),
		}
		frame.frameType = ns.Frames.MAIN
		frame.rows = {
			push = spy.new(function()
				return true
			end),
			length = 0,
		}
		frame.keyRowMap = { length = 0 }
		frame.rowHistory = {}

		local stubUpdateTabVisibility = stub(frame, "UpdateTabVisibility")
		local stubGetNumberOfRows = stub(frame, "getNumberOfRows").returns(0)
		mockSizing.returns({ maxRows = 5 })

		local key = "testKey"
		local result = frame:LeaseRow(key)

		-- Check basic setup
		assert.equal(mockRow, result)
		assert.equal(key, mockRow.key)
		assert.equal(frame.frameType, mockRow.frameType)

		-- Check that necessary methods were called
		assert.spy(frame.rowFramePool.Acquire).was.called(1)
		assert.spy(frame.rows.push).was.called(1)
		-- (compare by reference: the row is mutated after push, which defeats deep compare)
		assert.equal(mockRow, frame.rows.push.calls[1].refs[2])
		assert.spy(mockRow.Init).was.called(1)
		assert.spy(mockRow.SetParent).was.called(1)
		assert.equal(frame, mockRow.SetParent.calls[1].refs[2])
		assert.equal(mockRow, frame.keyRowMap[key])
		assert.equal(1, frame.keyRowMap.length)
		assert.spy(mockRow.UpdatePosition).was.called(1)
		assert.spy(mockRow.UpdatePosition).was.called_with(mockRow, frame)

		-- Check keyRowMap updates
		assert.equal(1, frame.keyRowMap.length)
		assert.equal(mockRow, frame.keyRowMap[key])

		-- Check that RunNextFrame was called twice
		assert.spy(mockGlobalFns.RunNextFrame).was.called(2)

		-- Check UpdateTabVisibility was called
		assert.stub(stubUpdateTabVisibility).was.called(1)
	end)

	it("doesn't lease a row when at max capacity", function()
		frame.frameType = ns.Frames.MAIN
		local stubGetNumberOfRows = stub(frame, "getNumberOfRows").returns(5)
		mockSizing.returns({ maxRows = 5 })

		local result = frame:LeaseRow("testKey")

		assert.is_nil(result)
	end)

	it("leases a sample row even when at max capacity", function()
		local mockRow = {
			Init = spy.new(function() end),
			SetParent = spy.new(function() end),
			UpdatePosition = spy.new(function() end),
			Hide = spy.new(function() end),
			ResetHighlightBorder = spy.new(function() end),
			UpdateMouseState = spy.new(function() end),
		}
		frame.rowFramePool = {
			Acquire = spy.new(function()
				return mockRow
			end),
		}
		frame.frameType = ns.Frames.MAIN
		frame.rows = {
			push = spy.new(function()
				return true
			end),
			length = 0,
		}
		frame.keyRowMap = { length = 0 }
		stub(frame, "UpdateTabVisibility")
		stub(frame, "getNumberOfRows").returns(5)
		mockSizing.returns({ maxRows = 5 })

		local result = frame:LeaseRow("sample_item_loot", true)

		assert.is_not_nil(result)
		assert.equal(mockRow, result)
	end)

	it("releases a row correctly with ReleaseRow", function()
		-- Set up mocks
		local mockRow = {
			key = "testKey",
			UpdateNeighborPositions = spy.new(function() end),
			SetParent = spy.new(function() end),
			Reset = spy.new(function() end),
			Dump = spy.new(function()
				return "mockRowDump"
			end),
		}
		frame.rowFramePool = {
			Release = spy.new(function() end),
		}
		-- FLIP is disabled by the default mockAnimations (duration = 0),
		-- so rows only needs `remove` — no `iterate` required.
		frame.rows = {
			remove = spy.new(function(self, row)
				return true
			end), -- Return true to indicate success
		}
		frame.keyRowMap = {
			length = 1,
			["testKey"] = mockRow,
		}
		local stubStoreRowHistory = stub(frame, "StoreRowHistory")
		local stubUpdateTabVisibility = stub(frame, "UpdateTabVisibility")
		frame.frameType = ns.Frames.MAIN
		frame.shiftingRowCount = 0
		frame.bypassShiftAnimation = false

		frame:ReleaseRow(mockRow)

		-- Check that the keyRowMap was updated
		assert.is_nil(mockRow.key)
		assert.equal(0, frame.keyRowMap.length)
		assert.is_nil(frame.keyRowMap["testKey"])

		-- Check that methods were called
		assert.stub(stubStoreRowHistory).was.called(1)
		assert.equal(mockRow, stubStoreRowHistory.calls[1].refs[2])
		assert.spy(mockRow.UpdateNeighborPositions).was.called(1)
		assert.equal(frame, mockRow.UpdateNeighborPositions.calls[1].refs[2])
		assert.spy(frame.rows.remove).was.called(1)
		assert.equal(mockRow, frame.rows.remove.calls[1].refs[2])
		assert.spy(mockRow.SetParent).was.called(1)
		assert.equal(nil, mockRow.SetParent.calls[1].refs[2])
		assert.spy(mockRow.Reset).was.called(1)
		assert.spy(frame.rowFramePool.Release).was.called(1)
		assert.spy(frame.rowFramePool.Release).was.called_with(frame.rowFramePool, mockRow)

		-- Check that SendMessage was called with the frame type
		assert.spy(nsMocks.SendMessage).was.called(1)
		assert.spy(nsMocks.SendMessage).was.called_with(ns, "RLF_ROW_RETURNED", ns.Frames.MAIN)

		-- Check that UpdateTabVisibility was called
		assert.stub(stubUpdateTabVisibility).was.called(1)
	end)

	it("updates size correctly with UpdateSize", function()
		-- Set up mocks
		local stubGetFrameHeight = stub(frame, "getFrameHeight").returns(100)
		local stubSetSize = stub(frame, "SetSize")
		frame.frameType = ns.Frames.MAIN
		mockSizing.returns({
			feedWidth = 300,
		})

		-- Properly mock rows with finite iteration
		local mockRow = {
			UpdateStyles = spy.new(function() end),
		}

		-- Create a proper iterator function that returns exactly one row and then nil
		local iteratorCalled = false
		frame.rows = {
			iterate = function()
				return function()
					if not iteratorCalled then
						iteratorCalled = true
						return mockRow
					end
					return nil -- Return nil to end iteration
				end
			end,
		}

		frame:UpdateSize()

		-- Check that getFrameHeight was called
		assert.stub(stubGetFrameHeight).was.called(1)

		-- Check that SetSize was called with correct values
		assert.stub(stubSetSize).was.called(1)
		assert.stub(stubSetSize).was.called_with(frame, 300, 100)

		-- Check that row styles were updated
		assert.spy(mockRow.UpdateStyles).was.called(1)

		assert.stub(mockSizing).was.called(1)
		assert.stub(mockSizing).was.called_with(ns.DbAccessor, ns.Frames.MAIN)
	end)

	it("configures test area correctly", function()
		-- Set up mocks
		frame.BoundingBox = {
			Hide = spy.new(function() end),
		}
		frame.InstructionText = {
			SetText = spy.new(function() end),
			Hide = spy.new(function() end),
		}
		local stubMakeUnmovable = stub(frame, "MakeUnmovable")
		local stubCreateArrowsTestArea = stub(frame, "CreateArrowsTestArea")

		frame.frameType = ns.Frames.MAIN
		ns.L = {
			["Party Loot"] = "Party Loot",
			["Drag to Move"] = "Drag to Move",
		}

		frame:ConfigureTestArea()

		-- Check that methods were called
		assert.spy(frame.BoundingBox.Hide).was.called(1)
		assert.stub(stubMakeUnmovable).was.called(1)
		assert.spy(frame.InstructionText.SetText).was.called(1)
		assert
			.spy(frame.InstructionText.SetText).was
			.called_with(frame.InstructionText, "TestAddon - Main\nDrag to Move")
		assert.spy(frame.InstructionText.Hide).was.called(1)
		assert.stub(stubCreateArrowsTestArea).was.called(1)
	end)

	it("creates frame tab correctly", function()
		frame.frameType = ns.Frames.MAIN

		local mockTab = {
			SetClampedToScreen = spy.new(function() end),
			SetSize = spy.new(function() end),
			SetPoint = spy.new(function() end),
			ClearAllPoints = spy.new(function() end),
			SetAlpha = spy.new(function() end),
			Hide = spy.new(function() end),
			SetScript = spy.new(function() end),
			CreateTexture = spy.new(function()
				return {
					SetTexture = spy.new(function() end),
					SetAllPoints = spy.new(function() end),
				}
			end),
		}

		mockGlobalFns.CreateFrame.returns(mockTab)
		mockStyling.returns({ growUp = true })
		stub(frame, "UpdateOverlayFrameDepth")

		frame:CreateTab()

		-- Check that CreateFrame was called correctly
		assert.spy(mockGlobalFns.CreateFrame).was.called(1)
		assert.spy(mockGlobalFns.CreateFrame).was.called_with("Button", nil, _G.UIParent, "UIPanelButtonTemplate")

		-- Check that the tab was configured
		assert.spy(mockTab.SetSize).was.called(1)
		assert.spy(mockTab.SetSize).was.called_with(mockTab, 14, 14)
		assert.spy(mockTab.SetPoint).was.called(1)
		assert.spy(mockTab.SetPoint).was.called_with(mockTab, "BOTTOMLEFT", frame, "BOTTOMLEFT", -14, 0)
		assert.spy(mockTab.SetAlpha).was.called(1)
		assert.spy(mockTab.SetAlpha).was.called_with(mockTab, 0.2)
		assert.spy(mockTab.Hide).was.called(1)

		-- Check that texture was created
		assert.spy(mockTab.CreateTexture).was.called(1)

		-- Check that scripts were set
		assert.spy(mockTab.SetScript).was.called(3) -- OnEnter, OnLeave, OnClick
	end)

	it("creates tab with different positioning when growing down", function()
		frame.frameType = ns.Frames.MAIN

		local mockTab = {
			SetClampedToScreen = spy.new(function() end),
			SetSize = spy.new(function() end),
			SetPoint = spy.new(function() end),
			ClearAllPoints = spy.new(function() end),
			SetAlpha = spy.new(function() end),
			Hide = spy.new(function() end),
			SetScript = spy.new(function() end),
			CreateTexture = spy.new(function()
				return {
					SetTexture = spy.new(function() end),
					SetAllPoints = spy.new(function() end),
				}
			end),
		}

		mockGlobalFns.CreateFrame.returns(mockTab)
		mockStyling.returns({ growUp = false }) -- Growing down
		stub(frame, "UpdateOverlayFrameDepth")

		frame:CreateTab()

		-- Check tab position was set correctly for growUp = false
		assert.spy(mockTab.SetPoint).was.called(1)
		assert.spy(mockTab.SetPoint).was.called_with(mockTab, "TOPLEFT", frame, "TOPLEFT", 0, 0)
	end)

	it("creates arrows test area correctly", function()
		frame.ArrowUp = { SetRotation = spy.new(function() end), Hide = spy.new(function() end) }
		frame.ArrowDown = { SetRotation = spy.new(function() end), Hide = spy.new(function() end) }
		frame.ArrowLeft = { SetRotation = spy.new(function() end), Hide = spy.new(function() end) }
		frame.ArrowRight = { SetRotation = spy.new(function() end), Hide = spy.new(function() end) }

		frame:CreateArrowsTestArea()

		-- Check arrows array was created
		assert.are.same({ frame.ArrowUp, frame.ArrowDown, frame.ArrowLeft, frame.ArrowRight }, frame.arrows)

		-- Check arrow rotations
		assert.spy(frame.ArrowUp.SetRotation).was.called(1)
		assert.spy(frame.ArrowUp.SetRotation).was.called_with(frame.ArrowUp, 0)
		assert.spy(frame.ArrowDown.SetRotation).was.called(1)
		assert.spy(frame.ArrowDown.SetRotation).was.called_with(frame.ArrowDown, math.pi)
		assert.spy(frame.ArrowLeft.SetRotation).was.called(1)
		assert.spy(frame.ArrowLeft.SetRotation).was.called_with(frame.ArrowLeft, math.pi * 0.5)
		assert.spy(frame.ArrowRight.SetRotation).was.called(1)
		assert.spy(frame.ArrowRight.SetRotation).was.called_with(frame.ArrowRight, math.pi * 1.5)

		-- Check all arrows are hidden
		assert.spy(frame.ArrowUp.Hide).was.called(1)
		assert.spy(frame.ArrowDown.Hide).was.called(1)
		assert.spy(frame.ArrowLeft.Hide).was.called(1)
		assert.spy(frame.ArrowRight.Hide).was.called(1)
	end)

	describe("IsFeatureEnabled", function()
		before_each(function()
			frame.frameType = ns.Frames.MAIN
		end)

		it("returns true when the feature is enabled for this frame", function()
			ns.db.global.frames[ns.Frames.MAIN] = {
				features = {
					itemLoot = { enabled = true },
				},
			}
			local element = { type = ns.FeatureModule.ItemLoot }
			assert.is_true(frame:IsFeatureEnabled(element))
		end)

		it("returns false when the feature is disabled for this frame", function()
			ns.db.global.frames[ns.Frames.MAIN] = {
				features = {
					itemLoot = { enabled = false },
				},
			}
			local element = { type = ns.FeatureModule.ItemLoot }
			assert.is_false(frame:IsFeatureEnabled(element))
		end)

		it("returns false for an unknown element type when IsEnabled returns false", function()
			ns.db.global.frames[ns.Frames.MAIN] = {
				features = {
					itemLoot = { enabled = true },
				},
			}
			local element = {
				type = "UNKNOWN_FEATURE",
				IsEnabled = function()
					return false
				end,
			}
			assert.is_false(frame:IsFeatureEnabled(element))
		end)

		it("returns true for a non-feature element on the main frame when IsEnabled returns true", function()
			frame.frameType = ns.Frames.MAIN
			local element = {
				type = "Notifications",
				IsEnabled = function()
					return true
				end,
			}
			assert.is_true(frame:IsFeatureEnabled(element))
		end)

		it("returns false for a non-feature element on a secondary frame", function()
			frame.frameType = 2
			local element = {
				type = "Notifications",
				IsEnabled = function()
					return true
				end,
			}
			assert.is_false(frame:IsFeatureEnabled(element))
		end)

		it("returns false when the frame has no config", function()
			ns.db.global.frames[ns.Frames.MAIN] = nil
			local element = { type = ns.FeatureModule.ItemLoot }
			assert.is_false(frame:IsFeatureEnabled(element))
		end)

		it("returns false when the feature key is missing from config", function()
			ns.db.global.frames[ns.Frames.MAIN] = {
				features = {},
			}
			local element = { type = ns.FeatureModule.ItemLoot }
			assert.is_false(frame:IsFeatureEnabled(element))
		end)
	end)

	-- ── PassesPerFrameFilters ───────────────────────────────────────────────────

	describe("PassesPerFrameFilters", function()
		before_each(function()
			frame.frameType = ns.Frames.MAIN
		end)

		it("returns true for non-feature element types", function()
			local element = { type = "Notifications", filterItemQuality = nil }
			assert.is_true(frame:PassesPerFrameFilters(element))
		end)

		it("returns true when frame has no config", function()
			ns.db.global.frames[ns.Frames.MAIN] = nil
			local element = { type = ns.FeatureModule.ItemLoot, filterItemQuality = 2 }
			assert.is_true(frame:PassesPerFrameFilters(element))
		end)

		describe("ItemLoot quality filter", function()
			it("returns true when quality tier is enabled", function()
				ns.db.global.frames[ns.Frames.MAIN] = {
					features = {
						itemLoot = {
							enabled = true,
							itemQualitySettings = { [2] = { enabled = true, duration = 0 } },
						},
					},
				}
				local element = { type = ns.FeatureModule.ItemLoot, filterItemQuality = 2 }
				assert.is_true(frame:PassesPerFrameFilters(element))
			end)

			it("returns false when quality tier is disabled", function()
				ns.db.global.frames[ns.Frames.MAIN] = {
					features = {
						itemLoot = {
							enabled = true,
							itemQualitySettings = { [2] = { enabled = false, duration = 0 } },
						},
					},
				}
				local element = { type = ns.FeatureModule.ItemLoot, filterItemQuality = 2 }
				assert.is_false(frame:PassesPerFrameFilters(element))
			end)

			it("returns false when quality tier is absent from settings", function()
				ns.db.global.frames[ns.Frames.MAIN] = {
					features = {
						itemLoot = { enabled = true, itemQualitySettings = {} },
					},
				}
				local element = { type = ns.FeatureModule.ItemLoot, filterItemQuality = 2 }
				assert.is_false(frame:PassesPerFrameFilters(element))
			end)
		end)

		describe("PartyLoot minimum quality", function()
			local inRaid, inInstance

			local function setPartyConfig(overrides)
				local cfg = {
					enabled = true,
					minQuality = 2,
					raidOverride = { enabled = false, minQuality = 4 },
					instanceOverride = { enabled = false, minQuality = 4 },
				}
				for k, v in pairs(overrides or {}) do
					cfg[k] = v
				end
				ns.db.global.frames[ns.Frames.MAIN] = { features = { partyLoot = cfg } }
			end

			local function passes(quality, extra)
				local element = { type = ns.FeatureModule.PartyLoot, filterItemQuality = quality }
				for k, v in pairs(extra or {}) do
					element[k] = v
				end
				return frame:PassesPerFrameFilters(element)
			end

			before_each(function()
				inRaid, inInstance = false, false
				ns.WoWAPI = ns.WoWAPI or {}
				ns.WoWAPI.PartyLoot = {
					IsInRaid = function()
						return inRaid
					end,
					IsInInstance = function()
						return inInstance
					end,
				}
			end)

			it("shows this quality and better, hides worse", function()
				setPartyConfig()
				assert.is_true(passes(2))
				assert.is_true(passes(4))
				assert.is_false(passes(1))
			end)

			it("always shows qualities above the slider's range", function()
				setPartyConfig({ minQuality = 5 })
				assert.is_true(passes(7))
			end)

			it("uses the raid override in a raid", function()
				setPartyConfig({ raidOverride = { enabled = true, minQuality = 4 } })
				inRaid, inInstance = true, true
				assert.is_false(passes(3))
				assert.is_true(passes(4))
			end)

			it("ignores a raid override that is off", function()
				setPartyConfig()
				inRaid, inInstance = true, true
				assert.is_true(passes(2))
			end)

			it("uses the instance override in a dungeon", function()
				setPartyConfig({ instanceOverride = { enabled = true, minQuality = 3 } })
				inInstance = true
				assert.is_false(passes(2))
				assert.is_true(passes(3))
			end)

			it("falls back to the instance override in a raid whose own override is off", function()
				setPartyConfig({ instanceOverride = { enabled = true, minQuality = 4 } })
				inRaid, inInstance = true, true
				assert.is_false(passes(3))
			end)

			it("can lower the minimum inside an instance", function()
				setPartyConfig({ minQuality = 4, instanceOverride = { enabled = true, minQuality = 0 } })
				inInstance = true
				assert.is_true(passes(0))
			end)

			describe("always show crafting materials (issue #431)", function()
				before_each(function()
					setPartyConfig({
						alwaysShowCraftingMaterials = true,
						raidOverride = { enabled = true, minQuality = 4 },
					})
					inRaid, inInstance = true, true
				end)

				it("keeps a material the raid override would hide", function()
					assert.is_true(passes(2, { filterIsCraftingMaterial = true }))
				end)

				it("still hides a material below the feed's own minimum", function()
					assert.is_false(passes(1, { filterIsCraftingMaterial = true }))
				end)

				it("still hides a low quality item that is not a material", function()
					assert.is_false(passes(2, { filterIsCraftingMaterial = false }))
				end)

				it("does nothing when the option is off", function()
					ns.db.global.frames[ns.Frames.MAIN].features.partyLoot.alwaysShowCraftingMaterials = false
					assert.is_false(passes(2, { filterIsCraftingMaterial = true }))
				end)
			end)
		end)

		describe("item ID deny list", function()
			it("returns true when ignoreItemIds is empty", function()
				ns.db.global.frames[ns.Frames.MAIN] = {
					features = {
						itemLoot = {
							enabled = true,
							itemQualitySettings = { [2] = { enabled = true } },
							ignoreItemIds = {},
						},
					},
				}
				local element = {
					type = ns.FeatureModule.ItemLoot,
					filterItemQuality = 2,
					filterItemId = 18803,
				}
				assert.is_true(frame:PassesPerFrameFilters(element))
			end)

			it("returns false when item ID is in the deny list", function()
				ns.db.global.frames[ns.Frames.MAIN] = {
					features = {
						itemLoot = {
							enabled = true,
							itemQualitySettings = { [2] = { enabled = true } },
							ignoreItemIds = { 18803 },
						},
					},
				}
				local element = {
					type = ns.FeatureModule.ItemLoot,
					filterItemQuality = 2,
					filterItemId = 18803,
				}
				assert.is_false(frame:PassesPerFrameFilters(element))
			end)
		end)

		describe("currency ID deny list", function()
			it("returns true when ignoreCurrencyIds is empty", function()
				ns.db.global.frames[ns.Frames.MAIN] = {
					features = {
						currency = { enabled = true, ignoreCurrencyIds = {} },
					},
				}
				local element = { type = ns.FeatureModule.Currency, filterCurrencyId = 1792 }
				assert.is_true(frame:PassesPerFrameFilters(element))
			end)

			it("returns false when currency ID is in the deny list", function()
				ns.db.global.frames[ns.Frames.MAIN] = {
					features = {
						currency = { enabled = true, ignoreCurrencyIds = { 1792 } },
					},
				}
				local element = { type = ns.FeatureModule.Currency, filterCurrencyId = 1792 }
				assert.is_false(frame:PassesPerFrameFilters(element))
			end)
		end)

		describe("quest objective complete", function()
			local function filterWith(showCompleted, kind)
				ns.db.global.frames[ns.Frames.MAIN] = {
					features = { questObjectives = { enabled = true, showCompleted = showCompleted } },
				}
				return frame:PassesPerFrameFilters({
					type = ns.FeatureModule.QuestObjectives,
					filterObjectiveKind = kind,
				})
			end

			it("is dropped on a frame that does not show it", function()
				assert.is_false(filterWith(false, "complete"))
			end)

			it("is kept on a frame that shows it", function()
				assert.is_true(filterWith(true, "complete"))
			end)

			it("never affects progress rows", function()
				assert.is_true(filterWith(false, "kill"))
				assert.is_true(filterWith(false, "item"))
			end)
		end)

		it("frame 1 and frame 2 can have independent quality settings", function()
			ns.db.global.frames[ns.Frames.MAIN] = {
				features = {
					itemLoot = {
						enabled = true,
						itemQualitySettings = { [2] = { enabled = false } },
					},
				},
			}
			ns.db.global.frames[2] = {
				features = {
					itemLoot = {
						enabled = true,
						itemQualitySettings = { [2] = { enabled = true } },
					},
				},
			}
			local element = { type = ns.FeatureModule.ItemLoot, filterItemQuality = 2 }

			frame.frameType = ns.Frames.MAIN
			assert.is_false(frame:PassesPerFrameFilters(element))

			frame.frameType = 2
			assert.is_true(frame:PassesPerFrameFilters(element))
		end)
	end)

	-- ── SetCombatClickThrough ──────────────────────────────────────────────

	describe("SetCombatClickThrough", function()
		local function makeIterableRows(rows)
			return {
				iterate = function()
					local i = 0
					return function()
						i = i + 1
						return rows[i]
					end
				end,
			}
		end

		it(
			"sets isClickThrough=true and calls SetClickThrough(true) on rows when in combat and setting enabled",
			function()
				ns.db.global.interactions = { disableMouseInCombat = true, disableAllInteraction = false }
				local mockRow = { SetClickThrough = spy.new(function() end) }
				frame.rows = makeIterableRows({ mockRow })

				frame:SetCombatClickThrough(true)

				assert.is_true(frame.isClickThrough)
				assert.spy(mockRow.SetClickThrough).was.called_with(mockRow, true)
			end
		)

		it("sets isClickThrough=false when leaving combat", function()
			ns.db.global.interactions = { disableMouseInCombat = true, disableAllInteraction = false }
			local mockRow = { SetClickThrough = spy.new(function() end) }
			frame.rows = makeIterableRows({ mockRow })

			frame:SetCombatClickThrough(false)

			assert.is_false(frame.isClickThrough)
			assert.spy(mockRow.SetClickThrough).was.called_with(mockRow, false)
		end)

		it("does not set isClickThrough when setting is disabled", function()
			ns.db.global.interactions = { disableMouseInCombat = false, disableAllInteraction = false }
			local mockRow = { SetClickThrough = spy.new(function() end) }
			frame.rows = makeIterableRows({ mockRow })

			frame:SetCombatClickThrough(true)

			assert.is_false(frame.isClickThrough)
			assert.spy(mockRow.SetClickThrough).was.called_with(mockRow, false)
		end)
	end)

	-- ── LeaseRow click-through propagation ────────────────────────────────

	describe("LeaseRow with isClickThrough", function()
		it("calls SetClickThrough(true) on a new row when frame is in click-through mode", function()
			local mockRow = {
				Init = spy.new(function() end),
				SetParent = spy.new(function() end),
				UpdatePosition = spy.new(function() end),
				Hide = spy.new(function() end),
				ResetHighlightBorder = spy.new(function() end),
				UpdateMouseState = spy.new(function() end),
				SetClickThrough = spy.new(function() end),
			}
			frame.rowFramePool = {
				Acquire = spy.new(function()
					return mockRow
				end),
			}
			frame.frameType = ns.Frames.MAIN
			frame.rows = {
				push = spy.new(function()
					return true
				end),
				length = 0,
			}
			frame.keyRowMap = { length = 0 }
			frame.isClickThrough = true
			stub(frame, "UpdateTabVisibility")
			stub(frame, "getNumberOfRows").returns(0)
			mockSizing.returns({ maxRows = 5 })

			frame:LeaseRow("testKey")

			assert.spy(mockRow.SetClickThrough).was.called_with(mockRow, true)
		end)

		it("applies the mouse state to a new row when frame is not in click-through mode", function()
			local mockRow = {
				Init = spy.new(function() end),
				SetParent = spy.new(function() end),
				UpdatePosition = spy.new(function() end),
				Hide = spy.new(function() end),
				ResetHighlightBorder = spy.new(function() end),
				UpdateMouseState = spy.new(function() end),
				SetClickThrough = spy.new(function() end),
			}
			frame.rowFramePool = {
				Acquire = spy.new(function()
					return mockRow
				end),
			}
			frame.frameType = ns.Frames.MAIN
			frame.rows = {
				push = spy.new(function()
					return true
				end),
				length = 0,
			}
			frame.keyRowMap = { length = 0 }
			frame.isClickThrough = false
			frame:LeaseRow("testKey")

			assert.spy(mockRow.UpdateMouseState).was.called()
			assert.is_false(mockRow.isClickThrough)
		end)

		it("does not call SetClickThrough when frame is not in click-through mode", function()
			local mockRow = {
				Init = spy.new(function() end),
				SetParent = spy.new(function() end),
				UpdatePosition = spy.new(function() end),
				Hide = spy.new(function() end),
				ResetHighlightBorder = spy.new(function() end),
				UpdateMouseState = spy.new(function() end),
				SetClickThrough = spy.new(function() end),
			}
			frame.rowFramePool = {
				Acquire = spy.new(function()
					return mockRow
				end),
			}
			frame.frameType = ns.Frames.MAIN
			frame.rows = {
				push = spy.new(function()
					return true
				end),
				length = 0,
			}
			frame.keyRowMap = { length = 0 }
			frame.isClickThrough = false
			stub(frame, "UpdateTabVisibility")
			stub(frame, "getNumberOfRows").returns(0)
			mockSizing.returns({ maxRows = 5 })

			frame:LeaseRow("testKey")

			assert.spy(mockRow.SetClickThrough).was_not.called()
		end)
	end)

	-- ── ReleaseRow shift animation (FLIP) ──────────────────────────────────

	describe("ReleaseRow shift animation", function()
		--- Build a minimal iterable rows mock with the given list of row tables.
		local function makeIterableRows(rows)
			return {
				last = rows[#rows],
				iterate = function()
					local i = 0
					return function()
						i = i + 1
						return rows[i]
					end
				end,
				remove = spy.new(function() end),
			}
		end

		--- Build a minimal mock row with the layout methods FLIP needs.
		local function makeShiftRow(key, bottomY)
			local r = {
				key = key,
				isSampleRow = false,
				UpdateNeighborPositions = spy.new(function() end),
				SetParent = spy.new(function() end),
				Reset = spy.new(function() end),
				AnimateShift = spy.new(function() end),
				ClearAllPoints = spy.new(function() end),
				SetPoint = spy.new(function() end),
				UpdatePosition = spy.new(function() end),
				GetBottom = function()
					return bottomY
				end,
				GetTop = function()
					return bottomY + 22
				end,
				GetVisualEdgeY = function(self, vertDir)
					return vertDir == "BOTTOM" and self:GetBottom() or self:GetTop()
				end,
				ShiftAnimation = nil,
				_shiftFinalFrameOffset = nil,
				Dump = function()
					return key
				end,
			}
			return r
		end

		before_each(function()
			frame.frameType = ns.Frames.MAIN
			frame.vertDir = "BOTTOM"
			frame.shiftingRowCount = 0
			frame.bypassShiftAnimation = false
			frame.keyRowMap = { length = 0 }
			frame.rowHistory = {}
			frame.rowFramePool = { Release = spy.new(function() end) }
			stub(frame, "StoreRowHistory")
			stub(frame, "UpdateTabVisibility")
			stub(frame, "GetBottom").returns(0)
		end)

		describe("releasing a row that is mid-shift", function()
			local function midShiftRow()
				local r = makeShiftRow("key1", 100)
				r.ShiftAnimation = {
					IsPlaying = function()
						return true
					end,
					Stop = spy.new(function() end),
				}
				return r
			end

			it("decrements shiftingRowCount when shifts are bypassed (ClearFeed)", function()
				mockAnimations.returns({ reposition = { duration = 0.2 } })
				frame.bypassShiftAnimation = true
				frame.shiftingRowCount = 1
				local releasedRow = midShiftRow()
				frame.rows = makeIterableRows({ releasedRow })
				frame.keyRowMap = { length = 1, key1 = releasedRow }

				frame:ReleaseRow(releasedRow)

				assert.equal(0, frame.shiftingRowCount)
			end)

			it("decrements shiftingRowCount when reposition duration is too short", function()
				mockAnimations.returns({ reposition = { duration = 0 } })
				frame.shiftingRowCount = 1
				local releasedRow = midShiftRow()
				frame.rows = makeIterableRows({ releasedRow })
				frame.keyRowMap = { length = 1, key1 = releasedRow }

				frame:ReleaseRow(releasedRow)

				assert.equal(0, frame.shiftingRowCount)
			end)
		end)

		it("skips FLIP and sends RLF_ROW_RETURNED immediately when duration <= 0.04", function()
			mockAnimations.returns({ reposition = { duration = 0 } })
			local releasedRow = makeShiftRow("key1", 100)
			local remainingRow = makeShiftRow("key2", 150)
			frame.rows = makeIterableRows({ releasedRow, remainingRow })
			frame.keyRowMap = { length = 1, key1 = releasedRow }

			frame:ReleaseRow(releasedRow)

			assert.spy(remainingRow.AnimateShift).was_not.called()
			assert.spy(nsMocks.SendMessage).was.called_with(ns, "RLF_ROW_RETURNED", ns.Frames.MAIN)
		end)

		it("calls AnimateShift on remaining rows that moved", function()
			mockAnimations.returns({ reposition = { duration = 0.2 } })
			local releasedRow = makeShiftRow("key1", 100)
			-- Remaining row sits at 150 before snap, snaps to 120 after
			local snapCount = 0
			local remainingRow = makeShiftRow("key2", 150)
			remainingRow.GetBottom = function()
				snapCount = snapCount + 1
				-- First call (snapshot) = 150; after UpdateNeighborPositions = 120
				if snapCount == 1 then
					return 150
				end
				return 120
			end
			frame.rows = makeIterableRows({ releasedRow, remainingRow })
			frame.keyRowMap = { length = 1, key1 = releasedRow }

			frame:ReleaseRow(releasedRow)

			assert.spy(remainingRow.AnimateShift).was.called(1)
			-- yDelta = oldEdge - newEdge = 150 - 120 = 30, oldEdgeY = 150
			assert.spy(remainingRow.AnimateShift).was.called_with(remainingRow, 30, 150)
		end)

		it("does NOT send RLF_ROW_RETURNED immediately when at least one row shifts", function()
			mockAnimations.returns({ reposition = { duration = 0.2 } })
			local releasedRow = makeShiftRow("key1", 100)
			local snapCount = 0
			local remainingRow = makeShiftRow("key2", 150)
			remainingRow.GetBottom = function()
				snapCount = snapCount + 1
				if snapCount == 1 then
					return 150
				end
				return 120
			end
			frame.rows = makeIterableRows({ releasedRow, remainingRow })
			frame.keyRowMap = { length = 1, key1 = releasedRow }

			frame:ReleaseRow(releasedRow)

			-- RLF_ROW_RETURNED must NOT be sent immediately; OnFinished will send it
			assert.spy(nsMocks.SendMessage).was_not.called()
		end)

		it("skips AnimateShift for rows that did not move (sub-pixel delta)", function()
			mockAnimations.returns({ reposition = { duration = 0.2 } })
			local releasedRow = makeShiftRow("key1", 100)
			-- Remaining row doesn't actually move (still at 150 after snap)
			local remainingRow = makeShiftRow("key2", 150)
			remainingRow.GetBottom = function()
				return 150
			end
			frame.rows = makeIterableRows({ releasedRow, remainingRow })
			frame.keyRowMap = { length = 1, key1 = releasedRow }

			frame:ReleaseRow(releasedRow)

			assert.spy(remainingRow.AnimateShift).was_not.called()
			-- No shifts → message sent immediately
			assert.spy(nsMocks.SendMessage).was.called_with(ns, "RLF_ROW_RETURNED", ns.Frames.MAIN)
		end)

		it("starts a mid-shift row's next glide from where it is drawn, without fast-forwarding", function()
			mockAnimations.returns({ reposition = { duration = 0.2 } })
			local releasedRow = makeShiftRow("key1", 100)
			local remainingRow = makeShiftRow("key2", 150)
			-- Anchored at 150 but a running shift has already drawn it at 140.
			remainingRow.GetVisualEdgeY = function()
				return 140
			end
			-- After the chain restore its destination is 120.
			local restored = false
			remainingRow.UpdatePosition = spy.new(function()
				restored = true
			end)
			remainingRow.GetBottom = function()
				return restored and 120 or 150
			end
			remainingRow._shiftFinalFrameOffset = 35
			remainingRow.ShiftAnimation = {
				IsPlaying = function()
					return true
				end,
				Stop = spy.new(function() end),
			}
			frame.shiftingRowCount = 1
			frame.rows = makeIterableRows({ releasedRow, remainingRow })
			frame.keyRowMap = { length = 1, key1 = releasedRow }

			frame:ReleaseRow(releasedRow)

			assert.spy(remainingRow.ShiftAnimation.Stop).was.called(1)
			-- The old fast-forward re-anchored the row at _shiftFinalFrameOffset.
			assert.spy(remainingRow.SetPoint).was_not.called()
			-- The new glide covers 140 -> 120, not 150 -> 120.
			assert.spy(remainingRow.AnimateShift).was.called_with(remainingRow, 20, 140)
			-- The stopped shift left the count; the new one is counted by AnimateShift.
			assert.equal(0, frame.shiftingRowCount)
		end)

		it("takes a mid-shift row out of shiftingRowCount when it is stopped", function()
			mockAnimations.returns({ reposition = { duration = 0.2 } })
			local releasedRow = makeShiftRow("key1", 100)
			local remainingRow = makeShiftRow("key2", 150)
			remainingRow.ShiftAnimation = {
				IsPlaying = function()
					return true
				end,
				Stop = spy.new(function() end),
			}
			frame.shiftingRowCount = 1
			frame.rows = makeIterableRows({ releasedRow, remainingRow })
			frame.keyRowMap = { length = 1, key1 = releasedRow }

			frame:ReleaseRow(releasedRow)

			assert.equal(0, frame.shiftingRowCount)
			-- Nothing moved, so the queue must be told it can drain.
			assert.spy(nsMocks.SendMessage).was.called_with(ns, "RLF_ROW_RETURNED", ns.Frames.MAIN)
		end)

		it("stops releasing row's mid-shift animation and counts it out", function()
			mockAnimations.returns({ reposition = { duration = 0.2 } })
			local releasedRow = makeShiftRow("key1", 100)
			releasedRow.ShiftAnimation = {
				IsPlaying = function()
					return true
				end,
				Stop = spy.new(function() end),
			}
			frame.shiftingRowCount = 1
			frame.rows = makeIterableRows({ releasedRow })
			frame.keyRowMap = { length = 1, key1 = releasedRow }

			frame:ReleaseRow(releasedRow)

			assert.spy(releasedRow.ShiftAnimation.Stop).was.called(1)
			assert.equal(0, frame.shiftingRowCount)
		end)

		it("bypasses FLIP when bypassShiftAnimation is true (ClearFeed path)", function()
			mockAnimations.returns({ reposition = { duration = 0.2 } })
			frame.bypassShiftAnimation = true
			local releasedRow = makeShiftRow("key1", 100)
			local remainingRow = makeShiftRow("key2", 150)
			frame.rows = makeIterableRows({ releasedRow, remainingRow })
			frame.keyRowMap = { length = 1, key1 = releasedRow }

			frame:ReleaseRow(releasedRow)

			assert.spy(remainingRow.AnimateShift).was_not.called()
			assert.spy(nsMocks.SendMessage).was.called_with(ns, "RLF_ROW_RETURNED", ns.Frames.MAIN)
		end)
	end)

	-- ── ReleaseRow pin state ──────────────────────────────────────────────

	describe("ReleaseRow clears hasPinnedRow for pinned rows", function()
		local function makeIterableRows(rows)
			return {
				last = rows[#rows],
				iterate = function()
					local i = 0
					return function()
						i = i + 1
						return rows[i]
					end
				end,
				remove = spy.new(function() end),
			}
		end

		local function makePinnedRow(key, isPinned)
			return {
				key = key,
				isPinned = isPinned,
				isSampleRow = false,
				onReleased = nil,
				UpdateNeighborPositions = spy.new(function() end),
				SetParent = spy.new(function() end),
				Reset = spy.new(function() end),
				AnimateShift = spy.new(function() end),
				ClearAllPoints = spy.new(function() end),
				SetPoint = spy.new(function() end),
				UpdatePosition = spy.new(function() end),
				ShiftAnimation = nil,
				_shiftFinalFrameOffset = nil,
				GetBottom = function()
					return 100
				end,
				GetTop = function()
					return 122
				end,
				Dump = function()
					return key
				end,
			}
		end

		before_each(function()
			frame.frameType = ns.Frames.MAIN
			frame.vertDir = "BOTTOM"
			frame.shiftingRowCount = 0
			frame.bypassShiftAnimation = false
			frame.keyRowMap = { length = 0 }
			frame.rowHistory = {}
			frame.rowFramePool = { Release = spy.new(function() end) }
			stub(frame, "StoreRowHistory")
			stub(frame, "UpdateTabVisibility")
			stub(frame, "GetBottom").returns(0)
		end)

		it("clears hasPinnedRow when releasing a pinned row", function()
			mockAnimations.returns({ reposition = { duration = 0 } })
			local row = makePinnedRow("key1", true)
			frame.hasPinnedRow = true
			frame.rows = makeIterableRows({ row })
			frame.keyRowMap = { length = 1, key1 = row }

			frame:ReleaseRow(row)

			assert.is_false(frame.hasPinnedRow)
		end)

		it("does not clear hasPinnedRow when releasing an unpinned row", function()
			mockAnimations.returns({ reposition = { duration = 0 } })
			local row = makePinnedRow("key1", false)
			frame.hasPinnedRow = true
			frame.rows = makeIterableRows({ row })
			frame.keyRowMap = { length = 1, key1 = row }

			frame:ReleaseRow(row)

			assert.is_true(frame.hasPinnedRow)
		end)

		it("clears hasPinnedRow before calling row:Reset()", function()
			mockAnimations.returns({ reposition = { duration = 0 } })
			local row = makePinnedRow("key1", true)
			frame.hasPinnedRow = true
			local hasPinnedAtReset
			row.Reset = function(self)
				hasPinnedAtReset = frame.hasPinnedRow
			end
			frame.rows = makeIterableRows({ row })
			frame.keyRowMap = { length = 1, key1 = row }

			frame:ReleaseRow(row)

			-- hasPinnedRow must already be false when Reset() runs
			assert.is_false(hasPinnedAtReset)
		end)
	end)

	-- ── Load initializes shiftingRowCount ─────────────────────────────────

	describe("Load", function()
		it("initializes shiftingRowCount to 0", function()
			mockGlobalFns.CreateFramePool.returns({})
			local testList = {}
			nsMocks.list.returns(testList)
			stub(frame, "getPositioningDetails")
			stub(frame, "InitQueueLabel")
			stub(frame, "UpdateSize")
			stub(frame, "SetPoint")
			stub(frame, "SetFrameStrata")
			stub(frame, "ConfigureTestArea")
			stub(frame, "CreateTab")
			stub(frame, "UpdateOverlayFrameDepth")
			stub(frame, "CreateScrollWheelTarget")

			frame:Load(ns.Frames.MAIN)

			assert.equal(0, frame.shiftingRowCount)
			assert.is_false(frame.bypassShiftAnimation)
		end)

		it("initializes hasPinnedRow to false", function()
			mockGlobalFns.CreateFramePool.returns({})
			local testList = {}
			nsMocks.list.returns(testList)
			stub(frame, "getPositioningDetails")
			stub(frame, "InitQueueLabel")
			stub(frame, "UpdateSize")
			stub(frame, "SetPoint")
			stub(frame, "SetFrameStrata")
			stub(frame, "ConfigureTestArea")
			stub(frame, "CreateTab")
			stub(frame, "UpdateOverlayFrameDepth")
			stub(frame, "CreateScrollWheelTarget")

			frame:Load(ns.Frames.MAIN)

			assert.is_false(frame.hasPinnedRow)
		end)
	end)

	-- ── ReleasePin ─────────────────────────────────────────────────────────

	describe("ReleasePin", function()
		local function makeIterableRows(rows)
			return {
				iterate = function()
					local i = 0
					return function()
						i = i + 1
						return rows[i]
					end
				end,
			}
		end

		local function makePinnedRow(bottomY)
			return {
				isPinned = true,
				pinnedFrameOffset = 50,
				ResumeGlow = spy.new(function() end),
				UpdatePosition = spy.new(function() end),
				AnimateShift = spy.new(function() end),
				ClearAllPoints = spy.new(function() end),
				SetPoint = spy.new(function() end),
				ShiftAnimation = nil,
				_shiftFinalFrameOffset = nil,
				GetBottom = function()
					return bottomY
				end,
				GetTop = function()
					return bottomY + 22
				end,
				GetVisualEdgeY = function(self, vertDir)
					return vertDir == "BOTTOM" and self:GetBottom() or self:GetTop()
				end,
			}
		end

		before_each(function()
			frame.vertDir = "BOTTOM"
			frame.frameType = ns.Frames.MAIN
			frame.shiftingRowCount = 0
			frame.hasPinnedRow = true
			stub(frame, "GetBottom").returns(100)
		end)

		it("is a no-op when row is not pinned", function()
			local row = makePinnedRow(200)
			row.isPinned = false
			frame.rows = makeIterableRows({ row })

			frame:ReleasePin(row)

			assert.spy(row.UpdatePosition).was_not.called()
		end)

		it("clears isPinned and hasPinnedRow", function()
			local row = makePinnedRow(200)
			-- Row doesn't move after unpin (same position)
			row.UpdatePosition = function(self, f)
				-- no actual anchor change in test
			end
			frame.rows = makeIterableRows({ row })

			frame:ReleasePin(row)

			assert.is_false(row.isPinned)
			assert.is_nil(row.pinnedFrameOffset)
			assert.is_false(frame.hasPinnedRow)
		end)

		it("calls UpdatePosition on the unpinned row", function()
			local row = makePinnedRow(200)
			frame.rows = makeIterableRows({ row })

			frame:ReleasePin(row)

			assert.spy(row.UpdatePosition).was.called_with(row, frame)
		end)

		it("sends RLF_ROW_RETURNED immediately when no rows shift", function()
			local row = makePinnedRow(200)
			-- Row stays at same position before and after unpin
			frame.rows = makeIterableRows({ row })

			frame:ReleasePin(row)

			assert.spy(nsMocks.SendMessage).was.called_with(ns, "RLF_ROW_RETURNED", ns.Frames.MAIN)
		end)

		it("calls AnimateShift on rows that moved during unpin", function()
			-- Row was pinned at 200; after UpdatePosition it snaps to 150
			local callCount = 0
			local row = makePinnedRow(200)
			row.GetBottom = function()
				callCount = callCount + 1
				if callCount == 1 then
					return 200 -- snapshot
				end
				return 150 -- after UpdatePosition snap
			end
			frame.rows = makeIterableRows({ row })

			frame:ReleasePin(row)

			assert.spy(row.AnimateShift).was.called(1)
			assert.spy(row.AnimateShift).was.called_with(row, 50, 200)
		end)

		it("does NOT send RLF_ROW_RETURNED immediately when at least one row shifts", function()
			local callCount = 0
			local row = makePinnedRow(200)
			row.GetBottom = function()
				callCount = callCount + 1
				return callCount == 1 and 200 or 150
			end
			frame.rows = makeIterableRows({ row })

			frame:ReleasePin(row)

			assert.spy(nsMocks.SendMessage).was_not.called()
		end)

		it("stops a running shift and lets the chain restore resume the glow", function()
			local row = makePinnedRow(200)
			local stopSpy = spy.new(function() end)
			row.ShiftAnimation = {
				IsPlaying = function()
					return true
				end,
				Stop = stopSpy,
			}
			frame.shiftingRowCount = 1
			frame.rows = makeIterableRows({ row })

			frame:ReleasePin(row)

			assert.spy(stopSpy).was.called(1)
			assert.equal(0, frame.shiftingRowCount)
			-- UpdatePosition resumes the glow itself, so no separate fast-forward is needed.
			assert.spy(row.UpdatePosition).was.called()
			assert.spy(row.SetPoint).was_not.called()
		end)

		it("glides from where a shifting row is drawn, not from its destination", function()
			local row = makePinnedRow(200)
			row.GetVisualEdgeY = function()
				return 180
			end
			local restored = false
			row.UpdatePosition = spy.new(function()
				restored = true
			end)
			row.GetBottom = function()
				return restored and 150 or 200
			end
			row.ShiftAnimation = {
				IsPlaying = function()
					return true
				end,
				Stop = spy.new(function() end),
			}
			frame.shiftingRowCount = 1
			frame.rows = makeIterableRows({ row })

			frame:ReleasePin(row)

			assert.spy(row.AnimateShift).was.called_with(row, 30, 180)
		end)
	end)

	-- ── RetargetShiftsAfter ────────────────────────────────────────────────

	describe("RetargetShiftsAfter", function()
		local function chainRow(drawnEdge, destination)
			local r = {
				isPinned = false,
				destination = destination,
				GetVisualEdgeY = function()
					return drawnEdge
				end,
				AnimateShift = spy.new(function() end),
			}
			r.UpdatePosition = spy.new(function()
				r.anchored = true
			end)
			r.GetBottom = function()
				return r.anchored and r.destination or drawnEdge
			end
			return r
		end

		before_each(function()
			frame.vertDir = "BOTTOM"
			frame.frameType = ns.Frames.MAIN
			frame.shiftingRowCount = 0
		end)

		it("restarts each later row's glide from where it is drawn to its new destination", function()
			local pinned = chainRow(200, 200)
			local after1 = chainRow(240, 200)
			local after2 = chainRow(280, 240)
			pinned._next, after1._next = after1, after2

			local moved = frame:RetargetShiftsAfter(pinned)

			assert.is_true(moved)
			assert.spy(after1.AnimateShift).was.called_with(after1, 40, 240)
			assert.spy(after2.AnimateShift).was.called_with(after2, 40, 280)
		end)

		it("does not touch the pinned row or rows before it", function()
			local before = chainRow(100, 80)
			local pinned = chainRow(200, 200)
			before._next = pinned

			local moved = frame:RetargetShiftsAfter(pinned)

			assert.is_false(moved)
			assert.spy(before.AnimateShift).was_not.called()
			assert.spy(pinned.AnimateShift).was_not.called()
		end)

		it("stops a later row's running shift and counts it out before restarting it", function()
			local pinned = chainRow(200, 200)
			local after = chainRow(240, 200)
			after.ShiftAnimation = {
				IsPlaying = function()
					return true
				end,
				Stop = spy.new(function() end),
			}
			pinned._next = after
			frame.shiftingRowCount = 1

			frame:RetargetShiftsAfter(pinned)

			assert.spy(after.ShiftAnimation.Stop).was.called(1)
			assert.equal(0, frame.shiftingRowCount) -- AnimateShift is stubbed, so it re-adds nothing
			assert.spy(after.AnimateShift).was.called_with(after, 40, 240)
		end)

		it("skips a pinned row after it", function()
			local pinned = chainRow(200, 200)
			local alsoPinned = chainRow(240, 200)
			alsoPinned.isPinned = true
			pinned._next = alsoPinned

			frame:RetargetShiftsAfter(pinned)

			assert.spy(alsoPinned.UpdatePosition).was_not.called()
			assert.spy(alsoPinned.AnimateShift).was_not.called()
		end)
	end)

	-- ── RestoreRowChain pin guard ──────────────────────────────────────────

	describe("RestoreRowChain", function()
		local function makeIterableRows(rows)
			return {
				iterate = function()
					local i = 0
					return function()
						i = i + 1
						return rows[i]
					end
				end,
			}
		end

		it("calls UpdatePosition on non-pinned rows", function()
			local r = { isPinned = false, UpdatePosition = spy.new(function() end) }
			frame.rows = makeIterableRows({ r })

			frame:RestoreRowChain()

			assert.spy(r.UpdatePosition).was.called_with(r, frame)
		end)

		it("skips UpdatePosition on pinned rows", function()
			local r = { isPinned = true, UpdatePosition = spy.new(function() end) }
			frame.rows = makeIterableRows({ r })

			frame:RestoreRowChain()

			assert.spy(r.UpdatePosition).was_not.called()
		end)

		it("skips the pinned row but still repositions its free neighbors", function()
			local pinned = { isPinned = true, UpdatePosition = spy.new(function() end) }
			local free = { isPinned = false, UpdatePosition = spy.new(function() end) }
			frame.rows = makeIterableRows({ pinned, free })

			frame:RestoreRowChain()

			assert.spy(pinned.UpdatePosition).was_not.called()
			assert.spy(free.UpdatePosition).was.called_with(free, frame)
		end)
	end)

	-- ── InitQueueLabel ─────────────────────────────────────────────────────
	-- The "Pending Items" label is styled from the same per-frame font config
	-- as the rows, so it has to read that frame's settings, not frame 1's.

	describe("InitQueueLabel", function()
		local stylingDb

		before_each(function()
			stylingDb = {
				useFontObjects = false,
				font = "GameFontNormalSmall",
				fontFace = "Friz Quadrata TT",
				fontSize = 12,
				fontShadowColor = { 0.1, 0.2, 0.3, 0.4 },
				fontShadowOffsetX = 3,
				fontShadowOffsetY = -4,
			}
			ns.DbAccessor.Styling.returns(stylingDb)
			nsMocks.lsm.Fetch.returns("Fonts\\FRIZQT__.TTF")
			nsMocks.FontFlagsToString.returns("OUTLINE, SLUG")
			-- Frame IDs are plain integers; 2 is the first non-main frame.
			frame.frameType = 2
			frame.vertDir, frame.opposite, frame.horizDir = "TOP", "BOTTOM", "LEFT"
		end)

		it("reads font flags for its own frame, not the main frame", function()
			frame:InitQueueLabel()
			assert.stub(nsMocks.FontFlagsToString).was.called_with(ns, 2)
		end)

		it("applies size, flags and shadow through the shared font helper", function()
			frame:InitQueueLabel()
			assert
				.stub(nsMocks.ApplyFontStyle).was
				.called_with(ns, frame.QueueLabel, "Fonts\\FRIZQT__.TTF", 12, "OUTLINE, SLUG", stylingDb.fontShadowColor, 3, -4)
		end)

		it("uses the font object path without the helper when useFontObjects is set", function()
			stylingDb.useFontObjects = true
			frame:InitQueueLabel()
			assert.stub(frame.QueueLabel.SetFontObject).was.called_with(frame.QueueLabel, "GameFontNormalSmall")
			assert.stub(nsMocks.ApplyFontStyle).was_not.called()
		end)
	end)

	describe("ShowQueueLabel", function()
		before_each(function()
			frame.frameType = 1
			frame.QueueLabel = {
				IsShown = function()
					return false
				end,
				ClearAllPoints = spy.new(function() end),
				SetPoint = spy.new(function() end),
				Show = spy.new(function() end),
			}
		end)

		it("anchors to a corner when left aligned", function()
			ns.DbAccessor.Styling.returns({ growUp = true, textAlignment = "LEFT" })
			frame:ShowQueueLabel()
			assert
				.spy(frame.QueueLabel.SetPoint).was
				.called_with(frame.QueueLabel, "BOTTOMLEFT", frame, "TOPLEFT", 0, 0)
		end)

		it("anchors to the bare top/bottom point (horizontally centered) when center aligned", function()
			ns.DbAccessor.Styling.returns({ growUp = true, textAlignment = "CENTER" })
			frame:ShowQueueLabel()
			assert.spy(frame.QueueLabel.SetPoint).was.called_with(frame.QueueLabel, "BOTTOM", frame, "TOP", 0, 0)
		end)
	end)

	describe("loot history tab", function()
		local tab

		before_each(function()
			tab = { Show = spy.new(function() end), Hide = spy.new(function() end) }
			frame.tab = tab
			frame.BoundingBox = nil
			_G.UnitAffectingCombat = function()
				return false
			end
			stub(frame, "getNumberOfRows").returns(0)
			ns.db.global.lootHistory = { enabled = true, hideTab = false }
		end)

		it("shows on the Main frame without any override", function()
			frame.frameType = ns.Frames.MAIN
			ns.db.global.frames = { [ns.Frames.MAIN] = { lootHistory = { override = false } } }
			assert.is_true(frame:HasHistoryControls())
			frame:UpdateTabVisibility()
			assert.spy(tab.Show).was.called(1)
		end)

		it("stays hidden on another frame that follows the global settings", function()
			frame.frameType = 2
			ns.db.global.frames = { [2] = { lootHistory = { override = false, enabled = true, hideTab = false } } }
			assert.is_false(frame:HasHistoryControls())
			frame:UpdateTabVisibility()
			assert.spy(tab.Show).was.not_called()
			assert.spy(tab.Hide).was.called(1)
		end)

		it("shows on another frame that overrides with history on", function()
			frame.frameType = 2
			ns.db.global.frames = { [2] = { lootHistory = { override = true, enabled = true, hideTab = false } } }
			assert.is_true(frame:HasHistoryControls())
			frame:UpdateTabVisibility()
			assert.spy(tab.Show).was.called(1)
		end)

		it("stays hidden on an overriding frame that turns history off", function()
			frame.frameType = 2
			ns.db.global.frames = { [2] = { lootHistory = { override = true, enabled = false, hideTab = false } } }
			frame:UpdateTabVisibility()
			assert.spy(tab.Show).was.not_called()
		end)
	end)

	describe("UpdateScrollWheelTargetMouse", function()
		local target, historyDb, savedHistoryService

		before_each(function()
			savedHistoryService = ns.HistoryService
			historyDb = ns.db.global.lootHistory
			historyDb.enabled = true
			historyDb.enableScrollWheelActivation = false
			historyDb.showScrollTargetBorderOnHover = false
			target = {
				EnableMouseWheel = spy.new(function() end),
				SetMouseClickEnabled = spy.new(function() end),
				SetMouseMotionEnabled = spy.new(function() end),
			}
			frame.frameType = ns.Frames.MAIN
			frame.scrollWheelTarget = target
			frame.isClickThrough = false
			stub(frame, "SetScrollTargetBorderVisible")
		end)

		busted.after_each(function()
			ns.HistoryService = savedHistoryService
			ns.db.global.lootHistory = {}
		end)

		it("never enables clicks, so right-drag camera is not swallowed", function()
			historyDb.enableScrollWheelActivation = true
			frame:UpdateScrollWheelTargetMouse()
			assert.spy(target.SetMouseClickEnabled).was.called_with(target, false)
		end)

		it("leaves the wheel alone on a frame other than Main until it overrides", function()
			frame.frameType = 2
			ns.db.global.frames = { [2] = { lootHistory = { override = false } } }
			historyDb.enableScrollWheelActivation = true
			frame:UpdateScrollWheelTargetMouse()
			assert.spy(target.EnableMouseWheel).was.called_with(target, false)
		end)

		it("claims the wheel on another frame that overrides", function()
			frame.frameType = 2
			ns.db.global.frames = {
				[2] = { lootHistory = { override = true, enabled = true, enableScrollWheelActivation = true } },
			}
			frame:UpdateScrollWheelTargetMouse()
			assert.spy(target.EnableMouseWheel).was.called_with(target, true)
		end)

		it("uses the frame's own settings when it overrides the global ones", function()
			ns.db.global.frames = {
				[ns.Frames.MAIN] = {
					lootHistory = { override = true, enabled = true, enableScrollWheelActivation = true },
				},
			}
			historyDb.enableScrollWheelActivation = false
			frame:UpdateScrollWheelTargetMouse()
			assert.spy(target.EnableMouseWheel).was.called_with(target, true)
		end)

		it("leaves the wheel free for camera zoom when activation is off", function()
			frame:UpdateScrollWheelTargetMouse()
			assert.spy(target.EnableMouseWheel).was.called_with(target, false)
			assert.spy(target.SetMouseMotionEnabled).was.called_with(target, false)
		end)

		it("claims the wheel once activation is on", function()
			historyDb.enableScrollWheelActivation = true
			frame:UpdateScrollWheelTargetMouse()
			assert.spy(target.EnableMouseWheel).was.called_with(target, true)
		end)

		it("keeps the wheel while history is open even with activation off", function()
			ns.HistoryService = { historyShown = true }
			frame:UpdateScrollWheelTargetMouse()
			assert.spy(target.EnableMouseWheel).was.called_with(target, true)
		end)

		it("drops the wheel when the history feature itself is disabled", function()
			historyDb.enabled = false
			historyDb.enableScrollWheelActivation = true
			ns.HistoryService = { historyShown = true }
			frame:UpdateScrollWheelTargetMouse()
			assert.spy(target.EnableMouseWheel).was.called_with(target, false)
		end)

		it("enables motion only for the hover border", function()
			historyDb.enableScrollWheelActivation = true
			historyDb.showScrollTargetBorderOnHover = true
			frame:UpdateScrollWheelTargetMouse()
			assert.spy(target.SetMouseMotionEnabled).was.called_with(target, true)
		end)

		it("suppresses hover motion while mouse is disabled in combat", function()
			historyDb.enableScrollWheelActivation = true
			historyDb.showScrollTargetBorderOnHover = true
			frame.isClickThrough = true
			frame:UpdateScrollWheelTargetMouse()
			assert.spy(target.SetMouseMotionEnabled).was.called_with(target, false)
			assert.stub(frame.SetScrollTargetBorderVisible).was.called_with(frame, false)
		end)
	end)
end)
